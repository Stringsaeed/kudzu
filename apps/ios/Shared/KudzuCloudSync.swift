import CloudKit
import Foundation

/// Host-only CloudKit sync against the same private DB as desktop Kudzu.
/// Writes the App Group library afterward so the keyboard stays App Group–only.
enum KudzuCloudSync {
  static let containerId = "iCloud.sh.saeed.kudzu"
  static let zoneName = "Kudzu"
  static let snippetRecordType = "KudzuSnippet"
  static let metaRecordType = "KudzuMeta"
  static let payloadField = "payload"
  static let metaRecordName = "meta"
  static let syncVersion = 1

  struct Status: Equatable {
    var state: String
    var message: String
    var lastSyncAt: String

    static let idle = Status(state: "idle", message: "Not synced yet", lastSyncAt: "")
  }

  private static let statusLock = NSLock()
  private static var _status = Status.idle
  private static var syncTask: Task<Status, Never>?

  static var status: Status {
    statusLock.lock()
    defer { statusLock.unlock() }
    return _status
  }

  private static func setStatus(_ next: Status) {
    statusLock.lock()
    _status = next
    statusLock.unlock()
  }

  // MARK: - Public

  @discardableResult
  static func syncNow() async -> Status {
    if let existing = syncTask {
      return await existing.value
    }
    let task = Task<Status, Never> {
      defer { syncTask = nil }
      return await performSync()
    }
    syncTask = task
    return await task.value
  }

  // MARK: - Sync

  private static func performSync() async -> Status {
    setStatus(Status(state: "syncing", message: "Syncing with iCloud…", lastSyncAt: status.lastSyncAt))

    let container = CKContainer(identifier: containerId)
    do {
      let account = try await container.accountStatus()
      switch account {
      case .available:
        break
      case .noAccount:
        _ = try? SnippetLibraryStore.seedIfEmpty()
        return finish(
          Status(
            state: "noAccount",
            message: "Sign in to iCloud in Settings to sync snippets with Mac Kudzu.",
            lastSyncAt: status.lastSyncAt
          )
        )
      case .restricted:
        _ = try? SnippetLibraryStore.seedIfEmpty()
        return finish(
          Status(
            state: "noAccount",
            message: "iCloud is restricted on this device.",
            lastSyncAt: status.lastSyncAt
          )
        )
      case .temporarilyUnavailable:
        return finish(
          Status(
            state: "error",
            message: "iCloud is temporarily unavailable. Try again shortly.",
            lastSyncAt: status.lastSyncAt
          )
        )
      case .couldNotDetermine:
        return finish(
          Status(
            state: "error",
            message: "Could not determine iCloud account status. Try again shortly.",
            lastSyncAt: status.lastSyncAt
          )
        )
      @unknown default:
        return finish(
          Status(
            state: "error",
            message: "Could not determine iCloud account status.",
            lastSyncAt: status.lastSyncAt
          )
        )
      }

      let database = container.privateCloudDatabase
      let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)
      try await ensureZone(database: database, zoneID: zoneID)

      var index = loadIndex()
      if index.serverSyncVersion > syncVersion {
        return finish(
          Status(
            state: "needsUpdate",
            message: "Another Kudzu uses a newer sync format. Update this app to keep syncing.",
            lastSyncAt: status.lastSyncAt
          )
        )
      }

      let fetch: FetchResult
      do {
        fetch = try await fetchZoneChanges(database: database, zoneID: zoneID)
      } catch let error as CKError where error.code == .changeTokenExpired {
        saveChangeToken(nil)
        fetch = try await fetchZoneChanges(database: database, zoneID: zoneID)
      }
      var library = (try? SnippetLibraryStore.load()) ?? []
      library = migrateIds(library)

      _ = applyRemote(
        library: &library,
        index: &index,
        records: fetch.records,
        deletedNames: fetch.deletedNames
      )
      try SnippetLibraryStore.save(library)

      // After the first pull, seed only if CloudKit + local are still empty.
      if !index.initialMergeDone {
        index.initialMergeDone = true
      }
      if library.isEmpty {
        library = try SnippetLibraryStore.seedIfEmpty()
      }

      if index.serverSyncVersion > syncVersion {
        saveIndex(index)
        saveChangeToken(fetch.token)
        return finish(
          Status(
            state: "needsUpdate",
            message: "Another Kudzu uses a newer sync format. Update this app to keep syncing.",
            lastSyncAt: status.lastSyncAt
          )
        )
      }

      let changes = localChanges(library: library, index: index)
      if !changes.saves.isEmpty || !changes.deletes.isEmpty {
        let pushed = try await pushChanges(
          database: database,
          zoneID: zoneID,
          library: library,
          index: index,
          changes: changes
        )
        library = pushed.library
        index = pushed.index
      }
      try SnippetLibraryStore.save(library)

      saveIndex(index)
      saveChangeToken(fetch.token)

      let now = SnippetLibraryStore.isoNow()
      return finish(
        Status(state: "upToDate", message: "Up to date with iCloud", lastSyncAt: now)
      )
    } catch {
      // Keep the keyboard usable offline / when iCloud isn't ready.
      _ = try? SnippetLibraryStore.seedIfEmpty()
      let message = (error as NSError).localizedDescription
      if isMissingEntitlement(error) {
        return finish(
          Status(
            state: "unavailable",
            message: "This build isn’t entitled for \(containerId). Check signing & capabilities.",
            lastSyncAt: status.lastSyncAt
          )
        )
      }
      return finish(
        Status(state: "error", message: message, lastSyncAt: status.lastSyncAt)
      )
    }
  }

  private static func finish(_ next: Status) -> Status {
    setStatus(next)
    return next
  }

  // MARK: - Zone / fetch / push

  private static func ensureZone(database: CKDatabase, zoneID: CKRecordZone.ID) async throws {
    let zone = CKRecordZone(zoneID: zoneID)
    do {
      _ = try await database.save(zone)
    } catch let error as CKError where error.code == .serverRecordChanged || error.code == .zoneNotFound {
      // zoneNotFound shouldn't happen on save; serverRecordChanged means it exists.
    } catch let error as CKError where error.code == .partialFailure {
      // Saving an existing zone can surface as partial failure on some OS versions.
      if let partial = error.partialErrorsByItemID {
        for (_, itemError) in partial {
          let ck = itemError as? CKError
          if ck?.code == .serverRecordChanged || ck?.code == .zoneNotFound {
            continue
          }
          if ck?.code == .networkUnavailable || ck?.code == .networkFailure {
            throw itemError
          }
        }
      }
    }
  }

  private struct FetchResult {
    var records: [RemoteRecord]
    var deletedNames: [String]
    var token: CKServerChangeToken?
  }

  private static func fetchZoneChanges(
    database: CKDatabase,
    zoneID: CKRecordZone.ID
  ) async throws -> FetchResult {
    var collected: [RemoteRecord] = []
    var deleted: [String] = []
    var token = loadChangeToken()
    var moreComing = true

    while moreComing {
      let page = try await fetchZoneChangesPage(
        database: database,
        zoneID: zoneID,
        previousToken: token
      )
      collected.append(contentsOf: page.records)
      deleted.append(contentsOf: page.deletedNames)
      token = page.token
      moreComing = page.moreComing
    }

    return FetchResult(records: collected, deletedNames: deleted, token: token)
  }

  private static func fetchZoneChangesPage(
    database: CKDatabase,
    zoneID: CKRecordZone.ID,
    previousToken: CKServerChangeToken?
  ) async throws -> (records: [RemoteRecord], deletedNames: [String], token: CKServerChangeToken?, moreComing: Bool) {
    try await withCheckedThrowingContinuation { continuation in
      let config = CKFetchRecordZoneChangesOperation.ZoneConfiguration()
      config.previousServerChangeToken = previousToken

      let operation = CKFetchRecordZoneChangesOperation(
        recordZoneIDs: [zoneID],
        configurationsByRecordZoneID: [zoneID: config]
      )
      operation.qualityOfService = .userInitiated

      var records: [RemoteRecord] = []
      var deletedNames: [String] = []
      var nextToken: CKServerChangeToken? = previousToken
      var moreComing = false
      var failure: Error?

      operation.recordWasChangedBlock = { _, result in
        switch result {
        case .success(let record):
          if let remote = RemoteRecord.from(record) {
            records.append(remote)
          }
        case .failure(let error):
          failure = error
        }
      }

      operation.recordWithIDWasDeletedBlock = { recordID, _ in
        deletedNames.append(recordID.recordName)
      }

      operation.recordZoneChangeTokensUpdatedBlock = { _, token, _ in
        nextToken = token
      }

      operation.recordZoneFetchResultBlock = { _, result in
        switch result {
        case .success(let success):
          nextToken = success.serverChangeToken
          moreComing = success.moreComing
        case .failure(let error):
          // First launch with no zone yet: treat as empty.
          if let ck = error as? CKError, ck.code == .changeTokenExpired {
            nextToken = nil
            moreComing = false
            // Caller should retry with nil token; signal via failure if token was non-nil.
            if previousToken != nil {
              failure = error
            }
          } else if let ck = error as? CKError, ck.code == .zoneNotFound {
            moreComing = false
          } else {
            failure = error
          }
        }
      }

      operation.fetchRecordZoneChangesResultBlock = { result in
        switch result {
        case .success:
          if let failure {
            continuation.resume(throwing: failure)
          } else {
            continuation.resume(
              returning: (records, deletedNames, nextToken, moreComing)
            )
          }
        case .failure(let error):
          continuation.resume(throwing: failure ?? error)
        }
      }

      database.add(operation)
    }
  }

  private struct LocalChanges {
    var saves: [String]
    var deletes: [String]
  }

  private static func pushChanges(
    database: CKDatabase,
    zoneID: CKRecordZone.ID,
    library: [SnippetLibraryStore.Snippet],
    index: SyncIndex,
    changes: LocalChanges
  ) async throws -> (library: [SnippetLibraryStore.Snippet], index: SyncIndex) {
    var recordsToSave: [CKRecord] = []
    for name in changes.saves {
      guard let encoded = encode(name: name, library: library, index: index) else { continue }
      let recordID = CKRecord.ID(recordName: name, zoneID: zoneID)
      let record = CKRecord(recordType: encoded.recordType, recordID: recordID)
      record[payloadField] = encoded.payload as CKRecordValue
      recordsToSave.append(record)
    }

    let idsToDelete = changes.deletes.map { CKRecord.ID(recordName: $0, zoneID: zoneID) }

    if recordsToSave.isEmpty && idsToDelete.isEmpty {
      return (library, index)
    }

    let updatedIndex: SyncIndex = try await withCheckedThrowingContinuation { continuation in
      let operation = CKModifyRecordsOperation(
        recordsToSave: recordsToSave,
        recordIDsToDelete: idsToDelete
      )
      operation.savePolicy = .changedKeys
      operation.qualityOfService = .userInitiated

      var nextIndex = index
      var saveErrors: [Error] = []

      operation.perRecordSaveBlock = { _, result in
        switch result {
        case .success(let record):
          if let remote = RemoteRecord.from(record) {
            nextIndex.records[remote.name] = IndexedRecord(kind: remote.kind, payload: remote.payload)
            if remote.kind == .meta, let version = metaVersion(remote.payload) {
              nextIndex.serverSyncVersion = max(nextIndex.serverSyncVersion, version)
            }
          }
        case .failure(let error):
          // Conflict: keep the server copy in the index; local newer edits re-upload next sync.
          if let ck = error as? CKError,
             ck.code == .serverRecordChanged,
             let server = ck.serverRecord,
             let remote = RemoteRecord.from(server) {
            nextIndex.records[remote.name] = IndexedRecord(kind: remote.kind, payload: remote.payload)
          } else {
            saveErrors.append(error)
          }
        }
      }

      operation.perRecordDeleteBlock = { recordID, result in
        switch result {
        case .success:
          nextIndex.records.removeValue(forKey: recordID.recordName)
        case .failure(let error):
          if let ck = error as? CKError, ck.code == .unknownItem {
            nextIndex.records.removeValue(forKey: recordID.recordName)
          } else {
            saveErrors.append(error)
          }
        }
      }

      operation.modifyRecordsResultBlock = { result in
        switch result {
        case .success:
          if let first = saveErrors.first {
            continuation.resume(throwing: first)
          } else {
            continuation.resume(returning: nextIndex)
          }
        case .failure(let error):
          continuation.resume(throwing: saveErrors.first ?? error)
        }
      }

      database.add(operation)
    }

    return (library, updatedIndex)
  }

  // MARK: - Index / encode / apply

  private enum RecordKind: String, Codable {
    case snippet = "Snippet"
    case meta = "Meta"

    var recordType: String {
      switch self {
      case .snippet: return snippetRecordType
      case .meta: return metaRecordType
      }
    }

    static func from(recordType: String) -> RecordKind? {
      switch recordType {
      case snippetRecordType: return .snippet
      case metaRecordType: return .meta
      default: return nil
      }
    }
  }

  private struct IndexedRecord: Codable {
    var kind: RecordKind
    var payload: String
  }

  private struct SyncIndex: Codable {
    var records: [String: IndexedRecord] = [:]
    var serverSyncVersion: Int = 0
    var initialMergeDone: Bool = false
  }

  private struct RemoteRecord {
    var kind: RecordKind
    var name: String
    var payload: String

    static func from(_ record: CKRecord) -> RemoteRecord? {
      guard let kind = RecordKind.from(recordType: record.recordType),
            let payload = record[payloadField] as? String
      else { return nil }
      return RemoteRecord(kind: kind, name: record.recordID.recordName, payload: payload)
    }
  }

  private struct EncodedRecord {
    var recordType: String
    var payload: String
  }

  private static func snippetName(_ id: String) -> String {
    "snippet-\(id)"
  }

  private static func migrateIds(_ snippets: [SnippetLibraryStore.Snippet]) -> [SnippetLibraryStore.Snippet] {
    snippets.map { snippet in
      guard UUID(uuidString: snippet.id) == nil else { return snippet }
      var next = snippet
      next.id = UUID().uuidString.lowercased()
      next.updatedAt = SnippetLibraryStore.isoNow()
      next.raw = next.dictionary()
      return next
    }
  }

  private static func encode(
    name: String,
    library: [SnippetLibraryStore.Snippet],
    index: SyncIndex
  ) -> EncodedRecord? {
    let base = index.records[name]?.payload
    if name == metaRecordName {
      let version = max(index.serverSyncVersion, syncVersion)
      let payload = mergeJSON(known: ["syncVersion": version], base: base, knownKeys: ["syncVersion"])
      return EncodedRecord(recordType: metaRecordType, payload: payload)
    }
    guard let id = name.stripPrefix("snippet-"),
          UUID(uuidString: id) != nil,
          let snippet = library.first(where: { $0.id.caseInsensitiveCompare(id) == .orderedSame })
    else {
      return nil
    }
    // Known keys include mobile pinToToolbar; unknown desktop keys come from base/raw.
    let known = snippet.dictionary()
    let payload = mergeJSON(
      known: known,
      base: base,
      knownKeys: Array(SnippetLibraryStore.knownKeys)
    )
    return EncodedRecord(recordType: snippetRecordType, payload: payload)
  }

  private static func localChanges(
    library: [SnippetLibraryStore.Snippet],
    index: SyncIndex
  ) -> LocalChanges {
    var saves: [String] = []
    var deletes: [String] = []
    if index.serverSyncVersion > syncVersion {
      return LocalChanges(saves: [], deletes: [])
    }

    for snippet in library {
      let name = snippetName(snippet.id)
      guard let encoded = encode(name: name, library: library, index: index) else { continue }
      if let known = index.records[name], sameJSON(known.payload, encoded.payload) {
        continue
      }
      saves.append(name)
    }

    if index.serverSyncVersion < syncVersion {
      saves.append(metaRecordName)
    }

    let present = Set(library.map { snippetName($0.id) })
    for (name, record) in index.records where record.kind == .snippet {
      if !present.contains(name) {
        deletes.append(name)
      }
    }
    return LocalChanges(saves: saves, deletes: deletes)
  }

  private struct ApplyResult {
    var libraryChanged: Bool
  }

  private static func applyRemote(
    library: inout [SnippetLibraryStore.Snippet],
    index: inout SyncIndex,
    records: [RemoteRecord],
    deletedNames: [String]
  ) -> ApplyResult {
    var changed = false
    for rec in records {
      switch rec.kind {
      case .meta:
        if let version = metaVersion(rec.payload) {
          index.serverSyncVersion = max(index.serverSyncVersion, version)
        }
        index.records[rec.name] = IndexedRecord(kind: .meta, payload: rec.payload)
      case .snippet:
        guard let remote = SnippetLibraryStore.Snippet.fromPayload(rec.payload) else { continue }
        index.records[rec.name] = IndexedRecord(kind: .snippet, payload: rec.payload)
        let unsent = hasUnsentEdit(name: rec.name, library: library, index: index)
        if let idx = library.firstIndex(where: { $0.id.caseInsensitiveCompare(remote.id) == .orderedSame }) {
          let local = library[idx]
          if unsent, isLocalNewer(local, than: remote) {
            continue
          }
          if !snippetEqualForSync(local, remote) {
            library[idx] = mergeLocalMobileFields(remote: remote, local: local)
            changed = true
          }
        } else {
          library.append(remote)
          changed = true
        }
      }
    }

    for name in deletedNames {
      index.records.removeValue(forKey: name)
      if let id = name.stripPrefix("snippet-"), UUID(uuidString: id) != nil {
        let before = library.count
        library.removeAll { $0.id.caseInsensitiveCompare(id) == .orderedSame }
        changed = changed || library.count != before
      }
    }
    return ApplyResult(libraryChanged: changed)
  }

  /// Keep mobile-only pin when remote payload omitted it but local had it pinned.
  private static func mergeLocalMobileFields(
    remote: SnippetLibraryStore.Snippet,
    local: SnippetLibraryStore.Snippet
  ) -> SnippetLibraryStore.Snippet {
    var next = remote
    if remote.raw["pinToToolbar"] == nil, local.pinToToolbar {
      next.pinToToolbar = true
      next.raw = next.dictionary()
    }
    return next
  }

  private static func hasUnsentEdit(
    name: String,
    library: [SnippetLibraryStore.Snippet],
    index: SyncIndex
  ) -> Bool {
    guard let encoded = encode(name: name, library: library, index: index) else {
      return false
    }
    guard let known = index.records[name] else { return true }
    return !sameJSON(known.payload, encoded.payload)
  }

  private static func isLocalNewer(
    _ local: SnippetLibraryStore.Snippet,
    than remote: SnippetLibraryStore.Snippet
  ) -> Bool {
    let localDate = SnippetLibraryStore.parseISO(local.updatedAt) ?? .distantPast
    let remoteDate = SnippetLibraryStore.parseISO(remote.updatedAt) ?? .distantPast
    return localDate > remoteDate
  }

  private static func snippetEqualForSync(
    _ a: SnippetLibraryStore.Snippet,
    _ b: SnippetLibraryStore.Snippet
  ) -> Bool {
    sameJSON(
      (try? a.payloadJSON()) ?? "",
      (try? b.payloadJSON()) ?? ""
    )
  }

  private static func metaVersion(_ payload: String) -> Int? {
    guard let data = payload.data(using: .utf8),
          let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    if let n = object["syncVersion"] as? Int { return n }
    if let n = object["syncVersion"] as? NSNumber { return n.intValue }
    return nil
  }

  private static func mergeJSON(
    known: [String: Any],
    base: String?,
    knownKeys: [String]
  ) -> String {
    var out: [String: Any] = [:]
    if let base,
       let data = base.data(using: .utf8),
       let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
      out = object
    }
    for key in knownKeys {
      out.removeValue(forKey: key)
    }
    for (key, value) in known {
      out[key] = value
    }
    let data = (try? JSONSerialization.data(withJSONObject: out, options: [.sortedKeys])) ?? Data("{}".utf8)
    return String(data: data, encoding: .utf8) ?? "{}"
  }

  private static func sameJSON(_ a: String, _ b: String) -> Bool {
    let da = a.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) }
    let db = b.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) }
    switch (da, db) {
    case let (l?, r?):
      return isEqualJSON(l, r)
    default:
      return a == b
    }
  }

  private static func isEqualJSON(_ a: Any, _ b: Any) -> Bool {
    guard JSONSerialization.isValidJSONObject(a), JSONSerialization.isValidJSONObject(b),
          let da = try? JSONSerialization.data(withJSONObject: a, options: [.sortedKeys]),
          let db = try? JSONSerialization.data(withJSONObject: b, options: [.sortedKeys])
    else {
      return false
    }
    return da == db
  }

  private static func isMissingEntitlement(_ error: Error) -> Bool {
    let ns = error as NSError
    let text = ns.localizedDescription.lowercased()
    return text.contains("entitlement") || text.contains("container") && text.contains("not available")
  }

  // MARK: - Persistence

  private static func supportDir() -> URL {
    let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      ?? FileManager.default.temporaryDirectory
    let dir = base.appendingPathComponent("kudzu-sync", isDirectory: true)
    try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    return dir
  }

  private static func indexURL() -> URL {
    supportDir().appendingPathComponent("index.json")
  }

  private static func tokenURL() -> URL {
    supportDir().appendingPathComponent("zone-change-token.data")
  }

  private static func loadIndex() -> SyncIndex {
    guard let data = try? Data(contentsOf: indexURL()),
          let index = try? JSONDecoder().decode(SyncIndex.self, from: data)
    else {
      return SyncIndex()
    }
    return index
  }

  private static func saveIndex(_ index: SyncIndex) {
    guard let data = try? JSONEncoder().encode(index) else { return }
    try? data.write(to: indexURL(), options: [.atomic])
  }

  private static func loadChangeToken() -> CKServerChangeToken? {
    guard let data = try? Data(contentsOf: tokenURL()) else { return nil }
    do {
      return try NSKeyedUnarchiver.unarchivedObject(
        ofClass: CKServerChangeToken.self,
        from: data
      )
    } catch {
      return nil
    }
  }

  private static func saveChangeToken(_ token: CKServerChangeToken?) {
    guard let token else {
      try? FileManager.default.removeItem(at: tokenURL())
      return
    }
    do {
      let data = try NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
      try data.write(to: tokenURL(), options: [.atomic])
    } catch {}
  }
}

private extension String {
  func stripPrefix(_ prefix: String) -> String? {
    guard hasPrefix(prefix) else { return nil }
    return String(dropFirst(prefix.count))
  }
}

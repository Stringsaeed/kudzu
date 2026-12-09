import Foundation

/// Local App Group library shared with the keyboard. Snippet JSON keeps unknown keys so
/// CloudKit payloads from desktop survive round-trips.
enum SnippetLibraryStore {
  static let appGroupId = "group.sh.saeed.kudzu.mobile"
  static let fileName = "snippets.json"
  static let libraryVersion = 1

  /// Fields this build reads/writes. Everything else is preserved in `raw`.
  static let knownKeys: Set<String> = [
    "id", "name", "triggers", "content", "isEnabled", "pinToToolbar",
    "createdAt", "updatedAt",
  ]

  struct Snippet {
    var id: String
    var name: String
    var triggers: [String]
    var content: String
    var isEnabled: Bool
    /// One-tap expansion chip in the keyboard header (mobile-only; preserved in CloudKit payload).
    var pinToToolbar: Bool
    var createdAt: String
    var updatedAt: String
    /// Full JSON object including unknown desktop keys (formatting, groupID, …).
    var raw: [String: Any]

    static func from(dictionary: [String: Any]) -> Snippet? {
      guard let id = dictionary["id"] as? String, !id.isEmpty else { return nil }
      let triggers = (dictionary["triggers"] as? [Any])?.compactMap { $0 as? String } ?? []
      return Snippet(
        id: id,
        name: dictionary["name"] as? String ?? "",
        triggers: triggers,
        content: dictionary["content"] as? String ?? "",
        isEnabled: jsonBool(dictionary["isEnabled"]) ?? true,
        pinToToolbar: jsonBool(dictionary["pinToToolbar"]) ?? false,
        createdAt: dictionary["createdAt"] as? String ?? isoNow(),
        updatedAt: dictionary["updatedAt"] as? String ?? isoNow(),
        raw: dictionary
      )
    }

    /// Merges known fields over `raw` so unknown keys survive.
    func dictionary() -> [String: Any] {
      var out = raw
      out["id"] = id
      out["name"] = name
      out["triggers"] = triggers
      out["content"] = content
      out["isEnabled"] = isEnabled
      out["pinToToolbar"] = pinToToolbar
      out["createdAt"] = createdAt
      out["updatedAt"] = updatedAt
      return out
    }

    /// CloudKit `payload` string (desktop-compatible JSON object).
    func payloadJSON() throws -> String {
      try jsonString(dictionary())
    }

    static func fromPayload(_ payload: String) -> Snippet? {
      guard let data = payload.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
      else { return nil }
      return from(dictionary: object)
    }
  }

  static func containerURL() throws -> URL {
    #if os(iOS) || os(macOS)
    guard let url = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroupId
    ) else {
      throw StoreError.appGroupUnavailable
    }
    return url
    #else
    throw StoreError.appGroupUnavailable
    #endif
  }

  static func libraryURL() throws -> URL {
    try containerURL().appendingPathComponent(fileName)
  }

  enum LoadResult {
    case shared([Snippet])
    case fallback([Snippet], Error)
  }

  static func load() throws -> [Snippet] {
    let url = try libraryURL()
    guard FileManager.default.fileExists(atPath: url.path) else {
      return []
    }
    let data = try Data(contentsOf: url)
    guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
          let array = root["snippets"] as? [[String: Any]]
    else {
      return []
    }
    return array.compactMap(Snippet.from(dictionary:))
  }

  /// Prefers the App Group library; falls back when Full Access / group is unavailable.
  static func loadDetailed() -> LoadResult {
    do {
      return .shared(try load())
    } catch {
      return .fallback([], error)
    }
  }

  static func save(_ snippets: [Snippet]) throws {
    let url = try libraryURL()
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )
    let root: [String: Any] = [
      "version": libraryVersion,
      "snippets": snippets.map { $0.dictionary() },
    ]
    let data = try JSONSerialization.data(withJSONObject: root, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: url, options: [.atomic])
  }

  /// Migrates non-UUID ids. Does not invent starter snippets (CloudKit pull runs first).
  @discardableResult
  static func ensureSeeded() throws -> [Snippet] {
    var snippets = try load()
    var changed = false
    snippets = snippets.map { snippet in
      guard UUID(uuidString: snippet.id) == nil else { return snippet }
      changed = true
      var next = snippet
      next.id = UUID().uuidString.lowercased()
      next.updatedAt = isoNow()
      next.raw = next.dictionary()
      return next
    }
    if changed {
      try save(snippets)
    }
    return snippets
  }

  /// Seeds only when still empty after a CloudKit pull (avoids uploading starters before merge).
  @discardableResult
  static func seedIfEmpty() throws -> [Snippet] {
    var snippets = try ensureSeeded()
    if snippets.isEmpty {
      snippets = defaultSnippets()
      try save(snippets)
    }
    return snippets
  }

  static func defaultSnippets() -> [Snippet] {
    let now = isoNow()
    func make(
      name: String,
      triggers: [String],
      content: String,
      pinToToolbar: Bool
    ) -> Snippet {
      let id = UUID().uuidString.lowercased()
      let raw: [String: Any] = [
        "id": id,
        "name": name,
        "triggers": triggers,
        "content": content,
        "isEnabled": true,
        "pinToToolbar": pinToToolbar,
        "createdAt": now,
        "updatedAt": now,
      ]
      return Snippet.from(dictionary: raw)!
    }
    return [
      make(name: "Signature", triggers: [";sig"], content: "Best regards,\nSaeed", pinToToolbar: true),
      make(name: "Be right back", triggers: [";brb"], content: "Be right back!", pinToToolbar: true),
      make(
        name: "Home address",
        triggers: [";addr"],
        content: "123 Kudzu Lane\nSan Francisco, CA",
        pinToToolbar: false
      ),
      make(name: "Email", triggers: [";em"], content: "hello@kudzu.site", pinToToolbar: false),
    ]
  }

  static func isoNow() -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime]
    return formatter.string(from: Date())
  }

  static func parseISO(_ value: String) -> Date? {
    let fractional = ISO8601DateFormatter()
    fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = fractional.date(from: value) { return date }
    let basic = ISO8601DateFormatter()
    basic.formatOptions = [.withInternetDateTime]
    return basic.date(from: value)
  }

  enum StoreError: Error, LocalizedError {
    case appGroupUnavailable

    var errorDescription: String? {
      switch self {
      case .appGroupUnavailable:
        return "App Group \(appGroupId) is unavailable. Check entitlements."
      }
    }
  }
}

/// Fields the keyboard needs. Disabled rows are dropped, and unknown JSON
/// keys are not retained: the extension must not keep the host's full
/// dictionaries alive.
struct KeyboardSnippet: Equatable {
  var id: String
  var name: String
  var triggers: [String]
  var content: String
  var pinToToolbar: Bool

  var chipTitle: String {
    let raw = name.isEmpty ? (triggers.first ?? "Snippet") : name
    if raw.count <= 14 { return raw }
    return String(raw.prefix(13)) + "…"
  }

  static func load(from data: Data) -> [KeyboardSnippet] {
    guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let rows = root["snippets"] as? [[String: Any]]
    else { return [] }
    var result: [KeyboardSnippet] = []
    result.reserveCapacity(rows.count)
    for row in rows {
      guard let id = row["id"] as? String, !id.isEmpty else { continue }
      if jsonBool(row["isEnabled"]) == false { continue }
      let triggers = (row["triggers"] as? [Any])?.compactMap { $0 as? String } ?? []
      result.append(
        KeyboardSnippet(
          id: id,
          name: row["name"] as? String ?? "",
          triggers: triggers,
          content: row["content"] as? String ?? "",
          pinToToolbar: jsonBool(row["pinToToolbar"]) ?? false
        )
      )
    }
    return result
  }
}

enum TriggerMatcher {
  struct Match {
    var snippet: SnippetLibraryStore.Snippet
    var trigger: String
  }

  /// Longest enabled trigger that is a suffix of `buffer`.
  static func match(buffer: String, snippets: [SnippetLibraryStore.Snippet]) -> Match? {
    var best: Match?
    for snippet in snippets where snippet.isEnabled {
      for trigger in snippet.triggers where !trigger.isEmpty {
        if buffer.hasSuffix(trigger), trigger.count > (best?.trigger.count ?? 0) {
          best = Match(snippet: snippet, trigger: trigger)
        }
      }
    }
    return best
  }

  static func matchedTrigger(buffer: String, snippet: SnippetLibraryStore.Snippet) -> String? {
    var best: String?
    for trigger in snippet.triggers where !trigger.isEmpty {
      if buffer.hasSuffix(trigger), trigger.count > (best?.count ?? 0) {
        best = trigger
      }
    }
    return best
  }
}

/// JSON booleans are `Bool` on Apple and sometimes `CFBoolean` boxed as
/// `NSNumber` on other Foundation builds. A numeric 0 or 1 stays a number.
private func jsonBool(_ value: Any?) -> Bool? {
  if let flag = value as? Bool { return flag }
  #if os(iOS) || os(macOS)
  // JSON booleans can arrive as CFBoolean, which is an NSNumber subclass.
  // A numeric 0 or 1 does not, so this does not treat numbers as flags.
  guard let number = value as? NSNumber else { return nil }
  if CFGetTypeID(number as CFTypeRef) == CFBooleanGetTypeID() {
    return number.boolValue
  }
  #endif
  return nil
}

private func jsonString(_ object: [String: Any]) throws -> String {
  let data = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
  guard let string = String(data: data, encoding: .utf8) else {
    throw NSError(domain: "SnippetLibraryStore", code: 1, userInfo: [
      NSLocalizedDescriptionKey: "Could not encode JSON payload",
    ])
  }
  return string
}

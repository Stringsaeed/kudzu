import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// Process-wide snippet snapshot. The first appearance reads the App Group
/// file off the main thread. Later appearances reuse the snapshot and only
/// decode again when the file's size or modification time changes.
final class KeyboardSnippetCache {
  struct Snapshot: Equatable {
    var snippets: [KeyboardSnippet]
    var usingFallback: Bool
    var modified: TimeInterval
    var bytes: Int
  }

  static let shared = KeyboardSnippetCache()

  private let queue = DispatchQueue(label: "sh.saeed.kudzu.keyboard.snippets", qos: .userInitiated)
  private let lock = NSLock()
  private var snapshot = Snapshot(snippets: [], usingFallback: false, modified: 0, bytes: -1)
  private var hasSnapshot = false
  private var container: URL?
  private var callbacks: [UUID: (Snapshot) -> Void] = [:]
  private var source: DispatchSourceFileSystemObject?
  private var watching = false
  private var watchBurst = false

  func cached() -> Snapshot? {
    lock.lock()
    defer { lock.unlock() }
    return hasSnapshot ? snapshot : nil
  }

  /// Called on the main thread. The token is removed in `cancel`.
  @discardableResult
  func observe(_ body: @escaping (Snapshot) -> Void) -> UUID {
    let id = UUID()
    lock.lock()
    callbacks[id] = body
    lock.unlock()
    return id
  }

  func cancel(_ id: UUID) {
    lock.lock()
    callbacks[id] = nil
    lock.unlock()
  }

  func refresh() {
    queue.async { [weak self] in
      guard let self else { return }
      self.publish(self.load())
    }
  }

  private func publish(_ next: Snapshot) {
    let listeners: [UUID: (Snapshot) -> Void]
    lock.lock()
    let changed = !hasSnapshot || snapshot != next
    snapshot = next
    hasSnapshot = true
    listeners = callbacks
    lock.unlock()
    guard changed else { return }
    DispatchQueue.main.async {
      listeners.values.forEach { $0(next) }
    }
  }

  private func load() -> Snapshot {
    guard let root = resolveContainer() else {
      return Snapshot(snippets: [], usingFallback: true, modified: 0, bytes: 0)
    }
    installWatch(directory: root)
    let url = root.appendingPathComponent(SnippetLibraryStore.fileName)
    guard FileManager.default.fileExists(atPath: url.path) else {
      return Snapshot(snippets: [], usingFallback: false, modified: 0, bytes: 0)
    }
    let stamp = fileStamp(url)
    lock.lock()
    let current = snapshot
    let known = hasSnapshot
    lock.unlock()
    if known, !current.usingFallback, stamp.modified == current.modified, stamp.bytes == current.bytes {
      return current
    }
    guard let data = try? Data(contentsOf: url) else {
      return Snapshot(snippets: [], usingFallback: true, modified: stamp.modified, bytes: stamp.bytes)
    }
    return Snapshot(
      snippets: KeyboardSnippet.load(from: data),
      usingFallback: false,
      modified: stamp.modified,
      bytes: data.count
    )
  }

  private func resolveContainer() -> URL? {
    if let container { return container }
    guard let url = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: SnippetLibraryStore.appGroupId
    ) else { return nil }
    container = url
    return url
  }

  private func fileStamp(_ url: URL) -> (modified: TimeInterval, bytes: Int) {
    guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path) else {
      return (0, 0)
    }
    let modified = (attributes[.modificationDate] as? Date)?.timeIntervalSince1970 ?? 0
    let bytes = (attributes[.size] as? NSNumber)?.intValue ?? 0
    return (modified, bytes)
  }

  private func installWatch(directory: URL) {
    guard !watching else { return }
    // `open` and `close` are qualified so they are not the Swift or Foundation
    // names. `String` is passed through `withCString` because the POSIX call
    // takes a C string.
    let fd = directory.path.withCString { Darwin.open($0, O_EVTONLY) }
    guard fd >= 0 else { return }
    watching = true
    let source = DispatchSource.makeFileSystemObjectSource(
      fileDescriptor: fd,
      eventMask: [.write, .rename, .delete],
      queue: queue
    )
    source.setEventHandler { [weak self] in
      self?.noteDirectoryChange()
    }
    source.setCancelHandler {
      Darwin.close(fd)
    }
    source.resume()
    self.source = source
  }

  private func noteDirectoryChange() {
    guard !watchBurst else { return }
    watchBurst = true
    queue.asyncAfter(deadline: .now() + 0.08) { [weak self] in
      guard let self else { return }
      self.watchBurst = false
      self.publish(self.load())
    }
  }
}

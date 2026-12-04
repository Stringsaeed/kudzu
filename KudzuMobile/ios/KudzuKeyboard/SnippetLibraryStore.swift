import Foundation

/// Keyboard-side reader of the host App Group library. Keep the App Group id and JSON shape
/// in sync with `Modules/SnippetStore/ios/SnippetLibraryStore.swift`.
enum SnippetLibraryStore {
  static let appGroupId = "group.sh.saeed.kudzu.mobile"
  static let fileName = "snippets.json"

  struct Snippet: Equatable {
    var id: String
    var name: String
    var triggers: [String]
    var content: String
    var isEnabled: Bool
    var pinToToolbar: Bool

    static func from(dictionary: [String: Any]) -> Snippet? {
      guard let id = dictionary["id"] as? String, !id.isEmpty else { return nil }
      let triggers = (dictionary["triggers"] as? [Any])?.compactMap { $0 as? String } ?? []
      return Snippet(
        id: id,
        name: dictionary["name"] as? String ?? "",
        triggers: triggers,
        content: dictionary["content"] as? String ?? "",
        isEnabled: dictionary["isEnabled"] as? Bool ?? true,
        pinToToolbar: dictionary["pinToToolbar"] as? Bool ?? false
      )
    }
  }

  enum LoadResult {
    case shared([Snippet])
    case fallback([Snippet], Error)
  }

  static func containerURL() throws -> URL {
    guard let url = FileManager.default.containerURL(
      forSecurityApplicationGroupIdentifier: appGroupId
    ) else {
      throw StoreError.appGroupUnavailable
    }
    return url
  }

  static func libraryURL() throws -> URL {
    try containerURL().appendingPathComponent(fileName)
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

  /// Prefers the App Group library; falls back to empty when Full Access / group is unavailable.
  static func loadDetailed() -> LoadResult {
    do {
      return .shared(try load())
    } catch {
      return .fallback([], error)
    }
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

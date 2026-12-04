import Foundation
internal import NitroModules

final class HybridSnippetStore: HybridSnippetStoreSpec {
  func listSnippets() throws -> [KudzuSnippet] {
    try SnippetLibraryStore.load().map(Self.toNitro)
  }

  func saveSnippets(snippets: [KudzuSnippet]) throws {
    let now = SnippetLibraryStore.isoNow()
    let existing = Dictionary(
      uniqueKeysWithValues: (try? SnippetLibraryStore.load())?.map { ($0.id.lowercased(), $0) } ?? []
    )
    let mapped: [SnippetLibraryStore.Snippet] = snippets.map { snippet in
      var next = Self.fromNitro(snippet)
      if next.createdAt.isEmpty {
        next.createdAt = existing[next.id.lowercased()]?.createdAt ?? now
      }
      if next.updatedAt.isEmpty {
        next.updatedAt = now
      }
      // Bump updatedAt when content-bearing fields change vs last local copy.
      if let prev = existing[next.id.lowercased()],
         prev.name != next.name
          || prev.triggers != next.triggers
          || prev.content != next.content
          || prev.isEnabled != next.isEnabled
          || prev.pinToToolbar != next.pinToToolbar {
        next.updatedAt = now
      }
      if let prev = existing[next.id.lowercased()] {
        var raw = prev.raw
        raw.merge(next.dictionary()) { _, new in new }
        next.raw = raw
      } else {
        next.raw = next.dictionary()
      }
      return next
    }
    try SnippetLibraryStore.save(mapped)
    Task {
      _ = await KudzuCloudSync.syncNow()
    }
  }

  func ensureSeeded() throws {
    _ = try SnippetLibraryStore.ensureSeeded()
  }

  func getSyncStatus() throws -> SyncStatusInfo {
    Self.toNitro(KudzuCloudSync.status)
  }

  func syncNow() throws -> any Promise<SyncStatusInfo> {
    let promise = Promise___SnippetStore__SyncStatusInfo.pending()
    Task {
      let status = await KudzuCloudSync.syncNow()
      promise.resolve(result: Self.toNitro(status))
    }
    return promise
  }

  private static func toNitro(_ snippet: SnippetLibraryStore.Snippet) -> KudzuSnippet {
    KudzuSnippet(
      id: snippet.id,
      name: snippet.name,
      triggers: snippet.triggers,
      content: snippet.content,
      isEnabled: snippet.isEnabled,
      pinToToolbar: snippet.pinToToolbar,
      createdAt: snippet.createdAt,
      updatedAt: snippet.updatedAt
    )
  }

  private static func fromNitro(_ snippet: KudzuSnippet) -> SnippetLibraryStore.Snippet {
    let raw: [String: Any] = [
      "id": snippet.id,
      "name": snippet.name,
      "triggers": snippet.triggers,
      "content": snippet.content,
      "isEnabled": snippet.isEnabled,
      "pinToToolbar": snippet.pinToToolbar,
      "createdAt": snippet.createdAt,
      "updatedAt": snippet.updatedAt,
    ]
    return SnippetLibraryStore.Snippet(
      id: snippet.id,
      name: snippet.name,
      triggers: snippet.triggers,
      content: snippet.content,
      isEnabled: snippet.isEnabled,
      pinToToolbar: snippet.pinToToolbar,
      createdAt: snippet.createdAt,
      updatedAt: snippet.updatedAt,
      raw: raw
    )
  }

  private static func toNitro(_ status: KudzuCloudSync.Status) -> SyncStatusInfo {
    SyncStatusInfo(
      state: status.state,
      message: status.message,
      lastSyncAt: status.lastSyncAt
    )
  }
}

import Foundation
import SwiftUI

@MainActor
final class SnippetLibraryModel: ObservableObject {
  @Published private(set) var snippets: [SnippetLibraryStore.Snippet] = []
  @Published private(set) var syncStatus = KudzuCloudSync.Status.idle
  @Published private(set) var isSyncing = false
  @Published var errorMessage: String?

  func bootstrap() async {
    do {
      _ = try SnippetLibraryStore.ensureSeeded()
      reload()
    } catch {
      errorMessage = error.localizedDescription
    }
    await sync(reason: "launch")
  }

  func reload() {
    do {
      snippets = try SnippetLibraryStore.load()
      errorMessage = nil
    } catch {
      snippets = []
      errorMessage = error.localizedDescription
    }
  }

  @discardableResult
  func sync(reason _: String) async -> KudzuCloudSync.Status {
    isSyncing = true
    defer { isSyncing = false }
    let status = await KudzuCloudSync.syncNow()
    syncStatus = status
    reload()
    return status
  }

  func save(_ snippet: SnippetLibraryStore.Snippet) throws {
    let now = SnippetLibraryStore.isoNow()
    var next = snippet
    if next.createdAt.isEmpty { next.createdAt = now }
    next.updatedAt = now
    next.raw = next.dictionary()

    var all = try SnippetLibraryStore.load()
    if let index = all.firstIndex(where: { $0.id.caseInsensitiveCompare(next.id) == .orderedSame }) {
      all[index] = next
    } else {
      all.insert(next, at: 0)
    }
    try SnippetLibraryStore.save(all)
    reload()
    Task { await sync(reason: "save") }
  }

  func delete(id: String) throws {
    var all = try SnippetLibraryStore.load()
    all.removeAll { $0.id.caseInsensitiveCompare(id) == .orderedSame }
    try SnippetLibraryStore.save(all)
    reload()
    Task { await sync(reason: "delete") }
  }

  func snippet(id: String?) -> SnippetLibraryStore.Snippet? {
    guard let id else { return nil }
    return snippets.first { $0.id.caseInsensitiveCompare(id) == .orderedSame }
  }
}

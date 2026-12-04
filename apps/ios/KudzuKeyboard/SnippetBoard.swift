import Foundation

@MainActor
final class SnippetBoard: ObservableObject {
  @Published var snippets: [SnippetLibraryStore.Snippet] = []
  @Published var usingFallback = false

  func reload() {
    switch SnippetLibraryStore.loadDetailed() {
    case .shared(let shared):
      snippets = shared
      usingFallback = false
    case .fallback(let fallback, _):
      snippets = fallback
      usingFallback = true
    }
  }
}

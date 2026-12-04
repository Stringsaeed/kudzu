import KeyboardKit

extension KeyboardApp {
  static var kudzu: KeyboardApp {
    .init(
      name: "Kudzu",
      appGroupId: SnippetLibraryStore.appGroupId,
      locales: [.init(identifier: "en_US")]
    )
  }
}

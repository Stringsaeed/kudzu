import SwiftUI

@main
struct KudzuApp: App {
  @StateObject private var library = SnippetLibraryModel()

  var body: some Scene {
    WindowGroup {
      RootTabView()
        .environmentObject(library)
        .tint(KudzuTheme.iris)
        .task {
          await library.bootstrap()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
          Task { await library.sync(reason: "foreground") }
        }
    }
  }
}

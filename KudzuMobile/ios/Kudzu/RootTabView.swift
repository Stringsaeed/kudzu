import SwiftUI

struct RootTabView: View {
  var body: some View {
    TabView {
      NavigationStack {
        SnippetListView()
      }
      .tabItem {
        Label("Snippets", systemImage: "text.badge.plus")
      }

      NavigationStack {
        SetupView()
      }
      .tabItem {
        Label("Setup", systemImage: "keyboard")
      }
    }
  }
}

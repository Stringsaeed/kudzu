import SwiftUI

struct RootTabView: View {
  @Environment(\.colorScheme) private var colorScheme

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
    .tint(KudzuTheme.iris)
    .toolbarBackground(KudzuTheme.paper(for: colorScheme).opacity(0.92), for: .tabBar)
    .toolbarBackground(.visible, for: .tabBar)
  }
}

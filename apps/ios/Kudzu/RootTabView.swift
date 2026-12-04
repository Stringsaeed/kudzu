import SwiftUI
import UIKit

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
    .tint(KudzuTheme.irisMuted)
    .toolbarBackground(KudzuTheme.paper(for: colorScheme).opacity(0.92), for: .tabBar)
    .toolbarBackground(.visible, for: .tabBar)
    .onAppear {
      KudzuTabBarStyle.apply(colorScheme: colorScheme)
    }
    .onChange(of: colorScheme) { _, scheme in
      KudzuTabBarStyle.apply(colorScheme: scheme)
    }
  }
}

enum KudzuTabBarStyle {
  static func apply(colorScheme: ColorScheme) {
    let paper = UIColor(KudzuTheme.paper(for: colorScheme)).withAlphaComponent(0.96)
    let selected = UIColor(KudzuTheme.irisMuted)
    let inactive = UIColor(KudzuTheme.tabInactive)

    let appearance = UITabBarAppearance()
    appearance.configureWithOpaqueBackground()
    appearance.backgroundColor = paper
    appearance.shadowColor = UIColor(KudzuTheme.line(for: colorScheme)).withAlphaComponent(0.55)

    let item = appearance.stackedLayoutAppearance
    item.normal.iconColor = inactive
    item.normal.titleTextAttributes = [
      .foregroundColor: inactive,
      .font: UIFont.systemFont(ofSize: 10, weight: .medium),
    ]
    item.selected.iconColor = selected
    item.selected.titleTextAttributes = [
      .foregroundColor: selected,
      .font: UIFont.systemFont(ofSize: 10, weight: .semibold),
    ]

    appearance.inlineLayoutAppearance = item
    appearance.compactInlineLayoutAppearance = item

    let tabBar = UITabBar.appearance()
    tabBar.standardAppearance = appearance
    tabBar.scrollEdgeAppearance = appearance
    tabBar.tintColor = selected
    tabBar.unselectedItemTintColor = inactive
  }
}

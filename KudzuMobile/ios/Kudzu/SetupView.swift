import SwiftUI

struct SetupView: View {
  @EnvironmentObject private var library: SnippetLibraryModel
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        VStack(alignment: .leading, spacing: 12) {
          KudzuBrandMark()
          Text("Mac snippets, phone keyboard.")
            .font(KudzuTheme.display(26, weight: .medium))
            .foregroundStyle(KudzuTheme.ink(for: colorScheme))
          Text("Kudzu’s custom keyboard expands typed triggers and can open a searchable snippet list. Snippets sync with Mac Kudzu over iCloud.")
            .font(KudzuTheme.body(15))
            .foregroundStyle(KudzuTheme.muted(for: colorScheme))
            .fixedSize(horizontal: false, vertical: true)
        }

        syncCard
        keyboardCard
      }
      .padding(20)
    }
    .kudzuScreenChrome()
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        Text("Setup")
          .font(KudzuTheme.body(17, weight: .semibold))
          .foregroundStyle(KudzuTheme.ink(for: colorScheme))
      }
    }
    .task {
      await library.sync(reason: "setup")
    }
  }

  private var syncCard: some View {
    VStack(alignment: .leading, spacing: 12) {
      Label("iCloud sync", systemImage: "icloud")
        .font(KudzuTheme.body(14, weight: .semibold))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme))
        .labelStyle(.titleAndIcon)
        .symbolRenderingMode(.hierarchical)

      Text(library.isSyncing ? "Syncing…" : library.syncStatus.message)
        .font(KudzuTheme.body(17, weight: .semibold))
        .foregroundStyle(syncColor(library.syncStatus.state))

      if !library.syncStatus.lastSyncAt.isEmpty {
        Text("Last sync \(library.syncStatus.lastSyncAt)")
          .font(KudzuTheme.mono(12))
          .foregroundStyle(KudzuTheme.muted(for: colorScheme))
      }

      Button {
        Task { await library.sync(reason: "manual") }
      } label: {
        Text(library.isSyncing ? "Syncing…" : "Sync now")
      }
      .buttonStyle(KudzuPrimaryButtonStyle())
      .disabled(library.isSyncing)
      .opacity(library.isSyncing ? 0.7 : 1)
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(KudzuCardBackground())
  }

  private var keyboardCard: some View {
    VStack(alignment: .leading, spacing: 16) {
      Label("Keyboard", systemImage: "keyboard")
        .font(KudzuTheme.body(14, weight: .semibold))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme))

      step(
        number: "1",
        title: "Enable the keyboard",
        detail: "Settings → General → Keyboard → Keyboards → Add New Keyboard → Kudzu."
      )
      step(
        number: "2",
        title: "Allow Full Access",
        detail: "Turn on Allow Full Access for Kudzu so the keyboard can read snippets from the app."
      )
      step(
        number: "3",
        title: "Use it",
        detail: "In any text field, long-press the globe key and choose Kudzu. Type a trigger like ;sig, tap a header chip, or open Snippets to search and insert."
      )

      Button("Open Settings") {
        if let url = URL(string: UIApplication.openSettingsURLString) {
          UIApplication.shared.open(url)
        }
      }
      .buttonStyle(KudzuPrimaryButtonStyle())
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(KudzuCardBackground())
  }

  private func step(number: String, title: String, detail: String) -> some View {
    HStack(alignment: .top, spacing: 12) {
      Text(number)
        .font(KudzuTheme.mono(14, weight: .semibold))
        .foregroundStyle(KudzuTheme.paper)
        .frame(width: 28, height: 28)
        .background(Circle().fill(KudzuTheme.iris))

      VStack(alignment: .leading, spacing: 4) {
        Text(title)
          .font(KudzuTheme.body(16, weight: .semibold))
          .foregroundStyle(KudzuTheme.ink(for: colorScheme))
        Text(detail)
          .font(KudzuTheme.body(14))
          .foregroundStyle(KudzuTheme.muted(for: colorScheme))
          .fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  private func syncColor(_ state: String) -> Color {
    switch state {
    case "upToDate": return KudzuTheme.leaf
    case "syncing", "idle": return KudzuTheme.muted(for: colorScheme)
    case "noAccount": return KudzuTheme.warning
    case "error", "unavailable", "needsUpdate": return KudzuTheme.danger
    default: return KudzuTheme.muted(for: colorScheme)
    }
  }
}

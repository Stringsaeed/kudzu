import SwiftUI

struct SetupView: View {
  @EnvironmentObject private var library: SnippetLibraryModel

  var body: some View {
    List {
      Section {
        Text("Kudzu’s custom keyboard expands typed triggers and can open a searchable snippet list. Snippets sync with Mac Kudzu over iCloud.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .listRowBackground(Color.clear)
      }

      Section("iCloud sync") {
        Text(library.isSyncing ? "Syncing…" : library.syncStatus.message)
          .foregroundStyle(syncColor(library.syncStatus.state))
        if !library.syncStatus.lastSyncAt.isEmpty {
          Text("Last sync \(library.syncStatus.lastSyncAt)")
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        Button {
          Task { await library.sync(reason: "manual") }
        } label: {
          Text(library.isSyncing ? "Syncing…" : "Sync now")
        }
        .disabled(library.isSyncing)
      }

      Section("Keyboard") {
        labeled("1. Enable the keyboard") {
          Text("Settings → General → Keyboard → Keyboards → Add New Keyboard → Kudzu.")
        }
        labeled("2. Allow Full Access") {
          Text("Turn on Allow Full Access for Kudzu so the keyboard can read snippets from the app.")
        }
        labeled("3. Use it") {
          Text("In any text field, long-press the globe key and choose Kudzu. Type a trigger like ;sig, tap a header chip, or open Snippets to search and insert. Pin chips from a snippet’s editor.")
        }
        Button("Open Settings") {
          if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
          }
        }
      }
    }
    .navigationTitle("Setup")
    .task {
      await library.sync(reason: "setup")
    }
  }

  @ViewBuilder
  private func labeled(_ title: String, @ViewBuilder content: () -> some View) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.headline)
      content()
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
    .padding(.vertical, 4)
  }

  private func syncColor(_ state: String) -> Color {
    switch state {
    case "upToDate": return .accentColor
    case "syncing", "idle": return .secondary
    case "noAccount": return .orange
    case "error", "unavailable", "needsUpdate": return .red
    default: return .secondary
    }
  }
}

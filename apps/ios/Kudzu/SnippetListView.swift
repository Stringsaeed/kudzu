import SwiftUI

struct SnippetListView: View {
  @EnvironmentObject private var library: SnippetLibraryModel
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 20) {
        brandHero

        if let errorMessage = library.errorMessage {
          statusBanner(errorMessage, tone: .danger)
        }

        if library.snippets.isEmpty {
          emptyState
        } else {
          LazyVStack(spacing: 10) {
            ForEach(library.snippets, id: \.id) { snippet in
              NavigationLink(value: snippet.id) {
                SnippetRow(snippet: snippet)
              }
              .buttonStyle(.plain)
              .contextMenu {
                Button(role: .destructive) {
                  try? library.delete(id: snippet.id)
                } label: {
                  Label("Delete", systemImage: "trash")
                }
              }
            }
          }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 8)
      .padding(.bottom, 28)
    }
    .kudzuScreenChrome()
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .principal) {
        KudzuBrandMark(compact: true)
      }
      ToolbarItem(placement: .primaryAction) {
        NavigationLink {
          SnippetEditorView(snippetId: nil)
        } label: {
          Image(systemName: "plus")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(KudzuTheme.iris)
            .accessibilityLabel("Add snippet")
        }
      }
    }
    .navigationDestination(for: String.self) { id in
      SnippetEditorView(snippetId: id)
    }
    .refreshable {
      await library.sync(reason: "pull")
    }
  }

  private var brandHero: some View {
    VStack(alignment: .leading, spacing: 10) {
      (Text("Text that is ")
        .foregroundColor(KudzuTheme.ink(for: colorScheme))
        + Text("worth repeating.")
        .foregroundColor(KudzuTheme.iris))
        .font(KudzuTheme.display(28, weight: .medium))

      Text("Shared with the Kudzu keyboard. Type a trigger, tap a header chip, or search in Snippets mode.")
        .font(KudzuTheme.body(15))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme))
        .fixedSize(horizontal: false, vertical: true)
    }
    .padding(.top, 4)
  }

  private var emptyState: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("No snippets yet")
        .font(KudzuTheme.display(20, weight: .semibold))
        .foregroundStyle(KudzuTheme.ink(for: colorScheme))
      Text("Add one and it shows up in the keyboard — sync included when iCloud is signed in.")
        .font(KudzuTheme.body(15))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme))
      NavigationLink {
        SnippetEditorView(snippetId: nil)
      } label: {
        Text("Add snippet")
      }
      .buttonStyle(KudzuPrimaryButtonStyle())
      .padding(.top, 4)
    }
    .padding(18)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(KudzuCardBackground())
  }

  private func statusBanner(_ message: String, tone: BannerTone) -> some View {
    Text(message)
      .font(KudzuTheme.body(14, weight: .medium))
      .foregroundStyle(tone == .danger ? KudzuTheme.danger : KudzuTheme.ink(for: colorScheme))
      .padding(14)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(tone == .danger ? KudzuTheme.danger.opacity(0.12) : KudzuTheme.irisSoft.opacity(0.7))
      )
  }

  private enum BannerTone {
    case danger, info
  }
}

private struct SnippetRow: View {
  let snippet: SnippetLibraryStore.Snippet
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(alignment: .top, spacing: 12) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(alignment: .firstTextBaseline) {
          Text(snippet.name.isEmpty ? (snippet.triggers.first ?? "Untitled") : snippet.name)
            .font(KudzuTheme.body(17, weight: .semibold))
            .foregroundStyle(KudzuTheme.ink(for: colorScheme))
            .lineLimit(1)
          Spacer(minLength: 8)
          Text(snippet.isEnabled ? "On" : "Off")
            .font(KudzuTheme.mono(12, weight: .medium))
            .foregroundStyle(snippet.isEnabled ? KudzuTheme.leaf : KudzuTheme.muted(for: colorScheme))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
              Capsule(style: .continuous)
                .fill(snippet.isEnabled ? KudzuTheme.leaf.opacity(0.16) : KudzuTheme.line(for: colorScheme).opacity(0.55))
            )
        }

        Text(triggerLine)
          .font(KudzuTheme.mono(13))
          .foregroundStyle(KudzuTheme.iris.opacity(0.9))
          .lineLimit(1)

        Text(snippet.content.replacingOccurrences(of: "\n", with: " "))
          .font(KudzuTheme.body(14))
          .foregroundStyle(KudzuTheme.muted(for: colorScheme))
          .lineLimit(2)
      }

      Image(systemName: "chevron.right")
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme).opacity(0.7))
        .padding(.top, 4)
    }
    .padding(16)
    .background(KudzuCardBackground())
  }

  private var triggerLine: String {
    let triggers = snippet.triggers.joined(separator: ", ")
    let base = triggers.isEmpty ? "No trigger" : triggers
    return snippet.pinToToolbar ? "\(base) · Header" : base
  }
}

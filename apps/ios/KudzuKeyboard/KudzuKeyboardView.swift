import KeyboardKit
import SwiftUI

struct KudzuKeyboardView: View {
  let services: Keyboard.Services
  let state: Keyboard.State
  @ObservedObject var board: SnippetBoard
  let onSelectSnippet: (SnippetLibraryStore.Snippet) -> Void

  @EnvironmentObject private var keyboardContext: KeyboardContext
  @State private var showSnippets = false
  @State private var searchQuery = ""

  private var enabledSnippets: [SnippetLibraryStore.Snippet] {
    let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let base = board.snippets.filter(\.isEnabled)
    guard !query.isEmpty else { return base }
    return base.filter { snippet in
      if snippet.name.lowercased().contains(query) { return true }
      if snippet.content.lowercased().contains(query) { return true }
      return snippet.triggers.contains { $0.lowercased().contains(query) }
    }
  }

  private var pinnedSnippets: [SnippetLibraryStore.Snippet] {
    board.snippets.filter { $0.isEnabled && $0.pinToToolbar }
  }

  var body: some View {
    KeyboardView(
      layout: kudzuLayout,
      state: state,
      services: services,
      buttonContent: { $0.view },
      buttonView: { $0.view },
      collapsedView: { $0.view },
      emojiKeyboard: { $0.view },
      toolbar: { _ in
        Keyboard.Toolbar {
          HStack(spacing: 8) {
            if board.usingFallback || !keyboardContext.hasFullAccess {
              Text("Full Access needed")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.orange)
                .lineLimit(1)
            } else if pinnedSnippets.isEmpty {
              Text(statusTitle)
                .font(.system(size: 12, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(red: 0.196, green: 0.333, blue: 0.906)) // Kudzu iris
                .lineLimit(1)
            } else {
              ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                  ForEach(pinnedSnippets, id: \.id) { snippet in
                    Button {
                      onSelectSnippet(snippet)
                    } label: {
                      Text(chipTitle(for: snippet))
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Color(red: 0.741, green: 0.784, blue: 0.682).opacity(0.45)) // sage
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                  }
                }
              }
            }

            Spacer(minLength: 6)

            Button(showSnippets ? "Keyboard" : "Snippets") {
              showSnippets.toggle()
            }
            .font(.system(size: 13, weight: .semibold))
          }
          .padding(.horizontal, 10)
        }
      }
    )
    .keyboardCalloutActions { params in
      if case .character(let char) = params.action, char == ";" {
        return .init(characters: ";:")
      }
      return params.standardActions(for: keyboardContext)
    }
    .overlay {
      if showSnippets {
        snippetsPanel
          .transition(.move(edge: .bottom).combined(with: .opacity))
      }
    }
    .animation(.easeInOut(duration: 0.2), value: showSnippets)
  }

  /// Alphabetic layout with a `;` trigger key beside Return (long-press for `:`).
  private var kudzuLayout: KeyboardLayout {
    var layout = services.layoutService.keyboardLayout(for: keyboardContext)
    guard keyboardContext.keyboardType == .alphabetic else { return layout }

    let hasTrigger = layout.itemRows.contains { row in
      row.contains { item in
        if case .character(let char) = item.action {
          return char == ";" || char == ":"
        }
        return false
      }
    }
    guard !hasTrigger else { return layout }

    let trigger = layout.createIdealItem(
      for: .character(";"),
      width: .inputPercentage(1.15)
    )

    if let lastRowIndex = layout.itemRows.indices.last,
       let primaryItem = layout.itemRows[lastRowIndex].last(where: {
         if case .primary = $0.action { return true }
         return false
       }) {
      layout.itemRows.insert(trigger, before: primaryItem.action, inRow: lastRowIndex)
    } else {
      layout.itemRows.insert(trigger, after: .space)
    }
    return layout
  }

  private var statusTitle: String {
    "Kudzu · \(board.snippets.filter(\.isEnabled).count)"
  }

  private func chipTitle(for snippet: SnippetLibraryStore.Snippet) -> String {
    let raw = snippet.name.isEmpty ? (snippet.triggers.first ?? "Snippet") : snippet.name
    if raw.count <= 14 { return raw }
    return String(raw.prefix(13)) + "…"
  }

  private var snippetsPanel: some View {
    VStack(spacing: 0) {
      HStack {
        Text("Snippets")
          .font(.system(size: 15, weight: .semibold))
        Spacer()
        Button("Done") { showSnippets = false }
          .font(.system(size: 14, weight: .semibold))
      }
      .padding(.horizontal, 12)
      .padding(.vertical, 8)

      TextField("Search snippets", text: $searchQuery)
        .textFieldStyle(.roundedBorder)
        .padding(.horizontal, 12)
        .padding(.bottom, 8)

      List {
        if enabledSnippets.isEmpty {
          Text("No snippets yet")
            .foregroundStyle(.secondary)
        } else {
          ForEach(enabledSnippets, id: \.id) { snippet in
            Button {
              onSelectSnippet(snippet)
              showSnippets = false
            } label: {
              VStack(alignment: .leading, spacing: 2) {
                HStack {
                  Text(snippet.name.isEmpty ? (snippet.triggers.first ?? "Snippet") : snippet.name)
                    .foregroundStyle(.primary)
                  if snippet.pinToToolbar {
                    Text("Header")
                      .font(.caption2.weight(.semibold))
                      .foregroundStyle(.secondary)
                      .padding(.horizontal, 6)
                      .padding(.vertical, 2)
                      .background(Color(UIColor.tertiarySystemFill))
                      .clipShape(Capsule())
                  }
                }
                Text(secondaryLine(for: snippet))
                  .font(.caption)
                  .foregroundStyle(.secondary)
                  .lineLimit(1)
              }
            }
          }
        }
      }
      .listStyle(.plain)
    }
    .background(Color(UIColor.systemBackground))
  }

  private func secondaryLine(for snippet: SnippetLibraryStore.Snippet) -> String {
    let trigger = snippet.triggers.joined(separator: ", ")
    let preview = snippet.content.replacingOccurrences(of: "\n", with: " ")
    return trigger.isEmpty ? preview : "\(trigger) · \(preview)"
  }
}

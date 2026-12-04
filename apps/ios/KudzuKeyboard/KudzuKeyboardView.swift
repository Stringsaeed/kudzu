import KeyboardKit
import SwiftUI

struct KudzuKeyboardView: View {
  let services: Keyboard.Services
  let state: Keyboard.State
  @ObservedObject var board: SnippetBoard
  let onSelectSnippet: (SnippetLibraryStore.Snippet) -> Void

  @EnvironmentObject private var keyboardContext: KeyboardContext
  @Environment(\.colorScheme) private var colorScheme
  @State private var showSnippets = false

  private var enabledSnippets: [SnippetLibraryStore.Snippet] {
    board.snippets.filter(\.isEnabled)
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
                .font(KudzuBrand.body(12, weight: .semibold))
                .foregroundStyle(KudzuBrand.warning)
                .lineLimit(1)
            } else if pinnedSnippets.isEmpty {
              Text(statusTitle)
                .font(KudzuBrand.body(12, weight: .semibold))
                .foregroundStyle(KudzuBrand.irisMuted)
                .lineLimit(1)
            } else {
              ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                  ForEach(pinnedSnippets, id: \.id) { snippet in
                    Button {
                      onSelectSnippet(snippet)
                    } label: {
                      Text(chipTitle(for: snippet))
                        .font(KudzuBrand.body(13, weight: .semibold))
                        .foregroundStyle(KudzuBrand.ink)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(KudzuBrand.sage.opacity(0.5))
                        .clipShape(Capsule(style: .continuous))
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
            .font(KudzuBrand.body(13, weight: .semibold))
            .foregroundStyle(KudzuBrand.iris)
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
    "Kudzu · \(enabledSnippets.count)"
  }

  private func chipTitle(for snippet: SnippetLibraryStore.Snippet) -> String {
    let raw = snippet.name.isEmpty ? (snippet.triggers.first ?? "Snippet") : snippet.name
    if raw.count <= 14 { return raw }
    return String(raw.prefix(13)) + "…"
  }

  private var snippetsPanel: some View {
    VStack(spacing: 0) {
      HStack(alignment: .center) {
        Text("Snippets")
          .font(KudzuBrand.body(16, weight: .semibold))
          .foregroundStyle(KudzuBrand.ink(for: colorScheme))
        Spacer()
        Button("Done") { showSnippets = false }
          .font(KudzuBrand.body(14, weight: .semibold))
          .foregroundStyle(KudzuBrand.iris)
      }
      .padding(.horizontal, 14)
      .padding(.top, 12)
      .padding(.bottom, 10)

      if enabledSnippets.isEmpty {
        Text("No snippets yet — add some in the Kudzu app.")
          .font(KudzuBrand.body(14))
          .foregroundStyle(KudzuBrand.muted(for: colorScheme))
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.horizontal, 14)
          .padding(.bottom, 16)
      } else {
        ScrollView {
          LazyVStack(spacing: 8) {
            ForEach(enabledSnippets, id: \.id) { snippet in
              Button {
                onSelectSnippet(snippet)
                showSnippets = false
              } label: {
                snippetCard(snippet)
              }
              .buttonStyle(.plain)
            }
          }
          .padding(.horizontal, 12)
          .padding(.bottom, 14)
        }
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .background {
      ZStack {
        KudzuBrand.paper(for: colorScheme)
        RadialGradient(
          colors: [
            KudzuBrand.sage(for: colorScheme).opacity(colorScheme == .dark ? 0.45 : 0.55),
            KudzuBrand.citrus.opacity(colorScheme == .dark ? 0.08 : 0.22),
            .clear,
          ],
          center: .topLeading,
          startRadius: 8,
          endRadius: 220
        )
      }
      .ignoresSafeArea()
    }
  }

  private func snippetCard(_ snippet: SnippetLibraryStore.Snippet) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Text(snippet.name.isEmpty ? (snippet.triggers.first ?? "Snippet") : snippet.name)
          .font(KudzuBrand.body(15, weight: .semibold))
          .foregroundStyle(KudzuBrand.ink(for: colorScheme))
          .lineLimit(1)
        Spacer(minLength: 4)
        if snippet.pinToToolbar {
          Text("Header")
            .font(KudzuBrand.body(10, weight: .semibold))
            .foregroundStyle(KudzuBrand.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(KudzuBrand.sage.opacity(0.45))
            .clipShape(Capsule(style: .continuous))
        }
      }

      if !snippet.triggers.isEmpty {
        Text(snippet.triggers.joined(separator: ", "))
          .font(KudzuBrand.mono(12, weight: .medium))
          .foregroundStyle(KudzuBrand.iris.opacity(0.95))
          .lineLimit(1)
      }

      Text(snippet.content.replacingOccurrences(of: "\n", with: " "))
        .font(KudzuBrand.body(13))
        .foregroundStyle(KudzuBrand.muted(for: colorScheme))
        .lineLimit(2)
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 10)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .fill(KudzuBrand.paper(for: colorScheme).opacity(colorScheme == .dark ? 0.5 : 0.9))
        .overlay(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(KudzuBrand.line(for: colorScheme).opacity(0.9), lineWidth: 1)
        )
        .shadow(color: KudzuBrand.ink.opacity(0.06), radius: 6, y: 2)
    )
  }
}

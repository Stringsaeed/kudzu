import SwiftUI

struct SnippetEditorView: View {
  @EnvironmentObject private var library: SnippetLibraryModel
  @Environment(\.dismiss) private var dismiss
  @Environment(\.colorScheme) private var colorScheme

  let snippetId: String?

  @State private var name = ""
  @State private var triggersText = ";"
  @State private var content = ""
  @State private var isEnabled = true
  @State private var pinToToolbar = false
  @State private var createdAt = ""
  @State private var error: String?

  private var isNew: Bool { snippetId == nil }

  private var headerTitle: String {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    if !trimmed.isEmpty { return trimmed }
    let firstTrigger = parseTriggers(triggersText).first
    if let firstTrigger, !firstTrigger.isEmpty { return firstTrigger }
    return isNew ? "New snippet" : "Snippet"
  }

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        fieldBlock(title: "Name", footnote: nil) {
          TextField("Signature", text: $name)
            .font(KudzuTheme.body(17))
            .foregroundStyle(KudzuTheme.ink(for: colorScheme))
        }

        fieldBlock(
          title: "Triggers",
          footnote: "Comma-separated, e.g. ;sig, ;signature"
        ) {
          TextField(";sig, ;signature", text: $triggersText, axis: .vertical)
            .font(KudzuTheme.mono(16))
            .foregroundStyle(KudzuTheme.ink(for: colorScheme))
            .lineLimit(2...4)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
        }

        fieldBlock(title: "Expansion", footnote: nil) {
          TextField("Best regards,", text: $content, axis: .vertical)
            .font(KudzuTheme.body(17))
            .foregroundStyle(KudzuTheme.ink(for: colorScheme))
            .lineLimit(6...12)
        }

        VStack(spacing: 0) {
          toggleRow("Enabled", isOn: $isEnabled)
          Divider().overlay(KudzuTheme.line(for: colorScheme))
          toggleRow("On keyboard header", isOn: $pinToToolbar)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(KudzuCardBackground())

        Text("Pinned snippets appear as one-tap expansion chips above the keys.")
          .font(KudzuTheme.body(13))
          .foregroundStyle(KudzuTheme.muted(for: colorScheme))
          .padding(.horizontal, 4)

        if let error {
          Text(error)
            .font(KudzuTheme.body(14, weight: .medium))
            .foregroundStyle(KudzuTheme.danger)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
              RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(KudzuTheme.danger.opacity(0.12))
            )
        }
      }
      .padding(20)
    }
    .kudzuScreenChrome()
    .navigationTitle(headerTitle)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if !isNew {
        ToolbarItem(placement: .destructiveAction) {
          Button("Delete", role: .destructive) {
            deleteSnippet()
          }
          .foregroundStyle(KudzuTheme.danger)
        }
      }
      ToolbarItem(placement: .confirmationAction) {
        Button("Save") { save() }
          .font(KudzuTheme.body(16, weight: .semibold))
          .foregroundStyle(KudzuTheme.iris)
      }
    }
    .onAppear(perform: load)
  }

  private func fieldBlock(
    title: String,
    footnote: String?,
    @ViewBuilder content: () -> some View
  ) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(title)
        .font(KudzuTheme.body(13, weight: .semibold))
        .foregroundStyle(KudzuTheme.muted(for: colorScheme))
        .textCase(.uppercase)
        .tracking(0.6)

      content()
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(KudzuTheme.paper(for: colorScheme).opacity(colorScheme == .dark ? 0.4 : 0.72))
            .overlay(
              RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(KudzuTheme.line(for: colorScheme), lineWidth: 1)
            )
            .shadow(color: KudzuTheme.ink.opacity(0.04), radius: 2, y: 1)
        )

      if let footnote {
        Text(footnote)
          .font(KudzuTheme.body(13))
          .foregroundStyle(KudzuTheme.muted(for: colorScheme))
      }
    }
  }

  private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
    Toggle(isOn: isOn) {
      Text(title)
        .font(KudzuTheme.body(16, weight: .medium))
        .foregroundStyle(KudzuTheme.ink(for: colorScheme))
    }
    .tint(KudzuTheme.iris)
    .padding(.vertical, 10)
  }

  private func load() {
    guard let existing = library.snippet(id: snippetId) else {
      createdAt = SnippetLibraryStore.isoNow()
      return
    }
    name = existing.name
    triggersText = existing.triggers.joined(separator: ", ")
    content = existing.content
    isEnabled = existing.isEnabled
    pinToToolbar = existing.pinToToolbar
    createdAt = existing.createdAt
  }

  private func parseTriggers(_ value: String) -> [String] {
    value
      .split(whereSeparator: { $0 == "," || $0 == "|" || $0 == "\n" })
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }
  }

  private func save() {
    let triggers = parseTriggers(triggersText)
    if triggers.isEmpty {
      error = "Add at least one trigger, e.g. ;sig"
      return
    }
    if content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      error = "Expansion content cannot be empty"
      return
    }

    let id = snippetId ?? UUID().uuidString.lowercased()
    let now = SnippetLibraryStore.isoNow()
    let snippet = SnippetLibraryStore.Snippet(
      id: id,
      name: name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        ? triggers[0]
        : name.trimmingCharacters(in: .whitespacesAndNewlines),
      triggers: triggers,
      content: content,
      isEnabled: isEnabled,
      pinToToolbar: pinToToolbar,
      createdAt: createdAt.isEmpty ? now : createdAt,
      updatedAt: now,
      raw: [:]
    )

    do {
      try library.save(snippet)
      dismiss()
    } catch {
      self.error = error.localizedDescription
    }
  }

  private func deleteSnippet() {
    guard let snippetId else {
      dismiss()
      return
    }
    do {
      try library.delete(id: snippetId)
      dismiss()
    } catch {
      self.error = error.localizedDescription
    }
  }
}

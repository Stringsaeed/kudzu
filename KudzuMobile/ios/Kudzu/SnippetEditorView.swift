import SwiftUI

struct SnippetEditorView: View {
  @EnvironmentObject private var library: SnippetLibraryModel
  @Environment(\.dismiss) private var dismiss

  let snippetId: String?

  @State private var name = ""
  @State private var triggersText = ";"
  @State private var content = ""
  @State private var isEnabled = true
  @State private var pinToToolbar = false
  @State private var createdAt = ""
  @State private var error: String?

  private var isNew: Bool { snippetId == nil }

  var body: some View {
    Form {
      Section("Name") {
        TextField("Signature", text: $name)
      }

      Section {
        TextField(";sig, ;signature", text: $triggersText, axis: .vertical)
          .lineLimit(2...4)
      } header: {
        Text("Triggers")
      } footer: {
        Text("Comma-separated, e.g. ;sig, ;signature")
      }

      Section("Expansion") {
        TextField("Best regards,", text: $content, axis: .vertical)
          .lineLimit(6...12)
      }

      Section {
        Toggle("Enabled", isOn: $isEnabled)
        Toggle("On keyboard header", isOn: $pinToToolbar)
      } footer: {
        Text("Pinned snippets appear as one-tap expansion chips above the keys.")
      }

      if let error {
        Section {
          Text(error).foregroundStyle(.red)
        }
      }

      Section {
        Button("Save snippet") {
          save()
        }
        if !isNew {
          Button("Delete", role: .destructive) {
            deleteSnippet()
          }
        }
      }
    }
    .navigationTitle(isNew ? "New snippet" : "Edit snippet")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear(perform: load)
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

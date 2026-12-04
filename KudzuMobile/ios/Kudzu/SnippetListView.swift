import SwiftUI

struct SnippetListView: View {
  @EnvironmentObject private var library: SnippetLibraryModel
  @State private var path = NavigationPath()

  var body: some View {
    List {
      Section {
        Text("Shared with the Kudzu keyboard. Type a trigger, tap a header chip, or search in Snippets mode.")
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .listRowBackground(Color.clear)
          .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
      }

      if let errorMessage = library.errorMessage {
        Section {
          Text(errorMessage)
            .foregroundStyle(.red)
        }
      }

      if library.snippets.isEmpty {
        Section {
          Text("No snippets yet. Tap Add to create one.")
            .foregroundStyle(.secondary)
        }
      } else {
        Section {
          ForEach(library.snippets, id: \.id) { snippet in
            NavigationLink(value: snippet.id) {
              SnippetRow(snippet: snippet)
            }
          }
          .onDelete(perform: delete)
        }
      }
    }
    .navigationTitle("Snippets")
    .navigationDestination(for: String.self) { id in
      SnippetEditorView(snippetId: id)
    }
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        NavigationLink {
          SnippetEditorView(snippetId: nil)
        } label: {
          Text("Add")
        }
      }
    }
    .refreshable {
      await library.sync(reason: "pull")
    }
  }

  private func delete(at offsets: IndexSet) {
    for index in offsets {
      let id = library.snippets[index].id
      try? library.delete(id: id)
    }
  }
}

private struct SnippetRow: View {
  let snippet: SnippetLibraryStore.Snippet

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(snippet.name.isEmpty ? (snippet.triggers.first ?? "Untitled") : snippet.name)
          .font(.headline)
        Spacer()
        Text(snippet.isEnabled ? "On" : "Off")
          .font(.subheadline)
          .foregroundStyle(snippet.isEnabled ? Color.accentColor : .secondary)
      }
      Text(triggerLine)
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(1)
      Text(snippet.content.replacingOccurrences(of: "\n", with: " "))
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .lineLimit(2)
    }
    .padding(.vertical, 2)
  }

  private var triggerLine: String {
    let triggers = snippet.triggers.joined(separator: ", ")
    let base = triggers.isEmpty ? "No trigger" : triggers
    return snippet.pinToToolbar ? "\(base) · Header" : base
  }
}

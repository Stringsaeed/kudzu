import KeyboardKit
import UIKit

/// Expands snippet triggers after KeyboardKit inserts text.
final class KudzuActionHandler: KeyboardAction.StandardActionHandler {
  private var typedBuffer = ""
  private var snippets: [SnippetLibraryStore.Snippet] = []

  func updateSnippets(_ snippets: [SnippetLibraryStore.Snippet]) {
    self.snippets = snippets
  }

  override func handle(
    _ gesture: Keyboard.Gesture,
    on action: KeyboardAction,
    replaced: Bool
  ) {
    super.handle(gesture, on: action, replaced: replaced)

    switch gesture {
    case .release:
      switch action {
      case .character(let char), .characterMargin(let char):
        appendToBuffer(char)
        expandIfNeeded()
      case .emoji(let emoji):
        appendToBuffer(emoji.char)
        expandIfNeeded()
      case .space:
        appendToBuffer(" ")
        expandIfNeeded()
      case .primary, .urlDomain:
        typedBuffer = ""
      case .text(let text):
        appendToBuffer(text)
        expandIfNeeded()
      default:
        break
      }
    case .press, .repeatPress:
      if case .backspace = action {
        if !typedBuffer.isEmpty {
          typedBuffer.removeLast()
        }
      }
    default:
      break
    }
  }

  private func appendToBuffer(_ text: String) {
    typedBuffer.append(contentsOf: text)
    if typedBuffer.count > 64 {
      typedBuffer = String(typedBuffer.suffix(64))
    }
  }

  private func expandIfNeeded() {
    guard let match = TriggerMatcher.match(buffer: typedBuffer, snippets: snippets) else {
      return
    }
    for _ in 0..<match.trigger.count {
      keyboardController?.deleteBackward()
    }
    keyboardController?.insertText(match.snippet.content)
    if typedBuffer.count >= match.trigger.count {
      typedBuffer.removeLast(match.trigger.count)
    } else {
      typedBuffer = ""
    }
    appendToBuffer(match.snippet.content)
  }
}

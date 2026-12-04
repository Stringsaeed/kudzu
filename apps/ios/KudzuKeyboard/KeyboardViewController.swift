import KeyboardKit
import SwiftUI
import UIKit

final class KeyboardViewController: KeyboardInputViewController {
  private let snippetBoard = SnippetBoard()
  private weak var actionHandler: KudzuActionHandler?

  override func viewDidLoad() {
    super.viewDidLoad()

    setup(for: .kudzu) { [weak self] result in
      guard let self else { return }
      switch result {
      case .success:
        let handler = KudzuActionHandler(controller: self)
        self.services.actionHandler = handler
        self.actionHandler = handler
        self.reloadSnippets()
      case .failure(let error):
        NSLog("KudzuKeyboard setup failed: \(error)")
      }
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    reloadSnippets()
  }

  override func viewWillSetupKeyboardView() {
    setupKeyboardView { [weak self] controller in
      KudzuKeyboardView(
        services: controller.services,
        state: controller.state,
        board: self?.snippetBoard ?? SnippetBoard(),
        onSelectSnippet: { [weak self] snippet in
          self?.insertSnippet(snippet)
        }
      )
    }
  }

  private func reloadSnippets() {
    snippetBoard.reload()
    actionHandler?.updateSnippets(snippetBoard.snippets)
  }

  private func insertSnippet(_ snippet: SnippetLibraryStore.Snippet) {
    textDocumentProxy.insertText(snippet.content)
  }
}

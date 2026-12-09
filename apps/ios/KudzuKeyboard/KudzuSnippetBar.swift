import UIKit

/// Header chips and the Snippets button. Not on the key-repeat path.
final class KudzuSnippetBar: UIView {
  var onSnippets: (() -> Void)?
  var onChip: ((KeyboardSnippet) -> Void)?

  private let status = UILabel()
  private let scroll = UIScrollView()
  private let stack = UIStackView()
  private let snippetsButton = UIButton(type: .system)
  private var chipIDs: [String] = []
  private var dark = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    status.font = KudzuPalette.roundedFont(size: 12, weight: .semibold)
    status.translatesAutoresizingMaskIntoConstraints = false
    addSubview(status)

    scroll.showsHorizontalScrollIndicator = false
    scroll.delaysContentTouches = false
    scroll.canCancelContentTouches = true
    scroll.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scroll)

    stack.axis = .horizontal
    stack.spacing = 6
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)

    snippetsButton.addAction(UIAction { [weak self] _ in self?.onSnippets?() }, for: .touchUpInside)
    snippetsButton.translatesAutoresizingMaskIntoConstraints = false
    snippetsButton.setContentCompressionResistancePriority(.required, for: .horizontal)
    snippetsButton.setContentHuggingPriority(.required, for: .horizontal)
    addSubview(snippetsButton)

    NSLayoutConstraint.activate([
      status.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 10),
      status.centerYAnchor.constraint(equalTo: centerYAnchor),
      status.trailingAnchor.constraint(lessThanOrEqualTo: snippetsButton.leadingAnchor, constant: -8),

      scroll.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
      scroll.trailingAnchor.constraint(equalTo: snippetsButton.leadingAnchor, constant: -6),
      scroll.topAnchor.constraint(equalTo: topAnchor, constant: 6),
      scroll.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6),

      stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
      stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
      stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
      stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
      stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),

      snippetsButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -10),
      snippetsButton.centerYAnchor.constraint(equalTo: centerYAnchor),
    ])
  }

  required init?(coder: NSCoder) { nil }

  func update(pinned: [KeyboardSnippet], enabledCount: Int, needsFullAccess: Bool, dark: Bool) {
    let themeChanged = dark != self.dark
    self.dark = dark
    backgroundColor = KudzuPalette.board(dark: dark)
    snippetsButton.setTitle("Snippets", for: .normal)
    snippetsButton.titleLabel?.font = KudzuPalette.roundedFont(size: 13, weight: .semibold)
    snippetsButton.setTitleColor(KudzuPalette.iris, for: .normal)

    if needsFullAccess {
      status.text = "Full Access needed"
      status.textColor = KudzuPalette.warning
      status.isHidden = false
      scroll.isHidden = true
      chipIDs = []
      stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
      return
    }

    if pinned.isEmpty {
      status.text = "Kudzu · \(enabledCount)"
      status.textColor = KudzuPalette.irisMuted
      status.isHidden = false
      scroll.isHidden = true
      chipIDs = []
      stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
      return
    }

    status.isHidden = true
    scroll.isHidden = false
    let ids = pinned.map { "\($0.id)\t\($0.chipTitle)" }
    guard ids != chipIDs || themeChanged else { return }
    chipIDs = ids
    stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
    for snippet in pinned {
      let button = UIButton(type: .system)
      var config = UIButton.Configuration.plain()
      config.title = snippet.chipTitle
      let chip = KudzuKeyStyle.face(.special, dark: dark, pressed: false)
      config.baseForegroundColor = chip.legend
      config.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10)
      config.background.backgroundColor = chip.top
      config.background.cornerRadius = KudzuKeyStyle.cornerRadius
      config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
        var outgoing = incoming
        outgoing.font = KudzuPalette.roundedFont(size: 13, weight: .semibold)
        return outgoing
      }
      button.configuration = config
      button.addAction(UIAction { [weak self] _ in self?.onChip?(snippet) }, for: .touchUpInside)
      stack.addArrangedSubview(button)
    }
  }
}

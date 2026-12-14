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
    backgroundColor = .clear
    isOpaque = false
    status.font = .systemFont(ofSize: 16, weight: .regular)
    status.translatesAutoresizingMaskIntoConstraints = false
    addSubview(status)

    scroll.showsHorizontalScrollIndicator = false
    scroll.delaysContentTouches = false
    scroll.canCancelContentTouches = true
    scroll.translatesAutoresizingMaskIntoConstraints = false
    addSubview(scroll)

    stack.axis = .horizontal
    stack.spacing = 0
    stack.alignment = .center
    stack.translatesAutoresizingMaskIntoConstraints = false
    scroll.addSubview(stack)

    snippetsButton.addAction(UIAction { [weak self] _ in self?.onSnippets?() }, for: .touchUpInside)
    snippetsButton.translatesAutoresizingMaskIntoConstraints = false
    snippetsButton.accessibilityLabel = "Snippets"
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
      snippetsButton.widthAnchor.constraint(equalToConstant: 32),
      snippetsButton.heightAnchor.constraint(equalToConstant: 32),
    ])
  }

  required init?(coder: NSCoder) { nil }

  func update(pinned: [KeyboardSnippet], enabledCount: Int, needsFullAccess: Bool, dark: Bool) {
    let themeChanged = dark != self.dark
    self.dark = dark
    backgroundColor = .clear
    isOpaque = false
    var button = UIButton.Configuration.plain()
    button.image = UIImage(
      systemName: "square.grid.2x2",
      withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
    )
    button.baseForegroundColor = KudzuKeyStyle.actionGlyph(dark: dark)
    button.background.backgroundColor = KudzuKeyStyle.actionFill(dark: dark)
    button.background.cornerRadius = 16
    button.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)
    snippetsButton.configuration = button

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
      status.textColor = KudzuKeyStyle.secondaryText(dark: dark)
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
    for (index, snippet) in pinned.enumerated() {
      let button = UIButton(type: .system)
      var config = UIButton.Configuration.plain()
      config.title = snippet.chipTitle
      config.baseForegroundColor = KudzuKeyStyle.chipText(dark: dark)
      config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 14, bottom: 6, trailing: 14)
      config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
        var outgoing = incoming
        outgoing.font = .systemFont(ofSize: 17, weight: .regular)
        return outgoing
      }
      button.configuration = config
      button.addAction(UIAction { [weak self] _ in self?.onChip?(snippet) }, for: .touchUpInside)
      stack.addArrangedSubview(button)
      if index < pinned.count - 1 {
        let rule = UIView()
        rule.backgroundColor = KudzuKeyStyle.hairline(dark: dark)
        rule.translatesAutoresizingMaskIntoConstraints = false
        rule.widthAnchor.constraint(equalToConstant: 1).isActive = true
        rule.heightAnchor.constraint(equalToConstant: 18).isActive = true
        stack.addArrangedSubview(rule)
      }
    }
  }
}

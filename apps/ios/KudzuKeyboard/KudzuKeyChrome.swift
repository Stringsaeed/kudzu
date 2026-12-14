import UIKit

struct KudzuKeyChrome: Equatable {
  var popupText: String?
  var popupFrame: KudzuRect?
  var alternates: [String]
  var alternateIndex: Int
  var alternateFrame: KudzuRect?

  static let empty = KudzuKeyChrome(
    popupText: nil, popupFrame: nil, alternates: [], alternateIndex: 0, alternateFrame: nil
  )

  var isEmpty: Bool { popupText == nil && alternates.isEmpty }
}

/// One bubble for the key under the finger. Not part of the key image.
final class KudzuPopupView: UIView {
  private let label = UILabel()

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isHidden = true
    layer.cornerRadius = KudzuKeyStyle.popupRadius
    clipsToBounds = true
    label.textAlignment = .center
    label.font = .systemFont(ofSize: 32, weight: .regular)
    label.translatesAutoresizingMaskIntoConstraints = false
    addSubview(label)
    NSLayoutConstraint.activate([
      label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 4),
      label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
      label.centerYAnchor.constraint(equalTo: centerYAnchor, constant: -2),
    ])
  }

  required init?(coder: NSCoder) { nil }

  func show(_ text: String, dark: Bool) {
    label.text = text
    label.textColor = KudzuKeyStyle.popupText(dark: dark)
    backgroundColor = KudzuKeyStyle.popupFill(dark: dark)
    isHidden = false
  }
}

/// Alternate characters for a held key. Touches pass through to the key plane,
/// which already owns the finger.
final class KudzuAlternateBar: UIView {
  private var labels: [UILabel] = []
  private var options: [String] = []
  private var selected = 0
  private var dark = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    isUserInteractionEnabled = false
    isHidden = true
    layer.cornerRadius = KudzuKeyStyle.popupRadius
    clipsToBounds = true
  }

  required init?(coder: NSCoder) { nil }

  func show(options: [String], selected: Int, dark: Bool) {
    let same = options == self.options && dark == self.dark
    self.options = options
    self.selected = selected
    self.dark = dark
    if !same || labels.count != options.count {
      labels.forEach { $0.removeFromSuperview() }
      labels = options.map { text in
        let label = UILabel()
        label.text = text
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 22, weight: .regular)
        label.layer.cornerRadius = 8
        label.clipsToBounds = true
        addSubview(label)
        return label
      }
    }
    applySelection()
    isHidden = options.isEmpty
    setNeedsLayout()
  }

  private func applySelection() {
    backgroundColor = dark ? KudzuKeyStyle.popupFill(dark: true) : KudzuPalette.specialFill(dark: false)
    for (index, label) in labels.enumerated() {
      let on = index == selected
      label.textColor = KudzuKeyStyle.popupText(dark: dark)
      label.backgroundColor = on
        ? (dark ? UIColor(white: 1, alpha: 0.16) : UIColor(white: 1, alpha: 1))
        : .clear
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    guard !labels.isEmpty else { return }
    let width = bounds.width / CGFloat(labels.count)
    for (index, label) in labels.enumerated() {
      label.frame = CGRect(x: CGFloat(index) * width, y: 0, width: width, height: bounds.height)
    }
  }
}

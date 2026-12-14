import UIKit

/// Snippet list, built the first time it opens so launch does not pay for a table.
/// The background stays clear so the system keyboard material shows through.
final class KudzuSnippetPanel: UIView, UITableViewDataSource, UITableViewDelegate {
  var onSelect: ((KeyboardSnippet) -> Void)?
  var onClose: (() -> Void)?

  private let titleLabel = UILabel()
  private let doneButton = UIButton(type: .system)
  private let rule = UIView()
  private let emptyLabel = UILabel()
  private let table = UITableView(frame: .zero, style: .plain)
  private var snippets: [KeyboardSnippet] = []
  private var dark = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    backgroundColor = .clear
    isOpaque = false

    titleLabel.text = "Snippets"
    titleLabel.font = .systemFont(ofSize: 17, weight: .semibold)
    titleLabel.translatesAutoresizingMaskIntoConstraints = false
    addSubview(titleLabel)

    doneButton.setTitle("Done", for: .normal)
    doneButton.titleLabel?.font = .systemFont(ofSize: 17, weight: .regular)
    doneButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
    doneButton.translatesAutoresizingMaskIntoConstraints = false
    addSubview(doneButton)

    rule.translatesAutoresizingMaskIntoConstraints = false
    addSubview(rule)

    emptyLabel.text = "No snippets yet. Add some in the Kudzu app."
    emptyLabel.font = .systemFont(ofSize: 15, weight: .regular)
    emptyLabel.numberOfLines = 0
    emptyLabel.translatesAutoresizingMaskIntoConstraints = false
    addSubview(emptyLabel)

    table.dataSource = self
    table.delegate = self
    table.backgroundColor = .clear
    table.isOpaque = false
    table.backgroundView = nil
    table.delaysContentTouches = false
    table.separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)
    table.separatorInsetReference = .fromCellEdges
    table.sectionHeaderTopPadding = 0
    table.contentInsetAdjustmentBehavior = .never
    table.insetsContentViewsToSafeArea = false
    table.cellLayoutMarginsFollowReadableWidth = false
    table.rowHeight = SnippetCell.rowHeight
    table.tableFooterView = UIView(frame: .zero)
    table.register(SnippetCell.self, forCellReuseIdentifier: SnippetCell.reuseID)
    table.translatesAutoresizingMaskIntoConstraints = false
    addSubview(table)
    bringSubviewToFront(rule)

    let guide = safeAreaLayoutGuide
    NSLayoutConstraint.activate([
      titleLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
      titleLabel.topAnchor.constraint(equalTo: topAnchor),
      titleLabel.heightAnchor.constraint(equalToConstant: 44),
      doneButton.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
      doneButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
      doneButton.leadingAnchor.constraint(greaterThanOrEqualTo: titleLabel.trailingAnchor, constant: 12),

      rule.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
      rule.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
      rule.bottomAnchor.constraint(equalTo: titleLabel.bottomAnchor),
      rule.heightAnchor.constraint(equalToConstant: 1),

      emptyLabel.leadingAnchor.constraint(equalTo: guide.leadingAnchor, constant: 16),
      emptyLabel.trailingAnchor.constraint(equalTo: guide.trailingAnchor, constant: -16),
      emptyLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 12),

      table.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
      table.trailingAnchor.constraint(equalTo: guide.trailingAnchor),
      table.topAnchor.constraint(equalTo: titleLabel.bottomAnchor),
      table.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
    ])
  }

  required init?(coder: NSCoder) { nil }

  func show(snippets: [KeyboardSnippet], dark: Bool) {
    self.snippets = snippets
    self.dark = dark
    applyColors()
    emptyLabel.isHidden = !snippets.isEmpty
    table.isHidden = snippets.isEmpty
    table.reloadData()
    isHidden = false
    accessibilityViewIsModal = true
  }

  func reload(snippets: [KeyboardSnippet], dark: Bool) {
    guard !isHidden else { return }
    show(snippets: snippets, dark: dark)
  }

  private func applyColors() {
    backgroundColor = .clear
    isOpaque = false
    titleLabel.textColor = KudzuKeyStyle.chipText(dark: dark)
    doneButton.setTitleColor(KudzuKeyStyle.chipText(dark: dark), for: .normal)
    doneButton.tintColor = KudzuKeyStyle.chipText(dark: dark)
    emptyLabel.textColor = KudzuKeyStyle.secondaryText(dark: dark)
    rule.backgroundColor = KudzuKeyStyle.hairline(dark: dark)
    table.backgroundColor = .clear
    table.separatorColor = KudzuKeyStyle.hairline(dark: dark)
  }

  func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
    snippets.count
  }

  func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
    guard let cell = tableView.dequeueReusableCell(
      withIdentifier: SnippetCell.reuseID, for: indexPath
    ) as? SnippetCell else {
      return UITableViewCell()
    }
    cell.fill(snippets[indexPath.row], dark: dark)
    return cell
  }

  func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
    tableView.deselectRow(at: indexPath, animated: false)
    onSelect?(snippets[indexPath.row])
  }

  #if PREVIEW_TOOL
  func renderForPreview(scale: CGFloat, selectedRow: Int) -> UIImage {
    setNeedsLayout()
    layoutIfNeeded()
    table.reloadData()
    table.layoutIfNeeded()
    for cell in table.visibleCells {
      cell.layoutIfNeeded()
    }
    backgroundColor = .clear
    layer.backgroundColor = UIColor.clear.cgColor
    table.backgroundColor = .clear
    table.layer.backgroundColor = UIColor.clear.cgColor
    if snippets.indices.contains(selectedRow) {
      let path = IndexPath(row: selectedRow, section: 0)
      table.selectRow(at: path, animated: false, scrollPosition: .none)
      if let cell = table.cellForRow(at: path) as? SnippetCell {
        cell.setSelected(true, animated: false)
        cell.layoutIfNeeded()
      }
    }
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
    return renderer.image { context in
      layer.render(in: context.cgContext)
    }
  }
  #endif
}

private final class SnippetCell: UITableViewCell {
  static let reuseID = "snippet"
  static let rowHeight: CGFloat = 56

  private let nameLabel = UILabel()
  private let pin = UIImageView()
  private let previewLabel = UILabel()
  private let highlight = UIView()
  private var dark = false

  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    selectionStyle = .none
    backgroundColor = .clear
    contentView.backgroundColor = .clear
    isOpaque = false
    contentView.isOpaque = false
    preservesSuperviewLayoutMargins = false
    directionalLayoutMargins = .zero
    contentView.directionalLayoutMargins = .zero
    separatorInset = UIEdgeInsets(top: 0, left: 16, bottom: 0, right: 0)

    highlight.isUserInteractionEnabled = false
    highlight.isHidden = true
    highlight.layer.cornerRadius = KudzuKeyStyle.cornerRadius
    contentView.addSubview(highlight)

    nameLabel.font = .systemFont(ofSize: 17, weight: .regular)
    nameLabel.backgroundColor = .clear
    nameLabel.isOpaque = false
    pin.image = UIImage(
      systemName: "pin",
      withConfiguration: UIImage.SymbolConfiguration(pointSize: 12, weight: .regular)
    )
    pin.contentMode = .scaleAspectFit
    pin.backgroundColor = .clear
    pin.isOpaque = false
    pin.setContentHuggingPriority(.required, for: .horizontal)
    pin.setContentCompressionResistancePriority(.required, for: .horizontal)
    previewLabel.font = .systemFont(ofSize: 15, weight: .regular)
    previewLabel.backgroundColor = .clear
    previewLabel.isOpaque = false
    previewLabel.numberOfLines = 1
    previewLabel.lineBreakMode = .byTruncatingTail

    let header = UIStackView(arrangedSubviews: [nameLabel, pin])
    header.axis = .horizontal
    header.spacing = 6
    header.alignment = .center
    nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let column = UIStackView(arrangedSubviews: [header, previewLabel])
    column.axis = .vertical
    column.spacing = 2
    column.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(column)
    NSLayoutConstraint.activate([
      pin.widthAnchor.constraint(equalToConstant: 14),
      pin.heightAnchor.constraint(equalToConstant: 14),
      column.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 16),
      column.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -16),
      column.centerYAnchor.constraint(equalTo: contentView.centerYAnchor),
    ])
  }

  required init?(coder: NSCoder) { nil }

  override func layoutSubviews() {
    super.layoutSubviews()
    highlight.frame = contentView.bounds.insetBy(dx: 8, dy: 4)
  }

  override func setHighlighted(_ highlighted: Bool, animated: Bool) {
    super.setHighlighted(highlighted, animated: animated)
    applyPressed()
  }

  override func setSelected(_ selected: Bool, animated: Bool) {
    super.setSelected(selected, animated: animated)
    applyPressed()
  }

  override func prepareForReuse() {
    super.prepareForReuse()
    highlight.isHidden = true
  }

  func fill(_ snippet: KeyboardSnippet, dark: Bool) {
    self.dark = dark
    let named = !snippet.name.isEmpty
    nameLabel.text = named ? snippet.name : (snippet.triggers.first ?? "Snippet")
    nameLabel.textColor = KudzuKeyStyle.chipText(dark: dark)
    pin.isHidden = !snippet.pinToToolbar
    pin.tintColor = KudzuKeyStyle.secondaryText(dark: dark)
    previewLabel.text = previewLine(snippet, named: named)
    previewLabel.isHidden = previewLabel.text?.isEmpty != false
    previewLabel.textColor = KudzuKeyStyle.secondaryText(dark: dark)
    backgroundColor = .clear
    contentView.backgroundColor = .clear
    applyPressed()
  }

  private func previewLine(_ snippet: KeyboardSnippet, named: Bool) -> String {
    let body = snippet.content
      .replacingOccurrences(of: "\n", with: " ")
      .replacingOccurrences(of: "  ", with: " ")
    guard named, let trigger = snippet.triggers.first, !trigger.isEmpty else { return body }
    if body.isEmpty { return trigger }
    return "\(trigger)  \(body)"
  }

  private func applyPressed() {
    highlight.backgroundColor = KudzuPalette.iris.withAlphaComponent(dark ? 0.45 : 0.28)
    highlight.isHidden = !(isHighlighted || isSelected)
  }
}

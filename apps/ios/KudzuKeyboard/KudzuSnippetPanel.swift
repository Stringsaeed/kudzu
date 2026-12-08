import UIKit

/// Snippet list, built the first time it opens so launch does not pay for a table.
final class KudzuSnippetPanel: UIView, UITableViewDataSource, UITableViewDelegate {
  var onSelect: ((KeyboardSnippet) -> Void)?
  var onClose: (() -> Void)?

  private let titleLabel = UILabel()
  private let doneButton = UIButton(type: .system)
  private let emptyLabel = UILabel()
  private let table = UITableView(frame: .zero, style: .plain)
  private var snippets: [KeyboardSnippet] = []
  private var dark = false

  override init(frame: CGRect) {
    super.init(frame: frame)
    titleLabel.text = "Snippets"
    titleLabel.font = KudzuPalette.roundedFont(size: 16, weight: .semibold)
    titleLabel.translatesAutoresizingMaskIntoConstraints = false
    addSubview(titleLabel)

    doneButton.setTitle("Done", for: .normal)
    doneButton.titleLabel?.font = KudzuPalette.roundedFont(size: 14, weight: .semibold)
    doneButton.addAction(UIAction { [weak self] _ in self?.onClose?() }, for: .touchUpInside)
    doneButton.translatesAutoresizingMaskIntoConstraints = false
    addSubview(doneButton)

    emptyLabel.text = "No snippets yet. Add some in the Kudzu app."
    emptyLabel.font = KudzuPalette.roundedFont(size: 14, weight: .regular)
    emptyLabel.numberOfLines = 0
    emptyLabel.translatesAutoresizingMaskIntoConstraints = false
    addSubview(emptyLabel)

    table.dataSource = self
    table.delegate = self
    table.delaysContentTouches = false
    table.separatorInset = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
    table.rowHeight = UITableView.automaticDimension
    table.estimatedRowHeight = 72
    table.register(SnippetCell.self, forCellReuseIdentifier: SnippetCell.reuseID)
    table.translatesAutoresizingMaskIntoConstraints = false
    addSubview(table)

    NSLayoutConstraint.activate([
      titleLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      titleLabel.topAnchor.constraint(equalTo: topAnchor, constant: 12),
      doneButton.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      doneButton.centerYAnchor.constraint(equalTo: titleLabel.centerYAnchor),
      emptyLabel.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 14),
      emptyLabel.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -14),
      emptyLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 16),
      table.leadingAnchor.constraint(equalTo: leadingAnchor),
      table.trailingAnchor.constraint(equalTo: trailingAnchor),
      table.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
      table.bottomAnchor.constraint(equalTo: bottomAnchor),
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
    backgroundColor = KudzuPalette.paper(dark: dark)
    titleLabel.textColor = KudzuPalette.ink(dark: dark)
    doneButton.setTitleColor(KudzuPalette.iris, for: .normal)
    emptyLabel.textColor = KudzuPalette.muted(dark: dark)
    table.backgroundColor = .clear
    table.separatorColor = KudzuPalette.line(dark: dark)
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
}

private final class SnippetCell: UITableViewCell {
  static let reuseID = "snippet"

  private let nameLabel = UILabel()
  private let pinLabel = UILabel()
  private let triggerLabel = UILabel()
  private let bodyLabel = UILabel()

  override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
    super.init(style: style, reuseIdentifier: reuseIdentifier)
    selectionStyle = .default
    backgroundColor = .clear
    nameLabel.font = KudzuPalette.roundedFont(size: 15, weight: .semibold)
    pinLabel.font = KudzuPalette.roundedFont(size: 10, weight: .semibold)
    pinLabel.text = "Header"
    triggerLabel.font = .monospacedSystemFont(ofSize: 12, weight: .medium)
    bodyLabel.font = KudzuPalette.roundedFont(size: 13, weight: .regular)
    bodyLabel.numberOfLines = 2
    let header = UIStackView(arrangedSubviews: [nameLabel, pinLabel])
    header.axis = .horizontal
    header.spacing = 8
    header.alignment = .center
    nameLabel.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    pinLabel.setContentHuggingPriority(.required, for: .horizontal)
    let column = UIStackView(arrangedSubviews: [header, triggerLabel, bodyLabel])
    column.axis = .vertical
    column.spacing = 3
    column.translatesAutoresizingMaskIntoConstraints = false
    contentView.addSubview(column)
    NSLayoutConstraint.activate([
      column.leadingAnchor.constraint(equalTo: contentView.leadingAnchor, constant: 14),
      column.trailingAnchor.constraint(equalTo: contentView.trailingAnchor, constant: -14),
      column.topAnchor.constraint(equalTo: contentView.topAnchor, constant: 10),
      column.bottomAnchor.constraint(equalTo: contentView.bottomAnchor, constant: -10),
    ])
  }

  required init?(coder: NSCoder) { nil }

  func fill(_ snippet: KeyboardSnippet, dark: Bool) {
    let title = snippet.name.isEmpty ? (snippet.triggers.first ?? "Snippet") : snippet.name
    nameLabel.text = title
    nameLabel.textColor = KudzuPalette.ink(dark: dark)
    pinLabel.isHidden = !snippet.pinToToolbar
    pinLabel.textColor = KudzuPalette.ink(dark: false)
    pinLabel.backgroundColor = KudzuPalette.sage.withAlphaComponent(0.55)
    triggerLabel.text = snippet.triggers.joined(separator: ", ")
    triggerLabel.isHidden = snippet.triggers.isEmpty
    triggerLabel.textColor = KudzuPalette.iris
    bodyLabel.text = snippet.content.replacingOccurrences(of: "\n", with: " ")
    bodyLabel.textColor = KudzuPalette.muted(dark: dark)
    backgroundColor = KudzuPalette.paper(dark: dark).withAlphaComponent(dark ? 0.5 : 0.9)
  }
}

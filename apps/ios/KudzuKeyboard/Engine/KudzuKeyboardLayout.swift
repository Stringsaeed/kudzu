import Foundation

enum KudzuKeyboardLayout {
  struct Input: Equatable {
    var width: Double
    var height: Double
    var board: KudzuBoard
    var field: KudzuFieldKind
    var uppercase: Bool
    var shiftLocked: Bool
    var showsGlobe: Bool
    var showsDismiss: Bool
    var returnLabel: String
    var decimalSeparator: String
    var insetLeft: Double = 0
    var insetRight: Double = 0
  }

  /// Height of the key plane alone. The suggestion row sits above it.
  /// Compact is a phone in landscape. Pad is iPad.
  ///
  /// iOS already reserves space above the input view, and on Face ID phones
  /// a globe and dictation strip below it. This height is only the caps,
  /// the row gaps, and a small edge equal to the side margin.
  static func planeHeight(compact: Bool, pad: Bool) -> Double {
    if pad { return 259 }
    if compact { return 162 }
    return 187
  }

  static func keys(_ input: Input) -> [KudzuKey] {
    guard input.width > 40, input.height > 40 else { return [] }
    switch input.board {
    case .numberPad, .decimalPad:
      return pad(input)
    case .letters, .numbers, .symbols:
      return alphabetic(input)
    }
  }

  // MARK: - Rows

  private static func alphabetic(_ input: Input) -> [KudzuKey] {
    let m = metrics(input)
    let left = input.insetLeft + m.side
    let right = input.width - input.insetRight - m.side
    let keyH = m.keyH
    let gapX = m.gapX
    let gapY = m.gapY
    let padY = m.padY
    let specs = rows(input)
    var placed: [KudzuKey] = []
    var nextID = 0
    let letterWidth = (right - left - gapX * 9) / 10

    for (row, line) in specs.enumerated() {
      let y = padY + Double(row) * (keyH + gapY)
      let rowLeft: Double
      let rowRight: Double
      if input.board == .letters, row == 1 {
        let indent = (letterWidth + gapX) / 2
        rowLeft = left + indent
        rowRight = right - indent
      } else {
        rowLeft = left
        rowRight = right
      }
      let rects = frames(
        weights: line.map(\.weight),
        y: y,
        height: keyH,
        left: rowLeft,
        right: rowRight,
        gap: gapX
      )
      for (spec, rect) in zip(line, rects) {
        placed.append(makeKey(id: nextID, row: row, spec: spec.kind, rect: rect, input: input))
        nextID += 1
      }
    }
    return withHits(placed, width: input.width, height: input.height)
  }

  private struct Weighted {
    var kind: Kind
    var weight: Double
  }

  private enum Kind {
    case letter(Character)
    case symbol(String)
    case space
    case `return`
    case backspace
    case shift
    case board(KudzuBoard, String)
    case globe
    case dismiss
    case semicolon
  }

  private static func rows(_ input: Input) -> [[Weighted]] {
    switch input.board {
    case .letters:
      return [
        letters("qwertyuiop", weight: 1),
        letters("asdfghjkl", weight: 1),
        [Weighted(kind: .shift, weight: 1.5)]
          + letters("zxcvbnm", weight: 1)
          + [Weighted(kind: .backspace, weight: 1.5)],
        bottom(input),
      ]
    case .numbers:
      return [
        symbols("1234567890"),
        symbols("-/:;()$&@\""),
        [Weighted(kind: .board(.symbols, "#+="), weight: 1.35)]
          + symbols(".,?!'", weight: 1)
          + [Weighted(kind: .backspace, weight: 1.35)],
        pageBottom(input, back: .letters, label: "ABC"),
      ]
    case .symbols:
      return [
        symbols("[]{}#%^*+="),
        symbols("_\\|~<>€£¥•"),
        [Weighted(kind: .board(.numbers, "123"), weight: 1.35)]
          + symbols(".,?!'", weight: 1)
          + [Weighted(kind: .backspace, weight: 1.35)],
        pageBottom(input, back: .letters, label: "ABC"),
      ]
    case .numberPad, .decimalPad:
      return []
    }
  }

  private static func letters(_ string: String, weight: Double) -> [Weighted] {
    string.map { Weighted(kind: .letter($0), weight: weight) }
  }

  private static func symbols(_ string: String, weight: Double = 1) -> [Weighted] {
    string.map { Weighted(kind: .symbol(String($0)), weight: weight) }
  }

  private static func bottom(_ input: Input) -> [Weighted] {
    var row: [Weighted] = [Weighted(kind: .board(.numbers, "123"), weight: 1.35)]
    if input.showsGlobe { row.append(Weighted(kind: .globe, weight: 1.15)) }
    switch input.field {
    case .email:
      row.append(Weighted(kind: .semicolon, weight: 1.05))
      row.append(Weighted(kind: .space, weight: 3.4))
      row.append(Weighted(kind: .symbol("@"), weight: 1.05))
      row.append(Weighted(kind: .symbol("."), weight: 1.05))
    case .url:
      row.append(Weighted(kind: .semicolon, weight: 1.05))
      row.append(Weighted(kind: .space, weight: 3.4))
      row.append(Weighted(kind: .symbol("/"), weight: 1.05))
      row.append(Weighted(kind: .symbol("."), weight: 1.05))
    case .webSearch:
      row.append(Weighted(kind: .semicolon, weight: 1.05))
      row.append(Weighted(kind: .space, weight: 4.2))
      row.append(Weighted(kind: .symbol("."), weight: 1.05))
    default:
      row.append(Weighted(kind: .space, weight: 4.6))
      row.append(Weighted(kind: .semicolon, weight: 1.15))
    }
    row.append(Weighted(kind: .return, weight: 1.85))
    if input.showsDismiss { row.append(Weighted(kind: .dismiss, weight: 1.15)) }
    return row
  }

  private static func pageBottom(_ input: Input, back: KudzuBoard, label: String) -> [Weighted] {
    var row: [Weighted] = [Weighted(kind: .board(back, label), weight: 1.45)]
    if input.showsGlobe { row.append(Weighted(kind: .globe, weight: 1.15)) }
    row.append(Weighted(kind: .space, weight: 4.8))
    row.append(Weighted(kind: .return, weight: 1.9))
    if input.showsDismiss { row.append(Weighted(kind: .dismiss, weight: 1.15)) }
    return row
  }

  // MARK: - Number pad

  private static func pad(_ input: Input) -> [KudzuKey] {
    let m = metrics(input)
    let gapX = m.gapX
    let gapY = m.gapY
    let side = m.side + input.insetLeft
    let rightInset = m.side + input.insetRight
    let padY = m.padY
    let keyH = m.keyH
    let columns = 3
    let inner = input.width - side - rightInset
    let keyW = (inner - gapX * Double(columns - 1)) / Double(columns)
    let digits = ["1", "2", "3", "4", "5", "6", "7", "8", "9"]
    var keys: [KudzuKey] = []
    for index in 0..<9 {
      let column = index % columns
      let row = index / columns
      let rect = KudzuRect(
        x: side + Double(column) * (keyW + gapX),
        y: padY + Double(row) * (keyH + gapY),
        width: keyW,
        height: keyH
      )
      keys.append(
        textKey(id: index, row: row, label: digits[index], rect: rect, alternates: alternates(for: digits[index]))
      )
    }
    let y = padY + 3 * (keyH + gapY)
    let separator = input.decimalSeparator.isEmpty ? "." : input.decimalSeparator
    var bottom: [Kind] = []
    if input.board == .decimalPad { bottom.append(.symbol(separator)) }
    if input.showsGlobe { bottom.append(.globe) }
    bottom.append(.symbol("0"))
    bottom.append(.backspace)
    let bottomGap = gapX
    let bottomW = (inner - bottomGap * Double(bottom.count - 1)) / Double(bottom.count)
    for (column, spec) in bottom.enumerated() {
      let rect = KudzuRect(
        x: side + Double(column) * (bottomW + bottomGap),
        y: y,
        width: bottomW,
        height: keyH
      )
      keys.append(makeKey(id: keys.count, row: 3, spec: spec, rect: rect, input: input))
    }
    return withHits(keys, width: input.width, height: input.height)
  }

  private struct Metrics {
    var gapX: Double
    var gapY: Double
    var padY: Double
    var side: Double
    var keyH: Double
  }

  /// Phone letter keys stay near 36pt so they stay close to square.
  /// Top and bottom edges match the side margin. Leftover height is not
  /// parked under the bottom row: the controller asks for `planeHeight`,
  /// which already fits these caps.
  private static func metrics(_ input: Input, rows: Int = 4) -> Metrics {
    let compact = input.height < 170 || input.width < 340
    let gapX = compact ? 5.0 : 6.0
    let gapY = compact ? 6.0 : 11.0
    let side = compact ? 3.0 : 5.0
    let edge = side
    let rowsD = Double(rows)
    let gaps = gapY * (rowsD - 1)
    if compact {
      let keyH = max(8, (input.height - edge * 2 - gaps) / rowsD)
      return Metrics(gapX: gapX, gapY: gapY, padY: edge, side: side, keyH: keyH)
    }
    let preferred: Double = (input.width >= 680 && input.height >= 240) ? 54 : 36
    let available = input.height - edge * 2 - gaps
    let keyH = min(preferred, max(8, available / rowsD))
    return Metrics(gapX: gapX, gapY: gapY, padY: edge, side: side, keyH: keyH)
  }

  // MARK: - Key construction

  private static func frames(
    weights: [Double],
    y: Double,
    height: Double,
    left: Double,
    right: Double,
    gap: Double
  ) -> [KudzuRect] {
    guard !weights.isEmpty else { return [] }
    let gaps = gap * Double(weights.count - 1)
    let free = max(0, right - left - gaps)
    let total = weights.reduce(0, +)
    var x = left
    return weights.map { weight in
      let width = total > 0 ? free * (weight / total) : 0
      let rect = KudzuRect(x: x, y: y, width: width, height: height)
      x += width + gap
      return rect
    }
  }

  private static func makeKey(
    id: Int,
    row: Int,
    spec: Kind,
    rect: KudzuRect,
    input: Input
  ) -> KudzuKey {
    switch spec {
    case .letter(let character):
      return letterKey(id: id, row: row, character: character, rect: rect, upper: input.uppercase)
    case .symbol(let symbol):
      return textKey(id: id, row: row, label: symbol, rect: rect, alternates: alternates(for: symbol))
    case .semicolon:
      let primary = input.uppercase ? ":" : ";"
      let other = input.uppercase ? ";" : ":"
      return textKey(id: id, row: row, label: primary, rect: rect, alternates: [primary, other], accent: true)
    case .space:
      return textKey(
        id: id, row: row, label: "space", rect: rect, alternates: [" "], popup: "", special: false
      )
    case .return:
      return textKey(
        id: id, row: row, label: input.returnLabel, rect: rect,
        alternates: ["\n"], popup: "", special: true
      )
    case .backspace:
      return plain(id: id, row: row, role: .backspace, label: "⌫", rect: rect, special: true)
    case .shift:
      return plain(
        id: id, row: row, role: .shift,
        label: input.shiftLocked ? "⇪" : "⇧",
        rect: rect, special: true, lit: input.uppercase
      )
    case .board(let board, let label):
      return plain(id: id, row: row, role: .board(board), label: label, rect: rect, special: true)
    case .globe:
      return plain(id: id, row: row, role: .nextKeyboard, label: "", rect: rect, special: true)
    case .dismiss:
      return plain(id: id, row: row, role: .dismiss, label: "⌄", rect: rect, special: true)
    }
  }

  private static func letterKey(
    id: Int,
    row: Int,
    character: Character,
    rect: KudzuRect,
    upper: Bool
  ) -> KudzuKey {
    let lower = String(character)
    let shown = upper ? lower.uppercased() : lower
    var alts = (letterAlternates[character] ?? [lower]).map { item in
      upper ? item.uppercased() : item
    }
    alts.removeAll { $0.count != 1 }
    if alts.first != shown {
      alts.removeAll { $0 == shown }
      alts.insert(shown, at: 0)
    }
    if alts.isEmpty { alts = [shown] }
    if character == "s", !upper { alts.append("ß") }
    return textKey(id: id, row: row, label: shown, rect: rect, alternates: alts)
  }

  private static func textKey(
    id: Int,
    row: Int,
    label: String,
    rect: KudzuRect,
    alternates: [String],
    popup: String? = nil,
    special: Bool = false,
    accent: Bool = false
  ) -> KudzuKey {
    let primary = alternates.first ?? label
    let bubble = popup ?? (primary == " " || primary == "\n" ? "" : primary)
    return KudzuKey(
      id: id, row: row, role: .text, label: label, popup: bubble,
      alternates: alternates.isEmpty ? [primary] : alternates,
      frame: rect, hit: rect, special: special, accent: accent, lit: false
    )
  }

  private static func plain(
    id: Int,
    row: Int,
    role: KudzuKeyRole,
    label: String,
    rect: KudzuRect,
    special: Bool,
    lit: Bool = false
  ) -> KudzuKey {
    KudzuKey(
      id: id, row: row, role: role, label: label, popup: "", alternates: [],
      frame: rect, hit: rect, special: special, accent: false, lit: lit
    )
  }

  private static let letterAlternates: [Character: [String]] = [
    "a": ["a", "à", "á", "â", "ä", "æ", "ã", "å", "ā"],
    "c": ["c", "ç", "ć", "č"],
    "e": ["e", "è", "é", "ê", "ë", "ē", "ė", "ę"],
    "i": ["i", "ì", "í", "î", "ï", "ī", "į"],
    "l": ["l", "ł"],
    "n": ["n", "ñ", "ń"],
    "o": ["o", "ò", "ó", "ô", "ö", "œ", "õ", "ō"],
    "s": ["s", "ś", "š"],
    "u": ["u", "ù", "ú", "û", "ü", "ū"],
    "y": ["y", "ÿ"],
    "z": ["z", "ž", "ź", "ż"],
  ]

  private static func alternates(for symbol: String) -> [String] {
    let map: [String: [String]] = [
      "-": ["-", "\u{2013}", "\u{2014}", "\u{2022}"],
      "/": ["/", "\\"],
      "$": ["$", "€", "£", "¥", "₩", "¢"],
      "&": ["&", "§"],
      "\"": ["\"", "“", "”", "„"],
      "'": ["'", "‘", "’", "‚"],
      ".": [".", "…"],
      "?": ["?", "¿"],
      "!": ["!", "¡"],
      "%": ["%", "‰"],
      "=": ["=", "≠", "≈"],
      "0": ["0", "°"],
    ]
    return map[symbol] ?? [symbol]
  }

  // MARK: - Hit targets

  /// Gaps and the margin around the board belong to the nearest key, so a
  /// tap between caps still lands. The drawn cap stays `frame`.
  static func withHits(_ keys: [KudzuKey], width: Double, height: Double) -> [KudzuKey] {
    var result = keys
    let rows = Set(result.map(\.row))
    for row in rows {
      let indices = result.indices
        .filter { result[$0].row == row }
        .sorted { result[$0].frame.x < result[$1].frame.x }
      for (position, index) in indices.enumerated() {
        let frame = result[index].frame
        let leftBound: Double
        if position == 0 {
          leftBound = 0
        } else {
          let previous = result[indices[position - 1]].frame
          leftBound = (previous.maxX + frame.x) / 2
        }
        let rightBound: Double
        if position == indices.count - 1 {
          rightBound = width
        } else {
          let next = result[indices[position + 1]].frame
          rightBound = (frame.maxX + next.x) / 2
        }
        result[index].hit = KudzuRect(
          x: leftBound, y: frame.y, width: max(0, rightBound - leftBound), height: frame.height
        )
      }
    }
    let orderedRows = rows.sorted()
    for row in orderedRows {
      let above = orderedRows.last { $0 < row }
      let below = orderedRows.first { $0 > row }
      for index in result.indices where result[index].row == row {
        var hit = result[index].hit
        let frame = result[index].frame
        if let above, let neighbor = nearest(in: above, to: frame, keys: result) {
          let mid = (result[neighbor].frame.maxY + frame.y) / 2
          hit.height += hit.y - mid
          hit.y = mid
        } else {
          hit.height += hit.y
          hit.y = 0
        }
        if let below, let neighbor = nearest(in: below, to: frame, keys: result) {
          let mid = (frame.maxY + result[neighbor].frame.y) / 2
          hit.height = mid - hit.y
        } else {
          hit.height = height - hit.y
        }
        result[index].hit = hit
      }
    }
    return result
  }

  private static func nearest(in row: Int, to frame: KudzuRect, keys: [KudzuKey]) -> Int? {
    var best: (index: Int, distance: Double)?
    for index in keys.indices where keys[index].row == row {
      let other = keys[index].frame
      let overlaps = other.x <= frame.maxX && other.maxX >= frame.x
      guard overlaps else { continue }
      let distance = abs(other.midX - frame.midX)
      if best == nil || distance < best!.distance {
        best = (index, distance)
      }
    }
    return best?.index
  }

  static func hitTest(_ keys: [KudzuKey], _ point: KudzuPoint) -> KudzuKey? {
    var best: (key: KudzuKey, distance: Double)?
    for key in keys where key.hit.contains(point) {
      let dx = point.x - key.frame.midX
      let dy = point.y - key.frame.midY
      let distance = dx * dx + dy * dy
      if best == nil || distance < best!.distance {
        best = (key, distance)
      }
    }
    return best?.key
  }
}

import Foundation

struct KudzuPoint: Equatable {
  var x: Double
  var y: Double

  static let zero = KudzuPoint(x: 0, y: 0)
}

struct KudzuRect: Equatable {
  var x: Double
  var y: Double
  var width: Double
  var height: Double

  var midX: Double { x + width / 2 }
  var midY: Double { y + height / 2 }
  var maxX: Double { x + width }
  var maxY: Double { y + height }

  func contains(_ point: KudzuPoint) -> Bool {
    point.x >= x && point.y >= y && point.x <= maxX && point.y <= maxY
  }

  func intersects(_ other: KudzuRect) -> Bool {
    x <= other.maxX && maxX >= other.x && y <= other.maxY && maxY >= other.y
  }
}

func kudzuDistance(_ a: KudzuPoint, _ b: KudzuPoint) -> Double {
  let dx = a.x - b.x
  let dy = a.y - b.y
  return (dx * dx + dy * dy).squareRoot()
}

enum KudzuBoard: Equatable {
  case letters
  case numbers
  case symbols
  case numberPad
  case decimalPad
}

enum KudzuFieldKind: Equatable {
  case text
  case email
  case url
  case webSearch
  case numbers
  case numberPad
  case decimalPad
}

enum KudzuKeyRole: Equatable {
  case text
  case backspace
  case shift
  case board(KudzuBoard)
  case nextKeyboard
  case dismiss
}

struct KudzuKey: Equatable {
  var id: Int
  var row: Int
  var role: KudzuKeyRole
  var label: String
  /// Empty for keys that should not raise a bubble (space, return, modifiers).
  var popup: String
  /// First entry is what a tap inserts. Empty unless `role` is `.text`.
  var alternates: [String]
  var frame: KudzuRect
  var hit: KudzuRect
  var special: Bool
  var accent: Bool
  /// Shift shown engaged, so the base image can paint it without a touch.
  var lit: Bool

  var insertText: String? {
    guard role == .text else { return nil }
    return alternates.first
  }
}

enum KudzuAutocap: Equatable {
  case none
  case words
  case sentences
  case all

  /// Shift after `before`, which is the text already in the field.
  /// Sentence mode waits for the space after `.` `?` `!`, matching the system keyboard.
  static func wantsShift(before: String, mode: KudzuAutocap) -> Bool {
    switch mode {
    case .none:
      return false
    case .all:
      return true
    case .words:
      guard let last = before.last else { return true }
      return last == " " || last == "\n" || last == "\t"
    case .sentences:
      guard let last = before.last else { return true }
      if last == "\n" { return true }
      guard last == " " || last == "\t" else { return false }
      let trimmed = before.trimmingCharacters(in: .whitespaces)
      guard let mark = trimmed.last else { return true }
      return mark == "." || mark == "?" || mark == "!"
    }
  }
}

enum KudzuShift: Equatable {
  case off
  case once
  case locked
}

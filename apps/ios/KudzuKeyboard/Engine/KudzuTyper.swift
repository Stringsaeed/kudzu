import Foundation

struct KudzuEdit: Equatable {
  var deletions: Int
  var text: String
  var shift: KudzuShift

  var uppercase: Bool { shift != .off }
}

/// Local typing state. The touch path does not read the text document:
/// that call leaves the extension and is reserved for an external edit.
struct KudzuTyper {
  private(set) var shift: KudzuShift = .off
  private(set) var buffer = ""
  var autocap: KudzuAutocap = .sentences
  private var index = TriggerIndex()
  private var lastShiftTap = -1.0
  private var shiftTapArmed = false

  var maxBuffer: Int { max(64, index.maxLength) }

  mutating func setSnippets(_ snippets: [KeyboardSnippet]) {
    index = TriggerIndex(snippets: snippets)
    trim()
  }

  mutating func tapShift(at time: Double) {
    if shift == .locked {
      shift = .off
      shiftTapArmed = false
      return
    }
    if shiftTapArmed, time - lastShiftTap < 0.35 {
      shift = .locked
      shiftTapArmed = false
      return
    }
    shift = shift == .once ? .off : .once
    shiftTapArmed = true
    lastShiftTap = time
  }

  mutating func commit(_ text: String) -> KudzuEdit {
    shiftTapArmed = false
    var working = buffer
    working.append(contentsOf: text)
    if let match = index.match(buffer: working) {
      let deletions = max(0, match.trigger.count - text.count)
      if working.count >= match.trigger.count {
        working.removeLast(match.trigger.count)
      } else {
        working = ""
      }
      working.append(contentsOf: match.snippet.content)
      buffer = working
      trim()
      settleShiftAfterInsert()
      return KudzuEdit(deletions: deletions, text: match.snippet.content, shift: shift)
    }
    if text == " ", buffer.hasSuffix(" "), shouldMakePeriod() {
      buffer.removeLast()
      buffer.append(". ")
      trim()
      settleShiftAfterInsert()
      return KudzuEdit(deletions: 1, text: ". ", shift: shift)
    }
    buffer = working
    trim()
    settleShiftAfterInsert()
    return KudzuEdit(deletions: 0, text: text, shift: shift)
  }

  mutating func deleteBackward() {
    shiftTapArmed = false
    if !buffer.isEmpty { buffer.removeLast() }
  }

  /// A chip or the snippet list inserted this text. The typed prefix is
  /// replaced by the snippet's tail so a stale trigger cannot fire on the
  /// next key, and a trigger that ends the snippet still can.
  mutating func noteExplicitInsert(_ text: String) {
    shiftTapArmed = false
    buffer = text.count > maxBuffer ? String(text.suffix(maxBuffer)) : text
    settleShiftAfterInsert()
  }

  /// One read of the field, after the keys are up or when the host edits.
  mutating func sync(before context: String) {
    buffer = context.count > maxBuffer ? String(context.suffix(maxBuffer)) : context
    guard shift != .locked else { return }
    shift = wantsAutoShift ? .once : .off
  }

  private var wantsAutoShift: Bool {
    autocap == .all || KudzuAutocap.wantsShift(before: buffer, mode: autocap)
  }

  private mutating func settleShiftAfterInsert() {
    if shift == .locked { return }
    if shift == .once { shift = .off }
    if shift == .off && wantsAutoShift { shift = .once }
  }

  private mutating func trim() {
    if buffer.count > maxBuffer {
      buffer.removeFirst(buffer.count - maxBuffer)
    }
  }

  private func shouldMakePeriod() -> Bool {
    let head = buffer.dropLast()
    guard let before = head.last else { return false }
    return before.isLetter || before.isNumber
  }
}

import Foundation

enum KudzuTouchTiming {
  /// Hold before alternate characters appear. Near the system long-press.
  static let alternateDelay = 0.35
  /// Hold before the system keyboard list. Checked when the finger lifts.
  static let globeMenuDelay = 0.5
  /// Movement that cancels a hold and starts following another key.
  static let slop = 12.0
  /// A shift or page key slid this far is a cancel, not a tap.
  static let tapSlop = 22.0
  static let deleteRepeatDelay = 0.4
  static let deleteRepeatInterval = 0.08
}

enum KudzuTouchEvent: Equatable {
  case feedback
  case highlight([Int])
  case popup(String, KudzuRect)
  case hidePopup
  case alternates([String], Int, KudzuRect)
  case hideAlternates
  case armHold(Int, Double)
  case disarmHold(Int)
  case commit(String)
  case delete
  case startDeleteRepeat
  case stopDeleteRepeat
  case shiftDown
  case shiftUp(time: Double, slidOff: Bool)
  case board(KudzuBoard)
  case nextKeyboard
  case inputModeList
  case dismissKeyboard
}

/// Turns touch samples into keyboard events. Feedback is emitted before any
/// commit so a click is not waiting on text insertion.
struct KudzuTouchSession {
  var keys: [KudzuKey] = []
  var boundsWidth: Double = 0
  private var fingers: [Int: Finger] = [:]

  private struct Finger {
    var keyID: Int
    var origin: KudzuPoint
    var point: KudzuPoint
    var time: Double
    var committed: Bool
    var choosing: Bool
    var selected: Int
  }

  mutating func began(id: Int, at point: KudzuPoint, time: Double) -> [KudzuTouchEvent] {
    guard let key = KudzuKeyboardLayout.hitTest(keys, point) else { return [] }
    var events: [KudzuTouchEvent] = [.feedback]
    events.append(contentsOf: commitOthers(except: id))
    events.append(contentsOf: stopDeleteIfNeeded())
    var finger = Finger(
      keyID: key.id, origin: point, point: point, time: time,
      committed: false, choosing: false, selected: 0
    )
    switch key.role {
    case .backspace:
      finger.committed = true
      events.append(.delete)
      events.append(.startDeleteRepeat)
    case .shift:
      events.append(.shiftDown)
    case .text:
      if !key.popup.isEmpty {
        events.append(.popup(key.popup, key.frame))
      }
      if key.alternates.count > 1 {
        events.append(.armHold(id, KudzuTouchTiming.alternateDelay))
      }
    case .nextKeyboard, .board, .dismiss:
      break
    }
    fingers[id] = finger
    events.append(.highlight(pressedIDs()))
    return events
  }

  mutating func moved(id: Int, to point: KudzuPoint) -> [KudzuTouchEvent] {
    guard var finger = fingers[id] else { return [] }
    finger.point = point
    if finger.choosing {
      guard let key = key(finger.keyID), key.alternates.count > 1 else {
        fingers[id] = finger
        return []
      }
      let selection = Self.alternateSelection(
        x: point.x, key: key, count: key.alternates.count, boundsWidth: boundsWidth
      )
      let changed = selection.index != finger.selected
      finger.selected = selection.index
      fingers[id] = finger
      if changed {
        return [.alternates(key.alternates, selection.index, selection.bar)]
      }
      return []
    }
    var events: [KudzuTouchEvent] = []
    if kudzuDistance(point, finger.origin) > KudzuTouchTiming.slop {
      events.append(.disarmHold(id))
    }
    if !finger.committed {
      let newID = KudzuKeyboardLayout.hitTest(keys, point)?.id ?? -1
      if newID != finger.keyID {
        finger.keyID = newID
        if let key = key(newID), !key.popup.isEmpty {
          events.append(.popup(key.popup, key.frame))
        } else {
          events.append(.hidePopup)
        }
      }
    }
    fingers[id] = finger
    events.append(.highlight(pressedIDs()))
    return events
  }

  mutating func holdFired(id: Int) -> [KudzuTouchEvent] {
    guard var finger = fingers[id], !finger.committed, !finger.choosing else { return [] }
    guard kudzuDistance(finger.point, finger.origin) <= KudzuTouchTiming.slop else { return [] }
    guard let key = key(finger.keyID), key.alternates.count > 1 else { return [] }
    finger.choosing = true
    finger.selected = 0
    fingers[id] = finger
    let selection = Self.alternateSelection(
      x: finger.point.x, key: key, count: key.alternates.count, boundsWidth: boundsWidth
    )
    return [.hidePopup, .alternates(key.alternates, selection.index, selection.bar)]
  }

  mutating func ended(id: Int, at point: KudzuPoint, time: Double) -> [KudzuTouchEvent] {
    guard var finger = fingers.removeValue(forKey: id) else { return [] }
    finger.point = point
    if !finger.committed && !finger.choosing {
      finger.keyID = KudzuKeyboardLayout.hitTest(keys, point)?.id ?? -1
    }
    var events: [KudzuTouchEvent] = [
      .disarmHold(id), .hidePopup, .hideAlternates, .stopDeleteRepeat, .highlight(pressedIDs()),
    ]
    guard !finger.committed, let key = key(finger.keyID) else { return events }
    let travel = kudzuDistance(point, finger.origin)
    switch key.role {
    case .text:
      if let text = output(for: finger) { events.append(.commit(text)) }
    case .shift:
      events.append(.shiftUp(time: time, slidOff: travel > KudzuTouchTiming.tapSlop))
    case .board(let board):
      if travel <= KudzuTouchTiming.tapSlop { events.append(.board(board)) }
    case .nextKeyboard:
      if travel <= KudzuTouchTiming.tapSlop {
        if time - finger.time >= KudzuTouchTiming.globeMenuDelay {
          events.append(.inputModeList)
        } else {
          events.append(.nextKeyboard)
        }
      }
    case .dismiss:
      if travel <= KudzuTouchTiming.tapSlop { events.append(.dismissKeyboard) }
    case .backspace:
      break
    }
    return events
  }

  mutating func cancelled(id: Int) -> [KudzuTouchEvent] {
    fingers.removeValue(forKey: id)
    return [.disarmHold(id), .hidePopup, .hideAlternates, .stopDeleteRepeat, .highlight(pressedIDs())]
  }

  mutating func cancelAll() -> [KudzuTouchEvent] {
    let ids = fingers.keys.sorted()
    fingers.removeAll()
    var events: [KudzuTouchEvent] = [.hidePopup, .hideAlternates, .stopDeleteRepeat, .highlight([])]
    events.append(contentsOf: ids.map { .disarmHold($0) })
    return events
  }

  static func alternateBar(key: KudzuKey, count: Int, boundsWidth: Double) -> KudzuRect {
    let cell = max(key.frame.width, 44)
    let total = cell * Double(max(count, 1))
    var x = key.frame.midX - total / 2
    if x < 2 { x = 2 }
    if boundsWidth > 0, x + total > boundsWidth - 2 {
      x = max(2, boundsWidth - 2 - total)
    }
    let height = max(key.frame.height, 40)
    let y = key.frame.y - height - 6
    return KudzuRect(x: x, y: y, width: total, height: height)
  }

  static func alternateSelection(
    x: Double,
    key: KudzuKey,
    count: Int,
    boundsWidth: Double
  ) -> (index: Int, bar: KudzuRect) {
    let bar = alternateBar(key: key, count: count, boundsWidth: boundsWidth)
    guard count > 0, bar.width > 0 else { return (0, bar) }
    let cell = bar.width / Double(count)
    var index = Int((x - bar.x) / cell)
    if index < 0 { index = 0 }
    if index >= count { index = count - 1 }
    return (index, bar)
  }

  private mutating func commitOthers(except id: Int) -> [KudzuTouchEvent] {
    var events: [KudzuTouchEvent] = []
    for fingerID in fingers.keys.sorted() where fingerID != id {
      guard var finger = fingers[fingerID], !finger.committed else { continue }
      guard let text = output(for: finger) else { continue }
      events.append(.commit(text))
      events.append(.disarmHold(fingerID))
      events.append(.hideAlternates)
      finger.committed = true
      finger.choosing = false
      fingers[fingerID] = finger
    }
    return events
  }

  private func stopDeleteIfNeeded() -> [KudzuTouchEvent] {
    let deleting = fingers.values.contains { finger in
      guard let key = key(finger.keyID) else { return false }
      return key.role == .backspace
    }
    return deleting ? [.stopDeleteRepeat] : []
  }

  private func output(for finger: Finger) -> String? {
    guard let key = key(finger.keyID) else { return nil }
    if finger.choosing, key.alternates.indices.contains(finger.selected) {
      return key.alternates[finger.selected]
    }
    return key.insertText
  }

  private func key(_ id: Int) -> KudzuKey? {
    keys.first { $0.id == id }
  }

  private func pressedIDs() -> [Int] {
    fingers.values.map(\.keyID).filter { $0 >= 0 }.sorted()
  }
}

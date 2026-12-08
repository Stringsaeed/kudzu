import UIKit

/// Key click and a short tick. The generator is prepared before the first
/// touch and again after each tick, so the tick is not created on the finger-down.
final class KudzuKeyFeedback {
  private let tick = UIImpactFeedbackGenerator(style: .rigid)

  var allowsHaptics = false {
    didSet {
      if allowsHaptics { tick.prepare() }
    }
  }

  func prepare() {
    if allowsHaptics { tick.prepare() }
  }

  func keyDown() {
    UIDevice.current.playInputClick()
    guard allowsHaptics else { return }
    tick.impactOccurred(intensity: 0.55)
    tick.prepare()
  }
}

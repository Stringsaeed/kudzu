import UIKit

/// The keyboard's root view. `UIDevice.playInputClick()` plays the system
/// key click only when the visible input view adopts `UIInputViewAudioFeedback`
/// and enables it. The click then follows the user's keyboard sound setting.
final class KudzuInputView: UIInputView, UIInputViewAudioFeedback {
  var enableInputClicksWhenVisible: Bool { true }
}

import UIKit

/// Brand colors as `UIColor`, shared by the host and the keyboard.
/// The keyboard paints from these directly so it does not link SwiftUI.
enum KudzuPalette {
  static let paper = UIColor(red: 0.969, green: 0.969, blue: 0.949, alpha: 1) // #f7f7f2
  static let paperDeep = UIColor(red: 0.929, green: 0.933, blue: 0.902, alpha: 1) // #edeee6
  static let ink = UIColor(red: 0.153, green: 0.169, blue: 0.145, alpha: 1) // #272b25
  static let muted = UIColor(red: 0.431, green: 0.451, blue: 0.408, alpha: 1) // #6e7368
  static let line = UIColor(red: 0.871, green: 0.875, blue: 0.835, alpha: 1) // #dedfd5
  static let sage = UIColor(red: 0.741, green: 0.784, blue: 0.682, alpha: 1) // #bdc8ae
  static let citrus = UIColor(red: 0.851, green: 0.878, blue: 0.749, alpha: 1) // #d9e0bf
  static let leaf = UIColor(red: 0.443, green: 0.627, blue: 0.455, alpha: 1) // #71a074
  static let iris = UIColor(red: 0.196, green: 0.333, blue: 0.906, alpha: 1) // #3255e7
  static let irisMuted = UIColor(red: 0.416, green: 0.510, blue: 0.890, alpha: 1) // #6a82e3
  static let irisSoft = UIColor(red: 0.906, green: 0.910, blue: 0.988, alpha: 1) // #e7e8fc
  static let warning = UIColor(red: 0.780, green: 0.510, blue: 0.180, alpha: 1)

  static let paperDark = UIColor(red: 0.098, green: 0.098, blue: 0.094, alpha: 1)
  static let inkDark = UIColor(red: 0.898, green: 0.914, blue: 0.878, alpha: 1)
  static let mutedDark = UIColor(red: 0.675, green: 0.710, blue: 0.651, alpha: 1)
  static let lineDark = UIColor(red: 0.227, green: 0.227, blue: 0.224, alpha: 1)
  static let sageDark = UIColor(red: 0.161, green: 0.220, blue: 0.161, alpha: 1)

  static func paper(dark: Bool) -> UIColor { dark ? paperDark : paper }
  static func ink(dark: Bool) -> UIColor { dark ? inkDark : ink }
  static func muted(dark: Bool) -> UIColor { dark ? mutedDark : muted }
  static func line(dark: Bool) -> UIColor { dark ? lineDark : line }
  static func sage(dark: Bool) -> UIColor { dark ? sageDark : sage }

  /// Opaque keyboard chrome. No blur: a material view is extra memory and a
  /// first-frame cost, and the system already paints the keyboard panel.
  static func board(dark: Bool) -> UIColor {
    dark
      ? UIColor(red: 0.118, green: 0.122, blue: 0.114, alpha: 1)
      : UIColor(red: 0.816, green: 0.827, blue: 0.784, alpha: 1)
  }

  static func keyFill(dark: Bool) -> UIColor {
    dark ? UIColor(red: 0.345, green: 0.361, blue: 0.337, alpha: 1) : .white
  }

  static func specialFill(dark: Bool) -> UIColor {
    dark
      ? UIColor(red: 0.220, green: 0.235, blue: 0.216, alpha: 1)
      : UIColor(red: 0.655, green: 0.690, blue: 0.612, alpha: 1)
  }

  static func pressedFill(dark: Bool) -> UIColor {
    dark
      ? UIColor(red: 0.52, green: 0.54, blue: 0.50, alpha: 1)
      : UIColor(red: 0.62, green: 0.66, blue: 0.58, alpha: 1)
  }

  static func accentFill(dark: Bool) -> UIColor {
    dark ? sageDark : sage
  }

  static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: weight)
    if let descriptor = base.fontDescriptor.withDesign(.rounded) {
      return UIFont(descriptor: descriptor, size: size)
    }
    return base
  }
}

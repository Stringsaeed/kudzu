import SwiftUI

/// Shared Kudzu brand tokens for host + keyboard (paper / sage / iris).
enum KudzuBrand {
  static let paper = Color(red: 0.969, green: 0.969, blue: 0.949) // #f7f7f2
  static let paperDeep = Color(red: 0.929, green: 0.933, blue: 0.902) // #edeee6
  static let ink = Color(red: 0.153, green: 0.169, blue: 0.145) // #272b25
  static let muted = Color(red: 0.431, green: 0.451, blue: 0.408) // #6e7368
  static let line = Color(red: 0.871, green: 0.875, blue: 0.835) // #dedfd5
  static let sage = Color(red: 0.741, green: 0.784, blue: 0.682) // #bdc8ae
  static let citrus = Color(red: 0.851, green: 0.878, blue: 0.749) // #d9e0bf
  static let leaf = Color(red: 0.443, green: 0.627, blue: 0.455) // #71a074
  static let iris = Color(red: 0.196, green: 0.333, blue: 0.906) // #3255e7
  static let irisMuted = Color(red: 0.416, green: 0.510, blue: 0.890) // #6a82e3
  static let irisSoft = Color(red: 0.906, green: 0.910, blue: 0.988) // #e7e8fc
  static let warning = Color(red: 0.780, green: 0.510, blue: 0.180)

  static let paperDark = Color(red: 0.098, green: 0.098, blue: 0.094)
  static let inkDark = Color(red: 0.898, green: 0.914, blue: 0.878)
  static let mutedDark = Color(red: 0.675, green: 0.710, blue: 0.651)
  static let lineDark = Color(red: 0.227, green: 0.227, blue: 0.224)
  static let sageDark = Color(red: 0.161, green: 0.220, blue: 0.161)

  static func paper(for scheme: ColorScheme) -> Color {
    scheme == .dark ? paperDark : paper
  }

  static func ink(for scheme: ColorScheme) -> Color {
    scheme == .dark ? inkDark : ink
  }

  static func muted(for scheme: ColorScheme) -> Color {
    scheme == .dark ? mutedDark : muted
  }

  static func line(for scheme: ColorScheme) -> Color {
    scheme == .dark ? lineDark : line
  }

  static func sage(for scheme: ColorScheme) -> Color {
    scheme == .dark ? sageDark : sage
  }

  static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
  }

  static func body(_ size: CGFloat = 16, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .rounded)
  }
}

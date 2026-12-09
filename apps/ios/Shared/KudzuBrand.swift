import SwiftUI
import UIKit

/// Shared Kudzu brand tokens for the host. Values live in `KudzuPalette`
/// so the keyboard can paint without linking SwiftUI.
enum KudzuBrand {
  static let paper = Color(uiColor: KudzuPalette.paper)
  static let paperDeep = Color(uiColor: KudzuPalette.paperDeep)
  static let ink = Color(uiColor: KudzuPalette.ink)
  static let muted = Color(uiColor: KudzuPalette.muted)
  static let line = Color(uiColor: KudzuPalette.line)
  static let sage = Color(uiColor: KudzuPalette.sage)
  static let citrus = Color(uiColor: KudzuPalette.citrus)
  static let leaf = Color(uiColor: KudzuPalette.leaf)
  static let iris = Color(uiColor: KudzuPalette.iris)
  static let irisMuted = Color(uiColor: KudzuPalette.irisMuted)
  static let irisSoft = Color(uiColor: KudzuPalette.irisSoft)
  static let warning = Color(uiColor: KudzuPalette.warning)

  static let paperDark = Color(uiColor: KudzuPalette.paperDark)
  static let inkDark = Color(uiColor: KudzuPalette.inkDark)
  static let mutedDark = Color(uiColor: KudzuPalette.mutedDark)
  static let lineDark = Color(uiColor: KudzuPalette.lineDark)
  static let sageDark = Color(uiColor: KudzuPalette.sageDark)

  static func paper(for scheme: ColorScheme) -> Color {
    Color(uiColor: KudzuPalette.paper(dark: scheme == .dark))
  }

  static func ink(for scheme: ColorScheme) -> Color {
    Color(uiColor: KudzuPalette.ink(dark: scheme == .dark))
  }

  static func muted(for scheme: ColorScheme) -> Color {
    Color(uiColor: KudzuPalette.muted(dark: scheme == .dark))
  }

  static func line(for scheme: ColorScheme) -> Color {
    Color(uiColor: KudzuPalette.line(dark: scheme == .dark))
  }

  static func sage(for scheme: ColorScheme) -> Color {
    Color(uiColor: KudzuPalette.sage(dark: scheme == .dark))
  }

  static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .monospaced)
  }

  static func body(_ size: CGFloat = 16, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .rounded)
  }
}

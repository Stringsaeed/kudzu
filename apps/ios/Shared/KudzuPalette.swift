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

  /// Approximate system keyboard material. The extension does not paint this.
  /// iOS draws it behind a clear input view. Previews composite onto it so
  /// key contrast can be checked: about #2B2B2B in dark, #D1D3D9 in light.
  static func systemBackdrop(dark: Bool) -> UIColor {
    dark
      ? UIColor(red: 0.169, green: 0.169, blue: 0.169, alpha: 1) // #2B2B2B
      : UIColor(red: 0.820, green: 0.827, blue: 0.851, alpha: 1) // #D1D3D9
  }

  static func keyFill(dark: Bool) -> UIColor {
    KudzuKeyStyle.face(.letter, dark: dark, pressed: false).top
  }

  static func specialFill(dark: Bool) -> UIColor {
    KudzuKeyStyle.face(.special, dark: dark, pressed: false).top
  }

  static func pressedFill(dark: Bool) -> UIColor {
    KudzuKeyStyle.face(.letter, dark: dark, pressed: true).top
  }

  static func accentFill(dark: Bool) -> UIColor {
    KudzuKeyStyle.face(.accent, dark: dark, pressed: false).top
  }

  static func roundedFont(size: CGFloat, weight: UIFont.Weight) -> UIFont {
    let base = UIFont.systemFont(ofSize: size, weight: weight)
    if let descriptor = base.fontDescriptor.withDesign(.rounded) {
      return UIFont(descriptor: descriptor, size: size)
    }
    return base
  }
}

/// Keycap metrics and colors. Change these to retune the keyboard.
///
/// The surface follows the reference keyboard: a neutral cap, a short
/// vertical fade, a faint top edge, a thin lip, and a tight shadow.
/// Iris (`#3255E7`, the same family as the printed K `#1447E6` on the app
/// icon) is reserved for the return key and the semicolon legend.
enum KudzuKeyStyle {
  enum Kind: String, CaseIterable, Hashable {
    case letter
    case special
    case accent
    case shiftOn
    case primary
  }

  struct Face {
    var top: UIColor
    var bottom: UIColor
    var lip: UIColor
    var legend: UIColor
    var highlight: UIColor
    var highlightAlpha: CGFloat
    var shadow: UIColor
  }

  /// Measured from the reference keys: a short radius, not a pill.
  static let cornerRadius: CGFloat = 7
  static let popupRadius: CGFloat = 12
  static let chipRadius: CGFloat = 16
  /// Tight contact shadow. The lip does most of the separation.
  static let shadowReach: CGFloat = 1.15
  static let shadowOffsetY: CGFloat = 0.5
  static let shadowAlpha: CGFloat = 0.10
  static let shadowAlphaDark: CGFloat = 0.32
  static let pressedShadowOffsetY: CGFloat = 0.1
  static let pressedShadowAlpha: CGFloat = 0.05
  static let pressedShadowAlphaDark: CGFloat = 0.14
  static let lipHeight: CGFloat = 1.15
  static let pressedLipHeight: CGFloat = 0.4
  /// The face moves down by this much while the finger is down.
  static let sink: CGFloat = 0.5
  static let highlightEdgeAlpha: CGFloat = 0.18
  static let pressedHighlightEdgeAlpha: CGFloat = 0
  /// Dirty rect padding so a press repaint covers the shadow.
  static let dirtyOutset: CGFloat = 4

  /// Template size for the resizable cap. Must stay larger than
  /// `2 * (shadowReach + cornerRadius) + 1` or the caps have nothing to stretch.
  static let templateWidth: CGFloat = 48
  static let templateHeight: CGFloat = 44

  // Light. White letters on a cool gray board. Modifiers are a step darker.

  static let letterTopLight = UIColor(white: 1, alpha: 1)
  static let letterBottomLight = UIColor(red: 0.965, green: 0.969, blue: 0.976, alpha: 1) // #F6F7F9
  static let letterLipLight = UIColor(red: 0.784, green: 0.796, blue: 0.831, alpha: 1) // #C8CBD4

  static let specialTopLight = UIColor(red: 0.718, green: 0.733, blue: 0.776, alpha: 1) // #B7BBC6
  static let specialBottomLight = UIColor(red: 0.671, green: 0.690, blue: 0.737, alpha: 1) // #ABB0BC
  static let specialLipLight = UIColor(red: 0.588, green: 0.608, blue: 0.667, alpha: 1) // #969BAA

  // Dark. The face stays darker than the system backdrop (~#2B2B2B), the top
  // edge is a hairline, and the lip is near black. Checked against that
  // backdrop and the light material (~#D1D3D9); the fills still separate.

  static let letterTopDark = UIColor(red: 0.094, green: 0.094, blue: 0.102, alpha: 1) // #18181A
  static let letterBottomDark = UIColor(red: 0.118, green: 0.118, blue: 0.125, alpha: 1) // #1E1E20
  static let letterLipDark = UIColor(red: 0.047, green: 0.047, blue: 0.051, alpha: 1) // #0C0C0D

  static let specialTopDark = UIColor(red: 0.071, green: 0.071, blue: 0.078, alpha: 1) // #121214
  static let specialBottomDark = UIColor(red: 0.098, green: 0.098, blue: 0.106, alpha: 1) // #19191B
  static let specialLipDark = UIColor(red: 0.035, green: 0.035, blue: 0.039, alpha: 1) // #09090A

  static let primaryTop = UIColor(red: 0.196, green: 0.333, blue: 0.906, alpha: 1) // iris
  static let primaryBottom = UIColor(red: 0.165, green: 0.286, blue: 0.816, alpha: 1) // #2A49D0
  static let primaryLip = UIColor(red: 0.110, green: 0.204, blue: 0.596, alpha: 1) // #1C3498
  /// Iris lifted so a semicolon still reads on a near-black cap.
  static let irisOnDark = UIColor(red: 0.718, green: 0.769, blue: 1, alpha: 1) // #B7C4FF

  static let highlightLight = UIColor(white: 1, alpha: 1)
  static let highlightDark = UIColor(white: 1, alpha: 1)
  static let highlightAlphaLight: CGFloat = 0.0
  static let highlightAlphaDark: CGFloat = 0.12
  static let shadowLight = UIColor(white: 0, alpha: 1)
  static let shadowDark = UIColor(white: 0, alpha: 1)

  static func chipFill(dark: Bool) -> UIColor {
    dark
      ? UIColor(red: 0.165, green: 0.165, blue: 0.180, alpha: 1) // #2A2A2E
      : UIColor(white: 1, alpha: 1)
  }

  static func chipText(dark: Bool) -> UIColor {
    dark ? UIColor(white: 0.96, alpha: 1) : KudzuPalette.ink
  }

  static func secondaryText(dark: Bool) -> UIColor {
    dark ? UIColor(white: 0.62, alpha: 1) : KudzuPalette.muted
  }

  static func hairline(dark: Bool) -> UIColor {
    dark ? UIColor(white: 1, alpha: 0.16) : UIColor(white: 0, alpha: 0.12)
  }

  /// The suggestion-row action. One solid circle, like the reference mic.
  static func actionFill(dark _: Bool) -> UIColor {
    UIColor(white: 1, alpha: 1)
  }

  static func actionGlyph(dark: Bool) -> UIColor {
    dark ? UIColor(white: 0.12, alpha: 1) : KudzuPalette.ink
  }

  static func popupFill(dark: Bool) -> UIColor {
    dark ? UIColor(red: 0.227, green: 0.227, blue: 0.247, alpha: 1) : UIColor(white: 1, alpha: 1)
  }

  static func popupText(dark: Bool) -> UIColor {
    dark ? UIColor(white: 0.98, alpha: 1) : KudzuPalette.ink
  }

  static func kind(special: Bool, accent: Bool, shiftOn: Bool, primary: Bool) -> Kind {
    if shiftOn { return .shiftOn }
    if primary { return .primary }
    if accent { return .accent }
    if special { return .special }
    return .letter
  }

  static func face(_ kind: Kind, dark: Bool, pressed: Bool) -> Face {
    let base = resting(kind, dark: dark)
    guard pressed else { return base }
    // Light keys darken. Dark keys lift, or a press disappears into the panel.
    // The return key darkens in both appearances so the iris stays iris.
    if dark, kind != .primary {
      let lift = UIColor(white: 0.34, alpha: 1)
      return Face(
        top: mix(base.top, lift, 0.62),
        bottom: mix(base.bottom, lift, 0.40),
        lip: mix(base.lip, lift, 0.25),
        legend: base.legend,
        highlight: base.highlight,
        highlightAlpha: 0,
        shadow: base.shadow
      )
    }
    return Face(
      top: mix(base.top, base.lip, 0.50),
      bottom: mix(base.bottom, base.lip, 0.62),
      lip: mix(base.lip, .black, 0.20),
      legend: base.legend,
      highlight: base.highlight,
      highlightAlpha: 0,
      shadow: base.shadow
    )
  }

  private static func resting(_ kind: Kind, dark: Bool) -> Face {
    let legend = dark ? UIColor(white: 0.97, alpha: 1) : KudzuPalette.ink
    let highlight = dark ? highlightDark : highlightLight
    let highlightAlpha = dark ? highlightAlphaDark : highlightAlphaLight
    let shadow = dark ? shadowDark : shadowLight
    switch kind {
    case .letter:
      return Face(
        top: dark ? letterTopDark : letterTopLight,
        bottom: dark ? letterBottomDark : letterBottomLight,
        lip: dark ? letterLipDark : letterLipLight,
        legend: legend,
        highlight: highlight,
        highlightAlpha: dark ? highlightAlpha : 0,
        shadow: shadow
      )
    case .special:
      return Face(
        top: dark ? specialTopDark : specialTopLight,
        bottom: dark ? specialBottomDark : specialBottomLight,
        lip: dark ? specialLipDark : specialLipLight,
        legend: legend,
        highlight: highlight,
        highlightAlpha: dark ? highlightAlpha * 0.6 : 0.45,
        shadow: shadow
      )
    case .accent:
      let letter = resting(.letter, dark: dark)
      return Face(
        top: letter.top,
        bottom: letter.bottom,
        lip: letter.lip,
        legend: dark ? irisOnDark : KudzuPalette.iris,
        highlight: letter.highlight,
        highlightAlpha: letter.highlightAlpha,
        shadow: letter.shadow
      )
    case .shiftOn:
      // Dark shift-on keeps the letter cap and switches to a filled white
      // glyph. Light mode tints that glyph iris.
      let letter = resting(.letter, dark: dark)
      return Face(
        top: letter.top,
        bottom: letter.bottom,
        lip: letter.lip,
        legend: dark ? UIColor(white: 0.98, alpha: 1) : KudzuPalette.iris,
        highlight: letter.highlight,
        highlightAlpha: letter.highlightAlpha,
        shadow: letter.shadow
      )
    case .primary:
      return Face(
        top: primaryTop,
        bottom: primaryBottom,
        lip: primaryLip,
        legend: .white,
        highlight: highlightLight,
        highlightAlpha: 0.22,
        shadow: shadow
      )
    }
  }

  static func mix(_ a: UIColor, _ b: UIColor, _ amount: CGFloat) -> UIColor {
    var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
    var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
    guard a.getRed(&ar, green: &ag, blue: &ab, alpha: &aa),
          b.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
    else { return a }
    let t = min(1, max(0, amount))
    return UIColor(
      red: ar + (br - ar) * t,
      green: ag + (bg - ag) * t,
      blue: ab + (bb - ab) * t,
      alpha: aa + (ba - aa) * t
    )
  }
}

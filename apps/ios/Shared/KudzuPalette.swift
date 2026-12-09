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
/// Light letter keys follow the porcelain keycap photo in the app icon
/// (`apps/desktop/design/app-icon/Kudzu.icon`, asset
/// `01-paper-keycap-realistic-1024.png`): a white top, a warm gray bottom,
/// and a cooler lip. `icon.json` turns glass, specular, and the group shadow
/// off, so that depth lives in the photo and is redrawn here.
/// The printed K on the icon is `#1447E6`. Shift-on legends use `iris`
/// (`#3255E7`), the same blue family the app already paints with.
enum KudzuKeyStyle {
  enum Kind: String, CaseIterable, Hashable {
    case letter
    case special
    case accent
    case shiftOn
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

  /// Slightly larger than the old flat 8pt corners.
  static let cornerRadius: CGFloat = 10
  /// How far the baked shadow extends past the key frame. Kept inside the key gap.
  static let shadowReach: CGFloat = 3
  static let shadowOffsetY: CGFloat = 1.15
  static let shadowAlpha: CGFloat = 0.20
  static let shadowAlphaDark: CGFloat = 0.55
  static let pressedShadowOffsetY: CGFloat = 0.25
  static let pressedShadowAlpha: CGFloat = 0.10
  static let pressedShadowAlphaDark: CGFloat = 0.28
  static let lipHeight: CGFloat = 1.7
  static let pressedLipHeight: CGFloat = 0.55
  /// The face moves down by this much while the finger is down.
  static let sink: CGFloat = 1
  /// How far a pressed face mixes toward its lip color.
  static let pressedMix: CGFloat = 0.42
  static let highlightEdgeAlpha: CGFloat = 0.85
  static let pressedHighlightEdgeAlpha: CGFloat = 0.28
  /// Dirty rect padding so a press repaint covers the shadow.
  static let dirtyOutset: CGFloat = 5

  /// Template size for the resizable cap. Must stay larger than
  /// `2 * (shadowReach + cornerRadius) + 1` or the caps have nothing to stretch.
  static let templateWidth: CGFloat = 52
  static let templateHeight: CGFloat = 42

  // Light mode. Letter values are the porcelain cap. Specials are darker,
  // in the sage family, so they sit apart from the white keys the way the
  // reference keyboard's modifier keys do.

  static let letterTopLight = UIColor(red: 1, green: 1, blue: 1, alpha: 1)
  static let letterBottomLight = UIColor(red: 0.957, green: 0.957, blue: 0.933, alpha: 1) // #F4F4EE
  static let letterLipLight = UIColor(red: 0.894, green: 0.902, blue: 0.859, alpha: 1) // #E4E6DB

  static let specialTopLight = UIColor(red: 0.843, green: 0.863, blue: 0.808, alpha: 1) // #D7DCCE
  static let specialBottomLight = UIColor(red: 0.788, green: 0.812, blue: 0.753, alpha: 1) // #C9CFC0
  static let specialLipLight = UIColor(red: 0.718, green: 0.745, blue: 0.682, alpha: 1) // #B7BEAE

  static let accentTopLight = UIColor(red: 0.788, green: 0.824, blue: 0.729, alpha: 1) // #C9D2BA
  static let accentBottomLight = UIColor(red: 0.718, green: 0.765, blue: 0.651, alpha: 1) // #B7C3A6
  static let accentLipLight = UIColor(red: 0.655, green: 0.702, blue: 0.588, alpha: 1) // #A7B396

  // Dark mode. The board is near `paperDark`. Letter keys are a lifted warm
  // gray, specials stay closer to the board, and shift-on is lighter still.

  static let letterTopDark = UIColor(red: 0.353, green: 0.369, blue: 0.337, alpha: 1) // #5A5E56
  static let letterBottomDark = UIColor(red: 0.271, green: 0.286, blue: 0.259, alpha: 1) // #454942
  static let letterLipDark = UIColor(red: 0.196, green: 0.212, blue: 0.184, alpha: 1) // #32362F

  static let specialTopDark = UIColor(red: 0.227, green: 0.243, blue: 0.220, alpha: 1) // #3A3E38
  static let specialBottomDark = UIColor(red: 0.173, green: 0.188, blue: 0.169, alpha: 1) // #2C302B
  static let specialLipDark = UIColor(red: 0.133, green: 0.149, blue: 0.122, alpha: 1) // #22261F

  static let accentTopDark = UIColor(red: 0.290, green: 0.361, blue: 0.282, alpha: 1) // #4A5C48
  static let accentBottomDark = UIColor(red: 0.227, green: 0.290, blue: 0.220, alpha: 1) // #3A4A38
  static let accentLipDark = UIColor(red: 0.161, green: 0.220, blue: 0.161, alpha: 1) // sageDark

  static let shiftTopDark = UIColor(red: 0.478, green: 0.506, blue: 0.455, alpha: 1) // #7A8174
  static let shiftBottomDark = UIColor(red: 0.396, green: 0.420, blue: 0.376, alpha: 1) // #656B60
  static let shiftLipDark = UIColor(red: 0.322, green: 0.345, blue: 0.306, alpha: 1) // #52584E

  static let highlightLight = UIColor(white: 1, alpha: 1)
  static let highlightDark = UIColor(white: 1, alpha: 1)
  static let highlightAlphaLight: CGFloat = 0.55
  static let highlightAlphaDark: CGFloat = 0.20
  static let shadowLight = KudzuPalette.ink
  static let shadowDark = UIColor(white: 0, alpha: 1)

  static func kind(special: Bool, accent: Bool, shiftOn: Bool) -> Kind {
    if shiftOn { return .shiftOn }
    if accent { return .accent }
    if special { return .special }
    return .letter
  }

  static func face(_ kind: Kind, dark: Bool, pressed: Bool) -> Face {
    let base = resting(kind, dark: dark)
    guard pressed else { return base }
    return Face(
      top: mix(base.top, base.lip, pressedMix),
      bottom: mix(base.bottom, base.lip, pressedMix + 0.12),
      lip: mix(base.lip, .black, 0.18),
      legend: base.legend,
      highlight: base.highlight,
      highlightAlpha: base.highlightAlpha * 0.35,
      shadow: base.shadow
    )
  }

  private static func resting(_ kind: Kind, dark: Bool) -> Face {
    let legend = dark ? KudzuPalette.inkDark : KudzuPalette.ink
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
        highlightAlpha: highlightAlpha,
        shadow: shadow
      )
    case .special:
      return Face(
        top: dark ? specialTopDark : specialTopLight,
        bottom: dark ? specialBottomDark : specialBottomLight,
        lip: dark ? specialLipDark : specialLipLight,
        legend: legend,
        highlight: highlight,
        highlightAlpha: highlightAlpha * 0.85,
        shadow: shadow
      )
    case .accent:
      return Face(
        top: dark ? accentTopDark : accentTopLight,
        bottom: dark ? accentBottomDark : accentBottomLight,
        lip: dark ? accentLipDark : accentLipLight,
        legend: legend,
        highlight: highlight,
        highlightAlpha: highlightAlpha,
        shadow: shadow
      )
    case .shiftOn:
      // Light mode cannot go brighter than the white letter key, so the
      // resting shift (a special) turns white and the glyph turns iris.
      // Dark mode lifts the cap above the letter keys as well.
      let shiftHighlight = mix(highlight, KudzuPalette.iris, dark ? 0.35 : 0.22)
      return Face(
        top: dark ? shiftTopDark : letterTopLight,
        bottom: dark ? shiftBottomDark : letterBottomLight,
        lip: dark ? shiftLipDark : letterLipLight,
        legend: KudzuPalette.iris,
        highlight: shiftHighlight,
        highlightAlpha: dark ? 0.34 : 0.62,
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

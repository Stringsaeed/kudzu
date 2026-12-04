import SwiftUI

/// Host-facing aliases + chrome built on shared `KudzuBrand` tokens.
enum KudzuTheme {
  static let paper = KudzuBrand.paper
  static let paperDeep = KudzuBrand.paperDeep
  static let ink = KudzuBrand.ink
  static let muted = KudzuBrand.muted
  static let line = KudzuBrand.line
  static let sage = KudzuBrand.sage
  static let citrus = KudzuBrand.citrus
  static let leaf = KudzuBrand.leaf
  static let iris = KudzuBrand.iris
  static let irisMuted = KudzuBrand.irisMuted
  static let irisSoft = KudzuBrand.irisSoft
  static let tabInactive = Color(red: 0.620, green: 0.643, blue: 0.592) // #9ea497
  static let warning = KudzuBrand.warning
  static let danger = Color(red: 0.720, green: 0.220, blue: 0.200)

  static let paperDark = KudzuBrand.paperDark
  static let inkDark = KudzuBrand.inkDark
  static let mutedDark = KudzuBrand.mutedDark
  static let lineDark = KudzuBrand.lineDark
  static let sageDark = KudzuBrand.sageDark

  static func paper(for scheme: ColorScheme) -> Color { KudzuBrand.paper(for: scheme) }
  static func ink(for scheme: ColorScheme) -> Color { KudzuBrand.ink(for: scheme) }
  static func muted(for scheme: ColorScheme) -> Color { KudzuBrand.muted(for: scheme) }
  static func line(for scheme: ColorScheme) -> Color { KudzuBrand.line(for: scheme) }
  static func sage(for scheme: ColorScheme) -> Color { KudzuBrand.sage(for: scheme) }

  static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    if UIFont(name: "PaperMono-Regular", size: size) != nil
      || UIFont(name: "Paper Mono", size: size) != nil
    {
      return Font.custom("Paper Mono", size: size).weight(weight)
    }
    return KudzuBrand.mono(size, weight: weight)
  }

  static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
    .system(size: size, weight: weight, design: .rounded)
  }

  static func body(_ size: CGFloat = 16, weight: Font.Weight = .regular) -> Font {
    KudzuBrand.body(size, weight: weight)
  }
}

struct KudzuAtmosphere: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ZStack {
      KudzuTheme.paper(for: colorScheme)

      RadialGradient(
        colors: [
          KudzuTheme.sage(for: colorScheme).opacity(colorScheme == .dark ? 0.55 : 0.72),
          KudzuTheme.citrus.opacity(colorScheme == .dark ? 0.12 : 0.35),
          .clear,
        ],
        center: .topLeading,
        startRadius: 20,
        endRadius: 420
      )
      .blur(radius: 2)

      LinearGradient(
        colors: [
          .clear,
          KudzuTheme.paper(for: colorScheme).opacity(0.55),
          KudzuTheme.paper(for: colorScheme),
        ],
        startPoint: .top,
        endPoint: .bottom
      )
    }
    .ignoresSafeArea()
  }
}

struct KudzuBrandMark: View {
  var compact: Bool = false
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    HStack(spacing: compact ? 8 : 12) {
      Image("KudzuIcon")
        .resizable()
        .scaledToFit()
        .frame(width: compact ? 28 : 40, height: compact ? 28 : 40)
        .clipShape(RoundedRectangle(cornerRadius: compact ? 7 : 10, style: .continuous))
        .shadow(color: KudzuTheme.ink.opacity(0.08), radius: 6, y: 2)

      Image("KudzuWordmark")
        .renderingMode(.template)
        .resizable()
        .scaledToFit()
        .frame(height: compact ? 18 : 28)
        .foregroundStyle(KudzuTheme.ink(for: colorScheme))
        .accessibilityLabel("Kudzu")
    }
  }
}

struct KudzuCardBackground: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    RoundedRectangle(cornerRadius: 14, style: .continuous)
      .fill(KudzuTheme.paper(for: colorScheme).opacity(colorScheme == .dark ? 0.55 : 0.88))
      .overlay(
        RoundedRectangle(cornerRadius: 14, style: .continuous)
          .strokeBorder(KudzuTheme.line(for: colorScheme).opacity(0.9), lineWidth: 1)
      )
      .shadow(color: KudzuTheme.ink.opacity(colorScheme == .dark ? 0.25 : 0.06), radius: 10, y: 4)
  }
}

struct KudzuPrimaryButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(KudzuTheme.body(16, weight: .semibold))
      .foregroundStyle(KudzuTheme.paper)
      .frame(maxWidth: .infinity)
      .padding(.vertical, 14)
      .background(
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .fill(KudzuTheme.iris.opacity(configuration.isPressed ? 0.85 : 1))
      )
      .shadow(color: KudzuTheme.iris.opacity(0.22), radius: configuration.isPressed ? 4 : 10, y: 4)
      .scaleEffect(configuration.isPressed ? 0.985 : 1)
      .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
  }
}

extension View {
  func kudzuScreenChrome() -> some View {
    self
      .scrollContentBackground(.hidden)
      .background(KudzuAtmosphere())
      .tint(KudzuTheme.iris)
  }
}

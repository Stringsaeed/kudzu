import SwiftUI

/// Kudzu brand tokens — paper / ink / sage citrus / iris blue from the website + desktop.
enum KudzuTheme {
  static let paper = Color(red: 0.969, green: 0.969, blue: 0.949) // #f7f7f2
  static let paperDeep = Color(red: 0.929, green: 0.933, blue: 0.902) // #edeee6
  static let ink = Color(red: 0.153, green: 0.169, blue: 0.145) // #272b25
  static let muted = Color(red: 0.431, green: 0.451, blue: 0.408) // #6e7368
  static let line = Color(red: 0.871, green: 0.875, blue: 0.835) // #dedfd5
  static let sage = Color(red: 0.741, green: 0.784, blue: 0.682) // #bdc8ae
  static let citrus = Color(red: 0.851, green: 0.878, blue: 0.749) // #d9e0bf
  static let leaf = Color(red: 0.443, green: 0.627, blue: 0.455) // #71a074
  static let iris = Color(red: 0.196, green: 0.333, blue: 0.906) // #3255e7
  /// Softer selected chrome (tab bar) — lighter than full iris / ink.
  static let irisMuted = Color(red: 0.416, green: 0.510, blue: 0.890) // #6a82e3
  static let irisSoft = Color(red: 0.906, green: 0.910, blue: 0.988) // #e7e8fc
  /// Quiet unselected tab labels/icons.
  static let tabInactive = Color(red: 0.620, green: 0.643, blue: 0.592) // #9ea497
  static let warning = Color(red: 0.780, green: 0.510, blue: 0.180)
  static let danger = Color(red: 0.720, green: 0.220, blue: 0.200)

  // Dark counterparts when the system is dark.
  static let paperDark = Color(red: 0.098, green: 0.098, blue: 0.094) // #191918
  static let inkDark = Color(red: 0.898, green: 0.914, blue: 0.878) // #e5e9e0
  static let mutedDark = Color(red: 0.675, green: 0.710, blue: 0.651) // #acb5a6
  static let lineDark = Color(red: 0.227, green: 0.227, blue: 0.224) // #3a3a39
  static let sageDark = Color(red: 0.161, green: 0.220, blue: 0.161) // #293829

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

  /// Triggers and monospace accents — Paper Mono from the desktop app.
  static func mono(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
    if UIFont(name: "PaperMono-Regular", size: size) != nil
      || UIFont(name: "Paper Mono", size: size) != nil
    {
      return Font.custom("Paper Mono", size: size).weight(weight)
    }
    return .system(size: size, weight: weight, design: .monospaced)
  }

  static func display(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
    .system(size: size, weight: weight, design: .rounded)
  }

  static func body(_ size: CGFloat = 16, weight: Font.Weight = .regular) -> Font {
    .system(size: size, weight: weight, design: .rounded)
  }
}

struct KudzuAtmosphere: View {
  @Environment(\.colorScheme) private var colorScheme

  var body: some View {
    ZStack {
      KudzuTheme.paper(for: colorScheme)

      // Soft citrus wash — neo-citrus cue without purple sludge.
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

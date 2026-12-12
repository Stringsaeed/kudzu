import UIKit

#if PREVIEW_TOOL

/// Draws the keyboard offscreen so CI can attach light and dark PNGs.
/// Compiled only into the preview app (`-D PREVIEW_TOOL`).
@main
final class KudzuKeyboardPreviewApp: UIResponder, UIApplicationDelegate {
  var window: UIWindow?

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    let window = UIWindow(frame: UIScreen.main.bounds)
    window.rootViewController = UIViewController()
    window.makeKeyAndVisible()
    self.window = window

    let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    let shots: [(String, Bool, Bool, String?)] = [
      ("keyboard-light.png", false, false, nil),
      ("keyboard-light-shift.png", false, true, nil),
      ("keyboard-light-pressed.png", false, false, "h"),
      ("keyboard-dark.png", true, false, nil),
      ("keyboard-dark-shift.png", true, true, nil),
      ("keyboard-dark-pressed.png", true, false, "h"),
    ]
    var failed = false
    for shot in shots {
      let image = Self.render(dark: shot.1, uppercase: shot.2, pressedLabel: shot.3)
      if !Self.write(image, named: shot.0, to: directory) { failed = true }
    }
    if failed {
      fputs("preview render failed\n", stderr)
      exit(1)
    }
    fputs("wrote previews to \(directory.path)\n", stdout)
    exit(0)
  }

  @discardableResult
  private static func write(_ image: UIImage, named name: String, to directory: URL) -> Bool {
    guard let data = image.pngData() else {
      fputs("no png data for \(name)\n", stderr)
      return false
    }
    let file = directory.appendingPathComponent(name)
    do {
      try data.write(to: file)
      return true
    } catch {
      fputs("failed to write \(name): \(error)\n", stderr)
      return false
    }
  }

  private static func render(dark: Bool, uppercase: Bool, pressedLabel: String?) -> UIImage {
    let width: CGFloat = 390
    let height: CGFloat = 250
    let bar: CGFloat = 44
    let planeFrame = CGRect(x: 0, y: bar, width: width, height: height - bar)
    let keys = KudzuKeyboardLayout.keys(
      .init(
        width: Double(planeFrame.width),
        height: Double(planeFrame.height),
        board: .letters,
        field: .text,
        uppercase: uppercase,
        shiftLocked: false,
        showsGlobe: true,
        showsDismiss: false,
        returnLabel: "return",
        decimalSeparator: "."
      )
    )
    let pressedID = keys.first { $0.label == pressedLabel }?.id
    let plane = KudzuKeyPlaneView(frame: planeFrame)
    plane.setKeys(keys, dark: dark, boundsWidth: Double(width))
    let keysImage = plane.renderSnapshot(scale: 3, pressedID: pressedID)

    let format = UIGraphicsImageRendererFormat()
    format.scale = 3
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    return renderer.image { context in
      let board = KudzuPalette.board(dark: dark)
      board.setFill()
      let panel = CGRect(x: 0, y: 0, width: width, height: height)
      let clip = UIBezierPath(
        roundedRect: panel,
        byRoundingCorners: [.topLeft, .topRight],
        cornerRadii: CGSize(width: KudzuKeyStyle.panelRadius, height: KudzuKeyStyle.panelRadius)
      )
      clip.addClip()
      context.fill(panel)
      drawChips(dark: dark, width: width, bar: bar)
      keysImage?.draw(in: planeFrame)
    }
  }

  private static func drawChips(dark: Bool, width: CGFloat, bar: CGFloat) {
    let text = KudzuKeyStyle.chipText(dark: dark)
    let font = UIFont.systemFont(ofSize: 17, weight: .regular)
    let titles = ["sig", "brb", "email"]
    var x: CGFloat = 6
    for (index, title) in titles.enumerated() {
      let measured = (title as NSString).size(withAttributes: [.font: font])
      let word = CGRect(x: x + 14, y: (bar - measured.height) / 2, width: measured.width, height: measured.height)
      (title as NSString).draw(at: word.origin, withAttributes: [.font: font, .foregroundColor: text])
      x = word.maxX + 14
      if index < titles.count - 1 {
        let rule = CGRect(x: x, y: (bar - 18) / 2, width: 1, height: 18)
        KudzuKeyStyle.hairline(dark: dark).setFill()
        UIBezierPath(rect: rule).fill()
        x += 1
      }
    }
    let button = CGRect(x: width - 10 - 32, y: (bar - 32) / 2, width: 32, height: 32)
    KudzuKeyStyle.actionFill(dark: dark).setFill()
    UIBezierPath(ovalIn: button).fill()
    let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
    let glyph = KudzuKeyStyle.actionGlyph(dark: dark)
    if let icon = UIImage(systemName: "square.grid.2x2", withConfiguration: config)?
      .withTintColor(glyph, renderingMode: .alwaysOriginal) {
      let side: CGFloat = 16
      icon.draw(in: CGRect(x: button.midX - side / 2, y: button.midY - side / 2, width: side, height: side))
    }
  }
}

#endif

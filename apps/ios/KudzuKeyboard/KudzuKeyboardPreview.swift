import UIKit

#if PREVIEW_TOOL

/// Draws the keyboard offscreen so CI can attach light and dark PNGs.
/// Compiled only into the preview app (`-D PREVIEW_TOOL`).
@main
final class KudzuKeyboardPreviewApp: UIResponder, UIApplicationDelegate {
  private static var started = false

  static func note(_ message: String) {
    let line = message + "\n"
    fputs(line, stderr)
    fflush(stderr)
    let path = (NSHomeDirectory() as NSString).appendingPathComponent("preview-log.txt")
    let data = Data(line.utf8)
    if let handle = FileHandle(forWritingAtPath: path) {
      handle.seekToEndOfFile()
      handle.write(data)
      try? handle.close()
    } else {
      FileManager.default.createFile(atPath: path, contents: data)
    }
  }

  /// Scene-based launch on the current SDK, and the app delegate on older ones.
  static func renderAll(host: UIWindow?) {
    if started { return }
    started = true
    note(host == nil ? "render start without a window" : "render start")
    let directory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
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
    for dark in [false, true] {
      let name = dark ? "snippets-dark.png" : "snippets-light.png"
      let image = Self.renderSnippets(dark: dark, host: host)
      if !Self.write(image, named: name, to: directory) { failed = true }
    }
    if failed {
      fputs("preview render failed\n", stderr)
      exit(1)
    }
    note("wrote previews to \(directory.path)")
    exit(0)
  }

  func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
  ) -> Bool {
    Self.note("delegate launch")
    // The scene owns the window. If it never connects, still write the shots
    // so the process does not sit until the runner kills it.
    DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
      guard !Self.started else { return }
      Self.note("no window, rendering without one")
      Self.renderAll(host: nil)
    }
    return true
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
    let bar: CGFloat = 44
    let planeH = CGFloat(KudzuKeyboardLayout.planeHeight(compact: false, pad: false))
    let height = bar + planeH
    let planeFrame = CGRect(x: 0, y: bar, width: width, height: planeH)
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
    return renderer.image { _ in
      let panel = CGRect(x: 0, y: 0, width: width, height: height)
      KudzuPalette.systemBackdrop(dark: dark).setFill()
      UIBezierPath(rect: panel).fill()
      drawChips(dark: dark, width: width, bar: bar)
      keysImage?.draw(in: planeFrame)
    }
  }

  private static func renderSnippets(dark: Bool, host: UIWindow?) -> UIImage {
    let width: CGFloat = 390
    let height: CGFloat = 44 + CGFloat(KudzuKeyboardLayout.planeHeight(compact: false, pad: false))
    let panel = KudzuSnippetPanel(frame: CGRect(x: 0, y: 0, width: width, height: height))
    host?.rootViewController?.view.addSubview(panel)
    panel.frame = CGRect(x: 0, y: 0, width: width, height: height)
    host?.layoutIfNeeded()
    panel.show(snippets: sampleSnippets(), dark: dark)
    let shot = panel.renderForPreview(scale: 3, selectedRow: 1)
    panel.removeFromSuperview()

    let format = UIGraphicsImageRendererFormat()
    format.scale = 3
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format)
    return renderer.image { _ in
      KudzuPalette.systemBackdrop(dark: dark).setFill()
      UIBezierPath(rect: CGRect(x: 0, y: 0, width: width, height: height)).fill()
      shot.draw(in: CGRect(x: 0, y: 0, width: width, height: height))
    }
  }

  private static func sampleSnippets() -> [KeyboardSnippet] {
    [
      KeyboardSnippet(
        id: "sig", name: "Signature", triggers: [";sig"],
        content: "Best regards, Saeed", pinToToolbar: true
      ),
      KeyboardSnippet(
        id: "brb", name: "Be right back", triggers: [";brb"],
        content: "Be right back!", pinToToolbar: true
      ),
      KeyboardSnippet(
        id: "addr", name: "Home address", triggers: [";addr"],
        content: "123 Kudzu Lane, San Francisco", pinToToolbar: false
      ),
      KeyboardSnippet(
        id: "em", name: "Email", triggers: [";em"],
        content: "hello@kudzu.site", pinToToolbar: false
      ),
    ]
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

@objc(KudzuKeyboardPreviewScene)
final class KudzuKeyboardPreviewScene: UIResponder, UIWindowSceneDelegate {
  func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    KudzuKeyboardPreviewApp.note("scene connect")
    guard let windowScene = scene as? UIWindowScene else {
      KudzuKeyboardPreviewApp.renderAll(host: nil)
      return
    }
    let window = UIWindow(windowScene: windowScene)
    window.backgroundColor = .clear
    let root = UIViewController()
    root.view.backgroundColor = .clear
    window.rootViewController = root
    window.frame = CGRect(x: 0, y: 0, width: 390, height: 280)
    window.makeKeyAndVisible()
    KudzuKeyboardPreviewApp.renderAll(host: window)
  }
}

#endif

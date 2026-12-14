import UIKit

/// Resizable keycap backgrounds. One image per kind, appearance, and state.
/// The shadow is painted into the bitmap, so a press does not add a layer.
enum KudzuKeyCap {
  private struct CacheKey: Hashable {
    var kind: KudzuKeyStyle.Kind
    var dark: Bool
    var pressed: Bool
    var scale: Int
  }

  private static var cache: [CacheKey: UIImage] = [:]

  static func clear() {
    cache.removeAll(keepingCapacity: true)
  }

  /// Builds every cap once, during the base-image render, so the first tap
  /// only blits a picture that already exists.
  static func prewarm(dark: Bool, scale: CGFloat) {
    for kind in KudzuKeyStyle.Kind.allCases {
      for pressed in [false, true] {
        _ = image(kind: kind, dark: dark, pressed: pressed, scale: scale)
      }
    }
  }

  static func image(
    kind: KudzuKeyStyle.Kind,
    dark: Bool,
    pressed: Bool,
    scale: CGFloat
  ) -> UIImage {
    let resolved = max(scale, 1)
    let key = CacheKey(kind: kind, dark: dark, pressed: pressed, scale: Int((resolved * 10).rounded()))
    if let cached = cache[key] { return cached }
    let rendered = render(kind: kind, dark: dark, pressed: pressed, scale: resolved)
    cache[key] = rendered
    return rendered
  }

  private static func render(
    kind: KudzuKeyStyle.Kind,
    dark: Bool,
    pressed: Bool,
    scale: CGFloat
  ) -> UIImage {
    let pad = KudzuKeyStyle.shadowReach
    let size = CGSize(
      width: KudzuKeyStyle.templateWidth + pad * 2,
      height: KudzuKeyStyle.templateHeight + pad * 2
    )
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = false
    let renderer = UIGraphicsImageRenderer(size: size, format: format)
    let face = KudzuKeyStyle.face(kind, dark: dark, pressed: pressed)
    let image = renderer.image { rendererContext in
      let context = rendererContext.cgContext
      let body = CGRect(x: pad, y: pad, width: KudzuKeyStyle.templateWidth, height: KudzuKeyStyle.templateHeight)
      let shadowAlpha = dark
        ? (pressed ? KudzuKeyStyle.pressedShadowAlphaDark : KudzuKeyStyle.shadowAlphaDark)
        : (pressed ? KudzuKeyStyle.pressedShadowAlpha : KudzuKeyStyle.shadowAlpha)
      paintShadow(body: body, pressed: pressed, color: face.shadow, alpha: shadowAlpha, in: context)
      let lipDrop = pressed ? KudzuKeyStyle.pressedLipHeight : KudzuKeyStyle.lipHeight
      let sink = pressed ? KudzuKeyStyle.sink : 0
      let lipRect = body.offsetBy(dx: 0, dy: lipDrop * 0.35)
      fill(lipRect, radius: KudzuKeyStyle.cornerRadius, color: face.lip, in: context)
      var faceRect = body
      faceRect.origin.y += sink
      faceRect.size.height -= lipDrop + sink
      fillGradient(faceRect, top: face.top, bottom: face.bottom, in: context)
      paintHighlight(faceRect, color: face.highlight, alpha: face.highlightAlpha, pressed: pressed, in: context)
    }
    let inset = pad + KudzuKeyStyle.cornerRadius
    return image.resizableImage(
      withCapInsets: UIEdgeInsets(top: inset, left: inset, bottom: inset, right: inset),
      resizingMode: .stretch
    )
  }

  private static func paintShadow(
    body: CGRect,
    pressed: Bool,
    color: UIColor,
    alpha: CGFloat,
    in context: CGContext
  ) {
    let steps = pressed ? 1 : 2
    let drop = pressed ? KudzuKeyStyle.pressedShadowOffsetY : KudzuKeyStyle.shadowOffsetY
    let reach = pressed ? KudzuKeyStyle.shadowReach * 0.35 : KudzuKeyStyle.shadowReach
    for step in 0..<steps {
      let t = CGFloat(step + 1) / CGFloat(steps)
      let spread = reach * t * 0.7
      let rect = body.offsetBy(dx: 0, dy: drop).insetBy(dx: -spread * 0.25, dy: 0)
      let path = UIBezierPath(roundedRect: rect, cornerRadius: KudzuKeyStyle.cornerRadius)
      context.saveGState()
      context.setFillColor(color.withAlphaComponent(alpha * (1.15 - t * 0.45) / CGFloat(steps)).cgColor)
      context.addPath(path.cgPath)
      context.fillPath()
      context.restoreGState()
    }
  }

  private static func fill(_ rect: CGRect, radius: CGFloat, color: UIColor, in context: CGContext) {
    context.saveGState()
    context.setFillColor(color.cgColor)
    context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: radius).cgPath)
    context.fillPath()
    context.restoreGState()
  }

  private static let rgb = CGColorSpaceCreateDeviceRGB()

  /// Gradients need colors in the same space as the gradient. `UIColor.cgColor`
  /// is often extended sRGB, which DeviceRGB rejects.
  private static func deviceColor(_ color: UIColor) -> CGColor {
    var red: CGFloat = 0
    var green: CGFloat = 0
    var blue: CGFloat = 0
    var alpha: CGFloat = 0
    if color.getRed(&red, green: &green, blue: &blue, alpha: &alpha),
       let converted = CGColor(colorSpace: rgb, components: [red, green, blue, alpha]) {
      return converted
    }
    return color.cgColor
  }

  private static func fillGradient(_ rect: CGRect, top: UIColor, bottom: UIColor, in context: CGContext) {
    guard rect.width > 1, rect.height > 1 else { return }
    let colors = [deviceColor(top), deviceColor(bottom)] as CFArray
    let locations: [CGFloat] = [0, 1]
    guard let gradient = CGGradient(
      colorsSpace: rgb,
      colors: colors,
      locations: locations
    ) else { return }
    context.saveGState()
    context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: KudzuKeyStyle.cornerRadius).cgPath)
    context.clip()
    context.drawLinearGradient(
      gradient,
      start: CGPoint(x: rect.midX, y: rect.minY),
      end: CGPoint(x: rect.midX, y: rect.maxY),
      options: []
    )
    context.restoreGState()
  }

  private static func paintHighlight(
    _ rect: CGRect,
    color: UIColor,
    alpha: CGFloat,
    pressed: Bool,
    in context: CGContext
  ) {
    guard rect.width > 1, rect.height > 1, alpha > 0.01 else { return }
    let colors = [
      deviceColor(color.withAlphaComponent(alpha)),
      deviceColor(color.withAlphaComponent(0)),
    ] as CFArray
    let locations: [CGFloat] = [0, 1]
    guard let gradient = CGGradient(
      colorsSpace: rgb,
      colors: colors,
      locations: locations
    ) else { return }
    context.saveGState()
    context.addPath(UIBezierPath(roundedRect: rect, cornerRadius: KudzuKeyStyle.cornerRadius).cgPath)
    context.clip()
    let band = min(2.4, max(1.6, rect.height * 0.07))
    context.drawLinearGradient(
      gradient,
      start: CGPoint(x: rect.midX, y: rect.minY),
      end: CGPoint(x: rect.midX, y: rect.minY + band),
      options: []
    )
    context.restoreGState()
    let edge = pressed ? KudzuKeyStyle.pressedHighlightEdgeAlpha : KudzuKeyStyle.highlightEdgeAlpha
    context.saveGState()
    context.setStrokeColor(color.withAlphaComponent(edge).cgColor)
    context.setLineWidth(0.7)
    let inset = KudzuKeyStyle.cornerRadius * 0.55
    context.move(to: CGPoint(x: rect.minX + inset, y: rect.minY + 0.8))
    context.addLine(to: CGPoint(x: rect.maxX - inset, y: rect.minY + 0.8))
    context.strokePath()
    context.restoreGState()
  }
}

extension KudzuKeyStyle {
  static func kind(for key: KudzuKey) -> Kind {
    kind(
      special: key.special,
      accent: key.accent,
      shiftOn: key.role == .shift && key.lit,
      primary: key.insertText == "\n"
    )
  }
}

/// Legends drawn on top of a cap. SF Pro for characters, SF Symbols for
/// the modifier keys. Not baked into the cap image, so one image still
/// serves every key of a kind.
enum KudzuKeyLegend {
  static func draw(key: KudzuKey, in rect: CGRect, dark: Bool, pressed: Bool) {
    let face = KudzuKeyStyle.face(KudzuKeyStyle.kind(for: key), dark: dark, pressed: pressed)
    let nudge = pressed ? KudzuKeyStyle.sink : 0
    if key.label == "space" { return }
    if let name = symbolName(for: key) {
      let box = rect.offsetBy(dx: 0, dy: nudge)
      drawSymbol(name, in: box, color: face.legend, point: symbolPoint(rect))
      return
    }
    guard !key.label.isEmpty else { return }
    let box = rect.offsetBy(dx: 0, dy: nudge - 0.5)
    let word = key.label.count > 1
    let size = word ? min(16, rect.height * 0.38) : min(26, rect.height * 0.64)
    let weight: UIFont.Weight = word ? .medium : .regular
    let font = fittedFont(key.label, max: size, weight: weight, width: rect.width - 8)
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: face.legend]
    let measured = (key.label as NSString).size(withAttributes: attributes)
    let origin = CGPoint(
      x: box.midX - measured.width / 2,
      y: box.midY - measured.height / 2 - 0.4
    )
    (key.label as NSString).draw(at: origin, withAttributes: attributes)
  }

  private static func symbolName(for key: KudzuKey) -> String? {
    switch key.role {
    case .shift:
      if key.label == "⇪" { return "capslock.fill" }
      return key.lit ? "shift.fill" : "shift"
    case .backspace:
      return "delete.left"
    case .nextKeyboard:
      return "globe"
    case .dismiss:
      return "keyboard.chevron.compact.down"
    case .text:
      if key.insertText == "\n", key.label == "return" { return "arrow.turn.down.left" }
      return nil
    case .board:
      return nil
    }
  }

  private static func symbolPoint(_ rect: CGRect) -> CGFloat {
    min(21, max(17, rect.height * 0.52))
  }

  private static func drawSymbol(_ name: String, in rect: CGRect, color: UIColor, point: CGFloat) {
    let config = UIImage.SymbolConfiguration(pointSize: point, weight: .regular)
    guard let image = UIImage(systemName: name, withConfiguration: config)?
      .withTintColor(color, renderingMode: .alwaysOriginal)
    else { return }
    let size = image.size
    let frame = CGRect(
      x: rect.midX - size.width / 2,
      y: rect.midY - size.height / 2,
      width: size.width,
      height: size.height
    )
    image.draw(in: frame)
  }

  private static func fittedFont(_ text: String, max: CGFloat, weight: UIFont.Weight, width: CGFloat) -> UIFont {
    var size = max
    var font = UIFont.systemFont(ofSize: size, weight: weight)
    while size > 11 {
      let measured = (text as NSString).size(withAttributes: [.font: font]).width
      if measured <= width { return font }
      size -= 1
      font = UIFont.systemFont(ofSize: size, weight: weight)
    }
    return font
  }
}

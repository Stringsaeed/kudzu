import UIKit

/// One view for every key. Touches are handled here, not by a control per key,
/// and the unpressed board is a single image so a tap does not redraw the plane.
final class KudzuKeyPlaneView: UIView {
  let feedback = KudzuKeyFeedback()
  var onCommit: ((String) -> Void)?
  var onDelete: (() -> Void)?
  var onShiftDown: (() -> Void)?
  var onShiftUp: ((Double, Bool) -> Void)?
  var onBoard: ((KudzuBoard) -> Void)?
  var onNextKeyboard: (() -> Void)?
  var onInputModeList: ((UIEvent?) -> Void)?
  var onDismiss: (() -> Void)?
  var onChrome: ((KudzuKeyChrome) -> Void)?

  private var session = KudzuTouchSession()
  private var keys: [KudzuKey] = []
  private var dark = false
  private var baseImage: UIImage?
  private var baseToken = 0
  private var renderedToken = -1
  private var pressed: [Int] = []
  private var touchIDs: [ObjectIdentifier: Int] = [:]
  private var nextTouchID = 1
  private var holds: [Int: DispatchWorkItem] = [:]
  private var deleteTimer: DispatchSourceTimer?
  private var deleteRepeating = false
  private var chrome = KudzuKeyChrome.empty
  private var currentEvent: UIEvent?

  override init(frame: CGRect) {
    super.init(frame: frame)
    isMultipleTouchEnabled = true
    isExclusiveTouch = false
    isOpaque = true
    backgroundColor = KudzuPalette.board(dark: false)
    contentMode = .redraw
  }

  required init?(coder: NSCoder) { nil }

  func setKeys(_ keys: [KudzuKey], dark: Bool, boundsWidth: Double) {
    let changed = keys != self.keys || dark != self.dark
    self.keys = keys
    self.dark = dark
    session.keys = keys
    session.boundsWidth = boundsWidth
    backgroundColor = KudzuPalette.board(dark: dark)
    guard changed else { return }
    baseToken += 1
    baseImage = nil
    refreshAccessibility()
    setNeedsDisplay()
  }

  func dropCache() {
    baseImage = nil
    renderedToken = -1
    KudzuKeyCap.clear()
    setNeedsDisplay()
  }

  func cancelTouches() {
    touchIDs.removeAll()
    apply(session.cancelAll())
  }

  // MARK: - Drawing

  override func layoutSubviews() {
    super.layoutSubviews()
    refreshBaseImage()
  }

  override func draw(_ rect: CGRect) {
    refreshBaseImage()
    baseImage?.draw(at: .zero)
    guard let context = UIGraphicsGetCurrentContext() else { return }
    for id in pressed {
      guard let key = keys.first(where: { $0.id == id }) else { continue }
      let keyRect = footprint(of: key)
      guard rect.intersects(keyRect) else { continue }
      draw(key, fingerDown: true, erase: true, in: context)
    }
  }

  private func refreshBaseImage() {
    guard baseImage == nil || renderedToken != baseToken else { return }
    guard let image = renderBase() else { return }
    baseImage = image
    renderedToken = baseToken
  }

  private func renderBase() -> UIImage? {
    guard bounds.width > 1, bounds.height > 1 else { return nil }
    let format = UIGraphicsImageRendererFormat()
    format.scale = max(traitCollection.displayScale, 1)
    format.opaque = true
    let renderer = UIGraphicsImageRenderer(bounds: bounds, format: format)
    KudzuKeyCap.prewarm(dark: dark, scale: format.scale)
    return renderer.image { context in
      KudzuPalette.board(dark: dark).setFill()
      context.fill(bounds)
      for key in keys {
        draw(key, fingerDown: false, erase: false, in: context.cgContext)
      }
    }
  }

  /// Resting caps are baked into `baseImage`. A finger-down key is erased
  /// back to the board color and the sunk cap is drawn on top, so the larger
  /// resting shadow does not show around the smaller pressed one.
  private func draw(_ key: KudzuKey, fingerDown: Bool, erase: Bool, in context: CGContext) {
    let rect = cg(key.frame)
    guard rect.width > 1, rect.height > 1 else { return }
    let area = footprint(of: key)
    if erase {
      context.saveGState()
      context.setFillColor(KudzuPalette.board(dark: dark).cgColor)
      context.fill(area.insetBy(dx: -0.5, dy: -0.5))
      context.restoreGState()
    }
    let kind = KudzuKeyStyle.kind(
      special: key.special,
      accent: key.accent,
      shiftOn: key.role == .shift && key.lit
    )
    let cap = KudzuKeyCap.image(
      kind: kind,
      dark: dark,
      pressed: fingerDown,
      scale: traitCollection.displayScale
    )
    cap.draw(in: area)
    let shift = fingerDown ? KudzuKeyStyle.sink : 0
    let legendRect = rect.offsetBy(dx: 0, dy: shift)
    if key.role == .nextKeyboard {
      drawGlobe(in: legendRect, color: KudzuKeyStyle.face(kind, dark: dark, pressed: fingerDown).legend)
      return
    }
    guard !key.label.isEmpty else { return }
    let face = KudzuKeyStyle.face(kind, dark: dark, pressed: fingerDown)
    let color = key.label == "space" ? KudzuPalette.muted(dark: dark) : face.legend
    let maxSize = key.special || key.label.count > 1 ? rect.height * 0.34 : rect.height * 0.46
    let weight: UIFont.Weight = key.special || key.label.count > 1 ? .medium : .regular
    let font = fittedFont(key.label, max: maxSize, weight: weight, width: rect.width - 8)
    let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
    let size = (key.label as NSString).size(withAttributes: attributes)
    let origin = CGPoint(
      x: legendRect.midX - size.width / 2,
      y: legendRect.midY - size.height / 2 - KudzuKeyStyle.lipHeight * 0.25
    )
    (key.label as NSString).draw(at: origin, withAttributes: attributes)
    _ = context
  }

  private func footprint(of key: KudzuKey) -> CGRect {
    cg(key.frame).insetBy(dx: -KudzuKeyStyle.shadowReach, dy: -KudzuKeyStyle.shadowReach)
  }

  private func fittedFont(_ text: String, max: CGFloat, weight: UIFont.Weight, width: CGFloat) -> UIFont {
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

  private func drawGlobe(in rect: CGRect, color: UIColor) {
    let side = min(rect.width, rect.height) * 0.36
    let circle = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
    color.setStroke()
    let outline = UIBezierPath(ovalIn: circle)
    outline.lineWidth = 1.25
    outline.stroke()
    let meridian = UIBezierPath(ovalIn: circle.insetBy(dx: side * 0.28, dy: 0))
    meridian.lineWidth = 1
    meridian.stroke()
    let equator = UIBezierPath()
    equator.move(to: CGPoint(x: circle.minX, y: circle.midY))
    equator.addLine(to: CGPoint(x: circle.maxX, y: circle.midY))
    equator.lineWidth = 1
    equator.stroke()
  }

  private func cg(_ rect: KudzuRect) -> CGRect {
    CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
  }

  // MARK: - Touches

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
    currentEvent = event
    for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
      let id = nextTouchID
      nextTouchID += 1
      touchIDs[ObjectIdentifier(touch)] = id
      let point = kudzu(touch.location(in: self))
      apply(session.began(id: id, at: point, time: touch.timestamp))
    }
    currentEvent = nil
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
    currentEvent = event
    for touch in touches {
      guard let id = touchIDs[ObjectIdentifier(touch)] else { continue }
      apply(session.moved(id: id, to: kudzu(touch.location(in: self))))
    }
    currentEvent = nil
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
    currentEvent = event
    for touch in touches.sorted(by: { $0.timestamp < $1.timestamp }) {
      guard let id = touchIDs.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
      apply(session.ended(id: id, at: kudzu(touch.location(in: self)), time: touch.timestamp))
    }
    currentEvent = nil
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
    for touch in touches {
      guard let id = touchIDs.removeValue(forKey: ObjectIdentifier(touch)) else { continue }
      apply(session.cancelled(id: id))
    }
  }

  private func kudzu(_ point: CGPoint) -> KudzuPoint {
    KudzuPoint(x: Double(point.x), y: Double(point.y))
  }

  private func apply(_ events: [KudzuTouchEvent]) {
    for event in events {
      switch event {
      case .feedback:
        feedback.keyDown()
      case .highlight(let ids):
        setPressed(ids)
      case .popup(let text, let frame):
        chrome.popupText = text
        chrome.popupFrame = frame
        chrome.alternates = []
        chrome.alternateFrame = nil
        publishChrome()
      case .hidePopup:
        chrome.popupText = nil
        chrome.popupFrame = nil
        publishChrome()
      case .alternates(let options, let index, let frame):
        chrome.popupText = nil
        chrome.popupFrame = nil
        chrome.alternates = options
        chrome.alternateIndex = index
        chrome.alternateFrame = frame
        publishChrome()
      case .hideAlternates:
        chrome.alternates = []
        chrome.alternateFrame = nil
        publishChrome()
      case .armHold(let id, let delay):
        armHold(id, delay: delay)
      case .disarmHold(let id):
        disarmHold(id)
      case .commit(let text):
        onCommit?(text)
      case .delete:
        onDelete?()
      case .startDeleteRepeat:
        startDeleteRepeat()
      case .stopDeleteRepeat:
        stopDeleteRepeat()
      case .shiftDown:
        onShiftDown?()
      case .shiftUp(let time, let slidOff):
        onShiftUp?(time, slidOff)
      case .board(let board):
        onBoard?(board)
      case .nextKeyboard:
        onNextKeyboard?()
      case .inputModeList:
        onInputModeList?(currentEvent)
      case .dismissKeyboard:
        onDismiss?()
      }
    }
  }

  private func publishChrome() {
    onChrome?(chrome)
  }

  private func setPressed(_ ids: [Int]) {
    guard ids != pressed else { return }
    let previous = pressed
    pressed = ids
    guard baseImage != nil else {
      setNeedsDisplay()
      return
    }
    var dirty = CGRect.null
    for id in Set(previous).union(ids) {
      guard let key = keys.first(where: { $0.id == id }) else { continue }
      let rect = cg(key.frame).insetBy(dx: -KudzuKeyStyle.dirtyOutset, dy: -KudzuKeyStyle.dirtyOutset)
      dirty = dirty.isNull ? rect : dirty.union(rect)
    }
    if dirty.isNull || dirty.isInfinite {
      setNeedsDisplay()
    } else {
      setNeedsDisplay(dirty)
    }
  }

  private func armHold(_ id: Int, delay: Double) {
    disarmHold(id)
    let work = DispatchWorkItem { [weak self] in
      guard let self else { return }
      self.holds[id] = nil
      self.apply(self.session.holdFired(id: id))
    }
    holds[id] = work
    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
  }

  private func disarmHold(_ id: Int) {
    holds.removeValue(forKey: id)?.cancel()
  }

  private func startDeleteRepeat() {
    stopDeleteRepeat()
    deleteRepeating = true
    let timer = DispatchSource.makeTimerSource(queue: .main)
    timer.schedule(
      deadline: .now() + KudzuTouchTiming.deleteRepeatDelay,
      repeating: KudzuTouchTiming.deleteRepeatInterval
    )
    timer.setEventHandler { [weak self] in
      guard let self, self.deleteRepeating else { return }
      self.feedback.keyDown()
      self.onDelete?()
    }
    deleteTimer = timer
    timer.resume()
  }

  private func stopDeleteRepeat() {
    deleteRepeating = false
    deleteTimer?.cancel()
    deleteTimer = nil
  }

  private func refreshAccessibility() {
    isAccessibilityElement = false
    accessibilityElements = keys.map { key in
      let element = UIAccessibilityElement(accessibilityContainer: self)
      element.accessibilityFrameInContainerSpace = cg(key.frame)
      element.accessibilityLabel = spoken(key)
      element.accessibilityTraits = .keyboardKey
      return element
    }
  }

  private func spoken(_ key: KudzuKey) -> String {
    switch key.role {
    case .backspace: return "delete"
    case .shift: return key.lit ? "shift on" : "shift"
    case .nextKeyboard: return "next keyboard"
    case .dismiss: return "dismiss keyboard"
    case .board: return key.label
    case .text:
      if key.insertText == " " { return "space" }
      if key.insertText == "\n" { return key.label }
      return key.label
    }
  }
}

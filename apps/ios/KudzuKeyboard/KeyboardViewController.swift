import Darwin
import os
import UIKit

/// Custom keyboard. The key plane is UIKit, and snippet JSON is read off the
/// main thread after the keys exist.
///
/// The touch path follows the same ideas as Hex's full keyboard
/// (MIT, https://github.com/anomalyco/hex): handle touches on one view,
/// play the click before inserting text, adopt `UIInputViewAudioFeedback`
/// on the input view, and turn off the window's touch delay. Layout,
/// drawing, and snippet expansion are Kudzu's.
final class KeyboardViewController: UIInputViewController {
  /// `KudzuTyper` is a struct. Its methods mutate the buffer and shift state.
  private var typer = KudzuTyper()
  private let cache = KeyboardSnippetCache.shared
  private let plane = KudzuKeyPlaneView()
  private let bar = KudzuSnippetBar()
  private let popup = KudzuPopupView()
  private let alternates = KudzuAlternateBar()
  private var panel: KudzuSnippetPanel?
  /// Kept alive so appearance changes keep calling `traitsChanged`.
  private var traitRegistration: (any UITraitChangeRegistration)?
  private var heightConstraint: NSLayoutConstraint?
  private var barHeightConstraint: NSLayoutConstraint?
  private var observer: UUID?
  private var snippets: [KeyboardSnippet] = []
  private var usingFallback = false
  private var board: KudzuBoard = .letters
  private var field: KudzuFieldKind = .text
  private var returnLabel = "return"
  private var showsGlobe = false
  private var decimalSeparator = "."
  private var shiftHeld = false
  /// Set around our own inserts so the proxy echo does not read the document.
  private var ignoringEcho = false
  private var echoClear: DispatchWorkItem?
  private var didScheduleShiftSync = false
  private var layoutToken: LayoutToken?
  private var loadStarted = CFAbsoluteTimeGetCurrent()
  private var loggedKeys = false
  private var loggedSnippets = false
  private let log = Logger(subsystem: "sh.saeed.kudzu.mobile.keyboard", category: "launch")

  private static let processStart = CFAbsoluteTimeGetCurrent()

  private struct LayoutToken: Equatable {
    var width: Int
    var height: Int
    var board: KudzuBoard
    var field: KudzuFieldKind
    var uppercase: Bool
    var locked: Bool
    var globe: Bool
    var dismiss: Bool
    var returnLabel: String
    var decimal: String
    var dark: Bool
    var insetLeft: Int
    var insetRight: Int
  }

  deinit {
    if let observer { cache.cancel(observer) }
  }

  override func loadView() {
    super.loadView()
    let system = inputView
    // `.default` is clear. `.keyboard` paints its own panel, which would hide
    // the system backdrop behind this extension.
    let input = KudzuInputView(frame: system?.frame ?? .zero, inputViewStyle: .default)
    input.allowsSelfSizing = false
    input.autoresizingMask = system?.autoresizingMask ?? [.flexibleWidth, .flexibleHeight]
    input.translatesAutoresizingMaskIntoConstraints = system?.translatesAutoresizingMaskIntoConstraints ?? true
    input.backgroundColor = .clear
    input.isOpaque = false
    input.clipsToBounds = false
    input.layer.cornerRadius = 0
    inputView = input
    view = input
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    loadStarted = CFAbsoluteTimeGetCurrent()
    primaryLanguage = "en-US"
    view.backgroundColor = .clear
    view.isOpaque = false
    installChrome()
    wirePlane()
    bar.update(pinned: [], enabledCount: 0, needsFullAccess: false, dark: isDark)
    observer = cache.observe { [weak self] snapshot in
      self?.bind(snapshot)
    }
    if hasFullAccess, let snapshot = cache.cached() {
      bind(snapshot)
    }
    cache.refresh()
    traitRegistration = registerForTraitChanges(
      [UITraitUserInterfaceStyle.self, UITraitVerticalSizeClass.self]
    ) { (self: Self, _: UITraitCollection) in
      self.traitsChanged()
    }
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    plane.feedback.allowsHaptics = hasFullAccess
    plane.feedback.prepare()
    decimalSeparator = Locale.current.decimalSeparator ?? "."
    applyField()
    if !hasFullAccess {
      present(snippets: [], fallback: true, settled: true)
    } else if let snapshot = cache.cached() {
      present(snippets: snapshot.snippets, fallback: snapshot.usingFallback, settled: true)
    }
    cache.refresh()
    view.setNeedsUpdateConstraints()
  }

  override func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    view.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    plane.feedback.prepare()
    if !loggedKeys {
      loggedKeys = true
      let sinceLoad = (CFAbsoluteTimeGetCurrent() - loadStarted) * 1000
      let sinceProcess = (CFAbsoluteTimeGetCurrent() - Self.processStart) * 1000
      log.info(
        "keys up \(Int(sinceLoad), privacy: .public) ms after load, \(Int(sinceProcess), privacy: .public) ms after process start, footprint \(self.residentBytes(), privacy: .public) bytes"
      )
    }
    guard !didScheduleShiftSync else { return }
    didScheduleShiftSync = true
    DispatchQueue.main.async { [weak self] in
      self?.syncShiftFromContext()
    }
  }

  override func viewWillDisappear(_ animated: Bool) {
    super.viewWillDisappear(animated)
    plane.cancelTouches()
    popup.isHidden = true
    alternates.isHidden = true
    shiftHeld = false
    echoClear?.cancel()
    ignoringEcho = false
  }

  override func didReceiveMemoryWarning() {
    super.didReceiveMemoryWarning()
    plane.dropCache()
  }

  override func updateViewConstraints() {
    super.updateViewConstraints()
    let height = preferredHeight()
    if let heightConstraint {
      heightConstraint.constant = height
    } else {
      let constraint = view.heightAnchor.constraint(equalToConstant: height)
      constraint.priority = UILayoutPriority(999)
      constraint.isActive = true
      heightConstraint = constraint
    }
    barHeightConstraint?.constant = toolbarHeight()
  }

  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    clearInsertedBackdrop()
    rebuildKeys()
  }

  /// `UIInputView` can insert its own fill behind our chrome. Hide that fill
  /// so the host's keyboard material is what shows between the keys.
  private func clearInsertedBackdrop() {
    for subview in view.subviews {
      if subview === plane || subview === bar || subview === popup || subview === alternates {
        continue
      }
      if let panel, subview === panel { continue }
      let name = String(describing: type(of: subview))
      guard subview is UIVisualEffectView || name.contains("Backdrop") || name.contains("VisualEffect") else {
        continue
      }
      subview.isHidden = true
      subview.backgroundColor = .clear
      subview.alpha = 0
    }
  }

  override func viewSafeAreaInsetsDidChange() {
    super.viewSafeAreaInsetsDidChange()
    layoutToken = nil
    view.setNeedsUpdateConstraints()
  }

  override func textDidChange(_ textInput: UITextInput?) {
    super.textDidChange(textInput)
    guard !ignoringEcho else { return }
    applyField()
    syncShiftFromContext()
  }

  override func selectionDidChange(_ textInput: UITextInput?) {
    super.selectionDidChange(textInput)
    guard !ignoringEcho else { return }
    syncShiftFromContext()
  }

  /// The proxy reports our inserts back on this turn or the next. Keep the
  /// flag up until that echo has been delivered, including across a delete repeat.
  private func markEcho() {
    ignoringEcho = true
    echoClear?.cancel()
    let work = DispatchWorkItem { [weak self] in
      self?.ignoringEcho = false
    }
    echoClear = work
    DispatchQueue.main.async(execute: work)
  }

  // MARK: - Chrome

  private var isDark: Bool { traitCollection.userInterfaceStyle == .dark }

  private func installChrome() {
    bar.translatesAutoresizingMaskIntoConstraints = false
    plane.translatesAutoresizingMaskIntoConstraints = false
    popup.isHidden = true
    alternates.isHidden = true
    view.addSubview(plane)
    view.addSubview(bar)
    view.addSubview(popup)
    view.addSubview(alternates)

    let barHeight = bar.heightAnchor.constraint(equalToConstant: toolbarHeight())
    barHeightConstraint = barHeight
    // Top is the view edge. iOS already inserts space above the input view,
    // so the suggestion row is not also pinned under safeAreaLayoutGuide.top.
    // The key plane stops at the bottom safe area when iOS reports one inside
    // this view. On Face ID phones the globe strip is usually outside, and
    // that inset is then zero.
    NSLayoutConstraint.activate([
      bar.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
      bar.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
      bar.topAnchor.constraint(equalTo: view.topAnchor),
      barHeight,
      plane.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      plane.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      plane.topAnchor.constraint(equalTo: bar.bottomAnchor),
      plane.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor),
    ])
  }

  private func wirePlane() {
    plane.onCommit = { [weak self] text in
      guard let self else { return }
      self.perform(self.typer.commit(text))
    }
    plane.onDelete = { [weak self] in
      guard let self else { return }
      self.typer.deleteBackward()
      self.ignoringEcho = true
      self.textDocumentProxy.deleteBackward()
      self.markEcho()
      self.rebuildKeys()
    }
    plane.onShiftDown = { [weak self] in
      self?.shiftHeld = true
      self?.rebuildKeys()
    }
    plane.onShiftUp = { [weak self] time, slidOff in
      guard let self else { return }
      self.shiftHeld = false
      if !slidOff { self.typer.tapShift(at: time) }
      self.rebuildKeys()
    }
    plane.onBoard = { [weak self] board in
      guard let self else { return }
      self.plane.cancelTouches()
      self.board = board
      self.rebuildKeys()
    }
    plane.onNextKeyboard = { [weak self] in
      self?.advanceToNextInputMode()
    }
    plane.onInputModeList = { [weak self] event in
      guard let self else { return }
      if let event {
        self.handleInputModeList(from: self.plane, with: event)
      } else {
        self.advanceToNextInputMode()
      }
    }
    plane.onDismiss = { [weak self] in
      self?.dismissKeyboard()
    }
    plane.onChrome = { [weak self] chrome in
      self?.apply(chrome)
    }
    bar.onSnippets = { [weak self] in
      self?.togglePanel()
    }
    bar.onChip = { [weak self] snippet in
      self?.insertSnippet(snippet, dismissList: false)
    }
  }

  private func apply(_ chrome: KudzuKeyChrome) {
    if let text = chrome.popupText, let frame = chrome.popupFrame {
      let rect = plane.convert(cg(frame), to: view)
      let width = max(rect.width + 18, 46)
      let height = rect.height + 16
      var bubble = CGRect(x: rect.midX - width / 2, y: rect.minY - height - 4, width: width, height: height)
      bubble.origin.x = min(max(4, bubble.origin.x), max(4, view.bounds.width - bubble.width - 4))
      if bubble.origin.y < 2 { bubble.origin.y = 2 }
      popup.frame = bubble
      popup.show(text, dark: isDark)
    } else {
      popup.isHidden = true
    }
    if let frame = chrome.alternateFrame, !chrome.alternates.isEmpty {
      var rect = plane.convert(cg(frame), to: view)
      rect.origin.x = min(max(2, rect.origin.x), max(2, view.bounds.width - rect.width - 2))
      if rect.origin.y < 2 { rect.origin.y = 2 }
      alternates.frame = rect
      alternates.show(options: chrome.alternates, selected: chrome.alternateIndex, dark: isDark)
    } else {
      alternates.isHidden = true
    }
  }

  private func cg(_ rect: KudzuRect) -> CGRect {
    CGRect(x: rect.x, y: rect.y, width: rect.width, height: rect.height)
  }

  // MARK: - Typing

  private func perform(_ edit: KudzuEdit) {
    let mutating = edit.deletions > 0 || !edit.text.isEmpty
    if mutating { ignoringEcho = true }
    if edit.deletions > 0 {
      for _ in 0..<edit.deletions {
        textDocumentProxy.deleteBackward()
      }
    }
    if !edit.text.isEmpty {
      textDocumentProxy.insertText(edit.text)
    }
    if mutating { markEcho() }
    rebuildKeys()
  }

  private func insertSnippet(_ snippet: KeyboardSnippet, dismissList: Bool) {
    ignoringEcho = true
    textDocumentProxy.insertText(snippet.content)
    markEcho()
    typer.noteExplicitInsert(snippet.content)
    rebuildKeys()
    if dismissList { hidePanel() }
  }

  private func syncShiftFromContext() {
    let before = textDocumentProxy.documentContextBeforeInput ?? ""
    let previous = typer.shift
    typer.sync(before: before)
    if typer.shift != previous {
      rebuildKeys()
    }
  }

  // MARK: - Layout

  private func traitsChanged() {
    view.backgroundColor = .clear
    view.isOpaque = false
    (view as? KudzuInputView)?.backgroundColor = .clear
    (view as? KudzuInputView)?.isOpaque = false
    layoutToken = nil
    bar.update(
      pinned: snippets.filter(\.pinToToolbar),
      enabledCount: snippets.count,
      needsFullAccess: usingFallback || !hasFullAccess,
      dark: isDark
    )
    panel?.reload(snippets: snippets, dark: isDark)
    view.setNeedsUpdateConstraints()
    rebuildKeys()
  }

  private func preferredHeight() -> CGFloat {
    let pad = traitCollection.userInterfaceIdiom == .pad
    let compact = !pad && traitCollection.verticalSizeClass == .compact
    let bar: CGFloat = pad ? 48 : (compact ? 34 : 44)
    let plane = CGFloat(KudzuKeyboardLayout.planeHeight(compact: compact, pad: pad))
    // The system top gap and the Face ID globe strip sit outside this view.
    // Add the bottom safe area only when UIKit reports it inside the view,
    // so a zero inset (strip already outside) is not applied a second time.
    return bar + plane + view.safeAreaInsets.bottom
  }

  private func toolbarHeight() -> CGFloat {
    let pad = traitCollection.userInterfaceIdiom == .pad
    if pad { return 48 }
    if traitCollection.verticalSizeClass == .compact { return 34 }
    return 44
  }

  private func rebuildKeys() {
    let width = plane.bounds.width
    let height = plane.bounds.height
    guard width > 1, height > 1 else { return }
    let uppercase = typer.shift != .off || shiftHeld
    let token = LayoutToken(
      width: Int(width.rounded()),
      height: Int(height.rounded()),
      board: board,
      field: field,
      uppercase: uppercase,
      locked: typer.shift == .locked,
      globe: showsGlobe,
      dismiss: traitCollection.userInterfaceIdiom == .pad,
      returnLabel: returnLabel,
      decimal: decimalSeparator,
      dark: isDark,
      insetLeft: Int(plane.safeAreaInsets.left.rounded()),
      insetRight: Int(plane.safeAreaInsets.right.rounded())
    )
    guard token != layoutToken else { return }
    layoutToken = token
    let keys = KudzuKeyboardLayout.keys(
      KudzuKeyboardLayout.Input(
        width: Double(width),
        height: Double(height),
        board: board,
        field: field,
        uppercase: uppercase,
        shiftLocked: typer.shift == .locked,
        showsGlobe: showsGlobe,
        showsDismiss: token.dismiss,
        returnLabel: returnLabel,
        decimalSeparator: decimalSeparator,
        insetLeft: Double(plane.safeAreaInsets.left),
        insetRight: Double(plane.safeAreaInsets.right)
      )
    )
    plane.setKeys(keys, dark: isDark, boundsWidth: Double(width))
  }

  private func applyField() {
    let nextField = currentField()
    let nextReturn = currentReturnLabel()
    let nextGlobe = needsInputModeSwitchKey
    typer.autocap = currentAutocap()
    var changed = nextReturn != returnLabel || nextGlobe != showsGlobe
    if nextField != field {
      plane.cancelTouches()
      switch nextField {
      case .numberPad:
        board = .numberPad
      case .decimalPad:
        board = .decimalPad
      case .numbers:
        board = .numbers
      default:
        if field == .numberPad || field == .decimalPad || field == .numbers {
          board = .letters
        }
      }
      field = nextField
      changed = true
    }
    returnLabel = nextReturn
    showsGlobe = nextGlobe
    guard changed else { return }
    layoutToken = nil
    rebuildKeys()
  }

  private func currentField() -> KudzuFieldKind {
    let type = (textDocumentProxy.keyboardType as UIKeyboardType?) ?? .default
    switch type {
    case .emailAddress: return .email
    case .URL: return .url
    case .webSearch: return .webSearch
    case .numbersAndPunctuation, .namePhonePad: return .numbers
    case .numberPad, .phonePad, .asciiCapableNumberPad: return .numberPad
    case .decimalPad: return .decimalPad
    default: return .text
    }
  }

  private func currentReturnLabel() -> String {
    let type = (textDocumentProxy.returnKeyType as UIReturnKeyType?) ?? .default
    if type == .go { return "go" }
    if type == .google { return "google" }
    if type == .join { return "join" }
    if type == .next { return "next" }
    if type == .route { return "route" }
    if type == .search { return "search" }
    if type == .send { return "send" }
    if type == .yahoo { return "yahoo" }
    if type == .done { return "done" }
    if type == .emergencyCall { return "emergency" }
    if type == .continue { return "continue" }
    return "return"
  }

  private func currentAutocap() -> KudzuAutocap {
    let type = (textDocumentProxy.autocapitalizationType as UITextAutocapitalizationType?) ?? .sentences
    switch type {
    case .none: return .none
    case .words: return .words
    case .allCharacters: return .all
    default: return .sentences
    }
  }

  // MARK: - Snippets

  private func bind(_ snapshot: KeyboardSnippetCache.Snapshot) {
    if !hasFullAccess {
      present(snippets: [], fallback: true, settled: true)
      return
    }
    present(snippets: snapshot.snippets, fallback: snapshot.usingFallback, settled: true)
  }

  private func present(snippets next: [KeyboardSnippet], fallback: Bool, settled: Bool) {
    let changed = next != snippets || fallback != usingFallback
    snippets = next
    usingFallback = fallback
    if changed { typer.setSnippets(next) }
    bar.update(
      pinned: next.filter(\.pinToToolbar),
      enabledCount: next.count,
      needsFullAccess: fallback || !hasFullAccess,
      dark: isDark
    )
    panel?.reload(snippets: next, dark: isDark)
    guard settled, !loggedSnippets else { return }
    loggedSnippets = true
    let ms = (CFAbsoluteTimeGetCurrent() - loadStarted) * 1000
    log.info(
      "snippets \(next.count, privacy: .public) settled \(Int(ms), privacy: .public) ms after load, fallback \(fallback, privacy: .public)"
    )
  }

  private func togglePanel() {
    if panel?.isHidden == false {
      hidePanel()
      return
    }
    let list = panel ?? makePanel()
    panel = list
    view.bringSubviewToFront(list)
    list.show(snippets: snippets, dark: isDark)
  }

  private func makePanel() -> KudzuSnippetPanel {
    let list = KudzuSnippetPanel()
    list.translatesAutoresizingMaskIntoConstraints = false
    list.onSelect = { [weak self] snippet in
      self?.insertSnippet(snippet, dismissList: true)
    }
    list.onClose = { [weak self] in
      self?.hidePanel()
    }
    view.addSubview(list)
    NSLayoutConstraint.activate([
      list.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      list.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      list.topAnchor.constraint(equalTo: view.topAnchor),
      list.bottomAnchor.constraint(equalTo: view.bottomAnchor),
    ])
    return list
  }

  private func hidePanel() {
    panel?.isHidden = true
    panel?.accessibilityViewIsModal = false
  }

  private func residentBytes() -> Int {
    var info = task_vm_info_data_t()
    var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let result = withUnsafeMutablePointer(to: &info) {
      $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
      }
    }
    guard result == KERN_SUCCESS else { return 0 }
    return Int(info.phys_footprint)
  }
}

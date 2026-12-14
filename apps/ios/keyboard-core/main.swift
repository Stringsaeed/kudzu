import Foundation

/// Engine checks and timings for the keyboard. This file is not in the Xcode
/// target. Run it with the system Swift compiler from `apps/ios`:
///
///     swiftc -O \
///       KudzuKeyboard/Engine/*.swift \
///       Shared/SnippetLibraryStore.swift \
///       keyboard-core/main.swift \
///       -o /tmp/kudzu-keyboard-tests && /tmp/kudzu-keyboard-tests

var failures = 0

func check(_ condition: Bool, _ message: String) {
  if !condition {
    failures += 1
    fputs("FAIL \(message)\n", stderr)
  }
}

func commitEvent(_ events: [KudzuTouchEvent]) -> String? {
  for event in events {
    if case .commit(let text) = event { return text }
  }
  return nil
}

func hasDelete(_ events: [KudzuTouchEvent]) -> Bool {
  events.contains { if case .delete = $0 { return true }; return false }
}

func hasEvent(_ events: [KudzuTouchEvent], _ match: (KudzuTouchEvent) -> Bool) -> Bool {
  events.contains(where: match)
}

func center(_ key: KudzuKey) -> KudzuPoint {
  KudzuPoint(x: key.frame.midX, y: key.frame.midY)
}

func layout(
  _ board: KudzuBoard,
  field: KudzuFieldKind = .text,
  width: Double = 390,
  height: Double = 216,
  insetLeft: Double = 0,
  insetRight: Double = 0
) -> [KudzuKey] {
  KudzuKeyboardLayout.keys(
    KudzuKeyboardLayout.Input(
      width: width,
      height: height,
      board: board,
      field: field,
      uppercase: false,
      shiftLocked: false,
      showsGlobe: true,
      showsDismiss: false,
      returnLabel: "return",
      decimalSeparator: ".",
      insetLeft: insetLeft,
      insetRight: insetRight
    )
  )
}

func key(_ keys: [KudzuKey], label: String) -> KudzuKey? {
  keys.first { $0.label == label }
}

func snippet(_ id: String, triggers: [String], content: String) -> KeyboardSnippet {
  KeyboardSnippet(id: id, name: id, triggers: triggers, content: content, pinToToolbar: false)
}

func testTriggers() {
  let data = """
  {"version":1,"snippets":[
    {"id":"off","name":"Off","triggers":[";no"],"content":"nope","isEnabled":false,"extra":"keep"},
    {"id":"on","name":"On","triggers":[";yes",""],"content":"yep","pinToToolbar":true},
    {"id":"bare","name":"Bare","triggers":["ab"],"content":"bare"}
  ]}
  """.data(using: .utf8)!
  let loaded = KeyboardSnippet.load(from: data)
  check(loaded.map(\.id) == ["on", "bare"], "disabled rows stay out of the keyboard, got \(loaded.map(\.id))")
  check(loaded.first?.pinToToolbar == true, "pin flag decodes")

  let root = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
  let rows = (root["snippets"] as! [[String: Any]]).compactMap(SnippetLibraryStore.Snippet.from(dictionary:))
  check(rows.count == 3, "host decode keeps disabled rows")
  check(rows[0].isEnabled == false, "host sees isEnabled false")
  check(rows[0].raw["extra"] as? String == "keep", "host keeps unknown keys")

  let index = TriggerIndex(snippets: loaded)
  check(index.match(buffer: ";yes")?.snippet.id == "on", "trigger match")
  check(index.match(buffer: ";no") == nil, "disabled trigger is absent")
  check(index.match(buffer: "zz") == nil, "empty trigger is not a match")

  let tied = [
    snippet("first", triggers: ["ab"], content: "one"),
    snippet("second", triggers: ["ab"], content: "two"),
    snippet("long", triggers: ["cab"], content: "three"),
    snippet("case", triggers: [";Sig"], content: "case"),
  ]
  let ties = TriggerIndex(snippets: tied)
  check(ties.match(buffer: "xxab")?.snippet.id == "first", "equal length keeps the earlier snippet")
  check(ties.match(buffer: "cab")?.snippet.id == "long", "longer trigger wins")
  check(ties.match(buffer: ";sig") == nil, "triggers are case sensitive")

  let hostSnippets = tied.map { item in
    SnippetLibraryStore.Snippet.from(dictionary: [
      "id": item.id,
      "name": item.name,
      "triggers": item.triggers,
      "content": item.content,
      "isEnabled": true,
    ])!
  }
  for buffer in ["xxab", "cab", ";sig", ";yes", "ab"] {
    let old = TriggerMatcher.match(buffer: buffer, snippets: hostSnippets)?.trigger
    let new = TriggerIndex(snippets: tied).match(buffer: buffer)?.trigger
    check(old == new, "index agrees with TriggerMatcher for \(buffer): \(String(describing: old)) vs \(String(describing: new))")
  }
}

func testTyping() {
  var shift = KudzuTyper()
  shift.tapShift(at: 1)
  check(shift.shift == .once, "one shift tap")
  shift.tapShift(at: 1.2)
  check(shift.shift == .locked, "double tap locks")
  shift.sync(before: "hello")
  check(shift.shift == .locked, "a context sync leaves caps lock on")

  var disarmed = KudzuTyper()
  disarmed.tapShift(at: 1)
  _ = disarmed.commit("a")
  disarmed.tapShift(at: 1.2)
  check(disarmed.shift == .once, "a letter between taps does not lock")

  var caps = KudzuTyper()
  check(KudzuAutocap.wantsShift(before: ".", mode: .sentences) == false, "a period alone does not shift")
  check(KudzuAutocap.wantsShift(before: ". ", mode: .sentences) == true, "space after a period shifts")
  _ = caps.commit("a")
  let period = caps.commit(".")
  check(period.shift == .off, "shift stays off after a period")
  let after = caps.commit(" ")
  check(after.shift == .once, "shift turns on after a sentence")

  var periodSpace = KudzuTyper()
  _ = periodSpace.commit("a")
  _ = periodSpace.commit(" ")
  let doubled = periodSpace.commit(" ")
  check(doubled.deletions == 1 && doubled.text == ". ", "double space becomes a period, got \(doubled)")
  check(doubled.shift == .once, "double space turns shift on")

  var expand = KudzuTyper()
  expand.setSnippets([snippet("sig", triggers: [";sig"], content: "Best regards")])
  _ = expand.commit(";")
  _ = expand.commit("s")
  _ = expand.commit("i")
  let expanded = expand.commit("g")
  check(expanded.deletions == 3 && expanded.text == "Best regards", "expansion deletes the typed prefix, got \(expanded)")

  var longer = KudzuTyper()
  longer.setSnippets([
    snippet("short", triggers: [";s"], content: "short"),
    snippet("long", triggers: [";sig"], content: "long"),
  ])
  _ = longer.commit(";sig")
  // The whole suffix is one insert, so nothing is already in the field.
  let whole = longer
  check(whole.shift == .off, "expansion settles shift")

  var fresh = KudzuTyper()
  fresh.setSnippets([
    snippet("short", triggers: [";s"], content: "short"),
    snippet("long", triggers: [";sig"], content: "long"),
  ])
  let oneShot = fresh.commit(";sig")
  check(oneShot.text == "long" && oneShot.deletions == 0, "longer trigger wins when the buffer arrives at once")

  var chip = KudzuTyper()
  chip.setSnippets([snippet("sig", triggers: [";sig"], content: "hello ;si")])
  _ = chip.commit(";")
  _ = chip.commit("s")
  chip.noteExplicitInsert("hello ;si")
  let finished = chip.commit("g")
  check(finished.deletions == 3 && finished.text == "hello ;si", "a trigger at the end of a chip still expands")

  var stale = KudzuTyper()
  stale.setSnippets([snippet("sig", triggers: [";sig"], content: "hello")])
  _ = stale.commit(";")
  _ = stale.commit("s")
  stale.noteExplicitInsert("hello")
  let plain = stale.commit("i")
  check(plain.text == "i" && plain.deletions == 0, "a chip replaces the typed prefix")
}

func testSpacing() {
  let phoneH = KudzuKeyboardLayout.planeHeight(compact: false, pad: false)
  check(phoneH == 187, "portrait plane fits 36pt caps, 11pt gaps, and a 5pt edge")
  let phone = layout(.letters, width: 390, height: phoneH)
  let top = phone.filter { $0.row == 0 }.map(\.frame.y).min() ?? -1
  let bottom = phone.map(\.frame.maxY).max() ?? -1
  check(abs(top - 5) < 0.01, "portrait top gap is the side margin, y \(top)")
  check(abs(phoneH - bottom - 5) < 0.01, "portrait bottom gap is the side margin, leftover \(phoneH - bottom)")
  check(abs((key(phone, label: "q")?.frame.height ?? 0) - 36) < 0.01, "portrait keys stay 36pt")

  let se = layout(.letters, width: 375, height: phoneH)
  let seBottom = se.map(\.frame.maxY).max() ?? 0
  check(abs(phoneH - seBottom - 5) < 0.01, "SE portrait uses the plane, leftover \(phoneH - seBottom)")
  check(abs((key(se, label: "q")?.frame.height ?? 0) - 36) < 0.01, "SE portrait keys stay 36pt")

  let landH = KudzuKeyboardLayout.planeHeight(compact: true, pad: false)
  let land = layout(.letters, width: 667, height: landH)
  let landTop = land.filter { $0.row == 0 }.map(\.frame.y).min() ?? -1
  let landBottom = land.map(\.frame.maxY).max() ?? 0
  check(abs(landTop - 3) < 0.01, "SE landscape top gap is 3, got \(landTop)")
  check(abs(landH - landBottom - 3) < 0.01, "SE landscape bottom gap is 3, leftover \(landH - landBottom)")

  let wide = layout(.letters, width: 874, height: landH, insetLeft: 59, insetRight: 59)
  let minX = wide.map(\.frame.x).min() ?? 0
  let maxX = wide.map(\.frame.maxX).max() ?? 0
  let wideBottom = wide.map(\.frame.maxY).max() ?? 0
  check(minX >= 61, "landscape island keys clear the leading safe area, x \(minX)")
  check(maxX <= 874 - 61, "landscape island keys clear the trailing safe area, x \(maxX)")
  check(abs(landH - wideBottom - 3) < 0.01, "landscape island bottom gap stays 3, leftover \(landH - wideBottom)")

  let padH = KudzuKeyboardLayout.planeHeight(compact: false, pad: true)
  let pad = layout(.letters, width: 768, height: padH)
  let padBottom = pad.map(\.frame.maxY).max() ?? 0
  check(abs((key(pad, label: "q")?.frame.height ?? 0) - 54) < 0.01, "iPad keys stay 54pt")
  check(abs(padH - padBottom - 5) < 0.01, "iPad bottom gap is 5, leftover \(padH - padBottom)")
}

func testTouches() {
  let keys = layout(.letters)
  check(keys.filter { $0.row == 0 }.count == 10, "top letter row has 10 keys")
  check(keys.filter { $0.row == 1 }.count == 9, "home row has 9 keys")
  check(key(keys, label: ";") != nil, "letters keep the semicolon key")

  let email = layout(.letters, field: .email)
  check(key(email, label: "@") != nil && key(email, label: ";") != nil, "email row has @ and semicolon")

  let numbers = layout(.numbers)
  check(numbers.filter { $0.row == 0 }.count == 10, "number row has 10 keys")
  check(numbers.filter { $0.row == 1 }.count == 10, "symbol row on the number page has 10 keys")

  let width = 390.0
  let height = 216.0
  var holes = 0
  var y = 0.0
  while y <= height {
    var x = 0.0
    while x <= width {
      if KudzuKeyboardLayout.hitTest(keys, KudzuPoint(x: x, y: y)) == nil { holes += 1 }
      x += 8
    }
    y += 8
  }
  check(holes == 0, "hit targets cover the board, holes \(holes)")
  check(KudzuKeyboardLayout.hitTest(keys, KudzuPoint(x: 0, y: 0)) != nil, "top left hits a key")
  check(KudzuKeyboardLayout.hitTest(keys, KudzuPoint(x: width, y: height)) != nil, "bottom right hits a key")
  if let q = key(keys, label: "q"), let w = key(keys, label: "w") {
    let gap = KudzuPoint(x: (q.frame.maxX + w.frame.x) / 2, y: q.frame.midY)
    let hit = KudzuKeyboardLayout.hitTest(keys, gap)
    check(hit?.label == "q" || hit?.label == "w", "a gap tap hits a neighbor")
  } else {
    check(false, "q and w exist")
  }

  guard let q = key(keys, label: "q"), let w = key(keys, label: "w"), let a = key(keys, label: "a"),
        let backspace = keys.first(where: { $0.role == .backspace }),
        let globe = keys.first(where: { $0.role == .nextKeyboard })
  else {
    check(false, "fixture keys exist")
    return
  }

  var session = KudzuTouchSession()
  session.keys = keys
  session.boundsWidth = width
  let down = session.began(id: 1, at: center(q), time: 1)
  check(down.first == .feedback, "feedback is the first event")
  check(commitEvent(down) == nil, "a letter is not inserted on touch down")
  check(hasEvent(down) { if case .popup = $0 { return true }; return false }, "touch down raises the popup")

  let rollover = session.began(id: 2, at: center(w), time: 1.05)
  let feedbackAt = rollover.firstIndex(of: .feedback) ?? -1
  let commitAt = rollover.firstIndex { if case .commit = $0 { return true }; return false } ?? -1
  check(feedbackAt >= 0 && commitAt > feedbackAt, "the new finger's click happens before the previous letter inserts")
  check(commitEvent(rollover) == "q", "rollover inserts the first letter")
  let releaseFirst = session.ended(id: 1, at: center(q), time: 1.1)
  check(commitEvent(releaseFirst) == nil, "the first finger does not insert again")
  let releaseSecond = session.ended(id: 2, at: center(w), time: 1.2)
  check(commitEvent(releaseSecond) == "w", "the second finger inserts on release")

  var slide = KudzuTouchSession()
  slide.keys = keys
  slide.boundsWidth = width
  _ = slide.began(id: 1, at: center(q), time: 2)
  let missed = slide.ended(id: 1, at: KudzuPoint(x: -40, y: -40), time: 2.1)
  check(commitEvent(missed) == nil, "sliding off the board does not insert")

  var deleting = KudzuTouchSession()
  deleting.keys = keys
  deleting.boundsWidth = width
  let deleteDown = deleting.began(id: 1, at: center(backspace), time: 3)
  check(hasDelete(deleteDown), "delete happens on touch down")
  let deleteUp = deleting.ended(id: 1, at: center(backspace), time: 3.1)
  check(!hasDelete(deleteUp), "delete does not repeat on release")

  var held = KudzuTouchSession()
  held.keys = keys
  held.boundsWidth = width
  _ = held.began(id: 1, at: center(a), time: 4)
  let opened = held.holdFired(id: 1)
  check(hasEvent(opened) { if case .alternates = $0 { return true }; return false }, "a hold opens alternates")
  let bar = KudzuTouchSession.alternateBar(key: a, count: a.alternates.count, boundsWidth: width)
  let cell = bar.width / Double(a.alternates.count)
  _ = held.moved(id: 1, to: KudzuPoint(x: bar.x + cell * 1.5, y: a.frame.midY))
  let chosen = held.ended(id: 1, at: KudzuPoint(x: bar.x + cell * 1.5, y: a.frame.midY), time: 4.4)
  check(commitEvent(chosen) == a.alternates[1], "release inserts the selected alternate, got \(String(describing: commitEvent(chosen)))")

  var globeShort = KudzuTouchSession()
  globeShort.keys = keys
  globeShort.boundsWidth = width
  _ = globeShort.began(id: 1, at: center(globe), time: 5)
  let next = globeShort.ended(id: 1, at: center(globe), time: 5.2)
  check(hasEvent(next) { if case .nextKeyboard = $0 { return true }; return false }, "a short globe tap switches keyboards")

  var globeLong = KudzuTouchSession()
  globeLong.keys = keys
  globeLong.boundsWidth = width
  _ = globeLong.began(id: 1, at: center(globe), time: 6)
  let menu = globeLong.ended(id: 1, at: center(globe), time: 6.6)
  check(hasEvent(menu) { if case .inputModeList = $0 { return true }; return false }, "a held globe opens the keyboard list")
}

func libraryData(count: Int) -> Data {
  var rows: [[String: Any]] = []
  rows.reserveCapacity(count)
  for index in 0..<count {
    rows.append([
      "id": "id-\(index)",
      "name": "Name \(index)",
      "triggers": [";t\(index)", "trigger\(index)"],
      "content": "content \(index) " + String(repeating: "x", count: 32),
      "isEnabled": true,
      "pinToToolbar": index < 8,
      "createdAt": "2026-01-01T00:00:00Z",
      "updatedAt": "2026-01-01T00:00:00Z",
      "extraDesktop": "formatting-\(index)",
    ])
  }
  return try! JSONSerialization.data(withJSONObject: ["version": 1, "snippets": rows])
}

func hostChecksum(_ data: Data) -> Int {
  let root = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
  let rows = root["snippets"] as! [[String: Any]]
  let snippets = rows.compactMap(SnippetLibraryStore.Snippet.from(dictionary:))
  var total = 0
  for snippet in snippets {
    total &+= snippet.content.count
    total &+= snippet.raw.count
  }
  return total
}

func keyboardChecksum(_ data: Data) -> Int {
  var total = 0
  for snippet in KeyboardSnippet.load(from: data) {
    total &+= snippet.content.count
    total &+= snippet.triggers.count
  }
  return total
}

func measure(_ name: String, iterations: Int, body: () -> Int) -> Int {
  _ = body()
  let start = Date()
  var checksum = 0
  for _ in 0..<iterations {
    checksum &+= body()
  }
  let ms = Date().timeIntervalSince(start) * 1000
  let per = ms / Double(iterations)
  print(String(format: "BENCH %@ n=%d total_ms=%.2f per_ms=%.3f checksum=%d", name, iterations, ms, per, checksum))
  return checksum
}

func benchmark() {
  for count in [500, 4000] {
    let data = libraryData(count: count)
    let host = measure("host-json-\(count)", iterations: 20) { hostChecksum(data) }
    let keyboard = measure("keyboard-json-\(count)", iterations: 20) { keyboardChecksum(data) }
    check(host != 0 && keyboard != 0, "json checksums are live")
  }

  let count = 1000
  let data = libraryData(count: count)
  let root = try! JSONSerialization.jsonObject(with: data) as! [String: Any]
  let hostSnippets = (root["snippets"] as! [[String: Any]]).compactMap(SnippetLibraryStore.Snippet.from(dictionary:))
  let keyboardSnippets = KeyboardSnippet.load(from: data)
  let index = TriggerIndex(snippets: keyboardSnippets)
  var buffers: [String] = []
  buffers.reserveCapacity(2000)
  for index in 0..<2000 {
    if index % 5 == 0 {
      buffers.append("hello ;t\(index % count)")
    } else if index % 5 == 1 {
      buffers.append("prefix trigger\(index % count)")
    } else {
      buffers.append("no match \(index)")
    }
  }
  let oldSum = measure("trigger-scan-1000x2000", iterations: 5) {
    var total = 0
    for buffer in buffers {
      total &+= TriggerMatcher.match(buffer: buffer, snippets: hostSnippets)?.trigger.count ?? 0
    }
    return total
  }
  let newSum = measure("trigger-index-1000x2000", iterations: 5) {
    var total = 0
    for buffer in buffers {
      total &+= index.match(buffer: buffer)?.trigger.count ?? 0
    }
    return total
  }
  check(oldSum == newSum, "indexed matches equal the scan, \(oldSum) vs \(newSum)")

  let keys = layout(.letters)
  let letters = keys.filter { $0.role == .text && ($0.insertText?.count ?? 0) == 1 }
  check(!letters.isEmpty, "letter keys exist for the touch bench")
  let touchSum = measure("touch-and-type-500", iterations: 20) {
    var session = KudzuTouchSession()
    session.keys = keys
    session.boundsWidth = 390
    var typer = KudzuTyper()
    typer.setSnippets(keyboardSnippets)
    var total = 0
    for index in 0..<500 {
      let key = letters[index % letters.count]
      let began = session.began(id: 1, at: center(key), time: Double(index))
      total &+= began.count
      let ended = session.ended(id: 1, at: center(key), time: Double(index) + 0.05)
      if let text = commitEvent(ended) {
        let edit = typer.commit(text)
        total &+= edit.text.count &+ edit.deletions
      }
    }
    return total
  }
  check(touchSum != 0, "touch bench did work")
}

func rssKB() -> Int {
  guard let text = try? String(contentsOfFile: "/proc/self/status", encoding: .utf8) else { return 0 }
  for line in text.split(separator: "\n") where line.hasPrefix("VmRSS:") {
    let fields = line.split(whereSeparator: { $0 == " " || $0 == "\t" })
    if fields.count >= 2, let value = Int(fields[1]) { return value }
  }
  return 0
}

if let mode = CommandLine.arguments.dropFirst().first, mode == "mem-host" || mode == "mem-keyboard" {
  let data = libraryData(count: 4000)
  let baseline = rssKB()
  if mode == "mem-host" {
    let rows = (try! JSONSerialization.jsonObject(with: data) as! [String: Any])["snippets"] as! [[String: Any]]
    let snippets = rows.compactMap(SnippetLibraryStore.Snippet.from(dictionary:))
    let rawEntries = snippets.reduce(0) { $0 + $1.raw.count }
    print(
      "MEM mode=host json_bytes=\(data.count) baseline_kb=\(baseline) rss_kb=\(rssKB()) count=\(snippets.count) raw_entries=\(rawEntries) sample=\(snippets[0].content.count)"
    )
  } else {
    let snippets = KeyboardSnippet.load(from: data)
    print(
      "MEM mode=keyboard json_bytes=\(data.count) baseline_kb=\(baseline) rss_kb=\(rssKB()) count=\(snippets.count) sample=\(snippets[0].content.count)"
    )
  }
  exit(0)
}

testTriggers()
testTyping()
testSpacing()
testTouches()
benchmark()

if failures > 0 {
  fputs("\(failures) failure(s)\n", stderr)
  exit(1)
}
print("OK")

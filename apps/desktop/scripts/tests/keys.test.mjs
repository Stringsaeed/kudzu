import assert from "node:assert/strict"
import * as module from "node:module"
import test from "node:test"

import * as loader from "./typescript-loader.mjs"

// Same loader as the formatting tests: type-check stays with tsc, this only runs the logic.
if (module.registerHooks) module.registerHooks(loader)
else module.register(new URL("./typescript-loader.mjs", import.meta.url))

const {
  acceleratorAccessibleName,
  acceleratorFromEvent,
  acceleratorLabels,
  keyLabels,
  speakLabels,
  spokenShortcut,
} = await import("../../lib/keys.ts")

function press(extra) {
  return { ctrlKey: false, altKey: false, shiftKey: false, metaKey: false, code: "", key: "", ...extra }
}

test("partial modifier chords keep their own glyphs", () => {
  assert.deepEqual(acceleratorLabels("Control+Alt+Space", true), ["⌃", "⌥", "Space"])
  assert.deepEqual(acceleratorLabels("Control+Alt+V", true), ["⌃", "⌥", "V"])
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+Space", true), ["⌃", "⌥", "⇧", "Space"])
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+V", true), ["⌃", "⌥", "⇧", "V"])
  assert.deepEqual(acceleratorLabels("Command+Shift+K", true), ["⌘", "⇧", "K"])
  assert.deepEqual(acceleratorLabels("Control+Option+Command+K", true), ["⌃", "⌥", "⌘", "K"])
  assert.deepEqual(acceleratorLabels("CmdOrCtrl+Shift+P", true), ["⌘", "⇧", "P"])
  assert.deepEqual(keyLabels("mod+shift+k", true), ["⌘", "⇧", "K"])
  assert.deepEqual(keyLabels("mod+enter", true), ["⌘", "↵"])
  assert.deepEqual(keyLabels("shift+?", true), ["⇧", "?"])
  assert.equal(spokenShortcut("mod+enter", true), "Command Return")
  assert.equal(spokenShortcut("mod+shift+p", true), "Command Shift P")
  assert.equal(acceleratorAccessibleName("Control+Alt+Space", true), "⌃ ⌥ Space")
})

test("four modifiers collapse to the Hyper glyph, in any order", () => {
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+Command+K", true), ["✦", "K"])
  assert.deepEqual(acceleratorLabels("Command+Option+Shift+Ctrl+Space", true), ["✦", "Space"])
  assert.deepEqual(acceleratorLabels("shift+super+alt+control+F5", true), ["✦", "F5"])
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+Meta+1", true), ["✦", "1"])
  assert.deepEqual(acceleratorLabels("CommandOrControl+Control+Alt+Shift+K", true), ["✦", "K"])
  assert.deepEqual(acceleratorLabels("control+alt+shift+cmd+Semicolon", true), ["✦", "Semicolon"])
  assert.deepEqual(keyLabels("ctrl+alt+shift+mod+p", true), ["✦", "P"])
  assert.equal(spokenShortcut("ctrl+alt+shift+mod+k", true), "Hyper K")
  assert.equal(spokenShortcut("mod+ctrl+option+shift+space", true), "Hyper Space")
  assert.equal(acceleratorAccessibleName("Control+Alt+Shift+Command+Space", true), "Hyper Space")
  assert.equal(speakLabels(["✦", "K"]), "Hyper K")
  assert.equal(speakLabels(["⌃", "⌥", "Space"]), "Control Option Space")
})

test("a saved Hyper accelerator still displays on a machine that is not a Mac", () => {
  assert.deepEqual(keyLabels("mod+shift+k", false), ["Ctrl", "Shift", "K"])
  assert.deepEqual(acceleratorLabels("Control+Alt+Space", false), ["Ctrl", "Alt", "Space"])
  assert.deepEqual(acceleratorLabels("Command+Shift+K", false), ["Win", "Shift", "K"])
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+K", false), ["Ctrl", "Alt", "Shift", "K"])
  // The stored string is the Mac chord. Viewing it elsewhere still means Hyper.
  assert.deepEqual(acceleratorLabels("Control+Alt+Shift+Command+K", false), ["✦", "K"])
  // Off Mac, mod is Control, so mod+ctrl is not a fourth modifier.
  assert.deepEqual(keyLabels("mod+ctrl+alt+shift+k", false), ["Ctrl", "Ctrl", "Alt", "Shift", "K"])
  assert.equal(spokenShortcut("mod+enter", false), "Control Enter")
})

test("recording Hyper stores the four modifiers and displays as Hyper plus the key", () => {
  const accel = acceleratorFromEvent(press({ ctrlKey: true, altKey: true, shiftKey: true, metaKey: true, code: "KeyK" }), true)
  assert.equal(accel, "Control+Alt+Shift+Command+K")
  assert.equal(accel.includes("Hyper"), false)
  assert.deepEqual(acceleratorLabels(accel, true), ["✦", "K"])

  const partial = acceleratorFromEvent(press({ ctrlKey: true, altKey: true, shiftKey: true, code: "KeyK" }), true)
  assert.equal(partial, "Control+Alt+Shift+K")
  assert.deepEqual(acceleratorLabels(partial, true), ["⌃", "⌥", "⇧", "K"])

  const commandless = acceleratorFromEvent(press({ ctrlKey: true, altKey: true, metaKey: true, code: "KeyK" }), true)
  assert.equal(commandless, "Control+Alt+Command+K")
  assert.deepEqual(acceleratorLabels(commandless, true), ["⌃", "⌥", "⌘", "K"])

  assert.equal(acceleratorFromEvent(press({ shiftKey: true, code: "KeyA" }), true), null)
  assert.equal(acceleratorFromEvent(press({ ctrlKey: true, altKey: true, shiftKey: true, metaKey: true, code: "ShiftLeft" }), true), null)

  const offMac = acceleratorFromEvent(press({ ctrlKey: true, altKey: true, shiftKey: true, metaKey: true, code: "Space" }), false)
  assert.equal(offMac, "Control+Alt+Shift+Super+Space")
  assert.deepEqual(acceleratorLabels(offMac, true), ["✦", "Space"])
})

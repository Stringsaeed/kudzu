// Keyboard helpers: one shortcut grammar ("mod+shift+k") shared by handlers and hint labels.
//
// The Hyper key is Control, Option, Shift, and Command held together, usually one physical key
// from Karabiner, Raycast, or Hyperkey. Accelerators stay stored as those four modifiers so
// global shortcut registration is unchanged. Display collapses them to ✦, the mark Raycast uses.

export const isMac = typeof navigator !== "undefined" ? /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent) : true

/** Single glyph for a Hyper chord. U+2726, the same mark Raycast draws. */
export const HYPER_GLYPH = "✦"

const MAC_SYMBOLS: Record<string, string> = {
  mod: "⌘", cmd: "⌘", ctrl: "⌃", control: "⌃", alt: "⌥", option: "⌥", shift: "⇧",
  enter: "↵", backspace: "⌫", delete: "⌫", escape: "esc", up: "↑", down: "↓", left: "←", right: "→", tab: "⇥", space: "Space",
}
const OTHER_SYMBOLS: Record<string, string> = {
  mod: "Ctrl", cmd: "Ctrl", ctrl: "Ctrl", control: "Ctrl", alt: "Alt", option: "Alt", shift: "Shift",
  enter: "Enter", backspace: "Backspace", delete: "Del", escape: "Esc", up: "↑", down: "↓", left: "←", right: "→", tab: "Tab", space: "Space",
}

type ModifierKind = "ctrl" | "alt" | "shift" | "cmd"

/** Which Hyper modifier a token is. `mod` and CommandOrControl follow the platform: Command on Mac, Control elsewhere. */
function modifierKind(token: string, mac: boolean): ModifierKind | null {
  switch (token.toLowerCase()) {
    case "ctrl":
    case "control":
      return "ctrl"
    case "alt":
    case "option":
      return "alt"
    case "shift":
      return "shift"
    case "cmd":
    case "command":
    case "meta":
    case "super":
      return "cmd"
    case "mod":
    case "cmdorctrl":
    case "commandorcontrol":
      return mac ? "cmd" : "ctrl"
    default:
      return null
  }
}

function isHyper(parts: string[], mac: boolean): boolean {
  const kinds = new Set<ModifierKind>()
  for (const part of parts) {
    const kind = modifierKind(part, mac)
    if (kind) kinds.add(kind)
  }
  return kinds.size === 4
}

/** Labels each token, or replaces a full Hyper chord with one mark and the remaining keys, in order. */
function mapParts(parts: string[], mac: boolean, label: (token: string) => string, hyper: string): string[] {
  if (!isHyper(parts, mac)) return parts.map(label)
  const out: string[] = []
  let placed = false
  for (const part of parts) {
    if (modifierKind(part, mac)) {
      if (!placed) {
        out.push(hyper)
        placed = true
      }
    } else {
      out.push(label(part))
    }
  }
  return out
}

function symbols(mac: boolean): Record<string, string> {
  return mac ? MAC_SYMBOLS : OTHER_SYMBOLS
}

function comboLabel(token: string, mac: boolean): string {
  return symbols(mac)[token.toLowerCase()] ?? (token.length === 1 ? token.toUpperCase() : token)
}

function acceleratorToken(token: string, mac: boolean): string {
  const k = token.toLowerCase()
  if (k === "commandorcontrol" || k === "cmdorctrl") return mac ? "⌘" : "Ctrl"
  if (k === "super" || k === "command" || k === "cmd" || k === "meta") return mac ? "⌘" : "Win"
  return symbols(mac)[k] ?? (token.length === 1 ? token.toUpperCase() : token)
}

/** Splits a shortcut into display keys: "mod+shift+k" → ["⌘", "⇧", "K"]. `mac` overrides this machine (tests). */
export function keyLabels(combo: string, mac = isMac): string[] {
  return mapParts(combo.split("+"), mac, (token) => comboLabel(token, mac), HYPER_GLYPH)
}

/** Whether a keyboard event matches a combo such as "mod+k", "shift+?", "alt+up". */
export function matches(e: KeyboardEvent | React.KeyboardEvent, combo: string): boolean {
  const parts = combo.toLowerCase().split("+")
  const key = parts[parts.length - 1]
  const want = new Set(parts.slice(0, -1))
  const mod = isMac ? e.metaKey : e.ctrlKey
  if (want.has("mod") !== mod) return false
  if (!isMac && want.has("mod") && e.metaKey) return false
  if (isMac && !want.has("ctrl") && e.ctrlKey) return false
  if (want.has("ctrl") && !e.ctrlKey) return false
  if (want.has("alt") !== e.altKey) return false
  // Shift is implied for symbols like "?"; only enforce it when asked for, or for letters.
  if (want.has("shift") && !e.shiftKey) return false
  if (!want.has("shift") && e.shiftKey && /^[a-z0-9]$|^(enter|backspace|delete|up|down|tab)$/.test(key)) return false
  const k = e.key.toLowerCase()
  const named: Record<string, string> = {
    up: "arrowup",
    down: "arrowdown",
    left: "arrowleft",
    right: "arrowright",
    esc: "escape",
    space: " ",
    del: "delete",
  }
  if (named[key]) return k === named[key]
  if (key.length === 1 && /[a-z0-9]/.test(key)) return k === key || e.code.toLowerCase() === (/[0-9]/.test(key) ? `digit${key}` : `key${key}`)
  return k === key
}

/** True when the event target is a text-editing surface (typing shouldn't trigger shortcuts). */
export function isEditable(target: EventTarget | null): boolean {
  if (!(target instanceof HTMLElement)) return false
  if (target.isContentEditable) return true
  const tag = target.tagName
  if (tag === "TEXTAREA") return true
  if (tag === "INPUT") {
    const type = (target as HTMLInputElement).type
    return !["checkbox", "radio", "button", "submit", "range"].includes(type)
  }
  return !!target.closest(".cm-editor")
}

/** Accelerator string ("Control+Alt+Space") → display keys. A Hyper chord is ["✦", key]. */
export function acceleratorLabels(accel: string, mac = isMac): string[] {
  return mapParts(accel.split("+"), mac, (token) => acceleratorToken(token, mac), HYPER_GLYPH)
}

/** Accessible name for an accelerator. The Hyper glyph is spoken as "Hyper"; other labels stay as drawn. */
export function acceleratorAccessibleName(accel: string, mac = isMac): string {
  return acceleratorLabels(accel, mac).map((label) => (label === HYPER_GLYPH ? "Hyper" : label)).join(" ")
}

const SPOKEN_GLYPHS: Record<string, string> = {
  "✦": "Hyper",
  "⌘": "Command",
  "⌃": "Control",
  "⌥": "Option",
  "⇧": "Shift",
  "↵": "Return",
  "⌫": "Delete",
  "⇥": "Tab",
  "↑": "Up Arrow",
  "↓": "Down Arrow",
  "←": "Left Arrow",
  "→": "Right Arrow",
  esc: "Escape",
  Space: "Space",
  Ctrl: "Control",
  Alt: "Alt",
  Shift: "Shift",
  Win: "Windows",
  Enter: "Enter",
  Backspace: "Delete",
  Del: "Delete",
  Esc: "Escape",
  Tab: "Tab",
}

/** Words for already-rendered key labels, e.g. ["✦", "K"] → "Hyper K". */
export function speakLabels(labels: string[]): string {
  return labels.map((label) => SPOKEN_GLYPHS[label] ?? label).join(" ")
}

/** Words for a combo, e.g. "mod+enter" → "Command Return". A Hyper chord starts with "Hyper". */
export function spokenShortcut(combo: string, mac = isMac): string {
  const words: Record<string, string> = {
    mod: mac ? "Command" : "Control",
    ctrl: "Control",
    control: "Control",
    shift: "Shift",
    alt: mac ? "Option" : "Alt",
    option: mac ? "Option" : "Alt",
    cmd: mac ? "Command" : "Control",
    command: "Command",
    enter: mac ? "Return" : "Enter",
    escape: "Escape",
    esc: "Escape",
    tab: "Tab",
    space: "Space",
    backspace: "Delete",
    up: "Up Arrow",
    down: "Down Arrow",
    left: "Left Arrow",
    right: "Right Arrow",
  }
  return mapParts(combo.split("+"), mac, (token) => words[token.toLowerCase()] ?? token.toUpperCase(), "Hyper").join(" ")
}

/** Builds a Tauri accelerator from a keydown, or null if it's only modifiers / has none. */
export function acceleratorFromEvent(e: KeyboardEvent, mac = isMac): string | null {
  const mods: string[] = []
  if (e.ctrlKey) mods.push("Control")
  if (e.altKey) mods.push("Alt")
  if (e.shiftKey) mods.push("Shift")
  if (e.metaKey) mods.push(mac ? "Command" : "Super")
  const code = e.code
  let key: string | null = null
  if (/^Key[A-Z]$/.test(code)) key = code.slice(3)
  else if (/^Digit\d$/.test(code)) key = code.slice(5)
  else if (code === "Space") key = "Space"
  else if (/^F\d{1,2}$/.test(code)) key = code
  else if (["Semicolon", "Quote", "Comma", "Period", "Slash", "Backslash", "BracketLeft", "BracketRight", "Backquote", "Minus", "Equal", "Enter", "Tab"].includes(code)) key = code
  if (!key) return null
  const fkey = /^F\d{1,2}$/.test(key)
  if (!mods.length && !fkey) return null
  if (mods.length === 1 && mods[0] === "Shift" && !fkey) return null
  return [...mods, key].join("+")
}

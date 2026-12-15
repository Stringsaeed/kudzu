import { matchField } from "./matcher.mjs"

const empty = document.querySelector("#empty")
const ready = document.querySelector("#ready")
const profileSelect = document.querySelector("#profile")
const preview = document.querySelector("#preview")
const status = document.querySelector("#status")
const fillButton = document.querySelector("#fill")

let profiles = []
let activeId = ""
let rows = []
let tabId = null

const VIA = {
  autocomplete: "autocomplete",
  label: "label",
  ariaLabel: "aria label",
  name: "field name",
  id: "field id",
  placeholder: "placeholder",
  inputType: "input type",
  custom: "custom field",
}

function report(message, failed) {
  status.textContent = message
  status.dataset.state = failed ? "error" : "ok"
}

async function load() {
  try {
    const stored = await chrome.storage.local.get(["profiles", "activeProfileId"])
    profiles = Array.isArray(stored.profiles) ? stored.profiles : []
    activeId = stored.activeProfileId || profiles[0]?.id || ""
  } catch (error) {
    profiles = []
    document.querySelector("#empty-message").textContent = error instanceof Error ? error.message : "Could not read saved profiles."
  }
  renderChooser()
  await showShortcut()
  if (profiles.length === 0) {
    if (!document.querySelector("#empty-message").textContent) {
      document.querySelector("#empty-message").textContent = "No profile imported."
    }
    return
  }
  await scan()
}

async function showShortcut() {
  const footer = document.querySelector("#shortcut")
  let shortcut = ""
  try {
    const commands = await chrome.commands.getAll()
    shortcut = commands.find((command) => command.name === "open-forms")?.shortcut || ""
  } catch {
    shortcut = ""
  }
  const assigned = shortcut
    ? `Shortcut: ${shortcut}.`
    : "No shortcut is assigned. Set one at chrome://extensions/shortcuts. Fill still works from this popup."
  let commandError = ""
  try {
    const stored = await chrome.storage.session.get("commandError")
    commandError = stored.commandError || ""
    if (commandError) await chrome.storage.session.remove("commandError")
  } catch {
    commandError = ""
  }
  footer.textContent = commandError
    ? `${assigned} The shortcut failed: ${commandError} Password and card fields are skipped.`
    : `${assigned} Password and card fields are skipped.`
}

function renderChooser() {
  const hasProfiles = profiles.length > 0
  empty.hidden = hasProfiles
  ready.hidden = !hasProfiles
  profileSelect.replaceChildren()
  for (const profile of profiles) {
    const option = document.createElement("option")
    option.value = profile.id
    option.textContent = profile.name || "Untitled"
    option.selected = profile.id === activeId
    profileSelect.append(option)
  }
}

function activeProfile() {
  return profiles.find((profile) => profile.id === activeId) || profiles[0]
}

async function scan() {
  rows = []
  fillButton.disabled = true
  report("Scanning this page…", false)
  preview.replaceChildren()
  const profile = activeProfile()
  if (!profile) return
  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true })
    if (!tab?.id) throw new Error("No active tab.")
    const url = tab.url || ""
    if (url.startsWith("chrome:") || url.startsWith("chrome-extension:") || url.startsWith("edge:") || url.startsWith("about:")) {
      throw new Error("Open the page with the form, then open Kudzu Forms again.")
    }
    tabId = tab.id
    await chrome.scripting.executeScript({ target: { tabId, allFrames: true }, files: ["content.js"] })
    const frames = await chrome.scripting.executeScript({
      target: { tabId, allFrames: true },
      func: () => globalThis.__kudzuForms?.scan?.() ?? [],
    })
    for (const frame of frames) {
      for (const field of frame.result || []) {
        const outcome = matchField(field, profile)
        if (outcome.kind !== "fill") continue
        rows.push({
          frameId: frame.frameId,
          index: field.index,
          label: field.label || field.ariaLabel || field.name || field.placeholder || field.id || "Field",
          value: outcome.fill.value,
          preview: outcome.fill.preview,
          via: outcome.fill.via,
          checked: true,
        })
      }
    }
  } catch (error) {
    report(error instanceof Error ? error.message : "Kudzu could not read this page.", true)
    return
  }
  renderPreview()
}

function renderPreview() {
  preview.replaceChildren()
  if (rows.length === 0) {
    report("No fields matched.", false)
    fillButton.disabled = true
    return
  }
  const checked = rows.filter((row) => row.checked).length
  report(checked === 1 ? "1 field ready." : `${checked} fields ready.`, false)
  fillButton.disabled = checked === 0
  fillButton.textContent = checked === 0 ? "Fill" : `Fill ${checked}`
  for (const row of rows) {
    const item = document.createElement("li")
    const box = document.createElement("input")
    box.type = "checkbox"
    box.checked = row.checked
    box.addEventListener("change", () => {
      row.checked = box.checked
      renderPreview()
    })
    const text = document.createElement("div")
    const title = document.createElement("strong")
    title.textContent = row.label
    const detail = document.createElement("span")
    detail.textContent = `${row.preview} · ${VIA[row.via] || row.via}`
    text.append(title, detail)
    item.append(box, text)
    box.setAttribute("aria-label", `Fill ${row.label}`)
    preview.append(item)
  }
}

async function fill() {
  const chosen = rows.filter((row) => row.checked)
  if (!tabId || chosen.length === 0) {
    report("No fields matched.", false)
    return
  }
  fillButton.disabled = true
  const byFrame = new Map()
  for (const row of chosen) {
    const list = byFrame.get(row.frameId) || []
    list.push({ index: row.index, value: row.value })
    byFrame.set(row.frameId, list)
  }
  try {
    let filled = 0
    for (const [frameId, items] of byFrame) {
      const [result] = await chrome.scripting.executeScript({
        target: { tabId, frameIds: [frameId] },
        func: (pending) => globalThis.__kudzuForms?.fill?.(pending) ?? { filled: 0 },
        args: [items],
      })
      filled += result?.result?.filled || 0
    }
    report(filled === 1 ? "Filled 1 field." : `Filled ${filled} fields.`, false)
    rows = []
    preview.replaceChildren()
  } catch (error) {
    report(error instanceof Error ? error.message : "Kudzu could not fill this page.", true)
    fillButton.disabled = false
  }
}

function openImport() {
  chrome.runtime.openOptionsPage()
}

profileSelect.addEventListener("change", () => {
  activeId = profileSelect.value
  void chrome.storage.local.set({ activeProfileId: activeId })
  void scan()
})

document.querySelector("#open-import").addEventListener("click", openImport)
document.querySelector("#replace-import").addEventListener("click", openImport)
document.querySelector("#scan").addEventListener("click", () => void scan())
fillButton.addEventListener("click", () => void fill())

void load()

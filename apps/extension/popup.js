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

async function load() {
  const stored = await chrome.storage.local.get(["profiles", "activeProfileId"])
  profiles = Array.isArray(stored.profiles) ? stored.profiles : []
  activeId = stored.activeProfileId || profiles[0]?.id || ""
  renderChooser()
  if (profiles.length === 0) return
  await scan()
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

async function readFile(file) {
  const text = await file.text()
  const data = JSON.parse(text)
  if (data.kudzu !== "form-profiles" || !Array.isArray(data.profiles)) {
    throw new Error("This file is not a Kudzu form profile export.")
  }
  const next = data.profiles.filter((profile) => profile && profile.id && profile.name)
  if (next.length === 0) throw new Error("That export has no profiles.")
  profiles = next
  activeId = next[0].id
  await chrome.storage.local.set({ profiles, activeProfileId: activeId })
  renderChooser()
  await scan()
}

async function scan() {
  rows = []
  fillButton.disabled = true
  status.textContent = "Scanning this page…"
  preview.replaceChildren()
  const profile = activeProfile()
  if (!profile) return
  try {
    const [tab] = await chrome.tabs.query({ active: true, currentWindow: true })
    if (!tab?.id) throw new Error("No active tab.")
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
    status.textContent = error instanceof Error ? error.message : "Kudzu could not read this page."
    return
  }
  renderPreview()
}

function renderPreview() {
  preview.replaceChildren()
  if (rows.length === 0) {
    status.textContent = "Nothing on this page matches this profile."
    fillButton.disabled = true
    return
  }
  const checked = rows.filter((row) => row.checked).length
  status.textContent = checked === 1 ? "1 field ready." : `${checked} fields ready.`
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
  if (!tabId || chosen.length === 0) return
  fillButton.disabled = true
  const byFrame = new Map()
  for (const row of chosen) {
    const list = byFrame.get(row.frameId) || []
    list.push({ index: row.index, value: row.value })
    byFrame.set(row.frameId, list)
  }
  let filled = 0
  for (const [frameId, items] of byFrame) {
    const [result] = await chrome.scripting.executeScript({
      target: { tabId, frameIds: [frameId] },
      func: (pending) => globalThis.__kudzuForms?.fill?.(pending) ?? { filled: 0 },
      args: [items],
    })
    filled += result?.result?.filled || 0
  }
  status.textContent = filled === 1 ? "Filled 1 field." : `Filled ${filled} fields.`
  rows = []
  preview.replaceChildren()
}

document.querySelector("#import").addEventListener("change", (event) => {
  const file = event.target.files?.[0]
  if (file) void readFile(file).catch((error) => {
    status.textContent = ""
    empty.querySelector("p").textContent = error instanceof Error ? error.message : "Could not read that file."
  })
})

document.querySelector("#replace").addEventListener("change", (event) => {
  const file = event.target.files?.[0]
  if (file) void readFile(file).catch((error) => {
    status.textContent = error instanceof Error ? error.message : "Could not read that file."
  })
})

profileSelect.addEventListener("change", () => {
  activeId = profileSelect.value
  void chrome.storage.local.set({ activeProfileId: activeId })
  void scan()
})

document.querySelector("#scan").addEventListener("click", () => void scan())
fillButton.addEventListener("click", () => void fill())

void load()

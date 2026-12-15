import { importSummary, parseProfileExport } from "./profiles.mjs"

const result = document.querySelector("#result")
const list = document.querySelector("#list")
const input = document.querySelector("#import")

function show(message, failed) {
  result.textContent = message
  result.dataset.state = failed ? "error" : "ok"
}

function render(profiles) {
  list.replaceChildren()
  for (const profile of profiles) {
    const item = document.createElement("li")
    const title = document.createElement("strong")
    title.textContent = profile.name
    const detail = document.createElement("span")
    const count = Object.keys(profile.fields || {}).length
    detail.textContent = count === 1 ? "1 field saved." : `${count} fields saved.`
    item.append(title, detail)
    list.append(item)
  }
}

async function readStored() {
  const stored = await chrome.storage.local.get("profiles")
  const profiles = Array.isArray(stored.profiles) ? stored.profiles : []
  if (profiles.length === 0) {
    show("No profile imported.", false)
    list.replaceChildren()
    return
  }
  render(profiles)
  show(importSummary({ profiles, skipped: 0 }), false)
}

input.addEventListener("change", () => {
  const file = input.files?.[0]
  input.value = ""
  if (!file) {
    show("No file was chosen.", true)
    return
  }
  void file
    .text()
    .then(async (text) => {
      const parsed = parseProfileExport(text)
      await chrome.storage.local.set({
        profiles: parsed.profiles,
        activeProfileId: parsed.profiles[0].id,
      })
      const stored = await chrome.storage.local.get("profiles")
      const saved = Array.isArray(stored.profiles) ? stored.profiles : []
      if (saved.length !== parsed.profiles.length) {
        throw new Error("Chrome did not keep the imported profiles.")
      }
      render(saved)
      show(importSummary(parsed), false)
    })
    .catch((error) => {
      show(error instanceof Error ? error.message : "Could not import that file.", true)
    })
})

void readStored().catch((error) => {
  show(error instanceof Error ? error.message : "Could not read saved profiles.", true)
})

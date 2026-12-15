// Shared by the import page and the popup. Parsing stays here so a bad file
// fails with a sentence the user can read, before anything is stored.

export function parseProfileExport(text) {
  let data
  try {
    data = JSON.parse(text)
  } catch {
    throw new Error("That file is not JSON.")
  }
  if (!data || typeof data !== "object" || data.kudzu !== "form-profiles" || !Array.isArray(data.profiles)) {
    throw new Error("This file is not a Kudzu form profile export.")
  }
  const profiles = []
  let skipped = 0
  for (const profile of data.profiles) {
    if (!profile || typeof profile !== "object") {
      skipped += 1
      continue
    }
    const id = typeof profile.id === "string" ? profile.id.trim() : ""
    const name = typeof profile.name === "string" ? profile.name.trim() : ""
    if (!id || !name) {
      skipped += 1
      continue
    }
    const fields = profile.fields && typeof profile.fields === "object" && !Array.isArray(profile.fields) ? profile.fields : {}
    profiles.push({ ...profile, id, name, fields })
  }
  if (profiles.length === 0) {
    throw new Error("That export has no profiles with a name and an id.")
  }
  return { profiles, skipped }
}

export function importSummary({ profiles, skipped }) {
  const names = profiles.map((profile) => profile.name).join(", ")
  const count = profiles.length === 1 ? "1 profile" : `${profiles.length} profiles`
  const skippedNote = skipped
    ? ` ${skipped} ${skipped === 1 ? "entry was" : "entries were"} skipped.`
    : ""
  return `Imported ${count}: ${names}.${skippedNote}`
}

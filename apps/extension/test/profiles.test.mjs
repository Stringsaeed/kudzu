import assert from "node:assert/strict"
import test from "node:test"

import { importSummary, parseProfileExport } from "../profiles.mjs"

const sample = {
  kudzu: "form-profiles",
  version: 1,
  phase: 1,
  profiles: [
    {
      id: "profile-personal",
      name: "Personal",
      fields: { email: "saeed@example.com", "given-name": "Saeed" },
    },
  ],
}

test("a kudzu export parses and a random file does not", () => {
  const parsed = parseProfileExport(JSON.stringify(sample))
  assert.equal(parsed.profiles[0].name, "Personal")
  assert.equal(parsed.profiles[0].fields.email, "saeed@example.com")
  assert.equal(parsed.skipped, 0)
  assert.match(importSummary(parsed), /Imported 1 profile: Personal/)
  assert.throws(() => parseProfileExport("{"), /not JSON/)
  assert.throws(() => parseProfileExport(JSON.stringify({ profiles: [] })), /not a Kudzu form profile export/)
  assert.throws(() => parseProfileExport(JSON.stringify({ kudzu: "form-profiles", profiles: [{ id: "", name: "" }] })), /no profiles/)
})

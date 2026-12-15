// Loads the unpacked extension in Chromium, imports a profile the way a person
// does (file input on the import page), and fills the checkout fixture from
// the popup. The shortcut opens that popup. Fill is the confirm button.
import assert from "node:assert/strict"
import { execFileSync, spawn } from "node:child_process"
import fs from "node:fs"
import http from "node:http"
import net from "node:net"
import os from "node:os"
import path from "node:path"
import { fileURLToPath } from "node:url"

import { chromium } from "playwright"

const extension = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..")
const fixture = path.join(extension, "test/fixtures/checkout.html")

const exportFile = {
  kudzu: "form-profiles",
  version: 1,
  phase: 1,
  note: "Exported from Kudzu for the browser extension on this Mac. Import it in the extension. It does not update on its own.",
  exportedAt: "2026-01-01T00:00:00Z",
  profiles: [
    {
      id: "profile-personal",
      name: "Personal",
      fields: {
        email: "saeed@example.com",
        "given-name": "Saeed",
        "family-name": "Hassan",
        tel: "+20 100 000 0000",
        organization: "Kudzu",
        "address-line1": "12 Nile Street",
        "address-line2": "Apt 4",
        "address-level2": "Cairo",
        "address-level1": "Cairo",
        "postal-code": "11511",
        country: "EG",
      },
      createdAt: "2026-01-01T00:00:00Z",
      updatedAt: "2026-01-02T00:00:00Z",
    },
  ],
}

function serve() {
  const html = fs.readFileSync(fixture)
  const server = http.createServer((request, response) => {
    if ((request.url || "").split("?")[0] !== "/checkout.html") {
      response.writeHead(404)
      response.end("missing")
      return
    }
    response.writeHead(200, { "content-type": "text/html; charset=utf-8" })
    response.end(html)
  })
  return new Promise((resolve, reject) => {
    server.listen(0, "127.0.0.1", () => resolve(server))
    server.on("error", reject)
  })
}

async function extensionId(context) {
  let worker = context.serviceWorkers()[0]
  if (!worker) worker = await context.waitForEvent("serviceworker")
  return { worker, id: new URL(worker.url()).host }
}

function freePort() {
  return new Promise((resolve, reject) => {
    const probe = net.createServer()
    probe.listen(0, "127.0.0.1", () => {
      const { port } = probe.address()
      probe.close(() => resolve(port))
    })
    probe.on("error", reject)
  })
}

function windowManagerPresent() {
  try {
    const out = execFileSync("xprop", ["-root", "_NET_SUPPORTING_WM_CHECK"], { encoding: "utf8" })
    return /window id/i.test(out)
  } catch {
    return false
  }
}

// xvfb-run has no window manager. xdotool windowactivate then fails with
// _NET_ACTIVE_WINDOW, and the shortcut key never reaches Chrome.
function ensureWindowManager() {
  if (windowManagerPresent()) return
  let child
  try {
    child = spawn("openbox", [], { stdio: "ignore", detached: true })
  } catch (error) {
    throw new Error(`openbox is required to focus Chrome for the shortcut test: ${error.message}`)
  }
  child.unref()
  const started = Date.now()
  while (Date.now() - started < 5000) {
    if (windowManagerPresent()) return
    execFileSync("sleep", ["0.1"])
  }
  throw new Error("openbox did not become the window manager.")
}

function popupPages(cdp) {
  return cdp.contexts().flatMap((ctx) => ctx.pages()).filter((candidate) => candidate.url().includes("popup.html"))
}

// Playwright's key events do not reach Chrome extension commands. A real
// keypress does, which is what the shortcut path has to prove.
async function openPopupViaShortcut(page, worker, debugPort) {
  await worker.evaluate(() => chrome.storage.session.remove("commandSeen"))
  await page.bringToFront()
  const title = await page.title()
  execFileSync("xdotool", ["search", "--name", title, "windowactivate", "--sync", "key", "--clearmodifiers", "alt+shift+k"], { timeout: 5000 })
  const started = Date.now()
  let seen = {}
  while (Date.now() - started < 5000) {
    seen = await worker.evaluate(() => chrome.storage.session.get(["commandSeen", "commandError"]))
    if (seen.commandSeen) break
    await page.waitForTimeout(50)
  }
  if (!seen.commandSeen) throw new Error("Alt+Shift+K did not run the extension command.")
  await page.waitForTimeout(250)
  seen = await worker.evaluate(() => chrome.storage.session.get(["commandSeen", "commandError"]))
  if (seen.commandError) throw new Error(`The shortcut could not open the popup: ${seen.commandError}`)
  // A connection opened before the popup exists does not gain the popup later.
  const attached = await chromium.connectOverCDP(`http://127.0.0.1:${debugPort}`)
  const popup = popupPages(attached).at(-1)
  if (!popup) throw new Error("The shortcut ran, and the popup did not open.")
  return popup
}

async function fillCheckout(context, worker, debugPort, url) {
  const page = await context.newPage()
  const failures = []
  page.on("pageerror", (error) => failures.push(error.message))
  await page.goto(url)
  await page.locator("#diffBilling").check()
  const popup = await openPopupViaShortcut(page, worker, debugPort)
  try {
    await popup.waitForFunction(() => {
      const button = document.querySelector("#fill")
      const status = document.querySelector("#status")?.textContent || ""
      return (button && !button.disabled) || status.length > 0
    })
    const status = (await popup.locator("#status").textContent()) || ""
    const names = await popup.locator("#profile option").allTextContents()
    assert.ok(names.includes("Personal"), `popup profiles: ${names.join(", ")} status: ${status}`)
    if (await popup.locator("#fill").isDisabled()) {
      throw new Error(`Fill stayed disabled. Status: ${status}`)
    }
    await popup.locator("#fill").click()
    await popup.waitForFunction(() => /^Filled \d+ fields?\.$/.test(document.querySelector("#status")?.textContent || ""))
  } catch (error) {
    const status = await popup.locator("#status").textContent().catch(() => "")
    const shortcut = await popup.locator("#shortcut").textContent().catch(() => "")
    throw new Error(`${error.message}\nstatus: ${status}\nshortcut: ${shortcut}\npage errors: ${failures.join("; ")}`)
  }

  const value = (selector) => page.locator(selector).inputValue()
  assert.equal(await value("#email"), "saeed@example.com")
  assert.equal(await value("#fn"), "Saeed")
  assert.equal(await value("#ln"), "Hassan")
  assert.equal(await value("#tel"), "+20 100 000 0000")
  assert.equal(await value("#company"), "Kudzu")
  assert.equal(await value('input[name="x1"]'), "12 Nile Street")
  assert.equal(await value("#apt"), "Apt 4")
  assert.equal(await value('input[name="city"]'), "Cairo")
  assert.equal(await value('input[name="z"]'), "11511")
  assert.equal(await value('select[name="gov"]'), "C")
  assert.equal(await value("#country"), "EG")
  assert.equal(await value("#country2"), "Egypt")
  assert.equal(await value("#ar-name"), "Saeed Hassan")
  assert.equal(await value("#ar-phone"), "+20 100 000 0000")
  assert.equal(await value("#ar-city"), "Cairo")
  assert.equal(await value("#pre"), "Saeed")
  assert.equal(await value("#b-addr"), "12 Nile Street")
  assert.equal(await value("#b-city"), "Cairo")
  assert.equal(await value("#b-zip"), "11511")

  assert.equal(await value("#pw"), "")
  assert.equal(await value("#cc"), "")
  assert.equal(await value("#cvc"), "")
  assert.equal(await value("#ro"), "ORD-123")
  assert.equal(await value("#dis"), "")
  assert.equal(await value("#promo"), "")
  assert.equal(await value("#notes"), "")
  const hidden = await page.locator('input[name="email_hidden"]').inputValue()
  assert.equal(hidden, "")

  const log = await page.locator("#log").textContent()
  assert.match(log, /input\s+email = saeed@example.com/)
  assert.match(log, /change\s+fn = Saeed/)
  await popup.close()
  await page.close()
}

const server = await serve()
const port = server.address().port
const userData = fs.mkdtempSync(path.join(os.tmpdir(), "kudzu-forms-"))
const good = path.join(userData, "kudzu-form-profiles.json")
const bad = path.join(userData, "notes.json")
fs.writeFileSync(good, JSON.stringify(exportFile, null, 2))
fs.writeFileSync(bad, "{\"hello\":true}\n")

ensureWindowManager()
const debugPort = await freePort()
const context = await chromium.launchPersistentContext(userData, {
  headless: false,
  args: [
    `--disable-extensions-except=${extension}`,
    `--load-extension=${extension}`,
    `--remote-debugging-port=${debugPort}`,
    "--no-first-run",
    "--disable-default-apps",
  ],
})
try {
  const { worker, id } = await extensionId(context)
  const commands = await worker.evaluate(() => chrome.commands.getAll())
  const open = commands.find((command) => command.name === "open-forms")
  assert.ok(open?.shortcut, `Chromium did not assign the shortcut: ${JSON.stringify(commands)}`)

  const importer = await context.newPage()
  await importer.goto(`chrome-extension://${id}/import.html`)
  await importer.locator("#import").setInputFiles(bad)
  await importer.locator("#result").waitFor()
  await importer.waitForFunction(() => document.querySelector("#result")?.dataset.state === "error")
  assert.match(await importer.locator("#result").textContent(), /not a Kudzu form profile export/)

  await importer.locator("#import").setInputFiles(good)
  await importer.waitForFunction(() => document.querySelector("#result")?.dataset.state === "ok" && /Imported 1 profile: Personal/.test(document.querySelector("#result").textContent || ""))
  assert.match(await importer.locator("#list").textContent(), /Personal/)

  for (const host of ["127.0.0.1", "localhost"]) {
    await fillCheckout(context, worker, debugPort, `http://${host}:${port}/checkout.html`)
  }
} finally {
  await context.close().catch(() => {})
  server.close()
  fs.rmSync(userData, { recursive: true, force: true })
}

console.log("filled the checkout fixture from 127.0.0.1 and localhost")

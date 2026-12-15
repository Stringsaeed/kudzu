import assert from "node:assert/strict"
import fs from "node:fs"
import test from "node:test"

import { matchField, SCORES } from "../matcher.mjs"

function text(label, name, extra = {}) {
  return { label, name, tag: "input", inputType: "text", autocomplete: "", id: "", placeholder: "", ariaLabel: "", options: [], ...extra }
}

function select(label, name, options) {
  return text(label, name, { tag: "select", inputType: "", options: options.map(([value, optionLabel]) => ({ value, label: optionLabel })) })
}

function fill(outcome) {
  assert.equal(outcome.kind, "fill")
  return outcome.fill
}

const shopify = {
  name: "Shipping",
  section: "shipping",
  fields: {
    email: "saeed@example.com",
    "given-name": "Saeed",
    "family-name": "Hassan",
    organization: "Kudzu",
    "address-line1": "12 Nile Street",
    "address-line2": "Apt 4",
    "address-level2": "Cairo",
    "address-level1": "Cairo",
    "postal-code": "11511",
    country: "EG",
    tel: "+20 100 000 0000",
  },
}

test("shopify checkout fills known fields and leaves order notes alone", () => {
  const fields = [
    text("Email", "email"),
    select("Country", "country", [["EG", "Egypt"], ["US", "United States"], ["SA", "Saudi Arabia"]]),
    text("First name", "firstName"),
    text("Last name", "lastName"),
    text("Company (optional)", "company"),
    text("Address", "address1"),
    text("Apartment, suite, etc. (optional)", "address2"),
    text("City", "city"),
    select("Governorate", "zone", [["C", "Cairo"], ["G", "Giza"], ["ALX", "Alexandria"]]),
    text("Postal code", "postalCode"),
    text("Phone", "phone"),
    text("Order notes", "note"),
  ]
  const outcomes = fields.map((field) => matchField(field, shopify))
  assert.equal(fill(outcomes[0]).value, "saeed@example.com")
  assert.equal(fill(outcomes[0]).via, "label")
  assert.equal(fill(outcomes[0]).confidence, SCORES.label)
  assert.equal(fill(outcomes[1]).value, "EG")
  assert.equal(fill(outcomes[1]).preview, "Egypt")
  assert.equal(fill(outcomes[2]).value, "Saeed")
  assert.equal(fill(outcomes[2]).key, "given-name")
  assert.equal(fill(outcomes[3]).value, "Hassan")
  assert.equal(fill(outcomes[4]).value, "Kudzu")
  assert.equal(fill(outcomes[5]).value, "12 Nile Street")
  assert.equal(fill(outcomes[6]).key, "address-line2")
  assert.equal(fill(outcomes[7]).key, "address-level2")
  assert.equal(fill(outcomes[8]).value, "C")
  assert.equal(fill(outcomes[8]).preview, "Cairo")
  assert.equal(fill(outcomes[9]).value, "11511")
  assert.equal(fill(outcomes[10]).value, "+20 100 000 0000")
  assert.equal(outcomes[11].kind, "none")
})

test("autocomplete beats a conflicting label and a shipping profile skips billing", () => {
  const email = text("Phone", "field", { autocomplete: "email", inputType: "email" })
  assert.equal(fill(matchField(email, shopify)).key, "email")
  assert.equal(fill(matchField(email, shopify)).confidence, SCORES.autocomplete)

  const first = text("First name", "firstName", { autocomplete: "shipping given-name" })
  assert.equal(fill(matchField(first, shopify)).value, "Saeed")
  const billing = { ...shopify, section: "billing" }
  assert.equal(matchField(first, billing).kind, "none")
  assert.equal(fill(matchField(text("Email", "checkout[email]"), billing)).value, "saeed@example.com")
})

test("a select with no matching option is left alone", () => {
  const country = select("Country", "country", [["US", "United States"], ["SA", "Saudi Arabia"]])
  assert.equal(matchField(country, shopify).kind, "none")
})

test("arabic labels fill, including a country code against an arabic option", () => {
  const profile = {
    name: "شخصي",
    fields: {
      email: "saeed@example.com",
      "given-name": "سعيد",
      "family-name": "حسن",
      organization: "كودزو",
      "address-line1": "١٢ شارع النيل",
      "address-line2": "شقة ٤",
      "address-level2": "القاهرة",
      "address-level1": "القاهرة",
      "postal-code": "11511",
      country: "EG",
      tel: "+20 100 000 0000",
    },
  }
  const fields = [
    text("البريد الإلكتروني", ""),
    text("الاسم الأول", ""),
    text("اسم العائلة", ""),
    text("الشركة", ""),
    text("العنوان", ""),
    text("الشقة", ""),
    text("المدينة", ""),
    select("المحافظة", "", [["القاهرة", "القاهرة"], ["الجيزة", "الجيزة"]]),
    text("الرمز البريدي", ""),
    text("الهاتف", ""),
    select("الدولة", "", [["EG", "مصر"], ["SA", "السعودية"]]),
    text("ملاحظات الطلب", ""),
  ]
  assert.equal(fill(matchField(text("البريد الالكتروني", ""), profile)).key, "email")
  const outcomes = fields.map((field) => matchField(field, profile))
  assert.equal(fill(outcomes[0]).key, "email")
  assert.equal(fill(outcomes[1]).value, "سعيد")
  assert.equal(fill(outcomes[2]).key, "family-name")
  assert.equal(fill(outcomes[3]).key, "organization")
  assert.equal(fill(outcomes[4]).key, "address-line1")
  assert.equal(fill(outcomes[5]).key, "address-line2")
  assert.equal(fill(outcomes[6]).key, "address-level2")
  assert.equal(fill(outcomes[7]).value, "القاهرة")
  assert.equal(fill(outcomes[8]).key, "postal-code")
  assert.equal(fill(outcomes[9]).key, "tel")
  assert.equal(fill(outcomes[10]).value, "EG")
  assert.equal(fill(outcomes[10]).preview, "مصر")
  assert.equal(outcomes[11].kind, "none")
})

test("arabic full name joins first and last when name is empty", () => {
  const profile = {
    name: "Personal",
    fields: { "given-name": "Saeed", "family-name": "Hassan" },
  }
  const matched = fill(matchField(text("الاسم بالكامل", "n"), profile))
  assert.equal(matched.key, "name")
  assert.equal(matched.value, "Saeed Hassan")
  profile.fields.name = "Saeed Ali Hassan"
  assert.equal(fill(matchField(text("الاسم بالكامل", "n"), profile)).value, "Saeed Ali Hassan")
})

test("password and card fields are skipped", () => {
  assert.equal(matchField(text("Password", "password", { inputType: "password" }), shopify).reason, "password")
  assert.equal(matchField(text("Code", "otp", { autocomplete: "one-time-code" }), shopify).reason, "password")
  assert.equal(matchField(text("Card number", "cardnumber"), shopify).reason, "paymentCard")
  assert.equal(matchField(text("", "card", { autocomplete: "cc-number" }), shopify).reason, "paymentCard")
  assert.equal(matchField(text("كلمة المرور", "secret"), shopify).reason, "password")
})

test("the extension manifest is unpacked chrome mv3", () => {
  const manifest = JSON.parse(fs.readFileSync(new URL("../manifest.json", import.meta.url), "utf8"))
  assert.equal(manifest.manifest_version, 3)
  assert.equal(manifest.background.service_worker, "background.js")
  assert.equal(manifest.action.default_popup, "popup.html")
  assert.equal(manifest.options_ui.page, "import.html")
  assert.equal(manifest.options_ui.open_in_tab, true)
  assert.equal(manifest.host_permissions, undefined)
  assert.deepEqual(manifest.permissions.sort(), ["activeTab", "scripting", "storage"])
  const popup = fs.readFileSync(new URL("../popup.html", import.meta.url), "utf8")
  assert.doesNotMatch(popup, /type="file"/)
  assert.match(fs.readFileSync(new URL("../import.html", import.meta.url), "utf8"), /type="file"/)
  const content = fs.readFileSync(new URL("../content.js", import.meta.url), "utf8")
  assert.match(content, /HTMLInputElement|getOwnPropertyDescriptor/)
  assert.match(content, /data-kudzu-field/)
  assert.match(content, /allFrames|__kudzuForms/)
  assert.match(content, /new Event\("input"/)
  assert.match(content, /new Event\("change"/)
})

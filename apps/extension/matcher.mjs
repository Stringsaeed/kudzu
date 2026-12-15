// Port of kudzu-core forms::match_field. That Rust matcher is the spec.
// Phase 2 should ask the desktop app to match, and delete this copy.

const SCORE_AUTOCOMPLETE = 98
const SCORE_LABEL = 90
const SCORE_ARIA = 88
const SCORE_NAME = 86
const SCORE_ID = 84
const SCORE_PLACEHOLDER = 80
const SCORE_INPUT_TYPE = 78
const SCORE_CONTAINS = 74

const ENTRIES = [
  ["first name", "given-name", true],
  ["given name", "given-name", true],
  ["forename", "given-name", true],
  ["firstname", "given-name", false],
  ["fname", "given-name", false],
  ["last name", "family-name", true],
  ["family name", "family-name", true],
  ["surname", "family-name", true],
  ["lastname", "family-name", false],
  ["lname", "family-name", false],
  ["middle name", "additional-name", true],
  ["full name", "name", true],
  ["your name", "name", true],
  ["customer name", "name", true],
  ["name", "name", false],
  ["company name", "organization", true],
  ["business name", "organization", true],
  ["company", "organization", true],
  ["organization", "organization", true],
  ["organisation", "organization", true],
  ["job title", "organization-title", true],
  ["email address", "email", true],
  ["e mail", "email", true],
  ["email", "email", true],
  ["phone number", "tel", true],
  ["mobile number", "tel", true],
  ["cell phone", "tel", true],
  ["phone", "tel", true],
  ["mobile", "tel", true],
  ["telephone", "tel", true],
  ["cell", "tel", true],
  ["tel", "tel", false],
  ["street address", "address-line1", true],
  ["address line 1", "address-line1", true],
  ["address1", "address-line1", false],
  ["address 1", "address-line1", true],
  ["address", "address-line1", true],
  ["street", "address-line1", true],
  ["address line 2", "address-line2", true],
  ["address2", "address-line2", false],
  ["address 2", "address-line2", true],
  ["apartment", "address-line2", true],
  ["suite", "address-line2", true],
  ["flat", "address-line2", true],
  ["unit", "address-line2", false],
  ["apt", "address-line2", false],
  ["address line 3", "address-line3", true],
  ["city", "address-level2", true],
  ["town", "address-level2", true],
  ["governorate", "address-level1", true],
  ["province", "address-level1", true],
  ["prefecture", "address-level1", true],
  ["emirate", "address-level1", true],
  ["county", "address-level1", true],
  ["state", "address-level1", true],
  ["region", "address-level1", true],
  ["country region", "country", true],
  ["country", "country", true],
  ["postal code", "postal-code", true],
  ["post code", "postal-code", true],
  ["zip code", "postal-code", true],
  ["postcode", "postal-code", true],
  ["postalcode", "postal-code", false],
  ["zipcode", "postal-code", false],
  ["zip", "postal-code", true],
  ["username", "username", true],
  ["user name", "username", true],
  ["website", "url", true],
  ["web site", "url", true],
  ["date of birth", "bday", true],
  ["birth date", "bday", true],
  ["birthday", "bday", true],
  ["الاسم الاول", "given-name", true],
  ["الاسم الأول", "given-name", true],
  ["اسم العائلة", "family-name", true],
  ["الاسم الاخير", "family-name", true],
  ["الاسم الأخير", "family-name", true],
  ["الاسم الكامل", "name", true],
  ["الاسم بالكامل", "name", true],
  ["اسم الشركة", "organization", true],
  ["الشركة", "organization", true],
  ["البريد الالكتروني", "email", true],
  ["البريد الإلكتروني", "email", true],
  ["الايميل", "email", true],
  ["الإيميل", "email", true],
  ["رقم الهاتف", "tel", true],
  ["الهاتف", "tel", true],
  ["الجوال", "tel", true],
  ["الموبايل", "tel", true],
  ["عنوان الشارع", "address-line1", true],
  ["العنوان", "address-line1", true],
  ["رقم الشقة", "address-line2", true],
  ["الشقة", "address-line2", true],
  ["الشقه", "address-line2", true],
  ["المدينة", "address-level2", true],
  ["المحافظة", "address-level1", true],
  ["الولاية", "address-level1", true],
  ["المنطقة", "address-level1", true],
  ["الدولة", "country", true],
  ["البلد", "country", true],
  ["الرمز البريدي", "postal-code", true],
  ["الرمز البريدى", "postal-code", true],
]

const FIELD_TOKENS = new Set([
  "name", "honorific-prefix", "given-name", "additional-name", "family-name", "honorific-suffix", "nickname", "username",
  "email", "organization", "organization-title", "street-address", "address-line1", "address-line2", "address-line3",
  "address-level4", "address-level3", "address-level2", "address-level1", "country", "country-name", "postal-code",
  "tel", "tel-country-code", "tel-national", "tel-area-code", "tel-local", "tel-extension", "url", "bday", "bday-day",
  "bday-month", "bday-year", "sex", "language", "impp",
])

const COUNTRIES = [
  ["eg", "Egypt", ["مصر"]],
  ["sa", "Saudi Arabia", ["السعودية"]],
  ["ae", "United Arab Emirates", ["الإمارات", "الامارات"]],
  ["kw", "Kuwait", ["الكويت"]],
  ["qa", "Qatar", ["قطر"]],
  ["jo", "Jordan", ["الأردن", "الاردن"]],
  ["lb", "Lebanon", ["لبنان"]],
  ["ma", "Morocco", ["المغرب"]],
  ["us", "United States", ["usa", "america", "united states of america"]],
  ["gb", "United Kingdom", ["uk", "britain", "great britain"]],
  ["ca", "Canada", []],
  ["au", "Australia", []],
  ["de", "Germany", []],
  ["fr", "France", []],
  ["tr", "Turkey", ["Türkiye"]],
  ["in", "India", []],
]

const encoder = new TextEncoder()

export function normalizeLabel(input) {
  const stripped = stripHints(input)
  const nfkc = stripped.normalize("NFKC")
  let camel = ""
  const chars = [...nfkc]
  for (let i = 0; i < chars.length; i++) {
    const c = chars[i]
    const prev = chars[i - 1]
    if (i > 0 && isUpper(c) && (isLower(prev) || isDigit(prev))) camel += " "
    camel += c
  }
  let raw = ""
  for (const c of camel.toLowerCase()) {
    if (isTashkeel(c)) continue
    const folded = foldArabic(c)
    if (isSpace(folded)) raw += " "
    else if (isWord(folded)) raw += folded
    else if ("-_/\\.,:;|[]{}".includes(folded)) raw += " "
  }
  return raw.split(/\s+/).filter(Boolean).join(" ")
}

function stripHints(input) {
  let out = ""
  let depth = 0
  for (const c of input) {
    if (c === "(" || c === "（") depth += 1
    else if ((c === ")" || c === "）") && depth > 0) depth -= 1
    else if ((c === "*" || c === "＊") && depth === 0) continue
    else if (depth === 0) out += c
  }
  return out
}

function isUpper(c) {
  return c.toLowerCase() !== c && c.toUpperCase() === c
}
function isLower(c) {
  return c.toUpperCase() !== c && c.toLowerCase() === c
}
function isDigit(c) {
  return c >= "0" && c <= "9"
}
function isSpace(c) {
  return /\s/u.test(c)
}
function isWord(c) {
  return /[\p{L}\p{N}]/u.test(c)
}
function isTashkeel(c) {
  const code = c.codePointAt(0)
  return (code >= 0x064b && code <= 0x065f) || code === 0x0670 || code === 0x0640
}
function foldArabic(c) {
  if ("\u0622\u0623\u0625\u0671".includes(c)) return "\u0627"
  if (c === "\u0649") return "\u064a"
  if (c === "\u0629") return "\u0647"
  return c
}

function byteLength(text) {
  return encoder.encode(text).length
}

export function containsPhrase(text, phrase) {
  if (!phrase || text === phrase) return false
  const textWords = text.split(" ").filter(Boolean)
  const phraseWords = phrase.split(" ").filter(Boolean)
  if (phraseWords.length === 0 || phraseWords.length > textWords.length) return false
  for (let i = 0; i <= textWords.length - phraseWords.length; i++) {
    if (phraseWords.every((word, offset) => textWords[i + offset] === word)) return true
  }
  return false
}

function bestPhrase(text) {
  const normalized = normalizeLabel(text)
  if (!normalized) return null
  let best = null
  for (const [phrase, token, allowContains] of ENTRIES) {
    const folded = normalizeLabel(phrase)
    if (!folded) continue
    const exact = normalized === folded
    const loose = !exact && allowContains && containsPhrase(normalized, folded)
    if (!exact && !loose) continue
    const hit = { token, exact, phraseLen: byteLength(folded) }
    best = best ? preferPhrase(best, hit) : hit
  }
  return best
}

function preferPhrase(current, candidate) {
  if (candidate.exact !== current.exact) return candidate.exact ? candidate : current
  if (candidate.phraseLen > current.phraseLen) return candidate
  return current
}

function countryCode(text) {
  const normalized = normalizeLabel(text)
  if (!normalized) return null
  for (const [code, name, aliases] of COUNTRIES) {
    if (code === normalized || normalizeLabel(name) === normalized || aliases.some((alias) => normalizeLabel(alias) === normalized)) {
      return code
    }
  }
  return null
}

function optionMatches(stored, option) {
  const wanted = normalizeLabel(stored)
  if (!wanted) return false
  if (wanted === normalizeLabel(option.label || "") || wanted === normalizeLabel(option.value || "")) return true
  const code = countryCode(stored)
  if (!code) return false
  return countryCode(option.label || "") === code || countryCode(option.value || "") === code
}

function profileValue(profile, token) {
  const fields = profile.fields || {}
  const direct = (fields[token] || "").trim()
  if (direct) return direct
  if (token === "name") {
    const joined = ["honorific-prefix", "given-name", "additional-name", "family-name", "honorific-suffix"]
      .map((part) => (fields[part] || "").trim())
      .filter(Boolean)
      .join(" ")
    if (joined) return joined
  }
  const fallback = { "country-name": "country", "street-address": "address-line1", "tel-national": "tel", "tel-local": "tel" }[token]
  if (!fallback) return ""
  return (fields[fallback] || "").trim()
}

function writtenValue(field, stored) {
  if ((field.tag || "").toLowerCase() === "select") {
    const option = (field.options || []).find((item) => optionMatches(stored, item))
    if (!option) return null
    const preview = (option.label || "").trim() ? option.label : option.value
    return { value: option.value, preview }
  }
  const text = stored.trim()
  return { value: text, preview: text }
}

function sectionAllows(profile, fieldSection) {
  const section = profile.section || "any"
  if (section === "any" || !fieldSection) return true
  return section === fieldSection
}

function parseAutocomplete(raw) {
  const tokens = String(raw || "")
    .split(/\s+/)
    .map((token) => token.toLowerCase())
    .filter((token) => token && !token.startsWith("section-"))
  if (tokens.length === 0) return null
  let section = null
  if (tokens[0] === "shipping" || tokens[0] === "billing") section = tokens.shift()
  if (["home", "work", "mobile", "fax", "pager"].includes(tokens[0])) tokens.shift()
  const token = tokens[0]
  if (!token || token === "on" || token === "off") return null
  return { section, token }
}

function skipReason(field) {
  const inputType = (field.inputType || "").toLowerCase()
  if (inputType === "password") return "password"
  if (["hidden", "file", "checkbox", "radio", "submit", "button", "reset", "image", "range", "color", "date", "datetime-local", "time", "week", "month"].includes(inputType)) {
    return "unsupported"
  }
  const tag = (field.tag || "").toLowerCase()
  if (tag !== "input" && tag !== "textarea" && tag !== "select") return "unsupported"
  const auto = secretAutocomplete(field.autocomplete || "")
  if (auto) return auto
  return secretText(field)
}

function secretAutocomplete(raw) {
  for (const token of String(raw).split(/\s+/)) {
    const lower = token.toLowerCase()
    if (lower.startsWith("section-")) continue
    if (lower === "current-password" || lower === "new-password" || lower === "one-time-code") return "password"
    if (lower.startsWith("cc-")) return "paymentCard"
  }
  return null
}

function secretText(field) {
  const blob = [field.label, field.ariaLabel, field.name, field.id, field.placeholder].filter(Boolean).join(" ")
  const normalized = normalizeLabel(blob)
  if (!normalized) return null
  const passwords = ["password", "passcode", "passwd", "كلمة المرور", "كلمة السر"]
  const cards = ["card number", "credit card", "debit card", "security code", "cvv", "cvc", "csc", "رقم البطاقة", "بطاقة الائتمان"]
  if (passwords.some((phrase) => phraseIn(normalized, phrase))) return "password"
  if (cards.some((phrase) => phraseIn(normalized, phrase))) return "paymentCard"
  return null
}

function phraseIn(normalizedText, phrase) {
  const folded = normalizeLabel(phrase)
  return normalizedText === folded || containsPhrase(normalizedText, folded)
}

const SIGNALS = [
  ["label", SCORE_LABEL, "label"],
  ["ariaLabel", SCORE_ARIA, "ariaLabel"],
  ["name", SCORE_NAME, "name"],
  ["id", SCORE_ID, "id"],
  ["placeholder", SCORE_PLACEHOLDER, "placeholder"],
]

function bestSignal(field) {
  let best = null
  for (const [key, score, via] of SIGNALS) {
    const phrase = bestPhrase(field[key] || "")
    if (!phrase) continue
    const hit = { token: phrase.token, exact: phrase.exact, score, via, phraseLen: phrase.phraseLen }
    best = best ? preferSignal(best, hit) : hit
  }
  return best
}

function preferSignal(current, candidate) {
  const currentScore = current.exact ? current.score : SCORE_CONTAINS
  const candidateScore = candidate.exact ? candidate.score : SCORE_CONTAINS
  if (candidateScore !== currentScore) return candidateScore > currentScore ? candidate : current
  if (candidate.phraseLen !== current.phraseLen) return candidate.phraseLen > current.phraseLen ? candidate : current
  return current
}

function fillToken(profile, token, field, via, confidence) {
  if (confidence < SCORE_CONTAINS) return null
  const stored = profileValue(profile, token)
  if (!stored) return null
  const written = writtenValue(field, stored)
  if (!written) return null
  return { key: token, value: written.value, preview: written.preview, confidence, via }
}

function matchCustom(field, profile) {
  let best = null
  for (const custom of profile.custom || []) {
    const phrase = normalizeLabel(custom.name || "")
    const value = (custom.value || "").trim()
    if (!phrase || !value) continue
    for (const [key, score, via] of SIGNALS) {
      const normalized = normalizeLabel(field[key] || "")
      if (!normalized) continue
      const exact = normalized === phrase
      const loose = !exact && [...phrase].length >= 4 && containsPhrase(normalized, phrase)
      if (!exact && !loose) continue
      const confidence = exact ? score : SCORE_CONTAINS
      const phraseLen = byteLength(phrase)
      const replace = !best || confidence > best.confidence || (confidence === best.confidence && phraseLen > best.phraseLen)
      if (replace) best = { confidence, phraseLen, via, name: custom.name, stored: value }
    }
  }
  if (!best) return null
  const written = writtenValue(field, best.stored)
  if (!written) return null
  return { key: `custom:${best.name}`, value: written.value, preview: written.preview, confidence: best.confidence, via: best.via }
}

function tokenFromType(inputType) {
  const type = (inputType || "").toLowerCase()
  if (type === "email") return "email"
  if (type === "tel") return "tel"
  if (type === "url") return "url"
  return null
}

/** @returns {{ kind: "fill", fill: object } | { kind: "skip", reason: string } | { kind: "none" }} */
export function matchField(field, profile) {
  const skipped = skipReason(field)
  if (skipped) return { kind: "skip", reason: skipped }
  const parsed = parseAutocomplete(field.autocomplete || "")
  if (parsed) {
    if (!sectionAllows(profile, parsed.section)) return { kind: "none" }
    if (FIELD_TOKENS.has(parsed.token)) {
      const fill = fillToken(profile, parsed.token, field, "autocomplete", SCORE_AUTOCOMPLETE)
      return fill ? { kind: "fill", fill } : { kind: "none" }
    }
  }
  const signal = bestSignal(field)
  if (signal) {
    const score = signal.exact ? signal.score : SCORE_CONTAINS
    const fill = fillToken(profile, signal.token, field, signal.via, score)
    return fill ? { kind: "fill", fill } : { kind: "none" }
  }
  const custom = matchCustom(field, profile)
  if (custom) return { kind: "fill", fill: custom }
  const typed = tokenFromType(field.inputType)
  if (typed) {
    const fill = fillToken(profile, typed, field, "inputType", SCORE_INPUT_TYPE)
    return fill ? { kind: "fill", fill } : { kind: "none" }
  }
  return { kind: "none" }
}

export const SCORES = {
  autocomplete: SCORE_AUTOCOMPLETE,
  label: SCORE_LABEL,
  contains: SCORE_CONTAINS,
  inputType: SCORE_INPUT_TYPE,
}

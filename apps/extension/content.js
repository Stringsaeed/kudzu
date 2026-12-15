// Injected into every frame when the user opens Kudzu Forms.
// Scan reads the DOM. Fill writes through the native value setter so React sees the change.
;(() => {
  const root = globalThis.__kudzuForms ?? {}

  function textOf(node) {
    return (node?.textContent || "").replace(/\s+/g, " ").trim()
  }

  function labelFor(el) {
    const doc = el.ownerDocument
    if (el.id) {
      const label = doc.querySelector(`label[for="${CSS.escape(el.id)}"]`)
      if (label) return textOf(label)
    }
    const wrapping = el.closest("label")
    if (wrapping) {
      const clone = wrapping.cloneNode(true)
      clone.querySelectorAll("input, select, textarea").forEach((node) => node.remove())
      return textOf(clone)
    }
    const labelledBy = el.getAttribute("aria-labelledby")
    if (labelledBy) {
      return labelledBy
        .split(/\s+/)
        .map((id) => textOf(doc.getElementById(id)))
        .filter(Boolean)
        .join(" ")
    }
    return ""
  }

  function walk(node, visit) {
    node.querySelectorAll("input, textarea, select").forEach(visit)
    node.querySelectorAll("*").forEach((el) => {
      if (el.shadowRoot) walk(el.shadowRoot, visit)
    })
  }

  function clearMarks(node) {
    node.querySelectorAll("[data-kudzu-field]").forEach((el) => el.removeAttribute("data-kudzu-field"))
    node.querySelectorAll("*").forEach((el) => {
      if (el.shadowRoot) clearMarks(el.shadowRoot)
    })
  }

  function findMarked(node, id) {
    const found = node.querySelector(`[data-kudzu-field="${id}"]`)
    if (found) return found
    for (const el of node.querySelectorAll("*")) {
      if (!el.shadowRoot) continue
      const nested = findMarked(el.shadowRoot, id)
      if (nested) return nested
    }
    return null
  }

  function describe(el, index) {
    const options = el.tagName === "SELECT"
      ? [...el.options].filter((option) => !option.disabled).map((option) => ({
          value: option.value,
          label: (option.label || option.textContent || "").replace(/\s+/g, " ").trim(),
        }))
      : []
    return {
      index: String(index),
      autocomplete: el.getAttribute("autocomplete") || "",
      label: labelFor(el),
      name: el.getAttribute("name") || "",
      id: el.id || "",
      placeholder: el.getAttribute("placeholder") || "",
      ariaLabel: el.getAttribute("aria-label") || "",
      inputType: el.getAttribute("type") || "",
      tag: el.tagName.toLowerCase(),
      options,
    }
  }

  function usable(el) {
    if (el.disabled) return false
    // readOnly exists on inputs and textareas. Selects do not use it, and a stray
    // true would hide country and governorate dropdowns from the scan.
    if ((el.tagName === "INPUT" || el.tagName === "TEXTAREA") && el.readOnly) return false
    if (el.getAttribute("aria-hidden") === "true") return false
    if (el.closest("[hidden]")) return false
    const type = (el.getAttribute("type") || "").toLowerCase()
    if (type === "hidden") return false
    return true
  }

  // React stores the last DOM value on the node. Resetting that tracker, then using the
  // prototype setter, makes the following input event visible to the page.
  function setNativeValue(el, value) {
    const prototype = Object.getPrototypeOf(el)
    const descriptor = prototype && Object.getOwnPropertyDescriptor(prototype, "value")
    const previous = el.value
    if (descriptor && descriptor.set) descriptor.set.call(el, value)
    else el.value = value
    if (el._valueTracker) el._valueTracker.setValue(previous)
    el.dispatchEvent(new Event("input", { bubbles: true }))
    el.dispatchEvent(new Event("change", { bubbles: true }))
  }

  root.scan = () => {
    const doc = document
    clearMarks(doc)
    const fields = []
    let index = 0
    walk(doc, (el) => {
      if (!usable(el)) return
      const id = String(index)
      el.setAttribute("data-kudzu-field", id)
      fields.push(describe(el, id))
      index += 1
    })
    return fields
  }

  root.fill = (items) => {
    let filled = 0
    for (const item of items || []) {
      if (!/^\d+$/.test(String(item.index))) continue
      const el = findMarked(document, String(item.index))
      if (!el) continue
      setNativeValue(el, item.value)
      el.removeAttribute("data-kudzu-field")
      filled += 1
    }
    return { filled }
  }

  globalThis.__kudzuForms = root
})()

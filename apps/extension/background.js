// The shortcut opens the same preview as the toolbar button. Filling still waits for confirm.
chrome.commands.onCommand.addListener((command) => {
  if (command !== "open-forms") return
  chrome.storage.session.set({ commandSeen: Date.now() }).catch(() => {})
  chrome.action.openPopup().catch((error) => {
    const message = error instanceof Error ? error.message : "The shortcut could not open Kudzu Forms."
    chrome.storage.session.set({ commandError: message }).catch(() => {})
  })
})

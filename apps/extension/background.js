// The shortcut opens the same preview as the toolbar button. Filling still waits for confirm.
chrome.commands.onCommand.addListener((command) => {
  if (command !== "open-forms") return
  chrome.action.openPopup().catch(() => {
    // Older Chrome builds refuse openPopup from a command. The toolbar button still works.
  })
})

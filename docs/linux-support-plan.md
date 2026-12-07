# Linux support plan

Investigation only. This document does not add Linux support. It records what is macOS-specific in Kudzu as of 1 December 2026 (main at `52b1f43`), which of those pieces can run on Linux, and a phased way to build them.

Kudzu is a text expander and clipboard history app. The portable parts (snippet model, template renderer, trigger matcher, editor, search) already sit in `kudzu-core` and the Next.js UI. The parts that touch the keyboard, the clipboard, and the frontmost app sit in `kudzu-engine`'s `macos` module. On Linux that module is replaced by an inert stub, so a Linux build of the engine compiles and then does nothing.

The useful first release is an X11 build: expansion, clipboard history, an AppImage, and a `.deb`, for `x86_64`. Wayland, and GNOME Wayland in particular, cannot offer the same behavior without extra permissions and, for clipboard history, a protocol GNOME does not implement. Flatpak is a later packaging question, and it may never be allowed to watch the keyboard.

## Labels

Each area below is one of:

- **Portable.** It already compiles and behaves on Linux, or it is data and UI with no OS calls.
- **Needs a Linux backend.** The public API exists. The body is macOS-only. `other.rs` returns empty results.
- **Blocked on some setups.** A correct backend still cannot do the job on every compositor, sandbox, or permission set. The app should detect that and say so.

## What already travels

These do not need a Linux redesign:

- Snippets, groups, triggers, templates, forms, case propagation, conflicts, Espanso and TextExpander import, backups, dedupe, and the activity wording. `apps/desktop/src-tauri/crates/kudzu-core/`.
- The insertion planner, including the listen-only path that deletes a trigger with backspaces because the final key could not be withheld. `apps/desktop/src-tauri/crates/kudzu-engine/src/plan.rs`.
- Dead-key and shortcut-letter decisions. `apps/desktop/src-tauri/crates/kudzu-engine/src/input.rs`. The macOS input-source reader that feeds them does not travel.
- The engine's public surface: `Engine`, `EngineHost`, `system::*`, and `clipboard::*` in `apps/desktop/src-tauri/crates/kudzu-engine/src/lib.rs`. Linux should implement that surface, not a second API.
- The shell's clipboard poll, history store, and `kzclip://` image protocol. `apps/desktop/src-tauri/src/clipboard/`. They call the engine for pasteboard bytes. The poll loop itself is ordinary Rust.
- Settings, the library file format, and the UI. `apps/desktop/lib/`, `apps/desktop/components/`, `apps/desktop/app/`. Shortcut display already has a non-Mac glyph set in `apps/desktop/lib/keys.ts` (`isMac` is false when `navigator.platform` does not look like a Mac).
- The MCP bridge. `apps/desktop/src-tauri/src/agent.rs` uses a Unix socket (`agent.sock`) in the app data directory. That works on Linux. The documented binary path is still the Mac `.app` path in `apps/website/lib/site.ts`.
- iCloud is already gated. `apps/desktop/src-tauri/src/cloud/mod.rs` reports "iCloud sync is only available on macOS" off the Mac. Leave it that way. Do not invent a Linux sync transport in these phases.

`kudzu-engine` selects the implementation with `cfg(target_os = "macos")` versus everything else (`other.rs`). A Linux backend becomes a third arm, not a rewrite of the matcher.

## Audit

### Keystroke capture and expansion

**Needs a Linux backend.** An active tap that can swallow keys is macOS-only, and it cannot be reproduced on every Linux setup.

| Piece | Where | What it does |
| --- | --- | --- |
| Event tap | `crates/kudzu-engine/src/macos/tap.rs` | `CGEventTap` on a dedicated thread. An active tap returns null to swallow a key. A listen-only tap cannot. |
| Match, hold, insert | `crates/kudzu-engine/src/macos/engine.rs`, `macos/engine/activity.rs` | Runs the matcher on the tap thread, withholds the final key when the tap is active, and plans the edit on a worker. |
| Key classification | `macos/tap.rs` (`classify_parts`) | Command or Control resets the buffer. Option and Shift still produce text. Return and Tab are separators. |
| CoreGraphics bindings | `macos/ffi.rs` | Tap, keyboard unicode, Accessibility, TIS, `UCKeyTranslate`. |
| Layout and IME | `macos/input_source.rs`, `input.rs` | Maps the current layout so copy and paste hit the key that produces `c` and `v`. While an input method is composing (Japanese, Chinese, Korean, Vietnamese Telex), triggers stay off. |
| Stub | `crates/kudzu-engine/src/other.rs` | `start` publishes a status with the tap off. `insert_snippet` is a no-op. |

The matcher itself is portable (`kudzu-core/src/matching/`). App rules key off a string field named `bundle_id`. On the Mac that string is a bundle id (`com.apple.Terminal`, `com.1password.1password`). See `MatchingConfig::default_denied_bundle_ids` and `default_app_insertions` in `kudzu-core/src/matching/mod.rs`.

**Blocked on some setups.** Swallowing a key is a macOS tap privilege. X11's record extension is listen-only. Withholding keys on Linux means grabbing the device and injecting the keys back, which can leave the keyboard dead if the process crashes. Wayland gives an ordinary client no global keyboard stream at all.

### Text injection

**Needs a Linux backend.**

`macos/keys.rs` posts synthetic keystrokes through `CGEventPost` with a private event source, so modifiers the user is holding do not leak into the expansion. Each event carries `SYNTHETIC_MARKER` (`0x004B_5544_5A55`) and the tap ignores it. Held physical keys that are replayed carry `REPLAY_MARKER`. Short text is typed as Unicode. Long text, HTML, and images go through the pasteboard and `⌘V`, then the previous clipboard is restored (`macos/pasteboard.rs`, about 400 ms later). `{{key}}` and `{{delay}}` press real keys and pause. Whole-word triggers re-type Return or Tab after the expansion.

`plan.rs` already distinguishes `PlanMode::Active` (the final key never reached the document) from `PlanMode::ListenOnly` (every key did, so the backspace count includes it). A Linux backend can start in listen-only mode and keep the same planner.

**Blocked on some setups.** GNOME's compositor does not implement `zwp_virtual_keyboard_v1`, so tools that type through that protocol cannot reach native GNOME windows. Synthetic X11 events do not reach native Wayland windows either. Kernel `uinput` does reach them, and it needs write access to `/dev/uinput`.

### Clipboard monitoring

**Needs a Linux backend.** The history model is portable. The pasteboard is not.

| Piece | Where |
| --- | --- |
| Read, write, restore, own-change tracking | `macos/pasteboard.rs` (`NSPasteboard`) |
| Paste into the previous app, thumbnails | `macos/clipboard.rs` (`NSImage` decodes PNG, JPEG, GIF, WebP, TIFF, HEIC, PDF) |
| Poll every 300 ms | `src/clipboard/mod.rs` |
| Classify bytes into text, code, links, colors, images, files | `kudzu-core/src/clipboard.rs` |

Classification matches Apple uniform type identifiers (`public.utf8-plain-text`, `public.html`, `public.png`, `public.file-url`, and so on) and the `org.nspasteboard.*` concealed and transient markers. Linux clipboards speak MIME types (`text/plain`, `text/html`, `image/png`, `text/uri-list`) and have no concealed-type convention.

Password-manager bundle ids that are never recorded live in `default_ignored_apps()` in the same file. They are Mac ids, plus `org.keepassxc.keepassxc`.

**Blocked on some setups.** A background app can watch the X11 clipboard. On Wayland it can watch the clipboard only where the compositor offers `ext-data-control-v1` or `wlr-data-control-unstable-v1`. GNOME (Mutter) and Cinnamon (Muffin) offer neither, including current GNOME 49. `wl-paste --watch` exits there. KDE Plasma 6, Sway, Hyprland, and niri do offer a data-control protocol.

### Frontmost app, caret, and selection

**Needs a Linux backend.** The form window already survives a missing caret.

| Piece | Where | What it does |
| --- | --- | --- |
| Frontmost app, activate, installed apps, icons | `macos/apps.rs` | `NSWorkspace`, bundle id, `/Applications` scan, `NSImage` icons |
| Caret rect, selected text, permissions, Secure Input | `macos/ax.rs` | Accessibility, with a 0.2 s timeout so a hung app cannot stall the caller |
| Form placement | `src/windows.rs` `show_form` | Uses the caret rect when it exists. Otherwise centers the form on the current monitor. |
| Palette target | `src/windows.rs` `toggle_palette` | Remembers the frontmost app and, when a snippet uses `{{selection}}`, reads the selection before the palette takes focus |

`AppInfo.bundle_id` is the identifier the rest of the app stores. On Linux the same field should hold a `.desktop` file id (`org.gnome.Terminal`, `org.kde.konsole`), not a Mac bundle id. The JSON shape does not change. A library exported on a Mac will contain Mac ids that simply never match a Linux window.

**Blocked on some setups.**

- Wayland has no ordinary "who is focused" query. wlroots compositors may expose `wlr-foreign-toplevel-management`. GNOME and KDE do not expose that to normal clients. AT-SPI can report the focused accessible application when the accessibility bus is running, and it misses apps that do not implement it.
- Bringing the previous app back to the front, which palette insert and clipboard paste both do, is a normal X11 message (`_NET_ACTIVE_WINDOW`). GNOME Wayland blocks focus stealing. Typed expansion never needs this, because the target already has focus. The floating palette and clipboard picker do.
- There is no Secure Input. On the Mac, `IsSecureEventInputEnabled` disables the tap for the whole session (password fields, and some full-screen or sudo prompts) and the UI says so. On Linux a listener still sees those keystrokes. The engine must drop them when the focused control is a password or the session is locked, and it must keep the existing rule that activity never stores typed text. That is weaker than Secure Input, and the UI should say so.

### Global shortcuts and the Hyper key

**The registration path is portable on X11 and blocked on many Wayland desktops.** The in-flight Hyper work is display-only and should stay that way.

Today:

- `src/hotkey.rs` registers the palette shortcut (default Control+Alt+Space) and the clipboard shortcut (default Control+Alt+V) through `tauri-plugin-global-shortcut` 2.4.1, which uses `global-hotkey` 0.8.0.
- `normalize()` rewrites `Command`, `Cmd`, and `Meta` to `Super` before the plugin parses the accelerator. On Linux, Super is the right key. The stored string should stay as the settings UI wrote it.
- The plugin is wired in `src/lib.rs`. Failures are logged and the old shortcut is put back.
- Menu labels are formatted in `src/tray.rs` `hotkey_label` (always the Mac glyphs) and in `lib/keys.ts` `acceleratorLabels` (Mac or not, from `isMac`).

`global-hotkey` 0.8.0, and the 0.10.0 release from November 2026, grab keys with X11. Wayland support is two unmerged pull requests (`tauri-apps/global-hotkey` #162 and #172) that talk to the XDG GlobalShortcuts portal. Do not block the Linux port on those PRs landing. On a pure Wayland session the current plugin cannot register a shortcut.

**Hyper key, in flight, not on main.** A separate change plans to treat the macOS Hyper chord as Control+Option+Shift+Command held together. That chord is usually one physical key, remapped outside Kudzu by Karabiner, Raycast, or Hyperkey. The stored accelerator stays the four modifiers, so registration does not change. Display collapses those four modifier kinds to ✦ (U+2726), Raycast-style, for example ✦K. The three-modifier Raycast chord without Shift must not collapse. Files that change is expected to touch:

- `apps/desktop/lib/keys.ts` (the collapse)
- `apps/desktop/components/app/shortcut.tsx` (spoken form)
- `apps/desktop/src-tauri/src/tray.rs` (`hotkey_label`)
- a comment in `src/hotkey.rs` so nobody rewrites the stored string
- `apps/desktop/README.md` and `apps/website/app/docs/page.tsx`

It does not change `classify_parts`, the event tap, or `global-hotkey`. The expansion engine keeps treating Command and Control as "reset the match buffer."

On Linux the same stored string is `Control+Alt+Shift+Command+K`, and `normalize()` already turns Command into Super before registration. The display collapse has to treat Command and Super as one modifier kind. A Linux browser records Super, not Command, because `acceleratorFromEvent` in `keys.ts` follows `isMac`. If the collapse only recognizes the token `Command`, a shortcut recorded on Linux will show four glyphs. X11 also has a modifier named Hyper (Mod3). That is a different key. Kudzu must not map Mod3 to ✦, and it must not store a `Hyper+K` accelerator. People who want one physical key on Linux use `keyd`, `kanata`, or the desktop's own shortcut settings to emit Control+Alt+Shift+Super, the same way Mac users use Karabiner.

The portal, where it exists, lets the user rebind the shortcut in system settings. The app then learns the trigger it was actually given. KDE Plasma has had the portal since 5.27. GNOME 48 has it, with a bind bug fixed in GNOME 49. Hyprland has it. COSMIC and Sway's `xdg-desktop-portal-wlr` do not, as of the portal work tracked in those pull requests.

### Login items

**Portable, with a Mac-only settings deep link.**

`src/lib.rs` initializes `tauri-plugin-autostart` with `MacosLauncher::LaunchAgent` and the argument `--hidden`. Off macOS the plugin ignores the launcher enum and writes an XDG autostart entry: `~/.config/autostart/<app-id>.desktop`. `commands.rs` `update_settings` already calls `enable()` and `disable()` from the "Open at login" switch. The XDG spec is honored by GNOME, KDE, and most other desktop sessions.

The macOS-only pieces are the System Settings URL in `macos/mod.rs` (`open_settings("loginItems")` opens the Login Items pane) and the Homebrew cask's LaunchAgents note in `scripts/release/update-cask.sh`. The login-item fix on main (`fix(desktop): make Open at login register the Kudzu app`) is about registering the Mac app with SMAppService. It does not affect the XDG file.

**Blocked on some setups.** A Flatpak cannot write a useful autostart file inside its sandbox. It has to ask the Background portal. That is a phase 3 concern. A normal AppImage or `.deb` can write the XDG file.

### Tray, menu, dock, and windows

**Needs Linux-specific presentation. The tray plugin itself is cross-platform.**

| Piece | Where | Linux note |
| --- | --- | --- |
| Status icon and menu | `src/tray.rs` | `TrayIconBuilder` uses libayatana-appindicator (StatusNotifierItem) on Linux. `set_icon_as_template(true)` is a macOS template image. Gate it, or the Linux build may fail to compile. Ship a color icon. Left-click-to-menu is normal for an indicator. |
| App menu with Hide, Services, and Close Windows | `src/tray.rs` `create_app_menu` | Already `cfg(target_os = "macos")`. |
| Agent icon, no Dock icon by default | `src-tauri/Info.plist` (`LSUIElement`), `src/lib.rs` and `commands.rs` (`ActivationPolicy::Accessory` / `Regular`) | Already `cfg`'d. The setting "Show in Dock while open" (`settings.rs` `show_in_dock`, `components/app/main/settings.tsx`) is Mac copy. On Linux, show a normal taskbar button and a tray icon when a StatusNotifier host is running. Ubuntu ships one. Fedora GNOME often does not, unless the AppIndicator extension is installed. The window and the shortcuts still work without a tray. |
| Vibrancy, overlay title bar, traffic lights, private API | `tauri.conf.json` (`macOSPrivateApi`, `titleBarStyle`, `trafficLightPosition`, `windowEffects`), `src/windows.rs` `floating_effects` and `round_corners` | macOS. `round_corners` is already a no-op elsewhere. Transparent windows plus client-side shadows are unreliable on Wayland. Phase 1 should use opaque windows and the desktop's title bar for the main window. |
| Floating palette, form, clipboard, permissions | `src/windows.rs`, `src/permissions/mod.rs` | The windows themselves are cross-platform. Focus, stacking, and "visible on all workspaces" vary by compositor. |

Keep running when the last window closes. `src/lib.rs` already prevents exit on `ExitRequested` with no code, so Quit stays a menu item. That matches a tray app on Linux too.

### Permissions

**Needs a Linux replacement for the companion. There is no Accessibility prompt to open.**

| Piece | Where |
| --- | --- |
| Accessibility and Input Monitoring probes, Secure Input, caret, selection | `macos/ax.rs`, `macos/ffi.rs` |
| Companion window, drag the icon into System Settings, reveal in Finder | `src/permissions/mod.rs`, `src/permissions/macos.m`, compiled by `src-tauri/build.rs` with `xcrun clang` only on macOS |
| Copy for the companion | `apps/desktop/docs/PERMISSIONS.md`, `components/app/permissions/` |
| Status strings | `kudzu-core/src/activity.rs`, `components/app/main/status.tsx` |

`build.rs` links AppKit and CoreGraphics only when `CARGO_CFG_TARGET_OS` is `macos`. That part is already safe. The companion's Objective-C is the thing that must stay behind that cfg. On Linux the same window should explain the real requirement for the session type (nothing to grant on a typical X11 session; the `input` group and a `uinput` udev rule on Wayland) and re-check on a timer, the way the Mac engine polls TCC.

`PermissionStatus` has two booleans, `accessibility` and `input_monitoring`, and the UI treats Accessibility as the right to type. On Linux, map "we can inject text" onto `accessibility` and "we can listen" onto `input_monitoring`, so the existing status and activity sentences keep working. Adjust the sentences that name macOS when the host is Linux. The JSON field names stay.

### Updater, signing, and packaging

**Needs a Linux release path. The updater plugin is already a dependency. The feed is Mac-only.**

| Piece | Where | Linux note |
| --- | --- | --- |
| Check, download, install on quit | `src/updater.rs` | `tauri-plugin-updater` verifies a minisign signature. The same key can sign Linux artifacts. |
| "Move Kudzu to Applications" | `updater.rs` `location_problem` | Looks for `.app`, App Translocation, and `/Volumes/`. On Linux it finds nothing and would allow an update. Add a check that an AppImage's path is writable. |
| Manifest | `scripts/release/latest-json.mjs` | Writes `darwin-aarch64` and `darwin-x86_64` only, both pointing at the universal archive. A Linux client that polls this file sees no update. A careless rewrite could also drop the Mac keys. |
| Build, notarize, staple | `scripts/release/build.sh`, `.github/workflows/build-macos.yml` | Apple certificate, notary API key, provisioning profile, universal binary. None of that applies to Linux. |
| Bundle targets | `tauri.conf.json` | `"app"` and `"dmg"` only. `minimumSystemVersion` is 14.0. `createUpdaterArtifacts` is already true. |
| Entitlements | `Kudzu.icloud.entitlements`, `tauri.icloud.conf.json` | Must stay out of Linux builds. The comment in the entitlements file and `AGENTS.md` already say they are applied only with the provisioning profile. |
| Homebrew | `scripts/release/update-cask.sh`, the `homebrew` job in `build-macos.yml` | Stays Mac-only. |

Locked Tauri is 2.12.5. AppImage and deb have been bundle targets since Tauri 2.0. Upstream has since taught the updater to install deb and rpm packages, and the bundler has a pacman target. Confirm those are in the Tauri version Kudzu actually builds before depending on them. Phase 1 should not.

An AppImage is the artifact the app can replace in place. A deb or rpm install needs a privileged package transaction. Prefer the AppImage as the updater target. People who installed the deb download a new deb, or use a package repository later.

Build the AppImage on Ubuntu 22.04 (or Debian 12). Those still ship WebKitGTK 4.1, and they keep the glibc floor low enough for current Debian and Ubuntu desktops. Building on a newer runner raises the glibc requirement and the AppImage then fails on older systems with `GLIBC_2.xx not found`.

There is no notarization step. The minisign signature is the trust check. A detached signature on the GitHub release is enough for the deb.

### CI

**Needs a Linux job. The current workflow cannot build this.**

`.github/workflows/ci.yml` runs a single `desktop` job on `xcode-27`. It installs the workspace, checks design assets, typechecks and lints both frontends, builds them, then runs `cargo clippy` and `cargo test` for the Tauri workspace. `.github/workflows/release.yml` calls `build-macos.yml` only. `release-please` only versions `apps/desktop/`, so this plan (a root `docs/` file) does not cut a release.

A Linux `cargo check` of `kudzu-desktop` is the first compile gate. Likely fixes, all small, before any feature work: `set_icon_as_template` in `tray.rs`, and any other macOS tray or window method that is not already inside `cfg(target_os = "macos")`. `objc2` and `objc2-cloud-kit` are already target-gated in `src-tauri/Cargo.toml`. The engine's macOS crates are target-gated in `kudzu-engine/Cargo.toml`.

### Website and install copy

**Portable as a site. The copy is Mac-only, and it should stay that way until a Linux build exists.**

The download button, the DMG steps, and the Homebrew command assume a Mac:

- `apps/website/lib/site.ts` (title, download URL, `brew install --cask`)
- `apps/website/lib/releases.ts` (picks `*_universal.dmg`)
- `apps/website/app/download/route.ts` (redirects `/download` at that DMG)
- `apps/website/app/page.tsx`, `apps/website/app/docs/page.tsx`, `apps/website/app/privacy/page.tsx`
- `apps/website/components/download-action.tsx` (on a phone, "share the Mac link")
- `apps/website/lib/compare.ts` (Kudzu's platform row is "macOS 14 or later"; Espanso's row already says it runs on Linux)

Change these in the same release that publishes a Linux artifact, not before. Until then the site would advertise a download that does not exist. Comparison pages should keep saying Kudzu is a Mac app until that release, because that is true today.

### Everything else checked

| Area | Verdict | Where |
| --- | --- | --- |
| Single instance | Portable. The plugin uses a socket or D-Bus on Linux. | `src/lib.rs` |
| Logging | Portable. The plugin writes under the app log dir. The Mac path in the comment (`~/Library/Logs/...`) is only the macOS layout. | `src/lib.rs` |
| Themes | Portable at the web layer. Native vibrancy is Mac-only, covered above. | `src/windows.rs` `apply_theme` |
| Rich-text editor and formatting tests | Portable. `pnpm test:formatting` runs `scripts/tests/formatting.test.mjs`. The README's AppKit HTML-import check is a macOS test and stays there. | `apps/desktop/README.md` |
| Dev identity | Portable idea, Mac paths. Kudzu Dev (`sh.saeed.kudzu.dev`) uses a separate data dir. On Linux that is `~/.local/share/<id>/` via Tauri's path API, not `~/Library/Application Support`. | `apps/desktop/README.md`, `src/lib.rs` |

## Recommended approaches

Detect the session once at startup and stick to it.

1. Read `XDG_SESSION_TYPE`, then `WAYLAND_DISPLAY`, then `DISPLAY`.
2. If the session is Wayland, do not attach the X11 backend just because `DISPLAY` is set. That socket is XWayland. It sees X11 clients only, and injections into it never reach native Wayland windows. Phase 1 should report a clear "this session is Wayland" status and leave the tap off.
3. If the session is X11, use the X11 backend.
4. Record `XDG_CURRENT_DESKTOP` so later Wayland code can tell GNOME, KDE, and wlroots apart.

### X11 (phase 1)

| Job | Tool | Notes |
| --- | --- | --- |
| Listen to keys | `x11rb`, XRecord (or the XInput2 raw stream if record is unavailable) | Listen-only. The user's keys reach the focused app. `PlanMode::ListenOnly` then sends backspaces. The trigger flashes and disappears. That is the phase 1 tradeoff, and it avoids grabbing the keyboard. |
| Type, backspace, paste chord | `x11rb` XTest | The session user can do this on a normal X server. No `input` group. |
| Layout | `xkbcommon`, keymap from the X server | Use the same idea as `input.rs` `shortcut_key`: the keycode that produces `c` and `v` on this layout, so Dvorak paste works. Dead keys go through the existing `KeyContext`. |
| Ignore our own events | An in-process queue | There is no `CGEvent` user-data field. Remember the events we just sent and drop them when the record stream echoes them, or an expansion will expand itself. |
| Clipboard | `x11rb` plus the XFixes selection notify | Translate MIME to the UTI strings in `kudzu_core::clipboard::uti` at this boundary, so the classifier, the history file, and restores stay unchanged. `text/plain;charset=utf-8` becomes `public.utf8-plain-text`, `text/html` becomes `public.html`, `image/png` becomes `public.png`, `text/uri-list` file URLs become `public.file-url`. Nautilus also writes `x-special/gnome-copied-files`. Prefer the URI list when both exist. |
| Own writes | The existing own-change counter | Bump a local change count when Kudzu writes the selection, and teach `is_own_change` about it. Also set a private target on Kudzu's own transient pastes so a future Linux build can skip them the way `org.nspasteboard.TransientType` is skipped. Other apps will not set that target. Passwords still depend on `kudzu_core::secrets` and the ignored-app list. |
| Frontmost app | `_NET_ACTIVE_WINDOW`, `_NET_WM_PID`, `WM_CLASS` | Resolve `WM_CLASS` to a `.desktop` id by scanning `XDG_DATA_DIRS/applications`. Store that id in `bundle_id`. Activate with a `_NET_ACTIVE_WINDOW` client message. |
| Caret and selection | AT-SPI if the bus is up, otherwise skip | The form already centers on the monitor. Selection for `{{selection}}` can send Ctrl+C, save the clipboard, and restore it, which is the Mac fallback in `pasteboard::copy_selection`. Try AT-SPI selected text first so a palette open does not beep. |
| Paste chord | Ctrl+V, and Ctrl+Shift+V in terminals | Add Linux desktop ids next to the existing Mac terminal ids in `default_app_insertions`: `org.gnome.Terminal`, `org.kde.konsole`, `org.gnome.Ptyxis`, and the ids Alacritty, kitty, WezTerm, and Ghostty actually ship. Keep the Mac ids. An unused id never matches. |
| IME | IBus and Fcitx D-Bus | While a preedit is active, do not match. X11 IBus often consumes the keys before clients see them. The D-Bus check is still required, because the engine's rule is "never fire inside a composition." |
| Shortcuts | The existing plugin | Works on X11 via `XGrabKey`. |
| Autostart | The existing plugin | Confirm the generated file contains the `--hidden` argument. |
| Tray | Tauri's indicator, with `libayatana-appindicator3-dev` at build time | Color icon. No template bit. |
| Thumbnails | `image` crate, PNG and JPEG first | HEIC and PDF can wait. `NSImage` is what decodes those today. |

### Wayland (phase 2)

Do this as two slices. Typed expansion never steals focus. The palette, the clipboard picker, and "paste into the app I was in" do.

**Typed expansion**

| Job | Tool | Notes |
| --- | --- | --- |
| Listen | `evdev` (pure Rust ioctl on `/dev/input/event*`) | The user must be in the `input` group, or equivalent udev access. This is the same privilege as a keylogger. Say that in the setup screen. Do not `EVIOCGRAB`. A grab can withhold keys, and a crash can leave the keyboard grabbed. That experiment needs its own tiny process and a death path that always ungrabs. It is not the default. |
| Type | `uinput` through the same `evdev` crate | Create a virtual keyboard named so the listener can ignore it (the stand-in for `SYNTHETIC_MARKER`). Load an XKB keymap with `xkbcommon` from the desktop's configured layout (GNOME `org.gnome.desktop.input-sources`, KDE `kxkbrc`, or `XKB_DEFAULT_LAYOUT`). Re-read it when the layout changes. |
| Do not use as the primary path | `ydotool`, `dotool`, `wtype`, `enigo` | `wtype` needs `zwp_virtual_keyboard_v1`. GNOME does not implement it. KDE is not a dependable target for it either. `ydotool` and `dotool` need a daemon, a socket, and they type keycodes. `enigo`'s Wayland backend does not reach native GNOME windows. Shelling out also cannot mark events as ours. They are fine as a manual fallback for a user who already runs them. They should not be required packages. |
| IME | IBus and Fcitx over D-Bus, before matching | evdev sees keys before the input method. This check is mandatory on Wayland, or a pinyin composition will fire triggers. |
| Passwords | AT-SPI password role, and logind session lock | Clear the match buffer. Do not record activity beyond the existing "secure input" style outcome. |

**Clipboard, shortcuts, and focus**

| Job | Where it works | Where it does not |
| --- | --- | --- |
| Background clipboard via `arboard` with the `wayland-data-control` feature, or a small data-control client | KDE Plasma 6, Sway, Hyprland, niri (`ext-data-control-v1` or `wlr-data-control`) | GNOME and Cinnamon. A Shell extension can see Mutter's clipboard from inside the compositor. That is a separate, version-fragile project. It is not part of the Rust app. Focused `wl-paste` is not a history watcher. |
| Global shortcuts | XDG GlobalShortcuts portal through `ashpd`, called directly while `global-hotkey` is X11-only | The user confirms each shortcut in a system dialog and can rebind it there. KDE, GNOME 49, and Hyprland. Sway's portal and COSMIC do not implement it yet. Fallback: a desktop shortcut that runs a CLI flag to toggle the palette, if we add one. |
| Caret and focused app | `atspi` | Works for GTK, Qt, Firefox, and LibreOffice when the accessibility bus is up. Misses many terminals' text, games, and some Electron apps. The form's monitor fallback covers the miss. |
| Activate the previous app | wlroots foreign-toplevel activate, where the compositor allows it | GNOME blocks focus stealing. Palette paste on GNOME may require the user to click the target. Ship typed expansion first, and treat paste-back as its own milestone with an honest limitation in the UI. |

### Crates to take, and crates to leave

Take these only after an explicit dependency approval (`AGENTS.md` asks for that):

- `x11rb`, for the X11 connection, XRecord or XInput, XFixes, and XTest. Pure Rust. Prefer it to libX11 and to shelling out to `xdotool`.
- `xkbcommon`, for layouts. The system library is already on Wayland and X11 desktops.
- `evdev`, in phase 2, for reading event nodes and writing `uinput`. Pure Rust ioctls.
- `atspi`, for caret, selection, password role, and focused app. It pulls `zbus`.
- `ashpd`, in phase 2, for the GlobalShortcuts portal.
- `arboard` with `wayland-data-control`, in phase 2, only for compositors that offer the protocol. Keep the X11 clipboard on `x11rb` so phase 1 has one X connection.
- `image`, if it is not already in the engine, for PNG and JPEG thumbnails.

Leave these:

- `rdev` and `device_query`. They listen on X11, they cannot swallow, they have no Wayland story, and they do not share Kudzu's tap thread model.
- `enigo`. It is a reasonable prototype and a poor fit here: its Wayland typing does not reach GNOME, and it cannot mark synthetic events.
- `ydotool`, `dotool`, `wtype`, `xdotool`, and `wl-clipboard` as required runtime tools.
- Espanso's source. Espanso is GPL-3. Kudzu is MIT. The listen-then-backspace shape and the evdev-on-Wayland shape are ideas, not code to copy.

Build packages on the Linux runner: `libwebkit2gtk-4.1-dev`, `libayatana-appindicator3-dev`, `librsvg2-dev`, `patchelf`, `libxkbcommon-dev`. Those are system packages, not Cargo dependencies.

### Permission and UX tradeoffs

| Setup | What the user must allow | What Kudzu can honestly promise |
| --- | --- | --- |
| X11 session | Nothing on a typical desktop. The logged-in user can record and send XTest events. | Expansion and clipboard history. The trigger is visible for a moment. |
| Wayland, user in `input`, `uinput` writable by that group | A one-time `usermod -aG input` and a udev rule such as `KERNEL=="uinput", GROUP="input", MODE="0660"`, then a re-login. The app cannot grant this itself. | Typed expansion on GNOME, KDE, and wlroots. Clipboard history on KDE and wlroots. |
| Wayland, GNOME, no extra group | GlobalShortcuts portal dialog for the two shortcuts, if GNOME is new enough. | Quick Search and the clipboard picker can open. They cannot type into other apps, and they cannot see copies made in other apps. |
| Locked-down X (no RECORD, no XTest) | Nothing the app can fix. | Status explains that this session blocked the tap. |
| Flatpak or Snap | A sandbox hole for `/dev/input` and `/dev/uinput`, which stores reject for good reason. | Shortcuts through the portal. Expansion only with a helper outside the sandbox. |
| Password field or locked session | None. | Matching pauses. This is not Secure Input. A listener that is allowed to see keys still receives them. It must not keep them. |

The Mac permission companion (drag the icon, watch System Settings) does not have a Linux counterpart. Replace that window's body. Keep the window.

## Architecture

Keep the engine's public signatures. `lib.rs` already says the Tauri app compiles against them.

```rust
#[cfg(target_os = "macos")]
mod macos;
#[cfg(target_os = "linux")]
mod linux;
#[cfg(not(any(target_os = "macos", target_os = "linux")))]
mod other;
```

`linux/mod.rs` exposes the same `Imp`, `system`, and `clipboard` modules that `macos/mod.rs` and `other.rs` expose. Inside `linux`, pick a backend at runtime:

- `Session::X11` holds one `x11rb` connection, the record stream, and the XTest path.
- `Session::Wayland` holds the evdev listener and the uinput keyboard, added in phase 2.
- `Session::Unsupported` matches today's stub and sets a summary the UI can show ("Wayland support is not in this build yet", or "this session blocked keyboard access").

Do not add a new trait above `Engine`. The `cfg` switch is the boundary. Shared code that is already OS-free (`plan.rs`, `hold.rs`, `input.rs`, `library.rs`, `status.rs`, `activity.rs`) stays shared.

Shell `cfg(target_os = "macos")` stays the right tool for a handful of call sites, not a second abstraction layer:

- template tray icons
- activation policy and the Dock setting
- the Objective-C permission companion
- vibrancy and `round_corners`
- the updater's `.app` path check
- macOS reopen (`RunEvent::Reopen` in `src/lib.rs`)

Clipboard MIME translation lives in the Linux engine, not in `kudzu-core`. The core keeps matching UTIs. App-rule defaults gain Linux desktop ids beside the Mac bundle ids. No `SYNC_VERSION` bump: these are new default set entries and new JSON keys are not required. A Kudzu JSON file from a Mac still decodes. Its app rules name Mac ids.

`secure_input` stays a boolean in `EngineStatus`. On Linux it means "a password control is focused, or the session is locked." The summary string is already free text. Use a Linux sentence ("A password field is focused, so expansion is paused") instead of naming Secure Input. The activity outcome variant can stay, with wording chosen by the host.

Hyper display, once that change lands, is a formatter in `keys.ts` and `tray.rs`. The Linux port consumes it. It does not add a modifier.

## Phased plan

### Phase 1. X11, clipboard, AppImage, and deb

**Ship**

- Session detection that refuses Wayland, including Wayland-with-`DISPLAY`.
- X11 listen-only expansion for plain text, paste insertion, HTML paste (plain plus `text/html`), `{{key}}` and `{{delay}}`, whole-word separators, undo by Backspace, and the IME pause.
- Clipboard history for text, HTML, PNG, JPEG, and file URI lists, with own-write suppression and the ignored-app list extended by Linux desktop ids.
- Frontmost-app rules and terminal paste (Ctrl+Shift+V).
- Global shortcuts through the current plugin.
- Open at login through the current autostart plugin.
- Tray icon when a StatusNotifier host exists. Opaque main window with the desktop's title bar.
- A short Linux setup state in the existing permission window.
- `x86_64` AppImage and `.deb`, built on Ubuntu 22.04.
- AppImage updates through the existing updater and minisign key. The deb is a download, not an in-app update.
- `latest.json` gains `linux-x86_64` without dropping `darwin-aarch64` or `darwin-x86_64`.

**Leave out**

- Wayland capture or injection, even a "best effort" XWayland path.
- Exclusive keyboard grabs.
- Flatpak, rpm, pacman, aarch64.
- GNOME Shell extensions.
- iCloud, or any replacement sync.
- Website copy, until the artifacts exist and a follow-up says the site should mention them.
- HEIC, PDF, and Finder-style file icons.
- A Hyper implementation. Consume the display change if it has merged. Do not start a second one.

**Size.** This is the largest phase. It adds a `linux` module whose responsibilities match the macOS tap, key posting, pasteboard, and frontmost-app files, plus the shell gates and the release job. The matcher, templates, editor, and history model stay put. A first slice that expands one plain-text trigger in Xvfb is a fraction of that. Clipboard images, rich paste, and the setup copy are the rest.

Roughly: a new module of several files under `kudzu-engine/src/linux/`, small `cfg` edits in `tray.rs`, `updater.rs`, `permissions/mod.rs`, and `commands.rs`, Linux default ids in `kudzu-core`, and a new GitHub Actions workflow plus a merge step in `latest-json.mjs`. On the order of fifteen to twenty-five files, most of them new and concentrated in the engine.

**Risks.**

- XRecord or XTest missing on a locked-down server. Detect it and keep the tap off.
- Our own XTest events re-enter the matcher. The ignore-queue has to be tested with a real expansion, including a snippet whose text contains a trigger.
- Non-US layouts. Dvorak and one non-Latin layout are release tests, not follow-ups.
- IBus or Fcitx on X11. A composition that still fires a trigger is a bug, not a known limitation.
- The updater manifest. Publishing Linux keys must be a merge into the Mac manifest, not a second `latest.json` upload that overwrites it.
- `set_icon_as_template` and any other macOS-only Tauri method that is called unconditionally. Fix those before feature work, or CI on Linux is noise.

**CI and release.**

- Add an Ubuntu 22.04 job to `ci.yml` for `cargo clippy --workspace --all-targets -- -D warnings` and `cargo test --workspace`. Keep the frontend and design checks on the existing macOS job.
- Add `build-linux.yml`, called from `release.yml` beside `build-macos.yml`, so a Linux failure does not block a Mac release and a Mac failure does not throw away a Linux build. Both upload to the same GitHub release.
- Merge manifests in one step after both builds: Mac job writes the darwin platforms, Linux job writes `linux-x86_64`, a final step combines them. Never let the Linux job upload a full `latest.json` by itself.
- The deb does not go through Homebrew. No cask change.

**How to test.**

- `cargo test` on Linux for `kudzu-core` and the engine's planner. Add unit tests for MIME-to-UTI mapping, the synthetic-event ignore queue, and desktop-id defaults.
- An Xvfb test: start a GTK text entry, send keystrokes with XTest, expect the expansion. GitHub-hosted runners can do this. They cannot do evdev.
- By hand, on Ubuntu on Xorg: US, Dvorak, a non-Latin layout, IBus or Fcitx preedit, a password field in Firefox, a terminal paste, a long paste that restores the previous clipboard, an image copy, a file copy in the file manager, Quick Search, a form snippet, Open at login, and an AppImage update against a previous AppImage.

### Phase 2. Wayland

**Ship**

- evdev listen and uinput type, with the setup screen for the `input` group and the udev rule.
- IME pause that works when the keys arrive before the input method.
- Clipboard history where a data-control protocol exists, and a specific empty state on GNOME ("this desktop does not let apps watch the clipboard").
- Portal shortcuts for the palette and the clipboard picker, with X11 grabs left in place for X11 sessions.
- AT-SPI caret, selection, focused app, and password role.
- Typed expansion on GNOME, KDE, and a wlroots compositor (Sway or Hyprland).

**Leave until it works in front of you**

- Palette and clipboard paste-back on GNOME. If focus cannot return to the previous app, the command copies to the clipboard and says so. The Mac picker already has a "copied" result when it cannot paste (`lib/backend.ts`).
- An exclusive grab.
- A GNOME Shell extension.

**Size.** Less new structure than phase 1, and more uncertainty. The listener and the virtual keyboard are one module on top of the phase 1 trait surface. The time goes into compositor differences: GNOME clipboard, portal dialogs, focus stealing, and layout switches while the app is running. Expect the GNOME gaps to dominate the work, not the evdev read loop.

**Risks.**

- `/dev/uinput` permissions differ by distro. Ubuntu's `input` group is not Fedora's layout. Detect the device node and print the actual reason.
- A virtual keyboard with the wrong keymap types garbage on any layout but US. Read the layout from the desktop, and test a non-US layout before calling the slice done.
- evdev plus a missing IME check will expand inside pinyin. That is the bug to test first.
- Portal shortcuts can be rebound by the user. Show the binding the portal reports, not only the one Kudzu asked for.
- `global-hotkey` may grow a Wayland backend later. Prefer `ashpd` until a released backend matches Kudzu's register and unregister calls, then consider deleting the direct client.
- Accessibility bus off by default on some desktops. Caret and password detection degrade. Expansion must still pause on the lock screen via logind.

**How to test.** By hand. Wayland CI (Weston or Cage in a headless runner) is flaky and does not represent GNOME or KDE. Keep it out of the required check. The manual matrix:

| Session | Typed expansion | Clipboard history | Shortcuts | Paste from the palette |
| --- | --- | --- | --- | --- |
| Ubuntu LTS, GNOME, Wayland | Yes, after the group and udev rule | No, and the UI says so | Portal, on GNOME 49 or newer | Copy if focus cannot move |
| Fedora, KDE Plasma, Wayland | Yes | Yes, via data-control | Portal | Yes if the compositor allows activation |
| Sway or Hyprland | Yes | Yes | Portal on Hyprland. A CLI or desktop shortcut on Sway until its portal exists | Foreign-toplevel activate where allowed |

Also: layout switch at runtime, IBus and Fcitx5 preedit, a password field, and a locked session.

### Phase 3. More packages, and the sandbox decision

**Ship when phase 2's limits are written down in the app, not only in this file.**

- rpm for Fedora, using Tauri's rpm target, once the glibc floor is still Ubuntu 22.04 or the Fedora package is built on Fedora.
- AUR: Tauri's pacman target emits a `PKGBUILD`. Use it only after the locked Tauri actually contains that target. Until then, a hand-written `PKGBUILD` that wraps the AppImage is enough if someone asks.
- `aarch64`, including people on Asahi. Same backends. A second runner.
- Website: OS detection on the download button, a Linux install section, and comparison rows. Files are listed in the audit. `/download` should keep sending Macs to the DMG and send Linux browsers to the AppImage.
- Flatpak: decide explicitly. The recommendation is to skip Flathub for the expansion engine. A portal that lets a sandboxed app read every key does not exist, and Flathub review is right to refuse `--device=all` for this. Shortcuts and, on some desktops, nothing else can live inside the sandbox. A privileged helper outside the sandbox (a systemd user service that owns evdev and uinput, with the UI talking to it over the existing Unix-socket pattern) is the only design that can work, and it is a separate product decision. Snap has the same shape.

**Size.** Packaging, review, and copy. Little engine code, unless the helper is approved. The helper would be a fourth process, smaller than the engine and easy to get wrong on upgrades. Do not start it inside the phase 1 or phase 2 work.

**Risks.** Two builds of the same version (AppImage and distro package) updating past each other. Document which one the updater owns (the AppImage). Distro packages update through the distro. A Flatpak helper that drifts from the UI is worse than no Flatpak.

## Risks, in the order they threaten the port

1. **GNOME Wayland is the default session on Ubuntu and Fedora Workstation.** Phase 1 does not support it, on purpose. If the app attaches to XWayland and looks half-working, people will file bugs we cannot fix. Refusing the session is the feature.
2. **Watching every key is a keylogger's privilege.** X11 grants it quietly. Wayland grants it through the `input` group. The setup copy has to say that, and the process must not log keystrokes. Activity already stores outcomes, not text. Keep it that way.
3. **There is no Secure Input.** Password and sudo keystrokes are visible to whichever backend is listening. Pause on password roles and on a locked session. Document the gap in the permission window.
4. **Layouts and input methods.** Raw keycodes plus a US keymap are a broken expander. XKB from the start, on both backends. IME pause before Wayland is enabled for anyone but the developer.
5. **The updater feed.** `latest-json.mjs` writes only darwin platforms. A Linux job that uploads `latest.json` on its own will either hide Linux updates from Macs or hide Mac updates from everyone, depending on which job finishes last.
6. **Focus stealing on Wayland** makes the palette and the clipboard picker unable to paste back on GNOME even after typing works.
7. **Flatpak and the GlobalShortcuts portal are easy to over-promise.** The portal does not see trigger typing. The sandbox does not get evdev. Sway and COSMIC may not even have the portal.
8. **Espanso is GPL-3.** Reading it for architecture is fine. Copying it is not.

## What stays macOS-only

- iCloud and CloudKit (`src/cloud/apple.rs`, the entitlements, the provisioning profile).
- Notarization, the Developer ID certificate, the universal binary, and the Homebrew cask.
- The permission companion's AppKit guide (`permissions/macos.m`).
- Menu-bar template icons, vibrancy, overlay title bars, traffic lights, and the Dock policy.
- Secure Input as the OS implements it.
- `NSImage` decoding of HEIC and PDF, until a Linux decoder is worth adding.
- Login Items and Accessibility deep links (`x-apple.systempreferences:...`).

## First implementation slice

When implementation starts, do this and stop:

1. Make `cargo clippy` and `cargo test` pass on Ubuntu 22.04 for the existing workspace. Fix macOS-only calls that break the Linux build. No behavior change on the Mac.
2. Add `linux` session detection. On Wayland, show the unsupported status. On X11, connect with `x11rb`.
3. Expand one plain-text immediate trigger into a GTK entry under Xvfb, listen-only, US layout, and prove our own keystrokes do not re-trigger.
4. Only then add paste insertion, the clipboard poll, shortcuts, the tray, and the packages.

That slice is the proof that the `cfg` boundary and `plan.rs` are the right reuse. The rest of phase 1 builds on a tap thread that already matches.

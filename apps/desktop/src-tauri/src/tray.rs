//! Menu bar icon and menu.

use std::sync::atomic::{AtomicBool, AtomicU8, Ordering};

use kudzu_engine::{EngineStatus, TapMode};
use tauri::image::Image;
use tauri::menu::{Menu, MenuItem, PredefinedMenuItem};
use tauri::tray::TrayIconBuilder;
use tauri::{AppHandle, Emitter, Manager, Wry};

use crate::state::{core, EV_NAVIGATE, EV_NEW_SNIPPET};
use crate::updater::UpdateState;
use crate::windows;

const TRAY_ID: &str = "kudzu";

struct Items {
    status: MenuItem<Wry>,
    pause: MenuItem<Wry>,
    search: MenuItem<Wry>,
    clipboard: MenuItem<Wry>,
    updates: MenuItem<Wry>,
}

/// Which menu-bar glyph to show (the same set as the native app's).
#[derive(Clone, Copy)]
enum Glyph {
    Normal = 0,
    Paused = 1,
    SecureInput = 2,
    NeedsPermission = 3,
}

/// The glyph last shown, so the update dot can be added or removed without engine status.
static GLYPH: AtomicU8 = AtomicU8::new(Glyph::Normal as u8);
/// Whether a downloaded update is waiting (draws a dot on the glyph).
pub(crate) static UPDATE_DOT: AtomicBool = AtomicBool::new(false);

fn icon(glyph: Glyph) -> Image<'static> {
    let bytes: &'static [u8] = match glyph {
        Glyph::Normal => include_bytes!("../icons/tray.png"),
        Glyph::Paused => include_bytes!("../icons/tray-paused.png"),
        Glyph::SecureInput => include_bytes!("../icons/tray-secure.png"),
        Glyph::NeedsPermission => include_bytes!("../icons/tray-permissions.png"),
    };
    let image = Image::from_bytes(bytes).expect("tray icon");
    if UPDATE_DOT.load(Ordering::Relaxed) {
        with_dot(&image)
    } else {
        image
    }
}

/// Adds a small filled dot in the top-right corner. Template images use alpha only, so the
/// dot takes the menu bar's text colour, like the system's own badges. A clear ring separates
/// it from the glyph underneath.
fn with_dot(image: &Image<'_>) -> Image<'static> {
    let (w, h) = (image.width() as i64, image.height() as i64);
    let mut rgba = image.rgba().to_vec();
    let r = (w.min(h) as f64 * 0.17).max(2.0);
    let (cx, cy) = (w as f64 - r - 0.5, r + 0.5);
    for y in 0..h {
        for x in 0..w {
            let d = ((x as f64 + 0.5 - cx).powi(2) + (y as f64 + 0.5 - cy).powi(2)).sqrt();
            let i = ((y * w + x) * 4) as usize;
            if d <= r {
                rgba[i..i + 4].copy_from_slice(&[0, 0, 0, 255]);
            } else if d <= r + r * 0.45 {
                rgba[i + 3] = 0;
            }
        }
    }
    Image::new_owned(rgba, w as u32, h as u32)
}

fn glyph_from(n: u8) -> Glyph {
    match n {
        1 => Glyph::Paused,
        2 => Glyph::SecureInput,
        3 => Glyph::NeedsPermission,
        _ => Glyph::Normal,
    }
}

fn refresh_icon(app: &AppHandle) {
    if let Some(tray) = app.tray_by_id(TRAY_ID) {
        let _ = tray.set_icon(Some(icon(glyph_from(GLYPH.load(Ordering::Relaxed)))));
        let _ = tray.set_icon_as_template(true);
    }
}

fn glyph_for(status: &EngineStatus) -> Glyph {
    if status.paused {
        Glyph::Paused
    } else if status.secure_input {
        Glyph::SecureInput
    } else if status.tap == TapMode::Off || !status.permissions.accessibility {
        Glyph::NeedsPermission
    } else {
        Glyph::Normal
    }
}

/// Control, Option, Shift, and Command together. Same mark the settings UI draws.
const HYPER: &str = "✦";

fn modifier_bit(key: &str) -> u8 {
    match key.to_ascii_lowercase().as_str() {
        "control" | "ctrl" => 0b0001,
        "alt" | "option" => 0b0010,
        "shift" => 0b0100,
        "command" | "cmd" | "super" | "meta" | "cmdorctrl" | "commandorcontrol" => 0b1000,
        _ => 0,
    }
}

fn key_glyph(key: &str) -> String {
    match key.to_ascii_lowercase().as_str() {
        "control" | "ctrl" => "⌃".to_string(),
        "alt" | "option" => "⌥".to_string(),
        "shift" => "⇧".to_string(),
        "command" | "cmd" | "super" | "meta" | "cmdorctrl" | "commandorcontrol" => "⌘".to_string(),
        other => other.trim_start_matches("key").to_uppercase(),
    }
}

/// Menu-bar hint. A Hyper chord is one ✦ plus the key; anything short of all four modifiers stays as it was.
fn hotkey_label(accel: &str) -> String {
    let parts: Vec<&str> = accel.split('+').filter(|part| !part.is_empty()).collect();
    let mask = parts.iter().fold(0u8, |mask, part| mask | modifier_bit(part));
    let hyper = mask == 0b1111;
    let mut out = String::new();
    let mut wrote_hyper = false;
    for part in parts {
        if hyper && modifier_bit(part) != 0 {
            if !wrote_hyper {
                out.push_str(HYPER);
                wrote_hyper = true;
            }
            continue;
        }
        out.push_str(&key_glyph(part));
    }
    out
}

pub fn summary(status: &EngineStatus) -> String {
    if status.paused {
        "Paused".into()
    } else if status.secure_input {
        match &status.secure_input_owner {
            Some(app) => format!("Blocked — Secure Input in {app}"),
            None => "Blocked — Secure Input is on".into(),
        }
    } else if status.tap == TapMode::Off {
        "Needs permission to work".into()
    } else {
        "Expanding".into()
    }
}

#[cfg(target_os = "macos")]
fn create_app_menu(app: &AppHandle) -> tauri::Result<()> {
    use tauri::menu::{AboutMetadata, Submenu};

    let name = app.config().product_name.as_deref().unwrap_or("Kudzu");
    let app_menu = Submenu::with_items(
        app,
        name,
        true,
        &[
            &PredefinedMenuItem::about(app, None, Some(AboutMetadata {
                name: Some(name.into()),
                version: Some(app.package_info().version.to_string()),
                copyright: app.config().bundle.copyright.clone(),
                ..Default::default()
            }))?,
            &PredefinedMenuItem::separator(app)?,
            &PredefinedMenuItem::services(app, None)?,
            &PredefinedMenuItem::separator(app)?,
            &PredefinedMenuItem::hide(app, None)?,
            &PredefinedMenuItem::hide_others(app, None)?,
            &PredefinedMenuItem::separator(app)?,
            &MenuItem::with_id(app, "close-windows", "Close Windows", true, Some("CmdOrCtrl+Q"))?,
            &MenuItem::with_id(app, "quit", format!("Quit {name}"), true, None::<&str>)?,
        ],
    )?;
    // Replace the native Quit shortcut, retaining Tauri's standard editing and window menus.
    let menu = Menu::default(app)?;
    menu.remove_at(0)?;
    menu.prepend(&app_menu)?;
    app.set_menu(menu)?;
    Ok(())
}

pub fn create(app: &AppHandle) -> tauri::Result<()> {
    #[cfg(target_os = "macos")]
    create_app_menu(app)?;

    let dev = crate::is_dev(app);
    let (paused, hotkey, clip_hotkey, clip_on) = {
        let c = core(app);
        let s = c.store.lock();
        (s.settings.paused, s.settings.palette_hotkey.clone(), s.settings.clipboard_hotkey.clone(), s.settings.clipboard_enabled)
    };
    let status = MenuItem::with_id(app, "status", "Starting…", false, None::<&str>)?;
    let pause = MenuItem::with_id(app, "pause", if paused { "Resume Expanding" } else { "Pause Expanding" }, true, Some("CmdOrCtrl+Shift+P"))?;
    let search = MenuItem::with_id(app, "search", format!("Quick Search      {}", hotkey_label(&hotkey)), true, None::<&str>)?;
    let clipboard = MenuItem::with_id(app, "clipboard", format!("Clipboard History      {}", hotkey_label(&clip_hotkey)), clip_on, None::<&str>)?;
    let from_sel = MenuItem::with_id(app, "from-selection", "New Snippet from Selection", true, None::<&str>)?;
    let open = MenuItem::with_id(app, "open", if dev { "Open Kudzu Dev…" } else { "Open Kudzu…" }, true, Some("CmdOrCtrl+O"))?;
    let settings = MenuItem::with_id(app, "settings", "Settings…", true, Some("CmdOrCtrl+,"))?;
    let updates = MenuItem::with_id(app, "updates", "Check for Updates…", true, None::<&str>)?;
    let quit = MenuItem::with_id(app, "quit", if dev { "Quit Kudzu Dev" } else { "Quit Kudzu" }, true, None::<&str>)?;
    let menu = Menu::with_items(
        app,
        &[
            &status,
            &PredefinedMenuItem::separator(app)?,
            &search,
            &clipboard,
            &from_sel,
            &pause,
            &PredefinedMenuItem::separator(app)?,
            &open,
            &settings,
            &updates,
            &PredefinedMenuItem::separator(app)?,
            &quit,
        ],
    )?;
    app.manage(parking_lot::Mutex::new(Items { status, pause, search, clipboard, updates }));

    let mut tray = TrayIconBuilder::with_id(TRAY_ID)
        .icon(icon(if paused { Glyph::Paused } else { Glyph::Normal }))
        .icon_as_template(true)
        .tooltip(if dev { "Kudzu Dev" } else { "Kudzu" })
        .menu(&menu)
        .show_menu_on_left_click(true)
        .on_menu_event(|app, event| match event.id.as_ref() {
            "pause" => {
                let core = core(app);
                let paused = {
                    let mut s = core.store.lock();
                    s.settings.paused = !s.settings.paused;
                    s.settings.paused
                };
                core.settings_changed();
                if let Some(engine) = core.engine() {
                    engine.set_paused(paused);
                    update(app, &engine.status());
                }
            }
            "search" => windows::toggle_palette(app),
            "clipboard" => windows::toggle_clipboard(app),
            "from-selection" => {
                let app = app.clone();
                std::thread::spawn(move || {
                    let text = kudzu_engine::system::copy_selection().unwrap_or_default();
                    let a = app.clone();
                    let _ = app.run_on_main_thread(move || {
                        windows::show_main(&a);
                        let _ = a.emit(EV_NEW_SNIPPET, serde_json::json!({ "content": text }));
                    });
                });
            }
            "open" => windows::show_main(app),
            "close-windows" => windows::hide_all(app),
            "settings" => {
                windows::show_main(app);
                let _ = app.emit(EV_NAVIGATE, serde_json::json!({ "view": { "kind": "settings" } }));
            }
            "updates" => match crate::updater::state(app) {
                // Downloaded and verified: this item reads "Restart to Update to x.y.z".
                UpdateState::Ready { .. } => {
                    tauri::async_runtime::spawn(crate::updater::restart_to_update(app.clone()));
                }
                state => {
                    windows::show_main(app);
                    let _ = app.emit(EV_NAVIGATE, serde_json::json!({ "view": { "kind": "settings", "section": "about" } }));
                    if !matches!(state, UpdateState::Downloading { .. } | UpdateState::Checking) {
                        tauri::async_runtime::spawn(crate::updater::check(app.clone(), false));
                    }
                }
            },
            "quit" => {
                if let Some(engine) = core(app).engine() {
                    engine.stop();
                }
                app.exit(0);
            }
            _ => {}
        });
    if dev {
        tray = tray.title("Dev");
    }
    tray.build(app)?;
    Ok(())
}

/// Reflects engine status in the icon and menu. Must run on the main thread.
pub fn update(app: &AppHandle, status: &EngineStatus) {
    let glyph = glyph_for(status);
    GLYPH.store(glyph as u8, Ordering::Relaxed);
    if let Some(tray) = app.tray_by_id(TRAY_ID) {
        let _ = tray.set_icon(Some(icon(glyph)));
        let _ = tray.set_icon_as_template(true);
        let _ = tray.set_tooltip(Some(format!("Kudzu — {}", summary(status))));
    }
    if let Some(items) = app.try_state::<parking_lot::Mutex<Items>>() {
        let items = items.lock();
        let _ = items.status.set_text(summary(status));
        let _ = items.pause.set_text(if status.paused { "Resume Expanding" } else { "Pause Expanding" });
    }
}

/// Updates the hotkey hint next to "Quick Search".
pub fn set_hotkey_hint(app: &AppHandle, accel: &str) {
    if let Some(items) = app.try_state::<parking_lot::Mutex<Items>>() {
        let _ = items.lock().search.set_text(format!("Quick Search      {}", hotkey_label(accel)));
    }
}

/// Updates the hotkey hint next to "Clipboard History".
pub fn set_clipboard_hint(app: &AppHandle, accel: &str) {
    if let Some(items) = app.try_state::<parking_lot::Mutex<Items>>() {
        let _ = items.lock().clipboard.set_text(format!("Clipboard History      {}", hotkey_label(accel)));
    }
}

/// Greys out "Clipboard History" while recording is off.
pub fn set_clipboard_enabled(app: &AppHandle, enabled: bool) {
    if let Some(items) = app.try_state::<parking_lot::Mutex<Items>>() {
        let _ = items.lock().clipboard.set_enabled(enabled);
    }
}

/// Mirrors the update state in the menu ("Update to 0.3.0…").
pub fn set_update(app: &AppHandle, state: &UpdateState) {
    let label = match state {
        UpdateState::Ready { version, .. } => format!("Restart to Update to {version}"),
        UpdateState::Downloading { version, .. } => format!("Downloading {version}…"),
        UpdateState::Restarting { .. } => "Restarting…".into(),
        UpdateState::Checking => "Checking for Updates…".into(),
        _ => "Check for Updates…".into(),
    };
    if let Some(items) = app.try_state::<parking_lot::Mutex<Items>>() {
        let _ = items.lock().updates.set_text(label);
    }
    // A dot on the menu-bar glyph while an update is waiting.
    let ready = matches!(state, UpdateState::Ready { .. });
    UPDATE_DOT.store(ready, Ordering::Relaxed);
    refresh_icon(app);
}

#[cfg(test)]
mod tests {
    use super::hotkey_label;

    #[test]
    fn partial_modifiers_keep_their_glyphs() {
        assert_eq!(hotkey_label("Control+Alt+Space"), "⌃⌥SPACE");
        assert_eq!(hotkey_label("Control+Alt+V"), "⌃⌥V");
        assert_eq!(hotkey_label("Control+Alt+Shift+Space"), "⌃⌥⇧SPACE");
        assert_eq!(hotkey_label("Control+Alt+Shift+V"), "⌃⌥⇧V");
        assert_eq!(hotkey_label("Command+Shift+P"), "⌘⇧P");
        assert_eq!(hotkey_label("Control+Option+Command+K"), "⌃⌥⌘K");
        assert_eq!(hotkey_label("Alt+V"), "⌥V");
    }

    #[test]
    fn four_modifiers_collapse_to_hyper() {
        assert_eq!(hotkey_label("Control+Alt+Shift+Command+K"), "✦K");
        assert_eq!(hotkey_label("Command+Option+Shift+Ctrl+Space"), "✦SPACE");
        assert_eq!(hotkey_label("shift+super+alt+control+F5"), "✦F5");
        assert_eq!(hotkey_label("Meta+Alt+Shift+Control+1"), "✦1");
        assert_eq!(hotkey_label("CommandOrControl+Control+Alt+Shift+Semicolon"), "✦SEMICOLON");
    }
}

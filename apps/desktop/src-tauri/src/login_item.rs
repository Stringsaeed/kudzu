//! Open at login.
//!
//! macOS 13 and later (Kudzu requires 14) launches an app at login only when that app's
//! bundle is registered with `SMAppService`. The autostart plugin does not do that. It writes
//! `~/Library/LaunchAgents/kudzu-desktop.plist` whose program is `current_exe()`: the Mach-O
//! inside whichever copy is running, a `target/debug` binary, or an App Translocation path
//! that disappears on the next login. The plist name is the Cargo package name, so Kudzu and
//! Kudzu Dev overwrite the same file. `enable()` never asks launchd to load it, and the
//! setting switch stores a boolean instead of reading the registration back.
//!
//! `SMAppService.mainApp` registers the running app bundle. For the installed app that is
//! `Kudzu.app`, and macOS relaunches that bundle at login. Dev (`sh.saeed.kudzu.dev`) is a
//! different bundle, so its login item stays separate.

use std::path::{Path, PathBuf};

use tauri::AppHandle;

/// Label the autostart plugin writes. It is the Cargo package name, shared by both app variants.
pub const LEGACY_LAUNCH_AGENT_LABEL: &str = "kudzu-desktop";

/// What `SMAppService.mainApp.status` reported.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum ServiceStatus {
    NotRegistered,
    Enabled,
    RequiresApproval,
    NotFound,
}

/// Switch state derived from a service status.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct LoginItemState {
    /// A login item exists (it may still be waiting for approval).
    pub launch_at_login: bool,
    /// macOS will not launch the app until the user allows it in Login Items.
    pub needs_approval: bool,
}

impl LoginItemState {
    pub fn from_status(status: ServiceStatus) -> Self {
        match status {
            ServiceStatus::Enabled => Self {
                launch_at_login: true,
                needs_approval: false,
            },
            // Registered, but the user still has to allow it — including when they
            // turned the item off in System Settings. That is the same status value.
            ServiceStatus::RequiresApproval => Self {
                launch_at_login: true,
                needs_approval: true,
            },
            ServiceStatus::NotRegistered | ServiceStatus::NotFound => Self {
                launch_at_login: false,
                needs_approval: false,
            },
        }
    }
}

/// Why this process must not be registered. `SMAppService` records the running bundle.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum BundleBlock {
    /// Quarantine translocation, or a disk image. The path is gone after logout.
    UnstableLocation,
    /// A raw executable (`tauri dev`, `target/debug/kudzu-desktop`), not a `.app`.
    NotAnAppBundle,
}

impl BundleBlock {
    pub fn message(self) -> &'static str {
        match self {
            Self::UnstableLocation => "Kudzu is running from a temporary copy. Move Kudzu.app into the Applications folder, open that copy, and turn this on again.",
            Self::NotAnAppBundle => "Open at login registers the Kudzu app. Open Kudzu.app from the Applications folder and try again.",
        }
    }
}

/// `None` when `exe` is a stable `.app` bundle macOS can relaunch.
pub fn bundle_block(exe: &Path) -> Option<BundleBlock> {
    let text = exe.to_string_lossy();
    if text.contains("/AppTranslocation/") || text.starts_with("/Volumes/") {
        return Some(BundleBlock::UnstableLocation);
    }
    let in_bundle = exe
        .ancestors()
        .any(|path| path.extension().is_some_and(|ext| ext == "app"));
    if in_bundle {
        None
    } else {
        Some(BundleBlock::NotAnAppBundle)
    }
}

pub fn legacy_plist(home: &Path) -> PathBuf {
    home.join("Library/LaunchAgents")
        .join(format!("{LEGACY_LAUNCH_AGENT_LABEL}.plist"))
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum StartupAction {
    None,
    /// The switch was on, but macOS has no login item for this bundle. Register it.
    Register,
}

pub fn startup_action(saved_on: bool, status: ServiceStatus, can_register: bool) -> StartupAction {
    if saved_on && can_register && !LoginItemState::from_status(status).launch_at_login {
        StartupAction::Register
    } else {
        StartupAction::None
    }
}

/// How this process was opened, as far as the launch Apple Event says.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum OpenEvent {
    /// No open event. `SMAppService` login launches look like this.
    None,
    /// Finder, Dock, Spotlight, or `open`.
    User,
    /// A legacy login item set the `keyAELaunchedAsLogInItem` flag.
    LoginItem,
}

/// Stay in the menu bar instead of opening the window.
pub fn start_quietly(explicit_hidden: bool, event: OpenEvent, login_will_launch: bool) -> bool {
    if explicit_hidden {
        return true;
    }
    match event {
        OpenEvent::LoginItem => true,
        OpenEvent::User => false,
        // A login launch has no Apple Event and no `--hidden`. A dev or terminal
        // launch also has no event, so only treat that as quiet when this bundle
        // is actually registered to launch.
        OpenEvent::None => login_will_launch,
    }
}

/// The open event for this process. Non-macOS launches count as a user open.
pub fn current_open_event() -> OpenEvent {
    #[cfg(target_os = "macos")]
    {
        macos::open_event()
    }
    #[cfg(not(target_os = "macos"))]
    {
        OpenEvent::User
    }
}

/// Register or remove the login item. On failure the caller keeps the previous setting.
pub fn apply(app: &AppHandle, enable: bool) -> Result<LoginItemState, String> {
    #[cfg(target_os = "macos")]
    {
        let _ = app;
        macos::apply(enable)
    }
    #[cfg(not(target_os = "macos"))]
    {
        other::apply(app, enable)
    }
}

/// Drop the legacy agent, re-register when the saved switch is on but macOS has
/// nothing, then write the real status back. Returns whether `settings` changed.
pub fn sync(settings: &mut crate::settings::Settings) -> bool {
    #[cfg(target_os = "macos")]
    {
        macos::sync(settings)
    }
    #[cfg(not(target_os = "macos"))]
    {
        let _ = settings;
        false
    }
}

#[cfg(target_os = "macos")]
mod macos {
    use std::path::Path;

    use objc2_foundation::NSError;
    use objc2_service_management::{
        kSMErrorAlreadyRegistered, kSMErrorInvalidSignature, kSMErrorJobNotFound,
        kSMErrorLaunchDeniedByUser, kSMErrorToolNotValid, SMAppService, SMAppServiceStatus,
    };

    use super::{
        bundle_block, legacy_plist, startup_action, BundleBlock, LoginItemState, OpenEvent,
        ServiceStatus, StartupAction,
    };

    pub fn apply(enable: bool) -> Result<LoginItemState, String> {
        remove_legacy_launch_agent();
        if enable {
            if let Some(block) = running_bundle_block() {
                return Err(block.message().to_string());
            }
            register()?;
        } else {
            unregister()?;
        }
        let state = LoginItemState::from_status(read_status());
        if enable && !state.launch_at_login {
            return Err("macOS didn't register Kudzu as a login item.".into());
        }
        if !enable && state.launch_at_login {
            return Err("macOS didn't remove the login item.".into());
        }
        Ok(state)
    }

    pub fn sync(settings: &mut crate::settings::Settings) -> bool {
        remove_legacy_launch_agent();
        let saved_on = settings.launch_at_login;
        let saved_approval = settings.launch_at_login_needs_approval;
        let block = running_bundle_block();
        let before = read_status();
        let after = if startup_action(saved_on, before, block.is_none()) == StartupAction::Register
        {
            match register() {
                Ok(()) => {
                    log::info!("registered Kudzu as a login item");
                    read_status()
                }
                Err(message) => {
                    log::warn!("open at login: {message}");
                    before
                }
            }
        } else if saved_on && !LoginItemState::from_status(before).launch_at_login {
            let why = block
                .map(BundleBlock::message)
                .unwrap_or("macOS has no login item for this copy of Kudzu.");
            log::warn!("open at login stays off: {why}");
            before
        } else {
            before
        };
        let state = LoginItemState::from_status(after);
        settings.launch_at_login = state.launch_at_login;
        settings.launch_at_login_needs_approval = state.needs_approval;
        settings.launch_at_login != saved_on
            || settings.launch_at_login_needs_approval != saved_approval
    }

    pub fn open_event() -> OpenEvent {
        // Four-character codes from the Apple Event registry.
        const OPEN_APPLICATION: u32 = 0x6f61_7070; // 'oapp'
        const PROP_DATA: u32 = 0x7072_6474; // 'prdt'
        const LAUNCHED_AS_LOGIN_ITEM: u32 = 0x6c67_6974; // 'lgit'
        unsafe {
            let Some(class) = objc2::runtime::AnyClass::get(c"NSAppleEventManager") else {
                return OpenEvent::None;
            };
            // SAFETY: AppKit is loaded in the Tauri process. These are the shared manager's
            // getters; the returned objects are autoreleased and only used in this call.
            let manager: *mut objc2::runtime::AnyObject =
                objc2::msg_send![class, sharedAppleEventManager];
            if manager.is_null() {
                return OpenEvent::None;
            }
            let event: *mut objc2::runtime::AnyObject =
                objc2::msg_send![manager, currentAppleEvent];
            if event.is_null() {
                return OpenEvent::None;
            }
            let event_id: u32 = objc2::msg_send![event, eventID];
            if event_id != OPEN_APPLICATION {
                return OpenEvent::User;
            }
            let prop: *mut objc2::runtime::AnyObject =
                objc2::msg_send![event, paramDescriptorForKeyword: PROP_DATA];
            if prop.is_null() {
                return OpenEvent::User;
            }
            let code: u32 = objc2::msg_send![prop, enumCodeValue];
            if code == LAUNCHED_AS_LOGIN_ITEM {
                OpenEvent::LoginItem
            } else {
                OpenEvent::User
            }
        }
    }

    fn running_bundle_block() -> Option<BundleBlock> {
        match std::env::current_exe() {
            Ok(exe) => bundle_block(&exe),
            Err(_) => Some(BundleBlock::NotAnAppBundle),
        }
    }

    fn read_status() -> ServiceStatus {
        let status = unsafe { SMAppService::mainAppService().status() };
        if status == SMAppServiceStatus::Enabled {
            ServiceStatus::Enabled
        } else if status == SMAppServiceStatus::RequiresApproval {
            ServiceStatus::RequiresApproval
        } else if status == SMAppServiceStatus::NotFound {
            ServiceStatus::NotFound
        } else {
            ServiceStatus::NotRegistered
        }
    }

    fn register() -> Result<(), String> {
        match unsafe { SMAppService::mainAppService().registerAndReturnError() } {
            Ok(()) => Ok(()),
            Err(error) => {
                let code = error.code();
                // Already registered is the state we wanted. Denial means the item exists
                // and System Settings is holding it (status comes back as RequiresApproval).
                if code == kSMErrorAlreadyRegistered as isize
                    || code == kSMErrorLaunchDeniedByUser as isize
                {
                    Ok(())
                } else {
                    Err(explain(&error))
                }
            }
        }
    }

    fn unregister() -> Result<(), String> {
        match unsafe { SMAppService::mainAppService().unregisterAndReturnError() } {
            Ok(()) => Ok(()),
            Err(error) => {
                if error.code() == kSMErrorJobNotFound as isize {
                    Ok(())
                } else {
                    Err(explain(&error))
                }
            }
        }
    }

    fn explain(error: &NSError) -> String {
        let code = error.code();
        let detail = error.localizedDescription().to_string();
        log::warn!("SMAppService error {code}: {detail}");
        if code == kSMErrorInvalidSignature as isize || code == kSMErrorToolNotValid as isize {
            "macOS only adds a signed Kudzu.app to Login Items. Open the copy in your Applications folder and try again.".into()
        } else {
            "macOS didn't update the login item.".into()
        }
    }

    /// The plugin's plist points at a path that will not launch the installed app.
    /// Deleting it is enough: `launchctl bootout` would SIGTERM us when that agent
    /// is what started this process. The job has no KeepAlive, so it will not fire again,
    /// and the next login will not find the file.
    fn remove_legacy_launch_agent() {
        let Some(home) = std::env::var_os("HOME") else {
            return;
        };
        let plist = legacy_plist(Path::new(&home));
        if !plist.is_file() {
            return;
        }
        match std::fs::remove_file(&plist) {
            Ok(()) => log::info!("removed the old login agent {}", plist.display()),
            Err(e) => log::warn!(
                "couldn't remove the old login agent {}: {e}",
                plist.display()
            ),
        }
    }
}

#[cfg(not(target_os = "macos"))]
mod other {
    use super::LoginItemState;
    use tauri::AppHandle;

    pub fn apply(app: &AppHandle, enable: bool) -> Result<LoginItemState, String> {
        use tauri_plugin_autostart::ManagerExt;
        let result = if enable {
            app.autolaunch().enable()
        } else {
            app.autolaunch().disable()
        };
        result.map_err(|e| e.to_string())?;
        Ok(LoginItemState {
            launch_at_login: enable,
            needs_approval: false,
        })
    }
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::*;

    #[test]
    fn installed_bundle_can_register() {
        let exe = Path::new("/Applications/Kudzu.app/Contents/MacOS/kudzu-desktop");
        assert_eq!(bundle_block(exe), None);
        let home = Path::new("/Users/me/Applications/Kudzu.app/Contents/MacOS/kudzu-desktop");
        assert_eq!(bundle_block(home), None);
    }

    #[test]
    fn translocated_and_dev_binaries_cannot_register() {
        let translocated = Path::new("/private/var/folders/ab/xyz/X/AppTranslocation/ABCD/d/Kudzu.app/Contents/MacOS/kudzu-desktop");
        assert_eq!(
            bundle_block(translocated),
            Some(BundleBlock::UnstableLocation)
        );
        let dmg = Path::new("/Volumes/Kudzu/Kudzu.app/Contents/MacOS/kudzu-desktop");
        assert_eq!(bundle_block(dmg), Some(BundleBlock::UnstableLocation));
        let dev = Path::new("/Users/me/kudzu/apps/desktop/src-tauri/target/debug/kudzu-desktop");
        assert_eq!(bundle_block(dev), Some(BundleBlock::NotAnAppBundle));
        assert!(BundleBlock::UnstableLocation
            .message()
            .contains("Applications"));
        assert!(BundleBlock::NotAnAppBundle.message().contains("Kudzu.app"));
    }

    #[test]
    fn switch_follows_the_service_status() {
        assert_eq!(
            LoginItemState::from_status(ServiceStatus::Enabled),
            LoginItemState {
                launch_at_login: true,
                needs_approval: false
            }
        );
        assert_eq!(
            LoginItemState::from_status(ServiceStatus::RequiresApproval),
            LoginItemState {
                launch_at_login: true,
                needs_approval: true
            }
        );
        assert_eq!(
            LoginItemState::from_status(ServiceStatus::NotRegistered),
            LoginItemState {
                launch_at_login: false,
                needs_approval: false
            }
        );
        assert_eq!(
            LoginItemState::from_status(ServiceStatus::NotFound),
            LoginItemState {
                launch_at_login: false,
                needs_approval: false
            }
        );
    }

    #[test]
    fn startup_registers_only_a_saved_on_switch_with_nothing_on_macos() {
        assert_eq!(
            startup_action(true, ServiceStatus::NotRegistered, true),
            StartupAction::Register
        );
        assert_eq!(
            startup_action(true, ServiceStatus::NotFound, true),
            StartupAction::Register
        );
        assert_eq!(
            startup_action(true, ServiceStatus::Enabled, true),
            StartupAction::None
        );
        assert_eq!(
            startup_action(true, ServiceStatus::RequiresApproval, true),
            StartupAction::None
        );
        // A dev binary or a translocated copy must not be registered just because the old boolean was on.
        assert_eq!(
            startup_action(true, ServiceStatus::NotRegistered, false),
            StartupAction::None
        );
        // Turned on in System Settings: reflect that, don't unregister it.
        assert_eq!(
            startup_action(false, ServiceStatus::Enabled, true),
            StartupAction::None
        );
    }

    #[test]
    fn login_launch_stays_in_the_menu_bar_and_a_click_opens_the_window() {
        assert!(start_quietly(true, OpenEvent::User, false));
        assert!(start_quietly(false, OpenEvent::LoginItem, false));
        assert!(start_quietly(false, OpenEvent::None, true));
        assert!(!start_quietly(false, OpenEvent::User, true));
        assert!(!start_quietly(false, OpenEvent::None, false));
    }

    #[test]
    fn legacy_agent_path_is_the_shared_plugin_name() {
        let path = legacy_plist(Path::new("/Users/me"));
        assert_eq!(
            path,
            Path::new("/Users/me/Library/LaunchAgents/kudzu-desktop.plist")
        );
    }
}

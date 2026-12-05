//! Snippet suggestions: a local store and, when the feature is compiled in, a worker that
//! reads keys the expansion tap forwarded.
//!
//! `suggestions.json` sits next to the library and is not part of iCloud sync, backups, or
//! the MCP server. The live keystroke buffer never reaches this file.

use std::fs;
use std::path::{Path, PathBuf};
use std::sync::mpsc::SyncSender;
#[cfg(feature = "snippet-suggestions")]
use std::sync::mpsc::{Receiver, RecvTimeoutError};
#[cfg(feature = "snippet-suggestions")]
use std::thread;
#[cfg(feature = "snippet-suggestions")]
use std::time::Duration;
use std::time::{SystemTime, UNIX_EPOCH};

#[cfg(feature = "snippet-suggestions")]
use kudzu_core::suggestions::ObserveContext;
use kudzu_core::suggestions::{self, PhraseObserver, Suggestion};
use kudzu_core::SnippetRecord;
use kudzu_engine::suggestions::ObservedTyping;
use kudzu_engine::SNIPPET_SUGGESTIONS;
use parking_lot::Mutex;
use serde::Serialize;
#[cfg(feature = "snippet-suggestions")]
use tauri::AppHandle;
use tauri::{Emitter, State};
use uuid::Uuid;

#[cfg(feature = "snippet-suggestions")]
use crate::state::core;
use crate::state::AppCore;
use crate::store::write_atomic;

pub const EV_SUGGESTIONS: &str = "kudzu://suggestions";

type Core<'a> = State<'a, std::sync::Arc<AppCore>>;

/// One saved phrase plus a trigger the user can edit.
#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct PhraseSuggestion {
    pub id: Uuid,
    pub text: String,
    pub count: u32,
    pub trigger: String,
}

/// What Settings and the suggestion card show.
#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct SuggestionState {
    pub enabled: bool,
    pub phrases: Vec<PhraseSuggestion>,
    pub count_entries: u32,
    pub suppressed: u32,
}

/// Returned when the user accepts a suggestion.
#[derive(Debug, Clone, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct AcceptedSuggestion {
    pub text: String,
    pub trigger: String,
    pub state: SuggestionState,
}

struct Inner {
    observer: PhraseObserver,
    dirty: bool,
}

/// The on-disk suggestion store. The feed sender is set only when the feature is compiled in.
pub struct Suggestions {
    inner: Mutex<Inner>,
    path: PathBuf,
    feed: Mutex<Option<SyncSender<ObservedTyping>>>,
}

impl Suggestions {
    /// Loads `path`, or starts empty. A file that does not decode is moved aside.
    pub fn load(path: PathBuf) -> Self {
        let (observer, dirty) = load_observer(&path);
        let service = Self {
            inner: Mutex::new(Inner { observer, dirty }),
            path,
            feed: Mutex::new(None),
        };
        if dirty {
            service.save();
        }
        service
    }

    pub fn set_enabled(&self, enabled: bool) {
        self.inner.lock().observer.set_enabled(enabled);
    }

    pub fn feed_sender(&self) -> Option<SyncSender<ObservedTyping>> {
        self.feed.lock().clone()
    }

    /// Returns whether a saved phrase was removed because it is now a snippet.
    pub fn note_snippets(&self, snippets: &[SnippetRecord]) -> bool {
        let mut inner = self.inner.lock();
        let changed = inner
            .observer
            .set_known_phrases(snippets.iter().map(|s| s.content.as_str()));
        if changed {
            inner.dirty = true;
        }
        changed
    }

    #[cfg(feature = "snippet-suggestions")]
    pub fn apply(&self, msg: ObservedTyping) -> bool {
        let mut inner = self.inner.lock();
        let now_ms = now_ms();
        let outcome = match msg {
            ObservedTyping::Gap => {
                inner.observer.break_context();
                return false;
            }
            ObservedTyping::Key {
                input,
                secure,
                excluded,
            } => inner.observer.observe(
                &input,
                ObserveContext {
                    secure,
                    excluded,
                    now_ms,
                },
            ),
        };
        if outcome.stored_changed {
            inner.dirty = true;
        }
        outcome.phrases_changed
    }

    #[cfg(feature = "snippet-suggestions")]
    pub fn prune_now(&self) -> bool {
        let mut inner = self.inner.lock();
        let outcome = inner.observer.prune_at(now_ms());
        if outcome.stored_changed {
            inner.dirty = true;
        }
        outcome.phrases_changed
    }

    pub fn dismiss(&self, id: Uuid) -> bool {
        let mut inner = self.inner.lock();
        let changed = inner.observer.dismiss(id);
        if changed {
            inner.dirty = true;
        }
        changed
    }

    pub fn never(&self, id: Uuid) -> bool {
        let mut inner = self.inner.lock();
        let changed = inner.observer.never(id);
        if changed {
            inner.dirty = true;
        }
        changed
    }

    pub fn accept(&self, id: Uuid) -> Option<Suggestion> {
        let mut inner = self.inner.lock();
        let phrase = inner.observer.accept(id)?;
        inner.dirty = true;
        Some(phrase)
    }

    pub fn wipe(&self) {
        {
            let mut inner = self.inner.lock();
            inner.observer.wipe();
            inner.dirty = false;
        }
        if self.path.exists() {
            if let Err(error) = fs::remove_file(&self.path) {
                log::error!("erasing suggestions failed: {error}");
            }
        }
    }

    pub fn stats(&self) -> kudzu_core::suggestions::SuggestionStats {
        self.inner.lock().observer.stats()
    }

    pub fn save(&self) {
        let snapshot = {
            let mut inner = self.inner.lock();
            if !inner.dirty {
                return;
            }
            inner.dirty = false;
            inner.observer.snapshot()
        };
        match serde_json::to_vec_pretty(&snapshot) {
            Ok(bytes) => {
                if let Err(error) = write_atomic(&self.path, &bytes) {
                    log::error!("saving suggestions failed: {error}");
                    self.inner.lock().dirty = true;
                }
            }
            Err(error) => {
                log::error!("encoding suggestions failed: {error}");
                self.inner.lock().dirty = true;
            }
        }
    }
}

fn load_observer(path: &Path) -> (PhraseObserver, bool) {
    let text = match fs::read_to_string(path) {
        Ok(text) => text,
        Err(_) => return (PhraseObserver::new(), false),
    };
    let snapshot: suggestions::Snapshot = match serde_json::from_str(&text) {
        Ok(snapshot) => snapshot,
        Err(error) => {
            log::error!("suggestions.json unreadable ({error}); keeping a copy and starting fresh");
            move_aside(path);
            return (PhraseObserver::new(), false);
        }
    };
    let mut observer = PhraseObserver::new();
    match observer.restore(&snapshot) {
        Ok(dropped) => (observer, dropped),
        Err(suggestions::UnknownSnapshot) => {
            log::error!(
                "suggestions.json has version {}; keeping a copy and starting fresh",
                snapshot.version
            );
            move_aside(path);
            (PhraseObserver::new(), false)
        }
    }
}

fn move_aside(path: &Path) {
    let stamp = now_ms() / 1000;
    let dest = path.with_file_name(format!("suggestions-corrupt-{stamp}.json"));
    let _ = fs::rename(path, dest);
}

fn now_ms() -> u64 {
    SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| u64::try_from(d.as_millis()).unwrap_or(u64::MAX))
        .unwrap_or(0)
}

/// Starts the worker when this build includes snippet suggestions. Otherwise it does nothing,
/// and the expansion tap is not asked to forward keys.
pub fn start(core: &AppCore) {
    #[cfg(feature = "snippet-suggestions")]
    start_feed(core);
    #[cfg(not(feature = "snippet-suggestions"))]
    let _ = core;
}

#[cfg(feature = "snippet-suggestions")]
fn start_feed(core: &AppCore) {
    let (sender, receiver) = std::sync::mpsc::sync_channel(64);
    *core.suggestions.feed.lock() = Some(sender);
    let snippets = core.store.lock().library.snippets.clone();
    core.suggestions.note_snippets(&snippets);
    core.suggestions.save();
    sync_engine(core);
    let app = core.app.clone();
    let spawned = thread::Builder::new()
        .name("kudzu-suggestions".into())
        .spawn(move || worker(app, receiver));
    if let Err(error) = spawned {
        log::error!("suggestion worker failed to start: {error}");
    }
}

#[cfg(feature = "snippet-suggestions")]
fn worker(app: AppHandle, receiver: Receiver<ObservedTyping>) {
    loop {
        match receiver.recv_timeout(Duration::from_secs(2)) {
            Ok(msg) => {
                let core = core(&app);
                let changed = core.suggestions.apply(msg);
                if changed {
                    let _ = publish(&core);
                    core.suggestions.save();
                }
            }
            Err(RecvTimeoutError::Timeout) => {
                let core = core(&app);
                if core.suggestions.prune_now() {
                    let _ = publish(&core);
                }
                core.suggestions.save();
            }
            Err(RecvTimeoutError::Disconnected) => {
                core(&app).suggestions.save();
                break;
            }
        }
    }
}

/// Pushes the current switch and exclusion list into the engine. Safe when the feature is off:
/// the engine method does nothing and suggestions stay disabled.
pub fn sync_engine(core: &AppCore) {
    let (enabled, extra) = {
        let settings = &core.store.lock().settings;
        (
            settings.snippet_suggestions && SNIPPET_SUGGESTIONS,
            settings.clipboard_ignored_apps.clone(),
        )
    };
    core.suggestions.set_enabled(enabled);
    if let Some(engine) = core.engine() {
        engine.set_suggestion_feed(enabled, extra, core.suggestions.feed_sender());
    }
}

/// Saves if a count or phrase changed and the debounce has not flushed it yet.
pub fn flush(core: &AppCore) {
    core.suggestions.save();
}

fn context_of(core: &AppCore) -> (String, Vec<String>, bool) {
    let store = core.store.lock();
    let taken = store
        .library
        .snippets
        .iter()
        .flat_map(|snippet| snippet.triggers.clone())
        .collect();
    (
        store.settings.default_trigger_prefix.clone(),
        taken,
        store.settings.snippet_suggestions && SNIPPET_SUGGESTIONS,
    )
}

pub fn view_state(core: &AppCore) -> SuggestionState {
    let (prefix, taken, enabled) = context_of(core);
    let stats = core.suggestions.stats();
    SuggestionState {
        enabled,
        phrases: stats
            .phrases
            .into_iter()
            .map(|phrase| PhraseSuggestion {
                trigger: suggestions::propose_trigger(&phrase.text, &prefix, &taken),
                id: phrase.id,
                text: phrase.text,
                count: phrase.count,
            })
            .collect(),
        count_entries: u32::try_from(stats.count_entries).unwrap_or(u32::MAX),
        suppressed: u32::try_from(stats.suppressed).unwrap_or(u32::MAX),
    }
}

fn publish(core: &AppCore) -> SuggestionState {
    let state = view_state(core);
    let _ = core.app.emit(EV_SUGGESTIONS, &state);
    state
}

fn changed(core: &AppCore, did: bool) -> SuggestionState {
    if did {
        core.suggestions.save();
    }
    publish(core)
}

#[tauri::command]
pub fn suggestion_state(core: Core) -> SuggestionState {
    view_state(&core)
}

#[tauri::command]
pub fn suggestion_dismiss(core: Core, id: Uuid) -> SuggestionState {
    let did = core.suggestions.dismiss(id);
    changed(&core, did)
}

#[tauri::command]
pub fn suggestion_never(core: Core, id: Uuid) -> SuggestionState {
    let did = core.suggestions.never(id);
    changed(&core, did)
}

#[tauri::command]
pub fn suggestion_accept(core: Core, id: Uuid) -> Result<AcceptedSuggestion, String> {
    let (prefix, taken, _) = context_of(&core);
    let Some(phrase) = core.suggestions.accept(id) else {
        return Err("That suggestion is no longer available.".into());
    };
    let trigger = suggestions::propose_trigger(&phrase.text, &prefix, &taken);
    core.suggestions.save();
    Ok(AcceptedSuggestion {
        text: phrase.text,
        trigger,
        state: publish(&core),
    })
}

#[tauri::command]
pub fn suggestion_wipe(core: Core) -> SuggestionState {
    core.suggestions.wipe();
    publish(&core)
}

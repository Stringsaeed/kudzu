//! Kudzu core: pure, platform-independent logic shared by the Tauri app and the engine.
//!
//! - [`types`]: the library contract (snippets, groups, usage, app rules).
//! - [`activity`]: the in-memory log of expansion attempts and the explanation of each outcome.
//! - [`template`]: template parser, serializer, renderer and static analysis.
//! - [`matching`]: keystroke buffer, trigger index, case propagation, undo, conflicts.
//! - [`interchange`]: Kudzu JSON, Espanso import/export, backups, dedupe.
//! - [`clipboard`]: clipboard history model: classification, timings, retention, blobs.
//! - [`secrets`]: password, key and token detection, so secrets are withheld from AI agents.
//! - [`suggestions`]: on-device repeated-phrase detection for optional snippet suggestions.
//! - [`forms`]: saved form profiles and the matcher that fills a web form from one of them.
//! - [`agent`]: the MCP server that lets AI agents read and write snippets.

pub mod activity;
pub mod agent;
pub mod clipboard;
pub mod formatting;
pub mod forms;
pub mod interchange;
pub mod matching;
pub mod secrets;
pub mod suggestions;
pub mod sync;
pub mod template;
pub mod types;

pub use types::*;

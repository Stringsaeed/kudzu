//! Repeated-phrase detection for optional snippet suggestions.
//!
//! The expansion matcher never calls this. A host that has turned the feature on feeds it
//! keystrokes on a background thread. Until a phrase has been typed enough times, only a hash
//! and a count are kept. The live keystroke buffer stays in memory and is never serialized.
//!
//! Hashes are a stable bucket key so counts survive a restart. They are not a secrecy
//! boundary: a collision could merge two counts or block the wrong phrase, which is
//! acceptable at the size of this store and is cleared by wiping suggestion data.

use std::collections::{HashMap, HashSet, VecDeque};

use serde::{Deserialize, Serialize};
use unicode_normalization::UnicodeNormalization;
use unicode_segmentation::UnicodeSegmentation;
use uuid::Uuid;

use crate::matching::KeyInput;
use crate::secrets;

/// Fewest words in a phrase worth suggesting.
pub const MIN_WORDS: usize = 3;
/// Most words kept in one candidate. Longer sentences contribute their ending words.
pub const MAX_WORDS: usize = 8;
/// Shortest normalized phrase, in characters.
pub const MIN_CHARS: usize = 12;
/// Longest normalized phrase, in characters.
pub const MAX_CHARS: usize = 120;
/// Times a phrase must be typed before its text is kept.
pub const REPEAT_THRESHOLD: u32 = 3;
/// How long a count or a saved phrase is kept, in milliseconds.
pub const RETENTION_MS: u64 = 14 * 24 * 60 * 60 * 1000;
/// Cap on hash counters. Entries over the cap drop the lowest counts first.
pub const MAX_COUNTS: usize = 512;
/// Cap on phrases whose text is stored.
pub const MAX_PHRASES: usize = 8;
/// Cap on "never suggest" hashes. The oldest choice is forgotten past the cap.
pub const MAX_SUPPRESSED: usize = 256;
/// A word longer than this is treated as a token and discarded with the live buffer.
pub const MAX_WORD_CHARS: usize = 24;
/// One input event longer than this is a paste or dictation dump, not typing.
const MAX_EVENT_GRAPHEMES: usize = 8;
/// Live characters kept for secret scanning. Never written to disk.
const MAX_RAW_CHARS: usize = 180;
const SNAPSHOT_VERSION: u32 = 1;

/// Where the key was typed. The host fills this in; the observer does not ask the OS.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct ObserveContext {
    /// Secure Input is on (password field). Nothing from this key is kept.
    pub secure: bool,
    /// The front app is excluded: a password manager, the login window, or an app the user blocked.
    pub excluded: bool,
    /// Unix time in milliseconds. Callers pass it so tests can move the clock.
    pub now_ms: u64,
}

/// What changed. `phrases_changed` means the user-visible list changed.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default)]
pub struct ObserveOutcome {
    pub phrases_changed: bool,
    /// A counter or a phrase changed and should be saved.
    pub stored_changed: bool,
}

/// A phrase that crossed the repeat threshold. This is the only place raw text is retained.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Suggestion {
    pub id: Uuid,
    pub text: String,
    pub count: u32,
    pub first_seen_ms: u64,
    pub last_seen_ms: u64,
}

/// Counts and phrases currently held. Live typing is not included.
#[derive(Debug, Clone, PartialEq, Eq)]
pub struct SuggestionStats {
    pub phrases: Vec<Suggestion>,
    pub count_entries: usize,
    pub suppressed: usize,
}

/// On-disk form. Counters carry a hash and a count, not the phrase.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize, Default)]
#[serde(rename_all = "camelCase")]
pub struct Snapshot {
    #[serde(default = "snapshot_version")]
    pub version: u32,
    #[serde(default)]
    pub counts: Vec<StoredCount>,
    #[serde(default)]
    pub phrases: Vec<StoredPhrase>,
    /// Hex hashes the user asked never to suggest. No text.
    #[serde(default)]
    pub suppressed: Vec<String>,
}

fn snapshot_version() -> u32 {
    SNAPSHOT_VERSION
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StoredCount {
    pub hash: String,
    pub count: u32,
    pub last_seen_ms: u64,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "camelCase")]
pub struct StoredPhrase {
    pub id: Uuid,
    pub hash: String,
    pub text: String,
    pub count: u32,
    pub first_seen_ms: u64,
    pub last_seen_ms: u64,
}

#[derive(Debug, Clone)]
struct Word {
    original: String,
    norm: String,
}

#[derive(Debug, Clone)]
struct CountEntry {
    count: u32,
    last_seen_ms: u64,
}

#[derive(Debug, Clone)]
struct Phrase {
    id: Uuid,
    hash: u128,
    text: String,
    count: u32,
    first_seen_ms: u64,
    last_seen_ms: u64,
}

impl Phrase {
    fn to_suggestion(&self) -> Suggestion {
        Suggestion {
            id: self.id,
            text: self.text.clone(),
            count: self.count,
            first_seen_ms: self.first_seen_ms,
            last_seen_ms: self.last_seen_ms,
        }
    }
}

/// Rolling detector. Disabled until [`set_enabled`](Self::set_enabled) is called.
#[derive(Debug, Clone)]
pub struct PhraseObserver {
    enabled: bool,
    /// Recent characters for secret checks. Cleared on reset, and never saved.
    raw: String,
    current: String,
    words: VecDeque<Word>,
    counts: HashMap<u128, CountEntry>,
    phrases: Vec<Phrase>,
    suppressed: VecDeque<u128>,
    known: HashSet<u128>,
}

impl Default for PhraseObserver {
    fn default() -> Self {
        Self::new()
    }
}

/// Why [`PhraseObserver::restore`] refused a snapshot.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct UnknownSnapshot;

impl PhraseObserver {
    /// An observer that records nothing until enabled.
    pub fn new() -> Self {
        Self {
            enabled: false,
            raw: String::new(),
            current: String::new(),
            words: VecDeque::new(),
            counts: HashMap::new(),
            phrases: Vec::new(),
            suppressed: VecDeque::new(),
            known: HashSet::new(),
        }
    }

    /// When `enabled` is false, incoming keys clear the live buffer and change nothing on disk.
    pub fn set_enabled(&mut self, enabled: bool) {
        self.enabled = enabled;
        if !enabled {
            self.clear_live();
        }
    }

    pub fn enabled(&self) -> bool {
        self.enabled
    }

    /// Snippet bodies already in the library, so those phrases are not offered again.
    ///
    /// Comparison uses the same word splitting as detection. Template tags are part of the
    /// source, so a snippet that only matches after rendering is not recognized.
    pub fn set_known_phrases<I, S>(&mut self, phrases: I) -> bool
    where
        I: IntoIterator<Item = S>,
        S: AsRef<str>,
    {
        self.known.clear();
        for phrase in phrases {
            let norm = normalize_line(phrase.as_ref());
            if !norm.is_empty() {
                self.known.insert(hash_phrase(&norm));
            }
        }
        let before = self.phrases.len();
        self.phrases.retain(|p| !self.known.contains(&p.hash));
        before != self.phrases.len()
    }

    /// One key from the host. Secure and excluded contexts drop the live buffer and store nothing.
    pub fn observe(&mut self, input: &KeyInput, ctx: ObserveContext) -> ObserveOutcome {
        let pruned = self.prune(ctx.now_ms);
        if !self.enabled || ctx.secure || ctx.excluded {
            self.clear_live();
            return ObserveOutcome {
                phrases_changed: pruned.phrases,
                stored_changed: pruned.stored,
            };
        }
        let typed = match input {
            KeyInput::Reset => {
                self.clear_live();
                ObserveOutcome::default()
            }
            KeyInput::Backspace => {
                self.backspace();
                ObserveOutcome::default()
            }
            KeyInput::Character(text) => self.push_text(text, ctx.now_ms),
        };
        ObserveOutcome {
            phrases_changed: pruned.phrases || typed.phrases_changed,
            stored_changed: pruned.stored || typed.stored_changed,
        }
    }

    /// Forget the current sentence. Counts and saved phrases stay.
    pub fn break_context(&mut self) {
        self.clear_live();
    }

    /// Drop a saved phrase until it is typed again. The counter stays, so the next repeat can bring it back.
    pub fn dismiss(&mut self, id: Uuid) -> bool {
        let before = self.phrases.len();
        self.phrases.retain(|p| p.id != id);
        before != self.phrases.len()
    }

    /// Drop a saved phrase and never store that text again until a wipe.
    pub fn never(&mut self, id: Uuid) -> bool {
        let Some(pos) = self.phrases.iter().position(|p| p.id == id) else {
            return false;
        };
        let hash = self.phrases[pos].hash;
        self.phrases.remove(pos);
        self.counts.remove(&hash);
        self.suppress(hash);
        true
    }

    /// Remove a saved phrase, remember not to suggest it, and return it so the host can make a snippet.
    pub fn accept(&mut self, id: Uuid) -> Option<Suggestion> {
        let pos = self.phrases.iter().position(|p| p.id == id)?;
        let phrase = self.phrases.remove(pos);
        self.counts.remove(&phrase.hash);
        self.suppress(phrase.hash);
        Some(phrase.to_suggestion())
    }

    /// Delete every counter, saved phrase, and never-suggest choice. Known snippets stay.
    pub fn wipe(&mut self) {
        self.clear_live();
        self.counts.clear();
        self.phrases.clear();
        self.suppressed.clear();
    }

    pub fn stats(&self) -> SuggestionStats {
        let mut phrases: Vec<Phrase> = self.phrases.clone();
        phrases.sort_by(|a, b| {
            b.last_seen_ms
                .cmp(&a.last_seen_ms)
                .then(b.count.cmp(&a.count))
        });
        SuggestionStats {
            phrases: phrases.iter().map(Phrase::to_suggestion).collect(),
            count_entries: self.counts.len(),
            suppressed: self.suppressed.len(),
        }
    }

    /// Drop counters and phrases older than [`RETENTION_MS`]. Returns whether anything visible changed.
    pub fn prune_at(&mut self, now_ms: u64) -> ObserveOutcome {
        let pruned = self.prune(now_ms);
        ObserveOutcome {
            phrases_changed: pruned.phrases,
            stored_changed: pruned.stored,
        }
    }

    /// Persistable state. The live buffer is not included.
    pub fn snapshot(&self) -> Snapshot {
        let mut counts: Vec<StoredCount> = self
            .counts
            .iter()
            .map(|(hash, entry)| StoredCount {
                hash: hash_hex(*hash),
                count: entry.count,
                last_seen_ms: entry.last_seen_ms,
            })
            .collect();
        counts.sort_by(|a, b| a.hash.cmp(&b.hash));
        let mut phrases: Vec<Phrase> = self.phrases.clone();
        phrases.sort_by_key(|phrase| std::cmp::Reverse(phrase.last_seen_ms));
        Snapshot {
            version: SNAPSHOT_VERSION,
            counts,
            phrases: phrases
                .iter()
                .map(|p| StoredPhrase {
                    id: p.id,
                    hash: hash_hex(p.hash),
                    text: p.text.clone(),
                    count: p.count,
                    first_seen_ms: p.first_seen_ms,
                    last_seen_ms: p.last_seen_ms,
                })
                .collect(),
            suppressed: self.suppressed.iter().copied().map(hash_hex).collect(),
        }
    }

    /// Replace stored state from `snapshot`.
    ///
    /// `Ok(true)` means a phrase was dropped because it looked like a secret or failed the length
    /// rules. [`UnknownSnapshot`] means the version is not one this build understands, and nothing was loaded.
    pub fn restore(&mut self, snapshot: &Snapshot) -> Result<bool, UnknownSnapshot> {
        if snapshot.version != SNAPSHOT_VERSION {
            return Err(UnknownSnapshot);
        }
        self.clear_live();
        self.counts.clear();
        self.phrases.clear();
        self.suppressed.clear();
        for count in &snapshot.counts {
            let Some(hash) = parse_hash(&count.hash) else {
                continue;
            };
            if count.count == 0 {
                continue;
            }
            self.counts.insert(
                hash,
                CountEntry {
                    count: count.count,
                    last_seen_ms: count.last_seen_ms,
                },
            );
        }
        let mut dropped = false;
        for phrase in &snapshot.phrases {
            let Some(hash) = parse_hash(&phrase.hash) else {
                dropped = true;
                continue;
            };
            if phrase.text.is_empty()
                || secrets::contains_secret(&phrase.text)
                || !eligible_line(&phrase.text)
            {
                dropped = true;
                continue;
            }
            if self
                .phrases
                .iter()
                .any(|p| p.id == phrase.id || p.hash == hash)
            {
                continue;
            }
            self.counts.entry(hash).or_insert(CountEntry {
                count: phrase.count.max(1),
                last_seen_ms: phrase.last_seen_ms,
            });
            self.phrases.push(Phrase {
                id: phrase.id,
                hash,
                text: phrase.text.clone(),
                count: phrase.count.max(1),
                first_seen_ms: phrase.first_seen_ms,
                last_seen_ms: phrase.last_seen_ms,
            });
        }
        for hash in &snapshot.suppressed {
            let Some(hash) = parse_hash(hash) else {
                continue;
            };
            if !self.suppressed.contains(&hash) {
                self.suppress(hash);
            }
        }
        let known = self.known.clone();
        let suppressed: HashSet<u128> = self.suppressed.iter().copied().collect();
        self.phrases
            .retain(|p| !known.contains(&p.hash) && !suppressed.contains(&p.hash));
        self.cap_phrases();
        Ok(dropped)
    }

    fn prune(&mut self, now_ms: u64) -> Pruned {
        if now_ms < RETENTION_MS {
            return Pruned {
                phrases: false,
                stored: false,
            };
        }
        let cutoff = now_ms - RETENTION_MS;
        let before_counts = self.counts.len();
        self.counts.retain(|_, entry| entry.last_seen_ms >= cutoff);
        let before_phrases = self.phrases.len();
        self.phrases
            .retain(|p| p.last_seen_ms >= cutoff && self.counts.contains_key(&p.hash));
        Pruned {
            phrases: self.phrases.len() != before_phrases,
            stored: self.counts.len() != before_counts || self.phrases.len() != before_phrases,
        }
    }

    fn push_text(&mut self, text: &str, now_ms: u64) -> ObserveOutcome {
        let graphemes: Vec<&str> = text.graphemes(true).collect();
        if graphemes.len() > MAX_EVENT_GRAPHEMES {
            self.clear_live();
            return ObserveOutcome::default();
        }
        let mut outcome = ObserveOutcome::default();
        for g in graphemes {
            let step = self.push_grapheme(g, now_ms);
            outcome.phrases_changed |= step.phrases_changed;
            outcome.stored_changed |= step.stored_changed;
        }
        outcome
    }

    fn push_grapheme(&mut self, g: &str, now_ms: u64) -> ObserveOutcome {
        if self.push_raw(g) {
            return ObserveOutcome::default();
        }
        match classify(g, !self.current.is_empty()) {
            Class::Append => {
                if self.current.chars().count() + g.chars().count() > MAX_WORD_CHARS {
                    self.clear_live();
                    return ObserveOutcome::default();
                }
                self.current.push_str(g);
                ObserveOutcome::default()
            }
            Class::Break { sentence } => {
                let outcome = self.commit_word(now_ms);
                if sentence {
                    self.words.clear();
                }
                outcome
            }
        }
    }

    /// Returns true when the live buffer was wiped because it now looks like a secret.
    fn push_raw(&mut self, g: &str) -> bool {
        self.raw.push_str(g);
        let count = self.raw.chars().count();
        if count > MAX_RAW_CHARS {
            let drop_n = count - MAX_RAW_CHARS;
            if let Some((end, _)) = self.raw.char_indices().nth(drop_n) {
                self.raw.drain(..end);
            }
        }
        if secrets::contains_secret(&self.raw) {
            self.clear_live();
            return true;
        }
        false
    }

    fn commit_word(&mut self, now_ms: u64) -> ObserveOutcome {
        let raw = std::mem::take(&mut self.current);
        if raw.is_empty() {
            return ObserveOutcome::default();
        }
        if raw.chars().count() > MAX_WORD_CHARS || secrets::contains_secret(&raw) {
            self.clear_live();
            return ObserveOutcome::default();
        }
        let Some(word) = normalize_word(&raw) else {
            return ObserveOutcome::default();
        };
        if digit_heavy(&word.norm) {
            return ObserveOutcome::default();
        }
        self.words.push_back(word);
        while self.words.len() > MAX_WORDS {
            self.words.pop_front();
        }
        self.consider(now_ms)
    }

    fn consider(&mut self, now_ms: u64) -> ObserveOutcome {
        let n = self.words.len();
        if n < MIN_WORDS {
            return ObserveOutcome::default();
        }
        let longest = n.min(MAX_WORDS);
        let mut outcome = ObserveOutcome::default();
        let mut seen_longer = false;
        for len in (MIN_WORDS..=longest).rev() {
            let (text, norm, words) = self.suffix(len);
            if !eligible(&norm, &words) {
                continue;
            }
            if secrets::contains_secret(&text) || secrets::contains_secret(&norm) {
                self.clear_live();
                return outcome;
            }
            let hash = hash_phrase(&norm);
            if self.is_suppressed(hash) || self.known.contains(&hash) {
                seen_longer = true;
                continue;
            }
            let count = self.bump(hash, now_ms);
            outcome.stored_changed = true;
            if !seen_longer && count >= REPEAT_THRESHOLD && self.upsert(hash, text, count, now_ms) {
                outcome.phrases_changed = true;
            }
            seen_longer = true;
        }
        if self.subsume() || self.cap_phrases() {
            outcome.phrases_changed = true;
        }
        self.evict_counts();
        outcome
    }

    fn suffix(&self, len: usize) -> (String, String, Vec<&str>) {
        let start = self.words.len() - len;
        let slice = self.words.iter().skip(start);
        let mut text = String::new();
        let mut norm = String::new();
        let mut words = Vec::with_capacity(len);
        for (i, word) in slice.enumerate() {
            if i > 0 {
                text.push(' ');
                norm.push(' ');
            }
            text.push_str(&word.original);
            norm.push_str(&word.norm);
            words.push(word.norm.as_str());
        }
        (text, norm, words)
    }

    fn bump(&mut self, hash: u128, now_ms: u64) -> u32 {
        let entry = self.counts.entry(hash).or_insert(CountEntry {
            count: 0,
            last_seen_ms: now_ms,
        });
        entry.count = entry.count.saturating_add(1);
        entry.last_seen_ms = now_ms;
        entry.count
    }

    fn upsert(&mut self, hash: u128, text: String, count: u32, now_ms: u64) -> bool {
        if let Some(existing) = self.phrases.iter_mut().find(|p| p.hash == hash) {
            let changed = existing.text != text || existing.count != count;
            existing.text = text;
            existing.count = count;
            existing.last_seen_ms = now_ms;
            return changed;
        }
        self.phrases.insert(
            0,
            Phrase {
                id: Uuid::new_v4(),
                hash,
                text,
                count,
                first_seen_ms: now_ms,
                last_seen_ms: now_ms,
            },
        );
        true
    }

    fn subsume(&mut self) -> bool {
        let mut drop_ids = Vec::new();
        for phrase in &self.phrases {
            let dominated = self.phrases.iter().any(|other| {
                other.id != phrase.id
                    && other.count >= phrase.count
                    && is_whole_word_prefix(&phrase.text, &other.text)
            });
            if dominated {
                drop_ids.push(phrase.id);
            }
        }
        if drop_ids.is_empty() {
            return false;
        }
        self.phrases.retain(|p| !drop_ids.contains(&p.id));
        true
    }

    fn cap_phrases(&mut self) -> bool {
        if self.phrases.len() <= MAX_PHRASES {
            return false;
        }
        self.phrases.sort_by(|a, b| {
            b.last_seen_ms
                .cmp(&a.last_seen_ms)
                .then(b.count.cmp(&a.count))
        });
        self.phrases.truncate(MAX_PHRASES);
        true
    }

    fn evict_counts(&mut self) {
        if self.counts.len() <= MAX_COUNTS {
            return;
        }
        let keep: HashSet<u128> = self.phrases.iter().map(|p| p.hash).collect();
        let mut ranked: Vec<(u128, u32, u64)> = self
            .counts
            .iter()
            .filter(|(hash, _)| !keep.contains(hash))
            .map(|(hash, entry)| (*hash, entry.count, entry.last_seen_ms))
            .collect();
        ranked.sort_by(|a, b| a.1.cmp(&b.1).then(a.2.cmp(&b.2)));
        let overflow = self.counts.len().saturating_sub(MAX_COUNTS);
        for (hash, _, _) in ranked.into_iter().take(overflow) {
            self.counts.remove(&hash);
        }
    }

    fn backspace(&mut self) {
        pop_grapheme(&mut self.raw);
        if !self.current.is_empty() {
            pop_grapheme(&mut self.current);
            return;
        }
        if let Some(word) = self.words.pop_back() {
            self.current = word.original;
            pop_grapheme(&mut self.current);
        }
    }

    fn clear_live(&mut self) {
        self.raw.clear();
        self.current.clear();
        self.words.clear();
    }

    fn suppress(&mut self, hash: u128) {
        self.suppressed.retain(|existing| *existing != hash);
        self.suppressed.push_back(hash);
        while self.suppressed.len() > MAX_SUPPRESSED {
            self.suppressed.pop_front();
        }
    }

    fn is_suppressed(&self, hash: u128) -> bool {
        self.suppressed.contains(&hash)
    }
}

struct Pruned {
    phrases: bool,
    stored: bool,
}

/// A trigger the user can edit, built from the initials of the meaningful words.
pub fn propose_trigger(phrase: &str, prefix: &str, taken: &[String]) -> String {
    let words = words_in(phrase);
    let significant: Vec<&Word> = words.iter().filter(|w| !is_stopword(&w.norm)).collect();
    let source: Vec<&Word> = if significant.len() >= 2 {
        significant
    } else {
        words.iter().collect()
    };
    let mut initials = String::new();
    for word in &source {
        if let Some(ch) = word.norm.chars().next() {
            initials.extend(ch.to_lowercase());
        }
        if initials.chars().count() >= 6 {
            break;
        }
    }
    if initials.chars().count() < 2 {
        initials = source
            .first()
            .map(|w| {
                w.norm
                    .chars()
                    .flat_map(char::to_lowercase)
                    .take(5)
                    .collect()
            })
            .unwrap_or_else(|| "snip".to_string());
    }
    let prefix = prefix.trim();
    let mut trigger = if prefix.is_empty() || initials.starts_with(prefix) {
        initials
    } else {
        format!("{prefix}{initials}")
    };
    if trigger.chars().count() > 32 {
        trigger = trigger.chars().take(32).collect();
    }
    let base = trigger.clone();
    let mut n = 2u32;
    while taken.iter().any(|other| same_trigger(other, &trigger)) && n < 100 {
        trigger = format!("{base}{n}");
        n += 1;
    }
    trigger
}

fn same_trigger(a: &str, b: &str) -> bool {
    a.chars()
        .flat_map(char::to_lowercase)
        .eq(b.chars().flat_map(char::to_lowercase))
}

#[derive(Clone, Copy)]
enum Class {
    Append,
    Break { sentence: bool },
}

fn classify(g: &str, word_open: bool) -> Class {
    let mut chars = g.chars();
    let Some(c) = chars.next() else {
        return Class::Break { sentence: false };
    };
    if chars.next().is_some() {
        return if c.is_alphanumeric() {
            Class::Append
        } else {
            Class::Break { sentence: false }
        };
    }
    if c == '\n' || c == '\r' || c == '\u{2028}' || c == '\u{2029}' {
        return Class::Break { sentence: true };
    }
    if c.is_whitespace() {
        return Class::Break { sentence: false };
    }
    if matches!(c, '.' | '!' | '?' | '。' | '！' | '？') {
        return Class::Break { sentence: true };
    }
    if c.is_alphanumeric() {
        return Class::Append;
    }
    if word_open && matches!(c, '\'' | '’' | '-' | '‐') {
        return Class::Append;
    }
    Class::Break { sentence: false }
}

fn normalize_word(raw: &str) -> Option<Word> {
    let trimmed = raw.trim_matches(|c: char| matches!(c, '\'' | '’' | '-' | '‐'));
    if trimmed.is_empty() || !trimmed.chars().any(char::is_alphabetic) {
        return None;
    }
    if trimmed.chars().count() < 2 && trimmed.is_ascii() {
        return None;
    }
    let norm = nfc_lower(trimmed);
    if norm.is_empty() {
        return None;
    }
    Some(Word {
        original: trimmed.to_string(),
        norm,
    })
}

fn digit_heavy(norm: &str) -> bool {
    let n = norm.chars().count();
    if n < 8 {
        return false;
    }
    let digits = norm.chars().filter(|c| c.is_ascii_digit()).count();
    digits * 2 >= n
}

fn words_in(text: &str) -> Vec<Word> {
    let mut words = Vec::new();
    let mut current = String::new();
    let flush = |current: &mut String, words: &mut Vec<Word>| {
        let raw = std::mem::take(current);
        if raw.chars().count() > MAX_WORD_CHARS || secrets::contains_secret(&raw) {
            return;
        }
        if let Some(word) = normalize_word(&raw) {
            if !digit_heavy(&word.norm) {
                words.push(word);
            }
        }
    };
    for g in text.graphemes(true) {
        match classify(g, !current.is_empty()) {
            Class::Append => current.push_str(g),
            Class::Break { .. } => flush(&mut current, &mut words),
        }
    }
    flush(&mut current, &mut words);
    words
}

fn normalize_line(text: &str) -> String {
    words_in(text)
        .iter()
        .map(|w| w.norm.as_str())
        .collect::<Vec<_>>()
        .join(" ")
}

fn eligible(norm: &str, words: &[&str]) -> bool {
    let n = norm.chars().count();
    if !(MIN_CHARS..=MAX_CHARS).contains(&n) {
        return false;
    }
    if words.iter().filter(|w| !is_stopword(w)).count() < 2 {
        return false;
    }
    if has_digit_run(norm, 12) {
        return false;
    }
    let digits = norm.chars().filter(|c| c.is_ascii_digit()).count();
    n == 0 || digits * 2 < n
}

fn eligible_line(text: &str) -> bool {
    let words = words_in(text);
    let norms: Vec<&str> = words.iter().map(|w| w.norm.as_str()).collect();
    let norm = norms.join(" ");
    eligible(&norm, &norms)
}

fn has_digit_run(text: &str, n: usize) -> bool {
    let mut run = 0usize;
    for c in text.chars() {
        if c.is_ascii_digit() {
            run += 1;
            if run >= n {
                return true;
            }
        } else {
            run = 0;
        }
    }
    false
}

fn is_whole_word_prefix(short: &str, long: &str) -> bool {
    let short = normalize_line(short);
    let long = normalize_line(long);
    if short.is_empty() || short == long {
        return false;
    }
    long.strip_prefix(&short)
        .is_some_and(|rest| rest.starts_with(' '))
}

fn is_stopword(norm: &str) -> bool {
    matches!(
        norm,
        "a" | "an"
            | "the"
            | "and"
            | "or"
            | "of"
            | "to"
            | "in"
            | "on"
            | "for"
            | "is"
            | "it"
            | "be"
            | "as"
            | "at"
            | "by"
            | "if"
            | "we"
            | "you"
            | "i"
            | "that"
            | "this"
            | "with"
            | "from"
            | "your"
            | "are"
            | "was"
            | "were"
            | "so"
            | "but"
            | "not"
            | "do"
            | "my"
            | "our"
            | "me"
            | "he"
            | "she"
            | "they"
            | "them"
            | "his"
            | "her"
            | "its"
            | "have"
            | "has"
            | "had"
            | "will"
            | "just"
            | "than"
            | "then"
            | "into"
            | "over"
            | "also"
    )
}

fn nfc_lower(text: &str) -> String {
    let lower: String = text.chars().flat_map(char::to_lowercase).collect();
    lower.nfc().collect()
}

fn pop_grapheme(text: &mut String) -> bool {
    let Some((idx, _)) = text.grapheme_indices(true).next_back() else {
        return false;
    };
    text.truncate(idx);
    true
}

/// Two djb2 passes with small public seeds. Stable across runs and Rust versions.
///
/// The seeds stay short on purpose: a long hex constant here is not a credential, but secret
/// scanners treat one as if it were.
fn hash_phrase(norm: &str) -> u128 {
    let bytes = norm.as_bytes();
    (u128::from(djb2(bytes, 5381)) << 64) | u128::from(djb2(bytes, 52711))
}

fn djb2(bytes: &[u8], seed: u64) -> u64 {
    let mut hash = seed;
    for byte in bytes {
        hash = hash.wrapping_mul(33).wrapping_add(u64::from(*byte));
    }
    hash
}

fn hash_hex(hash: u128) -> String {
    format!("{hash:032x}")
}

fn parse_hash(text: &str) -> Option<u128> {
    u128::from_str_radix(text, 16)
        .ok()
        .filter(|_| text.len() == 32)
}

#[cfg(test)]
mod tests {
    use super::*;

    const NOW: u64 = 1_700_000_000_000;

    fn ready() -> (PhraseObserver, ObserveContext) {
        let mut observer = PhraseObserver::new();
        observer.set_enabled(true);
        (
            observer,
            ObserveContext {
                secure: false,
                excluded: false,
                now_ms: NOW,
            },
        )
    }

    fn type_text(observer: &mut PhraseObserver, text: &str, ctx: ObserveContext) -> ObserveOutcome {
        let mut outcome = ObserveOutcome::default();
        for g in text.graphemes(true) {
            let step = observer.observe(&KeyInput::Character(g.to_string()), ctx);
            outcome.phrases_changed |= step.phrases_changed;
            outcome.stored_changed |= step.stored_changed;
        }
        outcome
    }

    fn repeat(observer: &mut PhraseObserver, text: &str, times: usize, ctx: ObserveContext) {
        for _ in 0..times {
            type_text(observer, text, ctx);
        }
    }

    #[test]
    fn a_phrase_is_stored_only_after_it_repeats() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 2, ctx);
        let early = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(
            observer.stats().phrases.is_empty(),
            "two uses stay below the threshold"
        );
        assert!(
            !early.to_lowercase().contains("please"),
            "below-threshold text is not serialized"
        );
        assert!(!early.to_lowercase().contains("attached"));
        assert_eq!(
            observer.stats().count_entries,
            1,
            "the counter exists without the text"
        );

        repeat(&mut observer, "please find attached. ", 1, ctx);
        let stats = observer.stats();
        assert_eq!(stats.phrases.len(), 1);
        assert_eq!(stats.phrases[0].text, "please find attached");
        assert!(stats.phrases[0].count >= REPEAT_THRESHOLD);
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(saved.contains("please find attached"));
    }

    #[test]
    fn repeats_update_one_phrase_instead_of_duplicating_it() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 5, ctx);
        let stats = observer.stats();
        assert_eq!(stats.phrases.len(), 1);
        assert_eq!(stats.phrases[0].count, 5);
        assert_eq!(stats.count_entries, 1);
    }

    #[test]
    fn a_longer_phrase_replaces_its_shorter_prefix() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached invoice. ", 3, ctx);
        let texts: Vec<_> = observer
            .stats()
            .phrases
            .iter()
            .map(|p| p.text.clone())
            .collect();
        assert_eq!(texts, vec!["please find attached invoice".to_string()]);
    }

    #[test]
    fn short_or_stopword_phrases_are_not_suggested() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "yes we can. ", 4, ctx);
        repeat(&mut observer, "and the for. ", 4, ctx);
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
    }

    #[test]
    fn backspace_corrects_the_open_word_before_it_counts() {
        let (mut observer, ctx) = ready();
        for _ in 0..3 {
            type_text(&mut observer, "please find attachex", ctx);
            observer.observe(&KeyInput::Backspace, ctx);
            type_text(&mut observer, "d. ", ctx);
        }
        assert_eq!(observer.stats().phrases.len(), 1);
        assert_eq!(observer.stats().phrases[0].text, "please find attached");
    }

    #[test]
    fn sentences_do_not_run_together() {
        let (mut observer, ctx) = ready();
        repeat(
            &mut observer,
            "please find attached. thanks again now. ",
            3,
            ctx,
        );
        let texts: Vec<String> = observer
            .stats()
            .phrases
            .iter()
            .map(|p| p.text.clone())
            .collect();
        assert!(texts
            .iter()
            .all(|t| !t.contains("thanks") || !t.contains("attached")));
        assert!(texts.iter().any(|t| t == "please find attached"));
    }

    #[test]
    fn secure_input_drops_the_buffer_and_stores_nothing() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 2, ctx);
        let secure = ObserveContext {
            secure: true,
            ..ctx
        };
        repeat(&mut observer, "please find attached. ", 3, secure);
        assert!(observer.stats().phrases.is_empty());
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.to_lowercase().contains("please"));
        assert_eq!(
            observer.stats().count_entries,
            1,
            "earlier safe counts remain, the secure keys do not add one"
        );
        // Typing in the clear again still needs a full set of repeats.
        repeat(&mut observer, "please find attached. ", 1, ctx);
        assert_eq!(observer.stats().phrases.len(), 1);
    }

    #[test]
    fn an_excluded_app_is_not_recorded() {
        let (mut observer, ctx) = ready();
        let excluded = ObserveContext {
            excluded: true,
            ..ctx
        };
        repeat(&mut observer, "please find attached. ", 4, excluded);
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.to_lowercase().contains("please"));
    }

    #[test]
    fn secrets_are_not_stored_and_clear_the_live_buffer() {
        let (mut observer, ctx) = ready();
        let secret = "password=abcd1234 for the staging box. ";
        repeat(&mut observer, secret, 4, ctx);
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(
            !saved.contains("abcd1234"),
            "a labelled password must not be written"
        );
        assert!(!saved.to_lowercase().contains("password"));
        assert!(observer
            .stats()
            .phrases
            .iter()
            .all(|p| !p.text.contains("abcd1234")));

        let token = "ghp_abcdefghijklmnopqrstuvwxyz0123456789";
        repeat(
            &mut observer,
            &format!("please find attached {token}. "),
            3,
            ctx,
        );
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.contains("ghp_"));
        assert!(observer
            .stats()
            .phrases
            .iter()
            .all(|p| !p.text.contains("ghp_")));
    }

    #[test]
    fn a_long_unbroken_token_is_discarded() {
        let (mut observer, ctx) = ready();
        let token = "A1b2C3d4E5f6G7h8I9j0extra";
        repeat(
            &mut observer,
            &format!("please find attached {token}. "),
            3,
            ctx,
        );
        assert!(observer
            .stats()
            .phrases
            .iter()
            .all(|p| !p.text.contains("A1b2")));
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.contains(token));
    }

    #[test]
    fn a_paste_sized_event_is_ignored() {
        let (mut observer, ctx) = ready();
        let blob = "please find attached. ";
        for _ in 0..4 {
            observer.observe(&KeyInput::Character(blob.to_string()), ctx);
        }
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
    }

    #[test]
    fn disabled_observer_keeps_nothing() {
        let mut observer = PhraseObserver::new();
        let ctx = ObserveContext {
            secure: false,
            excluded: false,
            now_ms: NOW,
        };
        repeat(&mut observer, "please find attached. ", 4, ctx);
        assert!(!observer.enabled());
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.to_lowercase().contains("please"));
    }

    #[test]
    fn dismiss_hides_a_phrase_until_it_is_typed_again() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        let id = observer.stats().phrases[0].id;
        assert!(observer.dismiss(id));
        assert!(observer.stats().phrases.is_empty());
        assert!(!observer.dismiss(id));
        type_text(&mut observer, "please find attached. ", ctx);
        assert_eq!(observer.stats().phrases.len(), 1);
        assert_ne!(observer.stats().phrases[0].id, id);
    }

    #[test]
    fn never_blocks_the_phrase_until_a_wipe() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        let id = observer.stats().phrases[0].id;
        assert!(observer.never(id));
        assert_eq!(observer.stats().suppressed, 1);
        repeat(&mut observer, "please find attached. ", 4, ctx);
        assert!(observer.stats().phrases.is_empty());
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.to_lowercase().contains("please find attached"));
    }

    #[test]
    fn accept_returns_the_phrase_and_does_not_suggest_it_again() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        let id = observer.stats().phrases[0].id;
        let accepted = observer.accept(id).unwrap();
        assert_eq!(accepted.text, "please find attached");
        assert!(observer.accept(id).is_none());
        repeat(&mut observer, "please find attached. ", 4, ctx);
        assert!(observer.stats().phrases.is_empty());
    }

    #[test]
    fn wipe_clears_phrases_counts_and_never_choices() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        let id = observer.stats().phrases[0].id;
        observer.never(id);
        observer.wipe();
        let stats = observer.stats();
        assert!(stats.phrases.is_empty());
        assert_eq!(stats.count_entries, 0);
        assert_eq!(stats.suppressed, 0);
        let saved = serde_json::to_string(&observer.snapshot()).unwrap();
        assert!(!saved.to_lowercase().contains("please"));
        repeat(&mut observer, "please find attached. ", 3, ctx);
        assert_eq!(observer.stats().phrases.len(), 1);
    }

    #[test]
    fn old_counts_and_phrases_expire() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        assert_eq!(observer.stats().phrases.len(), 1);
        let later = ObserveContext {
            now_ms: NOW + RETENTION_MS + 1,
            ..ctx
        };
        observer.observe(&KeyInput::Reset, later);
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
    }

    #[test]
    fn an_existing_snippet_is_not_suggested() {
        let (mut observer, ctx) = ready();
        assert!(!observer.set_known_phrases(["Please find attached."]));
        repeat(&mut observer, "please find attached. ", 4, ctx);
        assert!(observer.stats().phrases.is_empty());
        assert_eq!(observer.stats().count_entries, 0);
    }

    #[test]
    fn known_snippets_drop_a_phrase_that_was_already_saved() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        assert!(observer.set_known_phrases(["please find attached"]));
        assert!(observer.stats().phrases.is_empty());
    }

    #[test]
    fn snapshot_roundtrip_omits_the_live_buffer() {
        let (mut observer, ctx) = ready();
        repeat(&mut observer, "please find attached. ", 3, ctx);
        type_text(&mut observer, "still typ", ctx);
        let snapshot = observer.snapshot();
        let json = serde_json::to_string(&snapshot).unwrap();
        assert!(!json.contains("still"));
        assert!(!json.contains("typ"));
        let mut restored = PhraseObserver::new();
        restored.set_enabled(true);
        assert_eq!(restored.restore(&snapshot), Ok(false));
        let again = restored.stats();
        assert_eq!(again.phrases.len(), 1);
        assert_eq!(again.phrases[0].text, "please find attached");
        assert_eq!(again.phrases[0].count, observer.stats().phrases[0].count);
        // The unfinished word was not restored, so another sentence starts clean.
        type_text(&mut restored, "ing now please. ", ctx);
        assert!(restored
            .stats()
            .phrases
            .iter()
            .all(|p| p.text != "still typing now please"));
    }

    #[test]
    fn restore_drops_a_phrase_that_looks_like_a_secret() {
        let (mut observer, _) = ready();
        let mut snapshot = observer.snapshot();
        snapshot.phrases.push(StoredPhrase {
            id: Uuid::new_v4(),
            hash: hash_hex(hash_phrase("password abcd1234 for the staging box")),
            text: "password=abcd1234 for the staging box".into(),
            count: 4,
            first_seen_ms: NOW,
            last_seen_ms: NOW,
        });
        assert_eq!(observer.restore(&snapshot), Ok(true));
        assert!(observer.stats().phrases.is_empty());
    }

    #[test]
    fn a_future_snapshot_version_is_refused() {
        let (mut observer, _) = ready();
        let snapshot = Snapshot {
            version: 99,
            ..Snapshot::default()
        };
        assert!(observer.restore(&snapshot).is_err());
    }

    #[test]
    fn propose_trigger_uses_initials_and_avoids_collisions() {
        assert_eq!(
            propose_trigger("Please find the attached invoice", ";", &[]),
            ";pfai"
        );
        assert_eq!(
            propose_trigger("Please find the attached invoice", ";", &[";pfai".into()]),
            ";pfai2"
        );
        assert_eq!(
            propose_trigger("Please find the attached invoice", "", &[]),
            "pfai"
        );
        assert_eq!(
            propose_trigger(
                "please find attached",
                ";",
                &[";pfa".into(), ";pfa2".into()]
            ),
            ";pfa3"
        );
    }

    #[test]
    fn casing_differences_count_as_the_same_phrase() {
        let (mut observer, ctx) = ready();
        type_text(&mut observer, "Please find attached. ", ctx);
        type_text(&mut observer, "please find attached. ", ctx);
        type_text(&mut observer, "PLEASE FIND ATTACHED. ", ctx);
        assert_eq!(observer.stats().phrases.len(), 1);
        assert_eq!(observer.stats().count_entries, 1);
    }
}

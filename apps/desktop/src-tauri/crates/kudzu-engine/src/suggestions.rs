//! Optional keystroke feed for snippet suggestions.
//!
//! The expansion tap only talks to this when the `snippet-suggestions` feature is compiled
//! and the user has turned suggestions on. [`FeedState::push`] never blocks: a full queue
//! drops the event and remembers to send a gap so a phrase is not stitched across the drop.

use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::SyncSender;
use std::sync::Mutex;

use kudzu_core::matching::KeyInput;

use crate::lock;

/// One event for the suggestion worker. Never handled on the tap thread.
#[derive(Debug, Clone, PartialEq, Eq)]
pub enum ObservedTyping {
    /// A key that reached the matcher and did not expand, in an app we are allowed to learn from.
    Key {
        input: KeyInput,
        secure: bool,
        excluded: bool,
    },
    /// The typed context ended, or an event was dropped. Forget the live buffer.
    Gap,
}

/// Decision recorded while the tap holds its lock, flushed after the lock is released.
#[derive(Debug, Default)]
pub struct TapObserve {
    gap: bool,
    pending: Option<ObservedTyping>,
}

impl TapObserve {
    /// A click, app switch, expansion, or excluded app: drop any key captured for this event.
    pub fn mark_gap(&mut self) {
        self.gap = true;
        self.pending = None;
    }

    /// Keep `input` unless a gap was already marked.
    pub fn offer_key(&mut self, input: KeyInput, secure: bool, excluded: bool) {
        if self.gap {
            return;
        }
        self.pending = Some(ObservedTyping::Key {
            input,
            secure,
            excluded,
        });
    }

    /// Take the event to forward. `None` when suggestions are off, so nothing is cloned onward.
    pub fn take(&mut self, enabled: bool) -> Option<ObservedTyping> {
        let gap = self.gap;
        let pending = self.pending.take();
        self.gap = false;
        if !enabled {
            return None;
        }
        if gap {
            Some(ObservedTyping::Gap)
        } else {
            pending
        }
    }
}

/// Non-blocking sender installed by the shell. Empty until suggestions are turned on.
pub struct FeedState {
    enabled: AtomicBool,
    gap_pending: AtomicBool,
    sender: Mutex<Option<SyncSender<ObservedTyping>>>,
}

impl FeedState {
    pub fn new() -> Self {
        Self {
            enabled: AtomicBool::new(false),
            gap_pending: AtomicBool::new(false),
            sender: Mutex::new(None),
        }
    }

    pub fn enabled(&self) -> bool {
        self.enabled.load(Ordering::Relaxed)
    }

    /// `enabled` false drops the sender so the tap stops copying keys.
    pub fn set(&self, enabled: bool, sender: Option<SyncSender<ObservedTyping>>) {
        self.enabled.store(enabled, Ordering::Relaxed);
        *lock(&self.sender) = if enabled { sender } else { None };
        if !enabled {
            self.gap_pending.store(false, Ordering::Relaxed);
        }
    }

    /// Queue `msg` without waiting. If the queue is full, remember a gap and return.
    pub fn push(&self, msg: ObservedTyping) {
        if !self.enabled() {
            return;
        }
        let Some(sender) = lock(&self.sender).clone() else {
            return;
        };
        if self.gap_pending.swap(false, Ordering::Relaxed)
            && !matches!(msg, ObservedTyping::Gap)
            && sender.try_send(ObservedTyping::Gap).is_err()
        {
            self.gap_pending.store(true, Ordering::Relaxed);
            return;
        }
        if sender.try_send(msg).is_err() {
            self.gap_pending.store(true, Ordering::Relaxed);
        }
    }
}

impl Default for FeedState {
    fn default() -> Self {
        Self::new()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::mpsc;

    #[test]
    fn a_gap_wins_and_a_disabled_feed_emits_nothing() {
        let mut tap = TapObserve::default();
        tap.offer_key(KeyInput::Character("a".into()), false, false);
        tap.mark_gap();
        assert_eq!(tap.take(true), Some(ObservedTyping::Gap));
        tap.offer_key(KeyInput::Character("b".into()), false, false);
        assert_eq!(tap.take(false), None);
        assert_eq!(tap.take(true), None);
    }

    #[test]
    fn a_full_feed_returns_instead_of_blocking() {
        let (tx, rx) = mpsc::sync_channel(1);
        let feed = FeedState::new();
        feed.set(true, Some(tx));
        feed.push(ObservedTyping::Gap);
        feed.push(ObservedTyping::Key {
            input: KeyInput::Reset,
            secure: false,
            excluded: false,
        });
        assert_eq!(rx.try_recv(), Ok(ObservedTyping::Gap));
        // The dropped key leaves a gap so the next event cannot continue a phrase.
        feed.push(ObservedTyping::Key {
            input: KeyInput::Backspace,
            secure: false,
            excluded: false,
        });
        assert_eq!(rx.try_recv(), Ok(ObservedTyping::Gap));
    }

    #[test]
    fn turning_the_feed_off_drops_queued_intent() {
        let (tx, rx) = mpsc::sync_channel(1);
        let feed = FeedState::new();
        feed.set(true, Some(tx));
        feed.set(false, None);
        feed.push(ObservedTyping::Key {
            input: KeyInput::Character("a".into()),
            secure: false,
            excluded: false,
        });
        assert!(rx.try_recv().is_err());
        assert!(!feed.enabled());
    }
}

# Snippet suggestions

Experimental. Kudzu can notice a phrase you type a few times and offer to save it as a snippet. Two switches have to be on, and both default to off:

- The Cargo feature `snippet-suggestions`. Release builds do not pass it, so the expansion tap in v0.8.0 does not copy keystrokes for this.
- **Settings, Expansion, Suggest snippets.** Off until you turn it on.

With either switch off, expansion behaves as it does today. The matcher is not called differently, and no phrase text is recorded.

## Detection

The expansion tap already classifies each key for trigger matching. Suggestions do not run inside that decision.

When the feature is compiled in and the setting is on, the tap clones a key only after it has decided the key is not an expansion, and only if the front app is one Kudzu is allowed to learn from. The clone is `try_send` onto a bounded queue. A full queue drops the key and marks a gap, so a later key cannot continue a broken phrase. The tap never waits on the queue. A background thread (`kudzu-suggestions`) owns the detector in `kudzu_core::suggestions`.

The detector keeps a short in-memory sentence: the open word, and up to 8 recent words. A word ends on a space or punctuation. A sentence ends on `.` `!` `?` or Return. Backspace edits the open word. A click, app switch, expansion, pause, or Kudzu's own window clears the sentence. One input event longer than 8 characters is treated as a paste and ignored. Command-key shortcuts already reset matching, so a paste shortcut does not become a phrase.

At each word boundary the detector counts suffix phrases of 3 to 8 words. The count key is a stable hash of the lowercased phrase. The text itself is not kept yet. Only the longest eligible phrase ending at that word can be saved, so a shorter prefix of a sentence you are still typing is not offered on its own. If you later type that shorter phrase as its own sentence, it can be offered then. A longer saved phrase replaces a shorter one that is a whole-word prefix when the longer one has been typed at least as often.

A phrase is eligible when it has at least 3 words, 12 to 120 characters, and at least two words that are not small function words (`the`, `and`, `to`, and similar). Phrases that are mostly digits, or that contain a run of 12 digits, are skipped.

The same phrase three times, ignoring case, is the threshold. Further repeats update that one entry.

## What is stored, and for how long

File: `suggestions.json` in the app's data folder (Kudzu Dev uses its own folder). It is not part of the library, iCloud sync, backups, or the MCP server.

| Data | On disk | How long |
|---|---|---|
| Live keystrokes | Never | Cleared on a sentence break, app switch, secure input, or an excluded app |
| Repeat counters | Hash, count, last-seen time. No text | 14 days, or until you erase them. At most 512 |
| Ready phrases | The phrase text, a count, and times | 14 days, at most 8. Only after the threshold |
| Never suggest | Hash only | Until you erase suggestion data, cap 256 |

Turning the setting off stops collection and clears the live buffer. It does not delete counters or phrases you can still review. **Erase collected data** deletes the file and every counter, phrase, and never-suggest choice. Snippets you already created stay.

## Privacy

All of this stays on the Mac. There is no network call and no telemetry.

Nothing is copied out of the tap when:

- Secure Input is on (a password field).
- The front app is on your expansion deny list, or on the clipboard "never record" list.
- The front app is a built-in exclusion even if you remove it from the deny list: 1Password, Bitwarden, Keychain Access, Passwords, and the login window.

The background thread also refuses those contexts. If the recent characters look like a secret (`kudzu_core::secrets`: a labelled password, a `ghp_` token, a private key, and the same other shapes clipboard history uses), the live buffer is wiped and the text is not counted. A single word longer than 24 characters is treated as a token and discarded the same way. A phrase that fails those checks is dropped again if it is ever read back from disk.

Short passwords that look like ordinary words can be missed. That is the same limit as the rest of Kudzu.

AI agents are not given this file or these commands.

A phrase that matches an existing snippet's plain text is not offered. Template tags are compared as stored, not as rendered, so a snippet that only matches after `{{date}}` runs can still be suggested.

## UI

No new sidebar item. When a phrase is ready and the setting is on, one small card sits at the bottom right: the phrase, a suggested trigger, **Create snippet**, **Not now**, and **Never**.

- **Create snippet** opens the editor with the phrase filled in and a whole-word trigger made from the initials (`please find the attached invoice` becomes `;pfai`, using your trigger prefix). You can edit both before it is useful. The suggestion is forgotten so it does not come back.
- **Not now** hides it until you type it again.
- **Never** stores only the hash.

**Settings, Expansion, Suggestions** is where you turn it on, read every ready phrase, see how many text-free counters exist, and erase the data. The block is missing when the Cargo feature is off.

## Testing

`kudzu_core::suggestions` is pure Rust and is what CI runs on every build. The tests cover the repeat threshold, one entry per phrase, longer phrases replacing a shorter prefix, sentences not running together, backspace, secure input, excluded apps, secrets and long tokens, paste-sized events, the disabled switch, dismiss, never, accept, wipe, 14-day expiry, existing snippets, snapshot round-trip (the unfinished word is not in the file), and trigger initials.

The engine's queue logic (a gap wins, a full queue does not block, turning the feed off drops keys) is tested without macOS. The tap wiring itself is behind the Cargo feature and is type-checked in CI with `--features snippet-suggestions`. The default `cargo test` does not enable the feature, which is the release configuration.

## Try it locally

Browser preview, UI only (no keystroke capture):

```sh
cd apps/desktop
pnpm dev
```

Open `http://localhost:3000/?suggestions` to show the setting, still off. Open `http://localhost:3000/?view=settings:expansion&suggestions=ready` to show a sample card and the saved phrase.

Native macOS, with the feature compiled in:

```sh
cd apps/desktop
pnpm tauri dev -- --features snippet-suggestions
```

Turn on **Settings, Expansion, Suggest snippets**. In another app, type a phrase of at least three words and end it with a period or Return. Do that three times. The card appears. **Create snippet** opens the editor.

`pnpm tauri dev` without the feature, and `pnpm tauri build`, leave the feature out. The setting is hidden and the tap does not forward keys.

## Known gaps

- Dictation or any single event that carries more than 8 characters is ignored.
- A snippet is recognized only by its stored text, not by what a template renders to.
- Very short secrets that look like normal words can be counted. They are still not sent anywhere.
- Suggestions are per Mac. They do not sync.
- The learning tap exists on macOS only. Other platforms compile the detector and the UI flag, but no keys arrive.

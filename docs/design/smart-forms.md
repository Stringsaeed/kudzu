# Smart form snippets

Kudzu can already step through a form blindly: a snippet with `{{field}}`, `{{key name="tab"}}` and `{{delay}}` types, tabs, and hopes the next control is the one the author expected. That breaks as soon as the page inserts a field, uses a custom widget, or puts the email box somewhere other than the first tab stop.

Smart form snippets start from the page. Kudzu looks at the form the user is actually on, matches each control to a saved profile, shows what it is about to write, and fills only after the user confirms.

This is a design for that feature, plus the slice that phase 1 ships. The matcher and the profile records live in `kudzu-core`. The editor is a Settings page in the desktop app. Filling the page is a browser extension's job.

## Recommendation

Use a browser extension to read and fill the page, and keep the profiles in the desktop app.

The extension sees the DOM the page actually built: the label, the `autocomplete` token, `name`, `id`, `placeholder`, `aria-label`, the input type, and the options of a `<select>`. It can walk every frame, including a cross-origin payment or address frame, and it can set a value in the way React and other frameworks notice. Chrome is a Manifest V3 extension. Safari can later wrap the same scripts as a Safari Web Extension. One filler, two browsers.

The Mac app remains the only place profiles are edited. They sit in the library next to snippets, in `library.json`, and they sync through the existing iCloud meta record (a new JSON key, not a new CloudKit type).

Two ways were compared.

**Accessibility, with no extension.** macOS can read a browser's accessibility tree (`AXWebArea`) and sometimes set `AXValue`. That tree is a poor copy of a web form. Chrome and Safari often omit `autocomplete`, `name`, `id` and `placeholder`, and a `<select>`'s options are frequently missing. Writing `AXValue` does not dispatch the DOM `input` and `change` events those pages listen for, so the control can show the text while the page's state stays empty. An iframe from another origin is a separate document, and the parent's accessibility tree does not reliably contain it. The approach also cannot be shared with Safari and Chrome as one implementation, and it cannot be reused on another OS later.

**Extension, app as the store.** The extension has the attributes and the events. The app has the data, the editor, and iCloud. The gap is the bridge between them.

The bridge should be a localhost channel on `127.0.0.1`, with a pairing token the app shows once and the extension stores. Chrome and Safari can both call it. Native messaging was the other option: Chrome wants a native host manifest and a helper executable, and Safari wants a different host. Two install paths, for a message that is "here are my profiles." Localhost is one path. The token exists so another process on the machine cannot read profiles by requesting the port.

Phase 1 does not open that port. The app writes an export file and the extension imports it. The file is marked as a phase 1 stand-in. Phase 2 replaces the file with the localhost channel, and the extension stops keeping its own copy.

## Profiles

A profile is a named set of values the user is willing to type into a form: Personal, Work, Shipping, or whatever they call it.

Each value is either a standard field or a custom field.

Standard fields use the HTML autocomplete tokens ([autofill](https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#autofill)). The ones phase 1 stores are the identity, contact and address tokens: `name`, `given-name`, `additional-name`, `family-name`, `honorific-prefix`, `honorific-suffix`, `nickname`, `email`, `username`, `organization`, `organization-title`, `tel` and the `tel-*` detail tokens, `url`, `street-address`, `address-line1`, `address-line2`, `address-line3`, `address-level1` through `address-level4`, `country`, `country-name`, `postal-code`, `bday` and its part tokens, `sex`, `language`, and `impp`. A few tokens fall back when the specific one is empty: `country-name` uses `country`, `street-address` uses `address-line1`, and `tel-national` and `tel-local` use `tel`.

Custom fields are a label the user types ("Loyalty number") and a value. They match that label. They do not match an autocomplete token.

A profile also has a section: Any, Shipping, or Billing. Any fills every match. Shipping fills controls whose autocomplete says `shipping`, and controls that name no section. It leaves `billing` controls alone. Billing is the mirror. A checkout that tags the address as `shipping` and leaves email untagged still gets the email from a Shipping profile.

Password tokens (`current-password`, `new-password`), one-time codes (`one-time-code`), and every `cc-*` card token are not profile fields. Phase 1 has nowhere to store them.

### On disk and in iCloud

Profiles are a `profiles` array on the library. The JSON is additive: old libraries have no key and decode as an empty list, and an empty list is omitted when writing. Import merges profiles by id. A newer `updatedAt` wins. Dedupe of snippets does not drop the array.

iCloud already stores the library as CloudKit records with a single `payload` string. Profiles ride inside the existing `KudzuMeta` payload, under a `profiles` key. That follows the sync rules in `kudzu_core::sync`:

- A new JSON key does not need a Production schema change, and it does not bump `SYNC_VERSION`. Older apps keep the key when they rewrite meta, because unknown keys survive a merge. They do not show or edit profiles.
- Two Macs that both change profiles merge per id, against the last payload this Mac saw. The later `updatedAt` wins. A deletion on one side sticks unless the other side edited that profile more recently than the shared base.
- A meta payload that fails to parse its `profiles` value is ignored for profiles, so a bad record cannot wipe them.

The full library export (Backups & data) includes profiles, because they are part of the library. The extension export is a smaller file, described below. AI agents are not given profile tools in phase 1. Snippet tools keep returning snippets only.

## Matching

The matcher is `kudzu_core::forms::match_field`. It takes one scanned control and one profile and returns a fill, a skip, or nothing.

A scanned control carries `autocomplete`, `label`, `name`, `id`, `placeholder`, `aria-label`, the input type, the tag (`input`, `textarea`, `select`), and, for a select, the options' values and labels.

### What is never filled

- `type=password`, autocomplete `current-password`, `new-password`, or `one-time-code`, and labels that say password (including كلمة المرور and كلمة السر).
- Card fields: autocomplete starting with `cc-`, and labels such as "card number", "cvv", "cvc", or "security code".
- Hidden, file, checkbox, radio, button, and date controls. Phase 1 fills text, email, tel, url, search, number, textarea, and `<select>`.

`autocomplete="on"` and `autocomplete="off"` carry no field type. Matching continues with the label. Sites set `off` on ordinary address forms to deter the browser's own autofill, and treating it as a hard stop would skip those forms. The confirm step is what stops a fill.

### Order

1. **Autocomplete token.** Parse the attribute the way the HTML spec does: drop a `section-*` prefix, read an optional `shipping` or `billing`, drop an optional contact hint (`home`, `work`, `mobile`, `fax`, `pager`), and take the field token. A known token scores **98**. If the profile's section disagrees (`billing` versus a Shipping profile), the control is left alone, and the label is not consulted. If the token is known and the profile has no value, the control is left alone. The page already said what the field is.
2. **Label heuristics**, only when step 1 did not name a known token. The same dictionary runs against the label, then `aria-label`, then `name`, then `id`, then `placeholder`. Text is normalized first: Unicode NFKC, a split of `camelCase`, lower case, Arabic diacritics removed, alef variants folded, `ة` folded to `ه`, `ى` folded to `ي`, punctuation turned into spaces, and parenthetical hints such as `(optional)` removed.
3. **Custom fields**, when no standard phrase matched.
4. **Input type**, when nothing else matched: `email` to `email`, `tel` to `tel`, `url` to `url`.

Exact phrase scores: label **90**, aria-label **88**, name **86**, id **84**, placeholder **80**, input type **78**. A phrase found as whole words inside a longer label scores **74**. The longer phrase wins, so "email address" is email and not the street address, and "first name" is `given-name` and not the full name. A single ambiguous word such as "name" matches only when it is the whole label.

Anything below 74 is left alone. Phase 1 does not emit a score that low. The number is still on the match, so a later preview can show it.

### Selects

A match against a `<select>` fills only when an option matches the stored value. Comparison ignores case and punctuation. Country values also match when both sides are the same country, so a stored `EG` selects an option labelled Egypt or مصر. If nothing matches, the control is left as it is. Custom listboxes that are not a `<select>` are out of scope for phase 1.

### The Shopify checkout

A typical Shopify checkout (Email, Country, First name, Last name, Company, Address, Apartment, City, Governorate, Postal code, Phone) is the fixture the unit tests fill. Company is optional and still fills when the profile has `organization`. An extra "Order notes" box matches nothing and stays empty. Governorate is `address-level1`. Country and governorate are selects: they receive the option whose label matches, and they are skipped when the stored value is not in the list.

Labels, names (`firstName`, `postalCode`, `address1`) and autocomplete (`shipping given-name`, and the rest) all resolve. A Shipping profile fills that checkout. A Billing profile does not fill controls tagged `shipping`, and still fills an untagged email field.

### Arabic labels

The same dictionary includes Arabic phrases used on checkouts: البريد الإلكتروني, الاسم الأول, اسم العائلة, الاسم بالكامل, الشركة, العنوان, الشقة, المدينة, المحافظة, الرمز البريدي, الهاتف, الدولة. Folding means البريد الالكتروني and الرمز البريدى hit the same entries. A select labelled الدولة matches مصر from a stored `EG`.

A control matched to `name` uses the stored full name. When that slot is empty, Kudzu writes the given name and family name together, so الاسم بالكامل becomes "Saeed Hassan" from those two fields. A stored `name` wins over that join.

## Trigger and preview

Filling is always a user action, and it always has a confirm step.

Phase 1 triggers, all in the extension:

- The toolbar button opens a small popup.
- The shortcut Alt+Shift+K (Option+Shift+K on a Mac) opens the same popup.

The popup scans the active tab, lists each control it can fill (the label on the page, the value it will write, and how it matched), and writes them when the user presses Fill. Each row can be turned off before that. Nothing is written when the popup opens. If nothing was imported, the popup says "No profile imported." If the page has no match, it says "No fields matched." A scan or fill error is shown in the same place. The footer shows the shortcut Chrome actually assigned, or says that none is assigned. Fill from the popup works either way.

Import does not use a file input inside the popup. Chrome closes an extension popup when a file dialog opens, and the read then dies with the page, so the profile never reaches `chrome.storage`. The import page (`import.html`, opened as the extension options page in its own tab) stays open for the dialog, writes storage, and says how many profiles it kept or why the file was rejected.

Later, once the localhost bridge exists:

- A hotkey in the Kudzu app asks the extension to open the same preview.
- A trigger snippet can do the same, so `;ship` can mean "fill this page from Shipping" and still stop on the preview. The snippet does not type the values itself.

The blind `{{key name="tab"}}` snippets stay as they are. They are still the right tool for a native app that has no DOM.

## Privacy

Profiles are names, email addresses, phone numbers and street addresses. They are treated as private.

- They stay on the machine: `library.json`, the user's private iCloud database, and (in phase 1) `chrome.storage.local` inside the extension. There is no Kudzu server and no analytics call.
- The extension's permissions are `storage`, `activeTab`, and `scripting`. It does not get a standing host permission to read every site. A scan runs when the user opens the popup or presses the shortcut.
- Fill runs only from the confirm button, and only for the rows left checked.
- Password, one-time code, and card fields are skipped even if a label would otherwise match.
- The phase 1 export file is plain JSON. It is the user's to save or delete. The popup says it will not update until they export again.

## Events and iframes

Setting `element.value = "..."` updates the DOM and often updates nothing else. React keeps its own tracker and listens for `input`. The filler uses the native value setter on `HTMLInputElement`, `HTMLTextAreaElement`, or `HTMLSelectElement`, resets React's value tracker when the node has one, then dispatches bubbling `input` and `change` events.

The scan and the fill are injected into every frame of the tab (`allFrames`). Each frame marks its own controls, matches, and writes. A frame the browser will not inject (a blocked cross-origin frame, or a closed shadow root) is skipped. Open shadow roots are walked. Marks are a `data-kudzu-field` attribute removed after the fill, so a second scan does not pile them up.

## Phase 1

Shipped with this design:

- Profile types, library storage, import merge, and iCloud meta sync, with tests.
- The matcher, with the Shopify checkout and an Arabic checkout as fixtures.
- Settings, Forms: create and edit profiles, including the Shipping section, custom fields, and an export button.
- A Chrome MV3 extension under `apps/extension`. It imports the export, scans the page, shows the preview, and fills on confirm. The popup states that the file is a stand-in for the live bridge.

The extension carries its own copy of the matcher so it can fill while the app is closed. `kudzu-core` is the spec. The extension tests cover the same Shopify and Arabic cases. Phase 2 should delete that copy and ask the app to match.

## Phase 2

- The localhost bridge: the app listens on `127.0.0.1` with a pairing token, and the extension fetches profiles when the popup opens. The export file remains as a fallback.
- A Safari Web Extension target around the same scripts.
- An app hotkey, and optionally a trigger snippet, that opens the extension preview.
- Selects that are not a native `<select>` (combobox and listbox widgets).
- A wider country and region alias table, if real checkouts need it beyond direct option text and the country codes phase 1 already maps.

## Try it locally

Desktop app, browser preview of the editor only:

```sh
cd apps/desktop
pnpm dev
```

Open `http://localhost:3000/?view=settings:forms`. Add a profile, fill a few fields, and use **Export for the extension**. That downloads `kudzu-form-profiles.json`.

The full Mac app (`pnpm tauri dev` from `apps/desktop`, or `pnpm dev:app` from the repo root) stores the same profiles in the library and syncs them when iCloud sync is on.

Chrome extension:

1. Open `chrome://extensions`.
2. Turn on Developer mode.
3. Choose **Load unpacked** and select the `apps/extension` folder.
4. After you pull a new build of the extension, click **Reload** on its card in `chrome://extensions`, then refresh the form tab.
5. Open the extension's popup and choose **Import a profile file**. That opens a tab. Choose `kudzu-form-profiles.json` there. The tab should say it imported the profile. The popup itself has no file picker, because Chrome closes the popup when a file dialog opens.
6. Visit a checkout (or `apps/extension/test/fixtures/checkout.html` served on localhost), open the popup or press the shortcut, and press **Fill**. The shortcut is Alt+Shift+K unless Chrome shows a different key at `chrome://extensions/shortcuts`.

The extension talks to Chrome only. It does not require the Kudzu process to be running in phase 1, and it will not see edits until you export and import again.

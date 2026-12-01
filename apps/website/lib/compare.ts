// Competitor details come from each vendor's own pages. Update `checked` and the rows together,
// and only add a row when it can be confirmed from a primary source.

export type Comparison = {
  slug: string;
  name: string;
  /** Search-facing page title. Says "alternative" because that's what people searching type. */
  seoTitle: string;
  /** When these details were last confirmed against the vendor's own pages. */
  checked: string;
  migration: string;
  summary: string;
  rows: { label: string; kudzu: string; other: string }[];
  chooseKudzu: string[];
  chooseOther: string[];
  moving: { title: string; steps: string[] };
  sources: { label: string; href: string }[];
};

export const comparisons: Comparison[] = [
  {
    slug: "espanso",
    name: "Espanso",
    seoTitle: "Espanso alternative for Mac: Kudzu vs Espanso",
    checked: "November 6, 2026",
    migration: "Kudzu finds your Espanso library and imports it.",
    summary:
      "Both are free and open source. Espanso is a cross-platform tool you configure in YAML files. Kudzu is a Mac app with a visual editor and clipboard history built in.",
    rows: [
      { label: "Price", kudzu: "Free", other: "Free" },
      { label: "License", kudzu: "MIT", other: "GPL-3.0" },
      { label: "Platforms", kudzu: "macOS 14 or later", other: "Windows, macOS, Linux" },
      {
        label: "How you edit snippets",
        kudzu: "A visual editor in the app",
        other: "YAML files in your config folder",
      },
      {
        label: "Scripts and shell commands",
        kudzu: "Not supported",
        other: "Supported",
      },
    ],
    chooseKudzu: [
      "You want a native-feeling Mac app instead of config files.",
      "You want clipboard history and text shortcuts in one place.",
      "You want iCloud sync between Macs without managing files yourself.",
    ],
    chooseOther: [
      "You also work on Windows or Linux.",
      "Your snippets run shell commands or scripts.",
      "You like keeping your configuration as text in version control.",
    ],
    moving: {
      title: "Moving from Espanso",
      steps: [
        "Install Kudzu. Onboarding detects your Espanso library and offers to import it, after taking a backup.",
        "Dates, clipboard variables, forms, and nested snippets carry over.",
        "Bold, italic, underline, links, and lists in markdown and HTML matches carry over too. Scripts are imported as plain text, with warnings so you can review them.",
        "Pause Espanso before you try your triggers, so both apps don’t expand the same one. Keep your Espanso files until you’re happy.",
      ],
    },
    sources: [
      { label: "Espanso: Getting started", href: "https://espanso.org/docs/get-started/" },
      { label: "Espanso on GitHub", href: "https://github.com/espanso/espanso" },
    ],
  },
  {
    slug: "textexpander",
    name: "TextExpander",
    seoTitle: "TextExpander alternative for Mac: Kudzu vs TextExpander",
    checked: "November 8, 2026",
    migration: "Kudzu imports your TextExpander groups, with fill-ins and formatting.",
    summary:
      "TextExpander is a long-running service that spans several platforms and offers team plans. Kudzu is a free, open-source Mac app with no account.",
    rows: [
      {
        label: "Price",
        kudzu: "Free",
        other:
          "Free plan with 5 active snippets. Pro is $6 and Business $12 per user a month, billed yearly",
      },
      {
        label: "Platforms",
        kudzu: "macOS 14 or later",
        other: "Mac, Windows, Chrome, iPhone, iPad, and Android in beta",
      },
      { label: "Sign-up", kudzu: "No account", other: "Plans start with a sign-up" },
      { label: "Source code", kudzu: "Open source (MIT)", other: "Proprietary" },
    ],
    chooseKudzu: [
      "You work on a Mac and want everything free, with no account.",
      "You want to read the code of an app that watches for your shortcuts.",
      "You want your snippets kept on your Mac and in your own iCloud.",
    ],
    chooseOther: [
      "You need your snippets on Windows, in Chrome, or on a phone or tablet.",
      "Your team shares snippets and needs admin features.",
    ],
    moving: {
      title: "Moving from TextExpander",
      steps: [
        "In TextExpander, export a group as a .textexpander file or as CSV.",
        "In Kudzu, open Settings → Backups & data, choose Import, and pick the file. Kudzu takes a backup first.",
        "Abbreviations, dates, the clipboard, fill-ins, pop-up menus, Tab and Return key presses, and nested snippets carry over. So do bold, italic, underline, links, and lists.",
        "AppleScript, JavaScript, and shell snippets are skipped, with a warning for each so you can review them.",
        "Pause TextExpander before you try your abbreviations, so both apps don’t expand the same one.",
      ],
    },
    sources: [
      { label: "TextExpander pricing", href: "https://textexpander.com/pricing" },
      { label: "TextExpander downloads", href: "https://textexpander.com/download" },
    ],
  },
  {
    slug: "raycast",
    name: "Raycast",
    seoTitle: "Raycast snippets alternative: Kudzu vs Raycast",
    checked: "November 8, 2026",
    migration: "Keep Raycast as your launcher. Hand the snippets to Kudzu.",
    summary:
      "Raycast is a launcher that does many things, and snippets and clipboard history are two of them. Kudzu does just those two, in a dedicated app.",
    rows: [
      {
        label: "Price",
        kudzu: "Free",
        other: "Snippets are free. Pro is $10 a month or $96 a year",
      },
      {
        label: "Clipboard history",
        kudzu: "Free. Keep it from 1 day to forever, up to 5,000 unpinned items",
        other: "3 months on the free plan, unlimited on Pro",
      },
      {
        label: "What it is",
        kudzu: "A dedicated text expander and clipboard manager",
        other: "A launcher with snippets, clipboard history, and much more",
      },
      { label: "Source code", kudzu: "Open source (MIT)", other: "Proprietary" },
    ],
    chooseKudzu: [
      "You want a focused app rather than a launcher you’d have to adopt.",
      "You want long clipboard history without paying for it.",
      "You want formatted snippets, per-app rules, and insights in one place.",
    ],
    chooseOther: [
      "You already live in Raycast and want everything in one launcher.",
      "You want its extensions and AI features.",
    ],
    moving: {
      title: "Moving from Raycast",
      steps: [
        "In Raycast, run Export Snippets to save them as a JSON file.",
        "In Kudzu, open Settings → Backups & data, choose Import, and pick the file. Your snippets arrive in a Raycast group with the same keywords.",
        "Dates, the clipboard, the cursor position, arguments, the selection, and nested snippets carry over. Anything Kudzu can’t express is kept as text, with a warning.",
        "Turn off Raycast’s snippet expansion so both apps don’t fire on the same keyword.",
      ],
    },
    sources: [
      { label: "Raycast pricing", href: "https://www.raycast.com/pricing" },
      { label: "Raycast snippets", href: "https://manual.raycast.com/snippets" },
    ],
  },
  // Maccy, checked December 1, 2026.
  // https://maccy.app : one job (copy history), macOS Sonoma 14+, MIT, "always be free",
  // stored on your computer, native macOS UI.
  // https://github.com/p0deje/Maccy README: MIT, menu-bar search, pin with Option-P so an item
  // stays at the top. No history-size figure is stated there, so this page does not invent one.
  // Kudzu: macOS 14 (tauri.conf.json minimumSystemVersion). Clipboard history is local, on by
  // default, unpinned cap 5_000, retention presets from 1 day to forever
  // (kudzu_core::clipboard, apps/desktop/lib/clipboard.ts). Snippets can sync via iCloud;
  // clipboard history does not (apps/website/app/docs/page.tsx). ImportSource has no Maccy importer.
  {
    slug: "maccy",
    name: "Maccy",
    seoTitle: "Maccy alternative for Mac: Kudzu vs Maccy",
    checked: "December 1, 2026",
    migration: "Kudzu adds typed shortcuts. Its clipboard history starts fresh on this Mac.",
    summary:
      "Both are free and open source, and both keep clipboard history on your Mac. Maccy does that one job. Kudzu also expands text you type.",
    rows: [
      { label: "Price", kudzu: "Free", other: "Free" },
      { label: "License", kudzu: "MIT", other: "MIT" },
      { label: "Platforms", kudzu: "macOS 14 or later", other: "macOS Sonoma 14 or later" },
      {
        label: "What it is",
        kudzu: "A text expander and a clipboard manager",
        other: "A clipboard manager. The site says it does one job: keep your copy history",
      },
      {
        label: "Typed shortcuts",
        kudzu: "Type a trigger and Kudzu inserts the snippet",
        other: "Not part of the app. Maccy keeps copy history",
      },
      {
        label: "Clipboard history",
        kudzu:
          "On this Mac. Unpinned items from 1 day to forever, up to 5,000. Pinned items stay. It does not sync",
        other: "On your computer. Search it from the menu bar, and pin items so they stay at the top",
      },
    ],
    chooseKudzu: [
      "You want typed shortcuts as well as clipboard history.",
      "You want a visual editor, with dates, forms, and groups.",
      "You want your snippets on your other Macs through your iCloud.",
    ],
    chooseOther: [
      "You only want clipboard history, in an app that does that one job.",
      "You want its native menu-bar window and keyboard search, and you do not need typed snippets.",
    ],
    moving: {
      title: "Moving from Maccy",
      steps: [
        "Kudzu does not import Maccy’s history. Clipboard history is on by default, so new copies are kept in Kudzu.",
        "For something you still need, copy it again and pin it in Kudzu, or save the text as a snippet.",
        "Quit Maccy when one history is enough. Until then, both apps can record the same copies.",
      ],
    },
    sources: [
      { label: "Maccy", href: "https://maccy.app/" },
      { label: "Maccy on GitHub", href: "https://github.com/p0deje/Maccy" },
    ],
  },
  // aText, checked December 1, 2026.
  // https://www.trankynam.com/atext/ : abbreviations become phrases; macOS and Windows; rich text;
  // "date time scripts, editable field, key stroke, scripting, mouse script"; sync via OneDrive,
  // Dropbox, Google Drive, iCloud Drive, or a shared folder, including multi-user collaboration.
  // Version listed there: 3.21 for macOS.
  // https://www.trankynam.com/atext/buy : personal $4.99 for one year (3 computers) or $29.99
  // lifetime (5 computers). Business is shown as "$29.99 | $14.99 | $9.99" (volume discount,
  // footnote on that page) and floating is $9.99 for one year. "Try the free trial or the free
  // version before you buy." The page does not say what the free version leaves out, so this
  // comparison does not guess.
  // https://www.trankynam.com/atext/changelog.mac : minimum macOS became 10.12 in 3.3. Later
  // entries on that page do not raise it. JSON export/import is "aText's format" (3.15.1).
  // https://www.trankynam.com/atext/doc/ : transfer is File → Save as a .atext file.
  // The Windows changelog mentions clipboard history. The Mac pages above do not, so this
  // comparison does not claim the Mac app has or lacks it.
  // Kudzu: ImportSource is Kudzu JSON, Espanso, Raycast, and TextExpander only. Templates cover
  // dates, fields, choices, and key presses (TEMPLATE_SYNTAX.md). They do not run scripts or
  // mouse actions. Formatted snippets can carry bold, links, lists, and images.
  {
    slug: "atext",
    name: "aText",
    seoTitle: "aText alternative for Mac: Kudzu vs aText",
    checked: "December 1, 2026",
    migration: "Rebuild the snippets you still type. Kudzu does not import aText files.",
    summary:
      "Both expand abbreviations into text you reuse. aText runs on Mac and Windows, with scripts and several ways to sync. Kudzu is a free, open-source Mac app with clipboard history built in.",
    rows: [
      {
        label: "Price",
        kudzu: "Free",
        other:
          "Personal is $4.99 for one year (3 computers) or $29.99 lifetime (5 computers). A free trial and a free version are offered first",
      },
      {
        label: "Platforms",
        kudzu: "macOS 14 or later",
        other: "Windows, and macOS 10.12 or later",
      },
      {
        label: "Scripts",
        kudzu: "Not supported. Dates, fill-in fields, and key presses are",
        other: "Date and time scripts, editable fields, key strokes, scripting, and mouse scripts",
      },
      {
        label: "Sync",
        kudzu: "Snippets through your iCloud. Clipboard history stays on this Mac",
        other:
          "OneDrive, Dropbox, Google Drive, iCloud Drive, or a shared folder, including with other people",
      },
    ],
    chooseKudzu: [
      "You want clipboard history in the same app, with no license to buy.",
      "You want to read the code of an app that watches for your shortcuts.",
      "You work on a Mac and want snippets in your own iCloud.",
    ],
    chooseOther: [
      "You also work on Windows.",
      "Your snippets run scripts or mouse actions.",
      "You want to sync through Dropbox, Google Drive, OneDrive, or a shared folder, including with other people.",
    ],
    moving: {
      title: "Moving from aText",
      steps: [
        "Kudzu does not import aText’s .atext files or aText’s own JSON. Copy the snippets you still use into the editor.",
        "Dates, fill-in fields, key presses, and formatted text (bold, links, lists, and images) can be rebuilt. Scripts and mouse actions cannot. Kudzu does not run them.",
        "Turn aText off before you try the same abbreviation, so both apps don’t expand it.",
      ],
    },
    sources: [
      { label: "aText", href: "https://www.trankynam.com/atext/" },
      { label: "aText licenses", href: "https://www.trankynam.com/atext/buy" },
      { label: "aText FAQ", href: "https://www.trankynam.com/atext/doc/" },
    ],
  },
  // Paste, checked December 1, 2026.
  // https://pasteapp.io : clipboard manager for Mac, iPhone, and iPad. "Everything you copy is
  // saved, with no limit." Pins for snippets, links, colors, and templates. Sync across those
  // devices. Suggestions "powered by Apple Intelligence, privately on your Mac." Connects
  // clipboard history to Claude, Codex, Cursor, and other AI tools, on the Mac, and you choose
  // what to share. "Your clipboard stays on your device and in your private iCloud. It never
  // touches our servers."
  // https://pasteapp.io/pricing : Personal $2.49/month or $29.99 billed annually. 7-day trial of
  // every feature. Lifetime is "pay once" (the page does not print a lifetime price in the FAQ).
  // "Prices are in USD excluding taxes and can vary across different countries and regions."
  // https://pasteapp.io/help/paste-on-mac : open with Shift-Command-V. History and pinboards sync
  // with iCloud. Settings → General → Keep History sets how long history is kept. Privacy rules
  // can ignore apps.
  // https://pasteapp.io/help/organize-with-pinboards : pinboards do not expire, and they can be
  // shared with other people.
  // https://pasteapp.io/help/quick-paste-with-numbered-shortcuts : Command-1 through Command-9
  // after Paste is open. "Paste does not currently support custom shortcuts for specific
  // snippets, but it’s something we have on our roadmap."
  // https://pasteapp.io/help/where-paste-stores-your-data : on each device, and in private iCloud
  // when sync is on. Not on Paste’s servers.
  // Kudzu clipboard history does not sync. There is no Paste importer.
  {
    slug: "paste",
    name: "Paste",
    seoTitle: "Paste alternative for Mac: Kudzu vs Paste",
    checked: "December 1, 2026",
    migration: "Keep Paste for iPhone and iPad. Typed shortcuts live in Kudzu.",
    summary:
      "Paste is a clipboard manager for Mac, iPhone, and iPad, and its history can sync through your iCloud. Kudzu is a free Mac app that adds typed text shortcuts, and keeps clipboard history on that Mac.",
    rows: [
      {
        label: "Price",
        kudzu: "Free",
        other:
          "Personal is $2.49 a month or $29.99 a year, after a 7-day trial. A lifetime plan is pay once. USD, before tax, and the price can vary by country",
      },
      {
        label: "Platforms",
        kudzu: "macOS 14 or later",
        other: "Mac, iPhone, and iPad",
      },
      {
        label: "Clipboard history",
        kudzu:
          "On this Mac. Unpinned items from 1 day to forever, up to 5,000. Pinned items stay. It does not sync",
        other:
          "On your devices, and in your private iCloud when sync is on. No item cap on the Paste site. You choose how long history is kept",
      },
      {
        label: "Reusable text",
        kudzu: "Type a trigger in any app. Snippets can include dates and fill-in forms",
        other:
          "Pinboards keep snippets, links, and templates. Paste them from the app. A shortcut for one saved snippet is not supported yet (on their roadmap)",
      },
    ],
    chooseKudzu: [
      "You want to type a short trigger instead of opening an app to paste.",
      "You want clipboard history and snippets with no subscription, and source you can read.",
      "You want clipboard history to stay on this Mac.",
    ],
    chooseOther: [
      "You want the same clipboard on your iPhone and iPad.",
      "You want pinboards you can share with other people.",
      "You want suggestions for the next paste, or a way to share clipboard context with AI tools on your Mac.",
    ],
    moving: {
      title: "Moving from Paste",
      steps: [
        "Kudzu does not import Paste’s history or pinboards. Save text you type often as a Kudzu snippet. Clipboard history is on by default, so new copies are kept in Kudzu.",
        "Paste on iPhone and iPad is unchanged. Kudzu runs on the Mac.",
        "Quit Paste on the Mac when you want one clipboard history there. Keep it if you still want those copies on your phone or iPad.",
      ],
    },
    sources: [
      { label: "Paste", href: "https://pasteapp.io/" },
      { label: "Paste pricing", href: "https://pasteapp.io/pricing" },
      { label: "Paste on Mac", href: "https://pasteapp.io/help/paste-on-mac" },
      {
        label: "Paste Quick Paste",
        href: "https://pasteapp.io/help/quick-paste-with-numbered-shortcuts",
      },
    ],
  },
];

export const switching = comparisons.map(({ slug, name, migration }) => ({
  slug,
  name,
  migration,
}));

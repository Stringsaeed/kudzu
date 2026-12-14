# Kudzu iOS

Native iOS Kudzu: a SwiftUI host app and a UIKit keyboard extension. They share snippets through an App Group file, and the host syncs with Mac Kudzu over CloudKit.

Lives at `apps/ios/` alongside `apps/desktop/` and `apps/website/`.

## Architecture

| Piece | Role |
| --- | --- |
| `Kudzu/` | SwiftUI host (snippet list/editor, Setup, sync status) |
| `KudzuKeyboard/` | UIKit keyboard (key plane, trigger expansion, header chips). No SwiftUI. |
| `Shared/` | `SnippetLibraryStore`, `KudzuPalette`, and `KudzuCloudSync` (host-only CloudKit) |
| `keyboard-core/` | Linux-runnable checks for layout, touches, and snippet decode. Not in the Xcode target. |
| App icon | `../desktop/design/app-icon/Kudzu.icon` (Icon Composer, shared with Mac) |
| App Group | `group.sh.saeed.kudzu.mobile` → `snippets.json` |
| CloudKit | Private DB `iCloud.sh.saeed.kudzu`, zone `Kudzu`, type `KudzuSnippet` |

The keyboard never talks to CloudKit; the host pulls/pushes, then writes the App Group file.

## IDs

- Host: `sh.saeed.kudzu.mobile`
- Keyboard: `sh.saeed.kudzu.mobile.keyboard`
- Team: `V3HN8HXZYK`

## Run

```sh
cd apps/ios
xcodegen generate   # regenerates Kudzu.xcodeproj from project.yml
open Kudzu.xcodeproj
# or:
xcodebuild -project Kudzu.xcodeproj -scheme Kudzu \
  -destination 'platform=iOS Simulator,id=<UDID>' build
```

Layout, touch handling, and snippet decode can be checked without a device:

```sh
cd apps/ios
swiftc -O KudzuKeyboard/Engine/*.swift Shared/SnippetLibraryStore.swift \
  keyboard-core/main.swift -o /tmp/kudzu-keyboard-tests
/tmp/kudzu-keyboard-tests
```

Sign in to iCloud on the simulator/device to exercise Mac ↔ phone sync. Without an account, Setup shows a no-account status and seeds local demo snippets for keyboard testing.

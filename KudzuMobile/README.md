# Kudzu Mobile

Native iOS Kudzu: SwiftUI host app + KeyboardKit keyboard extension, sharing snippets via App Group and syncing with Mac Kudzu over CloudKit.

## Architecture

| Piece | Role |
| --- | --- |
| `ios/Kudzu/` | SwiftUI host (snippet list/editor, Setup, sync status) |
| `ios/KudzuKeyboard/` | Custom keyboard (trigger expansion + header chips) |
| `ios/Shared/` | `SnippetLibraryStore` + `KudzuCloudSync` (host-only CloudKit) |
| App Group | `group.sh.saeed.kudzu.mobile` → `snippets.json` |
| CloudKit | Private DB `iCloud.sh.saeed.kudzu`, zone `Kudzu`, type `KudzuSnippet` |

The keyboard never talks to CloudKit; the host pulls/pushes, then writes the App Group file.

## IDs

- Host: `sh.saeed.kudzu.mobile`
- Keyboard: `sh.saeed.kudzu.mobile.keyboard`
- Team: `V3HN8HXZYK`

## Run

```sh
cd ios
xcodegen generate   # regenerates Kudzu.xcodeproj from project.yml
open Kudzu.xcodeproj
# or:
xcodebuild -project Kudzu.xcodeproj -scheme Kudzu \
  -destination 'platform=iOS Simulator,id=<UDID>' build
```

Sign in to iCloud on the simulator/device to exercise Mac ↔ phone sync. Without an account, Setup shows a no-account status and seeds local demo snippets for keyboard testing.

# Kudzu iOS (native)

SwiftUI host + KeyboardKit keyboard under `apps/ios/`. Regenerate the Xcode project after editing `project.yml`:

```sh
cd apps/ios && xcodegen generate
```

App icon is the shared Icon Composer document at `../desktop/design/app-icon/Kudzu.icon` (wired via `ASSETCATALOG_COMPILER_APPICON_NAME=Kudzu`). Do not reintroduce a separate website PNG AppIcon set.

Do not reintroduce Nitro UI / React Native for the iOS product path. Shared library + CloudKit live in `Shared/`. Keyboard stays App Group–only.

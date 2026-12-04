# Kudzu Mobile (native)

SwiftUI host + KeyboardKit keyboard. Regenerate the Xcode project after editing `ios/project.yml`:

```sh
cd ios && xcodegen generate
```

Do not reintroduce Nitro UI / React Native for the iOS product path. Shared library + CloudKit live in `ios/Shared/`. Keyboard stays App Group–only.

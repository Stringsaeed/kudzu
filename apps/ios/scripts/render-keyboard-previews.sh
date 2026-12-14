#!/bin/bash
# Renders the keyboard with the iOS simulator SDK and writes PNGs.
# The Kudzu scheme build does not run this. ios.yml calls it after xcodebuild.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/previews}"
mkdir -p "$OUT"

SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
if [ "$(uname -m)" = "arm64" ]; then
  TARGET="arm64-apple-ios17.0-simulator"
else
  TARGET="x86_64-apple-ios17.0-simulator"
fi

xcrun --sdk iphonesimulator swiftc \
  -sdk "$SDK" \
  -target "$TARGET" \
  -framework UIKit \
  -framework Foundation \
  -framework CoreGraphics \
  -D PREVIEW_TOOL \
  -parse-as-library \
  -o /tmp/KudzuKeyboardPreview \
  "$ROOT/Shared/KudzuPalette.swift" \
  "$ROOT/KudzuKeyboard/KudzuKeyCap.swift" \
  "$ROOT/KudzuKeyboard/KudzuKeyChrome.swift" \
  "$ROOT/KudzuKeyboard/KudzuKeyFeedback.swift" \
  "$ROOT/KudzuKeyboard/KudzuKeyPlaneView.swift" \
  "$ROOT/KudzuKeyboard/KudzuSnippetPanel.swift" \
  "$ROOT/KudzuKeyboard/KudzuKeyboardPreview.swift" \
  "$ROOT/Shared/SnippetLibraryStore.swift" \
  "$ROOT/KudzuKeyboard/Engine/KudzuGeometry.swift" \
  "$ROOT/KudzuKeyboard/Engine/KudzuKeyboardLayout.swift" \
  "$ROOT/KudzuKeyboard/Engine/KudzuTouchSession.swift"

APP="/tmp/KudzuKeyboardPreview.app"
rm -rf "$APP"
mkdir -p "$APP"
cp /tmp/KudzuKeyboardPreview "$APP/KudzuKeyboardPreview"
cp "$ROOT/scripts/PreviewInfo.plist" "$APP/Info.plist"
codesign --force --sign - "$APP"

UDID="$(
  xcrun simctl list devices available |
    sed -n 's/.*iPhone.*(\([0-9A-Fa-f-]\{36\}\)).*/\1/p' |
    head -1 || true
)"
if [ -z "$UDID" ]; then
  echo "no iPhone simulator" >&2
  exit 1
fi

xcrun simctl boot "$UDID" || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl install "$UDID" "$APP"
# --console blocks until the process exits. The app writes PNGs and exits.
set +e
xcrun simctl launch --console --terminate-running-process "$UDID" sh.saeed.kudzu.keyboard-preview
echo "launch status $?"
set -e
CONTAINER="$(xcrun simctl get_app_container "$UDID" sh.saeed.kudzu.keyboard-preview data)"
echo "container $CONTAINER"
find "$CONTAINER" -type f -print
if [ -f "$CONTAINER/preview-log.txt" ]; then
  echo "---- preview log ----"
  cat "$CONTAINER/preview-log.txt"
fi
mkdir -p "$OUT"
find "$CONTAINER" -name '*.png' -exec cp {} "$OUT/" \;

shopt -s nullglob
files=("$OUT"/*.png)
if [ "${#files[@]}" -lt 8 ]; then
  echo "preview pngs missing in $OUT" >&2
  crash="$(find "$HOME/Library/Logs/DiagnosticReports" -name '*KudzuKeyboard*' -mmin -30 2>/dev/null | head -1 || true)"
  if [ -n "$crash" ]; then
    echo "---- crash $crash ----"
    tail -n 60 "$crash"
  fi
  exit 1
fi
ls -l "$OUT"

#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -x "$HOME/fvm/default/bin/flutter" ]]; then export PATH="$HOME/fvm/default/bin:$PATH"; fi
app="$PWD/build/macos/Build/Products/Release/DiskWisp.app"
pkill -f "^$app/Contents/MacOS/DiskWisp" || true
flutter build macos --release
if ! codesign --verify --deep --strict "$app" 2>/dev/null; then
  codesign --force --sign - "$app/Contents/Frameworks/App.framework"
  codesign --force --sign - --preserve-metadata=entitlements "$app"
  codesign --verify --deep --strict "$app"
fi
case "${1:-run}" in
  --debug) lldb -- "$app/Contents/MacOS/DiskWisp" ;;
  --logs|--telemetry) open -n "$app"; /usr/bin/log stream --predicate 'process == "DiskWisp"' ;;
  --verify) open -n "$app"; sleep 2; pgrep -x DiskWisp ;;
  run) open -n "$app" ;;
  *) exit 2 ;;
esac

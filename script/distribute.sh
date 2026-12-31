#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ -x "$HOME/fvm/default/bin/flutter" ]]; then export PATH="$HOME/fvm/default/bin:$PATH"; fi
: "${DEVELOPER_ID:?需要 Developer ID Application 签名身份}"
: "${NOTARY_PROFILE:?需要已保存的 notarytool 钥匙串配置名称}"
[[ "$DEVELOPER_ID" == "Developer ID Application: "* ]] || exit 1
security find-identity -v -p codesigning | grep -Fq "\"$DEVELOPER_ID\""
flutter build macos --release
out="$(mktemp -d "$PWD/dist-release.XXXXXX")"
app="$out/DiskWisp.app"
ditto build/macos/Build/Products/Release/DiskWisp.app "$app"
for framework in "$app"/Contents/Frameworks/*.framework; do
  codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$framework"
done
codesign --force --options runtime --timestamp --sign "$DEVELOPER_ID" "$app"
codesign --verify --deep --strict "$app"
ditto -c -k --keepParent "$app" "$out/submit.zip"
xcrun notarytool submit "$out/submit.zip" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$app"
xcrun stapler validate "$app"
spctl --assess --type execute --verbose "$app"
ditto -c -k --keepParent "$app" "$out/DiskWisp.zip"
shasum -a 256 "$out/DiskWisp.zip"

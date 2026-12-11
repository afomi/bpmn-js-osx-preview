#!/bin/bash
# Build, sign, notarize and staple BPMN Preview, then zip it for download.
#
# Needs a "Developer ID Application" certificate in the login keychain and a notarytool
# keychain profile, made once with:
#   xcrun notarytool store-credentials bpmn-preview-notary --team-id <TEAM_ID>
#
# Settings (environment):
#   TEAM_ID         Apple developer team (default: J7BG69RNMA)
#   NOTARY_PROFILE  notarytool keychain profile (default: bpmn-preview-notary)
#   SKIP_NOTARIZE=1 build, sign and check only; writes build/release/BPMN-Preview-<version>-unnotarized.zip
#
# Every stage checks its result rather than trusting an exit code, and the script
# ends by printing the zip path and its SHA-256 only if every check passed.
# Zips are made in build/release/stage and reach dist/ only after the last check.
set -euo pipefail
cd "$(dirname "$0")/.."

team="${TEAM_ID:-J7BG69RNMA}"
profile="${NOTARY_PROFILE:-bpmn-preview-notary}"
version="$(node -p 'require("./package.json").version')"
products="build/release/Build/Products/Release"
app="$products/BPMN Preview.app"
appex="$app/Contents/PlugIns/BPMNQuickLook.appex"
stage="build/release/stage"
staged="$stage/BPMN-Preview-$version.zip"
zip="dist/BPMN-Preview-$version.zip"

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }

identities="$(security find-identity -v -p codesigning)"
grep -q "Developer ID Application: .*($team)" <<<"$identities" \
  || fail "no Developer ID Application certificate for team $team in the keychain"
if [[ "${SKIP_NOTARIZE:-}" != 1 ]]; then
  xcrun notarytool history --keychain-profile "$profile" >/dev/null 2>&1 \
    || fail "no notarytool profile \"$profile\"; run: xcrun notarytool store-credentials $profile --team-id $team"
fi

# Build and sign.
npm run assets
python3 scripts/generate-project.py
rm -rf build/release
xcodebuild -quiet -project BPMNPreview.xcodeproj -scheme BPMNPreview -configuration Release \
  -derivedDataPath build/release \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" DEVELOPMENT_TEAM="$team" \
  OTHER_CODE_SIGN_FLAGS=--timestamp CODE_SIGN_INJECT_BASE_ENTITLEMENTS=NO build
[[ -x "$app/Contents/MacOS/BPMN Preview" && -d "$appex" ]] || fail "build did not produce the app and its extension"
for binary in "$app/Contents/MacOS/BPMN Preview" "$appex/Contents/MacOS/BPMNQuickLook"; do
  archs="$(lipo -archs "$binary")"
  [[ "$archs" == *arm64* && "$archs" == *x86_64* ]] || fail "$binary is not universal (has: $archs)"
done
pass "universal build (arm64 and x86_64)"
for bundle in "$app" "$appex"; do
  for key in CFBundleShortVersionString CFBundleVersion; do
    found="$(/usr/libexec/PlistBuddy -c "Print :$key" "$bundle/Contents/Info.plist")"
    [[ "$found" == "$version" ]] || fail "$bundle has $key $found, but package.json says $version"
  done
done
pass "app and extension report version $version"
cmp -s LICENSE "$app/Contents/Resources/LICENSE" || fail "the app does not carry the project LICENSE"
[[ -f "$app/Contents/Resources/Viewer/vendor/LICENSE.bpmn-js" ]] || fail "the app does not carry the bpmn-js license"
pass "app carries the project and bpmn-js licenses"
cmp -s Resources/Icon/AppIcon.icns "$app/Contents/Resources/AppIcon.icns" || fail "the app does not carry its icon"
pass "app carries its icon"

# Check the signatures.
codesign --verify --deep --strict "$app" || fail "signature does not verify"
for bundle in "$app" "$appex"; do
  details="$(codesign -dvvv "$bundle" 2>&1)"
  grep -q "Authority=Developer ID Application: .*($team)" <<<"$details" || fail "$bundle is not signed with Developer ID"
  grep -q "^Timestamp=" <<<"$details" || fail "$bundle has no secure timestamp"
  grep -q "flags=.*runtime" <<<"$details" || fail "$bundle lacks the hardened runtime"
  entitlements="$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)"
  grep -q com.apple.security.app-sandbox <<<"$entitlements" || fail "$bundle is not sandboxed"
  grep -q com.apple.security.network.client <<<"$entitlements" || fail "$bundle lacks the network entitlement the web view needs"
  ! grep -q com.apple.security.get-task-allow <<<"$entitlements" || fail "$bundle allows debugging (get-task-allow)"
done
pass "app and extension signed with Developer ID, timestamped, hardened and sandboxed"

rm -rf "$stage"
mkdir -p "$stage"
if [[ "${SKIP_NOTARIZE:-}" == 1 ]]; then
  check="build/release/BPMN-Preview-$version-unnotarized.zip"
  ditto -c -k --keepParent "$app" "$check"
  [[ -s "$check" ]] || fail "did not write $check"
  echo "Not notarized (SKIP_NOTARIZE=1): $check is for local checks only."
  exit 0
fi

# Notarize. notarytool can exit 0 with a status of Invalid, so read the status itself.
ditto -c -k --keepParent "$app" "$staged"
result="$(xcrun notarytool submit "$staged" --keychain-profile "$profile" --wait --output-format json)"
status="$(node -pe 'JSON.parse(require("fs").readFileSync(0, "utf8")).status' <<<"$result")"
submission="$(node -pe 'JSON.parse(require("fs").readFileSync(0, "utf8")).id' <<<"$result")"
if [[ "$status" != Accepted ]]; then
  xcrun notarytool log "$submission" --keychain-profile "$profile" >&2 || true
  fail "notarization status is \"$status\" (submission $submission)"
fi
pass "notarized (submission $submission)"

# Staple, then zip the stapled app for download.
xcrun stapler staple "$app"
xcrun stapler validate "$app" >/dev/null || fail "ticket is not stapled"
assessment="$(spctl -a -vv -t exec "$app" 2>&1)" || fail "Gatekeeper rejects the app: $assessment"
grep -q "source=Notarized Developer ID" <<<"$assessment" || fail "Gatekeeper does not accept the app as notarized"
pass "stapled and accepted by Gatekeeper"

# Zip the stapled app, unpack it as a download would arrive, and check that copy.
ditto -c -k --keepParent "$app" "$staged"
unpacked="$stage/unpacked"
ditto -x -k "$staged" "$unpacked"
codesign --verify --deep --strict "$unpacked/BPMN Preview.app" || fail "the zipped app's signature does not verify"
xcrun stapler validate "$unpacked/BPMN Preview.app" >/dev/null || fail "the zipped app lost its ticket"
rm -rf "$unpacked"  # a leftover copy would register with Launch Services alongside the installed app
pass "zipped app verifies and keeps its ticket"

mkdir -p dist
mv -f "$staged" "$zip"
echo "Release: $zip"
shasum -a 256 "$zip"

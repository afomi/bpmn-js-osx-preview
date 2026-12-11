#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/NativeSmoke.app"
rm -rf "$app"  # start clean, so a file removed from the viewer can't linger in the test bundle
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp -R Resources/Viewer "$app/Contents/Resources/"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>com.afomi.bpmn-js-osx-preview.native-smoke</string>
<key>CFBundleExecutable</key><string>NativeSmoke</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
xcrun swiftc -swift-version 5 -module-cache-path build/ModuleCache.noindex \
  Sources/Shared/DiagramViewController.swift Sources/Preview/PreviewViewController.swift \
  tests/NativeSmoke.swift -o "$app/Contents/MacOS/NativeSmoke"
"$app/Contents/MacOS/NativeSmoke" "$PWD/examples/hello.bpmn" "$@"

#!/bin/zsh
# Builds Tutor.app (release) next to this script.
# Usage: ./bundle.sh            then: open Tutor.app --args --root /path/to/project
set -euo pipefail
cd "${0:A:h}"
# Use Xcode's SDK: the Command Line Tools one may be missing or old, and AppKit
# only uses the Liquid Glass design for apps linked against SDK 26+.
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
swift build -c release
APP=Tutor.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Tutor "$APP/Contents/MacOS/Tutor"
# Package resources (e.g. HighlightSwift's highlight.js) live in SwiftPM .bundle folders.
mkdir -p "$APP/Contents/Resources"
for b in .build/release/*.bundle(N); do cp -R "$b" "$APP/Contents/Resources/"; done
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>Tutor</string>
  <key>CFBundleIdentifier</key><string>local.socratic.tutor</string>
  <key>CFBundleExecutable</key><string>Tutor</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
sdk=$(otool -l "$APP/Contents/MacOS/Tutor" | awk '/LC_BUILD_VERSION/{f=1} f && $1=="sdk"{print $2; exit}')
echo "Built $PWD/$APP (SDK $sdk)"

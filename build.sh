#!/bin/bash
# Builds build/BabyTyper.app. Needs only Apple's Command Line Tools.
# Does nothing if the app is already up to date, because every new build loses its macOS permission.
set -euo pipefail
cd "$(dirname "$0")"

app="build/BabyTyper.app"
archs=("$(uname -m)")
# package.sh passes a folder, to get an app for both Apple Silicon and Intel there instead.
if [ $# -gt 0 ]; then
  app="$1/BabyTyper.app"
  archs=(arm64 x86_64)
fi
binary="$app/Contents/MacOS/BabyTyper"
if [ -x "$binary" ] && [ -z "$(find Sources Icon/AppIcon.icns build.sh -type f -newer "$binary")" ] && codesign -v "$app" 2>/dev/null; then
  echo "$app is already up to date"
  exit 0
fi

rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Icon/AppIcon.icns "$app/Contents/Resources/"

slices="$(mktemp -d)"
trap 'rm -rf "$slices"' EXIT
pids=()
for arch in "${archs[@]}"; do
  swiftc -O -swift-version 5 -target "$arch-apple-macosx14.0" Sources/*.swift -o "$slices/$arch" &
  pids+=($!)
done
for pid in "${pids[@]}"; do wait "$pid"; done
lipo -create "$slices"/* -output "$binary"

cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>local.babytyper</string>
  <key>CFBundleName</key><string>BabyTyper</string>
  <key>CFBundleExecutable</key><string>BabyTyper</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.6</string>
  <key>CFBundleVersion</key><string>7</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST

codesign --force --sign - "$app"
echo "Built $app"
if [ $# -gt 0 ]; then exit 0; fi
echo "This is a new build, so macOS needs your permission again. If you allowed an earlier build, first run:"
echo "  tccutil reset Accessibility local.babytyper"

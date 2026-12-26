#!/bin/bash
# Makes build/BabyTyper.dmg to share. Runs on Apple Silicon and Intel Macs.
# Leaves no second copy of the app behind, so only the installed one shows up in searches.
set -euo pipefail
cd "$(dirname "$0")"

dmg="build/BabyTyper.dmg"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir -p build
./build.sh "$work"
ln -s /Applications "$work/Applications"
cp "How to install.txt" "$work/"
hdiutil create -quiet -volname BabyTyper -srcfolder "$work" -format UDZO -ov "$dmg"
echo "Built $dmg"

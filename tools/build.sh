#!/bin/bash
# Builds the apps for Mac, Windows and Linux. Usage: tools/build.sh OUT-FOLDER [test-url]
# GODOT is the Godot 4.6.3 program for Linux, with its export templates installed.
# With a test-url it builds an old version that updates itself from there, for tools/test_update_mac.sh and tools/test_update.py.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p "$1"
out=$(realpath "$1")
copy=$(mktemp -d)
export TMPDIR="$copy"
trap 'rm -rf "$copy"' EXIT
mkdir "$copy/app" "$copy/Windows" "$copy/Linux"
tar -c --exclude=.git --exclude=.godot --exclude=build . | tar -x -C "$copy/app"
cd "$copy/app"
if [ -n "${2:-}" ]; then
	sed -i "s|^config/version=.*|config/version=\"0.0.1\"|; s|^run/main_scene=.*|run/main_scene=\"res://tests/update_self.tscn\"|; s|^repository=.*|repository=\"test/app\"\napi=\"$2\"\nsite=\"$2\"|" project.godot
	sed -i 's|^exclude_filter=.*|exclude_filter=""|; s|^application/short_version=.*|application/short_version="0.0.1"|; s|^application/version=.*|application/version="0.0.1"|' export_presets.cfg
fi
# Godot itself crashes here now and then while importing. Trying again carries on from there, and the exports fail if anything is still missing.
"$GODOT" --headless --path . --import || "$GODOT" --headless --path . --import
# One at a time: two at once can make signing fail.
"$GODOT" --headless --path . --export-release macOS "$out/Bridge-Scorer-Mac.zip" 2>&1 | tee "$copy/export.log"
# Godot only warns when signing fails, and macOS won't open an app that isn't signed.
! grep -q "Code Signing:.*failed" "$copy/export.log"
"$GODOT" --headless --path . --export-release Windows "$copy/Windows/Bridge Scorer.exe"
"$GODOT" --headless --path . --export-release Linux "$copy/Linux/Bridge Scorer"
chmod 755 "$copy/Linux/Bridge Scorer"
rm -f "$out/Bridge-Scorer-Windows.zip" "$out/Bridge-Scorer-Linux.zip"
(cd "$copy/Windows" && zip -q "$out/Bridge-Scorer-Windows.zip" "Bridge Scorer.exe")
(cd "$copy/Linux" && zip -q "$out/Bridge-Scorer-Linux.zip" "Bridge Scorer")
for z in Mac Windows Linux; do unzip -tq "$out/Bridge-Scorer-$z.zip"; done

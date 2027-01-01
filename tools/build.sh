#!/bin/bash
# Builds the Mac app. Usage: tools/build.sh OUT.zip [test-url]
# GODOT is the Godot 4.6.3 program, with its export templates installed.
# With a test-url it builds an old version that updates itself from there, for tools/test_update_mac.sh.
set -euo pipefail
cd "$(dirname "$0")/.."
out=$(realpath -m "$1")
mkdir -p "$(dirname "$out")"
copy=$(mktemp -d)
export TMPDIR="$copy"
trap 'rm -rf "$copy"' EXIT
tar -c --exclude=.git --exclude=.godot --exclude=build . | tar -x -C "$copy"
cd "$copy"
if [ -n "${2:-}" ]; then
	sed -i "s|^config/version=.*|config/version=\"0.0.1\"|; s|^run/main_scene=.*|run/main_scene=\"res://tests/update_mac.tscn\"|; s|^repository=.*|repository=\"test/app\"\napi=\"$2\"\nsite=\"$2\"|" project.godot
	sed -i 's|^exclude_filter=.*|exclude_filter=""|; s|^application/short_version=.*|application/short_version="0.0.1"|; s|^application/version=.*|application/version="0.0.1"|' export_presets.cfg
fi
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release macOS "$out" 2>&1 | tee "$copy/export.log"
# Godot only warns when signing fails, and macOS won't open an app that isn't signed. Two builds at once cause that.
! grep -q "Code Signing:.*failed" "$copy/export.log"
unzip -tq "$out"

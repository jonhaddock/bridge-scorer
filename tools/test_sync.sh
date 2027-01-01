#!/bin/bash
# Checks syncing against Firebase's own emulators, on this computer. Nothing reaches the internet or a real project.
# Needs Node and Java 25: npm install -g firebase-tools. GODOT is the Godot 4.6.3 program.
set -euo pipefail
cd "$(dirname "$0")/.."
here=$PWD
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
"$GODOT" --headless --path . res://tests/sync_check.tscn -- rules | sed -n '/^rules_version/,$p' > "$dir/firestore.rules"
cat > "$dir/firebase.json" <<J
{"firestore": {"rules": "firestore.rules"},
"emulators": {"auth": {"port": 9099, "host": "127.0.0.1"}, "firestore": {"port": 8085, "host": "127.0.0.1"}, "ui": {"enabled": false}}}
J
cd "$dir"
"${FIREBASE:-firebase}" emulators:exec --project demo-bridge --only auth,firestore "'$GODOT' --headless --path '$here' res://tests/sync_check.tscn"

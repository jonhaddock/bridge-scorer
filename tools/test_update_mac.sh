#!/bin/bash
# On a Mac: installs the old test version, lets it update itself to the new one, and checks that the new one opens.
# Usage: tools/test_update_mac.sh OLD.zip NEW.zip PORT
set -euo pipefail
old=$1 new=$2 port=$3
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' "$(dirname "$0")/../project.godot")
app="/Applications/Bridge Scorer.app"
data="$HOME/Library/Application Support/Godot/app_userdata/Bridge Scorer"
[ -e "$app" ] && { echo "Bridge Scorer is already installed here, so this test won't touch it."; exit 1; }
web=$(mktemp -d)
file="$web/test/app/releases/download/v$version"
mkdir -p "$file" "$web/repos/test/app/releases"
cp "$new" "$file/Bridge-Scorer-Mac.zip"
cat > "$web/repos/test/app/releases/latest" <<J
{"tag_name": "v$version", "body": "Test", "assets": [{"name": "Bridge-Scorer-Mac.zip", "size": $(stat -f %z "$new"),
"digest": "sha256:$(shasum -a 256 "$new" | cut -d' ' -f1)",
"browser_download_url": "http://127.0.0.1:$port/test/app/releases/download/v$version/Bridge-Scorer-Mac.zip"}]}
J
python3 -m http.server "$port" --bind 127.0.0.1 --directory "$web" & server=$!
trap 'kill $server; pkill -f "$app" || true; rm -rf "$web" "$app"' EXIT
ditto -x -k "$old" /Applications
open "$app"
installed() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$app/Contents/Info.plist" 2>/dev/null || true; }
for _ in $(seq 60); do
	if [ "$(installed)" = "$version" ] && pgrep -f "$app/Contents/MacOS" >/dev/null; then
		sleep 8 # long enough to see that it stays open and clears up
		pgrep -fl "$app/Contents/MacOS"
		codesign --verify --deep --strict "$app"
		[ ! -e "$data/updates" ] || { echo "The old version was not cleared away"; exit 1; }
		echo "Updated to $version, and it opened."
		pkill -f "$app/Contents/MacOS" || true
		"$app/Contents/MacOS/"* & running=$!
		sleep 8
		kill -INT $running # Godot closes the app as usual
		wait $running || { echo "It crashed while closing."; exit 1; }
		echo "It closed without crashing."
		exit 0
	fi
	sleep 1
done
echo "It did not update. Installed: $(installed)"
cat "$data/update-problem.txt" "$data/logs/godot.log" 2>/dev/null || true
exit 1

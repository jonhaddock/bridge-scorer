data="$HOME/Library/Application Support/Godot/app_userdata/Bridge Scorer"
new=build/0e39f34.zip; web=$(mktemp -d); f=$web/test/app/releases/download/v0.10
mkdir -p $f $web/repos/test/app/releases; cp $new $f/Bridge-Scorer-Mac.zip
cat > $web/repos/test/app/releases/latest <<J
{"tag_name": "v0.10", "body": "Test", "assets": [{"name": "Bridge-Scorer-Mac.zip", "size": $(stat -f %z $new), "digest": "sha256:$(shasum -a 256 $new | cut -d' ' -f1)", "browser_download_url": "http://127.0.0.1:8765/test/app/releases/download/v0.10/Bridge-Scorer-Mac.zip"}]}
J
python3 -m http.server 8765 --bind 127.0.0.1 --directory $web >/dev/null 2>&1 & server=$!
sleep 1
ver() { /usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$1/Contents/Info.plist"; }
go() { # build mode updates
	rm -rf "$data" /tmp/app; mkdir -p "$data/data" /tmp/app; ditto -x -k build/$1.zip /tmp/app
	echo "$2" | sed 's/quit-/quit /' > "$data/drive.txt"; echo "{\"updates\":\"$3\"}" > "$data/data/settings.json"
	app="/tmp/app/Bridge Scorer.app"; bin=$(ls "$app"/Contents/MacOS/*)
	"$bin" > /tmp/out.txt 2>&1 & pid=$!
	[ $2 = signal ] && { rm "$data/drive.txt"; sleep 8; kill -INT $pid; }
	wait $pid; echo "RESULT $1 $2 exit $? version now $(ver "$app") score files: $(grep -l '1NTN=' "$data"/data/events/*.json 2>/dev/null | wc -l)"
	grep "DRIVER\|ERR\|terminating" /tmp/out.txt | tail -6
}
for v in 74bc830 0e39f34; do
	for m in typed menu signal quit-1; do go $v $m off; done
	go $v-old onquit auto
	# the version it put in place opens and closes, with the data intact
	"$bin" > /tmp/out.txt 2>&1 & pid=$!; sleep 8; kill -INT $pid; wait $pid; echo "RESULT $v then reopened: exit $? score files: $(grep -l '1NTN=' "$data"/data/events/*.json | wc -l) left over: $(ls "$data/updates" 2>/dev/null | wc -l)"
	go $v-old restart auto
	sleep 10; n=$(pgrep -f "/tmp/app/Bridge Scorer.app" | wc -l); echo "RESULT $v restarted: running $n"; p=$(pgrep -f "/tmp/app/Bridge Scorer.app/Contents/MacOS"); [ -n "$p" ] && kill $p; sleep 1
done
kill $server

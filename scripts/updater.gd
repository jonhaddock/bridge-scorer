extends Node
## Looks for a newer release on GitHub, downloads it and puts it in place of this app.
## The repository is set in project.godot under [updates], as owner/name. It has to be public.
## What Store.data.updates means:
##   ask    look at each start, and ask before downloading
##   auto   look at each start, download quietly, and install when the app is closed
##   off    only look when asked to

signal changed
signal offer ## a new version was found at the start, and the user should be asked about it

enum {IDLE, CHECKING, CURRENT, AVAILABLE, DOWNLOADING, UNPACKING, READY, FAILED}

const PRODUCT := "Bridge Scorer"
const BUNDLE_ID := "org.bridgescorer.app"

## Which heading of the README helps with each screen, as GitHub writes it in a link.
const HELP := {"events": "score-an-event", "event": "score-an-event", "members": "score-an-event", "season": "seasons",
	"movements": "movements", "import": "import-a-movement-from-a-csv-file", "data": "your-data", "about": "updates",
	"settings": "cloud-sync-with-firebase", "rules": "access-rules", "trouble": "if-something-goes-wrong"}

var state := IDLE
var problem := ""
var latest := {} # version, notes, page, url, size, sha256
var repository: String = ProjectSettings.get_setting("updates/repository", "")
var api: String = ProjectSettings.get_setting("updates/api", "https://api.github.com") # changed only by tools/build.sh, to test updating
var site: String = ProjectSettings.get_setting("updates/site", "https://github.com")
var work := ProjectSettings.globalize_path("user://updates")
## The download for this kind of computer. tools/build.sh makes one of each.
var asset := "Bridge-Scorer-%s.zip" % {"macOS": "Mac", "Windows": "Windows"}.get(OS.get_name(), "Linux")
var mac := OS.get_name() == "macOS"
## What an update replaces: the .app on a Mac, or the program file elsewhere. "" when run from Godot.
var bundle := _bundle()
var _http: HTTPRequest

func version() -> String:
	return ProjectSettings.get_setting("application/config/version")

func help(about: String) -> void:
	OS.shell_open("%s/%s/blob/main/README.md#%s" % [site, repository, HELP[about]])

## Called once the window is up.
func start() -> void:
	_tidy()
	if Store.data.updates == "off" or repository == "" or OS.has_feature("editor"):
		return
	await check()
	if state != AVAILABLE:
		if state == FAILED: # often just no internet, and nobody asked
			_become(IDLE)
	elif Store.data.updates == "auto" and blocked() == "":
		await download()
	elif latest.version != Store.data.skip_update:
		offer.emit()

## Removes the last download and the version it replaced, unless that is what is running.
func _tidy() -> void:
	if DirAccess.dir_exists_absolute(work) and not bundle.begins_with(work):
		_clear(work)
	if bundle != "" and not mac:
		for left in [bundle + ".new", bundle + ".old"]:
			if FileAccess.file_exists(left):
				DirAccess.remove_absolute(left)

func _clear(dir: String) -> void:
	if mac:
		OS.execute("/bin/rm", ["-rf", dir])
		return
	for d in DirAccess.get_directories_at(dir):
		_clear(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)

func check() -> void:
	if state in [CHECKING, DOWNLOADING, UNPACKING, READY]:
		return
	if repository == "":
		_fail("This copy of the app doesn't know where its updates are kept.")
		return
	_become(CHECKING)
	var r := await _fetch(api + "/repos/%s/releases/latest" % repository, "", 20.0)
	if r.code == 404:
		_fail("No version has been published for download yet.")
	elif r.code in [403, 429]:
		_fail("GitHub is busy. Try again in an hour.")
	elif r.code != 200:
		_fail("GitHub couldn't be reached. Check the internet connection, then try again.")
	else:
		var found := read_release(r.body.get_string_from_utf8())
		if found.is_empty():
			_fail("The latest version on GitHub has no download that this copy of the app can use.")
		else:
			latest = found
			_become(AVAILABLE if newer(found.version, version()) else CURRENT)

## Picks what is needed out of GitHub's answer. Returns {} if the release can't be used.
func read_release(text: String) -> Dictionary:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return {}
	var d: Dictionary = json.data
	var v := str(d.get("tag_name", "")).trim_prefix("v")
	if not _is_version(v) or not d.get("assets") is Array:
		return {}
	for a in d.assets:
		if a is Dictionary and a.get("name") == asset:
			var url := str(a.get("browser_download_url", ""))
			var digest := str(a.get("digest", ""))
			if not url.begins_with("%s/%s/releases/download/" % [site, repository]) or not digest.begins_with("sha256:"):
				return {}
			var notes = d.get("body")
			return {"version": v, "notes": notes.strip_edges() if notes is String else "", "url": url,
				"page": "%s/%s/releases/latest" % [site, repository], "size": int(a.get("size", 0)), "sha256": digest.trim_prefix("sha256:")}
	return {}

func _is_version(v: String) -> bool:
	return v != "" and Array(v.split(".")).all(func(x): return x.is_valid_int() and not x.begins_with("-"))

## Compares number by number, so 0.10 is newer than 0.9.
func newer(a: String, b: String) -> bool:
	var x := a.split(".")
	var y := b.split(".")
	for i in maxi(x.size(), y.size()):
		var p := int(x[i]) if i < x.size() else 0
		var q := int(y[i]) if i < y.size() else 0
		if p != q:
			return p > q
	return false

## Why this copy can't replace itself, or "".
func blocked() -> String:
	if bundle == "":
		return "This copy is running from Godot, so it can't replace itself."
	if "/AppTranslocation/" in bundle: # where macOS runs a download that was never moved
		return "To update from inside the app, first drag Bridge Scorer into your Applications folder and open it from there."
	if OS.get_name() == "Windows" and "/AppData/Local/Temp/" in bundle: # where a program opened inside a zip runs
		return "To update from inside the app, first take Bridge Scorer out of the zip file (right-click it, then Extract All) and open it from there."
	if not mac and not _can_write(bundle.get_base_dir()):
		return "Bridge Scorer isn't allowed to change the folder it is in, so it can't replace itself. Move it to a folder of your own, or download the new version from GitHub."
	return ""

func _can_write(dir: String) -> bool:
	var probe := dir.path_join(".bridge-scorer-%d" % OS.get_process_id())
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		return false
	f.close()
	return DirAccess.remove_absolute(probe) == OK

func _bundle() -> String:
	if OS.has_feature("editor"):
		return ""
	if not mac:
		return OS.get_executable_path()
	var app := OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
	return app if app.ends_with(".app") else ""

func download() -> void:
	if state in [DOWNLOADING, UNPACKING, READY]:
		return
	_become(DOWNLOADING)
	_clear(work)
	DirAccess.make_dir_recursive_absolute(work)
	var zip := work.path_join(asset)
	var r := await _fetch(latest.url, zip, 0.0)
	if r.code != 200:
		_fail("The download didn't finish. Check the internet connection, then try again.")
		return
	_become(UNPACKING)
	var t := Thread.new()
	t.start(_unpack.bind(zip, work.path_join("new"), latest.sha256))
	while t.is_alive():
		await get_tree().process_frame
	var err: String = t.wait_to_finish()
	if err != "":
		_fail(err)
	else:
		_become(READY)

## How much of the download has arrived, from 0 to 1.
func progress() -> float:
	if _http == null or latest.get("size", 0) == 0:
		return 0.0
	return clampf(float(_http.get_downloaded_bytes()) / latest.size, 0, 1)

## Runs in a thread. Returns what went wrong, or "".
func _unpack(zip: String, to: String, sha256: String) -> String:
	if FileAccess.get_sha256(zip) != sha256:
		return "The download was damaged on the way, so it was not used. Try again."
	if not mac:
		return _unpack_program(zip, to)
	if OS.execute("/usr/bin/ditto", ["-x", "-k", zip, to]) != 0:
		return "The download couldn't be unpacked. Check that the Mac has free space, then try again."
	var app := _unpacked(to)
	var id := []
	OS.execute("/usr/libexec/PlistBuddy", ["-c", "Print :CFBundleIdentifier", app.path_join("Contents/Info.plist")], id)
	if app == "" or id.is_empty() or id[0].strip_edges() != BUNDLE_ID or OS.execute("/usr/bin/codesign", ["--verify", "--deep", "--strict", app]) != 0:
		return "The download isn't a complete copy of Bridge Scorer, so it was not used."
	return ""

## Windows and Linux: the program is one file. Its contents were already checked against GitHub's fingerprint.
func _unpack_program(zip: String, to: String) -> String:
	var bad := "The download isn't a complete copy of Bridge Scorer, so it was not used."
	var z := ZIPReader.new()
	if z.open(zip) != OK:
		return bad
	var inside := PRODUCT + (".exe" if OS.get_name() == "Windows" else "")
	var bytes := z.read_file(inside) if inside in z.get_files() else PackedByteArray()
	z.close()
	if bytes.is_empty():
		return bad
	DirAccess.make_dir_recursive_absolute(to)
	return "" if _write_program(to.path_join(inside), bytes) else "The download couldn't be unpacked. Check that this computer has free space, then try again."

func _write_program(path: String, bytes: PackedByteArray) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null or not f.store_buffer(bytes):
		return false
	f.close()
	if OS.get_name() != "Windows":
		FileAccess.set_unix_permissions(path, 0x1ed as FileAccess.UnixPermissionFlags) # rwxr-xr-x
	return FileAccess.get_file_as_bytes(path) == bytes

func _unpacked(dir: String) -> String:
	if not mac:
		for f in DirAccess.get_files_at(dir):
			return dir.path_join(f)
		return ""
	for d in DirAccess.get_directories_at(dir):
		if d.ends_with(".app"):
			return dir.path_join(d)
	return ""

## Swaps the new app in. The running one keeps working from where it was moved to.
func install() -> bool:
	var fresh := _unpacked(work.path_join("new"))
	var aside := work.path_join("previous.app")
	if not mac and fresh != "":
		# The app can be on another disk, where renaming can't reach, so the new one is first copied in beside it.
		aside = bundle + ".old"
		if not _write_program(bundle + ".new", FileAccess.get_file_as_bytes(fresh)):
			DirAccess.remove_absolute(bundle + ".new")
			_fail("The new version couldn't be put beside this one, so you still have this one. " + by_hand())
			return false
		fresh = bundle + ".new"
	var err := swap(fresh, bundle, aside)
	if err == "":
		return true
	_fail(err)
	return false

func by_hand() -> String:
	return "Download the new one from GitHub and %s instead." % ("drag it into Applications" if mac else "put it in place of this one")

## Renames only, so each step either happens completely or not at all.
func swap(fresh: String, current: String, aside: String) -> String:
	if fresh == "" or not (DirAccess.dir_exists_absolute(fresh) or FileAccess.file_exists(fresh)):
		return "The downloaded update has gone. Check for updates again."
	if DirAccess.rename_absolute(current, aside) != OK:
		return "%s didn't let Bridge Scorer replace itself, so you still have this version. %s" % [OS.get_name(), by_hand()]
	if DirAccess.rename_absolute(fresh, current) == OK:
		return ""
	if DirAccess.rename_absolute(aside, current) == OK:
		return "The new version couldn't be put in place, so you still have this one. " + by_hand()
	return "The new version couldn't be put in place. Your app is now at %s. Put it back at %s." % [aside, current]

func open_after_quit() -> void:
	if OS.get_name() == "Windows":
		OS.create_process("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-Command",
			"Wait-Process -Id %d -Timeout 60 -ErrorAction SilentlyContinue; Start-Process -FilePath '%s'" % [OS.get_process_id(), bundle.replace("/", "\\").replace("'", "''")]])
		return
	OS.create_process("/bin/sh", ["-c", "n=0; while kill -0 \"$1\" 2>/dev/null && [ $n -lt 300 ]; do sleep 0.2; n=$((n+1)); done; %s \"$2\"" % ("/usr/bin/open" if mac else "exec"), "sh", str(OS.get_process_id()), bundle])

func _fetch(url: String, file: String, limit: float, own := false) -> Dictionary:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = limit
	_http.download_file = file
	if own:
		_http.set_tls_options(TLSOptions.client(Net.certificates()))
	var failed := HTTPRequest.RESULT_SUCCESS
	add_child(_http)
	var out := {"code": 0, "body": PackedByteArray()}
	if _http.request(url, ["User-Agent: Bridge-Scorer", "Accept: application/vnd.github+json" if file == "" else "Accept: application/octet-stream"]) == OK:
		var r: Array = await _http.request_completed
		failed = r[0]
		if r[0] == HTTPRequest.RESULT_SUCCESS:
			out = {"code": r[1], "body": r[3]}
	_http.queue_free()
	_http = null
	if failed == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR and not own:
		return await _fetch(url, file, limit, true)
	return out

func _fail(why: String) -> void:
	problem = why
	_become(FAILED)

func _become(s: int) -> void:
	state = s
	changed.emit()

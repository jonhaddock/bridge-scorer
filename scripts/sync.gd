extends Node
## Keeps the clubs, events and movements on this device the same as a copy in Firebase.
## Does nothing until it is set up in Settings. The device always works from its own files;
## this only carries changes to and from the cloud whenever it can be reached.
##
## Each club, event and custom movement is one Firestore document. For each one the device remembers
## how it was when it last matched the cloud ("base"), so both sides' changes since then can be combined
## (see merge.gd). A document is only replaced if nobody has changed it since it was read.

signal status_changed
signal data_changed(keys: Array)
signal clashed(message: String)
signal pulled # between reading and writing, used by the checks

enum {OFF, SIGNED_OUT, WORKING, DONE, OFFLINE, PROBLEM}

const COLLECTION := "bridge-scorer"
const FORMAT := 1 # of the documents. Older apps stop rather than misread newer ones.
const OFTEN := 15.0 # seconds between looks at the cloud
const SELDOM := 60.0 # when another app is in front, or there is no connection
const BATCH := 100

var auth_url := "https://identitytoolkit.googleapis.com/v1"
var token_url := "https://securetoken.googleapis.com/v1"
var store_url := "https://firestore.googleapis.com/v1"
var config_path := "user://firebase.json"
var folder := "user://sync"
var automatic := true

var config := {"project": "", "api_key": "", "email": "", "refresh": "", "scorers": []}
var status := OFF
var message := ""
var last_done := 0.0

var _linked := false
var _cursor := ""
var _gone := {}
var _base := {} # key -> {"time", "dead", "core", "extra"}
var _clean := {} # key -> hash of the local record when it last matched its base
var _unwritten := {} # keys whose base still has to reach the disk
var _state_written := 0
var _token := ""
var _token_ends := 0.0
var _own_certificates := false # see _post
var _only_ipv4 := false
var _busy := false
var _again := false
var _applying := false
var _timer: Timer

func _ready() -> void:
	_timer = Timer.new()
	_timer.one_shot = true
	_timer.timeout.connect(run)
	add_child(_timer)
	Store.saved.connect(_on_saved)
	load_config()
	if signed_in():
		_plan(0.5)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and signed_in() and not _busy:
		_plan(0.5)

func _plan(seconds: float) -> void:
	if automatic and is_inside_tree():
		_timer.start(seconds)

# ---------- Settings ----------

func configured() -> bool:
	return config.project != "" and config.api_key != ""

func signed_in() -> bool:
	return configured() and config.refresh != ""

func load_config() -> void:
	config = {"project": "", "api_key": "", "email": "", "refresh": "", "scorers": []}
	var d = JSON.parse_string(FileAccess.get_file_as_string(config_path)) if FileAccess.file_exists(config_path) else null
	if d is Dictionary:
		config.merge(d, true)
	_token = ""
	_load_state()
	_set_status((DONE if last_done > 0 else WORKING) if signed_in() else (SIGNED_OUT if configured() else OFF))

func save_config() -> void:
	_write(config_path, config)
	if OS.get_name() in ["macOS", "Linux"]: # the sign-in is in here
		FileAccess.set_unix_permissions(config_path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)

## Finds the project and key in what the Firebase console shows. Returns false if they aren't there.
func set_up(text: String) -> bool:
	var found := {}
	for k in ["projectId", "apiKey"]:
		var r := RegEx.create_from_string("[\"']?%s[\"']?\\s*[:=]\\s*[\"']([A-Za-z0-9_-]+)[\"']" % k)
		var m := r.search(text.replace("“", "\"").replace("”", "\""))
		if m == null:
			return false
		found[k] = m.get_string(1)
	config.project = found.projectId
	config.api_key = found.apiKey
	config.refresh = ""
	save_config()
	load_config()
	return true

## Stops syncing. This device and the cloud both keep their data.
func turn_off() -> void:
	config.merge({"project": "", "api_key": "", "refresh": ""}, true)
	save_config()
	load_config()

func sign_out() -> void:
	config.refresh = ""
	save_config()
	_token = ""
	_set_status(SIGNED_OUT)

static func clean_emails(text: String) -> Array:
	var out := []
	for e in text.replace(",", "\n").replace(";", "\n").replace(" ", "\n").split("\n", false):
		var t := e.strip_edges().to_lower()
		if RegEx.create_from_string("^[a-z0-9._%+-]+@[a-z0-9.-]+$").search(t) != null and not t in out:
			out.append(t)
	return out

static func rules(emails: Array) -> String:
	return """rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    match /%s/{record} {
      allow read, create, update: if request.auth != null
        && request.auth.token.email in [%s];
    }
  }
}
""" % [COLLECTION, ", ".join(emails.map(func(e): return "'%s'" % e))]

# ---------- Signing in ----------

## Returns "" or what went wrong.
func sign_in(email: String, password: String) -> String:
	var r := await _call_json(auth_url + "/accounts:signInWithPassword?key=" + config.api_key,
		{"email": email, "password": password, "returnSecureToken": true})
	if r.code != 200:
		return _explain(r)
	config.email = email
	config.refresh = r.data.refreshToken
	save_config()
	_token = r.data.idToken
	_token_ends = Time.get_unix_time_from_system() + float(r.data.expiresIn) - 120
	run()
	return ""

func reset_password(email: String) -> String:
	var r := await _call_json(auth_url + "/accounts:sendOobCode?key=" + config.api_key, {"requestType": "PASSWORD_RESET", "email": email})
	return "" if r.code == 200 else _explain(r)

## Returns {} once there is a usable token, or the failed reply.
func _fresh_token() -> Dictionary:
	if _token != "" and Time.get_unix_time_from_system() < _token_ends:
		return {}
	var r := await _call_json(token_url + "/token?key=" + config.api_key, {"grant_type": "refresh_token", "refresh_token": config.refresh})
	if r.code != 200:
		return r
	_token = r.data.id_token
	_token_ends = Time.get_unix_time_from_system() + float(r.data.expires_in) - 120
	if r.data.refresh_token != config.refresh:
		config.refresh = r.data.refresh_token
		save_config()
	return {}

# ---------- Syncing ----------

func _on_saved() -> void:
	if _applying:
		return
	if not _gone.has_all(Store.gone.keys()) and _linked:
		_gone.merge(Store.gone)
		_write_state() # so a deletion isn't forgotten if the app closes before it is sent
	if signed_in():
		if _busy:
			_again = true
		else:
			_plan(1.5)

## True if something here hasn't reached the cloud yet.
func waiting() -> bool:
	return signed_in() and not _changes().is_empty()

func run() -> void:
	if not signed_in():
		return
	if _busy:
		_again = true
		return
	_busy = true
	_again = false
	_set_status(WORKING)
	var project: String = config.project
	var failed := await _round()
	_busy = false
	if project != config.project or not signed_in(): # turned off or signed out meanwhile
		if signed_in():
			_plan(0.1)
		return
	if failed.is_empty():
		last_done = Time.get_unix_time_from_system()
		_set_status(DONE)
	elif failed.get("again", false):
		_again = true
	else:
		var text := _explain(failed)
		if failed.get("code", 0) in [400, 401] and failed.get("reason", "") in ["TOKEN_EXPIRED", "USER_DISABLED", "USER_NOT_FOUND", "INVALID_REFRESH_TOKEN"]:
			sign_out()
			_set_status(SIGNED_OUT, text)
			return
		_set_status(OFFLINE if failed.code == 0 else PROBLEM, text)
	var gap := OFTEN if status == DONE and DisplayServer.window_is_focused() else SELDOM
	_plan(1.5 if _again and status != OFFLINE and status != PROBLEM else gap)

## Brings changes in, then sends changes out. Returns {} or the failed reply.
func _round() -> Dictionary:
	var failed := await _fresh_token()
	if not failed.is_empty():
		return failed
	_heal()
	for go in 5:
		if go == 3:
			_cursor = "" # something was missed, so look at everything again
		var got := await _pull()
		if not got.is_empty():
			return got
		_write_state()
		pulled.emit()
		var sent := await _push()
		if sent.is_empty():
			_write_state()
			return {}
		if not sent.get("outdated", false):
			return sent
		# Someone else got in first. Combine again with what they sent.
	return {"again": true}

## Puts back records that went missing from this device's files, and the latest changes to any that
## had to be opened from an older save. Neither is something the person did, so neither is sent on.
func _heal() -> void:
	var here := Store.shared_records()
	var changed := []
	_applying = true
	for key in _in_order(_base.keys()):
		var b: Dictionary = _base[key]
		if b.dead or _gone.has(key):
			continue
		if not here.has(key):
			Store.put_shared(key, b.core, b.extra)
			changed.append(key)
		elif Store.restored.has(key):
			var v = _combine(key, Merge.NONE, Store.canon(here[key]), b.core, [])
			Store.put_shared(key, v, b.extra)
			changed.append(key)
	Store.restored = {}
	if not changed.is_empty():
		Store.save()
	_applying = false
	if not changed.is_empty():
		data_changed.emit(changed)

func _pull() -> Dictionary:
	var query := {"from": [{"collectionId": COLLECTION}], "orderBy": [{"field": {"fieldPath": "updated"}, "direction": "ASCENDING"}]}
	var all := _cursor == ""
	if not all:
		# A minute's overlap, in case writes landed out of order.
		var from := Time.get_unix_time_from_datetime_string(_cursor.left(19)) - 60
		query.where = {"fieldFilter": {"field": {"fieldPath": "updated"}, "op": "GREATER_THAN_OR_EQUAL",
			"value": {"timestampValue": Time.get_datetime_string_from_unix_time(from) + "Z"}}}
	var r := await _call_json(_documents() + ":runQuery", {"structuredQuery": query}, true)
	if r.code != 200:
		return r
	var docs := {}
	var cursor := _cursor
	for row in r.data:
		if not row.has("document"):
			continue
		var f: Dictionary = row.document.fields
		if int(f.format.integerValue) > FORMAT:
			return {"code": -1, "text": "The cloud data was saved by a newer version of Bridge Scorer. Update this app to carry on syncing."}
		var body = Store.canon(JSON.parse_string(f.body.stringValue)) if f.body.stringValue != "" else {}
		var key: String = row.document.name.get_file().replace("-", " ")
		docs[key] = {"time": row.document.updateTime, "dead": f.dead.booleanValue, "core": body.get("core", {}), "extra": body.get("extra", {})}
		cursor = f.updated.timestampValue
	if all:
		# Anything the cloud no longer has at all needs sending again.
		for key in _base.keys():
			if not docs.has(key):
				_forget(key)
	_take(docs)
	_cursor = cursor
	return {}

func _in_order(keys: Array) -> Array:
	var out := []
	for kind in ["club", "movement", "event"]: # events need their club first
		out.append_array(keys.filter(func(k): return k.begins_with(kind)))
	return out

## Combines what came from the cloud with what is here.
func _take(docs: Dictionary) -> void:
	_applying = true
	var clashes := []
	var changed := []
	if not _linked:
		if not Store.shared_records().is_empty():
			_back_up()
			var theirs := {}
			for key in docs:
				if not docs[key].dead:
					theirs[key] = docs[key].core
			if not theirs.is_empty():
				Store.match_ids(theirs)
				changed.append("all")
		_linked = true
		Store.shared = true
	for key in _in_order(docs.keys()):
		var d: Dictionary = docs[key]
		var b: Dictionary = _base.get(key, {"time": "", "dead": true, "core": {}, "extra": {}})
		if b.time == d.time:
			continue
		var here := Store.shared_records()
		var mine = Store.canon(here[key]) if here.has(key) else Merge.NONE
		var base = Merge.NONE if b.dead else b.core
		if d.dead:
			# Deleted elsewhere. Kept if it has been changed here since, and then sent back.
			if here.has(key) and Merge.same(mine, base):
				Store.drop_shared(key)
				changed.append(key)
		elif not here.has(key):
			if not (_gone.has(key) and Merge.same(d.core, base)):
				_gone.erase(key) # changed elsewhere after it was deleted here, so it comes back
				Store.put_shared(key, d.core, d.extra)
				changed.append(key)
		else:
			var found := []
			var v = _combine(key, base, mine, d.core, found)
			if not found.is_empty():
				_keep_copy(key, mine)
				clashes.append_array(_describe(key, v, found))
			if not Merge.same(v, mine):
				Store.put_shared(key, v, d.extra)
				changed.append(key)
		_base[key] = d
		_unwritten[key] = true
	if not changed.is_empty():
		Store.save()
		for key in changed: # taking out a record that was deleted elsewhere isn't a new deletion
			if _base.has(key) and _base[key].dead:
				Store.gone.erase(key)
	_applying = false
	_write_bases()
	if not changed.is_empty():
		data_changed.emit(changed)
	if not clashes.is_empty():
		clashed.emit("The same thing was changed on this device and on another. The other device's version was kept:\n\n%s\n\nThis device's version is in the “replaced” folder inside the data folder." % "\n".join(
			clashes.slice(0, 8) + (["and %d more" % (clashes.size() - 8)] if clashes.size() > 8 else [])))

func _combine(key: String, base, mine, theirs, clashes: Array):
	if key.begins_with("event"):
		var out: Dictionary = theirs.duplicate()
		out.event = Merge.event(base.event if base is Dictionary else Merge.NONE, mine.event, theirs.event, clashes)
		return out
	if key.begins_with("movement"): # half of one movement and half of another wouldn't work
		if Merge.same(mine, theirs) or Merge.same(theirs, base):
			return mine
		if not Merge.same(mine, base):
			clashes.append([["movement"], mine, theirs])
		return theirs
	return Merge.values(base, mine, theirs, clashes)

func _describe(key: String, v: Dictionary, clashes: Array) -> Array:
	var title: String = v.event.name if key.begins_with("event") else v.name
	return clashes.map(func(c):
		var what := str(c[0][0])
		match what:
			"results":
				var at: PackedStringArray = str(c[0][1]).split(",")
				return "%s, round %s, table %s, board %s: kept %s, not %s" % [title, at[0], at[1], at[2], c[2], c[1]]
			"pairs":
				return "%s: who is sitting where" % title
			"movement":
				return "%s: the movement%s" % [title, ", with its scores. The copy with more scores was kept" if key.begins_with("event") else ""]
			"adjust":
				return "%s: the adjustment for pair %s" % [title, c[0][1]]
			"members":
				var who: Dictionary = v.members.get(c[0][1], {})
				return "%s: details of %s" % [title, who.get("name", "a member")]
			"seasons":
				return "%s: season settings" % title
		return "%s: %s is %s, not %s" % [title, what, c[2], c[1]])

## Every record that differs from what the cloud last had.
func _changes() -> Array:
	var out := []
	var here := Store.shared_records()
	for key in here:
		_gone.erase(key)
		Store.gone.erase(key)
		var print: int = here[key].hash()
		if _clean.get(key) == print:
			continue
		var core = Store.canon(here[key])
		if _base.has(key) and not _base[key].dead and Merge.same(core, _base[key].core):
			_clean[key] = print
			continue
		out.append({"key": key, "dead": false, "core": core, "extra": Store.canon(Store.shared_extra(key))})
	for key in _gone.keys():
		if _base.has(key) and not _base[key].dead:
			out.append({"key": key, "dead": true, "core": {}, "extra": {}})
		else:
			_gone.erase(key)
			Store.gone.erase(key)
	return out

func _push() -> Dictionary:
	var todo := _changes()
	while not todo.is_empty():
		var some := todo.slice(0, BATCH)
		todo = todo.slice(BATCH)
		var writes := some.map(func(c): return {
			"update": {"name": _documents().trim_prefix(store_url + "/") + "/%s/%s" % [COLLECTION, c.key.replace(" ", "-")], "fields": {
				"body": {"stringValue": "" if c.dead else JSON.stringify({"core": c.core, "extra": c.extra})},
				"dead": {"booleanValue": c.dead}, "format": {"integerValue": str(FORMAT)}}},
			"updateTransforms": [{"fieldPath": "updated", "setToServerValue": "REQUEST_TIME"}],
			"currentDocument": {"updateTime": _base[c.key].time} if _base.has(c.key) else {"exists": false}})
		var r := await _call_json(_documents() + ":commit", {"writes": writes}, true)
		if r.code == 409 or r.code == 404 or r.get("reason", "") == "FAILED_PRECONDITION":
			return {"outdated": true}
		if r.code != 200:
			return r
		for i in some.size():
			var c: Dictionary = some[i]
			_base[c.key] = {"time": r.data.writeResults[i].updateTime, "dead": c.dead, "core": c.core, "extra": c.extra}
			_unwritten[c.key] = true
			if c.dead:
				_gone.erase(c.key)
				Store.gone.erase(c.key)
		_write_bases()
	return {}

func _documents() -> String:
	return store_url + "/projects/%s/databases/(default)/documents" % config.project

# ---------- What this device remembers ----------

func _state_dir() -> String:
	return folder.path_join(config.project)

func _load_state() -> void:
	_linked = false
	_cursor = ""
	_gone = {}
	_base = {}
	_clean = {}
	_unwritten = {}
	_state_written = 0
	last_done = 0.0
	Store.shared = DirAccess.dir_exists_absolute(folder)
	if not configured():
		return
	var s = Store._read(_state_dir().path_join("state.json"))
	if s == null:
		return
	_linked = true
	_cursor = s.cursor
	_gone = s.gone
	last_done = s.get("done", 0.0)
	for f in DirAccess.get_files_at(_state_dir()):
		if f.ends_with(".json") and f != "state.json":
			var d = Store._read(_state_dir().path_join(f))
			if d == null:
				_cursor = "" # damaged, so look at everything again
			else:
				_base[f.get_basename().replace("-", " ")] = d

func _write_state() -> void:
	var now := [_cursor, _gone].hash()
	if _linked and _unwritten.is_empty() and now != _state_written:
		if _write(_state_dir().path_join("state.json"), {"cursor": _cursor, "gone": _gone, "done": last_done}):
			_state_written = now

## A base may only be stored once the matching data is: otherwise, after a crash, the old data
## would look like a change made here and replace newer data in the cloud.
func _write_bases() -> void:
	if _unwritten.is_empty():
		return
	_applying = true
	var safe := Store.save()
	_applying = false
	if not safe:
		return
	for key in _unwritten.keys():
		if _write(_state_dir().path_join(key.replace(" ", "-") + ".json"), _base[key]):
			_unwritten.erase(key)

func _forget(key: String) -> void:
	_base.erase(key)
	_clean.erase(key)
	_unwritten.erase(key)
	DirAccess.remove_absolute(_state_dir().path_join(key.replace(" ", "-") + ".json"))

func _write(path: String, d: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(JSON.stringify(d))
	f.close()
	return ok and DirAccess.rename_absolute(path + ".tmp", path) == OK

func _stamp() -> String:
	return Time.get_datetime_string_from_system().replace("T", " ").replace(":", "-")

## Before the first sync, a copy of everything as it was.
func _back_up() -> void:
	var to := Store.root + " before sync " + _stamp()
	for d in ["", "clubs", "events"]:
		DirAccess.make_dir_recursive_absolute(to.path_join(d))
		var from: String = Store.root.path_join(d)
		if DirAccess.dir_exists_absolute(from):
			for f in DirAccess.get_files_at(from):
				if f.ends_with(".json"):
					DirAccess.copy_absolute(from.path_join(f), to.path_join(d).path_join(f))

func _keep_copy(key: String, mine: Dictionary) -> void:
	var title: String = "%s %s" % [mine.event.date, mine.event.name] if key.begins_with("event") else mine.name
	_write(Store.root.path_join("replaced").path_join("%s, %s.json" % [Exporter.safe(title), _stamp()]), mine)

# ---------- Talking to Firebase ----------

func _set_status(s: int, text := "") -> void:
	status = s
	message = text
	status_changed.emit()

## Sends a request, trying another way round if this computer can't connect the usual way.
func _post(url: String, headers: PackedStringArray, body: String) -> Array:
	var host := Net.host_of(url)
	var got := [HTTPRequest.RESULT_REQUEST_FAILED]
	for go in 3:
		var h := HTTPRequest.new()
		h.timeout = 30
		h.use_threads = not OS.has_feature("web")
		add_child(h)
		var to := url
		var extra := PackedStringArray()
		if url.begins_with("https://"):
			var address := await _ipv4(host) if _only_ipv4 else ""
			if address != "": # asks for the address by number, but still checks that it is the right host
				to = url.replace("://" + host, "://" + address)
				extra.append("Host: " + url.get_slice("/", 2))
			if _own_certificates or address != "":
				h.set_tls_options(TLSOptions.client(Net.certificates() if _own_certificates else null, host if address != "" else ""))
		if h.request(to, headers + extra, HTTPClient.METHOD_POST, body) == OK:
			got = await h.request_completed
		h.queue_free()
		if url.begins_with("https://") and not OS.has_feature("web"):
			if got[0] == HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR and not _own_certificates:
				_own_certificates = true
				continue
			if got[0] in [HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_TIMEOUT] and not _only_ipv4:
				_only_ipv4 = true # IPv6 can be set up but lead nowhere. Browsers work round that; Godot doesn't.
				continue
		break
	if got[0] != HTTPRequest.RESULT_SUCCESS: # start from the usual way next time
		_own_certificates = false
		_only_ipv4 = false
	return got

func _ipv4(host: String) -> String:
	var id := IP.resolve_hostname_queue_item(host, IP.TYPE_IPV4)
	if id == IP.RESOLVER_INVALID_ID:
		return ""
	while IP.get_resolve_item_status(id) == IP.RESOLVER_STATUS_WAITING:
		await get_tree().process_frame
	var address := IP.get_resolve_item_address(id) if IP.get_resolve_item_status(id) == IP.RESOLVER_STATUS_DONE else ""
	IP.erase_resolve_item(id)
	return address

## Returns {"code": 0 if nothing answered, "data", "reason", "text"}.
func _call_json(url: String, body: Dictionary, with_token := false) -> Dictionary:
	var headers := PackedStringArray(["Content-Type: application/json"])
	if with_token:
		headers.append("Authorization: Bearer " + _token)
	var got := await _post(url, headers, JSON.stringify(body))
	if got[0] != HTTPRequest.RESULT_SUCCESS:
		return {"code": 0, "text": Net.why(got[0], Net.host_of(url))}
	var data = JSON.parse_string(got[3].get_string_from_utf8())
	var out := {"code": got[1], "data": data, "reason": "", "text": ""}
	if data is Array and not data.is_empty() and data[0] is Dictionary and data[0].has("error"):
		data = data[0]
		if out.code == 200:
			out.code = int(data.error.get("code", 500))
	if out.code == 200 and data == null:
		return {"code": 0, "text": "Something else answered instead of %s. If this Wi-Fi has a sign-in page, open a website and sign in there first." % Net.host_of(url)}
	if data is Dictionary and data.get("error") is Dictionary:
		out.text = str(data.error.get("message", ""))
		out.reason = str(data.error.get("status", "")) if with_token else out.text.get_slice(" ", 0)
	if out.code == 401 and with_token:
		_token = "" # get a new one next time
	return out

func _explain(r: Dictionary) -> String:
	if r.get("code", 0) == 0:
		return "Firebase can't be reached. " + r.get("text", "Check the internet connection.")
	if r.code == -1:
		return r.text
	var t: String = r.get("text", "")
	match r.get("reason", ""):
		"INVALID_LOGIN_CREDENTIALS", "INVALID_PASSWORD", "EMAIL_NOT_FOUND", "INVALID_EMAIL", "MISSING_PASSWORD", "MISSING_EMAIL":
			return "That email and password don't match a scorer's account."
		"USER_DISABLED", "USER_NOT_FOUND":
			return "This account has been turned off or deleted in Firebase."
		"TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN":
			return "Your sign-in has ended. Sign in again to carry on syncing."
		"TOO_MANY_ATTEMPTS_TRY_LATER":
			return "Too many tries. Wait a few minutes, then sign in again."
		"CONFIGURATION_NOT_FOUND", "OPERATION_NOT_ALLOWED", "PASSWORD_LOGIN_DISABLED":
			return "Signing in with a password isn't turned on in Firebase yet. See step 2 of the setup."
		"PERMISSION_DENIED":
			if "has not been used" in t or "is disabled" in t:
				return "The Firestore database hasn't been created yet. See step 3 of the setup."
			return "The access rules don't let %s in. Add exactly this address to the rules and publish them, then wait a few minutes." % config.email
		"NOT_FOUND":
			return "The Firestore database hasn't been created yet. See step 3 of the setup."
		"RESOURCE_EXHAUSTED":
			return "Today's free Firebase allowance is used up. Syncing starts again tomorrow; everything is saved on this device."
	if "API key" in t:
		return "Firebase doesn't recognise the key. Copy the configuration from Firebase again."
	return "Firebase reported a problem (%d). %s" % [r.code, t.left(200)]

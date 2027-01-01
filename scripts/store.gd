extends Node
## Holds all data and keeps it in separate files, so damage to one can't spread:
##   clubs/<name> (id).json     one per club: its name, members and seasons
##   events/<date name> (id).json   one per event: players, movement and scores
##   movements.json             custom movements
##   settings.json              which club is open, and tick boxes to remember
## Only files whose contents changed are written. Each keeps its previous save as .bak.
## Deleted events are moved to the "deleted" folder.

signal saved

const VERSION := 2
var root := "user://data"
## Everything used to be in this one file.
var old_path := "user://bridge-scorer.json"
var data := {}
var load_message := ""

var _files := {} # "event 12" -> file name, fixed when first saved
var _saved := {} # "event 12" -> fingerprint of what is on disk
var _problems := []
var _older := false # the last file read had to come from its previous save
var _movement_ids := []

# For Sync.
var gone := {} # "event 12" -> true, for records deleted in the app. A missing file isn't a deletion.
var restored := {} # "event 12" -> true, for records opened from an older or rebuilt copy
var shared := false # other devices add records too, so ids must never match theirs

func _ready() -> void:
	load_data()

func blank() -> Dictionary:
	return {"next_id": 1, "current_club": 0, "show_boards": true, "print_pdf": false, "results_folder": "", "updates": "ask", "skip_update": "", "clubs": [], "movements": []}

# ---------- Loading ----------

func load_data() -> void:
	data = blank()
	_files = {}
	_saved = {}
	_problems = []
	gone = {}
	restored = {}
	_movement_ids = []
	var settings = _load_file(root.path_join("settings.json"), "clubs")
	if settings == null and not _has_new_data() and (FileAccess.file_exists(old_path) or FileAccess.file_exists(old_path + ".bak")):
		_load_old()
	else:
		_load_folders(settings if settings != null else {})
	load_message = "\n".join(_problems)
	_movement_ids = data.movements.map(func(m): return m.id)

## settings.json is written last, so without it an earlier move out of the single file didn't finish.
func _has_new_data() -> bool:
	for f in _names(root):
		if f.begins_with("settings.json"):
			return true
	return false

func _load_folders(settings: Dictionary) -> void:
	var recovered := false
	for f in _record_names(root.path_join("clubs")):
		var d = _load_file(root.path_join("clubs").path_join(f), "")
		if d == null:
			continue
		if not d.get("club") is Dictionary or not d.club.has_all(["id", "name", "members"]):
			_problems.append("“%s” isn't a club file, so it was left alone." % f)
			continue
		var c: Dictionary = d.club
		if _files.has("club %d" % c.id):
			_problems.append("“%s” is a second copy of the club %s, so it was ignored." % [f, c.name])
			continue
		c.events = []
		_fit_club(c)
		data.clubs.append(c)
		_files["club %d" % c.id] = f
		if _older:
			restored["club %d" % c.id] = true
	for f in _record_names(root.path_join("events")):
		var d = _load_file(root.path_join("events").path_join(f), "")
		if d == null:
			continue
		if not d.get("event") is Dictionary or not d.has("club_id") or not d.event.has_all(["id", "name", "date", "pairs", "movement", "results", "adjust"]):
			_problems.append("“%s” isn't an event file, so it was left alone." % f)
			continue
		var e: Dictionary = d.event
		if _files.has("event %d" % e.id):
			_problems.append("“%s” is a second copy of the event %s, so it was ignored." % [f, e.name])
			continue
		var c = _club(d.club_id)
		if c == null:
			c = {"id": d.club_id, "name": d.get("club_name", "Recovered club"), "members": [], "events": []}
			_fit_club(c)
			data.clubs.append(c)
			recovered = true
			restored["club %d" % c.id] = true
			_problems.append("The file for %s is missing or damaged. The club was rebuilt from its events, so members who haven't played in one need adding again." % c.name)
		if _adopt(c, d):
			recovered = true
		c.events.append(e)
		_files["event %d" % e.id] = f
		if _older:
			restored["event %d" % e.id] = true
	var mv = _load_file(root.path_join("movements.json"), "")
	if mv != null and mv.get("movements") is Array:
		data.movements = mv.movements
		if _older:
			for m in data.movements:
				restored["movement %d" % m.id] = true
	data.clubs.sort_custom(func(a, b): return a.id < b.id)
	for c in data.clubs:
		c.events.sort_custom(func(a, b): return a.id < b.id)
	data.current_club = settings.get("current_club", 0)
	data.show_boards = settings.get("show_boards", true)
	data.print_pdf = settings.get("print_pdf", false)
	data.results_folder = settings.get("results_folder", "")
	data.updates = settings.get("updates", "ask")
	data.skip_update = settings.get("skip_update", "")
	if club() == null and not data.clubs.is_empty():
		data.current_club = data.clubs[0].id
	var top := 0
	for m in data.movements:
		top = maxi(top, m.id)
	for c in data.clubs:
		top = maxi(top, c.id)
		for x in c.members + c.events + c.seasons:
			top = maxi(top, x.id)
	data.next_id = maxi(settings.get("next_id", 1), top + 1)
	if _problems.is_empty() and not recovered:
		for r in _records():
			_saved[r.key] = r.print
	else:
		save() # puts back good copies of anything recovered

## An event remembers its players and season, in case the club's file is lost, older or not synced yet.
## Returns true if the club was missing any of them.
func _adopt(c: Dictionary, d: Dictionary) -> bool:
	var e: Dictionary = d.event
	var added := false
	for id in d.get("players", {}):
		if member(c, int(id)) == null:
			var p: Dictionary = d.players[id]
			c.members.append({"id": int(id), "name": p.name, "number": p.number, "visitor": p.visitor, "active": true})
			added = true
	e.season = e.get("season", 0)
	if e.season != 0 and season(c, e.season) == null:
		if d.has("season_name"):
			c.seasons.append({"id": e.season, "name": d.season_name, "best": 0, "least": 1})
			added = true
		else:
			e.season = 0
	return added

func _load_old() -> void:
	for p in [old_path, old_path + ".bak"]:
		var d = _read(p)
		if d != null and d.has("clubs") and d.has("movements"):
			d.erase("version")
			data = blank().merged(d, true)
			for c in data.clubs:
				_fit_club(c)
				for e in c.events:
					e.season = 0
			if not save():
				_problems.append("Your older data file is open, but couldn't be saved as separate files. Check that this computer has free space.")
				return
			# Kept, but renamed so that it can never replace newer data.
			for old in [old_path, old_path + ".bak"]:
				if FileAccess.file_exists(old):
					DirAccess.rename_absolute(old, old.replace(".json", " (old).json"))
			return
	_problems.append("An older data file couldn't be read. It has been left where it was.")

## Names in a folder whose records should be loaded, including any with only a previous save left.
func _record_names(dir: String) -> Array:
	var out := []
	for f in _names(dir):
		var n: String = f.trim_suffix(".bak")
		if n.ends_with(".json") and not n in out:
			out.append(n)
	# Shortest first, so "Tuesday (3).json" is used before "Tuesday (3) copy.json".
	out.sort_custom(func(a, b): return a < b if a.length() == b.length() else a.length() < b.length())
	return out

func _names(dir: String) -> PackedStringArray:
	return DirAccess.get_files_at(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()

## Reads a file, or its previous save if it is damaged or missing. Returns null if there is neither.
func _load_file(path: String, quiet: String):
	var d = _read(path)
	_older = d == null
	if d != null:
		return d
	var had := FileAccess.file_exists(path)
	var older = _read(path + ".bak")
	if not had and older == null:
		return null
	if had:
		DirAccess.rename_absolute(path, "%s.damaged-%d" % [path, int(Time.get_unix_time_from_system())])
	if quiet == "":
		if older != null:
			_problems.append("“%s” couldn't be read, so its previous save was opened. The last change to it may be missing." % path.get_file())
		else:
			_problems.append("“%s” couldn't be read. It was kept with “damaged” in its name, and everything else is unaffected." % path.get_file())
	return older

func _read(p: String):
	if not FileAccess.file_exists(p):
		return null
	var json := JSON.new()
	if json.parse(FileAccess.get_file_as_string(p)) != OK:
		return null
	var d = _ints(json.data)
	return d if d is Dictionary else null

## JSON turns every number into a decimal; put whole numbers back.
func _ints(v):
	if v is float and v == floorf(v):
		return int(v)
	if v is Array:
		return v.map(_ints)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[k] = _ints(v[k])
		return out
	return v

# ---------- Saving ----------

## Every file there should be, with a fingerprint to spot changes. Settings come last.
func _records() -> Array:
	var out := []
	for c in data.clubs:
		out.append({"key": "club %d" % c.id, "dir": "clubs", "title": c.name, "id": c.id,
			"print": [c.name, c.members, c.seasons, c.season].hash(), "body": _club_body.bind(c)})
		for e in c.events:
			out.append({"key": "event %d" % e.id, "dir": "events", "title": "%s %s" % [e.date, e.name], "id": e.id,
				"print": [e, _season_name(c, e)].hash(), "body": _event_body.bind(c, e)})
	out.append({"key": "movements", "dir": "", "print": data.movements.hash(),
		"body": func(): return {"movements": data.movements}})
	out.append({"key": "settings", "dir": "", "print": [data.next_id, data.current_club, data.show_boards, data.print_pdf, data.results_folder, data.updates, data.skip_update].hash(),
		"body": func(): return {"next_id": data.next_id, "current_club": data.current_club, "show_boards": data.show_boards, "print_pdf": data.print_pdf,
			"results_folder": data.results_folder, "updates": data.updates, "skip_update": data.skip_update}})
	return out

func _club_body(c: Dictionary) -> Dictionary:
	return {"club": {"id": c.id, "name": c.name, "members": c.members, "seasons": c.seasons, "season": c.season}}

func _event_body(c: Dictionary, e: Dictionary) -> Dictionary:
	var players := {}
	for p in e.pairs:
		for id in p:
			var m = member(c, id)
			if m != null:
				players[str(id)] = {"name": m.name, "number": m.number, "visitor": m.visitor}
	var out := {"club_id": c.id, "club_name": c.name, "players": players, "event": e}
	if _season_name(c, e) != "":
		out.season_name = _season_name(c, e)
	return out

## Writes whatever has changed. Returns false if anything couldn't be written; it is tried again next time.
func save() -> bool:
	for d in ["clubs", "events", "deleted"]:
		DirAccess.make_dir_recursive_absolute(root.path_join(d))
	var good := true
	var live := {}
	for r in _records():
		live[r.key] = true
		if _saved.get(r.key) == r.print:
			continue
		if r.key == "settings" and not good:
			break
		if not _files.has(r.key):
			_files[r.key] = _new_name(r) if r.dir != "" else r.key + ".json"
		var body: Dictionary = r.body.call()
		body.version = VERSION
		if _write(root.path_join(r.dir).path_join(_files[r.key]), body):
			_saved[r.key] = r.print
		else:
			good = false
	for key in _files.keys():
		if not live.has(key) and _set_aside("events" if key.begins_with("event") else "clubs", _files[key]):
			_files.erase(key)
			_saved.erase(key)
			gone[key] = true
	var ids: Array = data.movements.map(func(m): return m.id)
	for id in _movement_ids:
		if not id in ids:
			gone["movement %d" % id] = true
	_movement_ids = ids
	saved.emit()
	return good

func _new_name(r: Dictionary) -> String:
	var base := "%s (%d)" % [Exporter.safe(r.title), r.id]
	var n := base + ".json"
	var i := 2
	while _taken(root.path_join(r.dir).path_join(n), r):
		n = "%s %d.json" % [base, i]
		i += 1
	return n

## A file of the same record can be written over: it is left from a move that didn't finish.
func _taken(path: String, r: Dictionary) -> bool:
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".bak"):
		return false
	var d = _read(path)
	if d == null:
		d = _read(path + ".bak")
	return d == null or d.get(r.key.get_slice(" ", 0), {}).get("id") != r.id

## Writes beside the real file first, checks it reads back, then swaps it in.
func _write(path: String, body: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return false
	var ok := f.store_string(JSON.stringify(body, "\t"))
	f.close()
	if not ok or _read(tmp) == null:
		return false
	if FileAccess.file_exists(path):
		DirAccess.rename_absolute(path, path + ".bak")
	if DirAccess.rename_absolute(tmp, path) != OK:
		return false
	if not FileAccess.file_exists(path + ".bak"):
		DirAccess.copy_absolute(path, path + ".bak") # so even a file saved once has a spare
	return true

func _set_aside(dir: String, file: String) -> bool:
	var from := root.path_join(dir).path_join(file)
	var to := root.path_join("deleted").path_join(file)
	if FileAccess.file_exists(from) and DirAccess.rename_absolute(from, to) != OK:
		return false
	if FileAccess.file_exists(from + ".bak"):
		DirAccess.remove_absolute(from + ".bak")
	return true

func _club(id: int):
	for c in data.clubs:
		if c.id == id:
			return c
	return null

## On its own, the app counts up. Once shared, ids come from the clock plus three random digits,
## so two devices that are both offline don't give different records the same id.
func new_id() -> int:
	var id: int = data.next_id
	if shared:
		id = maxi(id, int(Time.get_unix_time_from_system() * 1000) * 1000 + randi() % 1000)
	data.next_id = id + 1
	return id

func club():
	return _club(data.current_club)

func add_club(title: String) -> Dictionary:
	var c := {"id": new_id(), "name": title, "members": [], "events": [], "seasons": [], "season": 0}
	data.clubs.append(c)
	data.current_club = c.id
	return c

func add_member(c: Dictionary, title: String, number := "", visitor := false) -> Dictionary:
	var m := {"id": new_id(), "name": title, "number": number, "visitor": visitor, "active": true}
	c.members.append(m)
	return m

## Older club files have no seasons.
func _fit_club(c: Dictionary) -> void:
	c.seasons = c.get("seasons", [])
	c.season = c.get("season", 0) # the one last used, which new events go into

func add_season(c: Dictionary, title: String) -> Dictionary:
	var s := {"id": new_id(), "name": title, "best": 0, "least": 1}
	c.seasons.append(s)
	c.season = s.id
	return s

func season(c: Dictionary, id: int):
	for s in c.seasons:
		if s.id == id:
			return s
	return null

## Newest first.
func seasons(c: Dictionary) -> Array:
	var out: Array = c.seasons.duplicate()
	out.reverse()
	return out

## Its events stay, without a season.
func delete_season(c: Dictionary, s: Dictionary) -> void:
	for e in c.events:
		if e.get("season", 0) == s.id:
			e.season = 0
	c.seasons.erase(s)
	if c.season == s.id:
		c.season = c.seasons[-1].id if not c.seasons.is_empty() else 0

func _season_name(c: Dictionary, e: Dictionary) -> String:
	var s = season(c, e.get("season", 0))
	return s.name if s != null else ""

func member(c: Dictionary, id: int):
	for m in c.members:
		if m.id == id:
			return m
	return null

func member_used(c: Dictionary, id: int) -> bool:
	for e in c.events:
		for p in e.pairs:
			if id in p:
				return true
	return false

func add_event(c: Dictionary, title: String, date: String, into := 0) -> Dictionary:
	var e := {"id": new_id(), "name": title, "date": date, "pairs": [], "movement": null,
		"results": {}, "adjust": {}, "season": into}
	c.events.append(e)
	return e

func pair_name(c: Dictionary, e: Dictionary, n: int) -> String:
	if not Matchpoints.pair_present(e, n):
		return "No pair"
	var names := []
	for id in e.pairs[n - 1]:
		var m = member(c, id)
		names.append(m.name if m != null else "?")
	return " & ".join(names)

## Makes room for every seat in the movement, and drops unused empty pairs beyond it.
func fit_pairs(e: Dictionary) -> void:
	var want: int = e.movement.pairs if e.movement != null else 0
	while e.pairs.size() < want:
		e.pairs.append([0, 0])
	while e.pairs.size() > want and e.pairs[-1] == [0, 0]:
		e.pairs.pop_back()

func real_pairs(e: Dictionary) -> int:
	var n := 0
	for i in e.pairs.size():
		if Matchpoints.pair_present(e, i + 1):
			n += 1
	return n

# ---------- Sharing with other devices (see sync.gd) ----------

## Numbers as they will be after saving and loading, so copies can be compared.
func canon(v):
	return _ints(JSON.parse_string(JSON.stringify(v)))

func _by_id(list: Array) -> Dictionary:
	var out := {}
	for x in list:
		out[str(x.id)] = x
	return out

## Everything that is shared: key -> what is compared and merged. Not canon yet.
## The season last looked at stays out, because each device has its own.
func shared_records() -> Dictionary:
	var out := {}
	for c in data.clubs:
		out["club %d" % c.id] = {"name": c.name, "members": _by_id(c.members), "seasons": _by_id(c.seasons)}
	for m in data.movements:
		out["movement %d" % m.id] = m
	for c in data.clubs:
		for e in c.events:
			out["event %d" % e.id] = {"club_id": c.id, "event": e}
	return out

## What goes with an event besides its own record, so that it can be opened by itself.
func shared_extra(key: String) -> Dictionary:
	if not key.begins_with("event"):
		return {}
	for c in data.clubs:
		for e in c.events:
			if key == "event %d" % e.id:
				var out := _event_body(c, e)
				out.erase("event")
				out.erase("club_id")
				return out
	return {}

## Puts a shared record into the data. Changes records in place, because open screens hold on to them.
func put_shared(key: String, core: Dictionary, extra: Dictionary) -> void:
	var id := int(key.get_slice(" ", 1))
	core = core.duplicate(true)
	match key.get_slice(" ", 0):
		"movement":
			for m in data.movements:
				if m.id == id:
					m.clear()
					m.merge(core)
					return
			data.movements.append(core)
			_movement_ids.append(id)
		"club":
			var c = _club(id)
			if c == null:
				c = {"id": id, "name": "", "members": [], "events": [], "seasons": [], "season": 0}
				data.clubs.append(c)
			c.name = core.name
			_put_list(c.members, core.members, func(x): return member_used(c, x))
			_put_list(c.seasons, core.seasons, func(x): return c.events.any(func(e): return e.season == x))
			if season(c, c.season) == null:
				c.season = c.seasons[-1].id if not c.seasons.is_empty() else 0
			if club() == null:
				data.current_club = id
		"event":
			var c = _club(core.club_id)
			if c == null:
				c = {"id": core.club_id, "name": extra.get("club_name", "Club"), "members": [], "events": [], "seasons": [], "season": 0}
				data.clubs.append(c)
			var into = null
			for e in c.events:
				if e.id == id:
					into = e
			if into == null:
				into = {}
				c.events.append(into)
			into.clear()
			into.merge(core.event)
			_adopt(c, extra.merged({"event": into}, true))

## Anyone or any season that an event here still uses is kept, whatever the other device did.
func _put_list(list: Array, want: Dictionary, used: Callable) -> void:
	for x in list.duplicate():
		if want.has(str(x.id)):
			var now: Dictionary = want[str(x.id)]
			x.clear()
			x.merge(now)
		elif not used.call(x.id):
			list.remove_at(list.find_custom(func(y): return y.id == x.id))
	for k in want:
		if not list.any(func(x): return x.id == want[k].id):
			list.append(want[k])
	list.sort_custom(func(a, b): return a.id < b.id)

func drop_shared(key: String) -> void:
	var id := int(key.get_slice(" ", 1))
	var lists: Array = [data.movements] if key.begins_with("movement") else data.clubs.map(func(c): return c.events)
	for list in lists:
		var i: int = list.find_custom(func(x): return x.id == id)
		if i >= 0:
			list.remove_at(i)

## Before this device first joins data that is already shared: gives the same people, clubs and events
## the ids they have there, and new ids to anything different that happens to have the same number.
func match_ids(theirs: Dictionary) -> void:
	shared = true
	var taken := {}
	var their_clubs := []
	for key in theirs:
		taken[int(key.get_slice(" ", 1))] = true
		if key.begins_with("club"):
			their_clubs.append({"id": int(key.get_slice(" ", 1)), "core": theirs[key]})
			for k in theirs[key].members.keys() + theirs[key].seasons.keys():
				taken[int(k)] = true
	var files := {}
	var used_clubs := {}
	for c in data.clubs:
		var old: int = c.id
		var found = _twin(c, their_clubs.map(func(x): return {"id": x.id, "name": x.core.name}), used_clubs)
		c.id = found.id if found != null else _free(old, taken)
		if data.current_club == old and not files.has("current"):
			files["current"] = c.id
		_rekey(files, "club", old, c.id)
		var core: Dictionary = theirs["club %d" % c.id] if found != null else {"members": {}, "seasons": {}}
		var new_for := {0: 0}
		for kind in ["members", "seasons"]:
			var used := {}
			for x in c[kind]:
				var twin = _twin(x, core[kind].values(), used)
				new_for[x.id] = twin.id if twin != null else _free(x.id, taken)
			for x in c[kind]:
				x.id = new_for[x.id]
		c.season = new_for.get(c.season, 0)
		for e in c.events:
			var was: int = e.id
			var t = theirs.get("event %d" % was)
			if t == null or t.club_id != c.id or t.event.date != e.date or not (t.event.name == e.name or Merge.same(t.event.results, canon(e.results))):
				e.id = _free(was, taken)
			_rekey(files, "event", was, e.id)
			e.season = new_for.get(e.season, 0)
			e.pairs = e.pairs.map(func(p): return p.map(func(id): return new_for.get(id, id)))
	for m in data.movements:
		var t = theirs.get("movement %d" % m.id)
		if t == null or t.name != m.name:
			m.id = _free(m.id, taken)
	data.current_club = files.get("current", data.current_club)
	files.erase("current")
	_files = files
	_saved = {} # write every file again
	_movement_ids = data.movements.map(func(m): return m.id)

func _rekey(files: Dictionary, kind: String, old: int, id: int) -> void:
	if _files.has("%s %d" % [kind, old]):
		files["%s %d" % [kind, id]] = _files["%s %d" % [kind, old]]

func _free(id: int, taken: Dictionary) -> int:
	return new_id() if taken.has(id) else id

## The one with the same name, preferring the same id, and never matching two to one.
func _twin(x: Dictionary, others: Array, used: Dictionary):
	var hits := others.filter(func(o): return not used.has(o.id) and o.name.strip_edges().nocasecmp_to(x.name.strip_edges()) == 0)
	hits.sort_custom(func(a, _b): return a.id == x.id)
	if hits.is_empty():
		return null
	used[hits[0].id] = true
	return hits[0]

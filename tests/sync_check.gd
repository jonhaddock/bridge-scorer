extends Node
## Syncs pretend devices with each other through the Firebase emulators, using the app's own access rules.
## Run with tools/test_sync.sh. With "rules" as an argument, only writes the rules for the emulator.

const PROJECT := "demo-bridge"
var fails := 0
var count := 0
var clash := ""
var people := {"anne": "anne@example.com", "bill": "bill@example.com", "eve": "eve@example.com"}

func ok(cond: bool, what: String) -> void:
	count += 1
	if not cond:
		fails += 1
		print("FAIL: ", what, "   status ", Sync.status, " ", Sync.message)

func eq(a, b, what: String) -> void:
	ok(typeof(a) == typeof(b) and a == b, "%s: got %s, wanted %s" % [what, a, b])

func wipe(dir: String) -> void:
	if DirAccess.dir_exists_absolute(dir):
		_wipe(dir)

func _wipe(dir: String) -> void:
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		_wipe(dir.path_join(d))
	DirAccess.remove_absolute(dir)

## Swaps to another device, as if its app had just been opened.
func device(who: String) -> void:
	Store.root = "user://sync-test/%s/data" % who
	Store.old_path = "user://sync-test/none.json"
	Sync.folder = "user://sync-test/%s/sync" % who
	Sync.config_path = "user://sync-test/%s/firebase.json" % who
	Store.load_data()
	Sync.load_config()
	clash = ""

func join(who: String, as_who := "anne") -> void:
	device(who)
	ok(Sync.set_up("const firebaseConfig = {\n apiKey: \"fake-key\",\n authDomain: \"x\",\n projectId: \"%s\" };" % PROJECT), "configuration read")
	eq(await Sync.sign_in(people[as_who], "secret-123"), "", "signs in")
	await settle()

func settle() -> void:
	while Sync._busy:
		await get_tree().process_frame

func sync(who := "") -> void:
	if who != "":
		device(who)
	await Sync.run()

func event(title: String) -> Dictionary:
	for e in Store.club().events:
		if e.name == title:
			return e
	return {}

func post(url: String, body: Dictionary, token := "") -> Dictionary:
	var was: String = Sync._token
	Sync._token = token
	var r: Dictionary = await Sync._call_json(url, body, token != "")
	Sync._token = was
	return r

func _ready() -> void:
	if "rules" in OS.get_cmdline_user_args():
		print(Sync.rules([people.anne, people.bill]))
		get_tree().quit()
		return
	Sync.automatic = false
	Sync.auth_url = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1"
	Sync.token_url = "http://127.0.0.1:9099/securetoken.googleapis.com/v1"
	Sync.store_url = "http://127.0.0.1:8085/v1"
	Sync.clashed.connect(func(t): clash = t)
	wipe("user://sync-test")
	for p in people.values(): # a signed-up stranger too: the emulator lets anyone sign up
		await post(Sync.auth_url + "/accounts:signUp?key=fake-key", {"email": p, "password": "secret-123", "returnSecureToken": true})
	await two_devices()
	await together()
	await deleting()
	await joining()
	await damage()
	await strangers()
	await many()
	wipe("user://sync-test")
	print("%d sync checks, %d failed" % [count, fails])
	get_tree().quit(1 if fails else 0)

func two_devices() -> void:
	device("a")
	Store.add_club("Test Club")
	var c: Dictionary = Store.club()
	var ids := range(8).map(func(i): return Store.add_member(c, "Player %d" % i).id)
	var s := Store.add_season(c, "2026-27")
	var e := Store.add_event(c, "Tuesday", "2027-01-05", s.id)
	e.pairs = [[ids[0], ids[1]], [ids[2], ids[3]], [ids[4], ids[5]], [ids[6], ids[7]]]
	e.movement = Movement.howell(2)
	e.results = {"1,1,1": "3NT N ="}
	e.adjust = {"1": 1.0}
	Store.data.movements.append(Movement.howell(4).merged({"id": Store.new_id()}))
	Store.save()
	await join("a")
	eq(Sync.status, Sync.DONE, "first device syncs")
	ok(not Sync.waiting(), "nothing left to send")
	var all := Store.canon(Store.shared_records()) as Dictionary
	await join("b", "bill")
	eq(Store.canon(Store.shared_records()), all, "second device gets everything")
	eq(Store.club().season, s.id, "newest season is chosen")
	eq(Store.pair_name(Store.club(), event("Tuesday"), 1), "Player 0 & Player 1", "names came too")
	eq(Store.data.movements.size(), 1, "movement came too")
	ok(FileAccess.file_exists(Store.root.path_join("settings.json")), "kept on disk")
	Store.load_data()
	eq(Store.canon(Store.shared_records()), all, "and opens again from disk")
	ok(not Sync.waiting(), "nothing to send back")

func together() -> void:
	# Both score different boards without a connection, then both sync.
	device("a")
	event("Tuesday").results["1,1,2"] = "4S N ="
	event("Tuesday").name = "Tuesday Pairs"
	Store.save()
	device("b")
	event("Tuesday").results["1,2,1"] = "2H E -1"
	event("Tuesday").results.erase("1,1,1")
	Store.save()
	await sync("a")
	await sync("b")
	await sync("a")
	eq(event("Tuesday Pairs").results, {"1,1,2": "4S N =", "1,2,1": "2H E -1"}, "both sets of scores kept")
	eq(clash, "", "no clash")
	# The same board typed differently.
	event("Tuesday Pairs").results["2,1,3"] = "1NT N ="
	Store.save()
	await sync("a")
	device("b")
	event("Tuesday Pairs").results["2,1,3"] = "2NT N ="
	Store.save()
	await sync()
	eq(event("Tuesday Pairs").results["2,1,3"], "1NT N =", "first one to arrive is kept")
	ok("board 3: kept 1NT N =, not 2NT N =" in clash, "and said: " + clash)
	eq(DirAccess.get_files_at(Store.root.path_join("replaced")).size(), 1, "with a copy")
	# No connection at all.
	var url: String = Sync.store_url
	Sync.store_url = "http://127.0.0.1:9/v1"
	event("Tuesday Pairs").results["2,2,3"] = "P"
	Store.save()
	await sync()
	eq(Sync.status, Sync.OFFLINE, "knows it is offline")
	Sync.store_url = url
	await sync("b")
	await sync("a")
	eq(event("Tuesday Pairs").results.get("2,2,3"), "P", "sent after restarting online")
	# A change that lands between reading and writing.
	device("b")
	await Sync.run()
	event("Tuesday Pairs").results["3,1,5"] = "P"
	Store.save()
	var other := func():
		var rec: Dictionary = Sync._base.keys().filter(func(k): return k.begins_with("event")).map(func(k): return [k, Sync._base[k]])[0][1]
		var core: Dictionary = rec.core.duplicate(true)
		core.event.results["3,2,5"] = "NP"
		post(Sync._documents() + ":commit", {"writes": [{"update": {"name": Sync._documents().trim_prefix(Sync.store_url + "/") + "/bridge-scorer/event-%d" % core.event.id,
			"fields": {"body": {"stringValue": JSON.stringify({"core": core, "extra": rec.extra})}, "dead": {"booleanValue": false}, "format": {"integerValue": "1"}}},
			"updateTransforms": [{"fieldPath": "updated", "setToServerValue": "REQUEST_TIME"}]}]}, Sync._token)
		OS.delay_msec(300)
	Sync.pulled.connect(other, CONNECT_ONE_SHOT)
	await sync()
	await sync()
	eq([event("Tuesday Pairs").results.get("3,1,5"), event("Tuesday Pairs").results.get("3,2,5")], ["P", "NP"], "neither overwrote the other")
	await sync("a")
	eq([event("Tuesday Pairs").results.get("3,1,5"), event("Tuesday Pairs").results.get("3,2,5")], ["P", "NP"], "and both arrived")
	# New records made on both while apart.
	var one := Store.add_member(Store.club(), "From A")
	Store.save()
	device("b")
	var two := Store.add_member(Store.club(), "From B")
	ok(one.id != two.id, "different ids")
	Store.save()
	await sync()
	await sync("a")
	await sync("b")
	eq(Store.club().members.size(), 10, "both new members kept")
	# A new movement here, more scores there.
	event("Tuesday Pairs").movement = null
	event("Tuesday Pairs").results = {}
	Store.save()
	await sync("b")
	device("a")
	event("Tuesday Pairs").results["3,1,6"] = "P"
	Store.save()
	await sync()
	ok(event("Tuesday Pairs").movement != null and event("Tuesday Pairs").results.size() > 4, "scores aren't lost to a dropped movement")
	ok("movement" in clash, "and said")

func deleting() -> void:
	device("a")
	var extra := Store.add_event(Store.club(), "Extra", "2027-01-06")
	var gone := Store.add_event(Store.club(), "Gone", "2027-01-07")
	Store.save()
	await sync()
	await sync("b")
	eq(Store.club().events.size(), 3, "events arrive")
	Store.club().events.erase(event("Gone"))
	Store.club().events.erase(event("Extra"))
	Store.data.movements.clear()
	Store.club().members.erase(Store.club().members[-1])
	Store.save()
	device("b") # closed before it could send the deletions
	device("a")
	event("Extra").name = "Extra, renamed"
	Store.save()
	await sync()
	await sync("b")
	eq(event("Extra, renamed").get("id"), extra.id, "a changed event survives being deleted elsewhere")
	eq(event("Gone"), {}, "stays deleted here")
	await sync("a")
	eq(event("Gone"), {}, "deleted there too")
	ok(FileAccess.file_exists(Store.root.path_join("deleted/2027-01-07 Gone (%d).json" % gone.id)), "its file is in the deleted folder")
	eq(Store.data.movements.size(), 0, "movement deleted")
	eq(Store.club().members.size(), 9, "member deleted")
	# Dragged back.
	DirAccess.rename_absolute(Store.root.path_join("deleted/2027-01-07 Gone (%d).json" % gone.id), Store.root.path_join("events/2027-01-07 Gone (%d).json" % gone.id))
	await sync("a")
	await sync("b")
	eq(event("Gone").get("id"), gone.id, "an event dragged back returns everywhere")
	# Someone deleted here is playing there.
	var m := Store.add_member(Store.club(), "Late")
	Store.save()
	await sync()
	await sync("a")
	event("Gone").pairs = [[m.id, 0]]
	Store.save()
	device("b")
	Store.club().members.erase(Store.member(Store.club(), m.id))
	Store.save()
	await sync()
	await sync("a")
	await sync("b")
	ok(Store.member(Store.club(), m.id) != null, "a player in an event is never lost")

## A computer with its own data joins: some the same, some different with the same ids.
func joining() -> void:
	device("a")
	await sync()
	var here := Store.club().duplicate(true) as Dictionary
	device("c")
	Store.add_club("Other Club")
	Store.add_member(Store.club(), "Somebody")
	Store.add_event(Store.club(), "Elsewhere", "2027-01-02").pairs = [[2, 0]]
	var c := Store.add_club("test club")
	var twin := Store.add_member(c, "Player 3")
	var new := Store.add_member(c, "Newcomer")
	var e := Store.add_event(c, "Own event", "2027-01-08")
	e.pairs = [[twin.id, new.id]]
	Store.save()
	await join("c", "bill")
	eq(Store.data.clubs.size(), 2, "the same club isn't doubled")
	eq(Store.club().name, "Test Club", "still looking at it")
	eq(Store.club().members.size(), here.members.size() + 1, "only the newcomer is added")
	eq(Store.club().events.size(), here.events.size() + 1, "own event added")
	eq(Store.pair_name(Store.club(), event("Own event"), 1), "Player 3 & Newcomer", "players follow")
	eq(Store.data.clubs.map(func(x): return x.name).has("Other Club"), true, "own club kept")
	var seen := {}
	for x in Store.data.clubs:
		for y in [x] + x.members + x.events + x.seasons:
			ok(not seen.has(y.id), "id used once: %s" % y.name)
			seen[y.id] = true
	ok(Array(DirAccess.get_directories_at("user://sync-test/c")).any(func(d): return d.begins_with("data before sync")), "backed up first")
	var all = Store.canon(Store.shared_records())
	Store.load_data()
	eq(Store.canon(Store.shared_records()), all, "saved with the new ids")
	eq(Store.load_message, "", "without leaving old files")
	await sync("a")
	eq(Store.canon(Store.shared_records()), all, "everyone has the same")
	# A copy of another device's folder joins without changing anything.
	_copy("user://sync-test/a/data", "user://sync-test/d/data")
	await join("d")
	eq(Store.canon(Store.shared_records()), all, "a copied folder joins cleanly")
	eq(clash, "", "quietly")

func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(f), to.path_join(f))
	for d in DirAccess.get_directories_at(from):
		_copy(from.path_join(d), to.path_join(d))

## Lost or damaged files must never spread as deletions.
func damage() -> void:
	await sync("a")
	var all = Store.canon(Store.shared_records())
	wipe(Store.root)
	await sync("a")
	eq(Store.canon(Store.shared_records()), all, "a lost data folder comes back")
	event("Tuesday Pairs").results["3,2,6"] = "3C S ="
	Store.save()
	await sync()
	all = Store.canon(Store.shared_records())
	var file := Store.root.path_join("events").path_join(Store._files["event %d" % event("Tuesday Pairs").id])
	var f := FileAccess.open(file, FileAccess.WRITE)
	f.store_string("{broken")
	f.close()
	await sync("a")
	eq(Store.canon(Store.shared_records()), all, "a damaged event gets its last score back")
	await sync("b")
	eq(Store.canon(Store.shared_records()), all, "nothing undone elsewhere")
	# The sync folder is lost instead.
	wipe(Sync.folder)
	await sync("b")
	eq(Store.canon(Store.shared_records()), all, "forgetting what was synced does no harm")
	eq(clash, "", "and isn't a clash")

func strangers() -> void:
	device("e")
	Sync.set_up("apiKey: 'fake-key', projectId: '%s'" % PROJECT)
	ok(await Sync.sign_in(people.anne, "wrong") != "", "wrong password refused")
	eq(Sync.signed_in(), false, "not signed in")
	eq(await Sync.sign_in(people.eve, "secret-123"), "", "a stranger with an account")
	await settle()
	eq(Sync.status, Sync.PROBLEM, "is refused by the rules")
	ok("refused eve@example.com" in Sync.message, "and told: " + Sync.message)
	eq(Store.data.clubs.size(), 0, "and sees nothing")
	var r := await post(Sync._documents() + ":runQuery", {"structuredQuery": {"from": [{"collectionId": "bridge-scorer"}]}})
	eq(r.code, 403, "nobody signed out can read")
	device("a")
	await Sync.run()
	r = await post(Sync._documents() + ":commit", {"writes": [{"delete": Sync._documents().trim_prefix(Sync.store_url + "/") + "/bridge-scorer/" + Sync._base.keys()[0].replace(" ", "-")}]}, Sync._token)
	eq(r.code, 403, "even scorers can't wipe a record")
	# Left closed for longer than a sign-in lasts.
	Sync._token_ends = 0.0
	await Sync.run()
	eq(Sync.status, Sync.DONE, "signs itself in again")
	Sync.config.refresh = "nonsense"
	Sync._token = ""
	await Sync.run()
	eq(Sync.status, Sync.SIGNED_OUT, "an ended sign-in asks again")
	# Off: the app is on its own again.
	device("b")
	Sync.turn_off()
	eq(Sync.status, Sync.OFF, "turned off")
	Store.club().events[0].name = "Alone"
	ok(Store.save(), "still saves")
	eq(Store.data.clubs.size(), 2, "keeps its data")

## Several years of events.
func many() -> void:
	await join("a")
	var c: Dictionary = Store.club()
	for i in 250:
		var e := Store.add_event(c, "Event %d" % i, "2025-01-01")
		e.movement = Movement.howell(6)
		for r in Matchpoints.schedule(e).size():
			e.results["%d,1,1" % r] = "3NT N +1"
	Store.save()
	var t := Time.get_ticks_msec()
	await sync()
	eq(Sync.status, Sync.DONE, "sends 250 events")
	print("sent in %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	await join("f")
	print("received in %d ms" % (Time.get_ticks_msec() - t))
	ok(Store.club().events.size() > 250, "receives them")
	event("Event 9").results["0,1,1"] = "P"
	Store.save()
	t = Time.get_ticks_msec()
	Sync._changes()
	print("looking for changes took %d ms" % (Time.get_ticks_msec() - t))
	await sync()
	t = Time.get_ticks_msec()
	Sync._changes()
	print("and %d ms with nothing changed" % (Time.get_ticks_msec() - t))

extends Node
## Run with: godot --headless --path . res://tests/run_tests.tscn

var fails := 0
var count := 0

func ok(cond: bool, what: String) -> void:
	count += 1
	if not cond:
		fails += 1
		print("FAIL: ", what)

func eq(a, b, what: String) -> void:
	ok(a == b, "%s: got %s, wanted %s" % [what, a, b])

func ns(text: String, board: int):
	return Score.parse(text, board).get("ns")

func _ready() -> void:
	scoring()
	merging()
	helping()
	connecting()
	movements()
	matchpointing()
	seating()
	importing()
	storage()
	exports()
	dates()
	seasons()
	await updates()
	print("%d checks, %d failed" % [count, fails])
	get_tree().quit(1 if fails else 0)

func scoring() -> void:
	# board 1 none vulnerable, 2 NS, 3 EW, 4 all
	for c in [["1NTN=", 1, 90], ["3NTN=", 1, 400], ["3N N =", 2, 600], ["4S N +1", 1, 450], ["4HS=", 2, 620],
			["3NT E =", 3, -600], ["3NTE=", 2, -400], ["2SX N =", 1, 470], ["2S*N+1", 2, 870], ["1CXXN=", 1, 230],
			["2CXN=", 1, 180], ["6SN=", 1, 980], ["6NTN=", 2, 1440], ["7NTN=", 1, 1520], ["7CS=", 4, 2140],
			["4SXN-1", 1, -100], ["4SXN-4", 1, -800], ["4SXN-3", 2, -800], ["4SXXE-2", 4, 1000], ["4SN-2", 2, -200],
			["4SW-2", 1, 100], ["1NTXXN+1", 2, 1160], ["5DE+1", 1, -420], ["P", 1, 0], ["-620", 4, -620], ["+140", 1, 140],
			["1NTXXN=", 1, 560], ["3NN+1", 1, 430], ["3NE-1", 1, 50], ["7NTXXN-13", 4, -7600]]:
		eq(ns(c[0], c[1]), c[2], "%s on board %d" % [c[0], c[1]])
	for c in [["2hn7", "2hn-1"], ["2HN8", "2HN="], ["2HN9", "2HN+1"], ["3NTE9", "3NTE="], ["3N N 13", "3NN+4"], ["4SXW8", "4SXW-2"],
			["7CS13", "7CS="], ["1NTN0", "1NTN-7"], ["6HXXS12", "6HXXS="], ["2 h n 10", "2HN+2"]]:
		for board in [1, 2, 3, 4]:
			eq(Score.parse(c[0], board), Score.parse(c[1], board), "%s means %s" % c)
	eq(Score.parse("2hn7", 1).label, "2H by N -1", "tricks shown as down one")
	eq(Score.parse("2hn14", 1).kind, "error", "14 tricks")
	for bad in ["4SN", "4SN+4", "1CN-8", "8SN=", "banana", "95", "4S=", "625", "A120/0", "+-50", "4SN+"]:
		eq(Score.parse(bad, 1).kind, "error", "rejects " + bad)
	eq(Score.parse("620", 1).kind, "error", "620 impossible when not vulnerable")
	eq(Score.parse("a60/40", 1).ns_pct, 60, "adjusted")
	eq(Score.parse("np", 1).kind, "not_played", "not played")
	var want := "None NS EW All NS EW All None EW All None NS All None NS EW".split(" ")
	for i in 32:
		eq(Score.vulnerability(i + 1), want[i % 16], "vul %d" % (i + 1))
	eq(Score.dealer(1), "North", "dealer 1")
	eq(Score.dealer(16), "West", "dealer 16")

func movements() -> void:
	for t in range(2, 31):
		var list := Movement.standards(t)
		ok(not list.is_empty(), "%d tables has a movement" % t)
		for m in list:
			var tag := "%s %d" % [m.name, t]
			var chk := Movement.check(m)
			ok(chk.errors.is_empty(), "%s legal %s" % [tag, chk.errors])
			var meets := {}
			var plays := {}
			for row in m.rounds:
				eq(row.size(), t, tag + " tables")
				for c in row:
					meets["%d-%d" % [mini(c[0], c[1]), maxi(c[0], c[1])]] = true
					plays[c[0]] = plays.get(c[0], 0) + 1
					plays[c[1]] = plays.get(c[1], 0) + 1
			eq(meets.size(), m.rounds.size() * t, tag + " no repeat meetings")
			eq(plays.size(), 2 * t, tag + " everyone plays")
			eq(plays.values().min(), m.rounds.size(), tag + " no sit-outs")
			if m.kind == "howell":
				eq(m.rounds.size(), 2 * t - 1, tag + " full howell")
				ok(not Movement.two_winners(m), tag + " one winner")
				if t >= 4:
					ok(chk.warnings.is_empty(), tag + " no sharing")
			else:
				ok(Movement.two_winners(m), tag + " two winners")
				eq(m.rounds.size(), t - 1 if m.name == "Skip Mitchell" else t, tag + " rounds")
				ok(not Movement.two_winners(Movement.adjusted(m, m.rounds.size(), 1)), tag + " arrow switched")
				# Physical moves: EW up, boards down.
				if m.name == "Mitchell":
					eq(m.rounds[1][1][1], m.rounds[0][0][1], tag + " EW up one")
					eq(m.rounds[1][0][2], m.rounds[0][1][2], tag + " boards down one")
			if m.name.begins_with("Share"):
				for row in m.rounds:
					eq(row[0][2], row[t - 1][2], tag + " ends share")
	eq(Movement.options(7, 28).map(func(x): return x.name), ["Mitchell"], "7 tables 28 boards")
	eq(Movement.options(4, 21).map(func(x): return x.name), ["Howell"], "4 tables 21 boards")
	eq(Movement.options(6, 25).size(), 0, "6 tables 25 boards")
	var bad := Movement.howell(4)
	bad.rounds[1][0][0] = bad.rounds[1][1][0]
	ok(not Movement.check(bad).errors.is_empty(), "finds a clash")

func make_event(m: Dictionary, per := 1) -> Dictionary:
	m.per_set = per
	var pairs := []
	for i in m.pairs:
		pairs.append([i * 2 + 1, i * 2 + 2])
	return {"id": 1, "name": "T", "date": "2027-01-01", "pairs": pairs, "movement": m, "results": {}, "adjust": {}}

func near(a: float, b: float, what: String) -> void:
	ok(absf(a - b) < 0.0001, "%s: got %f, wanted %f" % [what, a, b])

func matchpointing() -> void:
	# 7-table Mitchell: board 1 played 7 times, top 12.
	var e := make_event(Movement.mitchell(7))
	var rows := Matchpoints.schedule(e).filter(func(r): return r.board == 1)
	eq(rows.size(), 7, "board 1 played 7 times")
	var scores := ["420", "420", "450", "-50", "170", "420", "-100"]
	for i in 7:
		e.results[rows[i].key] = scores[i]
	var got = Matchpoints.compute(e).boards[1].map(func(r): return r.ns_mp)
	eq(got, [8.0, 8.0, 12.0, 2.0, 4.0, 8.0, 0.0], "matchpoints with ties")
	# One result adjusted: six real scores factored to a top of 12. Published Neuberg example:
	# 2 of 10 with 6 played out of 7 becomes 2.5, and 1 becomes 1.33.
	e.results[rows[6].key] = "A60/40"
	var r2 = Matchpoints.compute(e).boards[1]
	near(r2[3].ns_mp, (0 + 1) * 7.0 / 6 - 1, "neuberg bottom")
	near(r2[4].ns_mp, 2.5, "neuberg 2 -> 2.5")
	near(r2[4].ns_mp + r2[4].ew_mp, 12, "sums to top")
	near(r2[6].ns_mp, 7.2, "60% of 12")
	# Law 88: the pair's other board is a top, so its average plus becomes 100%.
	var e2 := make_event(Movement.howell(2), 2)
	for r in Matchpoints.schedule(e2):
		e2.results[r.key] = "P"
	var first: Dictionary = Matchpoints.schedule(e2)[0]
	var others := Matchpoints.schedule(e2).filter(func(x): return x.key != first.key)
	for r in others:
		if r.ns == first.ns or r.ew == first.ns:
			e2.results[r.key] = "7NTN=" if r.ns == first.ns else "-1520" if not Score.is_vulnerable(r.board, "EW") else "-2220"
	e2.results[first.key] = "A60/40"
	near(Matchpoints.compute(e2).pairs[first.ns].pct, 100, "average plus follows a better session")
	# Totals: with complete results, each group averages 50% overall.
	seed(7)
	for m in [Movement.mitchell(5), Movement.howell(5), Movement.share_relay(6), Movement.howell(3)]:
		var ev := make_event(m, 2)
		for r in Matchpoints.schedule(ev):
			ev.results[r.key] = ["P", "1NTN=", "3NTE-1", "4SS+1", "2HW="][randi() % 5]
		var c := Matchpoints.compute(ev)
		var s := 0.0
		for p in c.pairs.values():
			s += p.pct
		near(s / c.pairs.size(), 50, "average is 50% " + m.name)
		eq(c.entered, c.expected, "complete " + m.name)
	# Sit-out: the last pair is missing.
	var h := make_event(Movement.howell(4), 3)
	h.pairs[7] = [0, 0]
	var all := Matchpoints.schedule(h, true)
	var out := all.filter(func(r): return r.sit_out)
	eq(out.size(), 21, "the sit-outs, when asked for")
	ok(out.all(func(r): return 8 in [r.ns, r.ew]), "all against the missing pair")
	eq(all.filter(func(r): return not r.sit_out), Matchpoints.schedule(h), "and otherwise the same")
	h.pairs[6] = [0, 0]
	eq(Matchpoints.schedule(h, true).filter(func(r): return r.sit_out).size(), 36, "an empty table isn't a sit-out")
	h.pairs[6] = [13, 14]
	for r in Matchpoints.schedule(h):
		h.results[r.key] = "P"
	var hc := Matchpoints.compute(h)
	eq(hc.pairs.size(), 7, "seven pairs")
	for p in hc.pairs.values():
		eq(p.boards, 18, "18 boards each with a sit-out")
		near(p.pct, 50, "all level")
	eq(Matchpoints.place_text(hc.groups[0].rows[6]), "1=", "tied places")
	h.results[Matchpoints.schedule(h)[0].key] = "NP"
	eq(Matchpoints.compute(h).pairs.values().filter(func(p): return p.boards == 17).size(), 2, "not played counts for neither")
	h.adjust["1"] = -1
	near(Matchpoints.compute(h).pairs[1].adjust, -1, "penalty")

func wipe(dir: String) -> void:
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		wipe(dir.path_join(d))
	DirAccess.remove_absolute(dir)

func put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func snapshot(dir: String) -> Dictionary:
	var out := {}
	for d in ["", "clubs", "events"]:
		for f in DirAccess.get_files_at(dir.path_join(d)):
			if f.ends_with(".json"):
				out[f] = FileAccess.get_file_as_string(dir.path_join(d).path_join(f))
	return out

func storage() -> void:
	Store.root = "user://test-data"
	Store.old_path = "user://test-old.json"
	wipe(Store.root)
	for s in ["", ".bak"]:
		DirAccess.remove_absolute(Store.old_path + s)
	Store.load_data()
	var c := Store.add_club("Test Club")
	var a := Store.add_member(c, "Zoë O'Brien", "123")
	var b := Store.add_member(c, "Li, \"Bo\" <b>")
	var spare := Store.add_member(c, "Never Played")
	var e := Store.add_event(c, "Tuesday", "2027-01-05")
	e.pairs = [[a.id, b.id]]
	e.movement = Movement.howell(2)
	e.adjust = {"1": -1.5}
	Store.fit_pairs(e)
	eq(e.pairs.size(), 4, "pairs padded")
	var e2 := Store.add_event(c, "A/B: final", "2027-01-06")
	e2.pairs = [[b.id, a.id]]
	Store.data.movements.append(Movement.howell(4).merged({"id": Store.new_id()}))
	ok(Store.save(), "saves")
	var ev := Store.root.path_join("events")
	var f1 := ev.path_join("2027-01-05 Tuesday (%d).json" % e.id)
	var f2 := ev.path_join("2027-01-06 A-B- final (%d).json" % e2.id)
	var cf := Store.root.path_join("clubs/Test Club (%d).json" % c.id)
	for f in [f1, f2, cf]:
		ok(FileAccess.file_exists(f), "has own file: " + f)
		ok(FileAccess.file_exists(f + ".bak"), "has a spare from the start: " + f)
	ok(not "Tuesday" in FileAccess.get_file_as_string(cf), "club file holds no events")
	var before := JSON.stringify(Store.data)
	Store.load_data()
	eq(JSON.stringify(Store.data), before, "round trip")
	eq(Store.load_message, "", "nothing to report")
	ok(Store.data.clubs[0].events[0].movement.rounds[0][0][0] is int, "whole numbers restored")
	eq(Store.pair_name(Store.club(), Store.club().events[0], 1), "Zoë O'Brien & Li, \"Bo\" <b>", "names")

	# Entering a score touches that event's file and nothing else.
	var was := snapshot(Store.root)
	Store.club().events[0].results["1,1,1"] = "P"
	ok(Store.save(), "saves a score")
	var now := snapshot(Store.root)
	eq(now.keys().filter(func(k): return now[k] != was.get(k)), [f1.get_file()], "only one file rewritten")
	Store.club().events[0].name = "Renamed"
	Store.save()
	eq(snapshot(Store.root).size(), was.size(), "renaming an event keeps its file")

	# A damaged event falls back to its previous save; the other event is untouched.
	put(f1, "{broken")
	Store.load_data()
	eq(Store.club().events.size(), 2, "both events open")
	eq(Store.club().events[0].name, "Tuesday", "previous save used")
	eq(Store.club().events[0].results, {"1,1,1": "P"}, "with its score")
	ok("previous save" in Store.load_message, "says so")
	Store.load_data()
	eq(Store.load_message, "", "repaired")
	# With no previous save either, only that event is lost, and its damaged file is kept.
	put(f1, "{broken")
	DirAccess.remove_absolute(f1 + ".bak")
	Store.load_data()
	eq(Store.club().events.map(func(x): return x.name), ["A/B: final"], "other event survives")
	ok(Array(DirAccess.get_files_at(ev)).any(func(x): return ".damaged-" in x), "damaged file kept")

	# A lost club file is rebuilt from the players in its events.
	put(cf, "")
	DirAccess.remove_absolute(cf + ".bak")
	Store.load_data()
	eq(Store.club().name, "Test Club", "club rebuilt")
	eq(Store.pair_name(Store.club(), Store.club().events[0], 1), "Li, \"Bo\" <b> & Zoë O'Brien", "players rebuilt")
	eq(Store.member(Store.club(), a.id).number, "123", "membership number rebuilt")
	eq(Store.member(Store.club(), spare.id), null, "a member who never played can't be rebuilt")
	Store.load_data()
	eq(Store.club().members.size(), 2, "rebuilt club saved")

	# Lost settings: nothing else goes, and ids aren't reused.
	for f in DirAccess.get_files_at(Store.root):
		if f.begins_with("settings"):
			DirAccess.remove_absolute(Store.root.path_join(f))
	Store.load_data()
	eq(Store.club().events.size(), 1, "opens without settings")
	ok(Store.data.next_id > Store.data.movements[0].id, "ids move on")

	# A second copy made in Finder is ignored, not merged.
	Store.save()
	DirAccess.copy_absolute(f2, f2.replace(".json", " copy.json"))
	Store.load_data()
	eq(Store.club().events.size(), 1, "copy ignored")
	ok("second copy" in Store.load_message, "copy reported")
	DirAccess.remove_absolute(f2.replace(".json", " copy.json"))

	# Deleting moves the file aside; dragging it back restores the event.
	Store.load_data()
	Store.club().events.clear()
	ok(Store.save(), "deletes")
	var gone := Store.root.path_join("deleted").path_join(f2.get_file())
	ok(FileAccess.file_exists(gone) and not FileAccess.file_exists(f2), "moved to deleted")
	Store.load_data()
	eq(Store.club().events.size(), 0, "stays deleted")
	DirAccess.rename_absolute(gone, f2)
	Store.load_data()
	eq(Store.club().events.size(), 1, "dragged back")

	# A folder that can't be written is reported, and saved once it can be.
	Store.club().events[0].results["9,9,9"] = "P"
	DirAccess.make_dir_absolute(f2 + ".tmp")
	ok(not Store.save(), "failed save reported")
	DirAccess.remove_absolute(f2 + ".tmp")
	ok(Store.save(), "retried")
	Store.load_data()
	eq(Store.club().events[0].results.get("9,9,9"), "P", "retry reached the disk")

	from_first_version()

## Data used to be in one file.
func from_first_version() -> void:
	wipe(Store.root)
	var old := {"version": 1, "next_id": 9, "current_club": 1, "movements": [Movement.howell(2).merged({"id": 8})],
		"clubs": [{"id": 1, "name": "Old Club", "members": [{"id": 2, "name": "Ann", "number": "", "visitor": false, "active": true}],
			"events": [{"id": 3, "name": "First", "date": "2026-12-30", "pairs": [[2, 0]], "movement": null, "results": {}, "adjust": {}},
				{"id": 4, "name": "Second", "date": "2026-12-31", "pairs": [], "movement": null, "results": {"1,1,1": "P"}, "adjust": {}}]}]}
	put(Store.old_path, JSON.stringify(old))
	Store.load_data()
	eq(Store.load_message, "", "moves quietly")
	eq(Array(DirAccess.get_files_at(Store.root.path_join("events"))).filter(func(f): return f.ends_with(".json")).size(), 2, "one file per old event")
	var kept := Store.old_path.replace(".json", " (old).json")
	ok(FileAccess.file_exists(kept) and not FileAccess.file_exists(Store.old_path), "old file kept, renamed")
	for f in ["settings.json", "settings.json.bak"]:
		DirAccess.remove_absolute(Store.root.path_join(f))
	Store.club().events[0].name = "Changed"
	Store.save()
	Store.load_data()
	eq(Store.club().events.map(func(x): return x.name), ["Changed", "Second"], "old file isn't read again")
	eq(Store.data.movements.size(), 1, "movements came too")
	eq(Store.data.next_id, 9, "ids carry on")
	# A move that stopped half way starts again.
	wipe(Store.root)
	DirAccess.rename_absolute(kept, Store.old_path)
	Store.load_data()
	DirAccess.rename_absolute(kept, Store.old_path)
	DirAccess.remove_absolute(Store.root.path_join("settings.json"))
	DirAccess.remove_absolute(Store.root.path_join("settings.json.bak"))
	DirAccess.remove_absolute(Store.root.path_join("events/2026-12-31 Second (4).json"))
	Store.load_data()
	eq(Store.club().events.size(), 2, "unfinished move starts again")
	Store.load_data()
	eq(Store.load_message, "", "without leaving copies")
	DirAccess.remove_absolute(kept)
	wipe(Store.root)
	put(Store.old_path, "{broken")
	Store.load_data()
	ok("older data file" in Store.load_message, "unreadable old file reported")
	ok(FileAccess.file_exists(Store.old_path), "and left alone")
	DirAccess.remove_absolute(Store.old_path)

func exports() -> void:
	wipe(Store.root)
	Store.load_data()
	var c = Store.add_club("Test")
	var e = Store.add_event(c, "Tuesday", "2027-01-05")
	e.pairs = [[Store.add_member(c, "Zoë").id, Store.add_member(c, "Li, \"Bo\" <b>").id]]
	e.movement = Movement.howell(2)
	Store.fit_pairs(e)
	for i in range(1, 4):
		e.pairs[i] = [Store.add_member(c, "P%d" % i).id, Store.add_member(c, "Q%d" % i).id]
	for r in Matchpoints.schedule(e):
		e.results[r.key] = "1NTN="
	var h := Exporter.results_html(c, e)
	ok("&lt;b&gt;" in h and not "\"Bo\" <b>" in h, "names escaped")
	ok(not "Provisional" in h, "final")
	ok("\"Li, \"\"Bo\"\" <b>\"" in Exporter.ranking_csv(c, e), "csv quoting")
	var rk := Exporter.ranking_html(c, e)
	var bd := Exporter.boards_html(c, e)
	ok("Matchpoints" in rk and "P3 &amp; Q3" in rk and not "Board 1 " in rk, "ranking alone")
	ok("Board 3 " in bd and "P3 &amp; Q3" in bd and not "Place" in bd, "boards alone")
	ok(h.find("Place") > 0 and h.find("Place") < h.find("Board 1 "), "both together, ranking first")
	ok("&lt;b&gt;" in bd and not "\"Bo\" <b>" in bd, "names escaped on boards")
	ok("Pair 4: P3" in Exporter.scorecards_html(c, e), "scorecards")
	for page in [h, rk, bd, Exporter.scorecards_html(c, e), Exporter.movement_html(c, e)]:
		var pdf := Pdf.from_html(page)
		eq(pdf.slice(0, 5).get_string_from_ascii(), "%PDF-", "pdf starts")
		ok(pdf.slice(-6).get_string_from_ascii() == "%%EOF\n", "pdf ends")
	var tree := Pdf._parse(rk)
	eq(tree.title, "Tuesday ranking", "pdf title")
	eq(tree.children[0].runs[0][0], "Tuesday: Ranking", "pdf heading")
	ok(tree.children[-1].children.any(func(r): return Pdf.new()._plain(r.children[2]) == "Zoë & Li, \"Bo\" <b>"), "names whole in pdf")
	var face := Pdf.Face.new(load("res://fonts/OpenSans-Regular.ttf").data, "OpenSans-Regular")
	ok(face.glyph(0x141) > 0 and face.glyph(0x416) > 0 and face.glyph(0x4E00) == 0, "letters found in the font")
	Store.data.print_pdf = true
	Store.save()
	Store.load_data()
	eq(Store.data.print_pdf, true, "remembers the PDF tick box")
	ok("Table 2" in Exporter.movement_html(c, e), "cards")
	eq(Exporter.boards_csv(c, e).split("\r\n").size(), 1 + 6 + 1, "one csv line per result")
	eq(Exporter.slug("Duplicate Friday 1"), "duplicate-friday-1", "plain file name")
	eq(Exporter.slug(" Zoë's / Men’s: Pairs! "), "zoës-mens-pairs", "awkward file name")
	eq(Exporter.event_file(e, "results.pdf"), "2027-01-05-tuesday-results.pdf", "event file")
	c = Store.club() # loading made new copies
	e = c.events[0]
	var twin = Store.add_event(Store.add_club("Other"), "TUESDAY", "2027-01-05")
	var two = Store.add_event(c, "Tuesday 2", "2027-01-05")
	var later = Store.add_event(c, "Tuesday", "2027-01-12")
	eq([e, twin, two, later].map(func(x): return Exporter.event_file(x, "a")),
		["2027-01-05-tuesday-a", "2027-01-05-tuesday-2-a", "2027-01-05-tuesday-2-2-a", "2027-01-12-tuesday-a"], "no two events share a file")
	later.name = "???"
	eq(Exporter.event_file(later, "a"), "2027-01-12-event-a", "a name with no letters")
	eq(Pdf._parse(Exporter.titled(rk, "x-ranking")).title, "x-ranking", "page title for the browser to suggest")
	eq(Exporter.folder(), Exporter.usual_folder(), "usual folder")
	Store.data.results_folder = "/tmp/Club results"
	Store.save()
	Store.load_data()
	eq(Exporter.folder(), "/tmp/Club results", "remembers the results folder")
	Store.data.results_folder = ""
	eq(Exporter.safe("../a/b:c"), "-a-b-c", "safe names")

func seasons() -> void:
	wipe(Store.root)
	Store.load_data()
	var c := Store.add_club("Season Club")
	var m := []
	for i in 9:
		m.append(Store.add_member(c, "M%d" % i).id)
	var s := Store.add_season(c, "2026-27")
	# Two boards round a two-table Howell, with the same score everywhere, except where changed.
	var event := func(date: String, seats: Array, best_first: bool) -> Dictionary:
		var e := Store.add_event(c, "E " + date, date, s.id)
		e.movement = Movement.howell(2)
		e.pairs = seats
		for r in Matchpoints.schedule(e):
			e.results[r.key] = "1NTN="
			if best_first and 1 in [r.ns, r.ew]:
				e.results[r.key] = "7NTN=" if r.ns == 1 else "7NTN-5"
		return e
	var flat: Dictionary = event.call("2026-10-01", [[m[0], m[1]], [m[2], m[3]], [m[4], m[5]], [m[6], m[7]]], false)
	var c1 := Season.compute(c, s)
	eq(c1.players.size(), 8, "eight players")
	ok(c1.players.all(func(p): return p.average == 50.0 and Season.place_text(p) == "1="), "all level")
	var win: Dictionary = event.call("2026-10-08", [[m[1], m[0]], [m[2], m[8]], [m[4], m[5]], [m[6], m[7]]], true)
	var top: float = Matchpoints.compute(win).pairs[1].pct
	ok(top > 50, "pair 1 wins the second event")
	c1 = Season.compute(c, s)
	eq(c1.players[0].name, "M0", "best average first")
	eq(Season.place_text(c1.players[0]), "1=", "partners tie")
	ok(absf(c1.players[0].average - (50 + top) / 2) < 0.0001, "average of two events")
	eq([c1.pairs[0].name, c1.pairs[0].played], ["M0 & M1", 2], "partners in either order are one pair")
	eq(c1.pairs.size(), 5, "a new partner makes a new pair")
	eq(c1.done.map(func(d): return d.winners.size()), [4, 1], "winners")
	s.best = 1
	c1 = Season.compute(c, s)
	ok(absf(c1.players[0].average - top) < 0.0001 and c1.players[0].counted == 1 and c1.players[0].played == 2, "only the best counts")
	s.best = 0
	s.least = 2
	c1 = Season.compute(c, s)
	eq(c1.players.filter(func(p): return not p.ranked).map(func(p): return p.name).size(), 2, "too few events")
	eq(Season.place_text(c1.players[-1]), "", "no place")
	win.results.erase(win.results.keys()[0])
	c1 = Season.compute(c, s)
	eq([c1.done.size(), c1.open.size()], [1, 1], "an unfinished event waits")
	eq(c1.players[0].played, 1, "and doesn't count")
	ok("M0 &amp; M1" in Exporter.season_html(c, s), "season page")
	eq(Exporter.season_file(c, s, "rankings.pdf"), "2026-10-01-2026-27-rankings.pdf", "season file, dated by the last event counted")
	ok(Pdf.from_html(Exporter.season_html(c, s)).size() > 1000, "season pdf")
	eq(Exporter.season_csv(c, s, "pairs").split("\r\n").size(), 1 + 4 + 1, "season spreadsheet")
	# Saving, and getting seasons back from the events if the club's file is lost.
	Store.save()
	Store.load_data()
	eq(Store.club().seasons, [{"id": s.id, "name": "2026-27", "best": 0, "least": 2}], "season saved")
	eq(Store.club().season, s.id, "last season remembered")
	for f in DirAccess.get_files_at(Store.root.path_join("clubs")):
		DirAccess.remove_absolute(Store.root.path_join("clubs").path_join(f))
	Store.load_data()
	eq(Store.club().seasons.map(func(x): return x.name), ["2026-27"], "season rebuilt from events")
	eq(Store.club().events.map(func(x): return x.season), [s.id, s.id], "events still in it")
	ok(Store.new_id() > s.id, "season ids aren't reused")
	Store.delete_season(Store.club(), Store.club().seasons[0])
	Store.save()
	Store.load_data()
	eq([Store.club().seasons, Store.club().events.map(func(x): return x.season)], [[], [0, 0]], "deleting a season keeps its events")
	# Files from before seasons.
	var ef := Store.root.path_join("events/2026-10-01 E 2026-10-01 (%d).json" % flat.id)
	var old = JSON.parse_string(FileAccess.get_file_as_string(ef))
	old.event.erase("season")
	put(ef, JSON.stringify(old))
	Store.load_data()
	eq([Store.club().events[0].season, Store.load_message], [0, ""], "events from before seasons open")

func dates() -> void:
	for t in ["2027-01-05", "2028-02-29", "2000-02-29", "2026-12-31"]:
		ok(Calendar.valid(t), t + " is a date")
	for t in ["2027-02-29", "2100-02-29", "2027-04-31", "2027-13-01", "2027-00-10", "2027-01-00", "5 Jan", "", "2027-1-5", "0000-01-01"]:
		ok(not Calendar.valid(t), t + " isn't a date")
	eq(Calendar.blanks(2027, 1), 4, "January 2027 starts on a Friday")
	eq(Calendar.blanks(2026, 6), 0, "June 2026 starts on a Monday")
	eq(Calendar.blanks(2026, 11), 6, "November 2026 starts on a Sunday")

func seating() -> void:
	var e := {"pairs": [[1, 2], [3, 4], [5, 0]], "movement": null, "results": {}, "adjust": {}}
	var move := func(what, to, want, tag):
		var x: Dictionary = e.duplicate(true)
		ok(Seating.apply(x, what, to), tag + " allowed")
		eq(x.pairs, want, tag)
	move.call({"member": 9}, {"slot": [2, 1]}, [[1, 2], [3, 4], [5, 9]], "member to gap")
	move.call({"member": 9}, {"slot": [0, 0]}, [[9, 2], [3, 4], [5, 0]], "member replaces player")
	move.call({"member": 9}, {"row": 2}, [[1, 2], [3, 4], [5, 9]], "member to pair with gap")
	move.call({"member": 9}, {"new": true}, [[1, 2], [3, 4], [5, 0], [9, 0]], "member starts a pair")
	move.call({"player": [0, 1]}, {"slot": [1, 0]}, [[1, 3], [2, 4], [5, 0]], "players swap")
	move.call({"player": [0, 0]}, {"slot": [0, 1]}, [[2, 1], [3, 4], [5, 0]], "partners swap")
	move.call({"player": [2, 0]}, {"out": true}, [[1, 2], [3, 4]], "player out, empty pair goes")
	move.call({"player": [0, 1]}, {"row": 2}, [[1, 0], [3, 4], [5, 2]], "player to other pair")
	move.call({"player": [0, 1]}, {"new": true}, [[1, 0], [3, 4], [5, 0], [2, 0]], "player starts a pair")
	move.call({"pair": 0}, {"row": 1}, [[3, 4], [1, 2], [5, 0]], "pairs swap")
	move.call({"pair": 0}, {"slot": [2, 1]}, [[5, 0], [3, 4], [1, 2]], "pair dropped on a player swaps pairs")
	move.call({"pair": 0}, {"out": true}, [[3, 4], [5, 0]], "pair out")
	for no in [[{"member": 9}, {"row": 0}], [{"pair": 1}, {"row": 1}], [{"player": [0, 0]}, {"slot": [0, 0]}],
			[{"player": [0, 0]}, {"row": 1}], [{"pair": 0}, {"new": true}], [{"member": 9}, {"out": true}], [{}, {"row": 1}]]:
		ok(not Seating.apply(e, no[0], no[1]), "refuses %s" % [no])
	e.movement = Movement.howell(2)
	e.pairs.append([0, 0])
	move.call({"pair": 0}, {"row": 3}, [[0, 0], [3, 4], [5, 0], [1, 2]], "pair to empty seat")
	move.call({"player": [2, 0]}, {"out": true}, [[1, 2], [3, 4], [0, 0], [0, 0]], "seat stays")
	move.call({"member": 9}, {"new": true}, [[1, 2], [3, 4], [5, 0], [9, 0]], "new pair takes empty seat")
	e.results = {"1,1,1": "P"}
	ok(not Seating.allowed(e, {"pair": 0}, {"row": 1}), "pairs fixed once scored")
	ok(Seating.allowed(e, {"player": [0, 0]}, {"slot": [1, 0]}), "players still movable")

func importing() -> void:
	var want := Movement.adjusted(Movement.share_relay(6), 6, 1)
	for f in ["6W", "6W-as-listed"]:
		var got := MovementCsv.read(FileAccess.get_file_as_string("res://tests/%s.csv" % f), "x")
		ok(got.has("movement"), "%s imports: %s" % [f, got.get("error", "")])
		eq(got.movement.rounds, want.rounds, f + " is the arrow-switched share and relay")
		eq([got.movement.name, got.movement.tables, got.movement.pairs, got.movement.sets], ["6W", 6, 12, 6], f + " details")
		ok(Movement.check(got.movement).errors.is_empty(), f + " legal")
		ok(not Movement.two_winners(got.movement), f + " one winner")
		eq(got.notes.size(), 1 if f == "6W" else 2, f + " notes")
	# Every standard movement survives a trip through the format, shuffled, with other separators.
	seed(1)
	for t in range(2, 12):
		for base in Movement.standards(t):
			var lines := []
			for r in base.rounds.size():
				for i in t:
					lines.append("%d;%d;%d;%d;%d" % ([base.rounds[r][i][2], r + 1, i + 1] + base.rounds[r][i].slice(0, 2)))
			lines.shuffle()
			var got := MovementCsv.read("\uFEFFName;\"Trip; %d\"\r\nBoards per set;3\r\n\r\nSet;Round;Table;N/S;E/W\r\n" % t + "\r\n".join(lines) + "\r\n", "x")
			ok(got.has("movement"), "trip %s %d %s" % [base.name, t, got.get("error", "")])
			eq(got.movement.rounds, base.rounds, "trip rounds")
			eq([got.movement.name, got.movement.per_set, got.notes], ["Trip; %d" % t, 3, []], "trip details")
	var top := "Round,Table,NS,EW,Set\n"
	for bad in [["", "heading"], ["hello", "heading"], [top, "no lines"], [top + "1,1,1,x,1", "Line 2"], [top + "1,1,1,2", "Line 2"],
			[top + "1,1,1,2,1\n1,1,3,4,2", "already"], [top + "1,1,1,2,1\n3,1,1,2,2", "Round 2"], [top + "1,99,1,2,1", "up to"],
			["Round,Table,NS,EW\n1,1,1,2", "Set column"], ["Set,Line,NS,EW\n1,1,1,2\n1,2,3,4", "Round and Table"],
			["Tables,1\n" + top + "1,1,1,2,1\n1,2,3,4,2", "says 1 tables"], ["Tables,lots\n" + top + "1,1,1,2,1", "sensible"]]:
		ok(bad[1] in MovementCsv.read(bad[0], "x").get("error", ""), "%s -> %s" % [bad[0].c_escape(), MovementCsv.read(bad[0], "x").get("error", "accepted")])
	var idle := MovementCsv.read("Tables,3\nWinners,1\n" + top + "1,1,1,2,1\n2,2,1,3,2", "Idle")
	eq(idle.movement.rounds, [[[1, 2, 1], [0, 0, 0], [0, 0, 0]], [[0, 0, 0], [1, 3, 2], [0, 0, 0]]], "idle tables")
	eq(idle.movement.name, "Idle", "name from the file")
	# What is exported comes back the same.
	var made := []
	for t in range(2, 9):
		for base in Movement.standards(t):
			made.append(Movement.adjusted(base, base.rounds.size(), 1 if t % 2 else 0))
	var odd: Dictionary = Movement.mitchell(5)
	odd.rounds[1][2] = [0, 0, 0] # an idle table
	for r in [2, 4]: # blank rounds, one of them last
		odd.rounds[r] = range(5).map(func(_i): return [0, 0, 0])
	odd.merge({"tables": 6, "sets": 7, "winners": 1}, true)
	for r in odd.rounds:
		r.append([0, 0, 0])
	made.append(odd)
	var names := ["6W", "Club, \"five\" table", "NS, EW; spécial", "=five", "-", "'quoted'", "Round,NS;EW"]
	for i in made.size():
		var was: Dictionary = made[i]
		was.merge({"name": names[i % names.size()], "per_set": i % 16 + 1}, true)
		var back := MovementCsv.read(MovementCsv.write(was), "x")
		ok(back.has("movement"), "export %s %s" % [was.name, back.get("error", "")])
		for k in ["name", "tables", "sets", "per_set", "rounds"]:
			eq(back.movement[k], was[k], "exported " + k)
		eq(Movement.two_winners(back.movement), Movement.two_winners(was), "exported winners")
		eq(back.notes, [], "exported notes")
	ok("says 1 rounds" in MovementCsv.read("Rounds,1\n" + top + "1,1,1,2,1\n2,1,1,3,2", "x").get("error", ""), "too few rounds")
	# One winner by choice, with no arrow-switching.
	var m := Movement.mitchell(5)
	ok(Movement.two_winners(m), "Mitchell has two")
	m.winners = 1
	ok(not Movement.two_winners(m) and Movement.sides_fixed(m), "one if asked")
	eq(Matchpoints.compute(make_event(m)).groups.size(), 1, "ranked together")

func updates() -> void:
	for c in [["0.5", "0.4", true], ["0.10", "0.9", true], ["1.0", "0.9.9", true], ["0.5", "0.5", false], ["0.5", "0.5.0", false], ["0.4.9", "0.5", false], ["0.5.1", "0.5", true]]:
		eq(Updater.newer(c[0], c[1]), c[2], "%s newer than %s" % [c[0], c[1]])
	Updater.repository = "me/app"
	var zip := PackedByteArray([1, 2, 3])
	var release := func(tag: String, name: String, url: String, digest: String) -> String:
		return JSON.stringify({"tag_name": tag, "body": null, "assets": [{"name": "other.txt"}, {"name": name, "browser_download_url": url, "digest": digest, "size": 3}]})
	var good := "https://github.com/me/app/releases/download/v9.1/" + Updater.asset
	eq(Updater.read_release(release.call("v9.1", Updater.asset, good, "sha256:ab")).get("version"), "9.1", "reads a release")
	for bad in [["v9.1", "x.zip", good, "sha256:ab"], ["latest", Updater.asset, good, "sha256:ab"], ["v9.1", Updater.asset, "https://elsewhere.example/a.zip", "sha256:ab"], ["v9.1", Updater.asset, good, ""]]:
		eq(Updater.read_release(release.callv(bad)), {}, "refuses release %s" % [bad])
	for bad in ["", "[]", "{}", "<html>"]:
		eq(Updater.read_release(bad), {}, "refuses answer " + bad)
	# Against a small web server of our own.
	var server := TCPServer.new()
	server.listen(0, "127.0.0.1")
	var here := "http://127.0.0.1:%d" % server.get_local_port()
	Updater.api = here
	Updater.site = here
	Updater.work = ProjectSettings.globalize_path("user://test-updates")
	var replies := {}
	var serving := [true]
	var serve := func():
		while serving[0]:
			if server.is_connection_available():
				var p := server.take_connection()
				var asked := ""
				while not "\r\n\r\n" in asked:
					p.poll()
					asked += p.get_utf8_string(p.get_available_bytes()) if p.get_available_bytes() > 0 else ""
					await get_tree().process_frame
				var r: Array = replies.get(asked.get_slice(" ", 1), [404, PackedByteArray()])
				p.put_data(("HTTP/1.1 %d X\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % [r[0], r[1].size()]).to_utf8_buffer())
				p.put_data(r[1])
				p.disconnect_from_host()
			await get_tree().process_frame
	serve.call()
	var ask := "/repos/me/app/releases/latest"
	await Updater.check()
	ok(Updater.state == Updater.FAILED and "published" in Updater.problem, "nothing published")
	var file := here + "/me/app/releases/download/v9.1/" + Updater.asset
	replies[ask] = [200, release.call("v" + Updater.version(), Updater.asset, file, "sha256:ab").to_utf8_buffer()]
	await Updater.check()
	eq(Updater.state, Updater.CURRENT, "up to date")
	replies[ask] = [200, release.call("v9.1", Updater.asset, file, "sha256:ab").to_utf8_buffer()]
	await Updater.check()
	eq(Updater.state, Updater.AVAILABLE, "new version found")
	await Updater.download()
	ok(Updater.state == Updater.FAILED and "didn't finish" in Updater.problem, "missing download")
	replies["/me/app/releases/download/v9.1/" + Updater.asset] = [200, zip]
	await Updater.download()
	ok(Updater.state == Updater.FAILED and "damaged" in Updater.problem, "damaged download refused")
	serving[0] = false
	# The swap, and putting things back when it can't be done.
	var w := Updater.work
	for d in ["old.app", "new.app"]:
		DirAccess.make_dir_recursive_absolute(w.path_join(d))
		FileAccess.open(w.path_join(d + "/name"), FileAccess.WRITE).store_string(d)
	var here_now := func(): return FileAccess.get_file_as_string(w.path_join("old.app/name"))
	ok(Updater.swap(w.path_join("gone.app"), w.path_join("old.app"), w.path_join("aside.app")) != "", "no new app")
	ok(Updater.swap(w.path_join("new.app"), w.path_join("old.app"), w.path_join("no/such/aside.app")) != "", "old app can't move")
	eq(here_now.call(), "old.app", "old app still there")
	eq(Updater.swap(w.path_join("new.app"), w.path_join("old.app"), w.path_join("aside.app")), "", "swaps")
	eq(here_now.call(), "new.app", "new app in place")
	eq(FileAccess.get_file_as_string(w.path_join("aside.app/name")), "old.app", "old app kept aside")
	Updater._clear(w)
	ok(not DirAccess.dir_exists_absolute(w), "cleared away")

## tools/test_sync.sh checks the rest of cloud sync, with the Firebase emulators.
func merging() -> void:
	var clashes := []
	var base := {"a": 1, "b": 2, "c": {"x": 1}, "d": 4}
	eq(Merge.values(base, {"a": 9, "b": 2, "c": {"x": 1, "y": 2}}, {"a": 1, "c": {"x": 5}, "d": 4}, clashes), {"a": 9, "c": {"x": 5, "y": 2}}, "both sides' changes")
	eq(clashes, [], "no clash")
	eq(Merge.values({"a": 1}, {"a": 2}, {}, clashes), {"a": 2}, "a change beats a deletion")
	eq(Merge.values({"a": 1}, {"a": 2}, {"a": null}, clashes), {"a": null}, "theirs is kept")
	eq(clashes, [[["a"], 2, null]], "and the clash noted")
	eq(Sync.clean_emails("Anne@Example.com, bill@example.com\nx'];//\nanne@example.com"), ["anne@example.com", "bill@example.com"], "only real addresses reach the rules")
	Store.shared = true
	var ids := range(50).map(func(_i): return Store.new_id())
	Store.shared = false
	ok(ids[49] > ids[0] and ids[49] < 9007199254740991, "shared ids rise, and fit in JSON")

## Each help link has to lead to a heading in the README.
func helping() -> void:
	var anchors := []
	var strip := RegEx.create_from_string("[^a-z0-9 -]")
	for line in FileAccess.get_file_as_string("res://README.md").split("\n"):
		if line.begins_with("##"):
			anchors.append(strip.sub(line.lstrip("# ").to_lower(), "", true).replace(" ", "-"))
	for page in Updater.HELP:
		ok(Updater.HELP[page] in anchors, "help for %s: %s" % [page, Updater.HELP[page]])
	for m in RegEx.create_from_string("\\]\\(#([^)]+)\\)").search_all(FileAccess.get_file_as_string("res://README.md")):
		ok(m.get_string(1) in anchors, "README link to " + m.get_string(1))
	ok(Sync.rules(["anne@example.com", "bill@example.com"]).strip_edges() in FileAccess.get_file_as_string("res://README.md"), "the README shows the rules the app makes")

func connecting() -> void:
	var c := Net.certificates()
	ok(c != null and c.save_to_string().count("BEGIN") > 100, "the certificate list opens")
	eq(Net.host_of("https://a.example.com:8/v1/x?k=https://b"), "a.example.com", "host")
	var said := {}
	for r in [HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR, HTTPRequest.RESULT_CONNECTION_ERROR]:
		said[Net.why(r, "a.example.com")] = true
	eq(said.size(), 4, "each failure has its own message")

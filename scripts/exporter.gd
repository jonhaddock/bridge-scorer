class_name Exporter
## Writes results and table cards as web pages (to print or save as PDF) and spreadsheets.

const CSS := "body{font:14px -apple-system,'Segoe UI',Helvetica,Arial,sans-serif;color:#1c2b26;margin:32px;max-width:960px}h1{font-size:24px;margin:0}h2{font-size:17px;margin:28px 0 8px}h3{font-size:14px;margin:18px 0 6px}p{margin:4px 0;color:#53635d}table{border-collapse:collapse;width:100%}th{text-align:left;font-size:12px;color:#53635d;border-bottom:2px solid #1f6b52;padding:4px 8px}td{border-bottom:1px solid #dde4e1;padding:4px 8px}.n{text-align:right;font-variant-numeric:tabular-nums}.b{break-inside:avoid}.g{display:grid;grid-template-columns:1fr 1fr;gap:0 28px}.key{columns:2;column-gap:28px}.key b{display:inline-block;width:24px}.new{break-before:page}@media print{body{margin:0;font-size:11px}}"

## Where results go: the folder chosen in Settings, or the usual one.
static func folder() -> String:
	return Store.data.results_folder if Store.data.results_folder != "" else usual_folder()

static func usual_folder() -> String:
	var base := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if base == "":
		base = ProjectSettings.globalize_path("user://")
	return base.path_join("Bridge Scorer")

## A name for use inside a file name: "Duplicate Friday 1" becomes "duplicate-friday-1".
static func slug(s: String) -> String:
	var out := RegEx.create_from_string("['’]").sub(s.to_lower(), "", true)
	out = RegEx.create_from_string("[^\\p{L}\\p{M}\\p{N}]+").sub(out, "-", true)
	return out.left(80).trim_prefix("-").trim_suffix("-")

## Such as 2026-12-11-duplicate-friday-1-results.html, where what is "results.html".
static func event_file(event: Dictionary, what: String) -> String:
	var same_day := []
	for c in Store.data.clubs:
		same_day += c.events.filter(func(e): return e.date == event.date)
	return "%s-%s-%s" % [event.date, _unique(event, same_day, "event"), what]

## Dated by the last event that counts, so printing the same rankings again replaces the file.
static func season_file(club: Dictionary, season: Dictionary, what: String) -> String:
	var done: Array = Season.compute(club, season).done
	var date: String = done[-1].event.date if not done.is_empty() else Calendar.today()
	var all := []
	for c in Store.data.clubs:
		all += c.seasons
	return "%s-%s-%s" % [date, _unique(season, all, "season"), what]

## Everything goes in one folder, so when names are the same, the ones added later get -2, -3 and so on.
static func _unique(x: Dictionary, among: Array, unnamed: String) -> String:
	var list := among.duplicate()
	list.sort_custom(func(a, b): return a.id < b.id)
	var used := {}
	for y in list:
		var base := slug(y.name) if slug(y.name) != "" else unnamed
		var t := base
		var n := 2
		while used.has(t):
			t = "%s-%d" % [base, n]
			n += 1
		if y.id == x.id:
			return t
		used[t] = true
	return slug(x.name) if slug(x.name) != "" else unnamed

## Browsers suggest a page's title as the file name when saving it as a PDF.
static func titled(page: String, title: String) -> String:
	var from := page.find("<title>") + 7
	return page.left(from) + esc(title) + page.substr(page.find("</title>"))

static func safe(s: String) -> String:
	var out := ""
	for ch in s:
		out += "-" if ch in "/\\:*?\"<>|" or ch.unicode_at(0) < 32 else ch
	out = out.strip_edges().lstrip(".")
	return out.left(80) if out != "" else "Untitled"

static func esc(s) -> String:
	return str(s).xml_escape(true)

static func _page(title: String, body: String) -> String:
	return "<!DOCTYPE html><html lang=\"en\"><meta charset=\"utf-8\"><title>%s</title><style>%s</style><body>%s</body></html>" % [esc(title), CSS, body]

static func _tr(cells: Array, right := [], tag := "td") -> String:
	var s := "<tr>"
	for i in cells.size():
		s += "<%s%s>%s</%s>" % [tag, " class=\"n\"" if i in right else "", esc(cells[i]), tag]
	return s + "</tr>"

static func score_text(row: Dictionary, side: String) -> String:
	if row.res.kind != "score":
		return ""
	var v: int = row.res.ns if side == "ns" else -row.res.ns
	return str(v) if v > 0 or (v == 0 and side == "ns") else ""

## Ranking and boards together, for sharing as one file.
static func results_html(club: Dictionary, event: Dictionary) -> String:
	var res := Matchpoints.compute(event)
	return _page("%s results" % event.name, _heading(club, event, res, "") + _ranking(club, event, res)
		+ "<h2 class=\"new\">Boards</h2>" + _boards(res))

static func ranking_html(club: Dictionary, event: Dictionary) -> String:
	var res := Matchpoints.compute(event)
	return _page("%s ranking" % event.name, _heading(club, event, res, "Ranking") + _ranking(club, event, res))

static func boards_html(club: Dictionary, event: Dictionary) -> String:
	var res := Matchpoints.compute(event)
	var h := _heading(club, event, res, "Results by board") + "<h2>Pairs</h2><div class=\"key\">"
	var ids: Array = res.pairs.keys()
	ids.sort()
	for p in ids:
		h += "<div><b>%d</b> %s</div>" % [p, esc(Store.pair_name(club, event, p))]
	return _page("%s boards" % event.name, h + "</div><h2>Boards</h2>" + _boards(res))

static func _heading(club: Dictionary, event: Dictionary, res: Dictionary, part: String) -> String:
	var h := "<h1>%s</h1><p>%s, %s</p><p>%s, %d tables. %s</p>" % [esc(event.name + (": " + part if part != "" else "")), esc(club.name), esc(event.date),
		esc(event.movement.name), event.movement.tables, esc(Movement.summary(event.movement))]
	if res.entered < res.expected:
		h += "<p><b>Provisional: %d of %d results entered.</b></p>" % [res.entered, res.expected]
	return h

static func _ranking(club: Dictionary, event: Dictionary, res: Dictionary) -> String:
	var h := ""
	for g in res.groups:
		h += "<h2>%s</h2><table>" % g.title + _tr(["Place", "Pair", "Players", "Boards", "Matchpoints", "Maximum", "%"], [3, 4, 5, 6], "th")
		for r in g.rows:
			h += _tr([Matchpoints.place_text(r), r.pair, Store.pair_name(club, event, r.pair), r.boards,
				Matchpoints.num(r.mp), Matchpoints.num(r.max), "%.2f" % r.pct], [3, 4, 5, 6])
		h += "</table>"
		for r in g.rows:
			if r.adjust != 0:
				h += "<p>Pair %d includes a director's adjustment of %+.1f matchpoints.</p>" % [r.pair, r.adjust]
	return h

static func _boards(res: Dictionary) -> String:
	var h := "<div class=\"g\">"
	var nums: Array = res.boards.keys()
	nums.sort()
	for b in nums:
		h += "<div class=\"b\"><h3>Board %d <small>(dealer %s, vulnerable: %s)</small></h3><table>" % [b, Score.dealer(b), Score.vulnerability(b)]
		h += _tr(["NS", "EW", "Contract", "NS +", "EW +", "NS mp", "EW mp"], [3, 4, 5, 6], "th")
		var rows: Array = res.boards[b].duplicate()
		rows.sort_custom(func(a, c): return a.ns < c.ns)
		for r in rows:
			h += _tr([r.ns, r.ew, r.res.get("label", ""), score_text(r, "ns"), score_text(r, "ew"),
				Matchpoints.num(r.ns_mp), Matchpoints.num(r.ew_mp)], [3, 4, 5, 6])
		h += "</table></div>"
	return h + "</div>"

static func scorecards_html(club: Dictionary, event: Dictionary) -> String:
	var res := Matchpoints.compute(event)
	var h := "<h1>%s: pair scorecards</h1><p>%s, %s</p>" % [esc(event.name), esc(club.name), esc(event.date)]
	var ids: Array = res.pairs.keys()
	ids.sort()
	for p in ids:
		h += "<div class=\"b\"><h3>Pair %d: %s, %.2f%%</h3><table>" % [p, esc(Store.pair_name(club, event, p)), res.pairs[p].pct]
		h += _tr(["Round", "Board", "Seat", "Opponents", "Contract", "Score", "Matchpoints"], [5, 6], "th")
		for r in res.rows:
			if r.ns != p and r.ew != p:
				continue
			var ns: bool = r.ns == p
			var sc := "" if r.res.kind != "score" else str(r.res.ns if ns else -r.res.ns)
			h += _tr([r.round, r.board, "NS" if ns else "EW", Store.pair_name(club, event, r.ew if ns else r.ns),
				r.res.get("label", ""), sc, Matchpoints.num(r.ns_mp if ns else r.ew_mp)], [5, 6])
		h += "</table></div>"
	return _page("%s scorecards" % event.name, h)

static func movement_html(club: Dictionary, event: Dictionary) -> String:
	var m: Dictionary = event.movement
	var h := "<h1>%s</h1><p>%s, %s</p><p>%s, %d tables, %d boards. %s</p><p>%s</p><h2>Starting positions</h2><table>" % [esc(event.name),
		esc(club.name), esc(event.date), esc(m.name), m.tables, Movement.total_boards(m), esc(Movement.summary(m)), esc(m.note)]
	h += _tr(["Pair", "Players", "Starts at"], [], "th")
	for p in range(1, int(m.pairs) + 1):
		h += _tr([p, Store.pair_name(club, event, p), Movement.seat(m, p)])
	h += "</table><h2 class=\"new\">Table cards</h2>"
	for t in m.tables:
		h += "<div class=\"b\"><h3>Table %d</h3><table>" % (t + 1) + _tr(["Round", "North-South", "East-West", "Boards"], [], "th")
		for r in m.rounds.size():
			var c: Array = m.rounds[r][t]
			if c[2] == 0:
				h += _tr([r + 1, "Table not in use", "", ""])
			else:
				h += _tr([r + 1, "%d  %s" % [c[0], Store.pair_name(club, event, c[0])], "%d  %s" % [c[1], Store.pair_name(club, event, c[1])], Movement.set_label(m, c[2])])
		h += "</table></div>"
	return _page("%s table cards" % event.name, h)

static func season_html(club: Dictionary, season: Dictionary) -> String:
	var c := Season.compute(club, season)
	var h := "<h1>%s: season rankings</h1><p>%s</p><p>%d finished event%s. %s</p>" % [esc(season.name), esc(club.name), c.done.size(), "" if c.done.size() == 1 else "s", Season.rule(season)]
	if not c.open.is_empty():
		h += "<p><b>Not counted until every result is in: %s.</b></p>" % ", ".join(c.open.map(func(e): return "%s (%s)" % [esc(e.name), esc(e.date)]))
	for by in [["players", "Players"], ["pairs", "Pairs"]]:
		if c[by[0]].is_empty():
			continue
		h += "<h2>%s</h2><table>" % by[1] + _tr(["Place", by[1], "Events", "Counted", "Best %", "Average %"], [2, 3, 4, 5], "th")
		for r in c[by[0]]:
			h += _tr([Season.place_text(r), r.name, r.played, r.counted, "%.2f" % r.best, "%.2f" % r.average], [2, 3, 4, 5])
		h += "</table>"
	if not c.done.is_empty():
		h += "<h2>Events</h2><table>" + _tr(["Date", "Event", "Winners"], [], "th")
		for d in c.done:
			h += _tr([d.event.date, d.event.name, "; ".join(d.winners)])
		h += "</table>"
	return _page("%s season rankings" % season.name, h)

static func season_csv(club: Dictionary, season: Dictionary, by: String) -> String:
	var rows := [["Place", "Player" if by == "players" else "Pair", "Events", "Counted", "Best percent", "Average percent"]]
	for r in Season.compute(club, season)[by]:
		rows.append([Season.place_text(r), r.name, r.played, r.counted, "%.2f" % r.best, "%.2f" % r.average])
	return csv(rows)

static func csv(rows: Array) -> String:
	var out := "\uFEFF" # lets Excel read accented names
	for r in rows:
		out += ",".join(r.map(func(v):
			var s := str(v)
			if v is String and s != "" and s[0] in "=+-@":
				s = "'" + s # stop spreadsheets treating names as formulas
			return "\"" + s.replace("\"", "\"\"") + "\"" if "," in s or "\"" in s or "\n" in s else s)) + "\r\n"
	return out

static func ranking_csv(club: Dictionary, event: Dictionary) -> String:
	var rows := [["Section", "Place", "Pair", "Player 1", "Number 1", "Player 2", "Number 2", "Boards", "Matchpoints", "Maximum", "Percent"]]
	for g in Matchpoints.compute(event).groups:
		for r in g.rows:
			var who := []
			for id in event.pairs[r.pair - 1]:
				var m = Store.member(club, id)
				who += [m.name, m.number] if m != null else ["", ""]
			rows.append([g.title, Matchpoints.place_text(r), r.pair] + who + [r.boards, snappedf(r.mp, 0.01), snappedf(r.max, 0.01), "%.2f" % r.pct])
	return csv(rows)

static func boards_csv(club: Dictionary, event: Dictionary) -> String:
	var rows := [["Board", "Round", "Table", "NS pair", "NS players", "EW pair", "EW players", "Result", "NS score", "NS matchpoints", "EW matchpoints"]]
	var all: Array = Matchpoints.compute(event).rows
	all.sort_custom(func(a, b): return a.board < b.board if a.board != b.board else a.ns < b.ns)
	for r in all:
		rows.append([r.board, r.round, r.table, r.ns, Store.pair_name(club, event, r.ns), r.ew, Store.pair_name(club, event, r.ew),
			r.res.get("label", ""), r.res.ns if r.res.kind == "score" else "",
			"" if r.ns_mp == null else snappedf(r.ns_mp, 0.01), "" if r.ew_mp == null else snappedf(r.ew_mp, 0.01)])
	return csv(rows)

## Writes files (text or bytes) into dir. Returns "" if all went well, or a message.
static func write(dir: String, files: Dictionary) -> String:
	if DirAccess.make_dir_recursive_absolute(dir) != OK and not DirAccess.dir_exists_absolute(dir):
		return "Couldn't create the folder %s" % dir
	for f in files:
		var h := FileAccess.open(dir.path_join(f), FileAccess.WRITE)
		if h == null or not (h.store_buffer(files[f]) if files[f] is PackedByteArray else h.store_string(files[f])):
			return "Couldn't write %s" % dir.path_join(f)
		h.close()
	return ""

class_name MovementCsv
## Reads and writes a movement as a CSV file. The format is described in README.md.

const MAX_ROUNDS := 60
const MAX_TABLES := 30
const MAX_SETS := 99

## The text of a file that read() turns back into the same movement.
static func write(m: Dictionary) -> String:
	var rows := [["Name", m.name.strip_edges()], ["Tables", int(m.tables)], ["Board sets", int(m.sets)],
		["Boards per set", int(m.per_set)], ["Winners", 2 if Movement.two_winners(m) else 1]]
	var games := []
	var blank := false
	for r in m.rounds.size():
		var before := games.size()
		for t in m.rounds[r].size():
			var c: Array = m.rounds[r][t]
			if int(c[0]) > 0:
				games.append([r + 1, t + 1, int(c[0]), int(c[1]), int(c[2])])
		blank = blank or games.size() == before
	if blank: # without this, a round with no lines looks like a mistake
		rows.append(["Rounds", m.rounds.size()])
	return Exporter.csv(rows + [["Round", "Table", "NS", "EW", "Set"]] + games)

## Returns {movement, notes: []} or {error}.
static func read(text: String, fallback_name: String) -> Dictionary:
	var lines := _rows(text)
	var info := {}
	var cols := {}
	var games := []
	for i in lines.size():
		var row: Array = lines[i]
		if row.all(func(c): return c == ""):
			continue
		if cols.is_empty():
			var found := _header(row)
			if found.has("ns") and found.has("ew"):
				cols = found
				if not cols.has("set"):
					return _err("The table needs a Set column, saying which board set is played.")
			elif row.size() >= 2:
				info[_plain(row[0])] = row[1]
			continue
		var g := {"line": i + 1}
		for k in cols:
			var v: String = row[cols[k]] if cols[k] < row.size() else ""
			if not v.is_valid_int() or int(v) < 1:
				return _err("Line %d: “%s” isn't a whole number in the %s column." % [i + 1, v, k.to_upper() if k.length() == 2 else k.capitalize()])
			g[k] = int(v)
		games.append(g)
	if cols.is_empty():
		return _err("There is no heading row. The table needs the headings Round, Table, NS, EW and Set.")
	if games.is_empty():
		return _err("There are no lines under the headings.")
	var notes := []
	var m: Dictionary
	if cols.has("round") and cols.has("table"):
		var said: String = info.get("rounds", "")
		if said != "" and (not said.is_valid_int() or int(said) < 1 or int(said) > MAX_ROUNDS):
			return _err("“%s” isn't a sensible number of rounds." % said)
		m = _from_rounds(games, int(said))
	else:
		m = _from_standard(games)
		if not m.has("error"):
			notes.append("The file has no rounds or tables. Its lines match the standard %s exactly, so they were taken from that." % m.source)
			m.erase("source")
	if m.has("error"):
		return m
	m.name = info.get("name", "").strip_edges() if info.get("name", "").strip_edges() != "" else fallback_name
	if m.name.length() > 1 and m.name[0] == "'" and m.name[1] in "=+-@": # added by Exporter.csv
		m.name = m.name.substr(1)
	for x in [["tables", "tables", MAX_TABLES], ["boardsets", "sets", MAX_SETS]]:
		if info.has(x[0]):
			var v: String = info[x[0]]
			if not v.is_valid_int() or int(v) < 1 or int(v) > x[2]:
				return _err("“%s” isn't a sensible number of %s." % [v, "tables" if x[1] == "tables" else "board sets"])
			if int(v) < m[x[1]]:
				return _err("The file says %s %s, but its lines use %d." % [v, "tables" if x[1] == "tables" else "board sets", m[x[1]]])
			m[x[1]] = int(v)
	for row in m.rounds:
		while row.size() < m.tables:
			row.append([0, 0, 0])
	m.pairs = m.tables * 2
	m.per_set = 4
	var per: String = info.get("boardsperset", "")
	if per.is_valid_int() and int(per) >= 1 and int(per) <= 16:
		m.per_set = int(per)
	else:
		notes.append("The file doesn't say how many boards are in a set, so check it is right below.")
	var winners: String = info.get("winners", info.get("numberofwinners", ""))
	if winners == "1":
		m.winners = 1
	elif winners == "2" and not Movement.two_winners(m):
		notes.append("The file says two winners, but pairs change direction, so there will be one overall winner.")
	return {"movement": m, "notes": notes}

## If the file says how many rounds there are, those without lines are blank. Otherwise they are mistakes.
static func _from_rounds(games: Array, said: int) -> Dictionary:
	var top := {"round": 0, "table": 0, "set": 0}
	for g in games:
		for k in top:
			top[k] = maxi(top[k], g[k])
	if top.round > MAX_ROUNDS or top.table > MAX_TABLES or top.set > MAX_SETS:
		return _err("A movement can have up to %d rounds, %d tables and %d board sets." % [MAX_ROUNDS, MAX_TABLES, MAX_SETS])
	if said > 0 and said < top.round:
		return _err("The file says %d rounds, but its lines use %d." % [said, top.round])
	var rounds := []
	for r in maxi(said, top.round):
		var row := []
		for t in top.table:
			row.append([0, 0, 0])
		rounds.append(row)
	var used := {}
	for g in games:
		if rounds[g.round - 1][g.table - 1] != [0, 0, 0]:
			return _err("Line %d: round %d, table %d is already in the file." % [g.line, g.round, g.table])
		rounds[g.round - 1][g.table - 1] = [g.ns, g.ew, g.set]
		used[g.round] = true
	for r in range(1, top.round + 1):
		if said == 0 and not used.has(r):
			return _err("Round %d is missing." % r)
	return _movement(top.table, top.set, rounds)

## Some programs list only sets and pairs. Rounds can't be worked out from that in general, but
## they are known when the lines are those of a standard movement.
static func _from_standard(games: Array) -> Dictionary:
	var want := {}
	var top := 0
	for g in games:
		want["%d,%d,%d" % [g.ns, g.ew, g.set]] = true
		top = maxi(top, maxi(g.ns, g.ew))
	var tables := ceili(top / 2.0)
	if tables >= 2 and tables <= MAX_TABLES and want.size() == games.size() and games.size() % tables == 0:
		var n := games.size() / tables
		for base in Movement.standards(tables):
			if n > base.rounds.size():
				continue
			for arrow in n + 1:
				var m := Movement.adjusted(base, n, arrow)
				if m.rounds.all(func(row): return row.all(func(c): return want.has("%d,%d,%d" % c))):
					var out := _movement(tables, m.sets, m.rounds)
					out.source = base.name + ("" if arrow == 0 else " with %d arrow-switched round%s" % [arrow, "" if arrow == 1 else "s"])
					return out
	return _err("The table needs Round and Table columns. Without them the app can't tell who plays when, and these lines don't match a standard movement.")

static func _movement(tables: int, sets: int, rounds: Array) -> Dictionary:
	return {"id": 0, "name": "", "kind": "custom", "tables": tables, "pairs": tables * 2, "sets": sets,
		"per_set": 4, "rounds": rounds, "note": ""}

static func _header(row: Array) -> Dictionary:
	var names := {"round": "round", "rnd": "round", "table": "table", "tbl": "table", "ns": "ns", "northsouth": "ns",
		"ew": "ew", "eastwest": "ew", "set": "set", "boardset": "set"}
	var out := {}
	for i in row.size():
		var k: String = names.get(_plain(row[i]), "")
		if k != "" and not out.has(k):
			out[k] = i
	return out

static func _plain(s: String) -> String:
	var out := ""
	for ch in s.to_lower():
		if ch >= "a" and ch <= "z":
			out += ch
	return out

## Splits commas, semicolons or tabs, whichever the heading row uses. Quotes are allowed.
static func _rows(text: String) -> Array:
	text = text.trim_prefix("\uFEFF").replace("\r\n", "\n").replace("\r", "\n")
	var sep := ","
	for line in text.split("\n"):
		var found := [",", ";", "\t"].filter(func(s):
			var h := _header(_split(line, s))
			return h.has("ns") and h.has("ew"))
		if not found.is_empty():
			sep = found[0]
			break
	return Array(text.split("\n")).map(func(line): return _split(line, sep))

static func _split(line: String, sep: String) -> Array:
	var row := []
	var cell := ""
	var quoted := false
	var i := 0
	while i < line.length():
		var ch := line[i]
		if quoted and ch == "\"" and i + 1 < line.length() and line[i + 1] == "\"":
			cell += ch # a doubled quote stands for one
			i += 1
		elif ch == "\"":
			quoted = not quoted
		elif ch == sep and not quoted:
			row.append(cell.strip_edges())
			cell = ""
		else:
			cell += ch
		i += 1
	row.append(cell.strip_edges())
	return row

static func _err(msg: String) -> Dictionary:
	return {"error": msg}

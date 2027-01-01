class_name Movement
## Builds standard movements and checks any movement.
## A movement is a Dictionary:
##   name, kind, tables, pairs, sets, per_set, note,
##   winners: 1 to rank everyone together even if no pair changes direction (optional),
##   rounds: Array of rounds, each an Array with one [ns, ew, set] per table ([0,0,0] = table idle).

# Each entry is table 1 upwards for round 1: [NS, EW, board set], counting from 0 and with -1 for
# the stationary pair. Later rounds add 1 to every pair and set, wrapping round. These were found by
# computer search; the tests check each pair meets every other once and plays every set once.
const HOWELL := {
	2: [[-1, 0, 0], [1, 2, 0]],
	4: [[-1, 0, 0], [1, 5, 6], [2, 3, 5], [4, 6, 3]],
	5: [[-1, 0, 0], [1, 5, 4], [2, 3, 8], [4, 7, 5], [6, 8, 1]],
	6: [[-1, 0, 0], [7, 1, 2], [2, 5, 10], [10, 3, 6], [6, 4, 8], [8, 9, 7]],
	7: [[-1, 0, 0], [1, 3, 5], [2, 12, 9], [4, 10, 2], [5, 9, 8], [6, 11, 12], [7, 8, 3]],
	8: [[-1, 0, 0], [1, 11, 5], [2, 4, 12], [3, 12, 10], [13, 5, 1], [6, 9, 8], [7, 8, 13], [14, 10, 11]],
}
# No rotating version exists for three tables, so this one is written out in full.
const HOWELL_3 := [
	[[6, 4, 1], [1, 3, 2], [5, 2, 3]],
	[[6, 2, 2], [1, 4, 3], [3, 5, 4]],
	[[6, 3, 3], [2, 4, 4], [1, 5, 1]],
	[[6, 1, 4], [2, 3, 1], [4, 5, 2]],
	[[6, 5, 5], [1, 2, 5], [3, 4, 5]],
]

static func _wrap(n: int, size: int) -> int:
	return posmod(n - 1, size) + 1

static func _make(title: String, kind: String, tables: int, sets: int, rounds: Array, note: String) -> Dictionary:
	return {"name": title, "kind": kind, "tables": tables, "pairs": tables * 2, "sets": sets,
		"per_set": 1, "rounds": rounds, "note": note}

static func mitchell(t: int) -> Dictionary:
	var rounds := []
	for r in t:
		var row := []
		for i in range(1, t + 1):
			row.append([i, t + _wrap(i - r, t), _wrap(i + r, t)])
		rounds.append(row)
	return _make("Mitchell", "mitchell", t, t, rounds,
		"North-South sit still. East-West move up one table and boards move down one table each round.")

static func skip_mitchell(t: int) -> Dictionary:
	var rounds := []
	for r in t - 1:
		var skip := 1 if r >= t / 2 else 0
		var row := []
		for i in range(1, t + 1):
			row.append([i, t + _wrap(i - r - skip, t), _wrap(i + r, t)])
		rounds.append(row)
	return _make("Skip Mitchell", "mitchell", t, t, rounds,
		"As a Mitchell, but East-West skip an extra table after round %d." % (t / 2))

static func share_relay(t: int) -> Dictionary:
	var rounds := []
	for r in t:
		var row := []
		for i in range(1, t + 1):
			var first := i if i <= t / 2 else i + 1
			row.append([i, t + _wrap(i - r, t), _wrap(first + r, t)])
		rounds.append(row)
	return _make("Share and relay Mitchell", "mitchell", t, t, rounds,
		"Tables 1 and %d share boards every round. One set rests on a stand between tables %d and %d." % [t, t / 2, t / 2 + 1])

static func howell(t: int) -> Dictionary:
	if t == 3:
		return _make("Howell", "howell", 3, 5, HOWELL_3.duplicate(true),
			"Pair 6 sits still and the rest follow the table cards. In the last round all three tables share one set of boards.")
	var n := 2 * t - 1
	var rounds := []
	for r in n:
		var row := []
		for c in HOWELL[t]:
			var cell := []
			for k in 2:
				cell.append(n + 1 if c[k] < 0 else (c[k] + r) % n + 1)
			cell.append((c[2] + r) % n + 1)
			row.append(cell)
		rounds.append(row)
	var note := "Pair %d sits still. Every other pair moves to where the pair numbered one lower just sat." % (n + 1)
	if t == 2:
		note += " Both tables share the same boards."
	return _make("Howell", "howell", t, n, rounds, note)

static func standards(tables: int) -> Array:
	var out := []
	if tables >= 2 and tables <= 8:
		out.append(howell(tables))
	if tables >= 3 and tables % 2 == 1:
		out.append(mitchell(tables))
	if tables >= 4 and tables % 2 == 0:
		out.append(share_relay(tables))
		out.append(skip_mitchell(tables))
	return out

## Standard movements whose board sets divide exactly into this many boards.
static func options(tables: int, boards: int) -> Array:
	var out := []
	for m in standards(tables):
		if boards >= m.sets and boards % int(m.sets) == 0:
			m.per_set = boards / int(m.sets)
			out.append(m)
	return out

## Shortens a movement and swaps directions in its last rounds.
static func adjusted(m: Dictionary, round_count: int, arrow_rounds: int) -> Dictionary:
	var out := m.duplicate(true)
	out.rounds = out.rounds.slice(0, round_count)
	var n: int = out.rounds.size()
	for r in range(maxi(0, n - arrow_rounds), n):
		arrow_switch(out.rounds[r])
	return out

## North-South and East-West change places at every table in this round.
static func arrow_switch(row: Array) -> void:
	for cell in row:
		var ns = cell[0]
		cell[0] = cell[1]
		cell[1] = ns

static func board_numbers(m: Dictionary, set_no: int) -> Array:
	var per := int(m.per_set)
	return range((set_no - 1) * per + 1, set_no * per + 1)

static func set_label(m: Dictionary, set_no: int) -> String:
	var b := board_numbers(m, set_no)
	return str(b[0]) if b.size() == 1 else "%d-%d" % [b[0], b[-1]]

static func total_boards(m: Dictionary) -> int:
	return int(m.sets) * int(m.per_set)

## True when NS and EW are ranked separately.
static func two_winners(m: Dictionary) -> bool:
	return m.get("winners", 0) != 1 and sides_fixed(m)

## True when no pair ever changes direction.
static func sides_fixed(m: Dictionary) -> bool:
	var dir := {}
	for row in m.rounds:
		for cell in row:
			for k in 2:
				if cell[k] == 0:
					continue
				if dir.get(cell[k], k) != k:
					return false
				dir[cell[k]] = k
	return true

static func ns_pairs(m: Dictionary) -> Dictionary:
	var out := {}
	for row in m.rounds:
		for cell in row:
			if cell[0] > 0:
				out[cell[0]] = true
	return out

static func seat(m: Dictionary, pair: int) -> String:
	for t in m.rounds[0].size():
		for k in 2:
			if m.rounds[0][t][k] == pair:
				return "Table %d %s" % [t + 1, ["NS", "EW"][k]]
	return "Sits out first"

static func summary(m: Dictionary) -> String:
	var n: int = m.rounds.size()
	return "%d rounds of %d board%s. %s" % [n, m.per_set, "" if m.per_set == 1 else "s",
		"Separate North-South and East-West winners." if two_winners(m) else "One overall winner."]

## Returns {errors: [], warnings: []}. Errors make a movement unplayable.
static func check(m: Dictionary) -> Dictionary:
	var errors := []
	var warnings := []
	var played := {}
	var met := {}
	var pairs := {}
	var shared := []
	var repeat_meet := []
	for r in m.rounds.size():
		var seen := {}
		var sets_now := {}
		for t in m.rounds[r].size():
			var c: Array = m.rounds[r][t]
			var where := "Round %d, table %d" % [r + 1, t + 1]
			if c[0] == 0 and c[1] == 0 and c[2] == 0:
				continue
			if c[0] <= 0 or c[1] <= 0 or c[2] <= 0:
				errors.append(where + ": fill in NS, EW and board set, or leave all three blank.")
				continue
			if c[2] > int(m.sets):
				errors.append("%s: board set %d is higher than the %d sets in use." % [where, c[2], m.sets])
			if sets_now.has(c[2]):
				if not (r + 1) in shared:
					shared.append(r + 1)
			sets_now[c[2]] = true
			for k in 2:
				var p: int = c[k]
				pairs[p] = true
				if seen.has(p):
					errors.append("%s: pair %d is already playing in this round." % [where, p])
				seen[p] = true
				var key := "%d:%d" % [p, c[2]]
				if played.has(key):
					errors.append("%s: pair %d has already played board set %d." % [where, p, c[2]])
				played[key] = true
			var mk := "%d v %d" % [mini(c[0], c[1]), maxi(c[0], c[1])]
			if met.has(mk) and not mk in repeat_meet:
				repeat_meet.append(mk)
			met[mk] = true
	if pairs.is_empty():
		errors.append("The movement is empty.")
	else:
		var top: int = pairs.keys().max()
		if top > int(m.tables) * 2:
			errors.append("Pair %d is too high: %d tables seat pairs 1 to %d." % [top, m.tables, int(m.tables) * 2])
		else:
			for p in range(1, int(m.tables) * 2 + 1):
				if not pairs.has(p):
					warnings.append("Pair %d never plays." % p)
	if not shared.is_empty():
		var all_rounds: bool = shared.size() == m.rounds.size()
		warnings.append("Tables share boards in %s." % ("every round" if all_rounds else "round " + ", ".join(shared.map(func(x): return str(x)))))
	if not repeat_meet.is_empty():
		warnings.append("Pairs that meet more than once: %s." % ", ".join(repeat_meet))
	return {"errors": errors, "warnings": warnings}

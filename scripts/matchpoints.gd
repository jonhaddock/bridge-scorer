class_name Matchpoints
## Matchpoints a whole event: 2 for each pair beaten, 1 for each tie.
## Boards with fewer results than the rest are scaled with the Neuberg formula.

static func key(r: int, t: int, board: int) -> String:
	return "%d,%d,%d" % [r, t, board]

static func pair_present(event: Dictionary, n: int) -> bool:
	if n < 1 or n > event.pairs.size():
		return false
	var p: Array = event.pairs[n - 1]
	return p[0] != 0 or p[1] != 0

## Every result the movement expects, in round then table order. Sit-outs are left out,
## unless asked for: then a pair with no opponents gets its boards too, marked as a sit-out.
static func schedule(event: Dictionary, with_sit_outs := false) -> Array:
	var out := []
	var m = event.movement
	if m == null:
		return out
	for r in m.rounds.size():
		for t in m.rounds[r].size():
			var c: Array = m.rounds[r][t]
			var here := int(pair_present(event, c[0])) + int(pair_present(event, c[1]))
			if c[2] == 0 or here < (1 if with_sit_outs else 2):
				continue
			for b in Movement.board_numbers(m, c[2]):
				out.append({"round": r + 1, "table": t + 1, "board": b, "ns": c[0], "ew": c[1],
					"key": key(r + 1, t + 1, b), "sit_out": here < 2})
	return out

static func compute(event: Dictionary) -> Dictionary:
	var rows := schedule(event)
	var boards := {}
	var entered := 0
	for row in rows:
		row.text = event.results.get(row.key, "")
		row.res = Score.parse(row.text, row.board)
		row.ns_mp = null
		row.ew_mp = null
		if not row.res.kind in ["empty", "error"]:
			entered += 1
		if not boards.has(row.board):
			boards[row.board] = []
		boards[row.board].append(row)
	var full := 0
	for b in boards:
		full = maxi(full, boards[b].size())
	var top := 2.0 * (full - 1)
	var tot := {}
	for i in event.pairs.size():
		if pair_present(event, i + 1):
			tot[i + 1] = {"pair": i + 1, "mp": 0.0, "boards": 0}
	for b in boards:
		var real: Array = boards[b].filter(func(x): return x.res.kind == "score")
		var n := real.size()
		for x in real:
			var mp := 0.0
			for y in real:
				if not is_same(x, y):
					mp += 2.0 if x.res.ns > y.res.ns else (1.0 if x.res.ns == y.res.ns else 0.0)
			x.ns_mp = (mp + 1.0) * full / n - 1.0
			x.ew_mp = top - x.ns_mp
			for side in [["ns", "ns_mp"], ["ew", "ew_mp"]]:
				tot[x[side[0]]].mp += x[side[1]]
				tot[x[side[0]]].boards += 1
	# Law 88: average plus is at least 60% and rises to the pair's own percentage elsewhere;
	# average minus is at most 40% and falls the same way.
	var elsewhere := {}
	for p in tot:
		if tot[p].boards > 0 and top > 0:
			elsewhere[p] = 100.0 * tot[p].mp / (tot[p].boards * top)
	for row in rows:
		if row.res.kind != "adjusted":
			continue
		for side in [["ns", "ns_mp", "ns_pct"], ["ew", "ew_mp", "ew_pct"]]:
			var p: int = row[side[0]]
			var pct := float(row.res[side[2]])
			if pct == 60.0:
				pct = maxf(pct, elsewhere.get(p, pct))
			elif pct == 40.0:
				pct = minf(pct, elsewhere.get(p, pct))
			row[side[1]] = pct / 100.0 * top
			tot[p].mp += row[side[1]]
			tot[p].boards += 1
	for p in tot:
		var adj := float(event.get("adjust", {}).get(str(p), 0))
		tot[p].adjust = adj
		tot[p].mp += adj
		tot[p].max = tot[p].boards * top
		tot[p].pct = 100.0 * tot[p].mp / tot[p].max if tot[p].max > 0 else 0.0
	var groups := []
	if event.movement != null:
		if Movement.two_winners(event.movement):
			var ns := Movement.ns_pairs(event.movement)
			groups.append({"title": "North-South", "rows": _rank(tot.values().filter(func(x): return ns.has(x.pair)))})
			groups.append({"title": "East-West", "rows": _rank(tot.values().filter(func(x): return not ns.has(x.pair)))})
		else:
			groups.append({"title": "Overall", "rows": _rank(tot.values())})
	return {"rows": rows, "boards": boards, "top": top, "pairs": tot, "groups": groups,
		"entered": entered, "expected": rows.size()}

static func _rank(list: Array) -> Array:
	list.sort_custom(func(a, b): return a.pair < b.pair if absf(a.pct - b.pct) < 0.000001 else a.pct > b.pct)
	for i in list.size():
		var same_above: bool = i > 0 and absf(list[i - 1].pct - list[i].pct) < 0.000001
		var same_below: bool = i + 1 < list.size() and absf(list[i + 1].pct - list[i].pct) < 0.000001
		list[i].place = list[i - 1].place if same_above else i + 1
		list[i].tied = same_above or same_below
	return list

static func place_text(row: Dictionary) -> String:
	return "%d%s" % [row.place, "=" if row.tied else ""]

static func num(v) -> String:
	if v == null:
		return ""
	var s := "%.1f" % v
	return s.trim_suffix(".0")

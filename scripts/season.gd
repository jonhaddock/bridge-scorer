class_name Season
## Rankings across a season: each player's (or partnership's) average percentage in its finished events.
##
## A season is {id, name, best, least}. best is how many of their best results count (0 for all);
## least is how many events someone must play to be ranked.

static func events(club: Dictionary, id: int) -> Array:
	var out: Array = club.events.filter(func(e): return e.get("season", 0) == id)
	out.sort_custom(func(a, b): return a.id < b.id if a.date == b.date else a.date < b.date)
	return out

static func compute(club: Dictionary, season: Dictionary) -> Dictionary:
	var who := {"players": {}, "pairs": {}}
	var done := []
	var open := []
	for e in events(club, season.id):
		var c := Matchpoints.compute(e)
		if c.expected == 0 or c.entered < c.expected:
			open.append(e)
			continue
		var firsts := []
		for g in c.groups:
			for r in g.rows:
				if r.place == 1:
					firsts.append(Store.pair_name(club, e, r.pair))
		done.append({"event": e, "winners": firsts})
		for n in c.pairs:
			if c.pairs[n].boards == 0:
				continue
			var ids: Array = e.pairs[n - 1].filter(func(id): return id != 0)
			ids.sort()
			for id in ids:
				_add(who.players, str(id), [id], c.pairs[n].pct)
			if ids.size() == 2:
				_add(who.pairs, "%d,%d" % ids, ids, c.pairs[n].pct)
	return {"done": done, "open": open, "players": _rank(club, season, who.players.values()), "pairs": _rank(club, season, who.pairs.values())}

static func _add(to: Dictionary, key: String, ids: Array, pct: float) -> void:
	if not to.has(key):
		to[key] = {"ids": ids, "scores": []}
	to[key].scores.append(pct)

## Everyone who has played enough, in order, then the rest without a place.
static func _rank(club: Dictionary, season: Dictionary, list: Array) -> Array:
	for x in list:
		x.name = " & ".join(x.ids.map(func(id):
			var m = Store.member(club, id)
			return m.name if m != null else "?"))
		x.played = x.scores.size()
		x.scores.sort()
		x.scores.reverse()
		x.best = x.scores[0]
		x.counted = mini(x.played, season.best) if season.best > 0 else x.played
		var sum := 0.0
		for i in x.counted:
			sum += x.scores[i]
		x.average = sum / x.counted
		x.ranked = x.played >= season.least
	list.sort_custom(func(a, b):
		if a.ranked != b.ranked:
			return a.ranked
		return a.name.naturalnocasecmp_to(b.name) < 0 if _same(a, b) else a.average > b.average)
	for i in list.size():
		var above: bool = i > 0 and list[i - 1].ranked and _same(list[i - 1], list[i])
		var below: bool = i + 1 < list.size() and list[i + 1].ranked and _same(list[i + 1], list[i])
		list[i].place = list[i - 1].place if above else i + 1
		list[i].tied = above or below
	return list

static func _same(a: Dictionary, b: Dictionary) -> bool:
	return absf(a.average - b.average) < 0.000001

static func place_text(x: Dictionary) -> String:
	return Matchpoints.place_text(x) if x.ranked else ""

## How the ranking is worked out, in words.
static func rule(season: Dictionary) -> String:
	var s := "Ranked by average percentage over finished events."
	if season.best > 0:
		s = "Ranked by average percentage over each one's best %d finished events." % season.best if season.best > 1 else "Ranked by best percentage in a finished event."
	if season.least > 1:
		s += " Anyone with fewer than %d events is listed without a place." % season.least
	return s

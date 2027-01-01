class_name Merge
## Combines two people's changes to the same record, given how it looked when both last agreed.
## Changes to different things are both kept. Where both changed the same thing, the cloud's is kept
## and the other is noted in "clashes" so it can be reported: [what, mine, theirs].

const NONE := &"(nothing)" # never found in saved data, unlike null

static func same(a, b) -> bool:
	return typeof(a) == typeof(b) and a == b

static func values(base, mine, theirs, clashes: Array, path := []):
	if same(mine, theirs) or same(theirs, base):
		return mine
	if same(mine, base):
		return theirs
	if mine is Dictionary and theirs is Dictionary:
		var out := {}
		for k in theirs.merged(mine):
			var v = values(base.get(k, NONE) if base is Dictionary else NONE, mine.get(k, NONE), theirs.get(k, NONE), clashes, path + [k])
			if not same(v, NONE):
				out[k] = v
		return out
	# A change beats a deletion, so that nothing anyone typed is lost.
	if same(theirs, NONE):
		return mine
	if same(mine, NONE):
		return theirs
	clashes.append([path, mine, theirs])
	return theirs

const PLAY := ["movement", "pairs", "results", "adjust"]

## Events need more care: results only make sense with the movement they were entered for.
static func event(base, mine: Dictionary, theirs: Dictionary, clashes: Array) -> Dictionary:
	var b: Dictionary = base if base is Dictionary else {}
	if same(mine.movement, theirs.movement):
		return values(b, mine, theirs, clashes)
	var keep := theirs
	if same(_play(theirs), _play(b)):
		keep = mine
	elif not same(_play(mine), _play(b)):
		# Both sides changed it. The one with more scores would take longest to type again.
		if mine.results.size() > theirs.results.size():
			keep = mine
		clashes.append([["movement"], mine.movement, theirs.movement])
	var out: Dictionary = values(_rest(b), _rest(mine), _rest(theirs), clashes)
	for k in PLAY:
		out[k] = keep[k]
	return out

static func _play(e: Dictionary) -> Array:
	return PLAY.map(func(k): return e.get(k, NONE))

static func _rest(e: Dictionary) -> Dictionary:
	var out := e.duplicate()
	for k in PLAY:
		out.erase(k)
	return out

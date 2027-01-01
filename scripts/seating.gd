class_name Seating
## Moves members, players and pairs around an event's pairs list. Used by drag and drop.
##
## What is dragged:  {"member": id}  {"player": [pair index, 0 or 1]}  {"pair": pair index}
## Where it lands:   {"slot": [pair index, 0 or 1]}  {"row": pair index}  {"new": true}  {"out": true}

## True if the drop makes sense. Pairs keep their numbers once scores exist.
static func allowed(event: Dictionary, what: Dictionary, to: Dictionary) -> bool:
	var row := _row(to)
	if row >= event.pairs.size():
		return false
	if what.has("pair"):
		return event.results.is_empty() and (to.has("out") or (row >= 0 and row != what.pair)) \
			and not (to.has("out") and event.pairs[what.pair] == [0, 0])
	if what.has("member"):
		return to.has("slot") or to.has("new") or (to.has("row") and 0 in event.pairs[row])
	if what.has("player"):
		if to.has("slot"):
			return to.slot != what.player
		if to.has("row"):
			return row != what.player[0] and 0 in event.pairs[row]
		return true
	return false

static func apply(event: Dictionary, what: Dictionary, to: Dictionary) -> bool:
	if not allowed(event, what, to):
		return false
	var row := _row(to)
	if what.has("pair"):
		if to.has("out"):
			event.pairs[what.pair] = [0, 0]
		else:
			var p = event.pairs[row]
			event.pairs[row] = event.pairs[what.pair]
			event.pairs[what.pair] = p
	else:
		var id: int = what.member if what.has("member") else event.pairs[what.player[0]][what.player[1]]
		# Whoever is already there swaps with a player, or goes back to the members list.
		var bumped := 0
		if to.has("slot"):
			bumped = event.pairs[row][to.slot[1]]
		if what.has("player"):
			event.pairs[what.player[0]][what.player[1]] = bumped
		if to.has("slot"):
			event.pairs[row][to.slot[1]] = id
		elif to.has("row"):
			event.pairs[row][event.pairs[row].find(0)] = id
		elif to.has("new"):
			_add_new(event, id)
	tidy(event)
	return true

static func _add_new(event: Dictionary, id: int) -> void:
	for p in event.pairs:
		if p == [0, 0]:
			p[0] = id
			return
	event.pairs.append([id, 0])

## Empty pairs only matter when they hold a seat in a movement.
static func tidy(event: Dictionary) -> void:
	if event.movement == null:
		event.pairs = event.pairs.filter(func(p): return p != [0, 0])
	else:
		Store.fit_pairs(event)

static func _row(to: Dictionary) -> int:
	return to.slot[0] if to.has("slot") else to.get("row", -1)

extends VBoxContainer
## One event: players, movement, scores and results.

var app
var club: Dictionary
var event: Dictionary
var body: VBoxContainer
var saved: Output
# players
var search := ""
var by_table := true
var members_scroll: ScrollContainer
var pairs_scroll: ScrollContainer
# movement
var chosen = null
var want_tables := 0
var want_boards := 24
# scores
var by_board := true
var place := -1 # -1 starts at the first one with something to type
var entry_rows := []
var progress: Label

func _ready() -> void:
	club = Store.club()
	for e in club.events:
		if e.id == app.event_id:
			event = e
	_note_shape()
	size_flags_vertical = SIZE_EXPAND_FILL
	var head := Ui.row()
	add_child(head)
	head.add_child(Ui.flat("‹ Events", app.go.bind("events")))
	head.add_child(Ui.wide(Ui.cell(event.name, 100)))
	head.get_child(1).add_theme_font_size_override("font_size", 24)
	head.add_child(Ui.label(event.date, Ui.MUTED))
	head.add_child(Ui.flat("Change date", func(): app.ask_date("Change date", event.date, func(t):
		event.date = t
		app.save()
		app.refresh())))
	head.add_child(Ui.flat("Rename", func(): app.ask("Rename event", "Event name", event.name, func(t):
		event.name = t
		app.save()
		app.refresh())))
	var tabs := Ui.row()
	add_child(tabs)
	for t in [["players", "1  Players"], ["movement", "2  Tables and movement"], ["scores", "3  Scores"], ["results", "4  Results"]]:
		var b := Ui.button(t[1], app.go.bind("event", event.id, t[0]), app.event_tab == t[0])
		b.disabled = t[0] in ["scores", "results"] and event.movement == null
		tabs.add_child(b)
	saved = Output.new()
	saved.app = app
	add_child(saved)
	body = Ui.col()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(body)
	want_tables = maxi(2, ceili(event.pairs.size() / 2.0))
	_draw_tab()

func _draw_tab() -> void:
	Ui.clear(body)
	match app.event_tab:
		"players": _players()
		"movement": _movement()
		"scores": _scores()
		"results": _results()

func _changed() -> void:
	app.save()
	var keep := []
	if app.event_tab == "players":
		keep = [members_scroll.scroll_vertical, pairs_scroll.scroll_vertical]
	_draw_tab()
	if not keep.is_empty():
		await get_tree().process_frame # the lists need a frame to know how long they are
		if is_instance_valid(pairs_scroll) and is_instance_valid(members_scroll):
			members_scroll.scroll_vertical = keep[0]
			pairs_scroll.scroll_vertical = keep[1]

var _shape := ""

func _note_shape() -> void:
	_shape = _shape_now()

## What the rows on the Scores tab depend on. As text, because the order of keys in a dictionary can change.
func _shape_now() -> String:
	return JSON.stringify(Store.canon([event.movement, event.pairs, event.name, event.date]))

## Shows what another device has just changed, without disturbing a score being typed.
func cloud_changed() -> void:
	if app.event_tab != "scores":
		app.refresh()
		return
	for it in entry_rows:
		var now: String = event.results.get(it.row.key, "")
		if now != it.kept:
			if it.edit.text.strip_edges().to_upper() == it.kept:
				it.edit.text = now
				it.reads.text = ""
				it.score.text = ""
			it.kept = now
	if _shape == _shape_now():
		_show_marks()
		return
	for it in entry_rows:
		_keep(it)
		it.gone = true # its box may still send one last change as it is taken away
	_note_shape()
	if event.movement == null:
		app.go("event", event.id, "movement")
	else:
		_draw_tab()

func _locked() -> bool:
	return not event.results.is_empty()

# ---------- Players ----------

func _players() -> void:
	var h := Ui.row()
	h.size_flags_vertical = SIZE_EXPAND_FILL
	h.add_theme_constant_override("separation", 24)
	body.add_child(h)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 320
	h.add_child(left)
	left.add_child(Ui.label("Click or drag members to seat them", Ui.INK, 17))
	left.add_child(Ui.label("Click two in a row to make partners, or drag onto a place.", Ui.MUTED, 13, true))
	var s := Ui.edit(search, "Search")
	left.add_child(s)
	var list := Ui.scroll(left)
	members_scroll = list.get_parent()
	_droppable(members_scroll, {"out": true})
	list.add_theme_constant_override("separation", 3)
	var fill := func():
		Ui.clear(list)
		var playing := {}
		for p in event.pairs:
			for id in p:
				playing[id] = true
		var ms: Array = club.members.filter(func(m): return m.active and not playing.has(m.id) and (search == "" or m.name.containsn(search)))
		ms.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
		for m in ms:
			var b := Ui.button(m.name + ("  (visitor)" if m.visitor else ""), _seat.bind(m.id))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			_draggable(b, {"member": m.id}, m.name, {"out": true})
			list.add_child(b)
		if ms.is_empty():
			list.add_child(Ui.label("No members match." if search != "" else ("Add members on the Members screen first." if club.members.is_empty() else "Everyone is playing."), Ui.MUTED, 0, true))
	fill.call()
	s.text_changed.connect(func(t):
		search = t
		fill.call())
	s.text_submitted.connect(func(_t):
		if list.get_child(0) is Button:
			list.get_child(0).pressed.emit())
	s.grab_focus.call_deferred()
	var vis := Ui.edit("", "Visitor's name")
	var vr := Ui.row()
	vr.add_child(Ui.wide(vis))
	var add_visitor := func():
		if vis.text.strip_edges() != "":
			_seat(Store.add_member(club, vis.text.strip_edges(), "", true).id)
	vis.text_submitted.connect(func(_t): add_visitor.call())
	vr.add_child(Ui.button("Add visitor", add_visitor))
	left.add_child(vr)

	var right := Ui.col()
	h.add_child(right)
	var half: int = event.pairs.filter(func(p): return (p[0] == 0) != (p[1] == 0)).size()
	var n := Store.real_pairs(event)
	var top := Ui.row()
	right.add_child(top)
	top.add_child(Ui.wide(Ui.label("%d pair%s" % [n, "" if n == 1 else "s"], Ui.INK, 17)))
	if event.movement != null:
		var view := OptionButton.new()
		view.add_item("Show by table")
		view.add_item("Show by pair number")
		view.select(0 if by_table else 1)
		view.item_selected.connect(func(i):
			by_table = i == 0
			_draw_tab())
		top.add_child(view)
	top.add_child(Ui.button("Next: tables and movement", app.go.bind("event", event.id, "movement"), event.movement == null))
	if half > 0:
		right.add_child(Ui.label("%d player%s without a partner." % [half, " is" if half == 1 else "s are"], Ui.RED))
	if event.movement != null and event.pairs.size() > event.movement.pairs:
		right.add_child(Ui.label("The movement seats %d pairs, so the last %d here won't play. Choose a bigger movement." % [event.movement.pairs, event.pairs.size() - event.movement.pairs], Ui.RED, 0, true))
	if _locked():
		right.add_child(Ui.label("Scores have been entered, so pair numbers are fixed. You can still swap players.", Ui.MUTED, 0, true))
	if n > 0 and not _locked():
		right.add_child(Ui.label("Drag a pair by its number to swap places with another. Drag a player to swap partners.", Ui.MUTED, 13, true))
	var pl := Ui.scroll(right)
	pairs_scroll = pl.get_parent()
	_droppable(pairs_scroll, {"new": true})
	pl.add_theme_constant_override("separation", 4)
	if event.pairs.is_empty():
		pl.add_child(Ui.label("Nobody is playing yet. Drag members here, or click them.", Ui.MUTED, 0, true))
	elif event.movement != null and by_table:
		_by_table(pl)
	else:
		for i in event.pairs.size():
			_pair_row(pl, i)

## Round 1 seats, one box for each table.
func _by_table(pl: VBoxContainer) -> void:
	var left := range(event.pairs.size())
	var first: Array = event.movement.rounds[0]
	for t in first.size():
		var c: Array = first[t]
		if c[2] == 0:
			continue
		var v := _table_box(pl, "Table %d" % (t + 1))
		for k in 2:
			if c[k] <= event.pairs.size():
				_pair_row(v, c[k] - 1)
				left.erase(c[k] - 1)
	if not left.is_empty():
		var v := _table_box(pl, "Not in round 1")
		for i in left:
			_pair_row(v, i)

func _table_box(pl: VBoxContainer, title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Color.WHITE, Ui.LINE, 10, 6))
	p.mouse_filter = MOUSE_FILTER_PASS
	pl.add_child(p)
	var h := Ui.row()
	p.add_child(h)
	h.add_child(Ui.cell(title, 62, Ui.MUTED))
	var v := Ui.col()
	v.add_theme_constant_override("separation", 4)
	h.add_child(v)
	return v

func _pair_row(parent: Node, i: int) -> void:
	var p: Array = event.pairs[i]
	var r := Ui.row()
	r.mouse_filter = MOUSE_FILTER_PASS
	parent.add_child(r)
	var seat := ""
	if event.movement != null:
		seat = Movement.seat(event.movement, i + 1) if i < event.movement.pairs else "No seat"
		if by_table and seat.begins_with("Table"):
			seat = seat.get_slice(" ", 2)
	var handle := Ui.button(("≡  %d   %s" % [i + 1, seat]).strip_edges(), func(): pass)
	handle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	handle.focus_mode = FOCUS_NONE
	handle.custom_minimum_size.x = 60 if event.movement == null else (92 if by_table else 160)
	handle.tooltip_text = "Pair %d: drag to swap with another pair" % (i + 1)
	handle.mouse_default_cursor_shape = CURSOR_DRAG
	if _locked():
		handle.disabled = true
		handle.mouse_default_cursor_shape = CURSOR_ARROW
		handle.tooltip_text = "Pair numbers are fixed once scores are entered"
	_draggable(handle, {} if _locked() else {"pair": i}, "Pair %d  %s" % [i + 1, Store.pair_name(club, event, i + 1)], {"row": i})
	r.add_child(handle)
	for k in 2:
		var m = Store.member(club, p[k])
		var empty := "Empty" if p == [0, 0] else "Partner needed"
		var b := Ui.button(empty if m == null else m.name + "  ×", _unseat.bind(i, k))
		b.disabled = m == null
		b.tooltip_text = "Click to take this player out, or drag to move them" if m != null else ("No pair here, so opponents sit out. Drag a member here to add one." if p == [0, 0] else "Drag a member here")
		b.clip_text = true
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.custom_minimum_size.x = 120
		_draggable(b, {} if m == null else {"player": [i, k]}, "" if m == null else m.name, {"slot": [i, k]})
		r.add_child(Ui.wide(b))
	if not _locked() and (event.movement == null or not by_table):
		var up := Ui.flat("↑", _swap.bind(i, i - 1), "Move up")
		up.disabled = i == 0
		var down := Ui.flat("↓", _swap.bind(i, i + 1), "Move down")
		down.disabled = i == event.pairs.size() - 1
		r.add_child(up)
		r.add_child(down)

func _draggable(c: Control, what: Dictionary, text: String, to: Dictionary) -> void:
	Ui.drag(c, what, text, to, func(d, at): return Seating.allowed(event, d, at), _dropped)

func _droppable(c: Control, to: Dictionary) -> void:
	_draggable(c, {}, "", to)

func _dropped(what: Dictionary, to: Dictionary) -> void:
	if Seating.apply(event, what, to):
		_changed()

## While something is dragged near the top or bottom of the pairs, scroll that way.
func _process(delta: float) -> void:
	if not is_instance_valid(pairs_scroll) or not pairs_scroll.is_inside_tree() or not get_viewport().gui_is_dragging():
		return
	var box := pairs_scroll.get_global_rect()
	var at := get_global_mouse_position()
	if at.x < box.position.x or at.x > box.end.x:
		return
	if at.y < box.position.y + 36:
		pairs_scroll.scroll_vertical -= int(600 * delta)
	elif at.y > box.end.y - 36:
		pairs_scroll.scroll_vertical += int(600 * delta)

func _seat(id: int) -> void:
	var done := false
	for want_half in [true, false]:
		for p in event.pairs:
			if done or not 0 in p or (p == [0, 0]) == want_half:
				continue
			p[p.find(0)] = id
			done = true
	if not done:
		event.pairs.append([id, 0])
	search = ""
	_changed()

func _unseat(i: int, k: int) -> void:
	_dropped({"player": [i, k]}, {"out": true})

func _swap(i: int, j: int) -> void:
	var p = event.pairs[i]
	event.pairs[i] = event.pairs[j]
	event.pairs[j] = p
	_changed()

# ---------- Movement ----------

func _movement() -> void:
	if event.movement != null:
		_movement_set()
		return
	var pairs: int = event.pairs.size()
	var h := Ui.row()
	body.add_child(h)
	var tables := Ui.spin(want_tables, 2, 30)
	var boards := Ui.spin(want_boards, 1, 200)
	h.add_child(Ui.field("Tables", tables))
	h.add_child(Ui.field("Boards in play", boards))
	h.add_child(Ui.label("%d pairs need at least %d tables." % [pairs, ceili(pairs / 2.0)] if pairs > 0 else "", Ui.MUTED))
	h.get_child(2).size_flags_vertical = SIZE_SHRINK_END
	var out := Ui.scroll(body)
	var fill := func(_v = 0):
		want_tables = int(tables.value)
		want_boards = int(boards.value)
		chosen = null
		_options(out)
	tables.value_changed.connect(fill)
	boards.value_changed.connect(fill)
	_options(out)

func _options(out: VBoxContainer) -> void:
	Ui.clear(out)
	var t := want_tables
	var pairs: int = event.pairs.size()
	if pairs > t * 2:
		out.add_child(Ui.label("%d tables seat %d pairs, and you have %d." % [t, t * 2, pairs], Ui.RED))
		return
	if chosen != null:
		_preview(out)
		return
	if pairs < t * 2 - 1:
		out.add_child(Ui.label("%d seats for pairs will be empty, so some opponents will sit out." % (t * 2 - pairs), Ui.RED))
	var mine: Array = Store.data.movements.filter(func(m): return m.tables == t and Movement.total_boards(m) == want_boards)
	var std := Movement.options(t, want_boards)
	for m in mine + std:
		var p := PanelContainer.new()
		out.add_child(p)
		var r := Ui.row()
		p.add_child(r)
		var v := Ui.col()
		v.add_theme_constant_override("separation", 2)
		r.add_child(v)
		v.add_child(Ui.label(m.name + ("  (custom)" if m.kind == "custom" else ""), Ui.INK, 17))
		v.add_child(Ui.label(Movement.summary(m), Ui.MUTED, 13))
		if m.note != "":
			v.add_child(Ui.label(m.note, Ui.MUTED, 13, true))
		r.add_child(Ui.button("Choose", func():
			chosen = {"base": m, "rounds": m.rounds.size(), "arrow": 0}
			_options(out)))
	if mine.is_empty() and std.is_empty():
		out.add_child(Ui.label("No movement fits %d tables and %d boards." % [t, want_boards], Ui.INK, 17))
	var fits := {}
	for m in Movement.standards(t):
		for k in range(1, 9):
			var total: int = m.sets * k
			if total >= 16 and total <= 36 and total != want_boards:
				fits[total] = fits.get(total, []) + [m.name]
	for m in Store.data.movements:
		var total := Movement.total_boards(m)
		if m.tables == t and total != want_boards:
			fits[total] = fits.get(total, []) + [m.name]
	if not fits.is_empty():
		out.add_child(Ui.label("Other numbers of boards for %d tables" % t, Ui.MUTED, 13))
		var keys := fits.keys()
		keys.sort()
		for k in keys:
			var r := Ui.row()
			out.add_child(r)
			r.add_child(Ui.button("Use %d boards" % k, func():
				want_boards = k
				_draw_tab()))
			r.add_child(Ui.label(", ".join(fits[k]), Ui.MUTED))
	var custom := Ui.button("Make a custom movement", app.go.bind("movements"))
	custom.size_flags_horizontal = SIZE_SHRINK_BEGIN
	out.add_child(custom)

func _preview(out: VBoxContainer) -> void:
	var base: Dictionary = chosen.base
	var m := Movement.adjusted(base, chosen.rounds, chosen.arrow)
	var h := Ui.row()
	out.add_child(h)
	h.add_child(Ui.wide(Ui.label(m.name, Ui.INK, 20)))
	h.add_child(Ui.button("Back", func():
		chosen = null
		_options(out)))
	h.add_child(Ui.button("Use this movement", func():
		m.erase("id")
		event.movement = m
		Store.fit_pairs(event)
		app.save()
		app.refresh(), true))
	out.add_child(Ui.label(Movement.summary(m) + " Pairs who never sit out play %d boards." % (m.rounds.size() * int(m.per_set)), Ui.MUTED, 0, true))
	var o := Ui.row()
	out.add_child(o)
	var rounds := Ui.spin(chosen.rounds, 1, base.rounds.size())
	rounds.value_changed.connect(func(v):
		chosen.rounds = int(v)
		chosen.arrow = mini(chosen.arrow, chosen.rounds)
		_options.call_deferred(out))
	o.add_child(Ui.field("Rounds to play", rounds))
	if base.kind == "mitchell":
		var arrow := Ui.spin(chosen.arrow, 0, chosen.rounds)
		arrow.value_changed.connect(func(v):
			chosen.arrow = int(v)
			_options.call_deferred(out))
		o.add_child(Ui.field("Arrow-switched rounds at the end", arrow))
		var tip := Ui.label("Arrow-switching gives one overall winner. About one round in eight is usual.", Ui.MUTED, 13)
		tip.size_flags_vertical = SIZE_SHRINK_END
		o.add_child(tip)
	for w in Movement.check(m).warnings:
		out.add_child(Ui.label("Note: " + w, Ui.MUTED, 0, true))
	_grid(out, m)

func _grid(out: Node, m: Dictionary) -> void:
	var holder := VBoxContainer.new()
	var tick := CheckBox.new()
	tick.text = "Show board numbers"
	tick.button_pressed = Store.data.show_boards
	tick.size_flags_horizontal = SIZE_SHRINK_BEGIN
	tick.toggled.connect(func(on):
		Store.data.show_boards = on
		app.save()
		Ui.clear(holder)
		_grid_only(holder, m))
	out.add_child(tick)
	out.add_child(holder)
	_grid_only(holder, m)

func _grid_only(out: Node, m: Dictionary) -> void:
	var s := ScrollContainer.new()
	s.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.add_child(Ui.movement_grid(m, Store.data.show_boards))
	out.add_child(s)

func _movement_set() -> void:
	var m: Dictionary = event.movement
	var out := Ui.scroll(body)
	out.add_child(Ui.label("%s, %d tables, %d boards" % [m.name, m.tables, Movement.total_boards(m)], Ui.INK, 20, true))
	var h := Ui.row()
	out.add_child(h)
	h.add_child(Ui.button("Print table cards", func(): _export({"table-cards.html": Exporter.movement_html(club, event)}, "table-cards.html"), true))
	h.add_child(saved.pdf_tick())
	h.add_child(Ui.button("Change movement", func():
		if _locked():
			app.confirm("Changing the movement deletes the %d results already entered. This can't be undone." % event.results.size(), "Delete results and change", _drop_movement)
		else:
			_drop_movement()))
	out.add_child(Ui.label(Movement.summary(m), Ui.MUTED, 0, true))
	if m.note != "":
		out.add_child(Ui.label(m.note, Ui.MUTED, 0, true))
	_grid(out, m)

func _drop_movement() -> void:
	want_tables = event.movement.tables
	want_boards = Movement.total_boards(event.movement)
	event.movement = null
	event.results = {}
	event.adjust = {}
	Store.fit_pairs(event)
	app.save()
	app.refresh()

# ---------- Scores ----------

func _groups(rows: Array) -> Array:
	var out := []
	var at := {}
	for r in rows:
		var k = r.board if by_board else [r.round, r.table]
		if not at.has(k):
			at[k] = out.size()
			out.append({"key": k, "rows": []})
		out[at[k]].rows.append(r)
	out.sort_custom(func(a, b): return a.key < b.key)
	return out

## The next board or table with something to type, or -1. A pair without opponents has nothing.
func _next_place(groups: Array, after: int) -> int:
	for i in range(after + 1, groups.size()):
		if groups[i].rows.any(func(r): return not r.sit_out):
			return i
	return -1

func _scores() -> void:
	entry_rows = []
	var played := {}
	for r in Matchpoints.compute(event).rows:
		played[r.key] = r
	var groups := _groups(Matchpoints.schedule(event, true).map(func(r): return played.get(r.key, r)))
	if played.is_empty():
		body.add_child(Ui.label("There is nothing to score yet. Add players first.", Ui.MUTED))
		return
	if place < 0:
		place = _next_place(groups, -1)
	place = clampi(place, 0, groups.size() - 1)
	var g: Dictionary = groups[place]
	var bar := Ui.row()
	body.add_child(bar)
	var mode := OptionButton.new()
	mode.add_item("Enter by board")
	mode.add_item("Enter by table and round")
	mode.select(0 if by_board else 1)
	mode.item_selected.connect(func(i):
		by_board = i == 0
		place = -1
		_draw_tab())
	bar.add_child(mode)
	var prev := Ui.button("‹", _move_to.bind(place - 1))
	prev.disabled = place == 0
	prev.tooltip_text = "Previous"
	bar.add_child(prev)
	var pick := OptionButton.new()
	for i in groups.size():
		var to_play: Array = groups[i].rows.filter(func(r): return not r.sit_out)
		var left: int = to_play.filter(func(r): return r.res.kind in ["empty", "error"]).size()
		pick.add_item(("Board %d" % groups[i].key if by_board else "Round %d, table %d" % groups[i].key) + ("  not played" if to_play.is_empty() else "  ✓" if left == 0 else ""))
	pick.select(place)
	pick.item_selected.connect(_move_to)
	bar.add_child(pick)
	var next := Ui.button("›", _move_to.bind(place + 1))
	next.disabled = place == groups.size() - 1
	next.tooltip_text = "Next"
	bar.add_child(next)
	if by_board:
		bar.add_child(Ui.label("Dealer %s, vulnerable: %s" % [Score.dealer(g.key), Score.vulnerability(g.key)]))
	progress = Ui.label("", Ui.MUTED)
	progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bar.add_child(Ui.wide(progress))
	body.add_child(Ui.label("Type the contract, who played it and the result, then press Return or ↓: 4S N +1, 3NT E =, 2HX S -2. A number with no sign is the tricks made, so 2H N 7 is one down. Or type North-South's score: 420, -50.  P is passed out, A60/40 is an adjusted score (North-South first), NP is not played.", Ui.MUTED, 13, true))
	var head := Ui.row()
	body.add_child(head)
	head.add_child(Ui.cell("Round" if by_board else "Board", 54, Ui.MUTED))
	if by_board:
		head.add_child(Ui.cell("Table", 48, Ui.MUTED))
	else:
		head.add_child(Ui.cell("Vul", 48, Ui.MUTED))
	head.add_child(Ui.wide(Ui.cell("North-South", 100, Ui.MUTED)))
	head.add_child(Ui.wide(Ui.cell("East-West", 100, Ui.MUTED)))
	head.add_child(Ui.cell("Result", 130, Ui.MUTED))
	head.add_child(Ui.cell("Reads as", 180, Ui.MUTED))
	head.add_child(Ui.cell("NS score", 66, Ui.MUTED, true))
	head.add_child(Ui.cell("NS mp", 52, Ui.MUTED, true))
	head.add_child(Ui.cell("EW mp", 52, Ui.MUTED, true))
	var list := Ui.scroll(body)
	list.add_theme_constant_override("separation", 4)
	for i in g.rows.size():
		var r: Dictionary = g.rows[i]
		var line := Ui.row()
		list.add_child(line)
		line.add_child(Ui.cell(str(r.round if by_board else r.board), 54))
		line.add_child(Ui.cell(str(r.table) if by_board else Score.vulnerability(r.board), 48))
		line.add_child(Ui.players(r.ns, Store.pair_name(club, event, r.ns)))
		line.add_child(Ui.players(r.ew, Store.pair_name(club, event, r.ew)))
		if r.sit_out:
			_sit_out(line)
			continue
		var e := Ui.edit(r.text, "", 130)
		line.add_child(e)
		var it := {"row": r, "edit": e, "kept": r.text, "gone": false, "reads": Ui.cell("", 180), "score": Ui.cell("", 66, Ui.INK, true),
			"ns": Ui.cell("", 52, Ui.GREEN, true), "ew": Ui.cell("", 52, Ui.GREEN, true)}
		it.reads.clip_text = false
		it.reads.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		it.reads.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		it.reads.add_theme_font_size_override("font_size", 13)
		it.reads.add_theme_constant_override("line_spacing", 0)
		for k in ["reads", "score", "ns", "ew"]:
			line.add_child(it[k])
		entry_rows.append(it)
		e.text_changed.connect(func(_t): _show_reading(it))
		e.focus_exited.connect(_keep.bind(it))
		e.text_submitted.connect(_submit.bind(entry_rows.size() - 1))
		e.gui_input.connect(_arrow_keys.bind(entry_rows.size() - 1))
	_show_marks()
	for it in entry_rows:
		if it.edit.text == "":
			_type_in.call_deferred(it.edit)
			return
	if not entry_rows.is_empty():
		_type_in.call_deferred(entry_rows[0].edit)

## Greys out the line of a pair with no opponents. It has no box, so Return and the arrow keys pass it by.
func _sit_out(line: HBoxContainer) -> void:
	var note := Ui.edit("Not played", "", 130)
	note.editable = false
	note.add_theme_color_override("font_uneditable_color", Ui.INK) # the whole line is faded below
	note.focus_mode = FOCUS_NONE
	note.mouse_filter = MOUSE_FILTER_IGNORE
	line.add_child(note)
	for w in [180, 66, 52, 52]: # the empty columns, so the names line up with the other lines
		line.add_child(Ui.cell("", w))
	line.modulate.a = 0.5

func _move_to(i: int) -> void:
	for it in entry_rows:
		if not _keep(it):
			_type_in(it.edit)
			return
	place = i
	_draw_tab()

func _show_reading(it: Dictionary) -> void:
	var p := Score.parse(it.edit.text, it.row.board)
	var bad: bool = p.kind == "error"
	it.reads.text = p.msg if bad else p.get("label", "")
	it.reads.tooltip_text = it.reads.text
	it.reads.mouse_filter = MOUSE_FILTER_PASS
	it.reads.add_theme_color_override("font_color", Ui.RED if bad else Ui.INK)
	it.score.text = str(p.ns) if p.kind == "score" else ""

## Stores what is typed if it makes sense. Returns false if it needs correcting.
func _keep(it: Dictionary) -> bool:
	if it.gone:
		return true
	var t: String = it.edit.text.strip_edges().to_upper()
	if Score.parse(t, it.row.board).kind == "error":
		it.reads.text = "Not saved. " + Score.parse(t, it.row.board).msg
		it.reads.tooltip_text = it.reads.text
		return false
	if t == event.results.get(it.row.key, ""):
		return true
	if t == "":
		event.results.erase(it.row.key)
	else:
		event.results[it.row.key] = t
	it.kept = t
	app.save()
	_show_marks()
	return true

func _submit(_t: String, i: int) -> void:
	if not _keep(entry_rows[i]):
		entry_rows[i].edit.select_all()
		return
	if i + 1 < entry_rows.size():
		_type_in(entry_rows[i + 1].edit)
	else:
		var n := _next_place(_groups(Matchpoints.schedule(event, true)), place)
		if n >= 0:
			_move_to(n)
		else:
			_draw_tab()

## Godot doesn't start editing a box that is reached with an arrow key, so ask for it.
func _type_in(e: LineEdit) -> void:
	if is_instance_valid(e) and e.is_inside_tree():
		e.grab_focus()
		e.edit()
		e.select_all()

## Down does the same as Return. Up goes back a line.
func _arrow_keys(ev: InputEvent, i: int) -> void:
	if not ev is InputEventKey or not ev.pressed or not ev.keycode in [KEY_DOWN, KEY_UP] or ev.get_modifiers_mask() & (KEY_MASK_CTRL | KEY_MASK_ALT | KEY_MASK_META | KEY_MASK_SHIFT):
		return
	entry_rows[i].edit.accept_event()
	if ev.keycode == KEY_DOWN:
		if not ev.echo or i + 1 < entry_rows.size(): # holding it down stops at the last line
			_submit("", i)
	elif i > 0:
		if _keep(entry_rows[i]):
			_type_in(entry_rows[i - 1].edit)
		else:
			entry_rows[i].edit.select_all()

func _show_marks() -> void:
	var c := Matchpoints.compute(event)
	var by_key := {}
	for r in c.rows:
		by_key[r.key] = r
	for it in entry_rows:
		if Score.parse(it.edit.text, it.row.board).kind != "error":
			_show_reading(it)
		it.ns.text = Matchpoints.num(by_key[it.row.key].ns_mp)
		it.ew.text = Matchpoints.num(by_key[it.row.key].ew_mp)
	progress.text = "%d of %d results entered" % [c.entered, c.expected]

# ---------- Results ----------

func _results() -> void:
	var c := Matchpoints.compute(event)
	var bar := Ui.flow()
	body.add_child(bar)
	for x in [["Print ranking", "ranking.html"], ["Print boards", "boards.html"], ["Print ranking and boards", "results.html"], ["Print scorecards", "scorecards.html"]]:
		var b := Ui.button(x[0], func(): _export(_files(), x[1]), x[1] == "ranking.html")
		b.tooltip_text = "Opens ready to print"
		bar.add_child(b)
	bar.add_child(saved.pdf_tick())
	bar.add_child(Ui.button("Save spreadsheets", func(): _export(_files(), "ranking.csv")))
	bar.add_child(Ui.button("Adjust a pair…", _adjust))
	if c.entered < c.expected:
		body.add_child(Ui.label("Provisional: %d of %d results entered" % [c.entered, c.expected], Ui.RED))
	elif c.expected > 0:
		body.add_child(Ui.label("All results entered", Ui.GREEN))
	var out := Ui.scroll(body)
	for g in c.groups:
		out.add_child(Ui.label(g.title, Ui.INK, 20))
		var h := Ui.row()
		out.add_child(h)
		for x in [["Place", 56, false], ["Pair", 44, false], ["Players", 0, false], ["Boards", 64, true], ["Matchpoints", 100, true], ["Maximum", 84, true], ["%", 70, true]]:
			var l := Ui.cell(x[0], x[1], Ui.MUTED, x[2])
			h.add_child(Ui.wide(l) if x[1] == 0 else l)
		for r in g.rows:
			var line := Ui.row()
			out.add_child(line)
			line.add_child(Ui.cell(Matchpoints.place_text(r), 56))
			line.add_child(Ui.cell(str(r.pair), 44))
			line.add_child(Ui.wide(Ui.cell(Store.pair_name(club, event, r.pair) + ("" if r.adjust == 0 else "  (adjusted by %+.1f)" % r.adjust), 0)))
			line.add_child(Ui.cell(str(r.boards), 64, Ui.INK, true))
			line.add_child(Ui.cell(Matchpoints.num(r.mp), 100, Ui.INK, true))
			line.add_child(Ui.cell(Matchpoints.num(r.max), 84, Ui.INK, true))
			line.add_child(Ui.cell("%.2f" % r.pct, 70, Ui.GREEN, true))

func _files() -> Dictionary:
	return {"results.html": Exporter.results_html(club, event), "ranking.html": Exporter.ranking_html(club, event),
		"boards.html": Exporter.boards_html(club, event), "scorecards.html": Exporter.scorecards_html(club, event),
		"ranking.csv": Exporter.ranking_csv(club, event),
		"boards.csv": Exporter.boards_csv(club, event)}

func _export(files: Dictionary, open: String) -> void:
	saved.send(Exporter.folder(club, event), files, open)

func _adjust() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Adjust a pair"
	d.ok_button_text = "Save"
	var v := Ui.col()
	d.add_child(v)
	v.add_child(Ui.label("Matchpoints to add. Use a minus for a penalty."))
	var r := Ui.row()
	v.add_child(r)
	var pick := OptionButton.new()
	for i in event.pairs.size():
		if Matchpoints.pair_present(event, i + 1):
			pick.add_item("%d  %s" % [i + 1, Store.pair_name(club, event, i + 1)], i + 1)
	var s := Ui.spin(0, -100, 100)
	s.step = 0.1
	var get_now := func(_i = 0): s.value = event.adjust.get(str(pick.get_selected_id()), 0)
	pick.item_selected.connect(get_now)
	get_now.call()
	r.add_child(Ui.wide(pick))
	r.add_child(s)
	d.confirmed.connect(func():
		s.apply()
		var k := str(pick.get_selected_id())
		if s.value == 0:
			event.adjust.erase(k)
		else:
			event.adjust[k] = s.value
		_changed())
	app._show(d, Vector2i(520, 150))

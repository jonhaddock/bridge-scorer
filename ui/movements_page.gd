extends VBoxContainer
## Custom movements: list, and an editor with one cell per table and round.

var app
var draft = null
var editing = null
var cells := []
var verdict: VBoxContainer
var save_button: Button
var import_notes := []
var one_winner: CheckBox
var saved: Output

func _ready() -> void:
	_list()

func _list() -> void:
	draft = null
	Ui.clear(self)
	add_child(Ui.label("Custom movements", Ui.INK, 26))
	add_child(Ui.label("Each one is saved for a number of tables and boards, and is offered when an event has the same numbers.", Ui.MUTED, 0, true))
	var p := PanelContainer.new()
	add_child(p)
	var h := HFlowContainer.new() # wraps when the window is narrow
	h.add_theme_constant_override("h_separation", 10)
	h.add_theme_constant_override("v_separation", 8)
	p.add_child(h)
	var title := Ui.edit("", "Such as Club five-table", 230)
	var tables := Ui.spin(5, 2, 30)
	var rounds := Ui.spin(5, 1, 30)
	var sets := Ui.spin(5, 1, 40)
	var per := Ui.spin(4, 1, 16)
	var arrow := Ui.spin(0, 0, 0)
	arrow.editable = false
	var start := OptionButton.new()
	var fill_start := func(_v = 0):
		start.clear()
		start.add_item("Blank")
		for m in Movement.standards(int(tables.value)):
			start.add_item(m.name)
		arrow.value = 0
		arrow.editable = false
	fill_start.call()
	tables.value_changed.connect(fill_start)
	start.item_selected.connect(func(i):
		arrow.value = 0
		arrow.editable = false
		if i > 0:
			var m: Dictionary = Movement.standards(int(tables.value))[i - 1]
			rounds.value = m.rounds.size()
			sets.value = m.sets
			arrow.max_value = m.rounds.size()
			arrow.editable = m.kind == "mitchell")
	h.add_child(Ui.field("Name", title))
	h.add_child(Ui.field("Tables", tables))
	h.add_child(Ui.field("Start from", start))
	h.add_child(Ui.field("Rounds", rounds))
	h.add_child(Ui.field("Board sets", sets))
	h.add_child(Ui.field("Boards per set", per))
	h.add_child(Ui.field("Arrow rounds", arrow))
	arrow.tooltip_text = "For a Mitchell: how many rounds at the end are arrow-switched, which gives one overall winner"
	var b := Ui.button("Create", func():
		var t := int(tables.value)
		var base := []
		if start.selected > 0:
			base = Movement.standards(t)[start.selected - 1].rounds
		var rs := []
		for r in int(rounds.value):
			var line := []
			for i in t:
				line.append(base[r][i].duplicate() if r < base.size() else [0, 0, 0])
			if r >= int(rounds.value) - int(arrow.value):
				Movement.arrow_switch(line)
			rs.append(line)
		editing = null
		import_notes = []
		draft = {"id": 0, "name": title.text.strip_edges() if title.text.strip_edges() != "" else "Custom %d-table" % t,
			"kind": "custom", "tables": t, "pairs": t * 2, "sets": int(sets.value), "per_set": int(per.value), "rounds": rs, "note": ""}
		_edit(), true)
	b.size_flags_vertical = SIZE_SHRINK_END
	h.add_child(b)
	var bring := Ui.button("Import a CSV file…", _pick_file)
	bring.size_flags_horizontal = SIZE_SHRINK_BEGIN
	var from_file := Ui.row()
	add_child(from_file)
	from_file.add_child(bring)
	from_file.add_child(Ui.flat("How to write the file", Updater.help.bind("import")))
	saved = Output.new()
	saved.app = app
	add_child(saved)
	var list := Ui.scroll(self)
	if Store.data.movements.is_empty():
		list.add_child(Ui.label("No custom movements yet.", Ui.MUTED))
	for m in Store.data.movements:
		var q := PanelContainer.new()
		list.add_child(q)
		var line := Ui.row()
		q.add_child(line)
		var v := Ui.col()
		v.add_theme_constant_override("separation", 2)
		line.add_child(v)
		v.add_child(Ui.label(m.name, Ui.INK, 17))
		v.add_child(Ui.label("%d tables, %d boards. %s" % [m.tables, Movement.total_boards(m), Movement.summary(m)], Ui.MUTED, 13))
		line.add_child(Ui.button("Edit", func():
			editing = m
			import_notes = []
			draft = m.duplicate(true)
			_edit()))
		line.add_child(Ui.button("Copy", func():
			editing = null
			import_notes = []
			draft = m.duplicate(true)
			draft.name += " copy"
			_edit()))
		var out := Ui.button("Export…", _pick_export.bind(m))
		out.tooltip_text = "Saves it as a CSV file, which Import a CSV file reads back"
		line.add_child(out)
		line.add_child(Ui.flat("Delete", func(): app.confirm("Delete the movement %s? Events already using it keep their own copy." % m.name, "Delete", func():
			Store.data.movements.erase(m)
			app.save()
			_list())))

func _pick_file() -> void:
	var d := FileDialog.new()
	d.title = "Import a movement"
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.filters = PackedStringArray(["*.csv ; CSV files", "*.txt ; Text files"])
	d.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	d.file_selected.connect(func(path):
		d.queue_free()
		_import(path))
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(800, 520))

func _pick_export(m: Dictionary) -> void:
	var d := FileDialog.new()
	d.title = "Export a movement"
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.filters = PackedStringArray(["*.csv ; CSV files"])
	d.current_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	d.current_file = Exporter.safe(m.name) + ".csv"
	d.file_selected.connect(func(path):
		d.queue_free()
		_export(m, path))
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(800, 520))

func _export(m: Dictionary, path: String) -> void:
	var err := Exporter.write(path.get_base_dir(), {path.get_file(): MovementCsv.write(m)})
	if err != "":
		app.tell(err)
		return
	saved.show_saved(path.get_base_dir(), path.get_file())

func _import(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		app.tell("“%s” is empty or couldn't be opened." % path.get_file())
		return
	var got := MovementCsv.read(bytes.get_string_from_utf8(), path.get_file().get_basename())
	if got.has("error"):
		app.tell("“%s” couldn't be imported. %s" % [path.get_file(), got.error])
		return
	editing = null
	draft = got.movement
	import_notes = got.notes
	_edit()

func _edit() -> void:
	Ui.clear(self)
	cells = []
	var head := Ui.row()
	add_child(head)
	var title := Ui.edit(draft.name, "Name", 300)
	title.text_changed.connect(func(t): draft.name = t)
	head.add_child(title)
	var size := Ui.label("", Ui.MUTED)
	var show_size := func(): size.text = "%d tables, %d board sets, %d boards in all" % [draft.tables, draft.sets, Movement.total_boards(draft)]
	show_size.call()
	head.add_child(Ui.wide(size))
	head.add_child(Ui.button("Cancel", _list))
	save_button = Ui.button("Save movement", _save, true)
	head.add_child(save_button)
	add_child(Ui.label("For each table and round, type the North-South pair, the East-West pair and the board set. Leave all three blank if the table is idle. Tab moves along the round.", Ui.MUTED, 0, true))
	for note in import_notes:
		add_child(Ui.label("From the file: " + note, Ui.INK, 0, true))
	var opts := Ui.row()
	add_child(opts)
	opts.add_child(Ui.label("Boards per set"))
	var per := Ui.spin(draft.per_set, 1, 16)
	per.value_changed.connect(func(v):
		draft.per_set = int(v)
		show_size.call()
		_check())
	opts.add_child(per)
	one_winner = CheckBox.new()
	one_winner.text = "One overall winner"
	one_winner.toggled.connect(func(on):
		draft.winners = 1 if on else 0
		_check())
	opts.add_child(one_winner)
	verdict = VBoxContainer.new()
	verdict.add_theme_constant_override("separation", 2)
	add_child(verdict)
	var area := Ui.scroll(self, true)
	var g := GridContainer.new()
	g.columns = draft.tables + 1
	g.add_theme_constant_override("h_separation", 18)
	area.add_child(g)
	g.add_child(Ui.label(""))
	for t in draft.tables:
		var th := VBoxContainer.new()
		th.add_theme_constant_override("separation", 0)
		g.add_child(th)
		th.add_child(Ui.label("Table %d" % (t + 1)))
		var names := Ui.row()
		names.add_theme_constant_override("separation", 3)
		th.add_child(names)
		for n in ["NS", "EW", "Set"]:
			names.add_child(Ui.cell(n, 42, Ui.MUTED))
	for r in draft.rounds.size():
		var rh := Ui.row()
		rh.add_theme_constant_override("separation", 2)
		g.add_child(rh)
		rh.add_child(Ui.label("Round %d" % (r + 1), Ui.MUTED, 13))
		rh.add_child(Ui.flat("Switch", func():
			Movement.arrow_switch(draft.rounds[r])
			for t in draft.tables:
				for k in 2:
					var n: int = draft.rounds[r][t][k]
					cells[r][t][k].text = "" if n == 0 else ("?" if n < 0 else str(n))
			_check(), "Arrow-switch this round: North-South and East-West change places at every table"))
		cells.append([])
		for t in draft.tables:
			var h := Ui.row()
			h.add_theme_constant_override("separation", 3)
			g.add_child(h)
			cells[r].append([])
			for k in 3:
				var v: int = draft.rounds[r][t][k]
				var e := Ui.edit("" if v == 0 else str(v), "", 42)
				e.max_length = 2
				if k == 2:
					e.add_theme_stylebox_override("normal", Ui.box(Ui.SOFT, Color("aebbb5"), 9, 6))
				e.text_changed.connect(func(s):
					# Anything that isn't a number counts as wrong, not as blank.
					draft.rounds[r][t][k] = 0 if s.strip_edges() == "" else (int(s) if s.strip_edges().is_valid_int() and int(s) > 0 else -1)
					_check())
				h.add_child(e)
				cells[r][t].append(e)
	_check()

func _check() -> void:
	Ui.clear(verdict)
	var c := Movement.check(draft)
	save_button.disabled = not c.errors.is_empty()
	# Once a pair changes direction the two sides can't be ranked apart.
	var fixed := Movement.sides_fixed(draft)
	one_winner.set_pressed_no_signal(not fixed or draft.get("winners", 0) == 1)
	one_winner.disabled = not fixed
	one_winner.tooltip_text = "Ranks everyone together" if fixed else "Pairs change direction, so there is one winner"
	for i in mini(3, c.errors.size()):
		verdict.add_child(Ui.label(c.errors[i], Ui.RED, 0, true))
	if c.errors.size() > 3:
		verdict.add_child(Ui.label("and %d more to fix" % (c.errors.size() - 3), Ui.RED))
	if c.errors.is_empty():
		verdict.add_child(Ui.label("This movement works. " + Movement.summary(draft), Ui.GREEN))
		for w in c.warnings:
			verdict.add_child(Ui.label("Note: " + w, Ui.MUTED, 0, true))

func _save() -> void:
	if draft.name.strip_edges() == "":
		draft.name = "Custom %d-table" % draft.tables
	# It may have been deleted on another device meanwhile.
	if editing != null and Store.data.movements.any(func(m): return m.id == draft.id):
		editing.merge(draft, true)
	else:
		draft.id = Store.new_id()
		Store.data.movements.append(draft)
	app.save()
	_list()

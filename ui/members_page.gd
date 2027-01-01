extends VBoxContainer
## Everyone in the club.

var app
var club: Dictionary
var list: VBoxContainer
var find: LineEdit
var show_old := false

func _ready() -> void:
	club = Store.club()
	add_child(Ui.label("Members of %s" % club.name, Ui.INK, 26))
	var add_row := Ui.row()
	add_child(add_row)
	var n := Ui.edit("", "Name", 260)
	var num := Ui.edit("", "Membership no. (optional)", 210)
	var make := func():
		var t := n.text.strip_edges()
		if t == "":
			return
		Store.add_member(club, t, num.text.strip_edges())
		app.save()
		n.text = ""
		num.text = ""
		n.grab_focus()
		_fill()
	add_row.add_child(n)
	add_row.add_child(num)
	add_row.add_child(Ui.button("Add member", make, true))
	add_row.add_child(Ui.button("Paste a list…", _paste))
	n.text_submitted.connect(func(_t): make.call())
	num.text_submitted.connect(func(_t): make.call())
	var filter_row := Ui.row()
	add_child(filter_row)
	find = Ui.edit("", "Search", 260)
	find.text_changed.connect(func(_t): _fill())
	filter_row.add_child(find)
	var old := CheckBox.new()
	old.text = "Show former members"
	old.toggled.connect(func(on):
		show_old = on
		_fill())
	filter_row.add_child(old)
	list = Ui.scroll(self)
	list.add_theme_constant_override("separation", 4)
	_fill()
	n.grab_focus.call_deferred()

func _fill() -> void:
	Ui.clear(list)
	var ms: Array = club.members.filter(func(m): return (show_old or m.active) and (find.text == "" or m.name.containsn(find.text)))
	ms.sort_custom(func(a, b): return a.name.naturalnocasecmp_to(b.name) < 0)
	if club.members.is_empty():
		list.add_child(Ui.label("No members yet. Add them one at a time, or paste a whole list of names.", Ui.MUTED, 0, true))
	elif ms.is_empty():
		list.add_child(Ui.label("Nobody matches.", Ui.MUTED))
	for m in ms:
		var r := Ui.row()
		list.add_child(r)
		var e := Ui.edit(m.name, "Name", 260)
		var num := Ui.edit(m.number, "No number", 210)
		var keep := func():
			if e.text.strip_edges() == "":
				e.text = m.name
			# Only what was typed here, in case another device has changed the rest.
			if e.text != e.get_meta("was") or num.text != num.get_meta("was"):
				if e.text != e.get_meta("was"):
					m.name = e.text.strip_edges()
				if num.text != num.get_meta("was"):
					m.number = num.text.strip_edges()
				e.set_meta("was", e.text)
				num.set_meta("was", num.text)
				app.save()
		for box in [e, num]:
			box.focus_exited.connect(keep)
			box.text_submitted.connect(func(_t): keep.call())
		r.add_child(e)
		r.add_child(num)
		if m.visitor:
			r.add_child(Ui.label("Visitor", Ui.MUTED))
			r.add_child(Ui.flat("Make a member", func():
				m.visitor = false
				app.save()
				_fill()))
		if not m.active:
			r.add_child(Ui.flat("Bring back", func():
				m.active = true
				app.save()
				_fill()))
		elif Store.member_used(club, m.id):
			r.add_child(Ui.flat("Move to former members", func():
				m.active = false
				app.save()
				_fill(), "Keeps their name in past events"))
		else:
			r.add_child(Ui.flat("Delete", func():
				app.confirm("Delete %s?" % m.name, "Delete", func():
					club.members.erase(m)
					app.save()
					_fill())))

func _paste() -> void:
	var d := ConfirmationDialog.new()
	d.title = "Paste a list of members"
	d.ok_button_text = "Add these members"
	var v := Ui.col()
	d.add_child(v)
	v.add_child(Ui.label("One member per line. Put a comma before the membership number if you have it."))
	var t := TextEdit.new()
	t.placeholder_text = "Anne Archer, 123456\nBill Baker"
	t.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(t)
	d.confirmed.connect(func():
		var have := {}
		for m in club.members:
			have[m.name.to_lower()] = true
		var skipped := 0
		for line in t.text.split("\n"):
			var bits := line.replace("\t", ",").split(",")
			var nm := bits[0].strip_edges()
			if nm == "":
				continue
			if have.has(nm.to_lower()):
				skipped += 1
				continue
			have[nm.to_lower()] = true
			Store.add_member(club, nm, bits[1].strip_edges() if bits.size() > 1 else "")
		app.save()
		_fill()
		if skipped > 0:
			app.tell.call_deferred("%d name%s already in the club and left alone." % [skipped, " was" if skipped == 1 else "s were"]))
	app._show(d, Vector2i(560, 420))
	t.grab_focus()

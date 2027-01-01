extends VBoxContainer
## The club's events, newest first.

var app

func _ready() -> void:
	var club = Store.club()
	add_child(Ui.label("Events at %s" % club.name, Ui.INK, 26))
	var view: int = app.season_view()
	var loose: Array = club.events.filter(func(e): return e.season == 0)
	_season_bar(club, view, not loose.is_empty())
	var r := Ui.flow()
	add_child(r)
	var into := maxi(view, 0) if view != app.ALL else int(club.season)
	var n := Ui.edit("", "Event name, such as Tuesday Pairs", 320)
	var d := Ui.edit(Calendar.today(), "YYYY-MM-DD", 130)
	var warn := Ui.label("", Ui.RED)
	var make := func():
		if n.text.strip_edges() == "":
			warn.text = "Give the event a name."
			n.grab_focus()
		elif not Calendar.valid(d.text.strip_edges()):
			warn.text = "Write a real date as YYYY-MM-DD."
			d.grab_focus()
		else:
			var e: Dictionary = Store.add_event(club, n.text.strip_edges(), d.text.strip_edges(), into)
			app.save()
			app.go("event", e.id)
	r.add_child(n)
	r.add_child(Calendar.field(d))
	r.add_child(Ui.button("New event", make, true))
	if into != 0 and view == app.ALL:
		r.add_child(Ui.label("Goes into %s" % Store.season(club, into).name, Ui.MUTED))
	r.add_child(warn)
	n.text_submitted.connect(func(_t): make.call())
	d.text_submitted.connect(func(_t): make.call())
	var list := Ui.scroll(self)
	var evs: Array = club.events.filter(func(e): return view == app.ALL or e.season == view)
	evs.sort_custom(func(a, b): return a.id > b.id if a.date == b.date else a.date > b.date)
	if evs.is_empty():
		list.add_child(Ui.label("No events yet." if club.events.is_empty() else "No events here.", Ui.MUTED))
	for e in evs:
		var p := PanelContainer.new()
		list.add_child(p)
		var h := Ui.row()
		p.add_child(h)
		var v := Ui.col()
		v.add_theme_constant_override("separation", 2)
		h.add_child(v)
		v.add_child(Ui.label(e.name, Ui.INK, 17))
		v.add_child(Ui.label("%s   %s" % [e.date, status(e)], Ui.MUTED, 13))
		if not club.seasons.is_empty():
			var pick := _season_pick(club, [[0, "No season"]], e.season)
			pick.tooltip_text = "The season this event belongs to"
			pick.item_selected.connect(func(i):
				e.season = pick.get_item_metadata(i)
				app.save()
				app.refresh())
			h.add_child(pick)
		h.add_child(Ui.button("Open", app.go.bind("event", e.id, "scores" if e.movement != null else "players")))
		h.add_child(Ui.flat("Delete", func(): app.confirm("Delete %s and its scores? Its file moves to the “deleted” folder inside the data folder." % e.name, "Delete event", func():
			club.events.erase(e)
			app.save()
			app.refresh())))

func _season_bar(club: Dictionary, view: int, any_loose: bool) -> void:
	var bar := Ui.flow()
	add_child(bar)
	if not club.seasons.is_empty():
		var extra := [[app.ALL, "All seasons"]]
		if any_loose or view == 0:
			extra.append([0, "No season"])
		var pick := _season_pick(club, extra, view)
		pick.item_selected.connect(func(i):
			app.view_season(pick.get_item_metadata(i))
			app.refresh())
		bar.add_child(pick)
	bar.add_child(Ui.button("New season", app.new_season))
	var s = Store.season(club, view)
	if s != null:
		bar.add_child(Ui.button("Rankings", app.go.bind("season")))
		bar.add_child(Ui.flat("Rename season", func(): app.ask("Rename season", "Season name", s.name, func(t):
			s.name = t
			app.save()
			app.refresh())))
		bar.add_child(Ui.flat("Delete season", func(): app.confirm("Delete the season %s? Its events are kept, without a season." % s.name, "Delete season", func():
			Store.delete_season(club, s)
			app.viewed.erase(club.id)
			app.save()
			app.refresh())))

func _season_pick(club: Dictionary, extra: Array, now: int) -> OptionButton:
	var pick := OptionButton.new()
	for x in extra + Store.seasons(club).map(func(s): return [s.id, s.name]):
		pick.add_item(x[1], maxi(x[0], 0))
		pick.set_item_metadata(pick.item_count - 1, x[0])
		if x[0] == now:
			pick.select(pick.item_count - 1)
	pick.size_flags_vertical = SIZE_SHRINK_CENTER
	return pick

static func status(e: Dictionary) -> String:
	if e.movement == null:
		return "%d pairs, no movement chosen" % Store.real_pairs(e)
	var c := Matchpoints.compute(e)
	return "%d pairs, %s, %s" % [Store.real_pairs(e), e.movement.name,
		"complete" if c.entered == c.expected and c.expected > 0 else "%d of %d results entered" % [c.entered, c.expected]]

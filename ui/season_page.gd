extends VBoxContainer
## Rankings of players and partnerships over a season.

var app
var club: Dictionary
var season
var out: VBoxContainer
var by := "players"
var saved: Output

func _ready() -> void:
	club = Store.club()
	season = Store.season(club, app.season_view())
	if season == null:
		season = Store.season(club, club.season)
	add_child(Ui.label("Season rankings", Ui.INK, 26))
	if season == null:
		add_child(Ui.label("There are no seasons yet. Add one under Events, then put events into it.", Ui.MUTED, 0, true))
		add_child(Ui.button("Go to Events", app.go.bind("events"), true))
		get_child(-1).size_flags_horizontal = SIZE_SHRINK_BEGIN
		return
	saved = Output.new()
	saved.app = app
	var bar := Ui.flow()
	add_child(bar)
	var pick := OptionButton.new()
	for s in Store.seasons(club):
		pick.add_item(s.name)
		pick.set_item_metadata(pick.item_count - 1, s.id) # too big for an item id once shared
		if s.id == season.id:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i):
		app.view_season(pick.get_item_metadata(i))
		app.refresh())
	bar.add_child(pick)
	bar.add_child(Ui.button("Print rankings", func(): _export({"rankings.html": Exporter.season_html(club, season)}, "rankings.html"), true))
	bar.add_child(saved.pdf_tick())
	bar.add_child(Ui.button("Save spreadsheets", func(): _export(
		{"players.csv": Exporter.season_csv(club, season, "players"), "pairs.csv": Exporter.season_csv(club, season, "pairs")}, "players.csv")))
	add_child(saved)
	var rules := Ui.flow()
	add_child(rules)
	var show := OptionButton.new()
	show.add_item("Players")
	show.add_item("Pairs")
	show.item_selected.connect(func(i):
		by = ["players", "pairs"][i]
		_fill())
	rules.add_child(show)
	var few := CheckBox.new()
	few.text = "Count only the best"
	few.button_pressed = season.best > 0
	var best := Ui.spin(season.best if season.best > 0 else 5, 1, 200)
	best.editable = season.best > 0
	few.toggled.connect(func(on):
		best.editable = on
		_change("best", int(best.value) if on else 0))
	best.value_changed.connect(func(v): _change("best", int(v)))
	rules.add_child(few)
	rules.add_child(best)
	rules.add_child(Ui.label("Events needed for a place"))
	var least := Ui.spin(season.least, 1, 200)
	least.value_changed.connect(func(v): _change("least", int(v)))
	rules.add_child(least)
	for c in rules.get_children():
		c.size_flags_vertical = SIZE_SHRINK_CENTER
	size_flags_vertical = SIZE_EXPAND_FILL
	out = Ui.scroll(self)
	_fill()

func _export(files: Dictionary, open: String) -> void:
	var named := {}
	for f in files:
		named[Exporter.season_file(club, season, f)] = files[f]
	saved.send(named, Exporter.season_file(club, season, open))

func _change(what: String, v: int) -> void:
	season[what] = v
	app.save()
	_fill()

func _fill() -> void:
	Ui.clear(out)
	var c := Season.compute(club, season)
	var about := "%d finished event%s. %s" % [c.done.size(), "" if c.done.size() == 1 else "s", Season.rule(season)]
	out.add_child(Ui.label(about, Ui.MUTED, 0, true))
	if not c.open.is_empty():
		out.add_child(Ui.label("Not counted until every result is in: %s." % ", ".join(c.open.map(func(e): return "%s (%s)" % [e.name, e.date])), Ui.RED, 0, true))
	if c[by].is_empty():
		return
	var h := Ui.row()
	out.add_child(h)
	for x in [["Place", 56, false], ["Players" if by == "players" else "Pairs", 0, false], ["Events", 70, true], ["Counted", 80, true], ["Best %", 80, true], ["Average %", 100, true]]:
		var l := Ui.cell(x[0], x[1], Ui.MUTED, x[2])
		h.add_child(Ui.wide(l) if x[1] == 0 else l)
	for r in c[by]:
		var line := Ui.row()
		out.add_child(line)
		line.add_child(Ui.cell(Season.place_text(r), 56))
		line.add_child(Ui.wide(Ui.cell(r.name, 0)))
		line.add_child(Ui.cell(str(r.played), 70, Ui.INK, true))
		line.add_child(Ui.cell(str(r.counted), 80, Ui.INK, true))
		line.add_child(Ui.cell("%.2f" % r.best, 80, Ui.INK, true))
		line.add_child(Ui.cell("%.2f" % r.average, 100, Ui.GREEN if r.ranked else Ui.MUTED, true))

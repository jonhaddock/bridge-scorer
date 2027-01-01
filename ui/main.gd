extends Control
## The window: a sidebar and whichever screen is open.

var content: MarginContainer
var side: VBoxContainer
var update_slot: VBoxContainer # redrawn by itself, so that news of an update never disturbs typing
var page := "events"
var event_id := 0
var event_tab := "players"
var saving_failed := false
var cloud_line: Label
var behind := false # another device changed something that isn't on screen yet
var closing := false
var viewed := {} # club id -> season shown: ALL, 0 for events without one, or its id

const ALL := -1
const LEAST := Vector2i(1140, 620) # the smallest window that everything fits in

func _ready() -> void:
	theme = Ui.theme()
	_scale_window()
	get_window().title = "Bridge Scorer"
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 0)
	h.set_anchors_preset(PRESET_FULL_RECT)
	add_child(h)
	var p := PanelContainer.new()
	p.custom_minimum_size.x = 220
	p.add_theme_stylebox_override("panel", Ui.box(Color("e9eeeb"), Color.TRANSPARENT, 14, 18, 0))
	h.add_child(p)
	side = Ui.col()
	p.add_child(side)
	content = MarginContainer.new()
	content.size_flags_horizontal = SIZE_EXPAND_FILL
	for m in ["left", "right"]:
		content.add_theme_constant_override("margin_" + m, 26)
	for m in ["top", "bottom"]:
		content.add_theme_constant_override("margin_" + m, 20)
	h.add_child(content)
	refresh()
	if Store.load_message != "":
		tell(Store.load_message)
	_mac_menu()
	Updater.changed.connect(_fill_update_slot)
	Updater.offer.connect(func():
		# Never on top of another question. The button in the sidebar stays either way.
		if not get_children().any(func(c): return c is Window and c.visible):
			offer_update())
	Updater.start()
	Sync.status_changed.connect(_show_cloud)
	Sync.data_changed.connect(_cloud_changed)
	Sync.clashed.connect(tell)
	get_tree().auto_accept_quit = false
	var t := Timer.new()
	t.timeout.connect(func():
		if OS.get_name() == "Windows": # says nothing when the window moves to a screen with another scale
			_fit_scale()
		if behind:
			_catch_up())
	add_child(t)
	t.start(1.0)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree():
		get_viewport().gui_release_focus() # keeps a score that was typed without pressing Return
		_close()
	if what == NOTIFICATION_WM_ABOUT and is_inside_tree():
		go("about")
	if what == NOTIFICATION_WM_DPI_CHANGE and is_inside_tree():
		_fit_scale()

## Sends the last changes before closing, but doesn't wait long for a slow connection. Then installs an update that is waiting.
func _close() -> void:
	if closing:
		return
	closing = true
	if Sync.status != Sync.OFFLINE and Sync.waiting():
		Sync.run()
		var until := Time.get_ticks_msec() + 4000
		while Time.get_ticks_msec() < until and Sync.waiting() and not Sync.status in [Sync.OFFLINE, Sync.PROBLEM, Sync.SIGNED_OUT]:
			await get_tree().create_timer(0.1).timeout
	# Last, because it replaces the app that this is running from.
	if Store.data.updates == "auto" and Updater.state == Updater.READY and Store.save() and not Updater.install():
		Store.data.updates = "ask" # or it would download again at every start, and fail without saying so
		Store.save()
	get_tree().quit()

func _cloud_changed(keys: Array) -> void:
	behind = true
	if "all" in keys and page == "event": # joining the cloud can renumber events
		go("events")
	_catch_up()

func _catch_up() -> void:
	if page == "event":
		var club = Store.club()
		if club == null or not club.events.any(func(e): return e.id == event_id):
			behind = false
			go("events")
			tell("This event was deleted on another device.")
			return
		if event_tab == "scores":
			behind = false
			content.get_child(0).cloud_changed()
			return
	if page == "settings":
		behind = false
		_fill_side()
	elif not _in_use():
		behind = false
		if page == "event":
			content.get_child(0).cloud_changed()
		else:
			refresh()

## Redrawing now would lose something half typed, half dragged or open.
func _in_use() -> bool:
	if get_viewport().gui_is_dragging() or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or DisplayServer.get_window_list().size() > 1:
		return true
	if not get_window().get_embedded_subwindows().is_empty():
		return true
	if page == "movements" and content.get_child(0).draft != null:
		return true
	return content.find_children("*", "LineEdit", true, false).any(func(e): return e.has_meta("was") and e.text != e.get_meta("was"))

func _show_cloud() -> void:
	if cloud_line == null or not is_instance_valid(cloud_line):
		return
	cloud_line.text = {Sync.OFF: "", Sync.SIGNED_OUT: "Cloud sync: signed out", Sync.WORKING: "Syncing…", Sync.DONE: "Synced",
		Sync.OFFLINE: "Offline, will sync later", Sync.PROBLEM: "Sync problem: see Settings"}[Sync.status]
	cloud_line.visible = cloud_line.text != ""
	cloud_line.add_theme_color_override("font_color", Ui.RED if Sync.status == Sync.PROBLEM else Ui.MUTED)

func _fit_scale() -> void:
	var w := get_window()
	var s := _screen_scale(w.current_screen)
	if s != w.content_scale_factor or w.min_size == Vector2i.ZERO:
		w.content_scale_factor = s
		w.min_size = Vector2i(Vector2(LEAST) * s)

## Only Macs and some Linux desktops tell Godot the scale. Windows gives it as dots per inch, where 96 is normal.
func _screen_scale(screen: int) -> float:
	var s := DisplayServer.screen_get_scale(screen)
	var dpi := DisplayServer.screen_get_dpi(screen)
	var size := DisplayServer.screen_get_size(screen)
	match OS.get_name():
		"macOS":
			return s
		"Windows":
			s = dpi / 96.0
		_: # here it is worked out from the screen's size, so only trust it for a clearly dense screen
			if s == 1.0 and dpi >= 192 and size.y >= 1400:
				s = 2.0
	# The whole window has to fit, with room for the title and task bars.
	return clampf(s, 1.0, maxf(1.0, minf(size.x / float(LEAST.x), size.y / float(LEAST.y + 90))))

## Retina screens report sizes in real pixels, so enlarge everything to match.
func _scale_window() -> void:
	var w := get_window()
	_fit_scale()
	var s := w.content_scale_factor
	var area := DisplayServer.screen_get_usable_rect(w.current_screen)
	if s > 1.0:
		w.size = Vector2i(mini(int(1280 * s), area.size.x), mini(int(800 * s), area.size.y - int(40 * s)))
		w.position = area.position + (area.size - w.size) / 2

func go(where: String, id := 0, tab := "players") -> void:
	page = where
	event_id = id
	event_tab = tab
	refresh()

func season_view() -> int:
	var club = Store.club()
	var v: int = viewed.get(club.id, club.season if club.season != 0 else ALL)
	return v if v <= 0 or Store.season(club, v) != null else ALL

func view_season(id: int) -> void:
	viewed[Store.club().id] = id
	if id > 0:
		Store.club().season = id
		save()

## Lives here because the events page is redrawn between the two questions.
func new_season() -> void:
	ask("New season", "Season name, such as 2026-27", "", func(t):
		var club: Dictionary = Store.club()
		var s: Dictionary = Store.add_season(club, t)
		view_season(s.id)
		refresh()
		var loose: Array = club.events.filter(func(e): return e.season == 0)
		if loose.is_empty():
			return
		confirm("Also put the %d event%s without a season into %s?" % [loose.size(), "" if loose.size() == 1 else "s", t], "Put into season", func():
			for e in loose:
				e.season = s.id
			save()
			refresh()))

func save() -> void:
	if Store.save():
		saving_failed = false
	elif not saving_failed:
		saving_failed = true
		tell("Your last change couldn't be saved to disk. Check that this computer has free space, then make the change again.")

func _fill_side() -> void:
	Ui.clear(side)
	var club = Store.club()
	side.add_child(Ui.label("Club", Ui.MUTED, 13))
	if not Store.data.clubs.is_empty():
		var pick := OptionButton.new()
		pick.fit_to_longest_item = false
		pick.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		for c in Store.data.clubs:
			pick.add_item(c.name)
			if c.id == Store.data.current_club:
				pick.select(pick.item_count - 1)
		pick.item_selected.connect(func(i):
			Store.data.current_club = Store.data.clubs[i].id
			save()
			go("events"))
		side.add_child(pick)
	var hb := Ui.row()
	hb.add_child(Ui.button("New club", func(): ask("New club", "Club name", "", func(t):
		Store.add_club(t)
		save()
		go("members"))))
	if club != null:
		hb.add_child(Ui.button("Rename", func(): ask("Rename club", "Club name", club.name, func(t):
			club.name = t
			save()
			refresh())))
	side.add_child(hb)
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	side.add_child(gap)
	if club != null:
		for n in [["events", "Events"], ["season", "Season rankings"], ["members", "Members"], ["movements", "Custom movements"]]:
			var b := Ui.flat(n[1], go.bind(n[0]))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if page == n[0] or (page == "event" and n[0] == "events"):
				b.add_theme_stylebox_override("normal", Ui.box(Color.WHITE, Ui.LINE))
			side.add_child(b)
	elif page == "about":
		var back := Ui.flat("Back to start", go.bind("events"))
		back.alignment = HORIZONTAL_ALIGNMENT_LEFT
		side.add_child(back)
	var fill := Control.new()
	fill.size_flags_vertical = SIZE_EXPAND_FILL
	side.add_child(fill)
	var folder := Ui.flat("Show data folder", func(): open_path(ProjectSettings.globalize_path(Store.root)), "Copy this folder to back up all clubs and events")
	folder.alignment = HORIZONTAL_ALIGNMENT_LEFT
	side.add_child(folder)
	if Updater.repository != "":
		var help := Ui.flat("Help", func(): Updater.help(page), "Opens the guide on GitHub, at the part about this screen")
		help.alignment = HORIZONTAL_ALIGNMENT_LEFT
		side.add_child(help)
	var settings := Ui.flat("Settings", go.bind("settings"))
	settings.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if page == "settings":
		settings.add_theme_stylebox_override("normal", Ui.box(Color.WHITE, Ui.LINE))
	side.add_child(settings)
	var about := Ui.flat("About and updates", go.bind("about"))
	about.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if page == "about":
		about.add_theme_stylebox_override("normal", Ui.box(Color.WHITE, Ui.LINE))
	side.add_child(about)
	update_slot = Ui.col()
	side.add_child(update_slot)
	_fill_update_slot()
	cloud_line = Ui.label("", Ui.MUTED, 13, true)
	side.add_child(cloud_line)
	_show_cloud()

func refresh() -> void:
	behind = false
	_fill_side()
	Ui.clear(content)
	var club = Store.club()
	if page == "about":
		_open(preload("res://ui/about_page.gd").new())
		return
	if club == null and page != "settings":
		var v := Ui.col()
		content.add_child(v)
		v.add_child(Ui.label("Start with your club", Ui.INK, 26))
		v.add_child(Ui.label("Add the club, then its members. After that you can set up an event.", Ui.MUTED, 0, true))
		var line := Ui.row()
		v.add_child(line)
		var e := Ui.edit("", "Club name", 320)
		line.add_child(e)
		var make := func():
			if e.text.strip_edges() != "":
				Store.add_club(e.text.strip_edges())
				save()
				go("members")
		line.add_child(Ui.button("Add club", make, true))
		e.text_submitted.connect(func(_t): make.call())
		e.grab_focus.call_deferred()
		return
	var screen: Control
	match page:
		"members": screen = preload("res://ui/members_page.gd").new()
		"movements": screen = preload("res://ui/movements_page.gd").new()
		"settings": screen = preload("res://ui/settings_page.gd").new()
		"season": screen = preload("res://ui/season_page.gd").new()
		"event": screen = preload("res://ui/event_page.gd").new()
		_: screen = preload("res://ui/events_page.gd").new()
	_open(screen)

func _open(screen: Control) -> void:
	screen.app = self
	screen.size_flags_horizontal = SIZE_EXPAND_FILL
	content.add_child(screen)

## Opens a file or folder in its usual app. Takes a plain path, never a file:// address: Godot escapes
## those again on macOS, which then opens nothing and reports no error.
func open_path(path: String) -> void:
	var failed := false
	if OS.get_name() == "macOS":
		failed = OS.execute("/usr/bin/open", [path]) != 0 # says whether it worked; shell_open doesn't
	else:
		failed = OS.shell_open(path.replace("/", "\\") if OS.get_name() == "Windows" else path) != OK
	if failed:
		tell("This couldn't be opened, but it is saved here:\n%s" % path)

## Adds to the menu with the app's name at the top of a Mac's screen. Its own About item sends NOTIFICATION_WM_ABOUT.
func _mac_menu() -> void:
	if OS.get_name() == "macOS" and NativeMenu.has_system_menu(NativeMenu.APPLICATION_MENU_ID):
		NativeMenu.add_item(NativeMenu.get_system_menu(NativeMenu.APPLICATION_MENU_ID), "Check for Updates…", _check_for_updates, Callable(), null, KEY_NONE, 1)

## A method, because macOS frees the menu after Godot has shut GDScript down, and freeing a lambda then crashes the app as it closes.
func _check_for_updates(_tag) -> void:
	go("about")
	Updater.check()

func _fill_update_slot() -> void:
	Ui.clear(update_slot)
	if Updater.state in [Updater.AVAILABLE, Updater.READY] and page != "about":
		update_slot.add_child(Ui.button("Version %s is out" % Updater.latest.version, offer_update, true))

func offer_update() -> void:
	if Updater.state == Updater.READY:
		confirm("Version %s is ready. Bridge Scorer will close and open again. Everything you have entered is kept." % Updater.latest.version, "Restart now", restart_to_update)
		return
	var d := ConfirmationDialog.new()
	d.title = "Version %s is out" % Updater.latest.version
	var v := Ui.col()
	d.add_child(v)
	v.add_child(Ui.label("You have version %s.%s" % [Updater.version(), "" if Updater.latest.notes == "" else " What's new:"]))
	Ui.scroll(v).add_child(Ui.label(Updater.latest.notes, Ui.INK, 0, true))
	if Updater.blocked() != "":
		var why := Ui.label(Updater.blocked(), Ui.MUTED, 13, true)
		why.custom_minimum_size.x = 460 # a wrapped label without a width makes the window very tall
		v.add_child(why)
	d.ok_button_text = "Update now" if Updater.blocked() == "" else "Open download page"
	d.cancel_button_text = "Later"
	var skip := d.add_button("Skip this version", true)
	skip.pressed.connect(func():
		Store.data.skip_update = Updater.latest.version
		save()
		d.hide())
	d.confirmed.connect(start_update)
	_show(d, Vector2i(520, 340))

func start_update() -> void:
	if Updater.blocked() != "":
		OS.shell_open(Updater.latest.page)
		return
	go("about") # shows the progress
	await Updater.download()
	if Updater.state == Updater.READY:
		restart_to_update()

## Only restarts once everything typed is safely on disk.
func restart_to_update() -> void:
	get_viewport().gui_release_focus()
	if not Store.save():
		saving_failed = true
		tell("Your last change couldn't be saved to disk, so the update was not installed. Check that this computer has free space, then try again.")
	elif Updater.install():
		Updater.open_after_quit()
		get_tree().quit()
	else:
		tell(Updater.problem)

func tell(msg: String) -> void:
	var d := AcceptDialog.new()
	d.title = "Bridge Scorer"
	d.dialog_text = msg
	d.dialog_autowrap = true
	_show(d, Vector2i(520, 170))

func confirm(msg: String, yes: String, action: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = "Bridge Scorer"
	d.dialog_text = msg
	d.dialog_autowrap = true
	d.ok_button_text = yes
	d.confirmed.connect(action)
	_show(d, Vector2i(460, 160))

func ask(title: String, hint: String, value: String, action: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = "Save"
	var e := Ui.edit(value, hint, 360)
	d.add_child(e)
	d.register_text_enter(e)
	d.confirmed.connect(func():
		if e.text.strip_edges() != "":
			action.call(e.text.strip_edges()))
	_show(d, Vector2i(420, 120))
	e.grab_focus()

## Asks for a date, picked from a calendar or typed. Stays open until it is a real date.
func ask_date(title: String, value: String, action: Callable) -> void:
	var d := ConfirmationDialog.new()
	d.title = title
	d.ok_button_text = "Save"
	d.dialog_hide_on_ok = false
	var v := Ui.col()
	d.add_child(v)
	var e := Ui.edit(value, "YYYY-MM-DD")
	v.add_child(e)
	var warn := Ui.label("", Ui.RED, 13)
	var cal := Calendar.new()
	cal.show_date(value)
	v.add_child(cal)
	v.add_child(warn)
	cal.picked.connect(func(t):
		e.text = t
		warn.text = "")
	e.text_changed.connect(func(t):
		cal.show_date(t.strip_edges())
		warn.text = "")
	d.register_text_enter(e)
	d.confirmed.connect(func():
		var t := e.text.strip_edges()
		if Calendar.valid(t):
			d.hide()
			action.call(t)
		else:
			warn.text = "Write a real date as YYYY-MM-DD."
			e.grab_focus())
	_show(d, Vector2i(340, 360))
	e.grab_focus()

func _show(d: AcceptDialog, dialog_size: Vector2i) -> void:
	add_child(d)
	d.theme = theme
	d.visibility_changed.connect(func():
		if not d.visible:
			d.queue_free())
	d.popup_centered(dialog_size)

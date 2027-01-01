extends VBoxContainer
## Settings: the results folder, and cloud sync through Firebase.

var app
var out: VBoxContainer
var state: Label
var people: TextEdit
var trouble: HBoxContainer

func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_child(Ui.label("Settings", Ui.INK, 26))
	out = Ui.scroll(self)
	Sync.status_changed.connect(_show_status)
	_draw()

func _draw() -> void:
	Ui.clear(out)
	state = null
	_results_box()
	var v := _box("Cloud sync")
	if not Sync.configured():
		v.add_child(Ui.label("Keeps the same clubs, events and movements on several computers, through a Firebase project that you own. Scoring carries on without Wi-Fi, and changes are sent when it is back. Until this is set up, everything stays on this computer.", Ui.INK, 0, true))
		_connect_box()
		_steps()
		return
	v.add_child(Ui.label("Firebase project: %s" % Sync.config.project, Ui.MUTED))
	state = Ui.label("", Ui.INK, 0, true)
	v.add_child(state)
	trouble = Ui.row()
	v.add_child(trouble)
	trouble.add_child(Ui.button("Help with this", Updater.help.bind("trouble")))
	trouble.add_child(Ui.button("Open my rules in Firebase", _open_rules))
	if Sync.signed_in():
		var h := Ui.row()
		v.add_child(h)
		h.add_child(Ui.button("Sync now", Sync.run, true))
		h.add_child(Ui.button("Sign out", func():
			Sync.sign_out()
			_draw()))
		h.add_child(_off_button())
	else:
		_sign_in(v)
	_show_status()
	_rules_box("Scorers who can sign in")

func _results_box() -> void:
	var v := _box("Results folder")
	v.add_child(Ui.label("Rankings, results, table cards and spreadsheets are saved here. This is set separately on each computer.", Ui.INK, 0, true))
	v.add_child(Ui.label(Exporter.folder(), Ui.MUTED, 0, true))
	var h := Ui.row()
	v.add_child(h)
	h.add_child(Ui.button("Choose folder…", _pick_folder))
	if Store.data.results_folder != "":
		h.add_child(Ui.flat("Use Documents > Bridge Scorer", _set_folder.bind("")))

func _pick_folder() -> void:
	var d := FileDialog.new()
	d.title = "Choose the results folder"
	d.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.use_native_dialog = true
	d.current_dir = Exporter.folder() if DirAccess.dir_exists_absolute(Exporter.folder()) else OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	d.dir_selected.connect(func(path):
		d.queue_free()
		_set_folder(path))
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered(Vector2i(800, 520))

func _set_folder(path: String) -> void:
	Store.data.results_folder = path
	app.save()
	_draw()

func _box(title: String) -> VBoxContainer:
	var p := PanelContainer.new()
	out.add_child(p)
	var v := Ui.col()
	p.add_child(v)
	v.add_child(Ui.label(title, Ui.INK, 20))
	return v

func _off_button() -> Button:
	return Ui.flat("Turn off cloud sync", func(): app.confirm("Turn off cloud sync? This computer and the cloud both keep their data, but changes stop travelling between them.", "Turn off", func():
		Sync.turn_off()
		_draw()))

func _sign_in(v: VBoxContainer) -> void:
	var h := Ui.flow()
	v.add_child(h)
	var email := Ui.edit(Sync.config.email, "Email", 260)
	var pass_box := Ui.edit("", "Password", 200)
	pass_box.secret = true
	var note := Ui.label("", Ui.RED, 0, true)
	h.add_child(email)
	h.add_child(pass_box)
	var go := Ui.button("Sign in", func(): pass, true)
	var submit := func():
		if go.disabled:
			return
		go.disabled = true
		go.text = "Signing in…"
		note.text = ""
		var wrong: String = await Sync.sign_in(email.text.strip_edges(), pass_box.text)
		if not is_inside_tree() or not is_instance_valid(go):
			return
		go.disabled = false
		go.text = "Sign in"
		if wrong == "":
			_draw()
		else:
			note.text = wrong
	go.pressed.connect(submit)
	h.add_child(go)
	for e in [email, pass_box]:
		e.text_submitted.connect(func(_t): submit.call())
	h.add_child(Ui.flat("Email me a link to set my password", func():
		if email.text.strip_edges() == "":
			note.text = "Type your email first."
			return
		var wrong: String = await Sync.reset_password(email.text.strip_edges())
		if is_instance_valid(note):
			note.text = wrong if wrong != "" else "If that address has an account, a link is on its way."))
	h.add_child(_off_button())
	v.add_child(note)

func _show_status() -> void:
	if state == null or not is_instance_valid(state):
		return
	state.text = describe()
	state.add_theme_color_override("font_color", Ui.RED if Sync.status == Sync.PROBLEM else Ui.INK)
	trouble.visible = Sync.status in [Sync.PROBLEM, Sync.OFFLINE]
	trouble.get_child(1).visible = Sync.status == Sync.PROBLEM

func _open_rules() -> void:
	OS.shell_open("https://console.firebase.google.com/project/%s/firestore/rules" % (Sync.config.project if Sync.configured() else "_"))

static func describe() -> String:
	var when := ""
	if Sync.last_done > 0:
		var zone: int = Time.get_time_zone_from_system().bias * 60
		var day := Time.get_datetime_string_from_unix_time(int(Sync.last_done) + zone, true)
		when = " Last synced %s." % (day.substr(11, 5) if day.left(10) == Calendar.today() else day.left(16))
	match Sync.status:
		Sync.SIGNED_OUT: return Sync.message if Sync.message != "" else "Sign in to start syncing."
		Sync.WORKING: return "Syncing as %s…" % Sync.config.email
		Sync.DONE: return "Up to date, signed in as %s.%s" % [Sync.config.email, when]
		Sync.OFFLINE, Sync.PROBLEM: return "%s Changes are saved on this computer and will be sent later.%s" % [Sync.message, when]
	return ""

func _connect_box() -> void:
	var v := _box("Connect this computer")
	v.add_child(Ui.label("Paste the configuration from your Firebase project (step 5 below). On a second computer, paste the same one.", Ui.INK, 0, true))
	var t := TextEdit.new()
	t.placeholder_text = "const firebaseConfig = {\n  apiKey: \"AIza…\",\n  projectId: \"my-bridge-club\",\n  …\n};"
	t.custom_minimum_size.y = 130
	v.add_child(t)
	var note := Ui.label("", Ui.RED, 0, true)
	var h := Ui.row()
	v.add_child(h)
	h.add_child(Ui.button("Connect", func():
		if Sync.set_up(t.text):
			_draw()
		else:
			note.text = "The apiKey and projectId lines weren't found. Copy everything between the curly brackets.", true))
	h.add_child(Ui.wide(note))

func _steps() -> void:
	var v := _box("Set up Firebase, once")
	for s in [
		"1.  Open the Firebase console with the button below, sign in with a Google account and create a project. Google Analytics isn't needed. The free Spark plan is enough.",
		"2.  Under Security > Authentication, press Get started and turn on Email/Password. Then, under Users, add a user for each scorer, with an email and a password.",
		"3.  Under Databases & Storage > Firestore, press Create database. Choose Standard edition if asked, leave the name as (default), pick the location europe-west2 (London), and start in production mode. The location can't be changed afterwards.",
		"4.  List the scorers' emails below, press Copy access rules, paste them over everything on Firestore's Rules tab, and press Publish. Only those people can then see the data.",
		"5.  In Project settings > General, under Your apps, add a web app (</>). Any name will do, and hosting isn't needed. Copy the firebaseConfig it shows and paste it above."]:
		v.add_child(Ui.label(s, Ui.INK, 0, true))
	var h := Ui.row()
	v.add_child(h)
	h.add_child(Ui.button("Open the Firebase console", func(): OS.shell_open("https://console.firebase.google.com/")))
	h.add_child(Ui.button("Full instructions", Updater.help.bind("settings")))
	_rules_box("Access rules (step 4)")

func _rules_box(title: String) -> void:
	var v := _box(title)
	v.add_child(Ui.label("One email on each line. Add each person under Authentication > Users in Firebase first. Then copy the rules, replace everything on Firestore's Rules tab with them, and publish. Changing this list does nothing until you publish.", Ui.MUTED, 0, true))
	people = TextEdit.new()
	people.text = "\n".join(Sync.config.scorers)
	people.placeholder_text = "you@example.com"
	people.custom_minimum_size.y = 90
	v.add_child(people)
	var note := Ui.label("", Ui.MUTED, 0, true)
	var h := Ui.row()
	v.add_child(h)
	h.add_child(Ui.button("Copy access rules", func():
		var list: Array = Sync.clean_emails(people.text)
		if list.is_empty():
			note.text = "Type at least one email first."
			return
		Sync.config.scorers = list
		Sync.save_config()
		people.text = "\n".join(list)
		DisplayServer.clipboard_set(Sync.rules(list))
		note.text = "Copied, for %d scorer%s. Now paste and publish them in Firebase." % [list.size(), "" if list.size() == 1 else "s"]))
	h.add_child(Ui.button("Open the Rules tab", _open_rules))
	h.add_child(Ui.flat("Help with rules", Updater.help.bind("rules")))
	h.add_child(Ui.wide(note))

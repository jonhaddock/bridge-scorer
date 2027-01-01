extends VBoxContainer
## The version, updates and licences.

var app
var status: VBoxContainer
var bar: ProgressBar

const CHOICES := [["ask", "Ask me first"], ["auto", "Install it when I quit"], ["off", "Do nothing until I check"]]

func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var top := Ui.row()
	top.add_theme_constant_override("separation", 16)
	add_child(top)
	var icon := TextureRect.new()
	icon.texture = preload("res://icon.png")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(72, 72)
	top.add_child(icon)
	var v := Ui.col()
	top.add_child(v)
	v.add_child(Ui.label("Bridge Scorer", Ui.INK, 26))
	v.add_child(Ui.label("Version %s" % Updater.version(), Ui.MUTED))
	add_child(Ui.label("Scores duplicate bridge matchpoint pairs events.", Ui.INK, 0, true))
	add_child(Ui.label("Updates", Ui.INK, 19))
	status = Ui.col()
	add_child(status)
	var pick := OptionButton.new()
	for c in CHOICES:
		pick.add_item(c[1])
		if c[0] == Store.data.updates:
			pick.select(pick.item_count - 1)
	pick.item_selected.connect(func(i):
		Store.data.updates = CHOICES[i][0]
		app.save())
	pick.size_flags_horizontal = SIZE_SHRINK_BEGIN
	add_child(Ui.field("When there is a new version", pick))
	add_child(Ui.label("The app looks for a new version on GitHub each time it opens, unless you choose to check yourself. Nothing about your club is sent to GitHub.", Ui.MUTED, 13, true))
	var links := Ui.flow()
	add_child(links)
	if Updater.repository != "":
		links.add_child(Ui.button("Open GitHub page", func(): OS.shell_open(Updater.site + "/" + Updater.repository)))
		links.add_child(Ui.button("Help", Updater.help.bind("events")))
	links.add_child(Ui.button("Licences", _licences))
	Updater.changed.connect(_fill)
	_fill()

func _process(_delta: float) -> void:
	if bar != null:
		bar.value = Updater.progress()

func _fill() -> void:
	Ui.clear(status)
	bar = null
	var again := "Check for updates"
	match Updater.state:
		Updater.CHECKING:
			status.add_child(Ui.label("Checking for a new version…", Ui.MUTED))
			return
		Updater.CURRENT:
			status.add_child(Ui.label("You have the latest version.", Ui.GREEN))
		Updater.AVAILABLE:
			status.add_child(Ui.label("Version %s is out." % Updater.latest.version, Ui.GREEN))
			_button("See what's new and update", app.offer_update, true)
			return
		Updater.DOWNLOADING:
			status.add_child(Ui.label("Downloading version %s…" % Updater.latest.version))
			bar = ProgressBar.new()
			bar.max_value = 1
			bar.step = 0.001
			bar.custom_minimum_size = Vector2(360, 22)
			bar.size_flags_horizontal = SIZE_SHRINK_BEGIN
			bar.add_theme_stylebox_override("background", Ui.box(Color.WHITE, Ui.LINE, 4, 2))
			bar.add_theme_stylebox_override("fill", Ui.box(Color("b9d9cd"), Color.TRANSPARENT, 4, 2))
			bar.add_theme_color_override("font_color", Ui.INK)
			status.add_child(bar)
			return
		Updater.UNPACKING:
			status.add_child(Ui.label("Checking the download…", Ui.MUTED))
			return
		Updater.READY:
			status.add_child(Ui.label("Version %s is ready.%s" % [Updater.latest.version, " It will be installed when you quit." if Store.data.updates == "auto" else ""], Ui.GREEN))
			_button("Restart now", app.restart_to_update, true)
			return
		Updater.FAILED:
			status.add_child(Ui.label(Updater.problem, Ui.RED, 0, true))
			if Updater.latest.has("page"):
				_button("Open download page", func(): OS.shell_open(Updater.latest.page), false)
			again = "Try again"
	_button(again, Updater.check, false)

func _button(text: String, action: Callable, primary: bool) -> void:
	var b := Ui.button(text, action, primary)
	b.size_flags_horizontal = SIZE_SHRINK_BEGIN
	status.add_child(b)

func _licences() -> void:
	var d := AcceptDialog.new()
	d.title = "Licences"
	var text := "Bridge Scorer is made with Godot Engine.\n\n%s\n\nIt uses the Open Sans font.\n\n%s\n\nIt includes Mozilla's list of certificate authorities, under the Mozilla Public License 2.0: https://www.mozilla.org/MPL/2.0/" % [Engine.get_license_text(), FileAccess.get_file_as_string("res://fonts/OpenSans-licence.txt")]
	Ui.scroll(d).add_child(Ui.label(text, Ui.INK, 13, true))
	app._show(d, Vector2i(640, 480))

class_name Calendar
extends VBoxContainer
## A month to pick a date from. Dates are written YYYY-MM-DD throughout.

signal picked(date: String)

const MONTHS := ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]

var chosen := ""
var year := 2000
var month := 1
var title: Label
var days: GridContainer

func _init() -> void:
	add_theme_constant_override("separation", 6)
	var top := Ui.row()
	top.add_theme_constant_override("separation", 0)
	add_child(top)
	top.add_child(Ui.flat("«", _turn.bind(-12), "Previous year"))
	top.add_child(Ui.flat("‹", _turn.bind(-1), "Previous month"))
	title = Ui.wide(Ui.label(""))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	top.add_child(Ui.flat("›", _turn.bind(1), "Next month"))
	top.add_child(Ui.flat("»", _turn.bind(12), "Next year"))
	days = GridContainer.new()
	days.columns = 7
	days.add_theme_constant_override("h_separation", 2)
	days.add_theme_constant_override("v_separation", 2)
	add_child(days)
	show_date(today())

static func today() -> String:
	return Time.get_date_string_from_system()

static func valid(t: String) -> bool:
	if RegEx.create_from_string("^[0-9]{4}-[0-9]{2}-[0-9]{2}$").search(t) == null:
		return false
	var m := int(t.substr(5, 2))
	var d := int(t.substr(8, 2))
	return int(t.left(4)) >= 1900 and m >= 1 and m <= 12 and d >= 1 and d <= length(int(t.left(4)), m)

static func length(y: int, m: int) -> int:
	if m == 2:
		return 29 if (y % 4 == 0 and y % 100 != 0) or y % 400 == 0 else 28
	return 30 if m in [4, 6, 9, 11] else 31

## Blank days before the 1st, in a week that starts on Monday.
static func blanks(y: int, m: int) -> int:
	return (int(Time.get_datetime_dict_from_datetime_string("%04d-%02d-01" % [y, m], true).weekday) + 6) % 7

## Turns to the date's month and marks it. Anything that isn't a date is ignored.
func show_date(t: String) -> void:
	if valid(t):
		chosen = t
		year = int(t.left(4))
		month = int(t.substr(5, 2))
		_draw_days()

func _turn(by: int) -> void:
	var n := clampi(year * 12 + month - 1 + by, 1900 * 12, 9999 * 12 + 11)
	year = n / 12
	month = n % 12 + 1
	_draw_days()

func _draw_days() -> void:
	title.text = "%s %d" % [MONTHS[month - 1], year]
	Ui.clear(days)
	for d in ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]:
		var l := Ui.label(d, Ui.MUTED, 12)
		l.custom_minimum_size = Vector2(40, 0)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		days.add_child(l)
	var first := blanks(year, month)
	for i in 42: # always six weeks, so the size stays the same
		var d := i - first + 1
		if d < 1 or d > length(year, month):
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(40, 30)
			days.add_child(gap)
			continue
		var date := "%04d-%02d-%02d" % [year, month, d]
		var b := Ui.button(str(d), func(): _pick(date), date == chosen)
		b.custom_minimum_size = Vector2(40, 30)
		if date != chosen:
			b.add_theme_stylebox_override("normal", Ui.box(Color.TRANSPARENT, Ui.GREEN if date == today() else Color.TRANSPARENT, 4, 3))
		for st in ["normal", "hover", "pressed"]:
			var s: StyleBox = b.get_theme_stylebox(st).duplicate()
			for side in 4:
				s.set_content_margin(side, 3)
			b.add_theme_stylebox_override(st, s)
		days.add_child(b)

func _pick(date: String) -> void:
	show_date.call_deferred(date) # the pressed button is one of those redrawn
	picked.emit(date)

## A text box for a date with a button beside it that opens the calendar.
static func field(e: LineEdit) -> HBoxContainer:
	var h := Ui.row()
	h.add_theme_constant_override("separation", 4)
	h.add_child(e)
	var b := Ui.button("", func(): pass)
	b.icon = Ui._svg(18, 18, '<rect x="2" y="3.5" width="14" height="12.5" rx="2" fill="none" stroke="#1f6b52" stroke-width="1.5"/><path d="M2 7.5H16M6 1.5V5M12 1.5V5" stroke="#1f6b52" stroke-width="1.5"/>')
	b.tooltip_text = "Pick a date"
	h.add_child(b)
	var pop := PopupPanel.new()
	pop.add_theme_stylebox_override("panel", Ui.box(Color.WHITE, Ui.LINE, 12, 10, 8))
	h.add_child(pop)
	var cal := Calendar.new()
	pop.add_child(cal)
	cal.picked.connect(func(t):
		e.text = t
		pop.hide())
	b.pressed.connect(func():
		cal.show_date(e.text.strip_edges())
		var at := e.get_screen_position() + Vector2(0, e.size.y * e.get_screen_transform().get_scale().y + 4)
		pop.popup(Rect2i(Vector2i(at), Vector2i.ZERO)))
	return h

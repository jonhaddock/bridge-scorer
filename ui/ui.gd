class_name Ui
## Small helpers for building screens in code.

const GREEN := Color("1f6b52")
const INK := Color("1c2b26")
const MUTED := Color("5c6b65")
const RED := Color("b3261e")
const LINE := Color("d5ddd9")
const SOFT := Color("e6efeb")

static func box(bg: Color, border := Color.TRANSPARENT, pad_x := 12, pad_y := 7, radius := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	if border.a > 0:
		s.border_color = border
		s.set_border_width_all(1)
	return s

static func theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	var focus := box(Color.TRANSPARENT, GREEN)
	focus.draw_center = false
	focus.set_border_width_all(2)
	for type in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type, box(Color.WHITE, LINE))
		t.set_stylebox("hover", type, box(SOFT, LINE))
		t.set_stylebox("pressed", type, box(SOFT, GREEN))
		t.set_stylebox("disabled", type, box(Color("eef1ef"), LINE))
		t.set_stylebox("focus", type, focus)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			t.set_color(c, type, INK)
		t.set_color("font_disabled_color", type, Color("9aa5a0"))
	t.set_color("font_color", "Label", INK)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		t.set_color(c, "CheckBox", INK)
	t.set_stylebox("focus", "CheckBox", focus)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(st, "CheckBox", box(Color.TRANSPARENT, Color.TRANSPARENT, 4, 7))
	for look in [["", "#1f6b52"], ["_disabled", "#9aa5a0"]]:
		t.set_icon("unchecked" + look[0], "CheckBox", _svg(18, 18, '<rect x="2" y="2" width="14" height="14" rx="3" fill="#fff" stroke="%s" stroke-width="1.5"/>' % look[1]))
		t.set_icon("checked" + look[0], "CheckBox", _svg(18, 18, '<rect x="2" y="2" width="14" height="14" rx="3" fill="%s"/><polyline points="5 9 8 12 13 6" fill="none" stroke="#fff" stroke-width="2"/>' % look[1]))
	for c in ["checkbox_checked_color", "checkbox_unchecked_color"]:
		t.set_color(c, "CheckBox", Color.WHITE) # the icons above have their own colours
	t.set_stylebox("normal", "LineEdit", box(Color.WHITE, Color("aebbb5"), 9, 6))
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_stylebox("read_only", "LineEdit", box(Color("eef1ef"), LINE, 9, 6))
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color("87938e"))
	t.set_color("selection_color", "LineEdit", Color("b9d9cd"))
	t.set_color("font_selected_color", "LineEdit", INK)
	t.set_constant("minimum_character_width", "LineEdit", 2)
	t.set_stylebox("normal", "TextEdit", box(Color.WHITE, Color("aebbb5"), 9, 6))
	t.set_stylebox("focus", "TextEdit", focus)
	t.set_color("font_color", "TextEdit", INK)
	t.set_color("caret_color", "TextEdit", INK)
	t.set_color("font_placeholder_color", "TextEdit", Color("87938e"))
	t.set_stylebox("panel", "PanelContainer", box(Color.WHITE, LINE, 16, 14, 8))
	t.set_stylebox("panel", "PopupMenu", box(Color.WHITE, LINE, 8, 8))
	t.set_stylebox("hover", "PopupMenu", box(SOFT))
	t.set_color("font_color", "PopupMenu", INK)
	t.set_color("font_hover_color", "PopupMenu", INK)
	t.set_stylebox("panel", "AcceptDialog", box(Color("f5f6f5"), Color.TRANSPARENT, 16, 14, 0))
	t.set_stylebox("panel", "TooltipPanel", box(INK, Color.TRANSPARENT, 8, 5))
	t.set_color("font_color", "TooltipLabel", Color.WHITE)
	# SpinBox ignores its icon colours, and the built-in arrows are white, so draw green ones.
	for up in [["up", "3 7 8 2 13 7"], ["down", "3 1 8 6 13 1"]]:
		var arrow := _svg(16, 8, '<polyline points="%s" fill="none" stroke="#1f6b52" stroke-width="2"/>' % up[1])
		for st in ["", "_hover", "_pressed", "_disabled"]:
			t.set_icon(up[0] + st, "SpinBox", arrow)
	t.set_constant("separation", "HBoxContainer", 10)
	t.set_constant("separation", "VBoxContainer", 10)
	return t

static func _svg(w: int, h: int, shape: String) -> Texture2D:
	return DPITexture.create_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d">%s</svg>' % [w, h, shape])

static func add(parent: Node, child: Node) -> Node:
	parent.add_child(child)
	return child

static func label(text: String, color := INK, size := 0, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	if size > 0:
		l.add_theme_font_size_override("font_size", size)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

static func cell(text: String, width: int, color := INK, right := false) -> Label:
	var l := label(text, color)
	l.custom_minimum_size.x = width
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if right:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	return l

## Pair number with one player per line, so long names fit.
static func players(n: int, names: String) -> HBoxContainer:
	var h := row()
	h.add_theme_constant_override("separation", 6)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(cell(str(n), 24, GREEN, true))
	var l := cell(names.replace(" & ", "\n"), 80)
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_constant_override("line_spacing", 0)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	return h

static func wide(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c

static func button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if primary:
		b.add_theme_stylebox_override("normal", box(GREEN))
		b.add_theme_stylebox_override("hover", box(GREEN.darkened(0.12)))
		b.add_theme_stylebox_override("pressed", box(GREEN.darkened(0.25)))
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
	return b

static func flat(text: String, action: Callable, tip := "") -> Button:
	var b := button(text, action)
	b.add_theme_stylebox_override("normal", box(Color.TRANSPARENT, Color.TRANSPARENT, 8, 4))
	b.add_theme_stylebox_override("hover", box(SOFT, Color.TRANSPARENT, 8, 4))
	b.add_theme_stylebox_override("disabled", box(Color.TRANSPARENT, Color.TRANSPARENT, 8, 4))
	b.tooltip_text = tip
	return b

static func edit(text := "", hint := "", width := 0) -> LineEdit:
	var e := LineEdit.new()
	e.text = text
	e.set_meta("was", text) # to tell whether anything has been typed
	e.placeholder_text = hint
	e.select_all_on_focus = true
	e.keep_editing_on_text_submit = true
	e.custom_minimum_size.x = width
	return e

static func spin(value: int, lo: int, hi: int) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = lo
	s.max_value = hi
	s.value = value
	s.custom_minimum_size.x = 90
	return s

static func row() -> HBoxContainer:
	return HBoxContainer.new()

## A row that wraps when the window is narrow.
static func flow() -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 10)
	h.add_theme_constant_override("v_separation", 8)
	return h

static func col() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return v

static func field(text: String, control: Control) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	v.add_child(label(text, MUTED, 13))
	v.add_child(control)
	return v

static func scroll(parent: Node, sideways := false) -> VBoxContainer:
	var s := ScrollContainer.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	s.follow_focus = true
	if not sideways:
		s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(s)
	var v := col()
	s.add_child(v)
	return v

static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()

static var _bold: FontVariation

static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.9
	return _bold

## A read-only table-by-round picture of a movement, with grid lines.
static func movement_grid(m: Dictionary, show_boards: bool) -> Control:
	var frame := PanelContainer.new()
	var edge := box(Color.WHITE, Color.TRANSPARENT, 0, 0, 0)
	edge.border_color = Color("9fb0a9")
	edge.border_width_left = 1
	edge.border_width_top = 1
	edge.content_margin_left = 1
	edge.content_margin_top = 1
	frame.add_theme_stylebox_override("panel", edge)
	frame.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var g := GridContainer.new()
	g.columns = m.rounds.size() + 1
	g.add_theme_constant_override("h_separation", 0)
	g.add_theme_constant_override("v_separation", 0)
	frame.add_child(g)
	_grid_cell(g, "", "", true)
	for r in m.rounds.size():
		_grid_cell(g, "Round %d" % (r + 1), "", true)
	for t in m.tables:
		_grid_cell(g, "Table %d" % (t + 1), "", true)
		for r in m.rounds.size():
			var c: Array = m.rounds[r][t]
			if c[2] == 0:
				_grid_cell(g, "-", "", false)
			else:
				_grid_cell(g, "%d v %d" % [c[0], c[1]], Movement.set_label(m, c[2]) if show_boards else "", false)
	return frame

static func _grid_cell(g: GridContainer, main: String, under: String, heading: bool) -> void:
	var p := PanelContainer.new()
	var s := box(SOFT if heading else Color.WHITE, Color.TRANSPARENT, 10, 5, 0)
	s.border_color = Color("9fb0a9")
	s.border_width_right = 1
	s.border_width_bottom = 1
	p.add_theme_stylebox_override("panel", s)
	g.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	p.add_child(v)
	var l := label(main, MUTED if heading else INK, 13 if heading else 15)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if not heading:
		l.add_theme_font_override("font", bold())
	v.add_child(l)
	if under != "":
		var u := label(under, MUTED, 13)
		u.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(u)

## Lets a control be dragged and/or dropped on. what is the dragged data ({} for not draggable),
## to is where a drop on it lands ({} for nowhere).
static func drag(c: Control, what: Dictionary, text: String, to: Dictionary, can: Callable, done: Callable) -> void:
	c.set_drag_forwarding(
		func(_at):
			if what.is_empty():
				return null
			var tag := PanelContainer.new()
			tag.add_theme_stylebox_override("panel", box(GREEN, Color.TRANSPARENT, 10, 5))
			tag.add_child(label(text, Color.WHITE))
			c.set_drag_preview(tag)
			return what,
		func(_at, d): return d is Dictionary and not to.is_empty() and can.call(d, to),
		func(_at, d): done.call_deferred(d, to))

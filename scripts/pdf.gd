class_name Pdf
## Turns the pages made by Exporter into PDF files, without needing a browser.
## Understands only the HTML that Exporter writes: headings, paragraphs, tables,
## "g" (two boards across), "b" (keep together), "key" (pair list) and "new" (new page).

const PAGE := Vector2(595.28, 841.89) # A4, in points
const MARGIN := 40.0
const BOTTOM := PAGE.y - 46.0
const WIDTH := PAGE.x - 2 * MARGIN
const PAD := 5.0 # each side of a table cell
const GAP := 22.0 # between two boards
const INK := "0.11 0.17 0.15"
const MUTED := "0.33 0.39 0.36"
const GREEN := "0.12 0.42 0.32"
const RULE := "0.87 0.89 0.88"
## Text size, line height, space above, space below
const STYLE := {"h1": [18.0, 23.0, 0.0, 2.0], "h2": [13.0, 17.0, 16.0, 5.0], "h3": [10.5, 14.0, 12.0, 3.0],
	"p": [9.0, 12.5, 1.0, 2.0], "td": [9.0, 11.5, 3.0, 3.0], "th": [8.0, 10.5, 3.0, 3.0], "small": [8.5, 12.0, 0.0, 0.0]}

var fonts := [] # regular and bold
var pages := [] # drawing commands for each page
var y := MARGIN

static func from_html(html: String) -> PackedByteArray:
	var pdf := Pdf.new()
	for f in ["Regular", "Bold"]:
		pdf.fonts.append(Face.new(load("res://fonts/OpenSans-%s.ttf" % f).data, "OpenSans-" + f))
	pdf._new_page()
	var doc := _parse(html)
	pdf._flow(doc.children, MARGIN, WIDTH)
	return pdf._file(doc.title)

# ---------- Reading the page ----------

## A tree of {tag, cls, children, runs}. Runs are the pieces of text: [text, tag they are in].
static func _parse(html: String) -> Dictionary:
	var top := {"tag": "body", "cls": "", "children": [], "runs": [], "title": ""}
	var stack := [top]
	var inline := "" # b or small
	var skip := "" # title or style
	var x := XMLParser.new()
	x.open_buffer(html.to_utf8_buffer())
	while x.read() == OK:
		match x.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := x.get_node_name()
				if tag in ["title", "style"]:
					skip = tag
				elif tag in ["b", "small"]:
					inline = tag
				elif not tag in ["html", "meta", "body"]:
					var n := {"tag": tag, "cls": x.get_named_attribute_value_safe("class"), "children": [], "runs": []}
					stack[-1].children.append(n)
					stack.append(n)
			XMLParser.NODE_ELEMENT_END:
				var tag := x.get_node_name()
				if tag == skip:
					skip = ""
				elif tag == inline:
					inline = ""
				elif stack.size() > 1 and stack[-1].tag == tag:
					stack.pop_back()
			XMLParser.NODE_TEXT:
				var t := x.get_node_data().xml_unescape()
				if skip == "title":
					top.title += t
				elif skip == "" and t != "":
					stack[-1].runs.append([t, inline])
	return top

# ---------- Layout ----------

func _new_page() -> void:
	pages.append(PackedStringArray())
	y = MARGIN

func _flow(nodes: Array, x: float, w: float) -> void:
	for i in nodes.size():
		var n: Dictionary = nodes[i]
		if n.cls == "new":
			_new_page()
		elif n.tag in ["h2", "h3"]:
			# Never leave a heading at the foot of a page.
			var follow := 60.0 if i + 1 < nodes.size() else 0.0
			if i + 1 < nodes.size() and nodes[i + 1].cls == "g":
				follow = _row_height(nodes[i + 1].children.slice(0, 2), (w - GAP) / 2)
			if y + _height(n, w) + follow > BOTTOM:
				_new_page()
		if n.cls == "g":
			_two_across(n.children, x, w)
		elif n.cls == "key":
			_key(n.children, x, w)
		elif n.cls == "b":
			if y > MARGIN and y + _height(n, w) > BOTTOM:
				_new_page()
			_flow(n.children, x, w)
		elif n.tag == "table":
			_table(n, x, w)
		else:
			if y + _height(n, w) > BOTTOM:
				_new_page()
			_paragraph(n, x, w)

func _two_across(items: Array, x: float, w: float) -> void:
	var half := (w - GAP) / 2
	for i in range(0, items.size(), 2):
		var pair := items.slice(i, i + 2)
		var tall := _row_height(pair, half)
		if y > MARGIN and y + tall > BOTTOM:
			_new_page()
		if y + tall > BOTTOM: # taller than a page, so one at a time
			for it in pair:
				_flow(it.children, x, w)
			continue
		var top := y
		for k in pair.size():
			y = top
			_flow(pair[k].children, x + k * (half + GAP), half)
		y = top + tall

func _row_height(items: Array, w: float) -> float:
	var tall := 0.0
	for it in items:
		tall = maxf(tall, _height(it, w))
	return tall

## The list of pairs, read down the first column and then the second.
func _key(items: Array, x: float, w: float) -> void:
	var half := (w - GAP) / 2
	var st: Array = STYLE.td
	var i := 0
	while i < items.size():
		if y + st[1] > BOTTOM:
			_new_page()
		var room := maxi(1, floori((BOTTOM - y) / (st[1] + 1)))
		var rows := mini(room, ceili((items.size() - i) / 2.0))
		var top := y
		for k in mini(rows * 2, items.size() - i):
			var it: Dictionary = items[i + k]
			var at := Vector2(x + (half + GAP) * (k / rows), top + (k % rows) * (st[1] + 1))
			_text(it.runs[0][0], at.x, at.y, st, true, INK)
			_text(_fit(it.runs[1][0].strip_edges(), half - 22, st[0], false), at.x + 22, at.y, st, false, INK)
		y = top + rows * (st[1] + 1)
		i += rows * 2

func _height(n: Dictionary, w: float) -> float:
	if n.tag == "div":
		var sum := 0.0
		for c in n.children:
			sum += _height(c, w)
		return sum
	if n.tag == "table":
		var cols := _columns(n, w)
		var sum := 0.0
		for r in n.children:
			sum += _cells(r, cols).height
		return sum
	var st: Array = STYLE[n.tag]
	return st[2] + st[1] * _lines(_plain(n), w, st[0], _is_bold(n)).size() + st[3]

func _plain(n: Dictionary) -> String:
	var s := ""
	for r in n.runs:
		s += r[0]
	return s

func _is_bold(n: Dictionary) -> bool:
	return n.tag != "p" or n.runs.any(func(r): return r[1] == "b")

func _paragraph(n: Dictionary, x: float, w: float) -> void:
	var st: Array = STYLE[n.tag]
	y += st[2] if y > MARGIN else 0.0
	var bold := _is_bold(n)
	var lines := _lines(_plain(n), w, st[0], bold)
	if lines.size() == 1 and n.runs.size() > 1: # a heading with smaller text after it
		var at := x
		for r in n.runs:
			var small: bool = r[1] == "small"
			var size: float = STYLE.small[0] if small else st[0]
			_text(r[0], at, y, [size, st[1]], bold and not small, MUTED if small else INK)
			at += fonts[1 if bold and not small else 0].width(r[0], size)
		y += st[1]
	else:
		for l in lines:
			_text(l, x, y, st, bold, MUTED if n.tag == "p" and not bold else INK)
			y += st[1]
	y += st[3]

func _table(n: Dictionary, x: float, w: float) -> void:
	var cols := _columns(n, w)
	var head = null
	for r in n.children:
		var c := _cells(r, cols)
		if y + c.height > BOTTOM:
			_new_page()
			if head != null:
				_row(head, cols, x)
		_row(c, cols, x)
		if c.head:
			head = c

func _row(c: Dictionary, cols: Array, x: float) -> void:
	var st: Array = STYLE.th if c.head else STYLE.td
	var at := x
	for i in cols.size():
		if i < c.cells.size():
			for k in c.cells[i].size():
				var s: String = c.cells[i][k]
				var left := at + PAD
				if c.right[i]:
					left = at + cols[i] - PAD - fonts[1 if c.head else 0].width(s, st[0])
				_text(s, left, y + st[2] + k * st[1], st, c.head, MUTED if c.head else INK)
		at += cols[i]
	y += c.height
	_line(x, at, y, 1.2 if c.head else 0.5, GREEN if c.head else RULE)

func _cells(row: Dictionary, cols: Array) -> Dictionary:
	var head: bool = row.children[0].tag == "th"
	var st: Array = STYLE.th if head else STYLE.td
	var out := {"head": head, "cells": [], "right": [], "height": 0.0}
	var most := 1
	for i in row.children.size():
		var lines := _lines(_plain(row.children[i]), cols[i] - 2 * PAD, st[0], head)
		most = maxi(most, lines.size())
		out.cells.append(lines)
		out.right.append(row.children[i].cls == "n")
	out.height = st[2] + most * st[1] + st[3]
	return out

## Column widths. Spare room is shared out; if there is too little, the widest columns wrap.
func _columns(table: Dictionary, w: float) -> Array:
	if table.get("cols_for") == w:
		return table.cols
	var want := []
	for r in table.children:
		for i in r.children.size():
			if i >= want.size():
				want.append(0.0)
			var head: bool = r.children[i].tag == "th"
			want[i] = maxf(want[i], fonts[1 if head else 0].width(_plain(r.children[i]), STYLE[r.children[i].tag][0]) + 2 * PAD + 0.1)
	var total := 0.0
	for v in want:
		total += v
	if total <= w:
		for i in want.size():
			want[i] *= w / total
	else:
		var low := 0.0
		var high := w
		for step in 40: # find the widest limit that makes the table fit
			var mid := (low + high) / 2
			var sum := 0.0
			for v in want:
				sum += minf(v, mid)
			if sum > w:
				high = mid
			else:
				low = mid
		for i in want.size():
			want[i] = minf(want[i], low)
	table.cols = want
	table.cols_for = w
	return want

func _lines(s: String, w: float, size: float, bold: bool) -> Array:
	var f: Face = fonts[1 if bold else 0]
	if f.width(s, size) <= w:
		return [s]
	var out := []
	var line := ""
	for word in s.split(" ", false):
		if line != "" and f.width(line + " " + word, size) > w:
			out.append(line)
			line = ""
		line = word if line == "" else line + " " + word
		while line.length() > 1 and f.width(line, size) > w: # one very long word
			var n := line.length() - 1
			while n > 1 and f.width(line.left(n), size) > w:
				n -= 1
			out.append(line.left(n))
			line = line.substr(n)
	if line != "" or out.is_empty():
		out.append(line)
	return out

func _fit(s: String, w: float, size: float, bold: bool) -> String:
	var f: Face = fonts[1 if bold else 0]
	if f.width(s, size) <= w:
		return s
	while s != "" and f.width(s + "…", size) > w:
		s = s.left(-1)
	return s + "…"

# ---------- Drawing ----------

func _text(s: String, x: float, top: float, st: Array, bold: bool, colour: String) -> void:
	if s == "":
		return
	var base: float = PAGE.y - top - st[1] / 2 - st[0] * 0.36
	pages[-1].append("BT /F%d %.2f Tf %s rg 1 0 0 1 %.2f %.2f Tm <%s> Tj ET" % [1 if bold else 0, st[0], colour, x, base, fonts[1 if bold else 0].hex(s)])

func _line(from: float, to: float, at: float, thick: float, colour: String) -> void:
	pages[-1].append("%s RG %.2f w %.2f %.2f m %.2f %.2f l S" % [colour, thick, from, PAGE.y - at, to, PAGE.y - at])

# ---------- Writing the file ----------

func _file(title: String) -> PackedByteArray:
	var count := pages.size()
	if count > 1:
		for i in count:
			var s := "%s, page %d of %d" % [title, i + 1, count]
			var line := pages[i] as PackedStringArray
			pages.append(PackedStringArray()) # draw on a spare page, then move it
			_text(s, PAGE.x - MARGIN - fonts[0].width(s, 7.5), PAGE.y - 34, [7.5, 10.0], false, MUTED)
			line.append_array(pages.pop_back())
			pages[i] = line
	# 1 catalog, 2 page list, 3 information, 4 to 13 fonts, then two for each page
	var kids := PackedStringArray()
	for i in count:
		kids.append("%d 0 R" % (14 + i * 2))
	var objs := [_ascii("<</Type/Catalog/Pages 2 0 R>>"), _ascii("<</Type/Pages/Count %d/Kids[%s]>>" % [count, " ".join(kids)]),
		_ascii("<</Title<FEFF%s>/Producer(Bridge Scorer)>>" % Face.utf16(title))]
	for i in 2:
		objs.append_array(fonts[i].objects(4 + i * 5))
	for i in count:
		objs.append(_ascii("<</Type/Page/Parent 2 0 R/MediaBox[0 0 %.2f %.2f]/Resources<</Font<</F0 4 0 R/F1 9 0 R>>>>/Contents %d 0 R>>" % [PAGE.x, PAGE.y, 15 + i * 2]))
		objs.append(_stream("\n".join(pages[i]).to_ascii_buffer()))
	var out := _ascii("%PDF-1.5\n%")
	out.append_array([0xE2, 0xE3, 0xCF, 0xD3, 10])
	var index := "xref\n0 %d\n0000000000 65535 f \n" % (objs.size() + 1)
	for i in objs.size():
		index += "%010d 00000 n \n" % out.size()
		out.append_array(_ascii("%d 0 obj\n" % (i + 1)))
		out.append_array(objs[i])
		out.append_array(_ascii("\nendobj\n"))
	var start := out.size()
	out.append_array(_ascii(index + "trailer\n<</Size %d/Root 1 0 R/Info 3 0 R>>\nstartxref\n%d\n%%%%EOF\n" % [objs.size() + 1, start]))
	return out

static func _ascii(s: String) -> PackedByteArray:
	return s.to_ascii_buffer()

static func _stream(bytes: PackedByteArray, extra := "") -> PackedByteArray:
	var small := bytes.compress(FileAccess.COMPRESSION_DEFLATE)
	var out := _ascii("<</Length %d/Filter/FlateDecode%s>>stream\n" % [small.size(), extra])
	out.append_array(small)
	out.append_array(_ascii("\nendstream"))
	return out

## One TrueType font: which glyph each letter uses, how wide it is, and how to put it in the file.
class Face:
	var bytes: PackedByteArray
	var name: String
	var tables := {}
	var units := 1000
	var wide_count := 0
	var segments := 0
	var map := 0 # where the letter table starts
	var glyphs := {} # letter -> glyph
	var widths := {} # glyph -> width in thousandths
	var used := {} # glyph -> letter

	func _init(data: PackedByteArray, font_name: String) -> void:
		bytes = data
		name = font_name
		for i in u16(4):
			var at := 12 + i * 16
			tables[bytes.slice(at, at + 4).get_string_from_ascii()] = u32(at + 8)
		units = u16(tables.head + 18)
		wide_count = u16(tables.hhea + 34)
		for i in u16(tables.cmap + 2):
			var at: int = tables.cmap + u32(tables.cmap + 8 + i * 8)
			if u16(at) == 4:
				map = at
				segments = u16(at + 6) / 2

	func u16(at: int) -> int:
		return bytes[at] << 8 | bytes[at + 1]

	func s16(at: int) -> int:
		var v := u16(at)
		return v - 65536 if v > 32767 else v

	func u32(at: int) -> int:
		return u16(at) << 16 | u16(at + 2)

	func glyph(ch: int) -> int:
		if glyphs.has(ch):
			return glyphs[ch]
		var g := 0
		for i in segments if ch < 0x10000 else 0:
			if ch <= u16(map + 14 + i * 2):
				var from := map + 16 + segments * 2 + i * 2
				if ch >= u16(from):
					var shift := u16(from + segments * 2)
					var slot := from + segments * 4
					if u16(slot) == 0:
						g = (ch + shift) & 0xFFFF
					else:
						g = u16(slot + u16(slot) + (ch - u16(from)) * 2)
						g = (g + shift) & 0xFFFF if g != 0 else 0
				break
		glyphs[ch] = g
		widths[g] = u16(tables.hmtx + mini(g, wide_count - 1) * 4) * 1000.0 / units
		return g

	func width(s: String, size: float) -> float:
		var sum := 0.0
		for i in s.length():
			sum += widths[glyph(s.unicode_at(i))]
		return sum * size / 1000

	func hex(s: String) -> String:
		var out := ""
		for i in s.length():
			var g := glyph(s.unicode_at(i))
			if not used.has(g):
				used[g] = s[i]
			out += "%04X" % g
		return out

	static func utf16(s: String) -> String:
		var b := s.to_utf16_buffer()
		var out := ""
		for i in range(0, b.size(), 2):
			out += "%02X%02X" % [b[i + 1], b[i]]
		return out

	## Five objects, the first being number n.
	func objects(n: int) -> Array:
		var w := ""
		var letters := PackedStringArray()
		for g in used:
			w += "%d[%.1f]" % [g, widths[g]]
			letters.append("<%04X><%s>" % [g, utf16(used[g])])
		var cmap := "/CIDInit/ProcSet findresource begin 12 dict begin begincmap/CMapName/Letters def/CMapType 2 def\n1 begincodespacerange<0000><FFFF>endcodespacerange\n"
		for i in range(0, letters.size(), 100):
			var part := letters.slice(i, i + 100)
			cmap += "%d beginbfchar\n%s\nendbfchar\n" % [part.size(), "\n".join(part)]
		cmap += "endcmap CMapName currentdict/CMap defineresource pop end end"
		var k := 1000.0 / units
		var box := []
		for i in 4:
			box.append("%d" % (s16(tables.head + 36 + i * 2) * k))
		return [Pdf._ascii("<</Type/Font/Subtype/Type0/BaseFont/%s/Encoding/Identity-H/DescendantFonts[%d 0 R]/ToUnicode %d 0 R>>" % [name, n + 1, n + 4]),
			Pdf._ascii("<</Type/Font/Subtype/CIDFontType2/BaseFont/%s/CIDSystemInfo<</Registry(Adobe)/Ordering(Identity)/Supplement 0>>/FontDescriptor %d 0 R/CIDToGIDMap/Identity/W[%s]>>" % [name, n + 2, w]),
			Pdf._ascii("<</Type/FontDescriptor/FontName/%s/Flags 32/FontBBox[%s]/ItalicAngle 0/Ascent %d/Descent %d/CapHeight 714/StemV %d/FontFile2 %d 0 R>>" % [name,
				" ".join(box), s16(tables.hhea + 4) * k, s16(tables.hhea + 6) * k, 140 if name.ends_with("Bold") else 80, n + 3]),
			Pdf._stream(bytes, "/Length1 %d" % bytes.size()), Pdf._stream(cmap.to_ascii_buffer())]

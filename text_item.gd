class_name TextItem
extends Stroke

## Lettering: text set on the page. Its geometry is its two corner samples,
## top-left and bottom-right, so moving, scaling, flipping and every other
## edit that maps a stroke's points work on it unchanged; the font size
## follows the box's height (its width, set vertically).

const LINE := 1.25  # line height, in font sizes

var text := ""
var font_id := ""  # see Fonts
var outline := 0.0  # CSP's text edge: px round each letter, 0 none
var outline_color := Color.WHITE
var vertical := false  # set top to bottom, each line a column, the first on the right (as manga balloons)
var line_gap := LINE  # line to line (column to column, set vertically), in font sizes: CSP's line spacing
var letter_gap := 0.0  # added between letters, in font sizes: CSP's letter spacing
var align := "left"  # lines against each other: "left", "center", "right" or "justify" (set vertically: top, middle, bottom)
## CSP's wrap text at frame: lines broken at spaces to fit this many font sizes across (0: only
## where the text breaks them). Kept in font sizes, so the box scales without rewrapping.
var wrap := 0.0
## CSP's tate-chu-yoko: set vertically, a run of 2 up to this many half-width letters or digits
## stands across in one character's room (0: none).
var across := 0
## CSP's circular text: the lines bent round a circle, the first line spanning this many
## degrees (positive bulges up, as a smile turned over; negative down). 0: straight.
var arc := 0.0
var squeeze := 1.0  # CSP's horizontal scale: letters this much their width (set across only)
var background := Color(0, 0, 0, 0)  # CSP's text background: filled behind the box, clear for none
## CSP's styles inside a text: runs [first, past last, {"color", "bold", "scale", "italic",
## "underline", "strike", "kern" (font sizes after each letter)}] over `text` as written (ruby
## marks counted), later runs over earlier ones; none, the whole text in its own style.
var spans: Array = []
var turn := 0.0  # radians round the box's centre: CSP's object tool turns text
var box_h := 0.0  # CSP's text frame taller than its lines (a dragged box): its height in font sizes, 0 fitted
var valign := "top"  # where the lines sit in that taller frame: "top", "middle" or "bottom"


## Text whose first line's top-left corner is at `at`, `size` px high.
static func make(words: String, at: Vector2, size: float, ink: Color, face := "", edge := 0.0, edge_color := Color.WHITE, upright := false, spacing := {}) -> TextItem:
	var t := TextItem.new()
	t.line_gap = spacing.get("line_gap", LINE)
	t.letter_gap = spacing.get("letter_gap", 0.0)
	t.align = spacing.get("align", "left")
	t.wrap = spacing.get("wrap", 0.0)
	t.squeeze = spacing.get("squeeze", 1.0)
	t.arc = spacing.get("arc", 0.0)
	t.across = spacing.get("across", 0)
	t.background = spacing.get("background", Color(0, 0, 0, 0))
	t.spans = (spacing.get("spans", []) as Array).duplicate(true)
	t.box_h = float(spacing.get("box_h", 0.0))
	t.valign = spacing.get("valign", "top")
	t.text = words
	t.color = ink
	t.font_id = face
	t.outline = edge
	t.outline_color = edge_color
	t.vertical = upright
	t.add_sample(at, 1.0)
	t.add_sample(at + t.measure(size), 1.0)
	return t


## The same lettering saying `words`: its style, size and top-left corner
## kept (CSP's story editor rewrites the words and leaves the rest).
func reworded(words: String) -> TextItem:
	var at := Vector2(minf(points[0].x, points[1].x), minf(points[0].y, points[1].y))
	var t := TextItem.make(words, at, font_size(), color, font_id, outline, outline_color, vertical,
			{"line_gap": line_gap, "letter_gap": letter_gap, "align": align, "wrap": wrap, "squeeze": squeeze, "arc": arc, "across": across, "background": background, "box_h": box_h, "valign": valign, "spans": spans.filter(func(sp: Array) -> bool: return int(sp[0]) < words.length())})
	return t.turned_to(turn) if turn != 0.0 else t


func font_size() -> float:
	var lines := maxi(1, _set_text().split("\n").size())
	if vertical:
		return absf(points[1].x - points[0].x) / (line_gap * lines)
	return absf(points[1].y - points[0].y) / maxf(line_gap * lines, box_h)


## Ruby (furigana), written in the text as Aozora Bunko marks it,
## ｜base《reading》, or {base|reading}: the line as it is set (the marks
## out) and its readings, each [first character, characters, reading].
static func parse_ruby(line: String) -> Array:
	var plain := ""
	var rubies := []
	var map := PackedInt32Array()  # each set character's place in the line as written
	var i := 0
	while i < line.length():
		var ch := line[i]
		if ch == "{":
			var bar := line.find("|", i)
			var close := line.find("}", i)
			if bar > i and close > bar:
				var base := line.substr(i + 1, bar - i - 1)
				rubies.append([plain.length(), base.length(), line.substr(bar + 1, close - bar - 1)])
				plain += base
				for k in base.length():
					map.append(i + 1 + k)
				i = close + 1
				continue
		if ch == "｜":
			var open := line.find("《", i)
			var shut := line.find("》", open)
			if open > i and shut > open:
				var base := line.substr(i + 1, open - i - 1)
				rubies.append([plain.length(), base.length(), line.substr(open + 1, shut - open - 1)])
				plain += base
				for k in base.length():
					map.append(i + 1 + k)
				i = shut + 1
				continue
		plain += ch
		map.append(i)
		i += 1
	return [plain, rubies, map]


## The style at a place in the text as written: the text's own, with every
## run over that place laid on in order.
func style_at(raw: int) -> Dictionary:
	var st := {"color": color, "bold": false, "scale": 1.0, "italic": false, "underline": false, "strike": false, "kern": 0.0}
	for sp: Array in spans:
		if raw >= int(sp[0]) and raw < int(sp[1]):
			st.merge(sp[2], true)
	return st


## Each line as set: [its characters, where each sits in the text as
## written, its rubies].
func _lines_info() -> Array:
	var out := []
	var base := 0
	for l in _set_text().split("\n"):
		var got := parse_ruby(l)
		var map := PackedInt32Array()
		for m in got[2]:
			map.append(base + m)
		out.append([got[0], map, got[1]])
		base += l.length() + 1
	return out


## A line's width with its characters in their own sizes.
func _styled_width(font: Font, line: String, map: PackedInt32Array, size: float) -> float:
	var w := 0.0
	for j in line.length():
		var st := style_at(map[j])
		w += font.get_string_size(line[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(size * float(st["scale"]))).x + (letter_gap + float(st["kern"])) * size
	return maxf(w - letter_gap * size, 0.0)


func add_sample(p: Vector2, pressure: float, azimuth := 0.0) -> void:
	super.add_sample(p, pressure, azimuth)
	_ruby_room()


func _take_samples(pts: PackedVector2Array, prs: PackedFloat32Array) -> void:
	super._take_samples(pts, prs)
	_ruby_room()
	_turn_room()


## The same text turned to `angle`, its bounds round the turned box.
func turned_to(angle: float) -> TextItem:
	var t := with_samples(points, pressures) as TextItem
	t.turn = angle
	t._take_samples(points, pressures)
	return t


func _turn_room() -> void:
	if absf(turn) < 0.0001 or points.size() < 2:
		return
	var c := bounds.get_center()
	var box := Rect2(c, Vector2.ZERO)
	for corner in [bounds.position, bounds.end, Vector2(bounds.position.x, bounds.end.y), Vector2(bounds.end.x, bounds.position.y)]:
		box = box.expand(c + (corner - c).rotated(turn))
	bounds = box


## Turned, the box turns round its centre and keeps its shape; anything else maps its corners.
func transformed(xform: Transform2D) -> Stroke:
	var angle := xform.get_rotation()
	if xform.determinant() < 0.0:  # a flip: the box as it lands, the letters mirrored to match
		var flipped := super.transformed(xform) as TextItem
		flipped.mirror = mirror * (Vector2(-1, 1) if xform.x.x < 0.0 else Vector2(1, -1))
		return flipped
	if absf(angle) < 0.0001 and wrap > 0.0 and not vertical and is_equal_approx(xform.y.y, 1.0) and not is_equal_approx(xform.x.x, 1.0) \
			and is_zero_approx(xform.x.y) and is_zero_approx(xform.y.x):
		return _rewrapped(xform)
	if absf(angle) < 0.0001:
		return super.transformed(xform)
	var k := sqrt(absf(xform.determinant()))
	var c := (points[0] + points[1]) * 0.5
	var half := (points[1] - points[0]) * 0.5 * k
	var to := xform * c
	var t := with_samples(PackedVector2Array([to - half, to + half]), pressures) as TextItem
	t.turn = wrapf(turn + angle, -PI, PI)
	t._take_samples(t.points, t.pressures)
	return t


## CSP: a wrapped text's box made wider or narrower by a side handle wraps again at the new
## width, the letters their size, the box as tall as the lines then need.
func _rewrapped(xform: Transform2D) -> TextItem:
	var size := font_size()
	var a := xform * points[0]
	var b := xform * points[1]
	var width := maxf(absf(b.x - a.x), size)
	var t := with_samples(points, pressures) as TextItem
	t.wrap = width / size
	var top_left := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	t = t.with_samples(PackedVector2Array([top_left, top_left + Vector2(width, t.measure(size).y)]), pressures) as TextItem
	return t


## Readings stand outside the box (over the first line, right of the first
## column): the bounds take them in, so they are repainted and selected
## with it.
func _ruby_room() -> void:
	if points.size() >= 2 and absf(arc) > 0.5:  # bent, the letters leave the box: as far as the bend goes
		var w := absf(points[1].x - points[0].x)
		var r := w / deg_to_rad(absf(arc))
		var sag := r * (1.0 - cos(minf(deg_to_rad(absf(arc)) * 0.5, PI)))
		bounds = bounds.grow(sag + font_size() * 0.5)
	if points.size() >= 2 and background.a > 0.0:  # the background's margin, drawn past the box
		bounds = bounds.grow(font_size() * 0.15 + 1.0)
	if points.size() < 2 or not (text.contains("《") or text.contains("{")):
		return
	var size := font_size()
	if vertical:
		bounds = bounds.grow_side(SIDE_RIGHT, size * 0.85)
	else:
		bounds = bounds.grow_side(SIDE_TOP, size * 0.6)


var _wrapped_of := ""  # the text, wrap and font last wrapped, and what came of it
var _wrapped := ""
var _soft := {}  # the lines (by number) that end where wrapping broke them, not the text


## The text with its wrapping in: spaces where a line is broken made line breaks (so every
## character keeps its place for styles and rubies); unchanged when it does not wrap.
func _set_text() -> String:
	if wrap <= 0.0 or vertical:
		return text
	var key := "%s|%s|%s|%s|%s" % [text, wrap, font_id, letter_gap, _squeeze()]
	if key == _wrapped_of:
		return _wrapped
	var font := Fonts.font(font_id)
	var em := 100.0  # measured at 100 px, against the wrap in font sizes
	var chars := text.split("")
	var line_start := 0
	var last_space := -1
	_soft = {}
	var line_no := 0
	for i in chars.size():
		if chars[i] == "\n":
			line_start = i + 1
			last_space = -1
			line_no += 1
			continue
		if chars[i] == " ":
			last_space = i
		var line: String = parse_ruby("".join(chars.slice(line_start, i + 1)))[0]
		if _line_width(font, line, em) * _squeeze() > wrap * em and last_space > line_start:
			chars[last_space] = "\n"
			_soft[line_no] = true
			line_no += 1
			line_start = last_space + 1
			last_space = -1
	_wrapped = "".join(chars)
	_wrapped_of = key
	return _wrapped


## How far the lines sit down a frame taller than they are, as `valign` says.
func box_drop(size: float) -> float:
	if vertical or box_h <= 0.0:
		return 0.0
	var free := box_h * size - size * line_gap * _set_text().split("\n").size()
	return maxf(free, 0.0) * {"middle": 0.5, "bottom": 1.0}.get(valign, 0.0)


func _squeeze() -> float:
	return 1.0 if vertical else clampf(squeeze, 0.1, 10.0)


## Justified, a wrapped line's free room shared among its spaces (a paragraph's last line,
## and lines the text broke itself, stay as aligned left).
func _justify_gap(line: String, line_no: int, free: float) -> float:
	if align != "justify" or not _soft.has(line_no) or free <= 0.0:
		return 0.0
	var spaces := line.count(" ")
	return free / spaces if spaces > 0 else 0.0


## The lines as they are set: ruby marks out.
func _plain_lines() -> PackedStringArray:
	var out := PackedStringArray()
	for l in _set_text().split("\n"):
		out.append(parse_ruby(l)[0])
	return out


func measure(size: float) -> Vector2:
	var font := Fonts.font(font_id)
	var widest := 0.0
	var lines := _plain_lines()
	if vertical:  # a column a line, a font size a character
		var longest := 0
		for l in lines:
			longest = maxi(longest, _cells(l).size())
		return Vector2(size * line_gap * lines.size(), size * (1.0 + letter_gap) * maxi(longest, 1))
	if not spans.is_empty():
		for info: Array in _lines_info():
			widest = maxf(widest, _styled_width(font, info[0], info[1], size))
		return Vector2(maxf(widest * _squeeze(), wrap * size), maxf(size * line_gap * lines.size(), box_h * size))
	for l in lines:
		widest = maxf(widest, _line_width(font, l, size))
	return Vector2(maxf(widest * _squeeze(), wrap * size), maxf(size * line_gap * lines.size(), box_h * size))


## A line across, letter gaps and all.
func _line_width(font: Font, line: String, size: float) -> float:
	var w := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x
	return w + letter_gap * size * maxi(line.length() - 1, 0)


## How far along the free room a line sits, as it is aligned (justified lines start left).
func _align_k() -> float:
	return {"center": 0.5, "right": 1.0}.get(align, 0.0)


func drawn_whole() -> bool:
	return true


func blank() -> Stroke:
	var t := TextItem.new()
	t.text = text
	t.color = color
	t.opacity = opacity
	t.font_id = font_id
	t.outline = outline
	t.outline_color = outline_color
	t.vertical = vertical
	t.line_gap = line_gap
	t.letter_gap = letter_gap
	t.align = align
	t.wrap = wrap
	t.squeeze = squeeze
	t.arc = arc
	t.across = across
	t.background = background
	t.spans = spans.duplicate(true)
	t.box_h = box_h
	t.valign = valign
	t.turn = turn
	t.mirror = mirror
	return t


## Drawn by InkPainter: line by line, from the box's top-left corner.
var _base := Transform2D.IDENTITY  # the text's own turn while it is drawn: italics lean within it
var mirror := Vector2.ONE  # CSP 4.0: flipped by its handles, the letters mirrored (-1 across, -1 up and down)


func draw_on(canvas: CanvasItem) -> void:
	_base = Transform2D.IDENTITY
	if absf(turn) > 0.0001:
		var c := (points[0] + points[1]) * 0.5
		_base = Transform2D(turn, c) * Transform2D(0.0, -c)
	if background.a > 0.0:
		canvas.draw_set_transform_matrix(_base)
		var box := Rect2(points[0], Vector2.ZERO).expand(points[1])
		canvas.draw_rect(box.grow(font_size() * 0.15), Color(background, background.a * opacity))
	if mirror != Vector2.ONE:
		var mc := (points[0] + points[1]) * 0.5
		_base = _base * Transform2D(0.0, mirror, 0.0, mc - mc * mirror)
	if _squeeze() != 1.0:  # narrowed or widened from the box's left edge
		var left := minf(points[0].x, points[1].x)
		_base = _base * Transform2D(Vector2(_squeeze(), 0), Vector2(0, 1), Vector2(left * (1.0 - _squeeze()), 0))
	canvas.draw_set_transform_matrix(_base)
	_draw_set(canvas)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_set(canvas: CanvasItem) -> void:
	var font := Fonts.font(font_id)
	var size := font_size()
	var at := Vector2(minf(points[0].x, points[1].x), minf(points[0].y, points[1].y))
	var marked := _set_text().split("\n")
	var lines := PackedStringArray()
	var rubies := []
	for l in marked:
		var got := parse_ruby(l)
		lines.append(got[0])
		rubies.append(got[1])
	if vertical:
		_draw_vertical(canvas, font, size, lines, rubies)
		return
	at.y += box_drop(size)
	if absf(arc) > 0.5:
		_draw_arc(canvas, font, size, at, lines)
		return
	if not spans.is_empty():
		_draw_styled(canvas, font, size, at, rubies)
		return
	var widest := 0.0
	for l in lines:
		widest = maxf(widest, _line_width(font, l, size))
	if wrap > 0.0:
		widest = maxf(widest, wrap * size / _squeeze())
	for k in lines.size():
		var baseline := at + Vector2((widest - _line_width(font, lines[k], size)) * _align_k(), size * line_gap * k + size * 0.95)
		var stretch := _justify_gap(lines[k], k, widest - _line_width(font, lines[k], size))
		if stretch > 0.0:  # word by word, the room shared among the spaces
			for word in lines[k].split(" "):
				_draw_run(canvas, font, baseline, word, size)
				baseline.x += _line_width(font, word + " ", size) + letter_gap * size + stretch
			continue
		for rb: Array in rubies[k]:  # each reading centred over its characters, half the size, in the gap above
			var x0: float = baseline.x + _line_width(font, lines[k].substr(0, rb[0]), size) + (letter_gap * size if rb[0] > 0 else 0.0)
			var x1: float = baseline.x + _line_width(font, lines[k].substr(0, rb[0] + rb[1]), size)
			var small := size * 0.5
			var rw := font.get_string_size(rb[2], HORIZONTAL_ALIGNMENT_LEFT, -1, int(small)).x
			_draw_run(canvas, font, Vector2((x0 + x1 - rw) * 0.5, baseline.y - size * 0.92), rb[2], small)
		if letter_gap == 0.0:
			_draw_run(canvas, font, baseline, lines[k], size)
			continue
		for ch in lines[k]:  # letter by letter, the gap after each
			_draw_run(canvas, font, baseline, ch, size)
			baseline.x += font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x + letter_gap * size


func _draw_run(canvas: CanvasItem, font: Font, baseline: Vector2, run: String, size: float) -> void:
	if outline > 0.0:  # the edge first, the letters over it
		canvas.draw_string_outline(font, baseline, run, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size), int(outline * 2.0),
				Color(outline_color, outline_color.a * opacity))
	canvas.draw_string(font, baseline, run, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size), Color(color, color.a * opacity))


## A column's character cells, each [first character, characters]: one each, but a run that
## stands across (see `across`) shares one.
func _cells(line: String) -> Array:
	var out := []
	var i := 0
	while i < line.length():
		var n := 1
		if across >= 2:
			while i + n < line.length() and _across_char(line[i + n]) and _across_char(line[i]):
				n += 1
			if n > across:
				n = 1
		out.append([i, n])
		i += n
	return out


static func _across_char(ch: String) -> bool:
	var c := ch.unicode_at(0)
	return (c >= 48 and c <= 57) or (c >= 65 and c <= 90) or (c >= 97 and c <= 122) or ch == "!" or ch == "?"


## Round a circle: the first line's width spans `arc` degrees of it, the lines after it on
## circles further in (or out); each letter stands square to the circle where it sits.
func _draw_arc(canvas: CanvasItem, font: Font, size: float, at: Vector2, lines: PackedStringArray) -> void:
	var widest := 0.0
	for l in lines:
		widest = maxf(widest, _line_width(font, l, size))
	var span := deg_to_rad(absf(arc))
	var radius := maxf(widest, 1.0) / span
	var up := 1.0 if arc > 0.0 else -1.0  # positive: the middle of the line highest
	var centre := at + Vector2(widest * 0.5, size * 0.95 + radius * up)
	for k in lines.size():
		var r := radius - up * size * line_gap * k
		var w := _line_width(font, lines[k], size)
		var x := (widest - w) * _align_k() - widest * 0.5  # along the circle, from its top
		for ch in lines[k]:
			var cw := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x
			var a := (x + cw * 0.5) / maxf(r, 1.0)
			var foot := centre + Vector2(sin(a), -cos(a) * up) * r
			canvas.draw_set_transform_matrix(_base * Transform2D(a * up, foot))
			_draw_run(canvas, font, Vector2(-cw * 0.5, 0.0), ch, size)
			x += cw + letter_gap * size
	canvas.draw_set_transform_matrix(_base)


## Top to bottom: each line a column, from the right; each character centred
## in its column, a font size below the one before.
func _draw_vertical(canvas: CanvasItem, font: Font, size: float, lines: PackedStringArray, rubies: Array = []) -> void:
	var right := maxf(points[0].x, points[1].x)
	var top := minf(points[0].y, points[1].y)
	var step := size * (1.0 + letter_gap)
	var cells := []
	var longest := 0
	for l in lines:
		cells.append(_cells(l))
		longest = maxi(longest, cells[-1].size())
	for k in lines.size():
		var middle := right - size * line_gap * (k + 0.5)
		var down: float = (longest - cells[k].size()) * step * _align_k()  # top, middle or bottom of the column
		var cell_of := PackedInt32Array()  # each character's cell, for the rubies
		for j in cells[k].size():
			var run := lines[k].substr(cells[k][j][0], cells[k][j][1])
			for _c in run.length():
				cell_of.append(j)
			var w := font.get_string_size(run, HORIZONTAL_ALIGNMENT_LEFT, -1, int(size)).x
			var y: float = top + down + step * j + size * 0.88
			if w > size and run.length() > 1:  # across, narrowed to the column's width
				var k_w := size / w
				canvas.draw_set_transform_matrix(_base * Transform2D(Vector2(k_w, 0), Vector2(0, 1), Vector2(middle * (1.0 - k_w), 0)))
				_draw_run(canvas, font, Vector2(middle - w * 0.5, y), run, size)
				canvas.draw_set_transform_matrix(_base)
			else:
				_draw_run(canvas, font, Vector2(middle - w * 0.5, y), run, size)
		cell_of.append(cells[k].size())
		for rb: Array in (rubies[k] if k < rubies.size() else []):  # a reading down the column's right, spread along its characters
			var small := size * 0.5
			var reading: String = rb[2]
			var first: int = cell_of[mini(int(rb[0]), cell_of.size() - 1)]
			var span: float = step * (cell_of[mini(int(rb[0]) + int(rb[1]), cell_of.size() - 1)] - first)
			var each := span / maxf(reading.length(), 1.0)
			for j in reading.length():
				var w := font.get_string_size(reading[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(small)).x
				var y: float = top + down + step * first + each * (j + 0.5) + small * 0.38
				_draw_run(canvas, font, Vector2(middle + size * 0.5 + small * 0.55 - w * 0.5, y), reading[j], small)


## With styles inside it: character by character, each in its run's colour,
## size and weight (bold drawn twice, a hair apart), lines aligned by their
## styled widths; rubies over them as without styles.
func _draw_styled(canvas: CanvasItem, font: Font, size: float, at: Vector2, rubies: Array) -> void:
	var info := _lines_info()
	var widest := 0.0
	for l: Array in info:
		widest = maxf(widest, _styled_width(font, l[0], l[1], size))
	if wrap > 0.0:
		widest = maxf(widest, wrap * size / _squeeze())
	for k in info.size():
		var line: String = info[k][0]
		var map: PackedInt32Array = info[k][1]
		var width := _styled_width(font, line, map, size)
		var x := at.x + (widest - width) * _align_k()
		var stretch := _justify_gap(line, k, widest - width)
		var y := at.y + size * line_gap * k + size * 0.95
		var starts := []  # each character's x, for the rubies
		for j in line.length():
			var st := style_at(map[j])
			var px := size * float(st["scale"])
			var ink: Color = st["color"]
			starts.append(x)
			if st["italic"]:  # an oblique: leaning right about the baseline
				canvas.draw_set_transform_matrix(_base * Transform2D(Vector2(1, 0), Vector2(-0.21, 1), Vector2(0.21 * y, 0)))
			if outline > 0.0:
				canvas.draw_string_outline(font, Vector2(x, y), line[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), int(outline * 2.0),
						Color(outline_color, outline_color.a * opacity))
			canvas.draw_string(font, Vector2(x, y), line[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), Color(ink, ink.a * opacity))
			if st["bold"]:
				canvas.draw_string(font, Vector2(x + px * 0.035, y), line[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(px), Color(ink, ink.a * opacity))
			if st["italic"]:
				canvas.draw_set_transform_matrix(_base)
			var advance := font.get_string_size(line[j], HORIZONTAL_ALIGNMENT_LEFT, -1, int(px)).x
			var gap := (letter_gap + float(st["kern"])) * size
			if st["underline"]:
				canvas.draw_line(Vector2(x, y + px * 0.12), Vector2(x + advance + gap, y + px * 0.12), Color(ink, ink.a * opacity), maxf(px * 0.06, 1.0))
			if st["strike"]:
				canvas.draw_line(Vector2(x, y - px * 0.3), Vector2(x + advance + gap, y - px * 0.3), Color(ink, ink.a * opacity), maxf(px * 0.06, 1.0))
			x += advance + gap + (stretch if line[j] == " " else 0.0)
		starts.append(x)
		for rb: Array in (rubies[k] if k < rubies.size() else []):
			var x0: float = starts[mini(int(rb[0]), starts.size() - 1)]
			var x1: float = starts[mini(int(rb[0]) + int(rb[1]), starts.size() - 1)]
			var small := size * 0.5
			var rw := font.get_string_size(rb[2], HORIZONTAL_ALIGNMENT_LEFT, -1, int(small)).x
			_draw_run(canvas, font, Vector2((x0 + x1 - rw) * 0.5, y - size * 0.92), rb[2], small)

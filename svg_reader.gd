class_name SvgReader
extends RefCounted

## CSP's vector import (SVG): each shape's outline as a vector line, in its stroke colour and
## width (or its fill's colour, at 2 px, when it has no stroke). Paths (M, L, H, V, C, S, Q, T,
## A as a straight run, Z; absolute and relative), lines, polylines, polygons, rectangles,
## circles and ellipses; a translate or scale on a group or a shape is followed.


static func strokes(text: String, fallback := Color.BLACK) -> Array[Stroke]:
	var out: Array[Stroke] = []
	var xml := XMLParser.new()
	if xml.open_buffer(text.to_utf8_buffer()) != OK:
		return out
	var stack: Array[Transform2D] = [Transform2D.IDENTITY]
	while xml.read() == OK:
		match xml.get_node_type():
			XMLParser.NODE_ELEMENT:
				var tag := xml.get_node_name().to_lower()
				var attrs := {}
				for i in xml.get_attribute_count():
					attrs[xml.get_attribute_name(i)] = xml.get_attribute_value(i)
				var xf: Transform2D = stack[-1] * _transform(attrs.get("transform", ""))
				if tag == "g" or tag == "svg":
					if not xml.is_empty():
						stack.append(xf)
					continue
				for run in _shape(tag, attrs):
					var pts := PackedVector2Array()
					for p in run:
						pts.append(xf * p)
					if pts.size() >= 2:
						out.append(_stroke(pts, attrs, fallback, xf.get_scale().x))
			XMLParser.NODE_ELEMENT_END:
				var tag := xml.get_node_name().to_lower()
				if (tag == "g" or tag == "svg") and stack.size() > 1:
					stack.pop_back()
	return out


static func _style(attrs: Dictionary, key: String) -> String:
	var style: String = attrs.get("style", "")
	for part in style.split(";"):
		var kv := part.split(":", true, 1)
		if kv.size() == 2 and kv[0].strip_edges() == key:
			return kv[1].strip_edges()
	return String(attrs.get(key, ""))


static func _color(v: String) -> Variant:
	v = v.strip_edges()
	if v == "" or v == "none":
		return null
	if v.begins_with("rgb("):
		var n := v.trim_prefix("rgb(").trim_suffix(")").split(",")
		if n.size() == 3:
			return Color8(int(n[0]), int(n[1]), int(n[2]))
	var css := {"green": "#008000", "gray": "#808080", "grey": "#808080", "maroon": "#800000", "purple": "#800080"}  # where CSS and X11 differ
	return Color.from_string(css.get(v.to_lower(), v), Color.BLACK)


static func _stroke(pts: PackedVector2Array, attrs: Dictionary, fallback: Color, k: float) -> Stroke:
	var s := Stroke.new()
	var line: Variant = _color(_style(attrs, "stroke"))
	var fill: Variant = _color(_style(attrs, "fill"))
	s.color = line if line != null else (fill if fill != null else fallback)
	var w := _style(attrs, "stroke-width")
	s.width = maxf((w.to_float() if w != "" else 2.0) * absf(k), 0.5)
	for p in pts:
		s.add_sample(p, 1.0)
	return s


static func _transform(t: String) -> Transform2D:
	var xf := Transform2D.IDENTITY
	var rx := RegEx.create_from_string("(\\w+)\\s*\\(([^)]*)\\)")
	for m in rx.search_all(t):
		var n := _numbers(m.get_string(2))
		match m.get_string(1):
			"translate":
				xf = xf * Transform2D(0.0, Vector2(n[0] if n.size() > 0 else 0.0, n[1] if n.size() > 1 else 0.0))
			"scale":
				var sx: float = n[0] if n.size() > 0 else 1.0
				xf = xf * Transform2D(Vector2(sx, 0), Vector2(0, n[1] if n.size() > 1 else sx), Vector2.ZERO)
			"rotate":
				xf = xf * Transform2D(deg_to_rad(n[0] if n.size() > 0 else 0.0), Vector2.ZERO)
			"matrix":
				if n.size() == 6:
					xf = xf * Transform2D(Vector2(n[0], n[1]), Vector2(n[2], n[3]), Vector2(n[4], n[5]))
	return xf


static func _numbers(s: String) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rx := RegEx.create_from_string("-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")
	for m in rx.search_all(s):
		out.append(m.get_string().to_float())
	return out


## The shape as runs of points (a path may be several).
static func _shape(tag: String, a: Dictionary) -> Array:
	var f := func(k: String) -> float: return String(a.get(k, "0")).to_float()
	match tag:
		"line":
			return [[Vector2(f.call("x1"), f.call("y1")), Vector2(f.call("x2"), f.call("y2"))]]
		"polyline", "polygon":
			var n := _numbers(a.get("points", ""))
			var run := []
			for i in range(0, n.size() - 1, 2):
				run.append(Vector2(n[i], n[i + 1]))
			if tag == "polygon" and not run.is_empty():
				run.append(run[0])
			return [run]
		"rect":
			var p: Vector2 = Vector2(f.call("x"), f.call("y"))
			var sz: Vector2 = Vector2(f.call("width"), f.call("height"))
			return [[p, p + Vector2(sz.x, 0), p + sz, p + Vector2(0, sz.y), p]]
		"circle", "ellipse":
			var c: Vector2 = Vector2(f.call("cx"), f.call("cy"))
			var r: Vector2 = Vector2.ONE * float(f.call("r")) if tag == "circle" else Vector2(f.call("rx"), f.call("ry"))
			var run := []
			var n := maxi(24, ceili(PI * (r.x + r.y) / 4.0))
			for i in n + 1:
				run.append(c + Vector2(cos(TAU * i / n) * r.x, sin(TAU * i / n) * r.y))
			return [run]
		"path":
			return _path(a.get("d", ""))
	return []


static func _path(d: String) -> Array:
	var runs := []
	var run := []
	var rx := RegEx.create_from_string("[MmLlHhVvCcSsQqTtAaZz]|-?(?:\\d+\\.?\\d*|\\.\\d+)(?:[eE][-+]?\\d+)?")
	var tokens := rx.search_all(d).map(func(m: RegExMatch) -> String: return m.get_string())
	var at := [0]  # the cursor, in an array: a lambda copies plain locals
	var cmd := ""
	var pen := Vector2.ZERO
	var start := Vector2.ZERO
	var ctrl := Vector2.ZERO  # the last curve's second control, for S and T
	var num := func() -> float:
		var v: float = String(tokens[at[0]]).to_float() if at[0] < tokens.size() else 0.0
		at[0] += 1
		return v
	while at[0] < tokens.size():
		var tk: String = tokens[at[0]]
		if tk.length() == 1 and tk.to_upper() in "MLHVCSQTAZ" and not tk.is_valid_float():
			cmd = tk
			at[0] += 1
			if cmd.to_upper() == "Z":
				if not run.is_empty():
					run.append(start)
					runs.append(run)
				run = []
				pen = start
				continue
		var rel := cmd == cmd.to_lower()
		var base := pen if rel else Vector2.ZERO
		match cmd.to_upper():
			"M":
				if run.size() > 1:
					runs.append(run)
				pen = base + Vector2(num.call(), num.call())
				start = pen
				run = [pen]
				cmd = "l" if rel else "L"  # pairs after a move are lines
			"L":
				pen = base + Vector2(num.call(), num.call())
				run.append(pen)
			"H":
				pen = Vector2((pen.x if rel else 0.0) + num.call(), pen.y)
				run.append(pen)
			"V":
				pen = Vector2(pen.x, (pen.y if rel else 0.0) + num.call())
				run.append(pen)
			"C", "S":
				var c1: Vector2 = pen * 2.0 - ctrl if cmd.to_upper() == "S" else base + Vector2(num.call(), num.call())
				var c2: Vector2 = base + Vector2(num.call(), num.call())
				var to: Vector2 = base + Vector2(num.call(), num.call())
				for k in range(1, 13):
					var t := k / 12.0
					run.append(pen.bezier_interpolate(c1, c2, to, t))
				ctrl = c2
				pen = to
				continue
			"Q", "T":
				var q: Vector2 = pen * 2.0 - ctrl if cmd.to_upper() == "T" else base + Vector2(num.call(), num.call())
				var to: Vector2 = base + Vector2(num.call(), num.call())
				for k in range(1, 13):
					var t := k / 12.0
					run.append(pen.lerp(q, t).lerp(q.lerp(to, t), t))
				ctrl = q
				pen = to
				continue
			"A":
				for _k in 5:
					num.call()
				pen = base + Vector2(num.call(), num.call())
				run.append(pen)
			_:
				at[0] += 1
		ctrl = pen
	if run.size() > 1:
		runs.append(run)
	return runs

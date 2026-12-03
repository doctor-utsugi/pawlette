class_name SvgWriter
extends RefCounted

## CSP's vector export (SVG): each shown vector layer a group, each line its outline as a
## filled path (the width it has at every sample, round ends), panels and balloons their
## shapes, text as text. Raster layers and fills are left out: SVG is for what stays vector.


## Some lines alone, as an SVG of the page's size (Copy vectors as SVG).
static func of_strokes(page_size: Vector2, lines: Array) -> String:
	var out := PackedStringArray(['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % [page_size.x, page_size.y, page_size.x, page_size.y]])
	for s: Stroke in lines:  # as centre lines with their widths: what pastes back as the same lines
		if s is Fill or s is TextItem or s is Balloon or s is Gradient2DItem or s.points.size() < 2:
			var el := _element(s)
			if el != "":
				out.append(el)
			continue
		out.append('<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round" stroke-linejoin="round"%s/>' % [
				_poly(s.points).trim_suffix(" Z"), _hex(s.color), _num(s.width), "" if s.color.a * s.opacity >= 0.999 else ' stroke-opacity="%s"' % _num(s.color.a * s.opacity)])
	out.append("</svg>")
	return "\n".join(out)


static func write(page_size: Vector2, layers: Array, paper: Color, paper_shown: bool) -> PackedByteArray:
	var out := PackedStringArray()
	out.append('<?xml version="1.0" encoding="UTF-8"?>')
	out.append('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">' % [page_size.x, page_size.y, page_size.x, page_size.y])
	if paper_shown:
		out.append('<rect width="100%%" height="100%%" fill="%s"/>' % _hex(paper))
	for layer: Layer in layers:
		if layer.kind not in ["vector", "frames"] or not layer.visible or not layer.shown_by_folders:
			continue
		out.append('<g id="%s" opacity="%s">' % [_esc(layer.title), _num(layer.opacity)])
		for s: Stroke in layer.strokes:
			var el := _element(s)
			if el != "":
				out.append(el)
		out.append('</g>')
	out.append('</svg>')
	return "\n".join(out).to_utf8_buffer()


static func _element(s: Stroke) -> String:
	if s.erase or s is Fill or s is Gradient2DItem:
		return ""
	if s is TextItem:
		return _text(s)
	if s is Balloon:
		var parts := PackedStringArray()
		for poly in (s as Balloon).pieces():
			parts.append('<path d="%s" fill="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round"/>' % [_poly(poly), _hex(s.fill), _hex(s.color), _num(s.width)])
		return "\n".join(parts)
	if s is Frame:
		return '<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linejoin="miter"/>' % [_poly((s as Frame).polygon), _hex(s.color), _num((s as Frame).border)]
	if s.points.size() == 0:
		return ""
	return '<path d="%s" fill="%s"%s/>' % [_outline(s), _hex(s.color), _alpha(s.color.a * s.opacity)]


## The line as the area its ink covers: one side out, the other back, a half circle at each end.
static func _outline(s: Stroke) -> String:
	var n := s.points.size()
	if n == 1:
		var r := maxf(s.radius(0), 0.3)
		var c := s.points[0]
		return "M %s %s m %s 0 a %s %s 0 1 0 %s 0 a %s %s 0 1 0 %s 0 Z" % [_num(c.x), _num(c.y), _num(-r), _num(r), _num(r), _num(r * 2.0), _num(r), _num(r), _num(-r * 2.0)]
	# Along the curve the app draws between samples (Stroke.segment), a few points a segment.
	var at := PackedVector2Array([s.points[0]])
	var radii := PackedFloat32Array([s.radius(0)])
	for i in range(1, n):
		var seg := s.segment(i)
		var steps := clampi(ceili(s.points[i - 1].distance_to(s.points[i]) / 4.0), 1, 12)
		for k in range(1, steps + 1):
			var t := float(k) / steps
			at.append(Stroke.curve_at(seg, t))
			radii.append(lerpf(s.radius(i - 1), s.radius(i), t))
	n = at.size()
	var left := PackedVector2Array()
	var right := PackedVector2Array()
	for i in n:
		var a := at[maxi(i - 1, 0)]
		var b := at[mini(i + 1, n - 1)]
		var d := (b - a).normalized()
		if d == Vector2.ZERO:
			d = Vector2.RIGHT
		var side := Vector2(-d.y, d.x) * maxf(radii[i], 0.15)
		left.append(at[i] + side)
		right.append(at[i] - side)
	var path := "M %s %s" % [_num(left[0].x), _num(left[0].y)]
	for i in range(1, n):
		path += " L %s %s" % [_num(left[i].x), _num(left[i].y)]
	var r_end := maxf(radii[n - 1], 0.15)
	path += " A %s %s 0 0 1 %s %s" % [_num(r_end), _num(r_end), _num(right[n - 1].x), _num(right[n - 1].y)]
	for i in range(n - 2, -1, -1):
		path += " L %s %s" % [_num(right[i].x), _num(right[i].y)]
	var r_start := maxf(radii[0], 0.15)
	path += " A %s %s 0 0 1 %s %s Z" % [_num(r_start), _num(r_start), _num(left[0].x), _num(left[0].y)]
	return path


static func _text(t: TextItem) -> String:
	var size := t.font_size()
	var at := Vector2(minf(t.points[0].x, t.points[1].x), minf(t.points[0].y, t.points[1].y))
	var lines := t._plain_lines()
	var spans := PackedStringArray()
	for k in lines.size():
		spans.append('<tspan x="%s" y="%s">%s</tspan>' % [_num(at.x), _num(at.y + size * t.line_gap * k + size * 0.95), _esc(lines[k])])
	var turn := ""
	if absf(t.turn) > 0.0001:
		var c := (t.points[0] + t.points[1]) * 0.5
		turn = ' transform="rotate(%s %s %s)"' % [_num(rad_to_deg(t.turn)), _num(c.x), _num(c.y)]
	var edge := ' stroke="%s" stroke-width="%s" paint-order="stroke"' % [_hex(t.outline_color), _num(t.outline * 2.0)] if t.outline > 0.0 else ""
	return '<text font-size="%s" fill="%s"%s%s%s>%s</text>' % [_num(size), _hex(t.color), _alpha(t.color.a * t.opacity), edge, turn, "".join(spans)]


static func _poly(poly: PackedVector2Array) -> String:
	if poly.is_empty():
		return ""
	var d := "M %s %s" % [_num(poly[0].x), _num(poly[0].y)]
	for i in range(1, poly.size()):
		d += " L %s %s" % [_num(poly[i].x), _num(poly[i].y)]
	return d + " Z"


static func _hex(c: Color) -> String:
	return "#" + c.to_html(false)


static func _alpha(a: float) -> String:
	return "" if a >= 0.999 else ' fill-opacity="%s"' % _num(a)


static func _num(v: float) -> String:
	return String.num(v, 2)


static func _esc(text: String) -> String:
	return text.xml_escape(true)

class_name PixelSelection
extends Node2D

## The pixel selection on the page, as CSP shows it: marching ants round
## what is selected (a mask, one byte a pixel, page-sized), the shape being
## dragged out with the marquee, and, while pixels are being transformed,
## the floating pixels on their quadrilateral with a handle at each corner
## and one above to turn them. A soft edge has its ants where it is half selected.

const ANTS_SHADER := "shader_type canvas_item;\nuniform vec2 edge = vec2(0.001);\nuniform vec4 inside = vec4(0.24, 0.42, 0.94, 0.07);\nvoid fragment() {\n\tfloat m = texture(TEXTURE, UV).r;\n\tfloat side = step(0.5, m);\n\tvec4 near = step(0.5, vec4(texture(TEXTURE, UV + vec2(edge.x, 0.0)).r, texture(TEXTURE, UV - vec2(edge.x, 0.0)).r,\n\t\ttexture(TEXTURE, UV + vec2(0.0, edge.y)).r, texture(TEXTURE, UV - vec2(0.0, edge.y)).r));\n\tbool rim = near != vec4(side);\n\tfloat ants = step(0.5, fract((FRAGCOORD.x + FRAGCOORD.y) / 14.0 + TIME * 0.6));\n\tvec4 line = mix(vec4(1.0), vec4(0.1, 0.11, 0.2, 1.0), ants);\n\tCOLOR = rim ? line : vec4(inside.rgb, inside.a * m);\n}\n"

var mask := PackedByteArray()  # empty: nothing selected
var rect := Rect2i()  # what the mask covers
var page := Vector2i.ONE
var preview := PackedVector2Array()  # the marquee's shape while it is dragged
var ui_scale := 1.0  # page px per screen px, for handles that keep their size on screen
var xform_texture: Texture2D  # the floating pixels, while transforming
var xform_nearest := false  # shown as the nearest-pixel interpolation will lay them
var xform_quad := PackedVector2Array()  # their corners, clockwise from top left
## CSP's mesh transformation, instead of the quad: (cols + 1) x (rows + 1)
## points, row by row, each cell of the pixels laid bilinearly on its own.
var xform_mesh := PackedVector2Array()
var mesh_cols := 3
var mesh_rows := 3
var pins := PackedVector2Array()  # puppet warp: the pins where they are now (the mesh follows them, its points not handles)
var _sprite: Sprite2D
static var _shader: Shader


func _init() -> void:
	_sprite = Sprite2D.new()
	_sprite.centered = false
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _shader == null:
		_shader = Shader.new()
		_shader.code = ANTS_SHADER
	_sprite.material = ShaderMaterial.new()
	_sprite.material.shader = _shader
	_sprite.visible = false
	add_child(_sprite)


## The mask as a page-sized texture (L8), for a shader; null with nothing selected.
func texture() -> Texture2D:
	return _sprite.texture if has() else null


func has() -> bool:
	return not mask.is_empty() and rect.size.x > 0


func set_mask(m: PackedByteArray, page_size: Vector2i) -> void:
	page = page_size
	mask = m
	rect = Masks.bounds(m, page.x, page.y) if not m.is_empty() else Rect2i()
	if not has():
		mask = PackedByteArray()
		_sprite.visible = false
		return
	_sprite.texture = ImageTexture.create_from_image(Image.create_from_data(page.x, page.y, false, Image.FORMAT_L8, mask))
	_sprite.visible = true
	refresh_scale(ui_scale)


## How the inside is tinted: faintly blue, or (painting what to erase) a strong red.
func tint_inside(c: Color) -> void:
	(_sprite.material as ShaderMaterial).set_shader_parameter("inside", c)


func clear() -> void:
	set_mask(PackedByteArray(), page)


## The ants keep about a pixel and a half on screen whatever the zoom.
func refresh_scale(page_per_screen: float) -> void:
	ui_scale = page_per_screen
	var k := maxf(1.0, page_per_screen * 1.5)
	(_sprite.material as ShaderMaterial).set_shader_parameter("edge", Vector2(k / page.x, k / page.y))
	queue_redraw()


## Handle under p (page coords): 0-3 a corner, 4 the turn handle, 5 inside, -1 none.
func xform_handle_at(p: Vector2) -> int:
	if not pins.is_empty() or (not xform_mesh.is_empty() and mesh_cols > 8):  # a puppet: its pins, or a new one
		for i in pins.size():
			if p.distance_to(pins[i]) <= 22.0 * ui_scale:
				return i
		return -3
	if not xform_mesh.is_empty():
		return _mesh_handle_at(p)
	if xform_quad.size() != 4:
		return -1
	var reach := 22.0 * ui_scale
	for i in 4:
		if p.distance_to(xform_quad[i]) <= reach:
			return i
	if p.distance_to(_turn_handle()) <= reach:
		return 4
	if Geometry2D.is_point_in_polygon(p, xform_quad):
		return 5
	return -1


func _turn_handle() -> Vector2:
	var top := (xform_quad[0] + xform_quad[1]) * 0.5
	var centre := (xform_quad[0] + xform_quad[1] + xform_quad[2] + xform_quad[3]) * 0.25
	return top + (top - centre).normalized() * 40.0 * ui_scale


## A mesh point under p (its index), the whole mesh (-2) when p is inside
## it, or -1.
func _mesh_handle_at(p: Vector2) -> int:
	var reach := 22.0 * ui_scale
	var best := -1
	for i in xform_mesh.size():
		if p.distance_to(xform_mesh[i]) <= reach and (best < 0 or p.distance_to(xform_mesh[i]) < p.distance_to(xform_mesh[best])):
			best = i
	if best >= 0:
		return best
	var outline := PackedVector2Array()
	for c in mesh_cols + 1:
		outline.append(xform_mesh[c])
	for r in range(1, mesh_rows + 1):
		outline.append(xform_mesh[r * (mesh_cols + 1) + mesh_cols])
	for c in range(mesh_cols - 1, -1, -1):
		outline.append(xform_mesh[mesh_rows * (mesh_cols + 1) + c])
	for r in range(mesh_rows - 1, 0, -1):
		outline.append(xform_mesh[r * (mesh_cols + 1)])
	return -2 if Geometry2D.is_point_in_polygon(p, outline) else -1


## The mesh's cells, each split finely and placed bilinearly between its
## corners, as Masks.warp_mesh lays the pixels down.
func _draw_mesh(line: float) -> void:
	var w := mesh_cols + 1
	var n := 4
	for r in mesh_rows:
		for c in mesh_cols:
			var a := xform_mesh[r * w + c]
			var b := xform_mesh[r * w + c + 1]
			var cc := xform_mesh[(r + 1) * w + c + 1]
			var d := xform_mesh[(r + 1) * w + c]
			for j in n:
				for i in n:
					var u0 := float(i) / n
					var u1 := float(i + 1) / n
					var v0 := float(j) / n
					var v1 := float(j + 1) / n
					var corners := [[u0, v0], [u1, v0], [u1, v1], [u0, v1]]
					var pts := PackedVector2Array()
					var uvs := PackedVector2Array()
					for q in corners:
						pts.append(a.lerp(b, q[0]).lerp(d.lerp(cc, q[0]), q[1]))
						uvs.append(Vector2((c + q[0]) / mesh_cols, (r + q[1]) / mesh_rows))
					# Two triangles: a folded quad cannot be triangulated as one polygon.
					draw_primitive(PackedVector2Array([pts[0], pts[1], pts[2]]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]),
							PackedVector2Array([uvs[0], uvs[1], uvs[2]]), xform_texture)
					draw_primitive(PackedVector2Array([pts[0], pts[2], pts[3]]), PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE]),
							PackedVector2Array([uvs[0], uvs[2], uvs[3]]), xform_texture)
	for r in mesh_rows + 1:
		var row := PackedVector2Array()
		for c in w:
			row.append(xform_mesh[r * w + c])
		draw_polyline(row, UiTheme.ACCENT, line, true)
	for c in w:
		var col := PackedVector2Array()
		for r in mesh_rows + 1:
			col.append(xform_mesh[r * w + c])
		draw_polyline(col, UiTheme.ACCENT, line, true)
	var side := 12.0 * ui_scale
	if mesh_cols > 8:  # a puppet's fine mesh: its pins are the handles
		for p in pins:
			draw_circle(p, side * 0.7, UiTheme.ACCENT)
			draw_circle(p, side * 0.3, Color.WHITE)
		return
	for p in xform_mesh:
		draw_circle(p, side * 0.5, Color.WHITE)
		draw_arc(p, side * 0.5, 0.0, TAU, 20, UiTheme.ACCENT, line, true)


func _draw() -> void:
	var line := 1.5 * ui_scale
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST if xform_nearest else CanvasItem.TEXTURE_FILTER_PARENT_NODE
	if not xform_mesh.is_empty() and xform_texture:
		_draw_mesh(line)
		return  # the mesh instead of the corners, not under them
	if preview.size() >= 2:
		var closed := preview.duplicate()
		closed.append(preview[0])
		draw_polyline(closed, Color(0.1, 0.11, 0.2), line * 2.0, true)
		draw_polyline(closed, Color.WHITE, line, true)
	if xform_quad.size() == 4 and xform_texture:
		# A mesh through the same homography the result is warped with, so
		# what is dragged is what is laid down.
		var n := 10
		var grid := []
		for j in n + 1:
			var row := []
			for i in n + 1:
				row.append(_on_quad(float(i) / n, float(j) / n))
			grid.append(row)
		for j in n:
			for i in n:
				var uv0 := Vector2(float(i) / n, float(j) / n)
				var uv1 := Vector2(float(i + 1) / n, float(j + 1) / n)
				draw_colored_polygon(PackedVector2Array([grid[j][i], grid[j][i + 1], grid[j + 1][i + 1]]), Color.WHITE,
						PackedVector2Array([uv0, Vector2(uv1.x, uv0.y), uv1]), xform_texture)
				draw_colored_polygon(PackedVector2Array([grid[j][i], grid[j + 1][i + 1], grid[j + 1][i]]), Color.WHITE,
						PackedVector2Array([uv0, uv1, Vector2(uv0.x, uv1.y)]), xform_texture)
		var outline := xform_quad.duplicate()
		outline.append(xform_quad[0])
		draw_polyline(outline, UiTheme.ACCENT, line * 1.5, true)
		var top := (xform_quad[0] + xform_quad[1]) * 0.5
		draw_line(top, _turn_handle(), UiTheme.ACCENT, line, true)
		var side := 14.0 * ui_scale
		for i in 4:
			draw_rect(Rect2(xform_quad[i] - Vector2(side, side) * 0.5, Vector2(side, side)), Color.WHITE)
			draw_rect(Rect2(xform_quad[i] - Vector2(side, side) * 0.5, Vector2(side, side)), UiTheme.ACCENT, false, line)
		draw_circle(_turn_handle(), side * 0.6, Color.WHITE)
		draw_arc(_turn_handle(), side * 0.6, 0.0, TAU, 24, UiTheme.ACCENT, line, true)


## Where (u, v) of the unit square lands on the quad, through the homography
## taking the square's corners to the quad's (as Masks.warp_quad uses).
func _on_quad(u: float, v: float) -> Vector2:
	var q := xform_quad
	var dx1 := q[1].x - q[2].x
	var dx2 := q[3].x - q[2].x
	var dx3 := q[0].x - q[1].x + q[2].x - q[3].x
	var dy1 := q[1].y - q[2].y
	var dy2 := q[3].y - q[2].y
	var dy3 := q[0].y - q[1].y + q[2].y - q[3].y
	var g := 0.0
	var h := 0.0
	if absf(dx3) > 1e-6 or absf(dy3) > 1e-6:
		var den := dx1 * dy2 - dx2 * dy1
		if absf(den) > 1e-9:
			g = (dx3 * dy2 - dx2 * dy3) / den
			h = (dx1 * dy3 - dx3 * dy1) / den
	var a := q[1].x - q[0].x + g * q[1].x
	var b := q[3].x - q[0].x + h * q[3].x
	var d := q[1].y - q[0].y + g * q[1].y
	var e := q[3].y - q[0].y + h * q[3].y
	var w := g * u + h * v + 1.0
	return Vector2((a * u + b * v + q[0].x) / w, (d * u + e * v + q[0].y) / w)

extends SceneTree

## The brush regression suite's painter: every built-in brush at its own size plays the same
## strokes (strokes.json: screen px, pressure, ms) on a fresh A4 page at 100%, and its layer is
## saved on white to <out>/<brush>.png; a mixing brush also crosses a gouache band
## (<brush>@band.png), and a brush whose CSP capture was drawn at another size is painted at
## that size too (<brush>@csp.png, csp_targets.json). Samples go in by a frame clock, 60 a second, never the wall clock, so a
## run paints the same pixels however fast the machine is. tests/brushes/check.py measures them.
##
## It needs a renderer (not --headless): godot --path . --resolution 1600x1000 --script
## tests/brushes/render.gd -- <out dir> [brush title ...]

const FRAME_MS := 1000.0 / 60.0
const STROKES := ["ramp", "tremor", "flick"]
const BAND := ["band0", "band1", "band2", "band3"]
const CROSS := ["cross0", "cross1", "cross2"]

var m: Node
var data: Dictionary
var shift: Vector2
var clock := 0.0
var seed := 0  # fit.py's: another draw of a scattering brush's dice
const STEADY := 0.0  # a brush without its own stabilizer keeps the last one picked: it starts from this


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var variants: Array = []  # fit.py's: [{"name", "brush", "width", "settings"}], painted instead of the presets
	if args.size() > 1 and args[0] == "--variants":
		variants = JSON.parse_string(FileAccess.get_file_as_string(args[1]))
		args = args.slice(2)
	var out: String = args[0] if args.size() > 0 else "user://brush_suite"
	var only := args.slice(1)
	if not out.ends_with(".json"):
		DirAccess.make_dir_recursive_absolute(out)
	data = JSON.parse_string(FileAccess.get_file_as_string("res://tests/brushes/strokes.json"))
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await _frames(30)
	m._new_page(Vector2(2480, 3508), false, {})
	await _frames(1)
	m._run_action("actual")
	await _frames(5)
	shift = m.canvas_rect.get_center() - Vector2(1210, 750)
	var gouache: Brush = _preset("Gouache")
	if out.ends_with(".json"):  # every preset's settings, for fit.py
		var all := {}
		for b: Brush in m.brushes:
			if not b.custom:
				all[b.title] = b.to_dict()
		FileAccess.open(out, FileAccess.WRITE).store_string(JSON.stringify(all))
		quit()
		return
	if not variants.is_empty():
		DirAccess.make_dir_recursive_absolute(out)
		for v: Dictionary in variants:
			var b := Brush.from_dict(_preset(v["brush"]).to_dict())
			b.with_settings(v.get("settings", {}))
			seed = int(v.get("seed", 0))
			for k: String in v.get("app", {}):  # fit.py's: an app setting tried, "section/key" (pen/pressure_smooth...)
				m.settings.set_value(k.get_slice("/", 0), k.get_slice("/", 1), v["app"][k])
			await _paint(b, STROKES, float(v.get("width", b.width)))
			_save(out, v["name"])
			await _clear()
			if v.get("band", false):
				await _paint(gouache, BAND)
				await _paint(b, CROSS, float(v.get("width", b.width)))
				_save(out, v["name"] + "@band")
				await _clear()
		quit()
		return
	var targets: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/brushes/csp_targets.json"))
	for b: Brush in m.brushes:
		if b.custom or (not only.is_empty() and b.title not in only):
			continue
		await _paint(b, STROKES)
		_save(out, b.title)
		await _clear()
		var at := float(targets.get(b.title, {}).get("width", b.width))
		if not is_equal_approx(at, b.width):
			await _paint(b, STROKES, at)
			_save(out, b.title + "@csp")
			await _clear()
		if b.mix_mode in ["running", "smear"] or b.erases:
			await _paint(gouache, BAND)
			await _paint(b, CROSS)
			_save(out, b.title + "@band")
			await _clear()
		print("BRUSHSUITE %s" % b.title)
	quit()


func _preset(title: String) -> Brush:
	for b: Brush in m.brushes:
		if b.title == title and not b.custom:
			return b
	return null


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		clock += FRAME_MS
		m.clock_ms = roundi(clock)  # the eyedropper's hold and the like timed by frames too, not by a slow machine's seconds


func _paint(preset: Brush, strokes: Array, width := -1.0) -> void:
	m._set_tool(m.Tool.PEN)
	m.stabilizer.strength = STEADY  # never the brush painted before's, nor this machine's saved one
	m._pick_brush(Brush.from_dict(preset.to_dict()))  # a copy: nothing the pen changes reaches the list
	m.pen_width = width if width > 0.0 else preset.width
	m.pen_color = Color(0.02, 0.02, 0.02)  # the CSP captures were drawn in black (H0 S2 V2)
	await _frames(1)
	for k: String in strokes:
		Stroke._clock = 1 + strokes.find(k) + seed * 10  # scattered dabs are seeded from it: alike alone or after any brush
		var pts: Array = data[k].filter(func(p: Array) -> bool: return float(p[2]) > 0.0)  # a pen touches down pressing: before that it hovers
		var t0 := clock
		var i := 0
		while i < pts.size():
			while i < pts.size() and float(pts[i][3]) - float(pts[0][3]) <= clock - t0:
				_feed(PenSample.DOWN if i == 0 else PenSample.MOVE, pts[i], t0 + float(pts[i][3]) - float(pts[0][3]))
				i += 1
			await _frames(1)
		_feed(PenSample.UP, pts[-1], clock)
		await _frames(3)
	await _frames(20)


func _feed(kind: int, p: Array, t: float) -> void:
	var s := PenSample.new()
	s.kind = kind
	s.position = Vector2(p[0], p[1]) + shift
	s.pressure = p[2]
	s.time_ms = t
	m.pen.feed(s)


## The layer on white, placed as the tablet's screenshot has the strokes (2160 x 1440).
func _save(out: String, title: String) -> void:
	var img: Image = m._layer_image(m.current)
	img.convert(Image.FORMAT_RGBA8)
	var p0: Vector2 = m.view.to_page(Vector2(980, 400) + shift) - Vector2(980, 400)
	var page := Image.create(2160, 1440, false, Image.FORMAT_RGBA8)
	page.fill(Color.WHITE)
	page.blend_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(-p0.round()))
	page.save_png(out.path_join(title.replace(" ", "_") + ".png"))


func _clear() -> void:
	m.current.strokes.clear()
	m.current.index.rebuild(m.current.strokes)
	m.current.repaint()
	await _frames(5)
	while m.current.painter.is_busy():  # what comes next must not share the repaint's frames
		await _frames(1)
	await _frames(10)

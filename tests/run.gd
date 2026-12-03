extends SceneTree

## Headless checks of the vector geometry, on the desktop build of the native
## extension: godot --headless --path . -s tests/run.gd
## Exits non-zero on any failure.

var failed := 0


func _init() -> void:
	_index()
	_slice()
	_view()
	_document()
	_can_document()
	_stabilizer()
	_brushes()
	_controls()
	_curves()
	_tapers()
	_raster()
	_paint()
	_vector_edits()
	_opacity()
	_settings()
	_frames()
	_perspective()
	_transform()
	_smart_smoothing()
	_ruby()
	_ribbons()
	_scene_materials()
	_lettering()
	_filters()
	_color_sets()
	_layer_freed()
	_dual_brush()
	_tip_direction()
	_pixel_brushes()
	_formats()
	_pages()
	_materials()
	_pose_models()
	_pins()
	_string_stabilizer()
	print("tests: %s" % ("FAILED %d" % failed if failed else "all passed"))
	quit(1 if failed else 0)


func check(name: String, ok: bool, detail := "") -> void:
	if not ok:
		failed += 1
	print("  %s  %s  %s" % ["PASS" if ok else "FAIL", name, detail])


func line(a: Vector2, b: Vector2, n := 20) -> Stroke:
	var s := Stroke.new()
	for i in n + 1:
		s.add_sample(a.lerp(b, float(i) / n), 1.0)
	return s


func _index() -> void:
	# An X crossing at (100, 100), plus a stroke far away.
	var a := line(Vector2(0, 0), Vector2(200, 200))
	var b := line(Vector2(0, 200), Vector2(200, 0))
	var far := line(Vector2(1000, 1000), Vector2(1100, 1000))
	var index := StrokeIndex.new()
	for s in [a, b, far]:
		index.add(s)

	check("hits finds the stroke under the pen", index.hits(Vector2(50, 50), 4.0) == [a])
	check("hits finds both at the crossing", index.hits(Vector2(100, 100), 4.0).size() == 2)
	check("hits finds nothing on empty paper", index.hits(Vector2(500, 500), 4.0).is_empty())

	var at := index.nearest_param(a, Vector2(50, 52))
	check("nearest param is where the point projects", absf(at - 5.1) < 0.05, str(at))
	var after := index.next_crossing(a, at, 1)
	check("next crossing ahead is the X's centre", absf(after - 10.0) < 0.01, str(after))
	check("no crossing behind the start", index.next_crossing(a, at, -1) == -1.0)
	check("a lone stroke crosses nothing", index.next_crossing(far, 3.0, 1) == -1.0)

	index.remove(b)
	check("a removed stroke stops crossing", index.next_crossing(a, at, 1) == -1.0)
	check("a removed stroke is not hit", index.hits(Vector2(150, 50), 4.0).is_empty())


func _slice() -> void:
	var s := line(Vector2(0, 0), Vector2(100, 0), 10)
	var part := s.slice(2.5, 7.25)
	check("slice starts at its param", part.points[0].is_equal_approx(Vector2(25, 0)))
	check("slice ends at its param", part.points[-1].is_equal_approx(Vector2(72.5, 0)))
	check("slice keeps the samples between", part.points.size() == 7, str(part.points.size()))


func _view() -> void:
	var v := CanvasView.new()
	v.fit(Vector2(2160, 1440))
	var centre := v.to_page(Vector2(1080, 720))
	check("fit centres the page", centre.is_equal_approx(v.page_size * 0.5), str(centre))

	# Fingers at a and b spread apart and turn: the page point that was under
	# their midpoint must end up under the new midpoint.
	var a := Vector2(800, 700)
	var b := Vector2(1200, 700)
	var under := v.to_page((a + b) * 0.5)
	var a2 := Vector2(700, 600)
	var b2 := Vector2(1300, 900)
	v.pinch(a, b, a2, b2)
	var stays := v.to_page((a2 + b2) * 0.5)
	check("pinch keeps the page under the fingers", stays.distance_to(under) < 0.01, str(stays - under))
	check("pinch zooms by the spread", absf(v.zoom / (0.92 * 1440.0 / 3508.0) - a2.distance_to(b2) / 400.0) < 0.001)
	check("pinch turns by the fingers' angle", absf(v.angle - (b2 - a2).angle()) < 0.001)
	# Two touches close together (a fist, a resting hand) turning: no turn.
	var before := v.angle
	v.pinch(Vector2(1000, 700), Vector2(1060, 700), Vector2(1000, 690), Vector2(1058, 720))
	check("touches close together do not turn the page", is_equal_approx(v.angle, before), str(v.angle - before))
	# A gesture that turns out to have had a palm in it: the view goes back.
	var start_xf := v.transform
	var start_zoom := v.zoom
	v.begin_gesture()
	v.pinch(Vector2(800, 700), Vector2(1200, 700), Vector2(700, 600), Vector2(1300, 900))
	v.cancel_gesture()
	check("a palm's gesture is undone", v.transform.is_equal_approx(start_xf) and is_equal_approx(v.zoom, start_zoom))

	v.angle = deg_to_rad(3.0)
	v.settle(Vector2(1080, 720))
	check("a nearly upright page snaps upright", v.angle == 0.0)
	v.zoom_at(Vector2(500, 500), 2.0)
	var anchor := v.to_page(Vector2(500, 500))
	v.zoom_at(Vector2(500, 500), 0.5)
	check("wheel zoom keeps the point under the cursor", v.to_page(Vector2(500, 500)).distance_to(anchor) < 0.01)
	v.free()


## The .can file: a zip with a readable manifest, the drawing whole inside,
## and the same layers and strokes back; told from a .dgc by its bytes.
func _can_document() -> void:
	var a := line(Vector2(0, 0), Vector2(300, 100), 30)
	a.width = 9.0
	var path := "user://test.can"
	var err := Document.save(path, Vector2(1000, 800), [
		{"title": "Ink", "visible": true, "strokes": [a]},
		{"title": "Notes", "visible": false, "strokes": []},
	])
	check("a .can saves", err == OK and FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"), error_string(err))
	var zip := ZIPReader.new()
	check("a .can is a zip with its parts", zip.open(path) == OK and zip.file_exists("mimetype") and zip.file_exists("manifest.json")
			and zip.file_exists("document.bin"))
	zip.close()
	var m := Document.manifest(path)
	check("its manifest says what it holds", m.get("format") == "can" and m["pages"].size() == 1
			and m["pages"][0]["layers"].size() == 2 and m["pages"][0]["layers"][1]["title"] == "Notes", str(m))
	var doc := Document.load(path)
	var saved: Array = doc.get("layers", [])
	check("a .can loads its layers and strokes back", saved.size() == 2 and saved[0]["strokes"].size() == 1
			and saved[0]["strokes"][0].points == a.points and saved[0]["strokes"][0].width == 9.0)
	check("and a drawing is told by its name too", Document.is_drawing("x.can") and Document.is_drawing("x.dgc") and not Document.is_drawing("x.png"))


func _document() -> void:
	var a := line(Vector2(0, 0), Vector2(300, 100), 30)
	a.width = 14.0
	a.color = Color(0.8, 0.1, 0.1)
	a.min_size = 0.3
	a.gamma = 1.6
	var b := line(Vector2(10, 300), Vector2(10, 310), 1)
	var path := "user://test.dgc"
	var err := Document.save(path, Vector2(2480, 3508), [
		{"title": "Ink", "visible": true, "strokes": [a]},
		{"title": "Notes", "visible": false, "strokes": [b]},
	])
	check("save writes the file", err == OK and FileAccess.file_exists(path), error_string(err))
	check("save leaves no temporary file behind", not FileAccess.file_exists(path + ".tmp"))
	var doc := Document.load(path)
	var saved: Array = doc.get("layers", [])
	check("load gets every layer back", saved.size() == 2, str(saved.size()))
	check("layers keep their names and visibility", saved.size() == 2 and saved[0]["title"] == "Ink"
			and saved[1]["title"] == "Notes" and saved[0]["visible"] and not saved[1]["visible"])
	var back: Array = saved[0]["strokes"] + saved[1]["strokes"] if saved.size() == 2 else []
	check("load gets every stroke back", back.size() == 2, str(back.size()))
	if back.size() == 2:
		check("points survive", back[0].points == a.points and back[1].points == b.points)
		check("pressure, width and colour survive", back[0].pressures == a.pressures and back[0].width == 14.0
				and back[0].color.is_equal_approx(a.color))
		check("loaded strokes get their bounds", back[0].bounds.is_equal_approx(a.bounds))
		check("the brush's pressure response survives", is_equal_approx(back[0].min_size, 0.3)
				and is_equal_approx(back[0].gamma, 1.6))

	var junk := FileAccess.open(path, FileAccess.WRITE)
	junk.store_string("not a drawing")
	junk.close()
	check("a corrupt file loads as nothing", Document.load(path).is_empty())
	check("a missing file loads as nothing", Document.load("user://nope.dgc").is_empty())

	# A version 1 file (one list of strokes) loads as one layer.
	var f := FileAccess.open_compressed(path, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	f.store_var({"format": "digicanva", "version": 1, "page_size": Vector2(2480, 3508), "strokes": [
		{"points": a.points, "pressures": a.pressures, "width": a.width, "color": a.color}]})
	f.close()
	var old := Document.load(path)
	check("a version 1 drawing opens as one layer", old.get("layers", []).size() == 1
			and old["layers"][0]["strokes"].size() == 1)
	var first: Stroke = old["layers"][0]["strokes"][0] if not old.is_empty() else null
	check("strokes from before brushes get the default response", first != null
			and is_equal_approx(first.min_size, 0.05) and is_equal_approx(first.gamma, 1.0))
	DirAccess.remove_absolute(path)
	# Layer looks: colour, border, expression colour (they were once dropped on save).
	var looks_path := "user://test_looks.dgc"
	var none: Array[Stroke] = []
	Document.save(looks_path, Vector2(100, 100), [{"title": "L", "visible": true, "strokes": none,
			"tint": Color(0.25, 0.45, 1.0), "border": 6.0, "border_color": Color(1, 0.7, 0.1), "expression": "mono"}])
	var looks: Dictionary = Document.load(looks_path)["layers"][0]
	check("layer colour, border and expression colour survive a save", looks["tint"].is_equal_approx(Color(0.25, 0.45, 1.0))
			and looks["border"] == 6.0 and looks["border_color"].is_equal_approx(Color(1, 0.7, 0.1)) and looks["expression"] == "mono")
	# Keyframes and the id layer comps name a layer by (both were once dropped on save).
	var keyed_path := "user://test_keyed.dgc"
	Document.save(keyed_path, Vector2(100, 100), [{"title": "K", "visible": true, "strokes": none, "uid": 12345,
			"keys": {0: {"x": 5.0, "y": 0.0, "scale": 1.0, "turn": 0.0, "opacity": 1.0}}}])
	var keyed: Dictionary = Document.load(keyed_path)["layers"][0]
	check("layer keyframes and id survive a save", keyed["uid"] == 12345 and keyed["keys"].has(0) and keyed["keys"][0]["x"] == 5.0)
	DirAccess.remove_absolute(keyed_path)


func _stabilizer() -> void:
	# A horizontal line with a hand's tremor on it.
	var raw := []
	for i in 200:
		raw.append(Vector2(i * 3.0, 100.0 + (6.0 if i % 2 == 0 else -6.0) + sin(i * 0.7) * 3.0))
	var spread := func(pts: Array) -> float:
		var worst := 0.0
		for p in pts.slice(20, pts.size() - 20):
			worst = maxf(worst, absf(p.y - 100.0))
		return worst

	var stab := Stabilizer.new()
	check("off passes samples through", stab.push(Vector2(1, 2), 0.5) == [[Vector2(1, 2), 0.5]])

	stab.strength = 3
	stab.reset()
	var out := []
	for p in raw:
		for point in stab.push(p, 1.0):
			out.append(point[0])
	var tail := stab.finish()
	for point in tail:
		out.append(point[0])
	check("the stroke starts where the pen touched", out[0] == raw[0])
	check("the stroke ends where the pen lifted", out[-1].is_equal_approx(raw[-1]), str(out[-1]))
	var before: float = spread.call(raw)
	var after: float = spread.call(out)
	check("stabilizing irons out the tremor", after < before * 0.4, "%.1f px -> %.1f px" % [before, after])


func _brushes() -> void:
	var s := Stroke.new()
	s.width = 20.0
	for p in [0.0, 0.25, 1.0]:
		s.add_sample(Vector2(s.points.size(), 0), p)
	check("full pressure gives full width", is_equal_approx(s.radius(2), 10.0))
	check("no pressure gives the minimum size", is_equal_approx(s.radius(0), 10.0 * 0.05))
	s.gamma = 0.5
	var soft := s.radius(1)
	s.gamma = 2.0
	var hard := s.radius(1)
	check("a soft curve swells early, a hard one late", soft > hard, "%.2f vs %.2f" % [soft, hard])
	s.min_size = 1.0
	check("a marker ignores pressure", is_equal_approx(s.radius(0), 10.0) and is_equal_approx(s.radius(1), 10.0))
	var red := s.with_color(Color.RED)
	check("recolouring keeps the shape and the brush", red.color == Color.RED and red.points == s.points
			and red.min_size == 1.0 and red.gamma == 2.0)
	var names := Brush.presets().map(func(b: Brush) -> String: return b.title)
	check("presets include the inking pen and a marker", "G-pen" in names and "Marker" in names, str(names))


func _controls() -> void:
	var slider := ValueSlider.new()
	check("slider ends map to its range", is_equal_approx(slider.value_at(0.0), 1.0) and is_equal_approx(slider.value_at(1.0), 200.0))
	check("slider position and value round-trip", is_equal_approx(slider.value_at(slider.ratio_of(37.0)), 37.0))
	check("small sizes get as much travel as big ones",
			absf((slider.ratio_of(2.0) - slider.ratio_of(1.0)) - (slider.ratio_of(200.0) - slider.ratio_of(100.0))) < 0.001)
	slider.free()

	var wheel := ColorWheel.new()
	var red := Color(0.8, 0.15, 0.15)
	wheel.set_color(red)
	check("the wheel gives back the colour it was set to", wheel.color().is_equal_approx(red), str(wheel.color()))
	wheel.set_color(Color(0.5, 0.5, 0.5))
	check("a grey keeps the hue the ring was on", is_equal_approx(wheel.hue, red.h))
	wheel.free()


func _curves() -> void:
	var linear := CubicCurve.new()
	check("a two-point curve is the straight line", is_equal_approx(linear.value(0.3), 0.3))
	var c := CubicCurve.from_string("0,0;0.25,0.6;1,1;")
	check("the curve passes through its points", absf(c.spline_value(0.25) - 0.6) < 0.0001 and absf(c.spline_value(1.0) - 1.0) < 0.0001)
	check("the transfer table follows the spline", absf(c.value(0.5) - c.spline_value(0.5)) < 0.005)
	check("Krita's text form round-trips", CubicCurve.from_string(c.to_string_krita()).points == c.points, c.to_string_krita())
	var rises := true
	for i in 20:
		rises = rises and c.value((i + 1) / 20.0) >= c.value(i / 20.0) - 0.0001
	check("a rising curve's values rise", rises)
	check("values stay inside [0, 1]", CubicCurve.from_string("0,0;0.1,1;0.2,0;1,1;").value(0.15) <= 1.0)
	# Natural spline through (0,0) (0.5,1) (1,0): symmetric, peak at the middle.
	var hump := CubicCurve.from_string("0,0;0.5,1;1,0;")
	check("the natural spline matches the textbook case", absf(hump.spline_value(0.25) - hump.spline_value(0.75)) < 1e-6
			and absf(hump.spline_value(0.25) - 0.6875) < 1e-6, str(hump.spline_value(0.25)))

	var s := Stroke.new()
	s.width = 20.0
	s.min_size = 0.0
	s.curve = "0,0;0.25,0.6;1,1;"
	s.add_sample(Vector2.ZERO, 0.25)
	check("a stroke's radius follows its curve", absf(s.radius(0) - 6.0) < 0.1, str(s.radius(0)))


func _tapers() -> void:
	var s := line(Vector2(0, 0), Vector2(1000, 0), 100)  # samples every 10 px
	s.width = 20.0
	s.min_size = 1.0
	check("no taper: the same width all along", is_equal_approx(s.radius(0), 10.0) and is_equal_approx(s.radius(100), 10.0))
	var t := s.with_taper(200.0, 300.0)
	check("a tapered start narrows the first samples", t.radius(0) < 1.0 and t.radius(5) < t.radius(15))
	check("a tapered end narrows the last samples", t.radius(100) < 1.0 and t.radius(95) < t.radius(80))
	check("the middle keeps its full width", is_equal_approx(t.radius(50), 10.0))
	check("the taper eases in over its length", t.radius(20) > 9.9 and t.radius(10) < 9.0, "%.2f %.2f" % [t.radius(10), t.radius(20)])
	check("the original stroke is untouched", is_equal_approx(s.radius(0), 10.0))


func _raster() -> void:
	# White paper with a black square outline from (20,20) to (80,80), 2 px wide.
	var img := Image.create(100, 100, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	for k in range(20, 81):
		for t in 2:
			img.set_pixel(k, 20 + t, Color.BLACK)
			img.set_pixel(k, 79 + t, Color.BLACK)
			img.set_pixel(20 + t, k, Color.BLACK)
			img.set_pixel(79 + t, k, Color.BLACK)
	var red := Color(1, 0, 0)
	var inside: Dictionary = Raster.flood_fill(img.get_data(), 100, 100, 50, 50, 0.1, 0, 0, red)
	var r: Rect2i = inside.get("rect", Rect2i())
	check("a fill stays inside the lines", r == Rect2i(22, 22, 57, 57), str(r))
	var patch := Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, inside["rgba"])
	check("the fill is the picked colour", patch.get_pixel(20, 20).is_equal_approx(red))
	var grown: Dictionary = Raster.flood_fill(img.get_data(), 100, 100, 50, 50, 0.1, 2, 0, red)
	check("growing tucks the fill under the line", grown["rect"] == Rect2i(20, 20, 61, 61), str(grown["rect"]))
	var outside: Dictionary = Raster.flood_fill(img.get_data(), 100, 100, 5, 5, 0.1, 0, 0, red)
	var o: Rect2i = outside["rect"]
	var hole := Image.create_from_data(o.size.x, o.size.y, false, Image.FORMAT_RGBA8, outside["rgba"])
	check("a fill outside leaves the inside alone", o == Rect2i(0, 0, 100, 100) and hole.get_pixel(50, 50).a == 0.0)
	img.set_pixel(60, 60, Color(0.96, 0.96, 0.96))
	var tolerant: Dictionary = Raster.flood_fill(img.get_data(), 100, 100, 50, 50, 0.1, 0, 0, red)
	var tp := Image.create_from_data(57, 57, false, Image.FORMAT_RGBA8, tolerant["rgba"])
	check("tolerance takes in near colours", tp.get_pixel(60 - 22, 60 - 22).a == 1.0)
	# Open the square's right side by a 4 px gap: without closing gaps the fill
	# leaks out; closing 6 px holds it in.
	var leaky := img.duplicate()
	for k in range(48, 52):
		for w in 2:
			leaky.set_pixel(79 + w, k, Color.WHITE)
	var leaked: Dictionary = Raster.flood_fill(leaky.get_data(), 100, 100, 50, 50, 0.1, 0, 0, red)
	var held: Dictionary = Raster.flood_fill(leaky.get_data(), 100, 100, 50, 50, 0.1, 0, 6, red)
	check("a gap in the line art lets a plain fill out", leaked["rect"].size.x == 100)
	check("closing gaps holds it in", held["rect"].size.x < 70, str(held.get("rect")))
	check("a seed off the image fills nothing", Raster.flood_fill(img.get_data(), 100, 100, 200, 5, 0.1, 0, 0, red).is_empty())

	var fill := Fill.new()
	fill.setup(patch, Vector2(22, 22))
	var rub := line(Vector2(0, 0), Vector2(50, 50), 5)
	rub.erase = true
	var path := "user://raster.dgc"
	Document.save(path, Vector2(100, 100), [{"title": "Colour", "visible": true, "kind": "raster", "strokes": [fill, rub]}])
	var back: Dictionary = Document.load(path)
	var layer: Dictionary = back["layers"][0] if not back.is_empty() else {}
	check("a raster layer keeps its kind", layer.get("kind") == "raster")
	var items: Array = layer.get("strokes", [])
	check("its fill comes back as a fill, pixels and all", items.size() == 2 and items[0] is Fill
			and items[0].origin == Vector2(22, 22) and items[0].image.get_pixel(20, 20).is_equal_approx(red))
	check("its eraser strokes come back erasing", items.size() == 2 and items[1].erase)
	DirAccess.remove_absolute(path)


func _paint() -> void:
	check("a hard tip is solid to its edge", is_equal_approx(BrushTip.opacity(0, 0, 100, 1.0), 1.0)
			and BrushTip.opacity(45, 0, 100, 1.0) > 0.99)
	var soft_mid := BrushTip.opacity(25, 0, 100, 0.0)
	check("a soft tip falls off from the centre", BrushTip.opacity(5, 0, 100, 0.0) > soft_mid and soft_mid > BrushTip.opacity(45, 0, 100, 0.0),
			"%.2f %.2f %.2f" % [BrushTip.opacity(5, 0, 100, 0.0), soft_mid, BrushTip.opacity(45, 0, 100, 0.0)])
	check("half hardness keeps a solid core", is_equal_approx(BrushTip.opacity(10, 0, 100, 0.5), 1.0)
			and BrushTip.opacity(40, 0, 100, 0.5) < 1.0)
	check("nothing outside the tip", BrushTip.opacity(51, 0, 100, 0.3) == 0.0)

	var s := line(Vector2.ZERO, Vector2(100, 0), 2)
	s.flow = 0.4
	s.pressures = PackedFloat32Array([0.5, 0.5, 0.5])
	check("flow is each dab's opacity", is_equal_approx(s.dab_alpha(0), 0.4))
	s.pressure_flow = true
	check("pressure can set the flow too", is_equal_approx(s.dab_alpha(0), 0.2))
	var p := s.with_paint(0.3, 0.2, 0.7)
	check("paint settings can be changed on a drawn stroke", p.flow == 0.3 and p.hardness == 0.2 and p.grain == 0.7
			and p.pressure_flow and p.points == s.points)
	var path := "user://paint.dgc"
	Document.save(path, Vector2(100, 100), [{"title": "P", "visible": true, "kind": "raster", "strokes": [p]}])
	var back: Stroke = Document.load(path)["layers"][0]["strokes"][0]
	check("paint settings are saved", is_equal_approx(back.flow, 0.3) and is_equal_approx(back.hardness, 0.2)
			and is_equal_approx(back.grain, 0.7) and back.pressure_flow and is_equal_approx(back.spacing, p.spacing))
	DirAccess.remove_absolute(path)


func _vector_edits() -> void:
	var s := line(Vector2(0, 0), Vector2(1000, 0), 100)  # a sample every 10 px
	var b := s.bent(50.0, Vector2(0, -100), 200.0)
	check("a bend moves the grabbed point all the way", b.points[50].is_equal_approx(Vector2(500, -100)))
	check("its neighbours follow part way", b.points[60].y < -40.0 and b.points[60].y > -100.0, str(b.points[60]))
	check("and the far end stays put", b.points[0] == s.points[0] and b.points[100] == s.points[100])
	check("a bend leaves the original alone", s.points[50] == Vector2(500, 0))

	var flat := s.simplified(1.0)
	check("simplifying a straight line keeps only its ends", flat.points.size() == 2 and flat.points[1] == Vector2(1000, 0),
			str(flat.points.size()))
	var zig := Stroke.new()
	for i in 41:
		zig.add_sample(Vector2(i * 10, 40 if (i / 10) % 2 == 1 else 0), 0.5)
	var kept := zig.simplified(1.0)
	check("simplifying keeps the corners", kept.points.size() < zig.points.size() and kept.points.size() >= 5
			and kept.bounds.encloses(zig.bounds), str(kept.points.size()))  # longer steps bow further: bounds only grow

	var left := line(Vector2(0, 0), Vector2(100, 0), 10)
	var right := line(Vector2(200, 0), Vector2(110, 0), 9)  # drawn back towards the first
	check("the gap between ends is measured", is_equal_approx(left.end_gap(right), 10.0))
	var whole := left.joined(right)
	check("joining makes one line end to end", whole.points.size() == 21 and whole.points[0] == Vector2(0, 0)
			and whole.points[-1] == Vector2(200, 0) and whole.points[11] == Vector2(110, 0))


func _opacity() -> void:
	var s := line(Vector2.ZERO, Vector2(100, 0), 5)
	check("strokes start opaque", not s.translucent())
	var half := s.with_opacity(0.5)
	check("opacity can be changed on a drawn stroke", half.translucent() and half.points == s.points)
	var rub := half.with_opacity(0.5)
	rub.erase = true
	check("an eraser stroke is never treated as translucent", not rub.translucent())
	var path := "user://opacity.dgc"
	Document.save(path, Vector2(100, 100), [{"title": "O", "visible": true, "kind": "vector", "strokes": [half]}])
	var back: Stroke = Document.load(path)["layers"][0]["strokes"][0]
	check("opacity is saved", is_equal_approx(back.opacity, 0.5))
	DirAccess.remove_absolute(path)


func _settings() -> void:
	var path := "user://settings_test.cfg"
	DirAccess.remove_absolute(path)
	var s := Settings.new(path)
	check("settings start from their defaults", s.get_value("pen", "prediction") == true
			and s.key_bindings().get("Ctrl+Z") == "undo")
	s.set_value("pen", "prediction", false)
	check("a changed setting is kept across loads", Settings.new(path).get_value("pen", "prediction") == false)
	s.bind_key("undo", "Ctrl+U")
	var keys := Settings.new(path).key_bindings()
	check("rebinding an action moves it to the new chord", keys.get("Ctrl+U") == "undo" and not keys.has("Ctrl+Z"))
	check("other bindings stay", keys.get("Ctrl+Y") == "redo")
	s.bind_key("redo", "")
	check("an action can be left unbound", s.chord_for("redo") == "")
	s.reset_keys()
	check("reset brings the default keys back", s.chord_for("undo") == "Ctrl+Z" and s.chord_for("redo") != "")
	DirAccess.remove_absolute(path)


func _frames() -> void:
	var page := Frame.new().setup(PackedVector2Array([Vector2(0, 0), Vector2(1000, 0), Vector2(1000, 1400), Vector2(0, 1400)]))
	var halves := page.cut(Vector2(500, -10), Vector2(500, 1500))
	check("a cut across a panel makes two", halves.size() == 2, str(halves.size()))
	if halves.size() == 2:
		var a: Rect2 = halves[0].bounds
		var b: Rect2 = halves[1].bounds
		var left := a if a.position.x < b.position.x else b
		var right := b if left == a else a
		check("the cut leaves a gutter between them", is_equal_approx(right.position.x - left.end.x, Frame.GUTTER),
				"%.1f" % (right.position.x - left.end.x))
		check("each half keeps the full height", is_equal_approx(left.size.y, 1400.0) and is_equal_approx(right.size.y, 1400.0))
	check("a line that misses the panel leaves it whole", page.cut(Vector2(2000, 0), Vector2(2000, 10)).size() == 1)
	var path := "user://frames.dgc"
	Document.save(path, Vector2(1000, 1400), [{"title": "P", "visible": true, "kind": "frames", "strokes": halves}])
	var back: Array = Document.load(path)["layers"][0]["strokes"]
	check("panels are saved as panels", back.size() == 2 and back[0] is Frame and back[0].polygon == halves[0].polygon)
	DirAccess.remove_absolute(path)


func _perspective() -> void:
	var page := Vector2(2480, 3508)
	var two := Ruler.make("perspective", page, 2)
	var origin := Vector2(1240, 2000)
	var left := two.points[0]
	var d := two.direction(origin, (left - origin).normalized() * 30.0 + Vector2(0, 4))
	check("a stroke heading roughly for a vanishing point follows it", d.is_equal_approx((left - origin).normalized()))
	check("one heading up or down goes vertical, with two points", two.direction(origin, Vector2(3, 40)) == Vector2.DOWN)
	var three := Ruler.make("perspective", page, 3)
	var down := (three.points[2] - origin).normalized()
	check("with three points, the third replaces the vertical", three.direction(origin, Vector2(3, 40)).is_equal_approx(down))
	var on := Ruler.project(Vector2(900, 2100), origin, d)
	check("projection puts a sample on the line", absf((on - origin).cross(d)) < 0.001)
	var path := "user://ruler.dgc"
	Document.save(path, page, [], {"ruler": two.to_dict()})
	var back := Ruler.from_dict(Document.load(path)["extra"]["ruler"])
	check("the ruler is saved with the page", back.points == two.points and back.snap and back.kind == "perspective")
	DirAccess.remove_absolute(path)
	var par := Ruler.make("parallel", page)
	check("a parallel ruler keeps strokes to its direction", par.direction(origin, Vector2(5, 40)).is_equal_approx(Vector2.RIGHT))
	var conc := Ruler.make("concentric", page)
	var r := origin.distance_to(conc.points[0])
	check("a concentric ruler keeps strokes on their circle",
			absf(conc.constrain(Vector2(10, 10), origin, Vector2.ZERO).distance_to(conc.points[0]) - r) < 0.01)
	var sym := Ruler.make("symmetry", page)
	check("a symmetry ruler mirrors across its line, and does not snap",
			sym.images(Vector2(page.x * 0.5 - 100, 900))[0].is_equal_approx(Vector2(page.x * 0.5 + 100, 900)) and not sym.snaps())
	var pg := Ruler.make("perspective", page, 2)
	pg.grid = true
	var one: Vector2 = pg.ground(1.0, 0.0)
	check("the perspective grid's first cell is its size deep, towards the first point",
			absf(one.distance_to(pg.grid_origin) - pg.grid_size) < 0.5 and (one - pg.grid_origin).normalized().is_equal_approx((pg.points[0] - pg.grid_origin).normalized()))
	var a1: Vector2 = pg.ground(2.0, 0.0)
	var a2: Vector2 = pg.ground(2.0, 3.0)
	check("a grid line of constant u heads for the second point", absf((a2 - a1).normalized().cross((pg.points[1] - a1).normalized())) < 0.001)
	check("cells shrink with depth", pg.ground(1.0, 0.0).distance_to(pg.grid_origin) > pg.ground(2.0, 0.0).distance_to(pg.ground(1.0, 0.0)))
	check("the grid is saved with the ruler", Ruler.from_dict(pg.to_dict()).grid and Ruler.from_dict(pg.to_dict()).grid_size == pg.grid_size)
	var curve := Ruler.make("curve", page)
	var start := curve.points[1]
	var mid := curve.constrain(curve.points[1].lerp(curve.points[2], 0.5) + Vector2(15, 25), start, curve.direction(start, Vector2.RIGHT))
	check("a stroke begun on the curve ruler stays on it", curve._nearest(mid)[0].distance_to(mid) < 0.5)
	var off := start + Vector2(0, -150)
	var follows := curve.constrain(curve.points[1].lerp(curve.points[2], 0.5) + Vector2(5, 5), off, Vector2.RIGHT)
	check("and one begun off it keeps its distance, as a parallel curve", absf(curve._nearest(follows)[0].distance_to(follows) - 150.0) < 0.5)
	curve.add_point()
	check("pressing Curve again adds a handle", curve.points.size() == 5 and Ruler.from_dict(curve.to_dict()).kind == "curve")
	var lin := Ruler.make("linear", page)
	var edge_y := lin.points[0].y
	check("a linear ruler takes a stroke begun near its edge", lin.applies_at(Vector2(page.x * 0.5, edge_y + 25), 40.0))
	check("but not one begun further off, nor past its ends",
			not lin.applies_at(Vector2(page.x * 0.5, edge_y + 200), 40.0) and not lin.applies_at(lin.points[1] + Vector2(120, 0), 40.0))
	var begun := Vector2(page.x * 0.5, edge_y + 25)
	var laid := lin.constrain(Vector2(page.x * 0.6, edge_y + 60), begun, lin.direction(begun, Vector2(30, 8)))
	check("and lays it on the edge itself, not beside it", absf(laid.y - edge_y) < 0.01 and absf(laid.x - page.x * 0.6) < 0.01)
	check("from its first sample (no hook where the pen came down)", absf(lin.constrain(begun, begun, Vector2.ZERO).y - edge_y) < 0.01)
	check("the linear ruler is saved with the page", Ruler.from_dict(lin.to_dict()).kind == "linear" and Ruler.from_dict(lin.to_dict()).points == lin.points)
	var rad := Ruler.make("radial", page)
	var from := Vector2(100, 100)
	var towards := rad.direction(from, Vector2(5, 30))
	check("radial lines run towards the centre whichever way the pen sets off", towards.is_equal_approx((rad.points[0] - from).normalized()))
	var along := rad.constrain(Vector2(400, 200), from, towards)
	check("and stay on that line", absf((along - from).normalized().dot(towards)) > 0.9999)
	check("the radial ruler is saved with the page", Ruler.from_dict(rad.to_dict()).kind == "radial" and Ruler.from_dict(rad.to_dict()).points == rad.points)
	var ell := Ruler.make("ellipse", page)
	var rim := ell.points[0] + Vector2((ell.points[1] - ell.points[0]).x, 0)
	check("an ellipse ruler takes a stroke begun near its outline, not one inside it",
			ell.applies_at(rim + Vector2(20, 0), 40.0) and not ell.applies_at(ell.points[0], 40.0))
	var r2 := (ell.points[1] - ell.points[0]).abs()
	var on_e := ell.constrain(rim + Vector2(30, 70), rim, Vector2.RIGHT)
	check("and lays it on the ellipse all the way round", absf(pow((on_e.x - ell.points[0].x) / r2.x, 2) + pow((on_e.y - ell.points[0].y) / r2.y, 2) - 1.0) < 0.001)
	var rect := Ruler.make("rectangle", page)
	var box := Rect2(rect.points[0], Vector2.ZERO).expand(rect.points[1])
	check("a rectangle ruler lays a stroke begun by a side on that side", absf(rect.constrain(Vector2(box.get_center().x, box.position.y + 25), box.position, Vector2.RIGHT).y - box.position.y) < 0.01)
	check("and takes it round the corner", rect.constrain(box.position + Vector2(box.size.x + 30, -30), box.position, Vector2.RIGHT).is_equal_approx(Vector2(box.end.x, box.position.y)))
	check("figure rulers are saved with the page", Ruler.from_dict(ell.to_dict()).kind == "ellipse" and Ruler.from_dict(rect.to_dict()).points == rect.points)
	var rc := Ruler.make("radial_curve", page)
	var above := rc.points[0] + Vector2(0, -300)
	var fanned := rc.constrain(above + Vector2(80, -40), above, rc.direction(above, Vector2.RIGHT))
	check("a radial curve stroke starts where it began, on the curve turned round the centre",
			rc.constrain(above, above, Vector2.RIGHT).distance_to(above) < 1.0 and fanned.distance_to(rc.points[0]) > 300.0)
	var mc := Ruler.make("multiple_curve", page)
	var between := mc.points[0].lerp(mc.points[4], 0.5)
	var far_end := mc.constrain(mc.points[3].lerp(mc.points[7], 0.5) + Vector2(0, 40), between, Vector2.RIGHT)
	check("a multiple curve stroke begun halfway follows the curve halfway, to the other end",
			far_end.distance_to(mc.points[3].lerp(mc.points[7], 0.5)) < 2.0)
	check("radial and multiple curve rulers are saved with the page", Ruler.from_dict(rc.to_dict()).kind == "radial_curve" and Ruler.from_dict(mc.to_dict()).points.size() == 8)


func _smart_smoothing() -> void:
	var s := Stroke.new()
	s.width = 10.0
	for i in 440:
		var x := i * 5.0
		if x <= 1100.0:
			s.add_sample(Vector2(x, 200.0 + 8.0 * sin(x / 88.0 * TAU)), 0.6)
		else:
			s.add_sample(Vector2(1100.0 + 8.0 * sin((x - 1100.0) / 88.0 * TAU), 200.0 + (x - 1100.0)), 0.6)
	var t := s.smart_smoothed(3)
	var wave := 0.0
	for p in t.points:
		if p.x > 100 and p.x < 1000:
			wave = maxf(wave, absf(p.y - 200.0))
	check("smart smoothing takes a hand's shake out of a line", wave < 2.0)
	var corner := INF
	for p in t.points:
		corner = minf(corner, p.distance_to(Vector2(1100, 200)))
	check("and keeps its corner where it was", corner < 0.5)
	var ring := Stroke.new()
	ring.width = 10.0
	for i in 361:
		ring.add_sample(Vector2(500, 500) + Vector2.from_angle(i * TAU / 360.0 * 0.95) * 300.0, 0.6)
	var worst := 0.0
	for p in ring.smart_smoothed(3).points:
		worst = maxf(worst, absf(p.distance_to(Vector2(500, 500)) - 300.0))
	check("and leaves a curve drawn on purpose as it was", worst < 2.0)


func _ruby() -> void:
	var got := TextItem.parse_ruby("今日は｜漢字《かんじ》と{東京|とうきょう}です")
	check("ruby marks come out of the line as it is set", got[0] == "今日は漢字と東京です")
	check("and each reading is kept on its characters", got[1] == [[3, 2, "かんじ"], [6, 2, "とうきょう"]])
	var t := TextItem.make("{漢字|かんじ}", Vector2.ZERO, 60.0, Color.BLACK)
	var u := TextItem.make("漢字", Vector2.ZERO, 60.0, Color.BLACK)
	check("ruby leaves the text's box as it was", t.points == u.points)
	check("and its bounds take in the reading over it", t.bounds.position.y < u.bounds.position.y)


func _ribbons() -> void:
	for name: String in Ribbons.NAMES:
		var tex := Ribbons.texture(name)
		var img := tex.get_image()
		var edge_clear := true
		for x in img.get_width():
			edge_clear = edge_clear and img.get_pixel(x, 0).a == 0.0 and img.get_pixel(x, img.get_height() - 1).a == 0.0
		check("the %s ribbon is a tile twice as long as wide, its edges clear" % name, img.get_width() == img.get_height() * 2 and edge_clear)
	var b := Brush.presets().filter(func(x: Brush) -> bool: return x.title == "Film")
	check("ribbon brushes are among the decoration brushes", not b.is_empty() and b[0].ribbon == "film")
	check("and a ribbon is kept with the brush", Brush.from_dict(b[0].to_dict()).ribbon == "film")


func _scene_materials() -> void:
	var items := [{"kind": "box", "at": Vector3(1, 0, 2), "size": 1.0, "yaw": 0.5},
			{"kind": "figure", "joints": {"elbow_l": Quaternion(Vector3.UP, 0.4)}, "at": Vector3.ZERO, "size": 1.0, "yaw": 0.0}]
	var pic := Image.create(40, 60, false, Image.FORMAT_RGBA8)
	var path := Materials.save_scene({"items": items}, pic, "Test scene")
	var listed := Materials.list("3d").filter(func(e: Dictionary) -> bool: return e["path"] == path)
	check("a 3D scene is kept in the library's 3D tab", path != "" and listed.size() == 1)
	var back: Array = Materials.scene(listed[0]).get("items", [])
	check("and comes back with its objects and figures as they were", back.size() == 2 and back[0]["at"] == Vector3(1, 0, 2)
			and back[1]["joints"]["elbow_l"].is_equal_approx(Quaternion(Vector3.UP, 0.4)))
	check("its picture stands for it", Materials.image(listed[0]) != null)
	Materials.remove(listed[0])


func _transform() -> void:
	var s := line(Vector2(0, 0), Vector2(100, 0), 10)
	s.width = 10.0
	s.taper_in = 20.0
	var doubled := s.transformed(Transform2D(0.0, Vector2(2, 2), 0.0, Vector2.ZERO))
	check("scaling scales the points", doubled.points[-1].is_equal_approx(Vector2(200, 0)))
	check("and the width and tapers with them", is_equal_approx(doubled.width, 20.0) and is_equal_approx(doubled.taper_in, 40.0))
	var turned := s.transformed(Transform2D(PI / 2.0, Vector2.ZERO))
	check("turning keeps the width", turned.points[-1].is_equal_approx(Vector2(0, 100)) and is_equal_approx(turned.width, 10.0))
	var flipped := s.transformed(Transform2D(0.0, Vector2(-1, 1), 0.0, Vector2.ZERO))
	check("flipping mirrors and keeps the width", flipped.points[-1].is_equal_approx(Vector2(-100, 0)) and is_equal_approx(flipped.width, 10.0))


func _lettering() -> void:
	var t := TextItem.make("HELLO\nTHERE", Vector2(100, 100), 50.0, Color.BLACK)
	check("lettering's size comes from its box", absf(t.font_size() - 50.0) < 0.01, str(t.font_size()))
	check("two lines make the box two lines high", is_equal_approx(t.bounds.size.y, 50.0 * TextItem.LINE * 2))
	var big := t.transformed(Transform2D(0.0, Vector2(2, 2), 0.0, Vector2.ZERO)) as TextItem
	check("scaling lettering scales its font", big != null and absf(big.font_size() - 100.0) < 0.01 and big.text == t.text)
	var moved := t.translated(Vector2(10, 0)) as TextItem
	check("moving keeps it lettering", moved != null and moved.text == "HELLO\nTHERE")
	var v := TextItem.make("あいう\nえお", Vector2(100, 100), 40.0, Color.BLACK, "", 0.0, Color.WHITE, true)
	check("vertical lettering: a column a line, a font size a character", v.bounds.size.is_equal_approx(Vector2(40.0 * TextItem.LINE * 2, 40.0 * 3)), str(v.bounds))
	check("its font size comes from its width", absf(v.font_size() - 40.0) < 0.01)
	var vbig := v.transformed(Transform2D(0.0, Vector2(2, 2), 0.0, Vector2.ZERO)) as TextItem
	check("and scales with it, still vertical", vbig.vertical and absf(vbig.font_size() - 80.0) < 0.01)
	var b := Balloon.make(Vector2(0, 0), Vector2(400, 200), 4.0)
	check("a balloon holds its middle", b.contains(Vector2(200, 100)))
	check("its tail reaches out of the ellipse", b.contains(b.points[2] + (Vector2(200, 100) - b.points[2]).normalized() * 3.0)
			and not Rect2(0, 0, 400, 200).has_point(b.points[2]))
	var tailed := b.with_tail(Vector2(500, 300))
	check("the tail can be moved", tailed is Balloon and tailed.points[2] == Vector2(500, 300))
	var cloud := Balloon.make(Vector2(0, 0), Vector2(400, 200), 4.0, "cloud", 0.35)
	check("a cloud balloon holds its middle, and its bent tail too", cloud.contains(Vector2(200, 100))
			and cloud.with_tail(Vector2(500, 300)).shape == "cloud" and cloud.with_tail(Vector2(500, 300)).bend == 0.35)
	var thought := Balloon.make(Vector2(0, 0), Vector2(400, 200), 4.0, "thought")
	check("a thought balloon trails three bubbles instead of a tail", thought.pieces().size() == 4)
	var other := Balloon.make(Vector2(300, 100), Vector2(700, 300), 4.0)
	var both := b.merged_with(other)
	check("overlapping balloons join into one outline", both.boxes().size() == 2 and both.pieces().size() == 1
			and both.contains(Vector2(650, 200)) and both.contains(Vector2(50, 100)))
	var path := "user://letters.dgc"
	Document.save(path, Vector2(1000, 1000), [{"title": "L", "visible": true, "kind": "vector", "strokes": [t, b, cloud, both, v]}])
	var back: Array = Document.load(path)["layers"][0]["strokes"]
	check("vertical lettering is saved as such", back.size() == 5 and back[4] is TextItem and back[4].vertical)
	check("lettering and balloons are saved", back.size() == 5 and back[0] is TextItem and back[0].text == t.text
			and back[1] is Balloon and back[1].points == b.points)
	check("with their shape, tail and joined boxes", back[2].shape == "cloud" and back[2].bend == 0.35 and back[3].boxes().size() == 2)
	DirAccess.remove_absolute(path)


func _tip_direction() -> void:
	var s := Stroke.new()
	s.tip_angle = "tilt"
	for k in 5:
		s.add_sample(Vector2(k * 10, 0), 0.25 * k, 0.1 * k)
	check("a tilt-led tip keeps the pen's lean per sample", s.azimuths.size() == 5 and is_equal_approx(s.tip_turn_at(3), 0.3))
	check("moved, it keeps it", is_equal_approx(s.translated(Vector2(5, 5)).tip_turn_at(3), 0.3))
	var turned := s.transformed(Transform2D(PI / 2.0, Vector2.ZERO))
	check("turned a quarter, the lean turns with it", absf(angle_difference(turned.tip_turn_at(3), 0.3 + PI / 2.0)) < 0.001)
	var cut := s.slice(1.0, 3.0)
	check("cut by the eraser, each piece keeps its share", cut.azimuths.size() == cut.points.size() and is_equal_approx(cut.azimuths[0], 0.1))
	var path := "user://tilt.dgc"
	Document.save(path, Vector2(400, 400), [{"title": "L", "visible": true, "kind": "vector", "strokes": [s]}])
	var back: Stroke = Document.load(path)["layers"][0]["strokes"][0]
	check("and it is saved", back.tip_angle == "tilt" and back.azimuths.size() == 5 and is_equal_approx(back.azimuths[4], 0.4))
	DirAccess.remove_absolute(path)
	var p := Stroke.new()
	p.tip_angle = "pressure"
	p.tip_turn = PI
	p.add_sample(Vector2.ZERO, 0.5)
	check("a pressure-led tip turns by pressure's share of its range", is_equal_approx(p.tip_turn_at(0), PI * 0.5))
	check("and a plain stroke keeps no lean", p.azimuths.is_empty())
	p.scatter_curve = "0,0;1,1;"
	check("pressure's share of the scatter, through its curve", absf(p.curve_value(p.scatter_curve, 0) - 0.5) < 0.02 and p.curve_value("", 0) == 1.0)
	p.density_curve = "0,0;0.5,0.9;1,1;"
	check("and the dabs' own curve, shaped as drawn", p.curve_value(p.density_curve, 0) > 0.8)
	var cb := Brush.from_dict({"title": "Spray", "width": 20.0, "scatter_curve": "0,0;1,1;", "density_curve": "0,0;0.5,0.9;1,1;"})
	check("a brush keeps its scatter and dabs curves", cb.to_dict()["scatter_curve"] == "0,0;1,1;" and cb.to_dict()["density_curve"] == "0,0;0.5,0.9;1,1;")


func _dual_brush() -> void:
	var s := line(Vector2(0, 0), Vector2(200, 0), 10)
	s.width = 40.0
	check("a plain opaque stroke is stamped straight", not s.translucent())
	s.dual = {"tip": "sparkle", "size": 0.5, "scatter": 0.8}
	check("a dual brush stroke goes through a bake, to be cut", s.translucent())
	var d := s.dual_stroke()
	check("its second line: the same samples, its own tip and size, white", d.points == s.points and d.tip == "sparkle"
			and is_equal_approx(d.width, 20.0) and d.color == Color.WHITE and d.dual.is_empty() and not d.translucent())
	var copy := s.translated(Vector2(5, 0))
	check("and moving the stroke keeps it", copy.dual.get("tip") == "sparkle")
	var path := "user://dual.dgc"
	Document.save(path, Vector2(400, 400), [{"title": "L", "visible": true, "kind": "vector", "strokes": [s]}])
	var back: Array = Document.load(path)["layers"][0]["strokes"]
	check("it is saved with the drawing", back[0].dual.get("size") == 0.5)
	DirAccess.remove_absolute(path)
	var f := Stroke.new()
	f.pressure_flow = true
	f.add_sample(Vector2.ZERO, 0.5)
	f.flow_curve = "0,0;0.5,0.1;1,1;"
	check("the opacity's own pressure curve, apart from the size's", absf(f.dab_alpha(0) - 0.1) < 0.02, str(f.dab_alpha(0)))
	var fb := Brush.from_dict({"title": "Wash", "width": 20.0, "flow_curve": "0,0;1,1;", "watercolor_edge": 0.9, "stroke_hue": 0.2})
	check("a brush keeps its opacity curve, watercolour edge and colour jitter", fb.to_dict()["watercolor_edge"] == 0.9
			and fb.to_dict()["stroke_hue"] == 0.2 and fb.to_dict()["flow_curve"] == "0,0;1,1;")
	var b := Brush.from_dict({"title": "Chalk", "width": 20.0, "dual": {"tip": "", "size": 0.6, "scatter": 1.0}})
	check("and with a brush of the user's", b.to_dict()["dual"].get("scatter") == 1.0)


## A layer connected as main connects it, then let go of, is freed with its
## page-sized viewport (bound to its own signal it once held itself).
func _layer_freed() -> void:
	var host := Node.new()
	var layer := Layer.new("t", Vector2(64, 64))
	layer.flushed.connect(func(_l: Layer) -> void: pass)
	host.add_child(layer.ink)
	var vp: SubViewport = layer.ink
	var wr: WeakRef = weakref(layer)
	layer.detach()
	layer = null
	check("a layer let go of is freed", wr.get_ref() == null)
	check("and its viewport with it", not is_instance_valid(vp))
	host.free()


func _color_sets() -> void:
	var gpl := "GIMP Palette\nName: Test\nColumns: 4\n#\n255   0   0\tRed\n  0 128 255\tSky: blue\n"
	var g := ColorSets.parse(gpl.to_utf8_buffer(), "gpl")
	check("a .gpl gives its colours, names with colons too", g.size() == 2 and g[0] == Color8(255, 0, 0) and g[1] == Color8(0, 128, 255), str(g))
	# .aco version 1: big-endian; one RGB, one greyscale (8: 0 white .. 10000 black).
	var aco := PackedByteArray([0, 1, 0, 2,
		0, 0, 0xFF, 0xFF, 0x80, 0x80, 0, 0, 0, 0,
		0, 8, 0x13, 0x88, 0, 0, 0, 0, 0, 0])
	var a := ColorSets.parse(aco, "aco")
	check("an .aco gives RGB and grey colours", a.size() == 2 and a[0].is_equal_approx(Color(1, 0x8080 / 65535.0, 0)) and absf(a[1].r - 0.5) < 0.01, str(a))
	# .cls: "SLCC", version, header (length, names), channels, count, length, then blocks.
	var cls := PackedByteArray("SLCC".to_ascii_buffer())
	cls.append_array([0, 1])
	var header := PackedByteArray([2, 0]) + "Hi".to_ascii_buffer() + PackedByteArray([0, 0, 0, 0, 2, 0]) + "Hi".to_utf8_buffer()
	var n := PackedByteArray([0, 0, 0, 0])
	n.encode_u32(0, header.size())
	cls.append_array(n + header)
	for v in [4, 2, 24]:
		n.encode_u32(0, v)
		cls.append_array(n)
	for c in [[10, 20, 30], [200, 100, 50]]:
		n.encode_u32(0, 8)
		cls.append_array(n + PackedByteArray([c[0], c[1], c[2], 255, 0, 0, 0, 0]))
	var k := ColorSets.parse(cls)
	check("a Clip Studio .cls gives its colours, by its signature alone", k.size() == 2 and k[0] == Color8(10, 20, 30) and k[1] == Color8(200, 100, 50), str(k))
	check("and a file of none of them gives none", ColorSets.parse("hello".to_utf8_buffer(), "txt").is_empty())
	var real := ColorSets.read("res://tests/fixtures/light_grayish.cls")
	check("a colour set Clip Studio wrote reads whole", real.size() == 24 and real[0] == Color8(0xc7, 0x78, 0x8c) and real[8] == Color8(0xbd, 0xc7, 0x78), str(real.slice(0, 3)))


func _filters() -> void:
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)  # transparent
	for y in range(18, 22):
		for x in range(18, 22):
			img.set_pixel(x, y, Color(1, 0, 0))
	var soft := Image.create_from_data(40, 40, false, Image.FORMAT_RGBA8, Filters.blur(img.get_data(), 40, 40, 3.0))
	var edge := soft.get_pixel(24, 20)
	check("blur spreads ink into the transparent around it", edge.a > 0.05 and edge.a < 0.9, str(edge))
	check("without darkening it (premultiplied)", edge.r > 0.95 and edge.g < 0.05, str(edge))
	check("blur keeps the image's size", soft.get_size() == Vector2i(40, 40))
	var grain := Image.create_from_data(40, 40, false, Image.FORMAT_RGBA8, Filters.noise(img.get_data(), 40, 40, 0.5, 7))
	check("noise leaves transparent pixels alone", grain.get_pixel(2, 2).a == 0.0)
	var step := Image.create(20, 1, false, Image.FORMAT_RGBA8)
	for x in 20:
		step.set_pixel(x, 0, Color(0.3, 0.3, 0.3) if x < 10 else Color(0.7, 0.7, 0.7))
	var sharp := Image.create_from_data(20, 1, false, Image.FORMAT_RGBA8, Filters.sharpen(step.get_data(), 20, 1, 2.0, 1.5))
	check("sharpen pushes an edge apart", sharp.get_pixel(9, 0).r < 0.29 and sharp.get_pixel(10, 0).r > 0.71,
			"%.2f %.2f" % [sharp.get_pixel(9, 0).r, sharp.get_pixel(10, 0).r])


func _pixel_brushes() -> void:
	# Left half black, right half white, opaque.
	var img := Image.create(60, 60, false, Image.FORMAT_RGBA8)
	for y in 60:
		for x in 60:
			img.set_pixel(x, y, Color.BLACK if x < 30 else Color.WHITE)
	var path := PackedVector2Array([Vector2(30, 10), Vector2(30, 25)])
	var got: Dictionary = PixelBrushes.blur_along(img.get_data(), 60, 60, path, 6.0, 1.0)
	var r: Rect2i = got.get("rect", Rect2i())
	var patch := Image.create_from_data(r.size.x, r.size.y, false, Image.FORMAT_RGBA8, got["rgba"])
	var on := patch.get_pixel(30 - r.position.x, 18 - r.position.y).r
	check("blur softens the edge along its path", on > 0.15 and on < 0.85, "%.2f" % on)
	check("and leaves it hard away from the path", r.end.y < 45 and img.get_pixel(30, 50).r == 1.0)
	var smudged: Dictionary = PixelBrushes.smudge_along(img.get_data(), 60, 60,
			PackedVector2Array([Vector2(20, 30), Vector2(45, 30)]), 5.0, 0.8, false)
	var sr: Rect2i = smudged["rect"]
	var sp := Image.create_from_data(sr.size.x, sr.size.y, false, Image.FORMAT_RGBA8, smudged["rgba"])
	var dragged := sp.get_pixel(38 - sr.position.x, 30 - sr.position.y).r
	check("smudge drags the dark into the light along its path", dragged < 0.8, "%.2f" % dragged)


func _formats() -> void:
	var a := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	a.fill(Color(1, 0, 0, 1))
	var b := Image.create(8, 6, false, Image.FORMAT_RGBA8)
	var parts := [{"name": "Ink", "rgba": a.get_data(), "opacity": 1.0, "visible": true, "blend": "normal"},
		{"name": "Shade", "rgba": b.get_data(), "opacity": 0.5, "visible": false, "blend": "multiply"}]
	var psd: PackedByteArray = Formats.psd(8, 6, parts, a.get_data())
	check("a PSD starts with its signature", psd.slice(0, 4).get_string_from_ascii() == "8BPS")
	var height := (psd[14] << 24) | (psd[15] << 16) | (psd[16] << 8) | psd[17]
	var width := (psd[18] << 24) | (psd[19] << 16) | (psd[20] << 8) | psd[21]
	check("and says the page's size", width == 8 and height == 6, "%dx%d" % [width, height])
	# After the header (26 bytes) and two empty sections' lengths (8): the
	# layer and mask section's length, the layer info's length, then the count.
	var layer_count := ((psd[42] << 8) | psd[43])
	check("and holds the layers (as a negative count)", layer_count == 0x10000 - 2, str(layer_count))
	DirAccess.make_dir_recursive_absolute("user://exports")
	var f := FileAccess.open("user://exports/test.psd", FileAccess.WRITE)
	f.store_buffer(psd)
	f.close()  # tests/check_formats.py opens it with Pillow

	var pages: Array[Image] = [a]
	var pdf := PdfWriter.write(pages, 300.0)
	# Read as text only up to the JPEG's first zero byte: the head as text,
	# the tail (the cross-reference table onwards, all text) on its own.
	var text := pdf.get_string_from_ascii()
	var end := pdf.slice(maxi(0, pdf.size() - 600))
	var after := end.size()
	while after > 0 and end[after - 1] != 0:
		after -= 1
	var tail := end.slice(after).get_string_from_ascii()
	check("a PDF starts and ends as one", text.begins_with("%PDF-1.4") and tail.strip_edges().ends_with("%%EOF"))
	check("one page, at its physical size", text.contains("/Count 1") and text.contains("/MediaBox [0 0 1.92 1.44]"))
	var xref_at := tail.rfind("startxref")
	var xref := tail.substr(xref_at + 10).strip_edges().get_slice("\n", 0).to_int()
	check("its cross-reference table is where it says", pdf.slice(xref, xref + 4).get_string_from_ascii() == "xref")


func _pages() -> void:
	var one := line(Vector2(0, 0), Vector2(100, 0), 5)
	var two := line(Vector2(0, 50), Vector2(100, 50), 5)
	var layer := func(strokes: Array) -> Dictionary:
		return {"title": "L", "visible": true, "kind": "vector", "strokes": strokes}
	var path := "user://pages.dgc"
	Document.save_pages(path, [{"page_size": Vector2(200, 300), "layers": [layer.call([one])], "extra": {}},
		{"page_size": Vector2(300, 200), "layers": [layer.call([one, two])], "extra": {}}])
	var doc := Document.load(path)
	check("a document keeps its pages", doc.get("pages", []).size() == 2)
	check("each with its own size and strokes", doc["pages"][1]["page_size"] == Vector2(300, 200)
			and doc["pages"][1]["layers"][0]["strokes"].size() == 2)
	check("and loads at its first page", doc["page_size"] == Vector2(200, 300) and doc["layers"][0]["strokes"].size() == 1)
	DirAccess.remove_absolute(path)


func _materials() -> void:
	var builtin := Materials.list("patterns")
	check("the built-in patterns are listed first", builtin.size() >= Materials.BUILTIN.size() and builtin[0]["name"] == "Dots" and builtin[0]["path"] == "")
	for name: String in Materials.BUILTIN:
		var tile := Materials.pattern(name)
		var inked := 0
		var clear := 0
		for y in tile.get_height():
			for x in tile.get_width():
				var alpha := tile.get_pixel(x, y).a
				inked += int(alpha > 0.9)
				clear += int(alpha == 0.0)
		check("pattern %s has ink and clear" % name, inked > 0 and clear > 0, "%d inked, %d clear" % [inked, clear])
	var tiles := Materials.tiled(Materials.pattern("Checks"), Vector2i(70, 40))
	check("a pattern tiles from its corner, cut at the edge", tiles.get_size() == Vector2i(70, 40) and tiles.get_pixel(34, 2) == tiles.get_pixel(2, 2) and tiles.get_pixel(18, 2) != tiles.get_pixel(2, 2))
	var img := Image.create(30, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color.RED)
	var first := Materials.save(img, "images", "Unit / test")
	var second := Materials.save(img, "images", "Unit / test")
	check("a material is kept as a PNG, a second of the same name beside it", first != "" and second != "" and first != second, "%s %s" % [first, second])
	var mine := Materials.list("images").filter(func(e: Dictionary) -> bool: return e["path"] in [first, second])
	check("both are listed", mine.size() == 2)
	check("and read back as kept", Materials.image(mine[0]).get_size() == Vector2i(30, 20))
	check("with a thumbnail", Materials.thumbnail(mine[0], "images") != null)
	for e: Dictionary in mine:
		Materials.remove(e)
	check("deleting removes them", Materials.list("images").filter(func(e: Dictionary) -> bool: return e["path"] in [first, second]).is_empty())
	check("a built-in pattern cannot be deleted", not Materials.remove(builtin[0]))


func _pose_models() -> void:
	# A 2 x 4 x 2 m box written out as a .glb by Godot itself, read back.
	var scene := Node3D.new()
	var m := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(2, 4, 2)
	m.mesh = box
	m.position = Vector3(5, 3, 0)
	scene.add_child(m)
	m.owner = scene
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	check("a test model can be made", doc.append_from_scene(scene, state) == OK)
	var bytes := doc.generate_buffer(state)
	scene.free()
	var got := PoseView.model_scene(bytes)
	check("a .glb is read as a scene", got != null)
	if got:
		var b := PoseView._bounds(got, Transform3D.IDENTITY)
		check("standing 1 m high on its base at the origin", absf(b.size.y - 1.0) < 0.01 and absf(b.position.y) < 0.01 and absf(b.get_center().x) < 0.01, str(b))
		got.free()
	check("what is not a model is refused", PoseView.model_scene("not a model".to_utf8_buffer()) == null)


func _pins() -> void:
	# A straight line has two control points (its ends); a pin makes a third,
	# it survives a move, and taking another point out keeps it on its sample.
	var line := Stroke.new()
	for i in 21:
		line.add_sample(Vector2(i * 10, 0), 1.0)
	check("a straight line has its two ends as control points", line.control_points(2.0).size() == 2)
	var pinned := line.with_pin(10)
	check("a pin adds a control point", Array(pinned.control_points(2.0)) == [0, 10, 20], str(pinned.control_points(2.0)))
	var moved := pinned.moved_point(pinned.control_points(2.0), 1, Vector2(0, 30))
	check("and stays one when moved", moved.pins.has(10) and moved.points[10].y > 20.0, str(moved.pins))
	var twice := moved.with_pin(15)
	var cut := twice.without_point(twice.control_points(2.0), 2)  # sample 15 out: the samples between 10 and 20 go
	check("taking a point out keeps the other pins on their samples", cut.pins.size() == 1 and cut.points[cut.pins[0]].is_equal_approx(moved.points[10]), str(cut.pins))


func _string_stabilizer() -> void:
	var st := Stabilizer.new()
	st.mode = "string"
	st.strength = 5.0  # a string of 20 screen px
	st.unit = 1.0
	var out := []
	for i in 41:
		out.append_array(st.push(Vector2(i * 5, 100), 1.0))
	var on_line := out.all(func(q: Array) -> bool: return absf((q[0] as Vector2).y - 100.0) < 0.001)
	check("the string keeps a straight line straight", on_line)
	check("and the ink trails the pen by the string's length", out.size() > 2 and absf(200.0 - (out[-1][0] as Vector2).x - 20.0) < 5.1, str(out[-1]))
	var tail := st.finish()
	check("lifted, it is reeled in to where the pen lifted", not tail.is_empty() and (tail[-1][0] as Vector2).is_equal_approx(Vector2(200, 100)), str(tail.back() if not tail.is_empty() else []))

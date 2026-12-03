extends SceneTree

## Checks the bounded layer viewports (Layer._area) through the app itself:
## masks, keys, export, PSD layers, save and reopen; and alone: onion,
## thumbnails. Runs the whole app in a window (viewports need a renderer),
## so give it a user dir of its own or it opens and saves real drawings:
##   XDG_DATA_HOME=/tmp/dc XDG_CONFIG_HOME=/tmp/dc godot --path . --resolution 1280x800 --script tests/bounded_layers.gd

const PAGE := Vector2(8000, 8000)
var m: Node

func _line(a: Vector2, b: Vector2, w := 20.0, c := Color.BLACK) -> Stroke:
	var s := Stroke.new()
	s.width = w
	s.color = c
	for i in 21:
		s.add_sample(a.lerp(b, i / 20.0), 1.0)
	return s

func _wait(n := 6) -> void:
	for i in n:
		await process_frame

func _put(layer: Layer, s: Stroke) -> void:
	layer.strokes.append(s)
	layer.index.add(s)
	layer.mark_dirty(s)

func _alpha(img: Image, p: Vector2) -> float:
	return img.get_pixelv(Vector2i(p)).a

func _check(name: String, ok: bool, detail := "") -> void:
	print("CHECK %s %s %s" % ["ok  " if ok else "FAIL", name, detail])

func _init() -> void:
	_go.call_deferred()

func _go() -> void:
	m = load("res://main.tscn").instantiate()
	root.add_child(m)
	await _wait(20)
	m._new_page(PAGE)
	await _wait(10)
	var a: Layer = m.current
	_put(a, _line(Vector2(6000, 6100), Vector2(6400, 6100)))
	_put(a, _line(Vector2(6000, 6300), Vector2(6400, 6300)))
	m._log_op("draw")
	await _wait(8)
	_check("area after drawing", a.area().position == Vector2i(5632, 5632), str(a.area()))
	# Export: the page whole, the strokes where they are.
	var page: Image = await m._render_page(true, false)
	_check("export size", page.get_size() == Vector2i(PAGE), str(page.get_size()))
	_check("export stroke in place", _alpha(page, Vector2(6200, 6100)) > 0.9 and _alpha(page, Vector2(6200, 6200)) < 0.1,
			"%.2f %.2f" % [_alpha(page, Vector2(6200, 6100)), _alpha(page, Vector2(6200, 6200))])
	var own: Image = m._layer_image(a)
	_check("layer image in place", own.get_size() == Vector2i(PAGE) and _alpha(own, Vector2(6200, 6300)) > 0.9 and _alpha(own, Vector2(100, 100)) < 0.1)
	# A mask over part of it, its own area elsewhere in part.
	m._add_mask()
	await _wait(4)
	var mk: Layer = a.mask
	_put(mk, _line(Vector2(6150, 6000), Vector2(6150, 6400), 120.0))
	m._toggle_mask_edit()
	await _wait(8)
	_check("mask area", mk.area().has_area(), str(mk.area()))
	page = await m._render_page(true, false)
	_check("mask hides under it", _alpha(page, Vector2(6150, 6100)) < 0.1 and _alpha(page, Vector2(6350, 6100)) > 0.9,
			"%.2f %.2f" % [_alpha(page, Vector2(6150, 6100)), _alpha(page, Vector2(6350, 6100))])
	var psd: Image = await m._masked_image(a)
	_check("psd layer masked in place", psd.get_size() == Vector2i(PAGE) and _alpha(psd, Vector2(6150, 6300)) < 0.1 and _alpha(psd, Vector2(6350, 6300)) > 0.9,
			"%s %.2f %.2f" % [psd.get_size(), _alpha(psd, Vector2(6150, 6300)), _alpha(psd, Vector2(6350, 6300))])
	# Keys: the sprite moved by its keys, the offset under it.
	a.keys = {0: {"x": -1000.0, "y": 0.0, "scale": 1.0, "turn": 0.0, "opacity": 1.0}}
	m._apply_layer_keys()
	await _wait(4)
	page = await m._render_page(true, false)
	_check("keys move the layer", _alpha(page, Vector2(5350, 6100)) > 0.9 and _alpha(page, Vector2(6350, 6100)) < 0.1,
			"%.2f %.2f" % [_alpha(page, Vector2(5350, 6100)), _alpha(page, Vector2(6350, 6100))])
	a.keys = {}
	m._apply_layer_keys()
	# Save, reopen: the layers come back in place.
	m._autosave()
	var path: String = m.doc_path
	m._clear_canvas()
	m.doc_pages = []
	m._load_document(path)
	m._refresh_layers()
	await _wait(12)
	var b: Layer = m.layers[0]
	_check("reopened area", b.area() == a.area() or b.area().position == Vector2i(5632, 5632), str(b.area()))
	page = await m._render_page(true, false)
	_check("reopened in place, masked", _alpha(page, Vector2(6350, 6100)) > 0.9 and _alpha(page, Vector2(6150, 6100)) < 0.1 and _alpha(page, Vector2(6200, 6200)) < 0.1,
			"%.2f %.2f" % [_alpha(page, Vector2(6350, 6100)), _alpha(page, Vector2(6150, 6100))])
	# The list's thumbnail: the layer where it lies on the page.
	var thumbs: Array = m.layer_panel.find_children("*", "LayerThumb", true, false)
	_check("thumbnails are LayerThumb", not thumbs.is_empty(), str(thumbs.size()))
	var fat := Layer.new("fat", PAGE)
	fat.attach(m, m)
	_put(fat, _line(Vector2(6000, 6200), Vector2(6400, 6200), 400.0))
	for i in 8:
		await process_frame
		fat.flush()
	b = fat
	var vp := SubViewport.new()
	vp.size = Vector2i(100, 100)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var t := LayerThumb.new()
	t.size = Vector2(100, 100)
	vp.add_child(t)
	t.show_layer(b)
	root.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var ti := vp.get_texture().get_image()
	var corner := 0.0
	for y in range(74, 80):
		for x in range(74, 81):
			corner = maxf(corner, ti.get_pixel(x, y).a)
	_check("thumbnail draws its corner", corner > 0.2 and ti.get_pixel(10, 10).a < 0.05, "%.2f" % corner)
	# Onion layers, as main makes them: its shader, set_strokes.
	var o := Layer.new("onion", PAGE)
	o.attach(m, m.onion_node if m.onion_node else m)
	var om := ShaderMaterial.new()
	om.shader = Shader.new()
	om.shader.code = m.ONION_SHADER
	om.set_shader_parameter("tint", Color(1, 0, 0, 0.5))
	o.sprite.material = om
	var list: Array[Stroke] = [_line(Vector2(7000, 7000), Vector2(7400, 7000))]
	o.set_strokes(list)
	for i in 8:
		await process_frame
		o.flush()
	_check("onion keeps its tint material", o.sprite.material == om)
	var ov := SubViewport.new()
	ov.size = Vector2i(600, 200)
	ov.transparent_bg = true
	ov.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ov.add_child(Node2D.new())
	root.add_child(ov)
	ov.canvas_transform = Transform2D(0.0, Vector2(-6900, -6900))
	var osp := Sprite2D.new()
	osp.centered = false
	osp.texture = o.ink.get_texture()
	osp.offset = o.sprite.offset
	osp.material = om
	ov.add_child(osp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var oi := ov.get_texture().get_image()
	var c := oi.get_pixel(300, 100)
	_check("onion drawn in place, tinted", c.a > 0.3 and c.r > c.a * 0.9 and c.g < 0.05, str(c))  # read back premultiplied
	quit()

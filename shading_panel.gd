class_name ShadingPanel
extends Control

## Shading assist: drag the sun (light position) and ring (reach) on the drawing; the page still navigates.
## Apply leaves a separate layer above the flats, re-lit when reopened (see main.gd).

## `config`: light and reach (page px), width (px), soft (0..1), highlight, tinted.
signal chosen(config: Dictionary, apart: bool)
signal closed

const SUN := 16.0  # dp
const GRAB := 26.0  # dp, how near a handle a press takes it
const PREVIEW_SIDE := 900  # px, the picture worked on while something is being moved
const SETTLE_MS := 200  # still this long, the preview is worked out whole, as Apply will
## The preview's layers, as their blend modes will have them, clipped to the flat colours.
const MULTIPLY := "shader_type canvas_item;\nrender_mode blend_mul;\nuniform sampler2D flat_tex : filter_linear_mipmap;\nvoid fragment() { vec4 t = texture(TEXTURE, UV); float a = t.a * texture(flat_tex, UV).a; COLOR = vec4(mix(vec3(1.0), t.rgb, a), 1.0); }"
const NORMAL := "shader_type canvas_item;\nuniform sampler2D flat_tex : filter_linear_mipmap;\nvoid fragment() { vec4 t = texture(TEXTURE, UV); COLOR = vec4(t.rgb, t.a * texture(flat_tex, UV).a); }"
const SCREEN := "shader_type canvas_item;\nrender_mode blend_premul_alpha;\nuniform sampler2D flat_tex : filter_linear_mipmap;\nvoid fragment() { vec4 t = texture(TEXTURE, UV); float a = t.a * texture(flat_tex, UV).a; COLOR = vec4(t.rgb * a, a * dot(t.rgb, vec3(0.3333))); }"

var _light := Vector2.ZERO  # page px
var _reach := 100.0
var _view: CanvasView
var _on_page: Callable  # whether a screen point is the page's, not a bar's or a dock's
var _scale := 1.0
var _panel: PanelContainer
var _width: ValueSlider
var _soft: ValueSlider
var _highlight: CheckButton
var _tinted: CheckButton
var _apart: CheckButton  # a new layer, the shading already there left as it is
var _drag := ""  # "sun" or "ring" while a handle is held

var _flat: Image  # the flat colours, whole
var _flat_tex: ImageTexture
var _small: Image  # and scaled down
var _k := 1.0  # small px per page px
var _page := Vector2.ONE
var _shadow: Sprite2D
var _shine: Sprite2D
var _quick := {}  # the running small preview: {ids, size, tinted, change}
var _whole := {}  # and the whole one
var _change := 0  # counts what was changed
var _changed_ms := 0
var _quick_of := -1  # the change each was last started for
var _whole_of := -1
var _shown_whole := -1  # the change whose whole preview is on screen


## `flat`: the whole page of the layer shaded, `under` its sprite on the page, `drawn` the
## part of it drawn on.
func open(ui_scale: float, view: CanvasView, on_page: Callable, under: Node, flat: Image, drawn: Rect2, config: Dictionary) -> void:
	_view = view
	_on_page = on_page
	view.changed.connect(queue_redraw)  # the handles stay on their spot of the page
	_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_k = minf(1.0, float(PREVIEW_SIDE) / maxi(flat.get_width(), flat.get_height()))
	_flat = flat
	_page = Vector2(flat.get_size())
	var clip := flat.duplicate() as Image
	clip.generate_mipmaps()
	_flat_tex = ImageTexture.create_from_image(clip)
	_small = flat.duplicate()
	_small.resize(maxi(1, roundi(flat.get_width() * _k)), maxi(1, roundi(flat.get_height() * _k)), Image.INTERPOLATE_NEAREST)  # the flats stay flat
	_shine = _preview_sprite(under)
	_shadow = _preview_sprite(under)
	# A lamp not set yet stands top left of what is drawn, kept on screen.
	var corner := view.transform * (drawn.position + drawn.size * Vector2(0.1, 0.1))
	_light = config.get("light", view.to_page(corner.clamp(size * 0.1, size * 0.8)))
	_reach = config.get("reach", maxf(drawn.size.length() * 0.8, 60.0))

	_panel = PanelContainer.new()
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 260 * ui_scale
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Shading assist"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var hint := Label.new()
	hint.text = "Drag the sun to where the light comes from, and its ring to how far it reaches. Elsewhere the page moves as usual"
	hint.theme_type_variation = "Caption"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	_width = _slider("Shadow width", " px", 4.0, 300.0, config.get("width", 40.0), "Shade_width", box)
	_soft = _slider("Soft edge", "%", 0.0, 100.0, config.get("soft", 0.0) * 100.0, "Shade_soft", box)
	_highlight = _check("Highlights on the lit side too", config.get("highlight", false), "Shade_highlight", box)
	_tinted = _check("Each colour's own shadow (not one violet)", config.get("tinted", false), "Shade_tinted", box)
	var again := config.has("source")  # there is a shading to light again, or to keep
	_apart = _check("On a new layer, keep the previous shading" if again else "On a new layer (the colours are not touched)", not again, "Shade_apart", box)
	_apart.disabled = not again  # the first shading is always a layer of its own
	# CSP 4.0's shading assist presets.
	var presets := HBoxContainer.new()
	box.add_child(presets)
	for p in [["Cel", 40.0, 0.0, false, false], ["Anime", 30.0, 0.0, true, true], ["Soft", 80.0, 60.0, true, true]]:
		var pb := _button(p[0], "Shade_preset_" + String(p[0]).to_lower(), presets)
		pb.pressed.connect(func() -> void:
			_width.value = p[1]
			_soft.value = p[2]
			_highlight.button_pressed = p[3]
			_tinted.button_pressed = p[4]
			_touch())
	var row := HBoxContainer.new()
	box.add_child(row)
	var cancel := _button("Cancel", "Shade_cancel", row)
	cancel.icon = UiTheme.icon("x")
	cancel.pressed.connect(close)
	var apply := _button("Apply", "Shade_apply", row)
	apply.icon = UiTheme.icon("check")
	apply.pressed.connect(_apply)
	await get_tree().process_frame
	_panel.reset_size()
	_panel.position = (size - _panel.size - Vector2.ONE * 12.0 * ui_scale).max(Vector2.ZERO)  # a corner: the picture stays in sight


func _slider(label: String, suffix: String, lo: float, hi: float, v: float, ui_name: String, box: Control) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = label
	s.suffix = suffix
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.default_value = v
	s.custom_minimum_size.y = 34 * _scale
	s.set_meta("ui_name", ui_name)
	s.value_changed.connect(func(_v: float) -> void: _touch())
	box.add_child(s)
	return s


func _check(text: String, on: bool, ui_name: String, box: Control) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.set_meta("ui_name", ui_name)
	c.toggled.connect(func(_on: bool) -> void: _touch())
	box.add_child(c)
	return c


func _button(text: String, ui_name: String, row: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("ui_name", ui_name)
	row.add_child(b)
	return b


## A picture laid just over `under`, so the line art above stays above.
func _preview_sprite(under: Node) -> Sprite2D:
	var s := Sprite2D.new()
	s.centered = false
	s.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	s.material = ShaderMaterial.new()
	under.get_parent().add_child(s)
	under.get_parent().move_child(s, under.get_index() + 1)  # added last, drawn first: the shadow under the highlights
	return s


## The shading jobs of `img`, whose pixels are `k` per page pixel: the shadow, and the
## highlights if asked for. main.gd runs the same on the whole page.
static func jobs_for(img: Image, k: float, config: Dictionary) -> Array:
	var at: Vector2 = config["light"] * k
	var width: float = config["width"] * k
	var soft: float = width * config["soft"]
	var reach: float = config["reach"] * k
	var tinted: bool = config["tinted"]
	var c := Color(0.62, 0.58, 0.78)  # a cool violet, multiplied: shadow that keeps the colour under it
	var ids := [Jobs.start("shade", img.get_data(), img.get_width(), img.get_height(),
			PackedFloat32Array([at.x, at.y, width, soft, c.r, c.g, c.b, 1.0 if tinted else 0.0, reach]))]
	if config["highlight"]:  # the lit edge: narrower, towards the light
		ids.append(Jobs.start("shade", img.get_data(), img.get_width(), img.get_height(),
				PackedFloat32Array([at.x, at.y, width * 0.5, soft * 0.5, 1.0, 0.97, 0.9, 2.0 if tinted else 3.0, reach])))
	return ids


func config() -> Dictionary:
	return {"light": _light, "reach": _reach, "width": _width.value, "soft": _soft.value / 100.0,
			"highlight": _highlight.button_pressed, "tinted": _tinted.button_pressed}


func _touch() -> void:
	_change += 1
	_changed_ms = Time.get_ticks_msec()


## The preview follows the lamp on the small picture, one job at a time, and once things
## are still it is worked out on the whole page, pixel for pixel what Apply will lay.
func _process(_delta: float) -> void:
	if not _width:
		return
	_quick = _collect(_quick, false)
	_whole = _collect(_whole, true)
	if _quick.is_empty() and _quick_of != _change:
		_quick_of = _change
		_quick = {"ids": jobs_for(_small, _k, config()), "size": _small.get_size(), "tinted": _tinted.button_pressed, "change": _change}
	if _whole.is_empty() and _whole_of != _change and _drag == "" and Time.get_ticks_msec() - _changed_ms >= SETTLE_MS:
		_whole_of = _change
		_whole = {"ids": jobs_for(_flat, 1.0, config()), "size": _flat.get_size(), "tinted": _tinted.button_pressed, "change": _change}


## Shows a preview that has finished, unless it is of no use any more: {} once taken.
func _collect(job: Dictionary, whole: bool) -> Dictionary:
	if job.is_empty() or not job["ids"].all(func(id: int) -> bool: return Jobs.done(id)):
		return job
	var got: Array = job["ids"].map(func(id: int) -> PackedByteArray: return Jobs.take(id))
	if (whole and job["change"] != _change) or (not whole and _shown_whole == _change):
		return {}  # moved on since, or the whole one is already up
	if whole:
		_shown_whole = _change
	_show(_shadow, got[0], job["size"], NORMAL if job["tinted"] else MULTIPLY)
	_shine.visible = got.size() > 1
	if got.size() > 1:
		_show(_shine, got[1], job["size"], SCREEN)
	return {}


func _show(sprite: Sprite2D, rgba: PackedByteArray, px: Vector2i, code: String) -> void:
	if rgba.size() != px.x * px.y * 4:
		return
	var img := Image.create_from_data(px.x, px.y, false, Image.FORMAT_RGBA8, rgba)
	img.generate_mipmaps()  # no shimmer with the page zoomed out
	sprite.texture = ImageTexture.create_from_image(img)
	sprite.scale = _page / Vector2(px)
	var m := sprite.material as ShaderMaterial
	if m.shader == null or m.shader.code != code:
		m.shader = Shader.new()
		m.shader.code = code
	m.set_shader_parameter("flat_tex", _flat_tex)


func _draw() -> void:
	if not _view:
		return
	var at := _view.transform * _light
	var r := _reach * _view.zoom
	var line := 2.0 * _scale
	draw_arc(at, r, 0.0, TAU, 128, Color(0, 0, 0, 0.5), line * 2.0, true)
	draw_arc(at, r, 0.0, TAU, 128, Color(1.0, 0.82, 0.2), line, true)
	var knob := _knob()
	draw_circle(knob, SUN * 0.6 * _scale, Color(0, 0, 0, 0.5))
	draw_circle(knob, SUN * 0.45 * _scale, Color(1.0, 0.82, 0.2))
	draw_circle(at, SUN * _scale * 0.8, Color(0, 0, 0, 0.5))
	draw_circle(at, SUN * _scale * 0.65, Color(1.0, 0.85, 0.25))
	for i in 8:
		var way := Vector2.from_angle(TAU * i / 8.0) * SUN * _scale
		draw_line(at + way, at + way * 1.5, Color(1.0, 0.82, 0.2), line * 1.5, true)


## The ring's handle: on the side towards the middle of the screen, where it can be reached.
func _knob() -> Vector2:
	var at := _view.transform * _light
	var way := size * 0.5 - at
	return at + (way.normalized() if way.length() > 1.0 else Vector2.RIGHT) * _reach * _view.zoom


## The handle at screen point `p`: "sun", "ring" (the ring itself or its knob) or "".
func _handle(p: Vector2) -> String:
	if not _view:
		return ""
	var d := p.distance_to(_view.transform * _light)
	if d <= GRAB * _scale:
		return "sun"
	var on_ring := absf(d - _reach * _view.zoom) < GRAB * _scale or p.distance_to(_knob()) < GRAB * _scale
	return "ring" if on_ring else ""


## Whether a press at `p` is this tool's, not the page's.
func covers(p: Vector2) -> bool:
	return (_panel != null and _panel.get_global_rect().has_point(p)) or _handle(p) != ""


## Off the handles the page is left alone to be moved; the bars stay out of reach as
## under any other panel.
func _has_point(p: Vector2) -> bool:
	return _handle(p) != "" or (_on_page.is_valid() and not _on_page.call(p))


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_drag = _handle(e.position) if e.pressed else ""
	elif e is InputEventMouseMotion and _drag != "":
		_move_to(e.position)


func _move_to(screen: Vector2) -> void:
	if _drag == "ring":
		_reach = maxf(screen.distance_to(_view.transform * _light) / _view.zoom, 10.0)
	else:
		_light = _view.to_page(screen)
	_touch()
	queue_redraw()


func _apply() -> void:
	var picked := config()
	var apart := _apart.button_pressed
	close()
	chosen.emit(picked, apart)


func close() -> void:
	for job: Dictionary in [_quick, _whole]:
		for id: int in job.get("ids", []):
			JobDrop.job(id)
	_quick = {}
	_whole = {}
	_width = null  # nothing more is started while it goes
	_shadow.queue_free()
	_shine.queue_free()
	closed.emit()
	queue_free()

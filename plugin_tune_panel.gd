class_name PluginTunePanel
extends Control

## A plugin's result set right before it is kept: shown on the layer in its place while its
## settings are moved (how far Flat colours closes gaps, how much of a cleaned picture is taken,
## how tight a cut-out's edge is), then kept as the plugin would have laid it, or dropped.

signal kept(result: Image)
signal closed

const SHADER := """
shader_type canvas_item;
uniform int mode = 0;  // 0 as it is, 1 mixed with the original, 2 its alpha remapped
uniform sampler2D original : filter_linear;
uniform float amount = 1.0;
uniform float lo = 0.0;
uniform float hi = 1.0;
void fragment() {
	vec4 got = texture(TEXTURE, UV);
	if (mode == 1) {
		got = mix(texture(original, UV), got, amount);
	} else if (mode == 2) {
		got.a = clamp((got.a - lo) / max(hi - lo, 0.0001), 0.0, 1.0);
	}
	COLOR = got;
}
"""

var engine := ""
var layer: Layer
var at := Vector2i.ZERO
var _original: Image
var _result: Image
var _flats_gap := 6
var _flats_job := 0
var _flats_dirty := false
var _sprite: Sprite2D
var _material: ShaderMaterial
var _panel: PanelContainer
var _amount: ValueSlider
var _edge: ValueSlider
var _soft: ValueSlider
var _gap: ValueSlider
var _busy: Label
var _keep_button: Button
var _baking := false


func open(ui_scale: float, title: String, of_engine: String, source: Layer, place: Vector2i, original: Image, result: Image, gap := 6) -> void:
	engine = of_engine
	layer = source
	at = place
	_original = original
	_result = result
	_flats_gap = gap
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page stays in sight beside it
	_panel = PanelContainer.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 340 * ui_scale
	box.add_theme_constant_override("separation", roundi(8 * ui_scale))
	_panel.add_child(box)
	var head := Label.new()
	head.text = title
	head.theme_type_variation = "Heading"
	box.add_child(head)
	var note := Label.new()
	note.add_theme_color_override("font_color", UiTheme.DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(note)
	match engine:
		"flats":
			note.text = "Each area closed by the lines gets a colour of its own, on a layer of its own. The colours are only placeholders: pick an area with the bucket or the magic wand to give it its real colour. Close gaps joins breaks in the lines, so a colour stays in its shape."
			_gap = _slider(box, "Close gaps", 0.0, 30.0, float(gap), " px", "Tune_gap", ui_scale)
			_gap.value_changed.connect(func(_v: float) -> void: _flats_dirty = true)
		"tiled_image":
			note.text = "The cleaned picture goes on a new layer over this one, which is then hidden."
			_amount = _slider(box, "Strength", 0.0, 100.0, 100.0, "%", "Tune_strength", ui_scale)
			_amount.value_changed.connect(func(_v: float) -> void: _restyle())
		"matte":
			note.text = "The cut-out goes on a new layer over this one, which is then hidden."
			_edge = _slider(box, "Keep more of the edge", -100.0, 100.0, 0.0, "", "Tune_edge", ui_scale)
			_soft = _slider(box, "Soft edge", 0.0, 100.0, 100.0, "%", "Tune_soft", ui_scale)
			for s: ValueSlider in [_edge, _soft]:
				s.value_changed.connect(func(_v: float) -> void: _restyle())
	_busy = Label.new()
	_busy.theme_type_variation = "Hint"
	_busy.add_theme_color_override("font_color", UiTheme.ACCENT)
	_busy.custom_minimum_size.y = UiTheme.font_px(12.0, ui_scale) * 1.6
	box.add_child(_busy)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(row)
	for pair in [["Cancel", close, "Tune_cancel", "DialogButton"], ["Keep", _keep, "Tune_keep", "PrimaryButton"]]:
		var b := Button.new()
		b.text = pair[0]
		b.theme_type_variation = pair[3]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 40 * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(pair[1])
		row.add_child(b)
		if pair[2] == "Tune_keep":
			_keep_button = b
	_show()
	await get_tree().process_frame
	_panel.reset_size()
	UiTheme.place(self, _panel)


## Lines on paper (a scan, a dropped picture) rather than on clear: colours laid under them would
## not show. Mostly opaque counts; a soft or clear rim round a placed picture is common.
static func is_scan(img: Image) -> bool:
	var data := img.get_data()
	var count := 0
	var solid := 0
	for i in range(3, data.size(), 4 * 97):
		count += 1
		if data[i] > 240:
			solid += 1
	return count > 0 and solid > count * 0.9


func covers(screen: Vector2) -> bool:
	return _panel != null and _panel.get_global_rect().has_point(screen)


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _process(_delta: float) -> void:
	if _flats_job != 0 and Upscale.done(_flats_job):
		var data: PackedByteArray = Upscale.take(_flats_job)
		_flats_job = 0
		if data.size() == _original.get_width() * _original.get_height() * 4:
			_result = Image.create_from_data(_original.get_width(), _original.get_height(), false, Image.FORMAT_RGBA8, data)
			_show()
	if _flats_dirty and _flats_job == 0:
		_flats_dirty = false
		_flats_gap = int(_gap.value)
		_flats_job = Upscale.start_flats(_original.get_data(), _original.get_width(), _original.get_height(), _flats_gap)
	_hide_layer()
	var working := _flats_job != 0 or _flats_dirty
	_busy.text = "Working..." if working else ""
	_keep_button.disabled = working or _baking


## The result in the layer's place: over the lines for flats (multiplied onto a scan), in the
## layer's stead for a cleaned picture or a cut-out.
func _show() -> void:
	if not is_instance_valid(layer.sprite):
		return
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.centered = false
		_sprite.position = Vector2(at) - layer.sprite.position  # a layer kept to its area has its sprite there
		if engine == "flats":
			if not is_scan(_original):
				_sprite.show_behind_parent = true  # lines on clear: the colours under them
			else:
				var mul := Shader.new()  # a scan: the colours multiplied onto it, the clear parts as white
				mul.code = "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tCOLOR = vec4(mix(vec3(1.0), c.rgb, c.a), 1.0);\n}\n"
				var mat := ShaderMaterial.new()
				mat.shader = mul
				_sprite.material = mat
		else:
			var shader := Shader.new()
			shader.code = SHADER
			_material = ShaderMaterial.new()
			_material.shader = shader
			_material.set_shader_parameter("original", ImageTexture.create_from_image(_original))
			_sprite.material = _material
		layer.sprite.add_child(_sprite)
	_sprite.texture = ImageTexture.create_from_image(_result)
	_restyle()


## A cleaned picture or a cut-out shows in the layer's stead: the layer and its sharp copy (which
## the layer brings back on every repaint) kept see-through, and the result over them.
func _hide_layer() -> void:
	if engine == "flats" or _sprite == null or not is_instance_valid(layer.sprite):
		return
	layer.sprite.self_modulate = Color(0, 0, 0, 0)  # colour too: the layer's premultiplied blend still adds it at no alpha
	if is_instance_valid(layer.sharp_sprite):
		layer.sharp_sprite.self_modulate = Color(0, 0, 0, 0)
	if _sprite.get_index() != layer.sprite.get_child_count() - 1:
		layer.sprite.move_child(_sprite, -1)


func _restyle() -> void:
	if _material == null:
		return
	match engine:
		"tiled_image":
			_material.set_shader_parameter("mode", 1)
			_material.set_shader_parameter("amount", _amount.value / 100.0)
		"matte":
			var w := 0.5 * _soft.value / 100.0
			var c := 0.5 - _edge.value / 100.0 * 0.45  # more kept: the cut made lower in the alpha
			_material.set_shader_parameter("mode", 2)
			_material.set_shader_parameter("lo", c - w)
			_material.set_shader_parameter("hi", c + w)
		_:
			_material.set_shader_parameter("mode", 0)


func _untouched() -> bool:
	match engine:
		"tiled_image":
			return _amount.value >= 100.0
		"matte":
			return _edge.value == 0.0 and _soft.value >= 100.0
	return true


## What is kept: the result as set, worked out at its full size the way the preview draws it.
func _keep() -> void:
	if _flats_job != 0 or _baking:
		return
	if _untouched():
		_finish(_result)
		return
	_baking = true
	var vp := SubViewport.new()
	vp.size = _result.get_size()
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var pic := Sprite2D.new()  # the same shader as the preview, at the result's own size
	pic.centered = false
	pic.texture = ImageTexture.create_from_image(_result)
	pic.material = _material
	vp.add_child(pic)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	img.convert(Image.FORMAT_RGBA8)
	vp.queue_free()
	_baking = false
	_finish(img)


func _finish(img: Image) -> void:
	_unshow()
	kept.emit(img)
	closed.emit()
	queue_free()


func close() -> void:
	if _flats_job != 0:
		JobDrop.model(_flats_job)
		_flats_job = 0
	_unshow()
	closed.emit()
	queue_free()


func _unshow() -> void:
	if _sprite:
		_sprite.queue_free()
		_sprite = null
	if is_instance_valid(layer.sprite):
		layer.sprite.self_modulate = Color.WHITE
	if is_instance_valid(layer.sharp_sprite):
		layer.sharp_sprite.self_modulate = Color.WHITE


func _slider(box: Control, label: String, lo: float, hi: float, v: float, suffix: String, ui_name: String, ui_scale: float) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = label
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.suffix = suffix
	s.custom_minimum_size.y = 34 * ui_scale
	s.set_meta("ui_name", ui_name)
	box.add_child(s)
	return s

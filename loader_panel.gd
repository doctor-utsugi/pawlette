class_name LoaderPanel
extends Control

## "Submit as Pawlette loader": the art moved and zoomed under the launch window's square,
## the launch window beside it as it will look. Gives the cut picture; main.gd saves it.

signal submitted(picture: Image)
signal closed

const SIDE := 920  # pixels a loader picture has, each way
const PREVIEW_MAX := 2048
const BACK := Color("#1b1c22")
const DESK := Color("#24252d")
const LINE := Color("#32343f")
const INK := Color("#eceef5")
const FAINT := Color("#aeb2c4")


## The whole picture, the square that is kept lit in the middle.
class Stage:
	extends Control

	signal moved(by: Vector2)  # in frame widths
	signal zoomed(factor: float, at: Vector2)  # `at` in frame widths from the frame's corner

	var texture: Texture2D
	var region := Rect2()  # what the frame shows, in the texture's pixels

	func frame() -> Rect2:
		var side := maxf(1.0, minf(size.x, size.y - size.y * 0.12) * 0.8)
		return Rect2(((size - Vector2(side, side)) * Vector2(0.5, 0.42)).round(), Vector2(side, side))

	func _draw() -> void:
		var f := frame()
		draw_rect(Rect2(Vector2.ZERO, size), LoaderPanel.DESK)
		var k := f.size.x / maxf(1.0, region.size.x)
		var whole := Rect2(f.position - region.position * k, texture.get_size() * k)
		draw_rect(whole, Color.WHITE)
		draw_texture_rect(texture, whole, false)
		var dim := Color(0.055, 0.06, 0.08, 0.68)
		draw_rect(Rect2(0, 0, size.x, f.position.y), dim)
		draw_rect(Rect2(0, f.end.y, size.x, size.y - f.end.y), dim)
		draw_rect(Rect2(0, f.position.y, f.position.x, f.size.y), dim)
		draw_rect(Rect2(f.end.x, f.position.y, size.x - f.end.x, f.size.y), dim)
		for i in [1, 2]:  # thirds, to compose by
			var x: float = f.position.x + f.size.x * i / 3.0
			var y: float = f.position.y + f.size.y * i / 3.0
			draw_line(Vector2(x, f.position.y), Vector2(x, f.end.y), Color(1, 1, 1, 0.22))
			draw_line(Vector2(f.position.x, y), Vector2(f.end.x, y), Color(1, 1, 1, 0.22))
		draw_rect(f, Color("#ff6fa8"), false, 2.0)

	func _gui_input(e: InputEvent) -> void:
		var f := frame()
		if e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE):
			moved.emit(e.relative / f.size.x)
		elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoomed.emit(1.1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1, (e.position - f.position) / f.size.x)
		accept_event()


var _picture: Image
var _stage := Stage.new()
var _slider := HSlider.new()
var _percent: Label
var _soft: Label
var _shown := AtlasTexture.new()  # what the preview's launch window shows
var _full := 0.0  # the picture's shorter side
var _zoom := 1.0
var _origin := Vector2.ZERO
var _unit := 1.0


func open(picture: Image, ui_scale: float) -> void:
	_picture = picture
	_unit = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_full = minf(picture.get_width(), picture.get_height())
	var shown := picture
	var longest := maxi(picture.get_width(), picture.get_height())
	if longest > PREVIEW_MAX:  # a tablet's textures have a limit
		shown = picture.duplicate()
		shown.resize(picture.get_width() * PREVIEW_MAX / longest, picture.get_height() * PREVIEW_MAX / longest, Image.INTERPOLATE_BILINEAR)
	_stage.texture = ImageTexture.create_from_image(shown)
	_shown.atlas = _stage.texture

	var back := ColorRect.new()
	back.color = BACK
	back.size = size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var whole := VBoxContainer.new()
	whole.size = size
	whole.add_theme_constant_override("separation", 0)
	add_child(whole)

	var header := _padded(whole, 16, 10)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", roundi(10 * _unit))
	header.add_child(top)
	_label("Submit as Pawlette loader", top, INK, "Heading").size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button("Cancel", "Loader_cancel", top, LINE).pressed.connect(close)
	_button("Save and continue", "Loader_submit", top, Color("#3563e0")).pressed.connect(_submit)

	var tall := size.x < size.y  # the preview goes under the stage
	var body: BoxContainer = VBoxContainer.new() if tall else HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	whole.add_child(body)

	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 0)
	body.add_child(left)
	_stage.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_stage.set_meta("ui_name", "Loader_frame")
	_stage.moved.connect(_move)
	_stage.zoomed.connect(func(factor: float, at: Vector2) -> void: _set_zoom(_zoom * factor, at))
	left.add_child(_stage)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", roundi(10 * _unit))
	_padded(left, 16, 10).add_child(bar)
	_button("Fill", "Loader_fill", bar, LINE).pressed.connect(_reset)
	_button("Centre", "Loader_centre", bar, LINE).pressed.connect(_centre)
	_slider.min_value = 1.0
	_slider.max_value = maxf(4.0, _full / SIDE)
	_slider.step = 0.001
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.set_meta("ui_name", "Loader_zoom")
	_slider.value_changed.connect(func(v: float) -> void: _set_zoom(v, Vector2(0.5, 0.5)))
	bar.add_child(_slider)
	_percent = _label("", bar, FAINT)

	var side := _padded(body, 20, 20)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(12 * _unit))
	side.add_child(column)
	_label("AS PAWLETTE STARTS", column, FAINT, "Caption")
	var wide := minf(480 * _unit, size.x * (0.9 if tall else 0.38))
	var k := wide / Launcher.SIZE.x
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(Launcher.SIZE) * k
	holder.clip_contents = true
	column.add_child(holder)
	var launcher := Launcher.new()
	launcher.preview = _shown
	holder.add_child(launcher)
	launcher.scale = Vector2(k, k)
	launcher.bar.value = 0.6
	_ignore_pointer(launcher)
	var words := _label("Drag your art under the frame. The wheel zooms where the pointer is.", column, FAINT)
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	words.custom_minimum_size.x = wide
	_soft = _label("", column, Color("#ffb86b"))
	_soft.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_soft.custom_minimum_size.x = wide
	_reset()
	_stage.resized.connect(_update)


func _ignore_pointer(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_pointer(child)


func _padded(box: Control, x: float, y: float) -> MarginContainer:
	var pad := MarginContainer.new()
	for side: Array in [["left", x], ["right", x], ["top", y], ["bottom", y]]:
		pad.add_theme_constant_override("margin_" + side[0], roundi(side[1] * _unit))
	box.add_child(pad)
	return pad


func _label(text: String, box: Control, color: Color, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.add_theme_color_override("font_color", color)
	box.add_child(l)
	return l


func _button(text: String, ui_name: String, box: Control, fill: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(72, 40) * _unit
	var skin := StyleBoxFlat.new()
	skin.bg_color = fill
	skin.set_corner_radius_all(roundi(10 * _unit))
	skin.content_margin_left = 16 * _unit
	skin.content_margin_right = 16 * _unit
	for state in ["normal", "hover", "pressed"]:
		var shade: StyleBoxFlat = skin.duplicate()
		shade.bg_color = fill if state == "normal" else fill.lightened(0.1)
		b.add_theme_stylebox_override(state, shade)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	b.set_meta("ui_name", ui_name)
	box.add_child(b)
	return b


func _crop() -> float:
	return _full / _zoom


## The whole of the shorter side, centred.
func _reset() -> void:
	_zoom = 1.0
	_slider.set_value_no_signal(1.0)
	_centre()


func _centre() -> void:
	_origin = (Vector2(_picture.get_size()) - Vector2(_crop(), _crop())) / 2.0
	_update()


## `by` is in frame widths.
func _move(by: Vector2) -> void:
	_origin -= by * _crop()
	_update()


## `at` stays where it is in the frame, in frame widths.
func _set_zoom(zoom: float, at: Vector2) -> void:
	var held := _origin + at * _crop()
	_zoom = clampf(zoom, 1.0, _slider.max_value)
	_origin = held - at * _crop()
	_slider.set_value_no_signal(_zoom)
	_update()


func _update() -> void:
	var crop := _crop()
	_origin = _origin.clamp(Vector2.ZERO, Vector2(_picture.get_size()) - Vector2(crop, crop))
	var to_shown := _stage.texture.get_width() / float(_picture.get_width())
	_stage.region = Rect2(_origin * to_shown, Vector2(crop, crop) * to_shown)
	_shown.region = _stage.region
	_percent.text = "%d%%" % roundi(_zoom * 100.0)
	_soft.text = "It will look soft: this part has fewer than %d pixels." % SIDE if crop < SIDE - 0.5 else ""
	_stage.queue_redraw()


func _submit() -> void:
	var crop := floori(_crop())
	var cut := _picture.get_region(Rect2i(Vector2i(_origin), Vector2i(crop, crop)))
	cut.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	submitted.emit(cut)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

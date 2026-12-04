class_name LoaderPanel
extends Control

## "Submit as Pawlette loader": the drawing framed in the launch window's square, moved by
## dragging and zoomed by the wheel or the slider. Gives the cut picture; main.gd saves it.

signal submitted(picture: Image)
signal closed

const SIDE := 920  # pixels a loader picture has, each way
const PREVIEW_MAX := 2048


class Square:
	extends Control

	signal moved(by: Vector2)
	signal zoomed(factor: float, at: Vector2)

	var texture: Texture2D
	var region := Rect2()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
		draw_texture_rect_region(texture, Rect2(Vector2.ZERO, size), region)

	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			moved.emit(e.relative / size.x)
		elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			zoomed.emit(1.1 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.1, e.position / size.x)
		accept_event()


var _picture: Image
var _frame := Square.new()
var _slider := HSlider.new()
var _soft: Label
var _full := 0.0  # the picture's shorter side
var _zoom := 1.0
var _origin := Vector2.ZERO


func open(picture: Image, ui_scale: float) -> void:
	_picture = picture
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	_full = minf(picture.get_width(), picture.get_height())
	_origin = (Vector2(picture.get_size()) - Vector2(_full, _full)) / 2.0
	var shown := picture
	var longest := maxi(picture.get_width(), picture.get_height())
	if longest > PREVIEW_MAX:  # a tablet's textures have a limit
		shown = picture.duplicate()
		shown.resize(picture.get_width() * PREVIEW_MAX / longest, picture.get_height() * PREVIEW_MAX / longest, Image.INTERPOLATE_BILINEAR)
	_frame.texture = ImageTexture.create_from_image(shown)

	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(10 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Submit as Pawlette loader"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	_note(box, "Drag to move your art. Zoom with the wheel or the slider.")
	var side := minf(460 * ui_scale, minf(size.x - 80 * ui_scale, size.y - 230 * ui_scale))
	_frame.custom_minimum_size = Vector2(side, side)
	_frame.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_frame.clip_contents = true
	_frame.mouse_default_cursor_shape = Control.CURSOR_DRAG
	_frame.set_meta("ui_name", "Loader_frame")
	_frame.moved.connect(_move)
	_frame.zoomed.connect(func(factor: float, at: Vector2) -> void: _set_zoom(_zoom * factor, at))
	box.add_child(_frame)
	_slider.min_value = 1.0
	_slider.max_value = maxf(2.0, _full / SIDE)
	_slider.step = 0.001
	_slider.custom_minimum_size.y = 32 * ui_scale
	_slider.set_meta("ui_name", "Loader_zoom")
	_slider.value_changed.connect(func(v: float) -> void: _set_zoom(v, Vector2(0.5, 0.5)))
	box.add_child(_slider)
	_soft = _note(box, "")

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(row)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(gap)
	for answer: Array in [["Cancel", "DialogButton", "Loader_cancel", close], ["Save and continue", "PrimaryButton", "Loader_submit", _submit]]:
		var b := Button.new()
		b.text = answer[0]
		b.theme_type_variation = answer[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(96, 40) * ui_scale
		b.set_meta("ui_name", answer[2])
		b.pressed.connect(answer[3])
		row.add_child(b)
	_update()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func _note(box: VBoxContainer, text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(l)
	return l


func _crop() -> float:
	return _full / _zoom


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
	var to_shown := _frame.texture.get_width() / float(_picture.get_width())
	_frame.region = Rect2(_origin * to_shown, Vector2(crop, crop) * to_shown)
	_soft.text = "It will look soft: this part has fewer than %d pixels." % SIDE if crop < SIDE - 0.5 else " "
	_frame.queue_redraw()


func _submit() -> void:
	var crop := floori(_crop())
	var cut := _picture.get_region(Rect2i(Vector2i(_origin), Vector2i(crop, crop)))
	cut.resize(SIDE, SIDE, Image.INTERPOLATE_LANCZOS)
	submitted.emit(cut)
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

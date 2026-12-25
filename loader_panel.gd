class_name LoaderPanel
extends Control

## "Submit as Pawlette loader": the art moved, zoomed and turned under the launch window's square,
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
const ZOOM_MIN := 0.25  # the picture a quarter of the frame across


## Where the picture lies: `center` (in the picture's pixels) at the frame's middle, `crop` of its
## pixels across the frame, turned by `angle`.
class Place:
	var center := Vector2.ZERO
	var crop := 1.0
	var angle := 0.0

	## Draws `texture`, whose pixel 0 is the picture's `origin` and which has `step` picture pixels
	## a texel, as the frame `f` shows it.
	func draw(item: CanvasItem, f: Rect2, texture: Texture2D, origin: Vector2, step: float) -> void:
		item.draw_set_transform(f.get_center(), angle, Vector2.ONE * f.size.x / crop * step)
		var at := (origin - center) / step
		item.draw_rect(Rect2(at, texture.get_size()), Color.WHITE)
		item.draw_texture(texture, at)
		item.draw_set_transform_matrix(Transform2D.IDENTITY)


## The frame alone, at the size the loader is saved at: the preview, and the picture sent.
class Cut:
	extends Node2D

	var place: Place
	var texture: Texture2D
	var origin := Vector2.ZERO
	var step := 1.0

	func _draw() -> void:
		var f := Rect2(0, 0, LoaderPanel.SIDE, LoaderPanel.SIDE)
		draw_rect(f, Color.WHITE)
		place.draw(self, f, texture, origin, step)


## The whole picture, the square that is kept lit in the middle.
class Stage:
	extends Control

	signal moved(by: Vector2)  # in screen pixels
	signal held(from: Vector2, to: Vector2, factor: float, turn: float)  # the point under `from` goes to `to`

	var texture: Texture2D
	var place: Place
	var step := 1.0
	var _touches := {}  # finger index: where it is

	func frame() -> Rect2:
		var side := maxf(1.0, minf(size.x, size.y - size.y * 0.12) * 0.8)
		return Rect2(((size - Vector2(side, side)) * Vector2(0.5, 0.42)).round(), Vector2(side, side))

	func _draw() -> void:
		var f := frame()
		draw_rect(Rect2(Vector2.ZERO, size), LoaderPanel.DESK)
		draw_rect(f, Color.WHITE)  # as the saved picture has it where the art does not reach
		place.draw(self, f, texture, Vector2.ZERO, step)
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
		if e is InputEventScreenTouch:
			if e.pressed:
				_touches[e.index] = e.position
			else:
				_touches.erase(e.index)
		elif e is InputEventScreenDrag and _touches.has(e.index):
			var before: Array = _touches.values().slice(0, 2)
			_touches[e.index] = e.position
			if _touches.size() >= 2:
				var after: Array = _touches.values().slice(0, 2)
				var was: Vector2 = before[1] - before[0]
				var now: Vector2 = after[1] - after[0]
				if was.length() > 1.0:
					held.emit((before[0] + before[1]) / 2.0, (after[0] + after[1]) / 2.0, now.length() / was.length(), was.angle_to(now))
		elif e is InputEventMouseMotion and e.button_mask & (MOUSE_BUTTON_MASK_LEFT | MOUSE_BUTTON_MASK_MIDDLE):
			if _touches.size() < 2:  # two fingers: the first one's mouse would move it twice
				moved.emit(e.relative)
		elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var up: bool = e.button_index == MOUSE_BUTTON_WHEEL_UP
			if e.ctrl_pressed:
				held.emit(e.position, e.position, 1.0, deg_to_rad(5.0 if up else -5.0))
			else:
				held.emit(e.position, e.position, 1.1 if up else 1.0 / 1.1, 0.0)
		accept_event()


var _picture: Image
var _stage := Stage.new()
var _slider := HSlider.new()
var _percent: Label
var _soft: Label
var _place := Place.new()
var _view := SubViewport.new()
var _cut := Cut.new()
var _full := 0.0  # the picture's shorter side
var _zoom := 1.0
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
	_stage.place = _place
	_stage.step = float(picture.get_width()) / shown.get_width()
	_view.size = Vector2i(SIDE, SIDE)
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_cut.place = _place
	_cut.texture = _stage.texture
	_cut.step = _stage.step
	_view.add_child(_cut)
	add_child(_view)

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
	_stage.held.connect(_hold)
	left.add_child(_stage)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", roundi(10 * _unit))
	_padded(left, 16, 10).add_child(bar)
	_button("Fill", "Loader_fill", bar, LINE).pressed.connect(_reset)
	_button("Centre", "Loader_centre", bar, LINE).pressed.connect(_centre)
	_slider.min_value = ZOOM_MIN
	_slider.max_value = maxf(16.0, _full / SIDE * 2.0)
	_slider.exp_edit = true
	_slider.step = 0.001
	_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_slider.set_meta("ui_name", "Loader_zoom")
	_slider.value_changed.connect(func(v: float) -> void:
		var c := _stage.frame().get_center()
		_hold(c, c, v / _zoom, 0.0))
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
	launcher.preview = _view.get_texture()
	holder.add_child(launcher)
	launcher.scale = Vector2(k, k)
	launcher.bar.value = 0.6
	_ignore_pointer(launcher)
	var words := _label("Drag your art under the frame. Two fingers zoom and turn it; the wheel zooms, Ctrl and the wheel turns.", column, FAINT)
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


## The whole of the shorter side, centred and upright.
func _reset() -> void:
	_zoom = 1.0
	_place.angle = 0.0
	_slider.set_value_no_signal(1.0)
	_centre()


func _centre() -> void:
	_place.center = Vector2(_picture.get_size()) / 2.0
	_update()


## Picture pixels a screen pixel is, on the stage.
func _per_pixel() -> float:
	return _crop() / _stage.frame().size.x


func _move(by: Vector2) -> void:
	_place.center -= (by * _per_pixel()).rotated(-_place.angle)
	_update()


## Zooms by `factor` and turns by `turn`, the picture's point under `from` ending under `to`.
func _hold(from: Vector2, to: Vector2, factor: float, turn: float) -> void:
	var c := _stage.frame().get_center()
	var point := _place.center + ((from - c) * _per_pixel()).rotated(-_place.angle)
	_zoom = clampf(_zoom * factor, ZOOM_MIN, _slider.max_value)
	_place.angle = wrapf(_place.angle + turn, -PI, PI)
	_place.center = point - ((to - c) * _per_pixel()).rotated(-_place.angle)
	_slider.set_value_no_signal(_zoom)
	_update()


func _update() -> void:
	var crop := _crop()
	_place.crop = crop
	_place.center = _place.center.clamp(Vector2.ZERO, Vector2(_picture.get_size()))
	var turned := roundi(rad_to_deg(_place.angle))
	_percent.text = "%d%%" % roundi(_zoom * 100.0) + (" · %d°" % turned if turned != 0 else "")
	_soft.text = "It will look soft: this part has fewer than %d pixels." % SIDE if crop < SIDE - 0.5 else ""
	_stage.queue_redraw()
	_cut.queue_redraw()


## Drawn again from the full picture: the stage's copy is shrunk for big drawings.
func _submit() -> void:
	var half := _crop() / 2.0 * (absf(cos(_place.angle)) + absf(sin(_place.angle)))
	var box := Rect2i(Rect2(_place.center - Vector2(half, half), Vector2(half, half) * 2.0).grow(2.0)) \
			.intersection(Rect2i(Vector2i.ZERO, _picture.get_size()))
	if box.has_area():
		var part := _picture.get_region(box)
		var need := SIDE * 2.0 * half / _crop()  # the texels the frame needs across the box
		var most := minf(PREVIEW_MAX, maxf(need, 1.0))
		var longest := maxi(part.get_width(), part.get_height())
		if longest > most:
			part.resize(maxi(1, roundi(part.get_width() * most / longest)), maxi(1, roundi(part.get_height() * most / longest)), Image.INTERPOLATE_LANCZOS)
		_cut.texture = ImageTexture.create_from_image(part)
		_cut.origin = Vector2(box.position)
		_cut.step = float(box.size.x) / part.get_width()
	_cut.queue_redraw()
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var cut := _view.get_texture().get_image()
	cut.convert(Image.FORMAT_RGBA8)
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

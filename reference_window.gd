class_name ReferenceWindow
extends PanelContainer

## CSP's sub view: pictures to look at while drawing, never part of the drawing. Its bar moves it;
## a picture pans by dragging and zooms with the buttons; several pictures sit in it, one shown,
## stepped through (CSP 4.0's image list), added from a file or pasted from the clipboard; with
## the eyedropper on, a tap on the picture picks its colour. Several windows can be open.

signal colour_picked(c: Color)
signal add_requested(win: ReferenceWindow)

var _view: Control
var _pic: TextureRect
var _count: Label
var _pick: Button
var _zoom := 1.0
var _drag_bar := false
var _drag_pic := false
var _images: Array[Image] = []
var _shown := 0
var _scale := 1.0


func open(img: Image, ui_scale: float, area: Rect2) -> void:
	_scale = ui_scale
	theme_type_variation = "Pill"
	add_to_group("reference_windows")
	var box := VBoxContainer.new()
	add_child(box)
	var bar := HBoxContainer.new()
	box.add_child(bar)
	var grip := Label.new()
	grip.text = "Sub view"
	grip.theme_type_variation = "Caption"
	grip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton or e is InputEventScreenTouch:
			_drag_bar = e.pressed
		elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and _drag_bar:
			position += e.relative)
	bar.add_child(grip)
	_pick = _small("pipette", "Ref_pick", "Eyedropper: a tap on the picture picks its colour", bar)
	_pick.toggle_mode = true
	_small("zoom-in", "Ref_zoom_in", "Zoom in", bar).pressed.connect(func() -> void:
		_zoom = clampf(_zoom * 1.25, 0.2, 8.0)
		_fit())
	_small("minus", "Ref_zoom_out", "Zoom out", bar).pressed.connect(func() -> void:
		_zoom = clampf(_zoom * 0.8, 0.2, 8.0)
		_fit())
	_small("flip-horizontal", "Ref_flip", "Flip the picture", bar).pressed.connect(func() -> void: _pic.flip_h = not _pic.flip_h)
	_small("x", "Ref_close", "Close", bar).pressed.connect(queue_free)
	_view = Control.new()
	_view.clip_contents = true
	_view.custom_minimum_size = Vector2(320, 260) * ui_scale
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	_view.gui_input.connect(func(e: InputEvent) -> void:
		var press: bool = (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed
		if press and _pick.button_pressed:
			var c: Variant = _colour_at(e.position)
			if c != null:
				colour_picked.emit(c)
			_view.accept_event()
			return
		if e is InputEventMouseButton or e is InputEventScreenTouch:
			_drag_pic = e.pressed
		elif (e is InputEventMouseMotion or e is InputEventScreenDrag) and _drag_pic:
			_pic.position += e.relative)
	box.add_child(_view)
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_view.add_child(_pic)
	# The image list: step through, add from a file, paste, take one out.
	var foot := HBoxContainer.new()
	box.add_child(foot)
	_small("chevron-left", "Ref_prev", "Previous picture", foot).pressed.connect(func() -> void: _show(_shown - 1))
	_count = Label.new()
	_count.theme_type_variation = "Caption"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_count)
	_small("chevron-right", "Ref_next", "Next picture", foot).pressed.connect(func() -> void: _show(_shown + 1))
	_small("image-plus", "Ref_add", "Add a picture from a file", foot).pressed.connect(func() -> void: add_requested.emit(self))
	_small("clipboard-paste", "Ref_paste", "Paste a picture from the clipboard", foot).pressed.connect(_paste)
	_small("trash-2", "Ref_remove", "Take this picture out", foot).pressed.connect(_remove_shown)
	position = area.position + Vector2(16, 16) * ui_scale
	add_image(img)


func _small(icon: String, ui_name: String, tip: String, parent: Control) -> Button:
	var btn := Button.new()
	btn.icon = UiTheme.icon(icon)
	btn.theme_type_variation = "PillButton"
	btn.focus_mode = Control.FOCUS_NONE
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.tooltip_text = tip
	btn.custom_minimum_size = Vector2(32, 32) * _scale
	btn.set_meta("ui_name", ui_name)
	parent.add_child(btn)
	return btn


func add_image(img: Image) -> void:
	img.convert(Image.FORMAT_RGBA8)
	_images.append(img)
	_show(_images.size() - 1)


func _paste() -> void:
	if not DisplayServer.clipboard_has_image():
		return
	var img := DisplayServer.clipboard_get_image()
	if img and not img.is_empty():
		add_image(img)


func _remove_shown() -> void:
	if _images.size() <= 1:
		queue_free()
		return
	_images.remove_at(_shown)
	_show(mini(_shown, _images.size() - 1))


func _show(k: int) -> void:
	if _images.is_empty():
		return
	_shown = posmod(k, _images.size())
	_pic.texture = ImageTexture.create_from_image(_images[_shown])
	_count.text = "%d / %d" % [_shown + 1, _images.size()]
	_fit.call_deferred()


## The picture's colour under `at` (a point in the view), or null off it.
func _colour_at(at: Vector2) -> Variant:
	var img := _images[_shown]
	var box := _pic.size
	var k := minf(box.x / img.get_width(), box.y / img.get_height())
	var shown_size := Vector2(img.get_size()) * k
	var origin := _pic.position + (box - shown_size) * 0.5
	var q := (at - origin) / k
	if _pic.flip_h:
		q.x = img.get_width() - 1 - q.x
	var p := Vector2i(q.floor())
	if not Rect2i(Vector2i.ZERO, img.get_size()).has_point(p):
		return null
	var c := img.get_pixelv(p)
	c.a = 1.0
	return c


func _fit() -> void:
	_pic.size = _view.size * _zoom
	_pic.position = (_view.size - _pic.size) * 0.5

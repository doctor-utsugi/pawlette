class_name Slideshow
extends Control

## One folder's drawings and pictures, one at a time on the whole screen: the arrows, a
## swipe or the keyboard step through them; nothing moves on by itself.

signal open_requested(path: String)
signal closed

const KEPT := 5  # pictures held around the one showing

var _paths: Array = []
var _at := 0
var _where := ""
var _scale := 1.0
var _picture: TextureRect
var _title: Label
var _sub: Label
var _textures := {}
var _order: Array[String] = []
var _jobs := {}  # path: {"task", "img"}
var _swipe := 0.0


func open(paths: Array, start: int, where: String, ui_scale: float) -> void:
	_paths = paths
	_at = clampi(start, 0, paths.size() - 1)
	_where = where
	_scale = ui_scale
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := ColorRect.new()
	back.color = Color("#0e0f14")
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_picture.offset_top = 76 * ui_scale
	_picture.offset_bottom = -16 * ui_scale
	_picture.offset_left = 104 * ui_scale
	_picture.offset_right = -104 * ui_scale
	_picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_picture)
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = 16 * ui_scale
	bar.offset_right = -16 * ui_scale
	bar.offset_top = 12 * ui_scale
	bar.add_theme_constant_override("separation", roundi(12 * ui_scale))
	add_child(bar)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 0)
	bar.add_child(words)
	_title = Label.new()
	_title.add_theme_color_override("font_color", Color.WHITE)
	_title.clip_text = true
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	words.add_child(_title)
	_sub = Label.new()
	_sub.theme_type_variation = "Caption"
	_sub.add_theme_color_override("font_color", Color("#b8bccb"))
	words.add_child(_sub)
	var open_b := _round("", "Slideshow_open", bar)
	open_b.text = "Open"
	open_b.pressed.connect(func() -> void: open_requested.emit(_paths[_at]))
	var cross := _round("x", "Slideshow_close", bar)
	cross.pressed.connect(close)
	for side in [-1, 1]:
		var b := _round("chevron-left" if side < 0 else "chevron-right", "Slideshow_prev" if side < 0 else "Slideshow_next", self)
		b.anchor_top = 0.5
		b.anchor_bottom = 0.5
		b.anchor_left = 0.0 if side < 0 else 1.0
		b.anchor_right = b.anchor_left
		b.offset_top = -32 * ui_scale
		b.offset_bottom = 32 * ui_scale
		b.offset_left = 24 * ui_scale if side < 0 else -88 * ui_scale
		b.offset_right = b.offset_left + 64 * ui_scale
		b.pressed.connect(_step.bind(side))
	_show()


## A button on the dark: a light wash, white icon or words.
func _round(icon: String, ui_name: String, box: Control) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 44) * _scale
	b.set_meta("ui_name", ui_name)
	if icon != "":
		b.icon = UiTheme.icon(icon)
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", roundi(26 * _scale))
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color(1, 1, 1, 0.12)
	skin.set_corner_radius_all(roundi(32 * _scale))
	skin.content_margin_left = 14 * _scale
	skin.content_margin_right = 14 * _scale
	var down := skin.duplicate() as StyleBoxFlat
	down.bg_color = Color(1, 1, 1, 0.24)
	for state in ["normal", "hover", "focus"]:
		b.add_theme_stylebox_override(state, skin)
	b.add_theme_stylebox_override("pressed", down)
	for state in ["font_color", "font_hover_color", "font_pressed_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)
	box.add_child(b)
	return b


func _step(by: int) -> void:
	var to := clampi(_at + by, 0, _paths.size() - 1)
	if to != _at:
		_at = to
		_show()


func _show() -> void:
	var path: String = _paths[_at]
	_title.text = path.get_file().get_basename()
	_sub.text = "%s · %d of %d" % [_where, _at + 1, _paths.size()]
	_picture.texture = _textures.get(path)
	for k in [_at, _at + 1, _at - 1]:
		if k >= 0 and k < _paths.size():
			_load(_paths[k])


func _load(path: String) -> void:
	if _textures.has(path) or _jobs.has(path):
		return
	var job := {"img": null}
	job["task"] = WorkerThreadPool.add_task(func() -> void: job["img"] = picture_of(path))
	_jobs[path] = job


func _process(_delta: float) -> void:
	for path: String in _jobs.keys():
		var job: Dictionary = _jobs[path]
		if not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_jobs.erase(path)
		var img: Image = job["img"]
		var tex: Texture2D = ImageTexture.create_from_image(img) if img != null and not img.is_empty() else UiTheme.icon("file-image")
		_textures[path] = tex
		_order.append(path)
		while _order.size() > KEPT:
			_textures.erase(_order.pop_front())
		if path == _paths[_at]:
			_picture.texture = tex


## The biggest picture there is of a file: a drawing's screen-size one while it is not older
## than its thumbnail (else the drawing changed elsewhere since), a picture itself.
static func picture_of(path: String) -> Image:
	var ext := path.get_extension().to_lower()
	var img: Image = null
	if Document.is_drawing(path.get_file()):
		var big := Document.preview_of(path)
		var small := Document.thumbnail_of(path)
		var small_t := FileAccess.get_modified_time(small) if FileAccess.file_exists(small) else 0
		if FileAccess.file_exists(big) and FileAccess.get_modified_time(big) + 5 >= small_t:
			img = Image.load_from_file(big)
		elif small_t > 0:
			img = Image.load_from_file(small)
		elif ext in ["paw", "can"]:
			img = Document.embedded_thumbnail(path)
	elif ext == "ora":
		img = Document.embedded_thumbnail(path)
	elif ext in GalleryPanel.PICTURES and FileAccess.get_size(path) < GalleryPanel.BIG_PICTURE:
		img = Image.load_from_file(path)
		if img and not img.is_empty() and maxi(img.get_width(), img.get_height()) > 2400:
			var k := 2400.0 / maxi(img.get_width(), img.get_height())
			img.resize(maxi(1, int(img.get_width() * k)), maxi(1, int(img.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	return img


func _gui_input(e: InputEvent) -> void:
	if e is InputEventScreenDrag:
		_swipe += e.relative.x
	elif e is InputEventScreenTouch and not e.pressed:
		if absf(_swipe) > 80 * _scale:
			_step(-1 if _swipe > 0 else 1)
		_swipe = 0.0
	elif e is InputEventScreenTouch:
		_swipe = 0.0
	accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if not e.is_pressed():
		return
	match (e as InputEventKey).keycode:
		KEY_LEFT, KEY_PAGEUP:
			_step(-1)
		KEY_RIGHT, KEY_PAGEDOWN, KEY_SPACE:
			_step(1)
		KEY_ESCAPE:
			close()
		_:
			return
	get_viewport().set_input_as_handled()


func close() -> void:
	for job: Dictionary in _jobs.values():
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs.clear()
	closed.emit()
	queue_free()

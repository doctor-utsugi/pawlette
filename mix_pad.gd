class_name MixPad
extends VBoxContainer

## CSP's colour mixing palette: a small sheet of paper to mix paint on, in
## the colour dock's tabs. Paint lays the colour in use and mixes it with what
## is there as paint mixes (Kubelka-Munk, the paint brushes' own mixing);
## Blend drags the paint about; Pick takes the colour tapped for the slot in
## use. The sheet is kept between runs (user://mix_pad.png).

signal picked(color: Color)

const SIDE := 256  # the sheet's pixels, drawn to the room it has
const PATH := "user://mix_pad.png"
const PAPER := Color(1, 1, 1)

var color := Color.BLACK  # the colour Paint lays
var mode := "paint"
var radius := 12.0  # in the sheet's pixels
var _img: Image
var _tex: ImageTexture
var _sheet: TextureRect
var _last := Vector2.INF
var _mode_buttons := {}


func setup(scale: float) -> void:
	add_theme_constant_override("separation", roundi(6 * scale))
	_img = Image.load_from_file(ProjectSettings.globalize_path(PATH)) if FileAccess.file_exists(PATH) else null
	if _img == null or _img.get_size() != Vector2i(SIDE, SIDE):
		_img = Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
		_img.fill(PAPER)
	_img.convert(Image.FORMAT_RGBA8)
	_tex = ImageTexture.create_from_image(_img)
	_sheet = TextureRect.new()
	_sheet.texture = _tex
	_sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_sheet.stretch_mode = TextureRect.STRETCH_SCALE
	_sheet.custom_minimum_size = Vector2(110, 150) * scale  # the dock's width when it is wider; a narrow dock squeezes it
	_sheet.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	_sheet.set_meta("ui_name", "Mix_sheet")
	_sheet.gui_input.connect(_on_sheet)
	add_child(_sheet)
	var row := HFlowContainer.new()  # onto a second line in a narrow dock
	add_child(row)
	var group := ButtonGroup.new()
	for m in [["paint", "Paint", "brush"], ["blend", "Blend", "blend"], ["pick", "Pick", "pipette"]]:
		var b := Button.new()
		b.icon = UiTheme.icon(m[2])
		b.tooltip_text = m[1]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = m[0] == mode
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 36 * scale
		b.set_meta("ui_name", "Mix_" + m[0])
		b.pressed.connect(func() -> void: mode = m[0])
		row.add_child(b)
		_mode_buttons[m[0]] = b
	var size_b := Button.new()
	size_b.text = "M"
	size_b.tooltip_text = "Brush size on the sheet"
	size_b.focus_mode = Control.FOCUS_NONE
	size_b.custom_minimum_size = Vector2(36, 36) * scale
	size_b.set_meta("ui_name", "Mix_size")
	Dropdown.mark(size_b)
	size_b.pressed.connect(func() -> void:
		var sizes := {"S": 6.0, "M": 12.0, "L": 26.0}
		var order := ["S", "M", "L"]
		PickPanel.of(self, "Brush size on the sheet", order, ["Small", "Medium", "Large"], size_b.text, func(v: String) -> void:
			size_b.text = v
			radius = sizes[v]))
	row.add_child(size_b)
	var clear := Button.new()
	clear.icon = UiTheme.icon("trash-2")
	clear.tooltip_text = "Clean the sheet"
	clear.focus_mode = Control.FOCUS_NONE
	clear.custom_minimum_size = Vector2(36, 36) * scale
	clear.set_meta("ui_name", "Mix_clear")
	clear.pressed.connect(func() -> void:
		_img.fill(PAPER)
		_tex.update(_img)
		_keep())
	row.add_child(clear)


func _on_sheet(e: InputEvent) -> void:
	var down: bool = (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT) or e is InputEventScreenTouch
	if down and not e.pressed:
		if _last != Vector2.INF and mode != "pick":
			_keep()
		_last = Vector2.INF
		return
	var at := Vector2.INF
	if down and e.pressed:
		at = _to_sheet(e.position)
		_last = at
		if mode == "pick":
			_pick(at)
			return
		_lay(PackedVector2Array([at, at + Vector2(0.01, 0)]))
	elif (e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT) or e is InputEventScreenDrag:
		if _last == Vector2.INF:
			return
		at = _to_sheet(e.position)
		if mode == "pick":
			_pick(at)
		elif at.distance_to(_last) >= 1.0:
			_lay(PackedVector2Array([_last, at]))
			_last = at
	_sheet.accept_event()


func _to_sheet(p: Vector2) -> Vector2:
	return p / _sheet.size * float(SIDE)


func _lay(path: PackedVector2Array) -> void:
	var got: Dictionary
	if mode == "blend":
		got = PixelBrushes.smudge_along(_img.get_data(), SIDE, SIDE, path, radius, 0.75, true)
	else:
		got = Ops.mix_along(_img.get_data(), SIDE, SIDE, path, radius, color, 0.6, 0.4, true)
	if got.is_empty():
		return
	var rect: Rect2i = got["rect"]
	var patch := Image.create_from_data(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8, got["rgba"])
	_img.blit_rect(patch, Rect2i(Vector2i.ZERO, rect.size), rect.position)
	_tex.update(_img)


func _pick(at: Vector2) -> void:
	var p := Vector2i(clampi(int(at.x), 0, SIDE - 1), clampi(int(at.y), 0, SIDE - 1))
	var c := _img.get_pixelv(p)
	c.a = 1.0
	picked.emit(c)
	print("PENMIX picked=%s" % c.to_html(false))


func _keep() -> void:
	_img.save_png(ProjectSettings.globalize_path(PATH))

class_name Launcher
extends Control

## What the desktop's launch window shows: the app, the drawing being opened and the week's art.
## Always in the Pearl colours: it is up before the user's theme is read.

const SIZE := Vector2i(800, 460)
const SITE := "https://pawlette.art"
const BACK := Color("#f3f1ec")
const TEXT := Color("#1d2030")
const BODY := Color("#3b4055")
const DIM := Color("#565b72")
const TRACK := Color("#dedad2")
const ACCENT := Color("#3d6cf0")

var bar: ProgressBar
var _step: Label  # what is loading now, under the bar
var preview: Texture2D  # the loader editor's picture, in place of the week's
var _font: Font = load("res://fonts/Inter.ttf")


func _ready() -> void:
	size = Vector2(SIZE)
	var back := ColorRect.new()
	back.color = BACK
	back.size = size
	add_child(back)
	var icon := _picture(load("res://icons/icon_192.png"), Rect2(32, 34, 56, 56))
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_label("Pawlette", Rect2(102, 31, 220, 40), 30, TEXT, 700)
	_label("Version " + String(ProjectSettings.get_setting("application/config/version", "")), Rect2(102, 71, 220, 18), 12, DIM)
	_label("A drawing app for pen tablets: comics, illustration and animation.", Rect2(32, 118, 276, 60), 15, BODY)
	_label("Opening", Rect2(32, 356, 276, 18), 12, DIM)
	_label(_drawing(), Rect2(32, 375, 276, 22), 14, TEXT, 600).clip_text = true
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	for part: Array in [["background", TRACK], ["fill", ACCENT]]:
		var box := StyleBoxFlat.new()
		box.bg_color = part[1]
		box.set_corner_radius_all(2)
		bar.add_theme_stylebox_override(part[0], box)
	bar.position = Vector2(32, 406)
	bar.size = Vector2(276, 4)
	add_child(bar)
	_step = _label("Loading...", Rect2(32, 418, 140, 18), 12, DIM)
	_step.clip_text = true
	_label("pawlette.art", Rect2(178, 418, 130, 18), 12, DIM).horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_art()


## The bar at `value` (0..1, never back) with what is loading under it. `draw`: put it on
## screen now, for steps taken while the app builds itself in one go and no frame comes.
func step(text: String, value: float, draw := false) -> void:
	bar.value = maxf(bar.value, value)
	if text != "":
		_step.text = text
	if draw:
		RenderingServer.force_draw()


func _art() -> void:
	if preview:
		_picture(preview, Rect2(SIZE.x - SIZE.y, 0, SIZE.y, SIZE.y))
		return
	var entry := Banners.current()
	_picture(Banners.picture(entry), Rect2(SIZE.x - SIZE.y, 0, SIZE.y, SIZE.y))
	var credit := Banners.credit(entry)
	if credit == "":
		return
	var chip := Button.new()
	chip.text = "  ".join(PackedStringArray([credit, String(entry.get("license", "")), "↗"].filter(func(part: String) -> bool: return part != "")))
	chip.focus_mode = Control.FOCUS_NONE
	chip.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chip.add_theme_font_override("font", _font)
	chip.add_theme_font_size_override("font_size", 12)
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.set_corner_radius_all(15)
	box.set_content_margin_all(7)
	box.content_margin_left = 12
	box.content_margin_right = 12
	for state in ["normal", "hover", "pressed"]:
		chip.add_theme_stylebox_override(state, box)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		chip.add_theme_color_override(state, TEXT)
	var url := String(entry.get("url", ""))
	if url.begins_with("https://"):
		chip.pressed.connect(func() -> void: OS.shell_open(url))
	add_child(chip)
	chip.reset_size()
	chip.position = Vector2(SIZE) - chip.size - Vector2(12, 12)


## The drawing the app is about to show, by the name it will have in its tab.
func _drawing() -> String:
	var tabs: Variant = JSON.parse_string(FileAccess.get_file_as_string("user://open_tabs.json")) if FileAccess.file_exists("user://open_tabs.json") else null
	var path := FileAccess.get_file_as_string("user://current.txt").strip_edges() if FileAccess.file_exists("user://current.txt") else ""
	if path == "" or (tabs is Array and tabs.is_empty()):
		return "Your studio"
	return path.get_file().get_basename()


func _picture(texture: Texture2D, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = texture
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.position = r.position
	t.size = r.size
	add_child(t)
	return t


func _label(text: String, r: Rect2, points: int, color: Color, weight := 500) -> Label:
	var font := FontVariation.new()
	font.base_font = _font
	font.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if r.size.y > 40 else TextServer.AUTOWRAP_OFF
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", points)
	l.add_theme_color_override("font_color", color)
	l.position = r.position
	l.size = r.size
	add_child(l)
	return l

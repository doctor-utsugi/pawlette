class_name Session
extends RefCounted

## What the app was like when last left: the desktop window, the tool in hand, its variants and
## the colours. Where each drawing lies is kept apart (main.gd's VIEWS).

const PATH := "user://session.json"
const OPTIONS := ["shape_kind", "marquee_kind", "marquee_mode", "fill_mode", "balloon_shape", "frame_mode", "liquify_mode"]
const MIN_WINDOW := Vector2i(480, 320)

var saved := {}
var _rect := Rect2i()  # the window while neither maximized nor full screen
var _mode := Window.MODE_WINDOWED
var tracking := true


func _init() -> void:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH)) if FileAccess.file_exists(PATH) else null
	if read is Dictionary:
		saved = read
	var r: Array = saved.get("window", [])
	if r.size() == 4:  # kept until the window is tracked
		_rect = Rect2i(int(r[0]), int(r[1]), int(r[2]), int(r[3]))
		_mode = int(saved.get("window_mode", Window.MODE_WINDOWED)) as Window.Mode


static func has_window() -> bool:
	return not OS.has_feature("mobile") and DisplayServer.get_name() != "headless"


## The window put back; a place no screen shows any more is left to the system.
func restore_window(window: Window) -> void:
	_rect = Rect2i(window.position, window.size)
	var r: Array = saved.get("window", [])
	if r.size() == 4:
		var rect := Rect2i(int(r[0]), int(r[1]), maxi(int(r[2]), MIN_WINDOW.x), maxi(int(r[3]), MIN_WINDOW.y))
		for screen in DisplayServer.get_screen_count():
			if DisplayServer.screen_get_usable_rect(screen).intersects(rect):
				window.size = rect.size
				window.position = rect.position
				_rect = rect
				break
	_mode = int(saved.get("window_mode", Window.MODE_WINDOWED)) as Window.Mode
	if _mode in [Window.MODE_MAXIMIZED, Window.MODE_FULLSCREEN, Window.MODE_EXCLUSIVE_FULLSCREEN]:
		window.mode = _mode


## Called every frame: a maximized window no longer says what it was before.
func track(window: Window) -> void:
	if not tracking or window.mode == Window.MODE_MINIMIZED:
		return
	_mode = window.mode
	if _mode == Window.MODE_WINDOWED:
		_rect = Rect2i(window.position, window.size)


## The options' variables only: before the panels are built, so their buttons show them.
func restore_options(main: Node) -> void:
	for key: String in OPTIONS:
		if saved.get(key) is String:
			main.set(key, saved[key])


## The tool and colours, once the interface is there.
func restore_tool(main: Node) -> void:
	if saved.is_empty():
		return
	main.main_color = Color.from_string(saved.get("main", ""), main.main_color)
	main.sub_color = Color.from_string(saved.get("sub", ""), main.sub_color)
	main._choose_slot(saved.get("slot", "main"))
	var tool: int = main.Tool.get(saved.get("tool", ""), main.Tool.PEN)
	main._set_tool(tool)
	main.pen_opacity = clampf(float(saved.get("opacity", main.pen_opacity)), 0.01, 1.0)
	main._show_alpha(main.pen_opacity)
	main._show_effect_settings()


func save(main: Node) -> void:
	for key: String in OPTIONS:
		saved[key] = main.get(key)
	saved["tool"] = main.Tool.find_key(main.tool)
	saved["main"] = main.main_color.to_html()
	saved["sub"] = main.sub_color.to_html()
	saved["slot"] = main.color_slot
	saved["opacity"] = main.pen_opacity
	if has_window() and _rect.has_area():
		saved["window"] = [_rect.position.x, _rect.position.y, _rect.size.x, _rect.size.y]
		saved["window_mode"] = _mode
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(saved))

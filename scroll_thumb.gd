extends Node

## Fading scroll pill replacing Godot's scrollbars, so the list loses no width.
## Drawn on its own canvas item over the rows.

const FADE_IN := 0.12  # s
const LINGER := 0.45  # s it stays after the release or the last scroll
const FADE_OUT := 0.35  # s

var ui_scale := 1.0
var _list: ScrollContainer
var _ink := RID()
var _alpha := 0.0
var _held := false
var _left := 0.0  # s of LINGER still to go


static func attach(list: ScrollContainer, scale: float) -> void:
	if list.has_meta("scroll_thumb"):
		return
	list.set_meta("scroll_thumb", true)
	var thumb: Node = (load("res://scroll_thumb.gd") as GDScript).new()
	thumb.ui_scale = scale
	list.add_child(thumb, false, Node.INTERNAL_MODE_BACK)


func _ready() -> void:
	_list = get_parent() as ScrollContainer
	if _list.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_list.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	if _list.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_list.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_ink = RenderingServer.canvas_item_create()
	RenderingServer.canvas_item_set_parent(_ink, _list.get_canvas_item())
	RenderingServer.canvas_item_set_draw_index(_ink, 4096)  # past every child's
	_list.get_v_scroll_bar().value_changed.connect(_on_scrolled)
	_list.get_h_scroll_bar().value_changed.connect(_on_scrolled)
	set_process(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _ink.is_valid():
		RenderingServer.free_rid(_ink)


func _input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed \
			and _list.is_visible_in_tree() and _list.get_global_rect().has_point(e.position):
		_held = true
		_wake()


func _on_scrolled(_value: float) -> void:
	if _list.is_visible_in_tree():
		_wake()


func _wake() -> void:
	_left = LINGER
	set_process(true)


func _process(delta: float) -> void:
	# Asked of Input: a drag that scrolls lets the pressed button go with a made-up release.
	_held = _held and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _held:
		_left = LINGER
	else:
		_left -= delta
	var shown := _held or _left > 0.0
	_alpha = move_toward(_alpha, 1.0 if shown else 0.0, delta / (FADE_IN if shown else FADE_OUT))
	_redraw()
	if not shown and _alpha <= 0.0:
		set_process(false)


func _redraw() -> void:
	RenderingServer.canvas_item_clear(_ink)
	if _alpha <= 0.0:
		return
	if _list.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_pill(_list.get_v_scroll_bar(), true)
	if _list.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
		_pill(_list.get_h_scroll_bar(), false)


func _pill(bar: ScrollBar, upright: bool) -> void:
	var total := bar.max_value
	var page := bar.page
	var run := _list.size.y if upright else _list.size.x
	if total <= page + 1.0 or run < 8.0:
		return
	var thick := 2.5 * ui_scale
	var gap := 0.5 * ui_scale
	var track := run - gap * 2.0
	var length := clampf(track * page / total, minf(20.0 * ui_scale, track), track)
	var at := gap + (track - length) * clampf(bar.value / (total - page), 0.0, 1.0)
	var across := (_list.size.x if upright else _list.size.y) - thick - gap
	var rect := Rect2(across, at, thick, length) if upright else Rect2(at, across, length, thick)
	var pill := StyleBoxFlat.new()
	pill.bg_color = Color(UiTheme.DIM, 0.7 * _alpha)
	pill.set_corner_radius_all(ceili(thick * 0.5))
	pill.draw(_ink, rect)

class_name ScrollMark
extends Control

## A shade at an edge of a scrolling list more lies past, drawn over it:
## Godot draws none on Android. The thumb is scroll_thumb.gd's.

var target: ScrollContainer
var ui_scale := 1.0
var _state := Vector4(-1, -1, -1, -1)


func watch(sc: ScrollContainer, scale: float) -> void:
	target = sc
	ui_scale = scale
	top_level = true  # follows the list itself, whatever lays its parent out
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	z_index = 5


func _process(_delta: float) -> void:
	if target == null or not is_instance_valid(target):
		queue_free()
		return
	var over: Variant = get_tree().current_scene.get("modal") if get_tree().current_scene else null
	var covered: bool = is_instance_valid(over) and over is Control and not (over as Control).is_ancestor_of(target)
	visible = target.is_visible_in_tree() and not covered  # drawn above everything, so not above a panel in front of its list
	if not visible:
		return
	var bar := target.get_v_scroll_bar()
	var r := target.get_global_rect()
	var now := Vector4(bar.value, bar.max_value, bar.page, r.size.y)
	if global_position != r.position or size != r.size or now != _state:
		global_position = r.position
		size = r.size
		_state = now
		queue_redraw()


func _draw() -> void:
	var bar := target.get_v_scroll_bar()
	var total := bar.max_value
	var page := bar.page
	if total <= page + 1.0 or size.y < 8.0:
		return
	var shade := 22.0 * ui_scale
	var ink := Color(UiTheme.TEXT, 0.16)
	var clear := Color(UiTheme.TEXT, 0.0)
	if bar.value > 0.5:
		draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), Vector2(size.x, shade), Vector2(0, shade)]),
				PackedColorArray([ink, ink, clear, clear]))
	if bar.value + page < total - 0.5:
		draw_polygon(PackedVector2Array([Vector2(0, size.y - shade), Vector2(size.x, size.y - shade), Vector2(size.x, size.y), Vector2(0, size.y)]),
				PackedColorArray([clear, clear, ink, ink]))

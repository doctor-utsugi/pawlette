class_name LoadingVeil
extends ColorRect

## Covers the canvas while a drawing's layers paint over the first frames, so the
## page appears at once; it fades out when they are done. The docks stay in sight.

const MOST_MS := 90000  # a safety net only: some brushes lay one stroke a frame, thousands take long
const CALM := 3  # frames in a row with nothing left to paint

var settled: Callable  # -> bool
var area: Callable  # -> Rect2, the canvas between the docks
var _began := 0
var _calm := 0
var _leaving := false


func open(ui_scale: float, desk: Color, where: Callable, done: Callable) -> void:
	settled = done
	area = where
	color = Color(desk, 1.0)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var centre := CenterContainer.new()
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(centre)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(14 * ui_scale))
	centre.add_child(box)
	var paw := TextureRect.new()
	paw.texture = load("res://icons/paw_silhouette.svg")
	paw.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	paw.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	paw.custom_minimum_size = Vector2(96, 96) * ui_scale
	paw.modulate = Color(UiTheme.ACCENT, 0.45)
	box.add_child(paw)
	var words := Label.new()
	words.text = "Opening..."
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.add_theme_color_override("font_color", UiTheme.DIM)
	box.add_child(words)
	again()
	_follow()


var _shot: Texture2D
var _shot_xform := Transform2D.IDENTITY


## The canvas as it was, moved by `screen_xform` (a flip), shown instead of the paw while the
## layers repaint: the change is seen at once.
func picture(shot: Texture2D, screen_xform: Transform2D) -> void:
	_shot = shot
	_shot_xform = screen_xform
	for child in get_children():
		child.visible = false
	queue_redraw()


func _draw() -> void:
	if _shot:
		draw_set_transform_matrix(Transform2D(0.0, -position) * _shot_xform)
		draw_texture(_shot, Vector2.ZERO)


func _follow() -> void:
	var r: Rect2 = area.call()
	position = r.position
	size = r.size


## Another drawing or page put on the canvas while it is up.
func again() -> void:
	_began = Time.get_ticks_msec()
	_calm = 0


func _process(_delta: float) -> void:
	_follow()
	if _leaving:
		return
	_calm = _calm + 1 if settled.call() else 0
	if _calm >= CALM or Time.get_ticks_msec() - _began > MOST_MS:
		_leaving = true
		var fade := create_tween()
		fade.tween_property(self, "modulate:a", 0.0, 0.12)
		fade.tween_callback(queue_free)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

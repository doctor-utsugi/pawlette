class_name GradientStops
extends Control

## A gradient's stops on a bar, as CSP's gradient editor: a tap on the bar adds a stop in the
## colour given, a stop is picked by a tap and moved by a drag along the bar.

signal changed(stops: Array)
signal picked(index: int)

var stops: Array = []  # [[0..1, Color], ...], in order
var new_color := Color.WHITE  # what a tap on the bar adds
var chosen := -1
var handle := 12.0
var _dragging := -1
var _shown: ImageTexture  # kept: a texture made in _draw and let go is freed before it renders


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE


func _bar() -> Rect2:
	return Rect2(handle, 0.0, size.x - handle * 2.0, size.y - handle * 2.2)


func _draw() -> void:
	var bar := _bar()
	_shown = ImageTexture.create_from_image(Layer.map_image({"map_stops": stops, "map_dark": Color.BLACK, "map_light": Color.WHITE}))
	draw_texture_rect(_shown, bar, false)
	draw_rect(bar, UiTheme.DIM, false, 1.0)
	for i in stops.size():
		var x: float = bar.position.x + bar.size.x * stops[i][0]
		var tip := Vector2(x, bar.end.y)
		var pts := PackedVector2Array([tip, tip + Vector2(-handle, handle * 1.6), tip + Vector2(handle, handle * 1.6)])
		draw_colored_polygon(pts, stops[i][1])
		pts.append(tip)
		draw_polyline(pts, UiTheme.ACCENT if i == chosen else UiTheme.DIM, 3.0 if i == chosen else 1.5)


func _stop_at(p: Vector2) -> int:
	var bar := _bar()
	for i in stops.size():
		if absf(bar.position.x + bar.size.x * stops[i][0] - p.x) <= handle * 1.2:
			return i
	return -1


func _gui_input(e: InputEvent) -> void:
	var bar := _bar()
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var i := _stop_at(e.position)
			if i < 0:
				var t := clampf((e.position.x - bar.position.x) / bar.size.x, 0.0, 1.0)
				stops.append([t, new_color])
				_sort()
				i = stops.find(stops.filter(func(s: Array) -> bool: return s[0] == t)[0])
				changed.emit(stops)
			chosen = i
			_dragging = i
			picked.emit(i)
		else:
			_dragging = -1
		queue_redraw()
		accept_event()
	elif e is InputEventMouseMotion and _dragging >= 0:
		var held: Array = stops[_dragging]
		held[0] = clampf((e.position.x - bar.position.x) / bar.size.x, 0.0, 1.0)
		_sort()
		_dragging = stops.find(held)
		chosen = _dragging
		changed.emit(stops)
		queue_redraw()
		accept_event()


func _sort() -> void:
	stops.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


## The picked stop's colour set, or the stop taken away (a gradient keeps two at least).
func color_chosen(c: Color) -> void:
	if chosen >= 0 and chosen < stops.size():
		stops[chosen][1] = c
		changed.emit(stops)
		queue_redraw()


func remove_chosen() -> void:
	if chosen >= 0 and chosen < stops.size() and stops.size() > 2:
		stops.remove_at(chosen)
		chosen = -1
		changed.emit(stops)
		queue_redraw()

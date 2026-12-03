class_name PageRulers
extends Control

## CSP's rulers along the canvas's top and left edges, marked in page
## pixels at the zoom shown. A guide is dragged out of them: from the top
## one a horizontal guide, from the left one a vertical. They only draw;
## the pen reaches them through main's pen handling (strip_at).

const STRIP := 20.0  # dp

var main: Node
var ui_scale := 1.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_meta("ui_name", "Page_rulers")


func thickness() -> float:
	return STRIP * ui_scale


## Which strip a screen point is on: "top" (horizontal guides), "left"
## (vertical guides) or "".
func strip_at(screen: Vector2) -> String:
	if not visible:
		return ""
	var p := screen - global_position
	if p.x < 0 or p.y < 0 or p.x > size.x or p.y > size.y:
		return ""
	if p.y < thickness() and p.x >= thickness():
		return "top"
	if p.x < thickness() and p.y >= thickness():
		return "left"
	return ""


## The page step between labelled marks: at least 60 px apart on screen.
func _step() -> float:
	var zoom: float = main.view.zoom
	for s in [10.0, 25.0, 50.0, 100.0, 250.0, 500.0, 1000.0, 2500.0]:
		if s * zoom >= 60.0 * ui_scale:
			return s
	return 5000.0


func _draw() -> void:
	if main == null:
		return
	var t := thickness()
	var bg := Color(UiTheme.PANEL, 0.92)
	draw_rect(Rect2(0, 0, size.x, t), bg)
	draw_rect(Rect2(0, 0, t, size.y), bg)
	draw_line(Vector2(t, t), Vector2(size.x, t), UiTheme.EDGE, 1.0)
	draw_line(Vector2(t, t), Vector2(t, size.y), UiTheme.EDGE, 1.0)
	var font := get_theme_default_font()
	var fs := roundi(9 * ui_scale)
	var step := _step()
	var origin: Vector2 = global_position
	# Along the top: page x under each screen column of the strip.
	var x0: float = main.view.to_page(origin + Vector2(t, t * 0.5)).x
	var x1: float = main.view.to_page(origin + Vector2(size.x, t * 0.5)).x
	var lo := floorf(minf(x0, x1) / (step / 5.0)) * (step / 5.0)
	var v := lo
	while v <= maxf(x0, x1):
		var sx: float = (main.view.transform * Vector2(v, main.view.to_page(origin + Vector2(t, t)).y) - origin).x
		if sx >= t and sx <= size.x:
			var major := is_zero_approx(fmod(absf(v), step))
			draw_line(Vector2(sx, t), Vector2(sx, t * (0.35 if major else 0.7)), UiTheme.DIM, 1.0)
			if major:
				draw_string(font, Vector2(sx + 2, t * 0.55), str(int(v)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.DIM)
		v += step / 5.0
	# Down the left: page y.
	var y0: float = main.view.to_page(origin + Vector2(t * 0.5, t)).y
	var y1: float = main.view.to_page(origin + Vector2(t * 0.5, size.y)).y
	v = floorf(minf(y0, y1) / (step / 5.0)) * (step / 5.0)
	while v <= maxf(y0, y1):
		var sy: float = (main.view.transform * Vector2(main.view.to_page(origin + Vector2(t, t)).x, v) - origin).y
		if sy >= t and sy <= size.y:
			var major := is_zero_approx(fmod(absf(v), step))
			draw_line(Vector2(t, sy), Vector2(t * (0.35 if major else 0.7), sy), UiTheme.DIM, 1.0)
			if major:
				draw_set_transform(Vector2(t * 0.55, sy - 2), -PI * 0.5)
				draw_string(font, Vector2.ZERO, str(int(v)), HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.DIM)
				draw_set_transform(Vector2.ZERO)
		v += step / 5.0

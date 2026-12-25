class_name Navigator
extends Control

## CSP's navigator: the whole page small, the part of it on screen outlined;
## press or drag on it to bring that part of the page to the middle of the
## canvas. The layers are drawn from their own viewports (blend modes left
## out: it is a map, not the picture), refreshed a few times a second while
## it shows.

var main: Node
var _since := 0.0


func _ready() -> void:
	material = Layer.premul_material()  # the layers' viewports hold colour times alpha
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_meta("ui_name", "Navigator")


func _process(delta: float) -> void:
	_since += delta
	if is_visible_in_tree() and _since > 0.25:
		_since = 0.0
		queue_redraw()


## Where the page sits in the control, kept to its proportions.
func _page_rect() -> Rect2:
	var page: Vector2 = main.view.page_size
	var k := minf(size.x / page.x, size.y / page.y)
	var s := page * k
	return Rect2((size - s) * 0.5, s)


func _draw() -> void:
	if main == null:
		return
	if main.no_drawing:  # the blank page under the cover is no drawing to show
		var font := get_theme_default_font()
		var fs := get_theme_default_font_size()
		var w := font.get_string_size("No drawing open", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2((size.x - w) * 0.5, size.y * 0.5 + fs * 0.35), "No drawing open", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.DIM)
		return
	var r := _page_rect()
	draw_rect(r, CanvasView.PAPER)
	for layer in main.layers:
		if layer.visible and layer.shown_by_folders and layer.kind not in ["adjust", "folder"]:
			var a: Rect2i = layer.area()  # its viewport covers only what is drawn on
			if a.has_area():
				var kk: float = r.size.x / main.view.page_size.x
				draw_texture_rect(layer.ink.get_texture(), Rect2(r.position + Vector2(a.position) * kk, Vector2(a.size) * kk), false, Color(1, 1, 1, layer.opacity))
	if not main.settings.get_value("canvas", "navigator_frame"):
		draw_rect(r, UiTheme.DIM, false, 1.0)
		return
	# What the canvas shows, as a quadrilateral (the view may be turned).
	var k: float = r.size.x / main.view.page_size.x
	var c: Rect2 = main.canvas_rect
	var outline := PackedVector2Array()
	for p in [c.position, Vector2(c.end.x, c.position.y), c.end, Vector2(c.position.x, c.end.y), c.position]:
		outline.append(r.position + main.view.to_page(p) * k)
	draw_polyline(outline, UiTheme.ACCENT, 2.0 * main.ui_scale, true)
	draw_rect(r, UiTheme.DIM, false, 1.0)


func _gui_input(e: InputEvent) -> void:
	var press: bool = (e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT) or (e is InputEventScreenTouch and e.pressed)
	var drag: bool = (e is InputEventMouseMotion and (e.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0) or e is InputEventScreenDrag
	if press or drag:
		var r := _page_rect()
		var page_point: Vector2 = (e.position - r.position) / (r.size.x / main.view.page_size.x)
		main.view._place(page_point, main.canvas_rect.get_center())
		queue_redraw()
		accept_event()

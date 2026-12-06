class_name CanvasBusy
extends Control

## A "working" mode over the canvas: the page dimmed, a spinner and a few words in the canvas's middle,
## and every click and key outside the panel that asked for it stopped until it ends. Any tool
## can use it through main.gd's _busy_canvas and _free_canvas.

signal cancelled  # Escape while it shows

var words := ""
var where := Callable()  # -> Rect2: the canvas's room on screen, the card in its middle
var keep: Control  # the panel that asked: it alone stays usable
var ui := 1.0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	set_meta("ui_name", "Canvas_busy")


func _process(_delta: float) -> void:
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	accept_event()  # the canvas and the bars wait


func _input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus and keep and keep.is_ancestor_of(focus):
		return  # typing in the panel that asked
	get_viewport().set_input_as_handled()
	if e.keycode == KEY_ESCAPE and not e.echo:
		cancelled.emit()


func _draw() -> void:
	var whole := Rect2(Vector2.ZERO, size)
	draw_rect(whole, Color(UiTheme.DOCK, 0.45))
	var page: Rect2 = where.call() if where.is_valid() else whole
	page = page.intersection(whole) if page.intersects(whole) else whole
	var font := get_theme_default_font()
	var px := UiTheme.font_px(13.0, ui)
	var text_w := font.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var spin := 22.0 * ui
	var pad := Vector2(18, 14) * ui
	var card_size := Vector2(spin + 12.0 * ui + text_w, maxf(spin, px * 1.3)) + pad * 2.0
	var card := Rect2(page.get_center() - card_size * 0.5, card_size).abs()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.DOCK
	skin.set_corner_radius_all(roundi(12 * ui))
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(ui)))
	skin.shadow_color = Color(0, 0, 0, 0.18)
	skin.shadow_size = roundi(14 * ui)
	draw_style_box(skin, card)
	var centre := card.position + Vector2(pad.x + spin * 0.5, card.size.y * 0.5)
	var a := Time.get_ticks_msec() / 1000.0 * TAU
	draw_arc(centre, spin * 0.5 - ui, 0.0, TAU, 32, Color(UiTheme.ACCENT, 0.2), 2.5 * ui, true)
	draw_arc(centre, spin * 0.5 - ui, a, a + TAU * 0.3, 16, UiTheme.ACCENT, 2.5 * ui, true)
	var baseline := card.position.y + (card.size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
	draw_string(font, Vector2(centre.x + spin * 0.5 + 12.0 * ui, baseline), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.TEXT)

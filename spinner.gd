class_name Spinner
extends Control

## The turning arc CanvasBusy draws, as a control of its own, with optional words beside it.

var words := ""
var ui := 1.0


func _init(scale := 1.0, text := "") -> void:
	ui = scale
	words = text
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(_text_w() + (30.0 if words != "" else 22.0) * ui, 22.0 * ui)


func _text_w() -> float:
	if words == "":
		return 0.0
	return get_theme_default_font().get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTheme.font_px(13.0, ui)).x


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var spin := 18.0 * ui
	var centre := Vector2(spin * 0.5 + 2.0 * ui, size.y * 0.5)
	var a := Time.get_ticks_msec() / 1000.0 * TAU
	draw_arc(centre, spin * 0.5 - ui, 0.0, TAU, 32, Color(UiTheme.ACCENT, 0.2), 2.5 * ui, true)
	draw_arc(centre, spin * 0.5 - ui, a, a + TAU * 0.3, 16, UiTheme.ACCENT, 2.5 * ui, true)
	if words != "":
		var font := get_theme_default_font()
		var px := UiTheme.font_px(13.0, ui)
		var baseline := (size.y + font.get_ascent(px) - font.get_descent(px)) * 0.5
		draw_string(font, Vector2(spin + 10.0 * ui, baseline), words, HORIZONTAL_ALIGNMENT_LEFT, -1, px, UiTheme.DIM)

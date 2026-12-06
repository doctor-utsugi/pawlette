class_name SupportPanel
extends Control

## The desktop's now-and-then ask for a tip: a palette of the app's colours with one place
## left open beside a thank-you, Buy us a coffee (Ko-fi) and Not now, and a way to stop the asking.

signal chosen(answer: String)  # "support", "later" or "never"

const SWATCHES := ["#3d6cf0", "#f2a03d", "#e2738a", "#27ad9d", "#1d2030", "#ffd96b", "#8f9d62", "#7d6bf0"]


func open(ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(24 * ui_scale))
	panel.add_child(row)
	var palette := Control.new()
	palette.custom_minimum_size = Vector2(132, 132) * ui_scale
	palette.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	palette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	palette.draw.connect(_draw_palette.bind(palette, ui_scale))
	row.add_child(palette)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(10 * ui_scale))
	box.custom_minimum_size.x = 340 * ui_scale
	row.add_child(box)
	var title := Label.new()
	title.text = "Buy us a coffee for Pawlette"
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	var words := Label.new()
	words.text = "Thank you for drawing with Pawlette. A very small team keeps the app free and without ads, mostly powered by the coffee we drink while building it. If you enjoy using Pawlette, you can leave an optional tip on Ko-fi to help buy our next cup."
	words.add_theme_color_override("font_color", UiTheme.DIM.darkened(0.25))
	words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(words)
	var small := Label.new()
	small.text = "One-off or monthly, any amount."
	small.theme_type_variation = "Hint"
	box.add_child(small)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", roundi(8 * ui_scale))
	box.add_child(buttons)
	for b: Array in [["Buy us a coffee", "support", "Support_yes", "PrimaryButton", 1.4], ["Not now", "later", "Support_later", "DialogButton", 1.0]]:
		var button := Button.new()
		button.text = b[0]
		button.theme_type_variation = b[3]
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size.y = 42 * ui_scale
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.size_flags_stretch_ratio = b[4]
		button.set_meta("ui_name", b[2])
		if b[1] == "support":
			button.icon = UiTheme.icon("heart")
		button.pressed.connect(_answer.bind(b[1]))
		buttons.add_child(button)
	var never := LinkButton.new()
	never.text = "Don't show this again"
	never.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	never.focus_mode = Control.FOCUS_NONE
	never.add_theme_color_override("font_color", UiTheme.DIM.darkened(0.2))
	never.add_theme_color_override("font_hover_color", UiTheme.TEXT)
	never.set_meta("ui_name", "Support_never")
	never.pressed.connect(_answer.bind("never"))
	box.add_child(never)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


## Eight of the app's colours and an open place for one more, three to a row.
func _draw_palette(c: Control, ui_scale: float) -> void:
	var gap := 8.0 * ui_scale
	var side := (minf(c.size.x, c.size.y) - 2.0 * gap) / 3.0
	for k in 9:
		var centre := Vector2(k % 3, k / 3) * (side + gap) + Vector2.ONE * side * 0.5
		if k < SWATCHES.size():
			c.draw_circle(centre, side * 0.5, Color(SWATCHES[k]), true, -1.0, true)
			continue
		var edge := Color("#b9b3a8")
		var r := side * 0.5 - ui_scale
		for n in 12:  # a dashed ring
			var a := TAU * n / 12.0
			c.draw_arc(centre, r, a, a + TAU / 24.0, 4, edge, 2.0 * ui_scale, true)
		var arm := side * 0.18
		c.draw_line(centre - Vector2(arm, 0), centre + Vector2(arm, 0), edge, 2.4 * ui_scale, true)
		c.draw_line(centre - Vector2(0, arm), centre + Vector2(0, arm), edge, 2.4 * ui_scale, true)


func _answer(what: String) -> void:
	chosen.emit(what)
	queue_free()


func close() -> void:
	_answer("later")


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		_answer("later")


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		_answer("later")  # a tap outside the sheet

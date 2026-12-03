class_name ThemePanel
extends Control

## The app's colours: a theme to pick from THEMES, each shown by its own
## surfaces and accent; picking one keeps it and builds the interface again
## in it (see main.gd).

signal chosen(name: String)
signal closed


func open(current: String, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	var title := Label.new()
	title.text = "Theme"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(4 * 128, minf(5 * 88, size.y / ui_scale - 160)) * ui_scale
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	for t: Array in UiTheme.THEMES:
		var c := UiTheme.theme_colors(t[0])
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = t[0] == current
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(120, 80) * ui_scale
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = t[0] + (" (dark)" if c["dark"] else "")
		b.set_meta("ui_name", "Theme_" + t[0])
		b.pressed.connect(func() -> void:
			chosen.emit(t[0])
			close())
		grid.add_child(b)
		# The theme in small: its dock, a button, the accent, and its name in its text colour.
		var swatch := _Swatch.new()
		swatch.colors = c
		swatch.label = t[0]
		swatch.ui_scale = ui_scale
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		swatch.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(6 * ui_scale))
		b.add_child(swatch)
	var cancel := Button.new()
	cancel.text = "Close"
	cancel.icon = UiTheme.icon("x")
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.set_meta("ui_name", "Theme_close")
	cancel.pressed.connect(close)
	box.add_child(cancel)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


class _Swatch:
	extends Control

	var colors := {}
	var label := ""
	var ui_scale := 1.0

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, colors["dock"])
		draw_rect(r, colors["edge"], false, 1.0)
		var s := ui_scale
		draw_rect(Rect2(Vector2(6, 6) * s, Vector2(size.x - 12 * s, 14 * s)), colors["button"])
		draw_rect(Rect2(Vector2(6, 6) * s, Vector2(size.x * 0.45, 14 * s)), colors["accent"])
		draw_rect(Rect2(Vector2(6 * s, 24 * s), Vector2(size.x - 12 * s, 8 * s)), colors["inset"])
		var font := get_theme_default_font()
		var fs := roundi(13 * s)
		draw_string(font, Vector2(6 * s, size.y - 8 * s), label, HORIZONTAL_ALIGNMENT_LEFT, size.x - 12 * s, fs, colors["text"])

class_name SlidersPanel
extends Control

## A few settings as sliders beside the page, each applied as it is dragged (CSP's small
## effect dialogs: watercolour edge, and the like). Done keeps them, Cancel puts back how
## they were when it opened.

signal closed

var _undo: Callable
var _host: AuxPanel


## `rows`: [label, ui name, least, most, now, suffix, set(value)]; `undo` restores the opening values.
## With `host`, the sliders open as a page of that tool column instead of a sheet; `extra` goes under them.
func open(scale: float, title: String, rows: Array, undo: Callable, host: AuxPanel = null, extra: Control = null) -> void:
	_undo = undo
	_host = host
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page beside it stays in view
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var box := VBoxContainer.new()
	if host:
		panel.free()
		host.open_page(title, box, close)
	else:
		add_child(panel)
		box.custom_minimum_size.x = 360 * scale
		panel.add_child(box)
		var head := Label.new()
		head.text = title
		head.theme_type_variation = "Heading"
		box.add_child(head)
	for r: Array in rows:
		var s := ValueSlider.new()
		s.label = r[0]
		s.linear = true
		s.min_value = r[2]
		s.max_value = r[3]
		s.value = r[4]
		s.suffix = r[5]
		s.custom_minimum_size.y = 34 * scale
		s.set_meta("ui_name", r[1])
		s.value_changed.connect(r[6])
		box.add_child(s)
	if extra:
		box.add_child(extra)
	var row := HBoxContainer.new()
	box.add_child(row)
	for b in [["Done", "check", "Sliders_done", close], ["Cancel", "x", "Sliders_cancel", func() -> void:
			_undo.call()
			close()]]:
		var btn := Button.new()
		btn.text = b[0]
		btn.icon = UiTheme.icon(b[1])
		btn.focus_mode = Control.FOCUS_NONE
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.set_meta("ui_name", b[2])
		btn.pressed.connect(b[3])
		row.add_child(btn)
	if host:
		return
	await get_tree().process_frame
	UiTheme.place(self, panel)


func close() -> void:
	if is_instance_valid(_host):
		_host.close_page()
	closed.emit()
	queue_free()

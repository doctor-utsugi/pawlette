class_name RecoveryPanel
extends Control

## Offered at start when Pawlette did not close properly last time and a
## recovery copy of the drawing differs from the drawing as saved: recover
## the copy, or keep the drawing as it is. A sheet, as every dialog is; it
## does not close on a tap outside, the choice has to be made.

signal chosen(recover: bool)

func open(drawing: String, copy_time: String, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(12 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Pawlette did not close properly"
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(title)
	var text := Label.new()
	text.text = ("A recovery copy of \"%s\" was kept at %s, and it is not the same as the drawing as last saved. " +
			"Recovering puts the copy in its place; the drawing as it was is kept beside it, " +
			"named \"(before recovery)\", so nothing is lost either way.") % [drawing, copy_time]
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 420 * ui_scale  # a dialog in the middle: room for the words
	box.add_child(text)
	for pair in [["Recover the copy", true, "Recover_yes", "history"], ["Keep the drawing as it is", false, "Recover_no", "check"]]:
		var b := Button.new()
		b.text = pair[0]
		b.icon = UiTheme.icon(pair[3])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 48 * ui_scale
		b.set_meta("ui_name", pair[2])
		b.pressed.connect(func() -> void:
			chosen.emit(pair[1])
			queue_free())
		box.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


func close() -> void:
	pass  # a tap outside does not close it: only a choice does


func _gui_input(_e: InputEvent) -> void:
	accept_event()

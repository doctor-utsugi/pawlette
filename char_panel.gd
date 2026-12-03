class_name CharPanel
extends Control

## CSP's special characters: the marks lettering wants that a keyboard hides, a tap each.

signal chosen(ch: String)
signal closed

const GROUPS := [["Comic", "♥ ♡ ♪ ♫ ★ ☆ ‼ ⁉ ⁈ ！ ？ … ‥ 〜 ～ ー ・ ※ ♨ ☀ ☁ ☂ ☃ ✿ ❀ ☺ ☹"],
		["Brackets", "「 」 『 』 （ ） 【 】 《 》 〈 〉 〔 〕 ［ ］ “ ” ‘ ’ « » ‹ ›"],
		["Marks", "• · ° ′ ″ † ‡ § ¶ © ® ™ ← → ↑ ↓ ↗ ↘ ○ ● ◎ ◇ ◆ □ ■ △ ▲ ▽ ▼ ✓ ✗ × ÷ ± ∞ ≠ ≒"],
		["Letters", "á é í ó ú ñ ü ç Á É Í Ó Ú Ñ Ü ¿ ¡ ß ø å æ œ"]]


func open(ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 460 * ui_scale
	panel.add_child(box)
	var head := Label.new()
	head.text = "Special characters"
	head.theme_type_variation = "Heading"
	box.add_child(head)
	for g: Array in GROUPS:
		var cap := Label.new()
		cap.text = String(g[0]).to_upper()
		cap.theme_type_variation = "Caption"
		box.add_child(cap)
		var grid := HFlowContainer.new()
		box.add_child(grid)
		for ch in String(g[1]).split(" ", false):
			var b := Button.new()
			b.text = ch
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(44, 44) * ui_scale
			b.set_meta("ui_name", "Char_%d" % ch.unicode_at(0))
			b.pressed.connect(func() -> void: chosen.emit(ch))
			grid.add_child(b)
	var done := Button.new()
	done.text = "Done"
	done.icon = UiTheme.icon("check")
	done.focus_mode = Control.FOCUS_NONE
	done.set_meta("ui_name", "Char_done")
	done.pressed.connect(close)
	box.add_child(done)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		close()
	accept_event()

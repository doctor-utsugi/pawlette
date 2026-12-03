class_name PrintPreviewPanel
extends Control

## CSP's print preview: the page as it will print, its size on paper, and for a comic page what
## goes out (finished size, with bleed, with crop marks) before anything is sent.

signal printed
signal area_chosen(area: String)
signal closed

var _ui_scale := 1.0
var _picture: TextureRect
var _size_label: Label


func open(ui_scale: float, img: Image, comic: bool, area: String) -> void:
	_ui_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 480 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Print preview"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	_picture = TextureRect.new()
	_picture.custom_minimum_size = Vector2(460, 560) * ui_scale
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.set_meta("ui_name", "Print_preview")
	var desk := PanelContainer.new()  # a darker desk under the paper, so its edge shows
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.45, 0.45, 0.48)
	style.set_content_margin_all(8 * ui_scale)
	desk.add_theme_stylebox_override("panel", style)
	desk.add_child(_picture)
	box.add_child(desk)
	_size_label = Label.new()
	_size_label.theme_type_variation = "Caption"
	box.add_child(_size_label)
	if comic:
		var row := HBoxContainer.new()
		box.add_child(row)
		var group := ButtonGroup.new()
		for a in [["Finished size", "trim"], ["With bleed", "bleed"], ["With crop marks", "marks"]]:
			var b := Button.new()
			b.text = a[0]
			b.toggle_mode = true
			b.button_group = group
			b.button_pressed = a[1] == area
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.set_meta("ui_name", "Print_area_" + a[1])
			b.pressed.connect(func() -> void: area_chosen.emit(a[1]))
			row.add_child(b)
	var actions := HBoxContainer.new()
	box.add_child(actions)
	var go := _button("Print", "printer", "Print_go", actions)
	go.pressed.connect(func() -> void:
		printed.emit()
		close())
	var shut := _button("Cancel", "x", "Print_cancel", actions)
	shut.pressed.connect(close)
	show_page(img)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


## The page as it prints now, and its size on paper at 300 dpi.
func show_page(img: Image) -> void:
	var small := img.duplicate() as Image
	var k := minf(1.0, 900.0 / maxf(small.get_width(), small.get_height()))
	small.resize(maxi(1, roundi(small.get_width() * k)), maxi(1, roundi(small.get_height() * k)), Image.INTERPOLATE_BILINEAR)
	_picture.texture = ImageTexture.create_from_image(small)
	_size_label.text = "%d × %d px, %.0f × %.0f mm at 300 dpi" % [img.get_width(), img.get_height(), img.get_width() / 300.0 * 25.4, img.get_height() / 300.0 * 25.4]


func _button(text: String, icon: String, ui_name: String, parent: Control) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 40 * _ui_scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

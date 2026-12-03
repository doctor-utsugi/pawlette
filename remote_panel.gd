class_name RemotePanel
extends Control

## The phone remote: on or off, its address and QR code, and the phone's buttons.

signal toggled(on: bool)
signal edit_buttons
signal closed


func open(running: bool, urls: PackedStringArray, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420 * ui_scale
	box.add_theme_constant_override("separation", roundi(10 * ui_scale))
	panel.add_child(box)
	var title := Label.new()
	title.text = "Phone as remote"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var about := Label.new()
	about.text = "A phone on the same Wi-Fi opens a page of shortcut buttons (undo, tools, brush size...) and each tap acts here, as CSP's companion mode. Nothing leaves your network."
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(about)
	var power := Button.new()
	power.text = "Turn off" if running else "Turn on"
	power.icon = UiTheme.icon("power")
	power.focus_mode = Control.FOCUS_NONE
	power.custom_minimum_size.y = 44 * ui_scale
	power.set_meta("ui_name", "Remote_power")
	power.pressed.connect(func() -> void:
		toggled.emit(not running)
		close())
	box.add_child(power)
	if running:
		if urls.is_empty():
			var none := Label.new()
			none.text = "No local network found: join a Wi-Fi network first."
			none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			box.add_child(none)
		else:
			var addr := Label.new()
			addr.text = "On the phone, open:\n" + "\n".join(urls)
			addr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			addr.set_meta("ui_name", "Remote_url")
			box.add_child(addr)
			var qr := TextureRect.new()
			qr.texture = _qr(urls[0])
			qr.custom_minimum_size = Vector2(200, 200) * ui_scale
			qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			qr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			box.add_child(qr)
	for item in [["Phone buttons...", "settings", "Remote_buttons", edit_buttons], ["Close", "x", "Remote_close", null]]:
		var b := Button.new()
		b.text = item[0]
		b.icon = UiTheme.icon(item[1])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 40 * ui_scale
		b.set_meta("ui_name", item[2])
		var sig: Variant = item[3]
		b.pressed.connect(func() -> void:
			if sig != null:
				(sig as Signal).emit()
			close())
		box.add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "dialog")


## The address as a QR code, a white margin round it so phones read it.
func _qr(text: String) -> Texture2D:
	var code: Dictionary = Formats.qr(text)
	if code.is_empty():
		return null
	var n: int = code["size"]
	var dark: PackedByteArray = code["dark"]
	var img := Image.create(n + 8, n + 8, false, Image.FORMAT_L8)
	img.fill(Color.WHITE)
	for y in n:
		for x in n:
			if dark[y * n + x]:
				img.set_pixel(x + 4, y + 4, Color.BLACK)
	return ImageTexture.create_from_image(img)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed:
		close()

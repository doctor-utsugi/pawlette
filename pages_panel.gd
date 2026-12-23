class_name PagesPanel
extends Control

## A comic's pages, as CSP's page manager: each page's thumbnail, laid out
## as facing pages (the first alone, on the right, as a book opens), to go
## to one; and add, duplicate, delete or move the current one.

signal action(what: String, page: int)
signal closed

var ui_scale := 1.0
var covers: Array = []  # the pages that are covers, shown so rather than numbered
var right_bound := false  # manga: the first page alone on the left, each spread's later page on the left
var _list: GridContainer
var _panel: PanelContainer


func open(thumbs: Array, current: int, scale: float) -> void:
	ui_scale = scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = PanelContainer.new()
	add_child(_panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360 * ui_scale
	_panel.add_child(box)
	var title := Label.new()
	title.text = "Pages"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.custom_minimum_size.y = minf(420, size.y / ui_scale - 260) * ui_scale
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_list = GridContainer.new()
	_list.columns = 2
	_list.add_theme_constant_override("h_separation", 0)  # a spread's two pages meet at the fold
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)
	var ops := GridContainer.new()
	ops.columns = 3
	box.add_child(ops)
	for op in [["Add after", "add", "file-plus"], ["Add before", "add_before", "file-plus"], ["Copy", "duplicate", "copy-plus"],
			["Delete", "delete", "trash-2"], ["Earlier", "up", "chevron-left"], ["Later", "down", "chevron-right"],
			["Spread", "spread", "book-open"], ["Cover", "cover", "bookmark-plus"], ["Template", "template", "layout-dashboard"],
			["Import", "import", "import"], ["Replace", "replace", "refresh-cw"], ["Close", "close", "x"]]:
		var b := Button.new()
		b.text = op[0]
		b.icon = UiTheme.icon(op[2])
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Pages_" + op[1])
		b.pressed.connect(func() -> void:
			if op[1] == "close":
				close()
			else:
				action.emit(op[1], -1))
		ops.add_child(b)
	refresh(thumbs, current)
	await get_tree().process_frame
	_panel.reset_size()
	UiTheme.place(self, _panel)


func refresh(thumbs: Array, current: int) -> void:
	for c in _list.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	var side := Vector2(150, 190) * ui_scale
	# The first page on its own, then the spreads, each pair read as the book opens.
	var order := [-1]
	order.append_array(range(thumbs.size()))
	if right_bound:
		order = [0, -1]
		for k in range(1, thumbs.size(), 2):
			order.append_array([k + 1, k] if k + 1 < thumbs.size() else [-1, k])
	for k: int in order:
		if k < 0:
			var lead := Control.new()
			lead.custom_minimum_size = side
			lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_list.add_child(lead)
			continue
		var b := Button.new()
		b.toggle_mode = true
		b.button_pressed = k == current  # the one open, lit
		# The page itself filling the button (an icon is held small by the
		# theme), its number under it.
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(6 * ui_scale))
		b.add_child(col)
		var pic := TextureRect.new()
		pic.texture = ImageTexture.create_from_image(thumbs[k]) if thumbs[k] is Image else UiTheme.icon("files")
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pic.modulate = Color.WHITE if thumbs[k] is Image else UiTheme.DIM
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(pic)
		var num := Label.new()
		num.text = "Cover" if k in covers else str(k + 1)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if k == current:
			num.add_theme_color_override("font_color", Color.WHITE)
			if not thumbs[k] is Image:
				pic.modulate = Color.WHITE
		col.add_child(num)
		b.custom_minimum_size = side
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Page %d" % (k + 1) + ("" if thumbs[k] is Image else " (not seen since the drawing opened)")
		b.set_meta("ui_name", "Page_%d" % (k + 1))
		b.pressed.connect(func() -> void: action.emit("goto", k))
		_list.add_child(b)


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

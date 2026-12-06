class_name FolioPanel
extends Control

## The work's page numbers (CSP EX's folio): on or off, the first number,
## where on the page, how big, and whether the first page is a right-hand one.
## Every change shows at once on the page; Close keeps them.

signal changed(folio: Dictionary)
signal closed

const PLACES := [["bottom_center", "Bottom, centre"], ["bottom_outer", "Bottom, outer corner"], ["bottom_inner", "Bottom, inner corner"],
		["top_outer", "Top, outer corner"], ["top_center", "Top, centre"]]

var folio := {}


func open(f: Dictionary, ui_scale: float) -> void:
	folio = {"on": true, "start": 1, "place": "bottom_center", "size": 36.0, "first_right": true}
	folio.merge(f, true)
	if f.is_empty():
		folio["on"] = true  # opened to number the pages: on at once
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 360 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Page numbers"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var on := CheckButton.new()
	on.text = "Number the pages"
	on.button_pressed = folio["on"]
	on.focus_mode = Control.FOCUS_NONE
	on.set_meta("ui_name", "Folio_on")
	on.toggled.connect(func(v: bool) -> void:
		folio["on"] = v
		changed.emit(folio))
	box.add_child(on)
	var start := ValueSlider.new()
	start.label = "First number"
	start.linear = true
	start.suffix = ""
	start.min_value = 0.0
	start.max_value = 500.0
	start.value = float(folio["start"])
	start.default_value = 1.0
	start.custom_minimum_size.y = 32 * ui_scale
	start.set_meta("ui_name", "Folio_start")
	start.value_changed.connect(func(v: float) -> void:
		folio["start"] = roundi(v)
		changed.emit(folio))
	box.add_child(start)
	var size_s := ValueSlider.new()
	size_s.label = "Size"
	size_s.suffix = " px"
	size_s.linear = true
	size_s.min_value = 12.0
	size_s.max_value = 160.0
	size_s.value = float(folio["size"])
	size_s.default_value = 36.0
	size_s.custom_minimum_size.y = 32 * ui_scale
	size_s.set_meta("ui_name", "Folio_size")
	size_s.value_changed.connect(func(v: float) -> void:
		folio["size"] = v
		changed.emit(folio))
	box.add_child(size_s)
	var place := Button.new()
	place.icon = UiTheme.icon("hash")
	place.alignment = HORIZONTAL_ALIGNMENT_LEFT
	place.focus_mode = Control.FOCUS_NONE
	place.set_meta("ui_name", "Folio_place")
	var show_place := func() -> void:
		for p in PLACES:
			if p[0] == folio["place"]:
				place.text = "Where: " + p[1]
	show_place.call()
	Dropdown.mark(place)
	place.pressed.connect(func() -> void:
		var ids := PLACES.map(func(p: Array) -> String: return p[0])
		PickPanel.of(self, "Where", ids, PLACES.map(func(p: Array) -> String: return p[1]), folio["place"], func(v: String) -> void:
			folio["place"] = v
			show_place.call()
			changed.emit(folio)))
	box.add_child(place)
	var right := CheckButton.new()
	right.text = "The first page is a right-hand page"
	right.button_pressed = folio["first_right"]
	right.focus_mode = Control.FOCUS_NONE
	right.set_meta("ui_name", "Folio_first_right")
	right.toggled.connect(func(v: bool) -> void:
		folio["first_right"] = v
		changed.emit(folio))
	box.add_child(right)
	var close_b := Button.new()
	close_b.text = "Close"
	close_b.icon = UiTheme.icon("x")
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.set_meta("ui_name", "Folio_close")
	close_b.pressed.connect(close)
	box.add_child(close_b)
	changed.emit(folio)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

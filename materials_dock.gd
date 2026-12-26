class_name MaterialsDock
extends VBoxContainer

## MATERIALS, a folding section of the layer dock like CSP's material
## palette: a tab per category, the library as a grid of pictures, and
## buttons to keep the layer (or what is selected) as a material, bring one
## in from a file, or delete. A tap on a picture drops it on the page.

var main: Node
var ui_scale := 1.0
var category := "images"
var deleting := false
var swapping := false  # CSP's swap material: a tap replaces the picked image layer's picture
var _head: Button
var _body: VBoxContainer
var _tabs := {}
var _tab_row: HFlowContainer
var _search: LineEdit
var _filter := ""  # what the search box holds, lower case
var _delete: Button
var _grid: HFlowContainer
var _pending: Array = []  # [entry, category, button] whose picture is still to be made
var _task := -1  # the worker making one, or -1
var _made: Image = null  # what it made, taken on the main thread
var _tag := ""  # the tag the list is narrowed to ("" none)
var _tag_row: HFlowContainer
var sort_by := "name"  # CSP's sorting: "name", "date" (newest first) or "uses" (most used first)
var view_size := "large"  # CSP's thumbnail sizes: "large", "small" or "list" (with names)
var picking := false  # CSP's select with checkbox: taps pick materials for a batch delete or move
var picked: Array = []  # [entry, category] picked
var _pick_bar: HBoxContainer
var _long_press := false  # the press just now opened the properties: its release is not a tap


func setup(m: Node, scale: float, sections: DockSections) -> void:
	main = m
	ui_scale = scale
	add_theme_constant_override("separation", 0)
	_head = Button.new()
	_head.text = "Materials"
	UiTheme.dock_head(_head)
	_head.icon = UiTheme.icon("chevron-right")
	_head.set_meta("ui_name", "Materials_head")
	_head.pressed.connect(toggle)
	sections.add("materials", _head).add_child(self)
	_body = VBoxContainer.new()
	_body.visible = false
	add_child(_body)
	sections.watch("materials", _body)
	_tab_row = HFlowContainer.new()
	_body.add_child(_tab_row)
	_build_tabs()
	# Find a material by name, across the category showing.
	_search = LineEdit.new()
	_search.placeholder_text = "Find a material..."
	_search.clear_button_enabled = true
	_search.set_meta("ui_name", "Mat_search")
	_search.text_changed.connect(func(t: String) -> void:
		_filter = t.strip_edges().to_lower()
		refresh())
	_body.add_child(_search)
	_tag_row = HFlowContainer.new()
	_body.add_child(_tag_row)
	var tools := HBoxContainer.new()
	_body.add_child(tools)
	_tool("Keep the layer, or what is selected, as a material", "bookmark-plus", "Mat_save", main._run_action.bind("material_save"), tools)
	_tool("Add a material from an image file", "image-plus", "Mat_import", main._run_action.bind("material_import"), tools)
	_delete = _tool("Delete: tap a material to remove it", "trash-2", "Mat_delete", _toggle_delete, tools)
	_delete.toggle_mode = true
	var sorter := _tool("Sort: by name, newest first, most used first", "arrow-up-down", "Mat_sort", Callable(), tools)
	Dropdown.mark(sorter)
	sorter.pressed.connect(func() -> void:
		var sorts := {"name": "Sorted by name", "date": "Newest first", "uses": "Most used first"}
		PickPanel.of(self, "Sort materials", sorts.keys(), sorts.values(), sort_by, func(v: String) -> void:
			sort_by = v
			refresh()))
	var sizer := _tool("Thumbnails: large, small, or a list with names", "layout-grid", "Mat_view", Callable(), tools)
	Dropdown.mark(sizer)
	sizer.pressed.connect(func() -> void:
		PickPanel.of(self, "Thumbnails", ["large", "small", "list"], ["Large", "Small", "List with names"], view_size, func(v: String) -> void:
			view_size = v
			refresh()))
	var swapper := _tool("Swap: a tap replaces the picked image layer's picture", "repeat", "Mat_swap", Callable(), tools)
	swapper.toggle_mode = true
	swapper.toggled.connect(func(on: bool) -> void: swapping = on)
	_tool("Edit tags: rename or delete a tag on every material", "tag", "Mat_tags", func() -> void: main._edit_material_tags(), tools)
	var chooser := _tool("Pick several: delete or move them together", "square-check", "Mat_pick", Callable(), tools)
	chooser.toggle_mode = true
	chooser.toggled.connect(func(on: bool) -> void:
		picking = on
		picked.clear()
		refresh())
	_pick_bar = HBoxContainer.new()
	_pick_bar.visible = false
	_body.add_child(_pick_bar)
	_grid = HFlowContainer.new()
	_body.add_child(_grid)
	_show(category)


## A tab per category: Images, Patterns, then the user's own folders; and
## one to make a new folder.
func _build_tabs() -> void:
	for c in _tab_row.get_children():
		_tab_row.remove_child(c)
		c.queue_free()
	_tabs.clear()
	var entries := [["recent", "Recent", "history"], ["fav", "Favourites", "heart"], ["images", "Images", "images"], ["patterns", "Patterns", "grid-3x3"], ["templates", "Templates", "layers"], ["3d", "3D", "box"], ["brushes", "Brushes", "brush"], ["sets", "Sets", "palette"]]
	for f: String in Materials.folders():
		entries.append([f, f, "folder"])
	for entry in entries:
		var tab := Button.new()
		tab.text = entry[1]
		tab.icon = UiTheme.icon(entry[2])
		tab.toggle_mode = true
		tab.focus_mode = Control.FOCUS_NONE
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.custom_minimum_size.y = main.TOUCH * ui_scale
		tab.set_meta("ui_name", "Mat_tab_" + entry[0].replace(" ", "_"))
		tab.pressed.connect(_show.bind(entry[0]))
		if entry[0] in Materials.folders():
			tab.gui_input.connect(_folder_tab_input.bind(entry[0], tab))
		_tab_row.add_child(tab)
		_tabs[entry[0]] = tab
	var add := Button.new()
	add.icon = UiTheme.icon("folder-plus")
	add.tooltip_text = "New folder of materials"
	add.focus_mode = Control.FOCUS_NONE
	add.custom_minimum_size = Vector2(main.TOUCH, main.TOUCH) * ui_scale
	add.set_meta("ui_name", "Mat_new_folder")
	add.pressed.connect(func() -> void: main._new_material_folder())
	_tab_row.add_child(add)
	if category not in _tabs:
		category = "images"


## A press held on one of the user's folder tabs: rename or delete it.
func _folder_tab_input(e: InputEvent, folder: String, tab: Button) -> void:
	if not ((e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT) or e is InputEventScreenTouch) or not e.pressed:
		return
	var from := get_global_mouse_position()
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(tab) and tab.is_hovered() and get_global_mouse_position().distance_to(from) < 12.0 * ui_scale \
			and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		main._material_folder_menu(folder)


## A folder just made: its tab, shown.
func add_folder(name: String) -> void:
	_build_tabs()
	_show(name)


func _tool(tip: String, icon: String, ui_name: String, cb: Callable, parent: Control) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon)
	b.tooltip_text = tip
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(main.TOUCH, main.TOUCH) * ui_scale
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(func() -> void: main._hint_name(tip))
	if cb.is_valid():
		b.pressed.connect(cb)
	parent.add_child(b)
	return b


func toggle() -> void:
	_body.visible = not _body.visible
	if _body.visible and category == "images" and Materials.list("images").is_empty():
		_show("patterns")  # nothing kept yet: the built-in patterns are something to use at once
	_head.icon = UiTheme.icon("chevron-down" if _body.visible else "chevron-right")
	if _body.visible:
		refresh()
	main._layout.call_deferred()
	main._report_buttons.call_deferred()


func is_open() -> bool:
	return _body.visible


## What the materials list takes below its first row: a squeezed panel can give it up and still
## show its tabs, tools and a row of materials.
func past_first_row() -> float:
	var row := 0.0
	for c: Control in _grid.get_children():
		if c.visible:
			row = c.get_combined_minimum_size().y
			break
	return maxf(_grid.get_combined_minimum_size().y - row, 0.0)


func open() -> void:
	if not _body.visible:
		toggle()


func _show(which: String) -> void:
	category = which
	for k: String in _tabs:
		_tabs[k].button_pressed = k == which
	refresh()
	main._report_buttons.call_deferred()


func _toggle_delete() -> void:
	deleting = _delete.button_pressed
	refresh()


func refresh() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)  # the pressed one may be among them, still in its signal
		c.queue_free()
	_pending = _pending.filter(func(p: Array) -> bool: return _task >= 0 and p == _pending[0])  # only the one being made
	if not _body.visible:
		return
	var t0 := Time.get_ticks_msec()
	var side: float = main.TOUCH * 1.5 * ui_scale
	var items := []  # [entry, its category]: the Recent tab mixes them
	if category == "recent":
		for r: Array in main.recent_materials:
			if Materials.list(r[1]).any(func(e: Dictionary) -> bool: return e["name"] == r[0]["name"] and e["path"] == r[0]["path"]):
				items.append(r)
	elif category == "fav":
		items = _everything().filter(func(it: Array) -> bool: return Materials.info(it[0])["fav"])
	else:
		for entry: Dictionary in Materials.list(category):
			items.append([entry, category])
	_fill_tags(items)
	if _tag != "":
		items = items.filter(func(it: Array) -> bool:
			return _tag in Materials.info(it[0])["tags"] or (it[0]["path"] != "" and Materials.kind_tag(it[0]["path"]) == _tag))
	if sort_by != "name" and category != "recent":
		var field := "added" if sort_by == "date" else "uses"
		items.sort_custom(func(a: Array, b: Array) -> bool: return int(Materials.info(a[0])[field]) > int(Materials.info(b[0])[field]))
	if view_size == "small":
		side *= 0.66
	_pick_bar.visible = picking
	if picking:
		_fill_pick_bar()
	for item: Array in items:
		var entry: Dictionary = item[0]
		var cat: String = item[1]
		if deleting and entry["path"] == "":
			continue  # built in: nothing to delete
		if _filter != "" and not String(entry["name"]).to_lower().contains(_filter):
			continue
		var b := Button.new()
		if picking and _is_picked(entry):
			b.self_modulate = UiTheme.ACCENT.lightened(0.45)
		b.button_down.connect(_watch_long_press.bind(entry, cat, b))
		if view_size == "list" and cat != "brushes":
			b.text = entry["name"]
			b.clip_text = true
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.icon = Materials.thumbnail(entry, cat)
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", roundi(side * 0.6))
			for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
				b.add_theme_color_override(state, Color.WHITE)
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(side * 3.0, side * 0.7)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.set_meta("ui_name", "Mat_%s_%s" % [cat, entry["name"].replace(" ", "_")])
			b.pressed.connect(_pick.bind(entry, cat))
			_grid.add_child(b)
			if b.icon == null:
				_pending.append([entry, cat, b])
			continue
		if cat == "brushes":  # a sub tool: its name, no picture to make
			b.text = entry["name"]
			b.icon = UiTheme.icon("brush")
			b.clip_text = true
			b.tooltip_text = ("Delete " if deleting else "") + entry["name"]
			b.focus_mode = Control.FOCUS_NONE
			b.custom_minimum_size = Vector2(side * 2.0, main.TOUCH * ui_scale)
			b.set_meta("ui_name", "Mat_brushes_" + entry["name"].replace(" ", "_"))
			b.pressed.connect(_pick.bind(entry, cat))
			_grid.add_child(b)
			continue
		b.icon = Materials.thumbnail(entry, cat)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_color_override("icon_normal_color", Color.WHITE)  # the picture as it is, not tinted by the theme
		b.add_theme_color_override("icon_hover_color", Color.WHITE)
		b.add_theme_color_override("icon_pressed_color", Color.WHITE)
		b.add_theme_color_override("icon_focus_color", Color.WHITE)
		b.tooltip_text = ("Delete " if deleting else "") + entry["name"]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(side, side)
		b.set_meta("ui_name", "Mat_%s_%s" % [cat, entry["name"].replace(" ", "_")])
		b.pressed.connect(_pick.bind(entry, cat))
		if cat in ["images", "patterns"] or cat not in Materials.CATEGORIES:
			b.button_down.connect(func() -> void: main._material_press(entry, cat, b))  # it may be dragged onto the page
		_grid.add_child(b)
		if b.icon == null:
			_pending.append([entry, cat, b])
	if _grid.get_child_count() == 0:
		var none := Label.new()
		none.text = ("Nothing called that here" if _filter != "" else
				"Nothing kept yet. The bookmark keeps the layer (or what is selected); the picture button adds an image file") if not deleting else "Nothing of yours to delete"
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		none.custom_minimum_size.x = side * 3
		none.theme_type_variation = "Caption"
		_grid.add_child(none)
	print("PENMATS refresh category=%s n=%d ms=%d" % [category, _grid.get_child_count(), Time.get_ticks_msec() - t0])


func _pick(entry: Dictionary, cat := "") -> void:
	if _long_press:
		_long_press = false
		return
	if picking:
		if _is_picked(entry):
			picked = picked.filter(func(it: Array) -> bool: return it[0]["path"] != entry["path"] or it[0]["name"] != entry["name"])
		else:
			picked.append([entry, cat if cat != "" else category])
		refresh()
		return
	if deleting:
		var gone := Materials.remove(entry)
		print("PENMATERIAL deleted=%s ok=%s" % [entry["name"].replace(" ", "_"), gone])
		_delete.button_pressed = false
		deleting = false
		refresh()
		main._report_buttons.call_deferred()
		return
	main._use_material(entry, cat if cat != "" else category)


## Every material in the library, [entry, category]: the categories, then the user's folders.
func _everything() -> Array:
	var out := []
	for c: String in Materials.CATEGORIES + Materials.folders():
		for e: Dictionary in Materials.list(c):
			out.append([e, c])
	return out


## CSP's tag list: the kinds and the user's tags of what the tab holds, a tap narrowing to one.
func _fill_tags(items: Array) -> void:
	for c in _tag_row.get_children():
		_tag_row.remove_child(c)
		c.queue_free()
	var tags := {}
	for it: Array in items:
		if it[0]["path"] != "":
			tags[Materials.kind_tag(it[0]["path"])] = true
		for t in Materials.info(it[0])["tags"]:
			tags[t] = true
	if tags.size() < 2 and _tag == "":
		return
	var names := tags.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a.naturalnocasecmp_to(b) < 0)
	for t: String in names:
		var chip := Button.new()
		chip.text = t
		chip.toggle_mode = true
		chip.button_pressed = t == _tag
		chip.focus_mode = Control.FOCUS_NONE
		chip.theme_type_variation = "Caption"
		chip.set_meta("ui_name", "Mat_tag_" + t.replace(" ", "_"))
		chip.pressed.connect(func() -> void:
			_tag = "" if _tag == t else t
			refresh.call_deferred())
		_tag_row.add_child(chip)


func _is_picked(entry: Dictionary) -> bool:
	return picked.any(func(it: Array) -> bool: return it[0]["path"] == entry["path"] and it[0]["name"] == entry["name"])


func _fill_pick_bar() -> void:
	for c in _pick_bar.get_children():
		_pick_bar.remove_child(c)
		c.queue_free()
	var n := Label.new()
	n.text = "%d picked" % picked.size()
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.theme_type_variation = "Caption"
	_pick_bar.add_child(n)
	_tool("Move the picked ones to a folder", "folder-input", "Mat_pick_move", func() -> void: main._move_materials(picked), _pick_bar)
	_tool("Delete the picked ones", "trash-2", "Mat_pick_delete", func() -> void:
		var gone := 0
		for it: Array in picked:
			if Materials.remove(it[0]):
				gone += 1
		main._toast("%d materials deleted" % gone, "trash-2")
		picked.clear()
		refresh(), _pick_bar)


## CSP opens a material's properties with a double tap; on a tablet, a press held half a second.
func _watch_long_press(entry: Dictionary, cat: String, b: Button) -> void:
	var from := get_global_mouse_position()
	await get_tree().create_timer(0.5).timeout
	if is_instance_valid(b) and b.button_pressed and get_global_mouse_position().distance_to(from) < 12.0 * ui_scale \
			and (main._material_drag.is_empty() or main._material_drag.get("ghost") == null):
		_long_press = true
		main._material_drag = {}
		main._material_props(entry, cat)


## Pictures still to make are made one at a time on a worker, and each
## goes on its button as it comes: the grid shows at once, never waits.
func _process(_delta: float) -> void:
	if _task >= 0:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		var done: Array = _pending.pop_front()
		if _made:
			var b: Button = done[2]
			var tex := Materials.set_thumbnail(done[0], _made)
			if is_instance_valid(b):
				b.icon = tex
		_made = null
		if _pending.is_empty():
			print("PENMATS thumbnails done")
	while not _pending.is_empty():  # made meanwhile (the same one, twice in the queue): no second read
		var tex := Materials.thumbnail(_pending[0][0], _pending[0][1])
		if tex == null:
			break
		if is_instance_valid(_pending[0][2]):
			_pending[0][2].icon = tex
		_pending.pop_front()
	if _pending.is_empty():
		return
	var next: Array = _pending[0]
	_task = WorkerThreadPool.add_task(func() -> void: _made = Materials.thumbnail_image(next[0], next[1]))

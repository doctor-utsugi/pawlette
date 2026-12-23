class_name PoseGallery
extends VBoxContainer

## Galleries for a pose layer's figure (Body, Hands, Models, Objects), sixty to a page,
## thumbnails loaded a few a frame. In the pose browser's sheet or docked in 3D mode.

signal pose_chosen(pose: Dictionary)  # a library entry (PoseLibrary)
signal model_chosen(id: String)
signal model_added(id: String)  # another figure of that model (the 3D mode's "+")
signal anim_frame(anim: Dictionary, frame: int, first: bool)  # an animation's frame as the pose; `first`: just picked
signal anim_released  # the frame slider let go
signal prop_chosen(id: String)  # a PropLibrary entry, for the pose layer's objects
signal hair_chosen(id: String)  # a PoseHair style, "" as the figure was made, or PoseHair.NONE
signal part_chosen(kind: String, id: String)  # PoseParts ears or tail, "" for none
signal save_pose_requested(whole: bool)  # under Mine: the whole scene, or the figure's pose alone
signal scene_chosen(entry: Dictionary)  # one of the user's saved scenes (its "scene" set)

const PAGE := 60

var tab := "body"
var model_id := ""
var hair: Variant = null  # the posed figure's hairstyle; null: no figure to put one on, so no Hair tab
var parts := {}  # the posed figure's "ears" and "tail"; empty: no figure, so no tabs for them
var _words := ""
var _category := ""
var _page := 0
var _grid: GridContainer
var _scroll: ScrollContainer
var _search: LineEdit
var _cat_button: Button
var _page_label: Label
var _tabs := {}
var _scale := 1.0
var _queue: Array = []  # [entry, TextureRect] whose thumbnail is still to show
var _thumb_side := 132.0
var can_add := false  # each model with a "+" beside it, for another figure
var _anim := {}  # the animation picked, whose frames the slider goes through
var _frame_slider: ValueSlider
# Set before build() by the pose window, which lays tabs down its side and the search in its head.
var tabs_into: BoxContainer
var only: Array = []  # the tabs this window shows ([]: all of them)
var search_into: Container
var tab_height := 36.0  # a side tab's, at scale 1
var _chips: HFlowContainer  # the categories, when they are few enough to lay out
var _figure_head: Label
var _figure_grid: GridContainer
var _entry_head: Label
var _foot_turns: Array[Button] = []
var store: Settings  # where favourites ("pose"/"favorites": "kind:id") and the user's poses ("pose"/"mine") live


## `thumb_side`: a thumbnail's side at scale 1 (smaller when docked).
func build(current_model: String, ui_scale: float, start_tab := "body", thumb_side := 132.0) -> void:
	_scale = ui_scale
	_thumb_side = thumb_side
	model_id = current_model
	tab = start_tab
	var side_tabs := tabs_into != null
	var head: Container = tabs_into
	if head == null:
		head = HFlowContainer.new()
		add_child(head)
	var group := ButtonGroup.new()
	var tabs := [["fav", "Favourites", "star"], ["mine", "Mine", "bookmark"], ["body", "Body", "person-standing"], ["hand", "Hands", "hand"]]
	if AnimLibrary.has_anims():
		tabs.append(["anim", "Anim", "film"])
	tabs += [["models", "Models", "users"], ["hair", "Hair", "scissors"], ["ears", "Ears", "sparkles"], ["tail", "Tails", "sparkles"], ["props", "Objects", "box"]]
	var has := {"fav": not _favs().is_empty(), "body": not PoseLibrary.poses("body").is_empty(),
			"hand": not PoseLibrary.poses("hand").is_empty(), "models": not PoseLibrary.models().is_empty(),
			"props": not PropLibrary.all().is_empty(),  # Mine always shows: saving is done there
			"hair": hair != null and not PoseHair.list().is_empty(),
			"ears": not parts.is_empty() and not PoseParts.list("ears").is_empty(),
			"tail": not parts.is_empty() and not PoseParts.list("tail").is_empty()}
	for t in tabs:
		if not only.is_empty() and not t[0] in only:
			has[t[0]] = false
	if not has.get(tab, true):
		for t in tabs:
			if t[0] != "fav" and has.get(t[0], true):
				tab = t[0]
				break
	for t in tabs:
		var b := Button.new()
		b.visible = has.get(t[0], true)
		b.text = {"anim": "Animations", "models": "Figures"}.get(t[0], t[1]) if side_tabs else t[1]
		b.icon = UiTheme.icon(t[2])
		if side_tabs:
			_side_tab(b)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = t[0] == tab
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "PoseTab_" + t[0])
		b.pressed.connect(show_tab.bind(t[0]))
		head.add_child(b)
		_tabs[t[0]] = b
	var filters := HBoxContainer.new()
	add_child(filters)
	if side_tabs:
		_chips = HFlowContainer.new()
		_chips.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filters.add_child(_chips)
	_search = LineEdit.new()
	_search.placeholder_text = "Search..."
	_search.clear_button_enabled = true
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.set_meta("ui_name", "Pose_search")
	_search.text_changed.connect(func(t: String) -> void:
		_words = t
		_page = 0
		_fill())
	(search_into if search_into else filters).add_child(_search)
	_cat_button = Button.new()
	_cat_button.focus_mode = Control.FOCUS_NONE
	_cat_button.clip_text = true
	_cat_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cat_button.size_flags_stretch_ratio = 0.8
	_cat_button.set_meta("ui_name", "Pose_category")
	_cat_button.pressed.connect(_pick_category)
	Dropdown.mark(_cat_button)
	filters.add_child(_cat_button)
	_scroll = ScrollContainer.new()
	_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.set_meta("scroll_list", true)
	add_child(_scroll)
	var pages := VBoxContainer.new()
	pages.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pages)
	_figure_head = _group_head("Figures")  # favourites come in two groups
	pages.add_child(_figure_head)
	_figure_grid = GridContainer.new()
	pages.add_child(_figure_grid)
	_entry_head = _group_head("Poses and objects")
	pages.add_child(_entry_head)
	_grid = GridContainer.new()
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pages.add_child(_grid)
	# A Mixamo animation picked: its frames one by one, the figure posed as each.
	_frame_slider = ValueSlider.new()
	_frame_slider.linear = true
	_frame_slider.min_value = 1.0
	_frame_slider.suffix = ""
	_frame_slider.custom_minimum_size.y = 40 * _scale
	_frame_slider.set_meta("ui_name", "Anim_frame")
	_frame_slider.visible = false
	_frame_slider.value_changed.connect(func(v: float) -> void:
		if not _anim.is_empty():
			anim_frame.emit(_anim, roundi(v) - 1, false))
	_frame_slider.released.connect(func(_v: float) -> void: anim_released.emit())
	add_child(_frame_slider)
	var foot := HBoxContainer.new()
	add_child(foot)
	_foot_turns = [_small_button("chevron-left", "Pose_prev", func() -> void:
		_page = maxi(0, _page - 1)
		_fill())]
	foot.add_child(_foot_turns[0])
	_page_label = Label.new()
	_page_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_page_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_page_label.theme_type_variation = "Caption"
	foot.add_child(_page_label)
	_foot_turns.append(_small_button("chevron-right", "Pose_next", func() -> void:
		_page += 1
		_fill()))
	foot.add_child(_foot_turns[1])
	_show_category()
	_fill()
	_scroll.resized.connect(func() -> void:
		var cols := _columns()
		if cols != _grid.columns:
			_grid.columns = cols
			_figure_grid.columns = cols)


func show_tab(which: String) -> void:
	tab = which
	_page = 0
	_category = ""  # the poses' categories are not the objects'
	for k in _tabs:
		_tabs[k].set_pressed_no_signal(k == which)
	_show_category()
	_fill()


## A tab down the window's side: sign and name, filled with the accent while shown.
func _side_tab(b: Button) -> void:
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size.y = tab_height * _scale
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.ACCENT if state.contains("pressed") else UiTheme.HOVER if state == "hover" else Color(0, 0, 0, 0)
		skin.set_content_margin_all(8.0 * _scale)
		skin.set_corner_radius_all(roundi(6 * _scale))
		b.add_theme_stylebox_override(state, skin)
	for state: String in ["font_pressed_color", "font_hover_pressed_color", "icon_pressed_color", "icon_hover_pressed_color"]:
		b.add_theme_color_override(state, Color.WHITE)


func _group_head(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_color_override("font_color", UiTheme.DIM)
	label.visible = false
	return label


func _small_button(icon: String, ui_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(44, 40) * _scale
	b.set_meta("ui_name", ui_name)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _pick_category() -> void:
	var cats := [""] + _categories()
	var names := cats.map(_category_name)
	PickPanel.of(self, "Category", cats, names, _category, _set_category)


func _set_category(category: String) -> void:
	_category = category
	_page = 0
	_show_category()
	_fill()


func _show_category() -> void:
	_cat_button.text = "Category: " + _category_name(_category)


## The categories of what the tab lists.
func _categories() -> Array:
	match tab:
		"models": return PoseLibrary.model_categories()
		"props": return Array(PropLibrary.categories())
		"anim": return Array(AnimLibrary.categories())
		"body": return Array(PoseLibrary.categories())
	return []


func _category_name(category: String) -> String:
	return {"": "All", "intermediate": "Semi-anime"}.get(category, category.capitalize())


## In the window a handful of categories are buttons side by side; many stay behind one.
func _show_chips() -> void:
	if _chips == null:
		return
	for c in _chips.get_children():
		_chips.remove_child(c)
		c.queue_free()
	var cats := _categories()
	if tab == "models" and cats.size() < 2:
		cats = []
	var few := not cats.is_empty() and cats.size() <= 8
	_chips.visible = few
	_cat_button.visible = not few and not cats.is_empty()
	if not few:
		return
	var group := ButtonGroup.new()
	for c: String in [""] + cats:
		var b := Button.new()
		b.text = _category_name(c)
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = c == _category
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(56, tab_height * 0.85) * _scale
		b.set_meta("ui_name", "PoseCat_" + (c if c != "" else "all"))
		b.pressed.connect(_set_category.bind(c))
		_chips.add_child(b)


## The hairstyles, after the figure's own and none at all; the one worn is marked.
func _fill_hair() -> void:
	var styles := [{"id": "", "name": "As made"}, {"id": PoseHair.NONE, "name": "No hair"}] + PoseHair.list()
	var credit := PoseHair.credit(str(hair))
	_page_label.text = "%d hairstyles" % PoseHair.list().size() + (" · " + credit if credit != "" else "")
	var one := ButtonGroup.new()
	for style: Dictionary in styles:
		var id: String = style["id"]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = one
		b.button_pressed = id == hair
		b.focus_mode = Control.FOCUS_NONE
		var who := PoseHair.credit(id)
		b.tooltip_text = who if who != "" else style["name"]
		b.custom_minimum_size = Vector2(_cell(), _cell())
		b.set_meta("ui_name", "PoseHair_" + (id if id != "" else "own"))
		var look := PoseHair.thumb(id) if id != "" and id != PoseHair.NONE else null
		if look:
			var picture := TextureRect.new()
			picture.texture = look
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(8 * _scale))
			b.add_child(picture)
		else:
			b.text = style["name"]
		b.pressed.connect(func() -> void:
			hair = id
			hair_chosen.emit(id))
		_grid.add_child(b)


## Ears or tails, after none at all; the one worn is marked.
func _fill_parts(kind: String) -> void:
	var all := PoseParts.list(kind)
	_page_label.text = "%d %s" % [all.size(), "ears" if kind == "ears" else "tails"]
	var one := ButtonGroup.new()
	for part: Dictionary in [{"id": "", "name": "None"}] + all:
		var id: String = part["id"]
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = one
		b.button_pressed = id == str(parts.get(kind, ""))
		b.focus_mode = Control.FOCUS_NONE
		var words := String(part["name"]).trim_suffix(" ears").trim_suffix(" tail")
		b.tooltip_text = words
		b.custom_minimum_size = Vector2(_cell(), _cell())
		if id == "":
			b.text = words
		else:
			var picture := TextureRect.new()
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
			picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(8 * _scale))
			picture.offset_bottom = -18 * _scale
			b.add_child(picture)
			var label := Label.new()
			label.text = words
			label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
			label.add_theme_font_size_override("font_size", UiTheme.font_px(10, _scale))
			b.add_child(label)
			if _part_pics.has(id):
				picture.texture = _part_pics[id]
			else:
				_part_queue.append([id, picture])
		b.set_meta("ui_name", "PosePart_" + (id if id != "" else kind + "_none"))
		b.pressed.connect(func() -> void:
			parts[kind] = id
			part_chosen.emit(kind, id))
		_grid.add_child(b)
	_draw_parts.call_deferred()


static var _part_pics := {}  # part id: its picture, drawn once
var _part_queue := []  # [id, TextureRect] still to draw
var _drawing_parts := false


## Each queued part drawn alone in a small 3D view, one a frame, its picture kept for next time.
func _draw_parts() -> void:
	if _drawing_parts or _part_queue.is_empty():
		return
	_drawing_parts = true
	var vp := SubViewport.new()
	vp.size = Vector2i(160, 160)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(vp)
	var mi := MeshInstance3D.new()
	vp.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	vp.add_child(cam)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	vp.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CLEAR_COLOR
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.55, 0.55, 0.6)
	vp.add_child(env)
	while not _part_queue.is_empty():
		var job: Array = _part_queue.pop_front()
		var id: String = job[0]
		var mesh := PoseParts.mesh_of(id)
		if mesh == null:
			continue
		mi.mesh = mesh
		var box := mesh.get_aabb()
		var tail := id.begins_with("tail")
		var from := Vector3(1.0, 0.25, -0.6).normalized() if tail else Vector3(0.0, 0.15, 1.0).normalized()
		cam.size = maxf(box.size.x, maxf(box.size.y, box.size.z)) * 1.15
		cam.look_at_from_position(box.get_center() + from * (box.size.length() + 1.0), box.get_center())
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var pic := ImageTexture.create_from_image(vp.get_texture().get_image())
		_part_pics[id] = pic
		if is_instance_valid(job[1]):
			job[1].texture = pic
	vp.queue_free()
	_drawing_parts = false


func _cell() -> float:
	return (_thumb_side * 1.4 if tab == "models" else _thumb_side) * _scale


func _columns() -> int:
	var room := _scroll.size.x if _scroll.size.x > 0 else 400.0 * _scale
	return maxi(1, int(room / (_cell() + 8 * _scale)))


func _fill() -> void:
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_queue.clear()
	_part_queue.clear()
	for c in _figure_grid.get_children():
		_figure_grid.remove_child(c)
		c.queue_free()
	_figure_head.visible = false
	_entry_head.visible = false
	_figure_grid.visible = false
	_search.visible = not tab in ["models", "hair", "ears", "tail"]
	_cat_button.visible = tab in ["models", "body", "props", "anim"]
	_frame_slider.visible = tab == "anim" and not _anim.is_empty()
	var side := _thumb_side * _scale
	_grid.columns = _columns()
	_figure_grid.columns = _grid.columns
	_show_chips()
	for turn in _foot_turns:
		turn.visible = false
	if tab == "models":
		var shown := PoseLibrary.models().filter(func(m: Dictionary) -> bool: return _category == "" or m["category"] == _category)
		_page_label.text = "%d figures" % shown.size()
		var one := ButtonGroup.new()  # one figure marked: the last tried on
		for m: Dictionary in shown:
			var b := Button.new()
			b.toggle_mode = true
			b.button_group = one
			b.button_pressed = m["id"] == model_id
			b.focus_mode = Control.FOCUS_NONE
			b.tooltip_text = m["name"]
			b.set_meta("ui_name", "PoseModel_" + m["id"])
			var pic := _model_thumb(m["id"])
			if pic:  # the figure itself says which it is; its name pops up when it is pressed
				var look := TextureRect.new()
				look.texture = pic
				look.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				look.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				look.mouse_filter = Control.MOUSE_FILTER_IGNORE
				look.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(6 * _scale))
				b.add_child(look)
				b.set_meta("picture", true)
				b.custom_minimum_size = Vector2(_cell(), _cell())
			else:
				b.text = "%s\n%s" % [m["name"], _category_name(m["category"])]
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				b.custom_minimum_size = Vector2(_cell(), 56 * _scale)
			b.pressed.connect(func() -> void:
				_bubble(b, m["name"])
				model_id = m["id"]
				model_chosen.emit(m["id"]))
			_grid.add_child(_model_cell(m, b))
		return
	if tab == "hair":
		_fill_hair()
		return
	if tab in ["ears", "tail"]:
		_fill_parts(tab)
		return
	var all := _entries()
	if tab == "mine":
		for k in [[true, "Save the whole scene", "clapperboard", "Pose_save_scene"], [false, "Save the pose only", "bookmark-plus", "Pose_save_mine"]]:
			var keep := Button.new()
			keep.text = k[1]
			keep.icon = UiTheme.icon(k[2])
			keep.focus_mode = Control.FOCUS_NONE
			keep.custom_minimum_size = Vector2(side, side + 30 * _scale)
			keep.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			keep.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			keep.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			keep.tooltip_text = "Figures, poses, camera, light and objects, as they are now" if k[0] else "The figure's pose, to put on any figure"
			keep.set_meta("ui_name", k[3])
			keep.pressed.connect(func() -> void: save_pose_requested.emit(k[0]))
			_grid.add_child(keep)
	if tab == "fav":
		for m: Dictionary in PoseLibrary.models():
			if _is_fav("models", m["id"]):
				var b := Button.new()
				b.text = m["name"]
				b.focus_mode = Control.FOCUS_NONE
				b.custom_minimum_size = Vector2(side, side + 30 * _scale)
				b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				var look := _model_thumb(m["id"])
				if look:
					var col := VBoxContainer.new()
					col.mouse_filter = Control.MOUSE_FILTER_IGNORE
					col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(4 * _scale))
					b.add_child(col)
					var picture := TextureRect.new()
					picture.texture = look
					picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
					picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
					picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
					picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
					col.add_child(picture)
					var words := Label.new()
					words.text = m["name"]
					words.theme_type_variation = "Caption"
					words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					words.clip_text = true
					col.add_child(words)
					b.text = ""
				else:
					b.icon = UiTheme.icon("users")
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(func() -> void:
					model_id = m["id"]
					model_chosen.emit(m["id"]))
				_corner(b, "models", m)
				_figure_grid.add_child(b)
	var pages := maxi(1, ceili(all.size() / float(PAGE)))
	_page = clampi(_page, 0, pages - 1)
	_page_label.text = "%d %s, page %d of %d" % [all.size(), {"props": "objects", "anim": "animations", "fav": "favourites", "mine": "saved"}.get(tab, "poses"), _page + 1, pages]
	var figures := _favs().filter(func(k: String) -> bool: return k.begins_with("models:")).size() if tab == "fav" else 0
	if figures > 0:
		_page_label.text = "%d favourites" % (all.size() + figures)
	_figure_grid.visible = figures > 0
	_figure_head.visible = figures > 0
	_entry_head.visible = figures > 0 and not all.is_empty()
	for turn in _foot_turns:
		turn.visible = pages > 1
	if all.is_empty() and figures == 0 and tab == "fav":
		_page_label.text = "No favourites yet: the star on any pose, animation, figure or object keeps it here"
	for item: Array in all.slice(_page * PAGE, (_page + 1) * PAGE):
		var kind: String = item[0]
		var entry: Dictionary = item[1]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(side, side + 30 * _scale)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = entry["name"] + ("\n" + entry["description"] if entry.get("description", "") != "" else "")
		b.set_meta("ui_name", "Pose_" + String(entry["id"]))
		b.pressed.connect(func() -> void:
			if kind == "props":
				prop_chosen.emit(entry["id"])
			elif kind == "anim":
				_pick_anim(entry)
			elif entry.get("scene", false):
				scene_chosen.emit(entry)
			else:
				pose_chosen.emit(entry))
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(4 * _scale))
		b.add_child(col)
		var pic := TextureRect.new()
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.size_flags_vertical = Control.SIZE_EXPAND_FILL
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(pic)
		var name := Label.new()
		name.text = entry["name"]
		name.clip_text = true
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		name.theme_type_variation = "Caption"
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(name)
		_corner(b, kind, entry)  # after the picture, so it lies over it
		_queue.append([entry, pic])  # read in _process, a few a frame
		_grid.add_child(b)
	_scroll.scroll_vertical = 0


## What the tab lists, each [kind, entry]: a library's search, the user's own poses, or the favourites.
func _entries() -> Array:
	match tab:
		"props":
			return PropLibrary.find(_words, _category).map(func(e: Dictionary) -> Array: return ["props", e])
		"anim":
			return AnimLibrary.find(_words, _category).map(func(e: Dictionary) -> Array: return ["anim", e])
		"mine":
			return _mine().filter(func(e: Dictionary) -> bool: return _words == "" or String(e["name"]).to_lower().contains(_words.to_lower())) \
					.map(func(e: Dictionary) -> Array: return ["mine", e])
		"fav":
			var out := []
			for key: String in _favs():
				var kind := key.get_slice(":", 0)
				var id := key.substr(kind.length() + 1)
				var found: Variant = _find(kind, id)
				if found != null and (_words == "" or String(found["name"]).to_lower().contains(_words.to_lower())):
					out.append([kind, found])
			return out
	return PoseLibrary.poses(tab, _words, _category if tab == "body" else "").map(func(e: Dictionary) -> Array: return [tab, e])


func _find(kind: String, id: String) -> Variant:
	var pool: Array
	match kind:
		"body", "hand":
			var p := PoseLibrary.find(id)
			return p if not p.is_empty() else null
		"anim":
			pool = AnimLibrary.find("")
		"props":
			pool = PropLibrary.all()
		"mine":
			pool = _mine()
		_:
			return null
	for e: Dictionary in pool:
		if String(e["id"]) == id:
			return e
	return null


## The user's own: whole scenes (the 3D materials, Materials "3d") first, then poses.
func _mine() -> Array:
	var scenes := Materials.list("3d").map(func(e: Dictionary) -> Dictionary:
		return {"id": e["path"], "name": e["name"], "path": e["path"], "scene": true})
	return scenes + (store.get_value("pose", "mine") if store else [])


func _favs() -> Array:
	return store.get_value("pose", "favorites") if store else []


func _is_fav(kind: String, id: String) -> bool:
	return "%s:%s" % [kind, id] in _favs()


func _toggle_fav(kind: String, id: String) -> void:
	if store == null:
		return
	var list: Array = _favs().duplicate()
	var key := "%s:%s" % [kind, id]
	if key in list:
		list.erase(key)
	else:
		list.append(key)
	store.set_value("pose", "favorites", list)
	if _tabs.has("fav"):  # its tab comes with the first favourite, and stays while shown
		_tabs["fav"].visible = (not list.is_empty() or tab == "fav") and (only.is_empty() or "fav" in only)
	if tab == "fav":
		_fill.call_deferred()


## A cell's corner buttons: the star (a favourite or not) and, on the user's own poses, delete.
func _corner(cell: Button, kind: String, entry: Dictionary) -> void:
	if store == null:
		return
	var box := HBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cell.add_child(box)
	var star := Button.new()
	star.flat = true
	star.focus_mode = Control.FOCUS_NONE
	star.icon = UiTheme.tinted("star", UiTheme.ACCENT if _is_fav(kind, entry["id"]) else UiTheme.DIM, roundi(18 * _scale))
	star.custom_minimum_size = Vector2(32, 32) * _scale
	star.tooltip_text = "Favourite"
	star.set_meta("ui_name", "Pose_fav_" + String(entry["id"]))
	_plain_icon(star)
	star.pressed.connect(func() -> void:
		_toggle_fav(kind, entry["id"])
		star.icon = UiTheme.tinted("star", UiTheme.ACCENT if _is_fav(kind, entry["id"]) else UiTheme.DIM, roundi(18 * _scale)))
	box.add_child(star)
	if kind == "mine":
		var bin := Button.new()
		bin.flat = true
		bin.focus_mode = Control.FOCUS_NONE
		bin.icon = UiTheme.tinted("trash-2", UiTheme.DIM, roundi(18 * _scale))
		bin.custom_minimum_size = Vector2(32, 32) * _scale
		bin.tooltip_text = "Delete this scene" if entry.get("scene", false) else "Delete this pose"
		bin.set_meta("ui_name", "Pose_delete_" + String(entry["id"]))
		_plain_icon(bin)
		bin.pressed.connect(func() -> void:
			if entry.get("scene", false):
				Materials.remove(entry)
			store.set_value("pose", "mine", store.get_value("pose", "mine").filter(func(e: Dictionary) -> bool: return e["id"] != entry["id"]))
			var favs: Array = _favs().filter(func(k: String) -> bool: return k != "mine:" + String(entry["id"]))
			store.set_value("pose", "favorites", favs)
			_fill.call_deferred())
		box.add_child(bin)


## A figure's button with its star and, where figures can be added, its "+".
func _model_cell(m: Dictionary, b: Button) -> Control:
	if not b.has_meta("picture"):  # no picture: the name, with its star and plus beside it as before
		var row := HBoxContainer.new()
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
		for extra in _model_extras(m):
			row.add_child(extra)
		b.custom_minimum_size.x = _cell() - (row.get_child_count() - 1) * 52 * _scale
		return row
	# The picture fills the cell; its star and plus sit small in its corners.
	var cell := Control.new()
	cell.custom_minimum_size = Vector2(_cell(), _cell())
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cell.add_child(b)
	var corner := 0
	var side := 34.0 * _scale
	for extra: Button in _model_extras(m):
		extra.custom_minimum_size = Vector2(side, side)
		extra.expand_icon = true  # its 96 px glyph drawn to the button's size, not the button grown to it
		cell.add_child(extra)
		extra.set_anchors_preset(Control.PRESET_TOP_RIGHT if corner == 0 else Control.PRESET_BOTTOM_RIGHT)
		var inset := 3.0 * _scale
		extra.offset_left = -side - inset
		extra.offset_right = -inset
		extra.offset_top = inset if corner == 0 else -side - inset
		extra.offset_bottom = side + inset if corner == 0 else -inset
		corner += 1
	return cell


## A figure's favourite star and its "another one" plus, as the gallery allows them.
func _model_extras(m: Dictionary) -> Array:
	var out := []
	if store:
		var star := _small_button("star", "PoseModel_fav_" + m["id"], Callable())
		star.icon = UiTheme.tinted("star", UiTheme.ACCENT if _is_fav("models", m["id"]) else UiTheme.DIM, roundi(18 * _scale))
		star.tooltip_text = "Favourite"
		_plain_icon(star)
		star.pressed.connect(func() -> void:
			_toggle_fav("models", m["id"])
			star.icon = UiTheme.tinted("star", UiTheme.ACCENT if _is_fav("models", m["id"]) else UiTheme.DIM, roundi(18 * _scale)))
		out.append(star)
	if can_add:
		var plus := _small_button("plus", "PoseModel_add_" + m["id"], func() -> void: model_added.emit(m["id"]))
		plus.tooltip_text = "Add %s as another figure" % m["name"]
		out.append(plus)
	return out


func refresh() -> void:
	_fill()


## A figure's picture, standing (tools/poseforge/model_thumbs.gd renders them), or null.
func _model_thumb(id: String) -> Texture2D:
	return PoseLibrary.model_thumb(id)


## A word in a bubble over `over` for two seconds: a pressed picture's name.
func _bubble(over: Control, text: String) -> void:
	var tip := PanelContainer.new()
	tip.top_level = true  # over the grid, not laid out under it
	tip.theme_type_variation = "Dock"
	tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip.z_index = 50
	var words := Label.new()
	words.text = text
	tip.add_child(words)
	add_child(tip)
	tip.reset_size()
	var r := over.get_global_rect()
	tip.global_position = Vector2(r.get_center().x - tip.size.x * 0.5, r.position.y - tip.size.y - 4 * _scale)
	var fade := tip.create_tween()
	fade.tween_interval(1.6)
	fade.tween_property(tip, "modulate:a", 0.0, 0.4)
	fade.tween_callback(tip.queue_free)


## An animation picked: its middle frame as the pose to start from, the slider over its frames.
func _pick_anim(entry: Dictionary) -> void:
	_anim = entry
	var n := int(entry["frames"])
	var mid := (n - 1) / 2
	_frame_slider.label = entry["name"] + ", frame"
	_frame_slider.max_value = maxf(n, 1.0001)
	_frame_slider.set_value_quietly(mid + 1)
	_frame_slider.visible = n > 1
	anim_frame.emit(entry, mid, true)


## The page's thumbnails, a few a frame, each on its picture as it is read:
## the page shows at once, never waits on sixty pictures.
func _process(_delta: float) -> void:
	for k in mini(8, _queue.size()):
		var job: Array = _queue.pop_front()
		if is_instance_valid(job[1]):
			job[1].texture = Materials.thumbnail(job[0], "3d") if job[0].get("scene", false) else _mine_thumb(job[0]) if job[0].has("png") else PropLibrary.thumb(job[0]) if job[0].has("image") else AnimLibrary.thumb(job[0]) if job[0].has("frames") else PoseLibrary.thumb(job[0])


func _mine_thumb(entry: Dictionary) -> Texture2D:
	var img := Image.new()
	if img.load_png_from_buffer(Marshalls.base64_to_raw(entry["png"])) != OK:
		return null
	return ImageTexture.create_from_image(img)


## The icon shown in its own colour (the star blue when kept), not tinted by the theme.
func _plain_icon(b: Button) -> void:
	for state in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color", "icon_focus_color"]:
		b.add_theme_color_override(state, Color.WHITE)

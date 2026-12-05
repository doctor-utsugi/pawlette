class_name PoseShell
extends Control

## A pose layer's 3D controls over the editor: an auxiliary panel for the scene beside the
## right dock, and a short bar over the canvas. Figures and poses come from PoseBrowser.

var main: Node
var ui_scale := 1.0
var aux: AuxPanel
var bar: PanelContainer
var _touch := 36.0
var _since := 0.0
var _scene_sig := ""
var _objects: VBoxContainer
var _lit := []  # [button, func(pose) -> bool]: the toggles and choices that read pressed
var _slid := []  # [slider, func(pose) -> float]
var _dragging := false  # a camera slider's drag: one undo step
var _fits: Array[Control] = []  # the hair's sliders, shown while a loose style is worn
var _fig_thumb: TextureRect
var _fig_name: Label
var _fig_shown := "?"  # the model the card shows
var _hair_name: Label
var _kept: Button  # the kept cameras, picked from a list

const HAND_NAMES := ["Relaxed", "Open", "Fist", "Point"]
const VIEWS := ["front", "three_quarter", "side", "back"]
const VIEW_NAMES := ["Front", "3/4", "Side", "Back"]
const SHADER_NAMES := ["Real", "Toon", "Outline", "Flat", "Clay"]

## [words, icon, action]
const ADD := [
	["Box", "box", "pose_add_box"], ["Ball", "circle", "pose_add_ball"], ["Cylinder", "cylinder", "pose_add_cylinder"],
	["Floor", "square", "pose_add_floor"], ["Room", "layout-dashboard", "pose_add_room"], ["Import...", "import", "pose_import_model"],
]
const PICKED := [
	["Bigger", "zoom-in", "pose_prop_bigger"], ["Smaller", "minimize-2", "pose_prop_smaller"], ["Turn", "rotate-cw", "pose_prop_turn"],
	["Copies", "copy-plus", "pose_copies"], ["Hide / show", "eye-off", "pose_hide_picked"], ["Delete", "trash-2", "pose_prop_delete"],
]


## Builds the panel; what is returned takes main's bone, finger and body boxes.
func build(canvas: Node, scale: float, row_height: float) -> Dictionary:
	main = canvas
	ui_scale = scale
	_touch = row_height
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page beside the panel takes the pen
	set_anchors_preset(Control.PRESET_FULL_RECT)
	aux = AuxPanel.new()
	add_child(aux)
	aux.setup(scale, row_height)
	var folded: Array = main.settings.get_value("pose", "folded")
	aux.folded.connect(func(key: String, open: bool) -> void:
		var now: Array = main.settings.get_value("pose", "folded").duplicate()
		now.erase(key)
		if not open:
			now.append(key)
		main.settings.set_value("pose", "folded", now))
	var slots := {}

	var fig := aux.block("figure", "Figure and pose", "person-standing", not "figure" in folded)
	_figure_card(fig)
	var choose := _button(fig, "Choose pose...", "library", "PoseMode_pose_library")
	choose.pressed.connect(func() -> void: main._run_action("pose_library"))
	_buttons(fig, 3, [["Mirror", "flip-horizontal", "pose_mirror"], ["Reset", "rotate-ccw", "pose_reset"],
			["From photo", "camera", "pose_scan"]], true)
	var fig_switches := _switches(fig)
	_switch(fig_switches, "Bone rotation", "pose_bone", func(_p: Dictionary) -> bool: return main.bone_box.visible)
	_switch(fig_switches, "Joint limits", "pose_limits", func(p: Dictionary) -> bool: return p.get("limits", false))
	slots["bone"] = fig

	var hair := aux.block("hair", "Hair", "scissors", not "hair" in folded)
	var style := HBoxContainer.new()
	style.add_theme_constant_override("separation", roundi(8 * scale))
	hair.add_child(style)
	var said := Label.new()
	said.text = "Style"
	said.add_theme_color_override("font_color", UiTheme.DIM)
	style.add_child(said)
	_hair_name = Label.new()
	_hair_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hair_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	style.add_child(_hair_name)
	var pick_hair := _button(style, "Choose...", "", "PoseMode_pose_hair")
	pick_hair.size_flags_horizontal = Control.SIZE_SHRINK_END
	pick_hair.alignment = HORIZONTAL_ALIGNMENT_CENTER
	pick_hair.pressed.connect(func() -> void: main._run_action("pose_hair"))
	for t: Array in [["Size", "%", 50.0, 180.0, "size", 100.0], ["Height", "%", -60.0, 60.0, "up", 100.0], ["Forward", "%", -60.0, 60.0, "forward", 100.0],
			["Turn", "°", -180.0, 180.0, "turn", 1.0], ["Tilt", "°", -45.0, 45.0, "tilt", 1.0]]:
		var key: String = t[4]
		var per: float = t[5]  # the slider's numbers for one of the pose's
		var rest := 1.0 if key == "size" else 0.0
		_slider(hair, t[0], t[1], t[2], t[3], key, func(p: Dictionary) -> float: return float(p.get("hair_fit", {}).get(key, rest)) * per,
				func(v: float) -> float: return v / per, "hair_fit")

	var animal := aux.block("animal", "Ears and tail", "sparkles", not "animal" in folded)
	for kind: String in ["ears", "tail"]:
		var caption := Label.new()
		caption.text = kind.to_upper()
		caption.theme_type_variation = "Caption"
		animal.add_child(caption)
		var ids: Array = [""]
		var names: Array = ["None"]
		for part: Dictionary in PoseParts.list(kind):
			ids.append(part["id"])
			names.append(part["name"].trim_suffix(" ears").trim_suffix(" tail"))
		_choices(animal, 4, ids, names, kind.capitalize() + "_",
				func(p: Dictionary) -> Variant: return String(p.get(kind, "")), "pose_" + kind,
				func(next: Dictionary, v: Variant) -> void: next[kind] = v)

	var hands := aux.block("hands", "Hands", "hand", not "hands" in folded)
	_choices(hands, 4, PoseView.HAND_ORDER, HAND_NAMES, "Hands_",
			func(p: Dictionary) -> Variant: return p.get("hands", {}).get("l", "relaxed"), "pose_hands",
			func(next: Dictionary, v: Variant) -> void: next["hands"] = {"l": v, "r": v})
	var more := [["Each finger", "grab", "pose_fingers"]]
	if not PoseLibrary.poses("hand").is_empty():
		more.append(["Hand poses", "library", "pose_hand_library"])
	more.append(["From photo", "camera", "pose_scan_hand"])
	_buttons(hands, 3, more, true)
	_lights("pose_fingers", func(_p: Dictionary) -> bool: return main.fingers_box.visible)
	slots["fingers"] = hands

	var camera := aux.block("camera", "Camera", "camera", not "camera" in folded)
	_choices(camera, 4, VIEWS, VIEW_NAMES, "View_",
			func(p: Dictionary) -> Variant: return p.get("view", "three_quarter"), "pose_view", Callable())
	_slider(camera, "Lens", "°", 10.0, 90.0, "fov", func(p: Dictionary) -> float: return float(p.get("fov", 30.0)),
			func(v: float) -> float: return v)
	_slider(camera, "Distance", "", 1.0, 20.0, "dist", func(p: Dictionary) -> float: return float(p.get("dist", 4.5)),
			func(v: float) -> float: return v)
	_slider(camera, "Roll", "°", -90.0, 90.0, "roll", func(p: Dictionary) -> float: return rad_to_deg(float(p.get("roll", 0.0))),
			func(v: float) -> float: return deg_to_rad(v))
	var cam_switches := _switches(camera)
	_switch(cam_switches, "Parallel projection", "pose_ortho", func(p: Dictionary) -> bool: return p.get("ortho", false))
	_switch(cam_switches, "Manga lens", "pose_manga", func(p: Dictionary) -> bool: return p.get("manga", false))
	_buttons(camera, 3, [["Look at figure", "locate-fixed", "pose_refocus"], ["Lens shift", "move", "pose_shift"],
			["From ruler", "ruler", "pose_match_ruler"]], true)
	var saved := Label.new()
	saved.text = "SAVED VIEWS"
	saved.theme_type_variation = "Caption"
	camera.add_child(saved)
	var keep := HBoxContainer.new()
	keep.add_theme_constant_override("separation", roundi(6 * scale))
	camera.add_child(keep)
	_kept = _button(keep, "", "chevron-down", "PoseMode_pose_next_camera")
	_kept.pressed.connect(func() -> void: main._run_action("pose_next_camera"))
	var save := _button(keep, "Save", "bookmark-plus", "PoseMode_pose_keep_camera")
	save.size_flags_horizontal = Control.SIZE_SHRINK_END
	save.tooltip_text = String(main.ACTIONS.get("pose_keep_camera", "Save"))
	save.pressed.connect(func() -> void:
		main._run_action("pose_keep_camera")
		refresh())

	slots["body"] = aux.block("light", "Light and body", "sun", not "light" in folded)

	var scene := aux.block("scene", "Scene objects", "box", not "scene" in folded)
	_buttons(scene, 2, ADD)
	var extra := [["Copy figure", "users", "pose_copy_figure"]]
	if not PropLibrary.all().is_empty():
		extra.push_front(["Objects...", "library", "pose_props"])
	_buttons(scene, 2, extra)
	_objects = VBoxContainer.new()
	_objects.add_theme_constant_override("separation", roundi(2 * scale))
	scene.add_child(_objects)
	_buttons(scene, 2, PICKED)
	_buttons(scene, 1, [["Pose the picked figure", "refresh-cw", "pose_swap_figure"]])

	var look := aux.block("look", "Look", "palette", not "look" in folded)
	_choices(look, 3, PoseView.SHADERS, SHADER_NAMES, "Shade_",
			func(p: Dictionary) -> Variant: return p.get("shader", "realistic"), "pose_shader",
			func(next: Dictionary, v: Variant) -> void: next["shader"] = v)
	_buttons(look, 2, [["Shadows", "sun", "pose_shadows"], ["Fog...", "cloud", "pose_fog"],
			["Panorama...", "image-plus", "pose_panorama"], ["Export 360°", "globe", "pose_export_panorama"],
			["Mannequin", "person-standing", "pose_figure"]])
	_lights("pose_shadows", func(p: Dictionary) -> bool: return p.get("shadows", true))
	_switch(_switches(look), "Guide lines", "pose_guides", func(p: Dictionary) -> bool: return p.get("guides", true))
	_lights("pose_figure", func(p: Dictionary) -> bool: return p.get("figure", true))

	bar = PanelContainer.new()
	bar.theme_type_variation = "Dock"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(4 * scale))
	bar.add_child(row)
	for t: Array in [["Pose", "person-standing", ""], ["Paint", "brush", ""], ["Mirror", "flip-horizontal", "pose_mirror"], ["Look at figure", "locate-fixed", "pose_refocus"]]:
		var words: String = t[0]
		var action: String = t[2]
		var b := _button(row, words, t[1], "PoseBar_" + words.replace(" ", "_"))
		b.size_flags_horizontal = Control.SIZE_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		if action != "":
			b.pressed.connect(func() -> void: main._run_action(action))
			continue
		var painting := words == "Paint"
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			if main.paint_3d != painting:
				main._run_action("pose_paint")
			refresh())
		_lit.append([b, func(_p: Dictionary) -> bool: return main.paint_3d == painting])
	refresh()
	return slots


func _button(parent: Control, words: String, icon_name: String, ui_name: String, tile := false) -> Button:
	var b := Button.new()
	b.text = words
	if icon_name != "":
		b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	ToolSections.word(b, tile, ui_scale, _touch)
	return b


func _grid(parent: Control, columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", roundi(6 * ui_scale))
	g.add_theme_constant_override("v_separation", roundi(6 * ui_scale))
	parent.add_child(g)
	return g


## `tile`: the icon over the words, for a row of actions that open something.
func _buttons(parent: Control, columns: int, items: Array, tile := false) -> void:
	var g := _grid(parent, columns)
	for t: Array in items:
		var action: String = t[2]
		var b := _button(g, t[0], t[1], "PoseMode_" + action, tile)
		b.tooltip_text = String(main.ACTIONS.get(action, t[0]))
		b.pressed.connect(func() -> void:
			main._run_action(action)
			refresh())


## The button made for `action` reads pressed while `on` says so.
func _lights(action: String, on: Callable) -> void:
	for b: Button in aux.find_children("*", "Button", true, false):
		if b.get_meta("ui_name", "") == "PoseMode_" + action:
			b.toggle_mode = true
			_lit.append([b, on])


## One of several, all in sight. `put` writes the choice; none: the view's own turn.
## All in one row, they sit in one track, as a segmented control.
func _choices(parent: Control, columns: int, values: Array, names: Array, prefix: String, now: Callable, op: String, put: Callable) -> void:
	var row := columns == values.size()
	var g: GridContainer
	if row:
		var track := PanelContainer.new()
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.BUTTON
		skin.set_corner_radius_all(roundi(9 * ui_scale))
		skin.set_content_margin_all(2 * ui_scale)
		track.add_theme_stylebox_override("panel", skin)
		parent.add_child(track)
		g = _grid(track, columns)
		g.add_theme_constant_override("h_separation", roundi(2 * ui_scale))
	else:
		g = _grid(parent, columns)
	for k in values.size():
		var value: Variant = values[k]
		var b := _button(g, names[k], "", prefix + str(value))
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		if row:
			_segment(b)
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			main._pose_edit(func(p: Dictionary) -> Dictionary:
				if not put.is_valid():
					var turned := PoseView.viewed_from(p, value)
					turned["view"] = value
					return turned
				var next := p.duplicate(true)
				put.call(next, value)
				return next, op)
			refresh())
		_lit.append([b, func(p: Dictionary) -> bool: return now.call(p) == value])


## `under` names the pose's dictionary that holds `key` ("": the pose itself).
func _slider(parent: Control, words: String, suffix: String, low: float, high: float, key: String, read: Callable, write: Callable, under := "") -> void:
	var s := ValueSlider.new()
	s.ui_scale = ui_scale
	s.label = words
	s.suffix = suffix
	s.linear = true
	s.in_scroll = true
	s.min_value = low
	s.max_value = high
	s.custom_minimum_size.y = maxf(28.0 * ui_scale, _touch * 0.8)
	s.set_meta("ui_name", "PoseCamera_" + key)
	s.value_changed.connect(func(v: float) -> void:
		var pose: Variant = _pose()
		if pose == null:
			return
		if not _dragging:
			main._checkpoint()
			_dragging = true
		var next: Dictionary = pose.duplicate(true)
		if under == "":
			next[key] = write.call(v)
		else:
			var held: Dictionary = next.get(under, {})
			held[key] = write.call(v)
			next[under] = held
		main._set_pose(next))
	s.released.connect(func(_v: float) -> void:
		_dragging = false
		main._log_op("pose_camera" if under == "" else "pose_hair"))
	parent.add_child(s)
	_slid.append([s, read])
	if under == "hair_fit":
		_fits.append(s)


func _segment(b: Button) -> void:
	b.autowrap_mode = TextServer.AUTOWRAP_OFF
	b.clip_text = true
	b.custom_minimum_size.y = _touch * 0.9
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.ACCENT if state.ends_with("pressed") else UiTheme.HOVER if state == "hover" else Color(0, 0, 0, 0)
		skin.set_corner_radius_all(roundi(7 * ui_scale))
		skin.content_margin_left = 2 * ui_scale
		skin.content_margin_right = 2 * ui_scale
		b.add_theme_stylebox_override(state, skin)


## The figure being posed, by name and picture, with Change beside it.
func _figure_card(parent: Control) -> void:
	var card := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.PANEL
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(ui_scale)))
	skin.set_corner_radius_all(roundi(10 * ui_scale))
	skin.set_content_margin_all(6 * ui_scale)
	card.add_theme_stylebox_override("panel", skin)
	parent.add_child(card)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	card.add_child(row)
	_fig_thumb = TextureRect.new()
	_fig_thumb.custom_minimum_size = Vector2.ONE * _touch * 1.25
	_fig_thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_fig_thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	row.add_child(_fig_thumb)
	_fig_name = Label.new()
	_fig_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fig_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var named := _fig_name
	named.ready.connect(func() -> void: named.add_theme_font_override("font", named.get_theme_font("font", "Heading")))
	_fig_name.add_theme_font_size_override("font_size", UiTheme.font_px(11, ui_scale))
	row.add_child(_fig_name)
	var change := _button(row, "Change", "", "PoseMode_pose_models")
	change.size_flags_horizontal = Control.SIZE_SHRINK_END
	change.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	change.alignment = HORIZONTAL_ALIGNMENT_CENTER
	change.pressed.connect(func() -> void: main._run_action("pose_models"))


func _switches(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 0)
	parent.add_child(box)
	return box


## A setting turned on and off: its name, the switch at the row's end.
func _switch(parent: Control, words: String, action: String, on: Callable) -> void:
	var b := CheckButton.new()
	b.text = words
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = _touch
	b.set_meta("ui_name", "PoseMode_" + action)
	b.tooltip_text = String(main.ACTIONS.get(action, words))
	b.add_theme_font_size_override("font_size", UiTheme.font_px(10, ui_scale))
	b.pressed.connect(func() -> void:
		main._run_action(action)
		refresh())
	parent.add_child(b)
	_lit.append([b, on])


func _pose() -> Variant:
	return main.current.pose() if main.current.kind == "pose" else null


## The panel brought level with the scene: what is pressed, the sliders, the objects.
func refresh() -> void:
	var pose: Variant = _pose()
	if pose == null:
		return
	for lit: Array in _lit:
		(lit[0] as Button).set_pressed_no_signal(lit[1].call(pose))
	if not _dragging:
		for slid: Array in _slid:
			(slid[0] as ValueSlider).set_value_quietly(slid[1].call(pose))
	for s in _fits:
		s.visible = not String(pose.get("hair", "")) in ["", PoseHair.NONE]
	_summarise(pose)
	var props: Array = pose.get("props", [])
	var picked := int(pose.get("picked", -1))
	var sig := "%d|%s|%s" % [picked, str(pose.get("model", "")), ",".join(props.map(func(p: Dictionary) -> String: return "%s%s" % [PoseObjectsPanel.name_of(p, 0), p.get("hidden", false)]))]
	if sig == _scene_sig:
		return
	_scene_sig = sig
	for c in _objects.get_children():
		_objects.remove_child(c)
		c.queue_free()
	var own: String = "Mannequin" if not pose.has("model") else _model_name(pose["model"])
	_object(own + " (posing)", "person-standing", -1, picked)
	for i in props.size():
		var figure: bool = props[i]["kind"] in ["pfigure", "figure"]
		_object(_model_name(props[i]["model"]) if props[i]["kind"] == "pfigure" else PoseObjectsPanel.name_of(props[i], i),
				"eye-off" if props[i].get("hidden", false) else "person-standing" if figure else "box", i, picked)


## The card, the hair's name and the folded blocks' summaries brought level with the pose.
func _summarise(pose: Dictionary) -> void:
	var model := str(pose.get("model", ""))
	if model != _fig_shown:
		_fig_shown = model
		_fig_name.text = "Mannequin" if model == "" else _model_name(model)
		var thumb: Texture2D = PoseLibrary.model_thumb(model) if model != "" else null
		_fig_thumb.texture = thumb if thumb else UiTheme.tinted("person-standing", UiTheme.DIM, roundi(_touch))
	var hair_id := str(pose.get("hair", ""))
	var hair := "As made" if hair_id == "" else "None" if hair_id == PoseHair.NONE else hair_id.capitalize()
	for style: Dictionary in PoseHair.list():
		if style["id"] == hair_id:
			hair = style["name"]
	_hair_name.text = hair
	var cams: int = pose.get("cameras", []).size()
	_kept.text = "None saved" if cams == 0 else "1 saved" if cams == 1 else "%d saved" % cams
	_kept.disabled = cams == 0
	var hand: String = pose.get("hands", {}).get("l", "relaxed")
	var shader := str(pose.get("shader", "realistic"))
	aux.summary("figure", _fig_name.text)
	aux.summary("hair", hair)
	var worn := []
	for kind: String in ["ears", "tail"]:
		if str(pose.get(kind, "")) != "":
			worn.append(PoseParts.name_of(str(pose[kind])))
	aux.summary("animal", ", ".join(worn))
	aux.summary("hands", HAND_NAMES[maxi(0, PoseView.HAND_ORDER.find(hand))])
	aux.summary("camera", "%s · %d°" % [VIEW_NAMES[maxi(0, VIEWS.find(pose.get("view", "three_quarter")))], roundi(float(pose.get("fov", 30.0)))])
	var props: Array = pose.get("props", [])
	aux.summary("scene", "" if props.is_empty() else "%d" % props.size())
	aux.summary("look", SHADER_NAMES[maxi(0, PoseView.SHADERS.find(shader))] + (" · shadows" if pose.get("shadows", true) else ""))


func _object(words: String, icon_name: String, index: int, picked: int) -> void:
	var b := _button(_objects, words, icon_name, "PoseScene_figure" if index < 0 else "PoseScene_%d" % index)
	b.toggle_mode = true
	b.set_pressed_no_signal(index == picked or (index < 0 and picked < 0))
	b.pressed.connect(func() -> void:
		main._pose_pick_object.call_deferred(index))


func _model_name(id: String) -> String:
	for m: Dictionary in PoseLibrary.models():
		if m["id"] == id:
			return m["name"]
	return id.capitalize()


func _process(delta: float) -> void:
	_since += delta
	if _since > 0.25:  # the scene changes by many paths (undo, a drag, a window): looked at a few times a second
		_since = 0.0
		refresh()


## Placed in `room` (the canvas): the panel on the right dock's side, the bar over
## what is left, which is returned. Left-handed, the dock and the panel are on the left.
func layout(room: Rect2) -> Rect2:
	var mirrored: bool = main.settings.get_value("interface", "left_handed")
	var aw := minf(maxf(aux.get_combined_minimum_size().x, 272.0 * ui_scale), room.size.x * 0.5)
	aux.position = Vector2(room.position.x if mirrored else room.end.x - aw, room.position.y)
	aux.size = Vector2(aw, room.size.y)
	var rest := Rect2(room.position.x + (aw if mirrored else 0.0), room.position.y, room.size.x - aw, room.size.y)
	bar.reset_size()
	bar.position = Vector2(rest.position.x + maxf(0.0, (rest.size.x - bar.size.x) * 0.5), rest.position.y + 8.0 * ui_scale)
	return rest


func covers(p: Vector2) -> bool:
	return aux.get_global_rect().has_point(p) or bar.get_global_rect().has_point(p)

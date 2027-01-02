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
var _fig_thumb: TextureRect
var _fig_name: Label
var _fig_shown := "?"  # the model the card shows
var _kept: Button  # the kept cameras, picked from a list
var _head_name: Label  # what is picked, over its settings
var _tabs: PanelContainer  # a figure's Look and Pose
var _tab := "look"
var _pages := {}  # "look", "pose", "object", "sun", "camera": what the part under the scene shows
var _inspect := "figure"  # what that part is for: "figure", "object", "sun" or "camera"
var _seen_pick := -2
var _seen_tool := "pose"
var _wear := {}  # kind: [its row, its fit box]
var _open_slot := ""  # the worn part whose fit sliders show

const HAND_NAMES := ["Relaxed", "Open", "Fist", "Point"]
const VIEWS := ["front", "three_quarter", "side", "back"]
const VIEW_NAMES := ["Front", "3/4", "Side", "Back"]
const SHADER_NAMES := ["Real", "Toon", "Toon + ink", "Flat", "Clay"]
const MODE_TIPS := {"pose": "Pose: drag joints and objects", "light": "Light: drag the sun round the figure",
		"paint": "Paint on 3D objects with the pen", "move": "Move: every drag moves the figure",
		"turn": "Turn: every drag turns the figure round", "camera": "Camera: every drag, pen or one finger, turns the view"}
## Fit sliders of each worn part: [words, suffix, low, high, key, the slider's numbers per one of the pose's]
const FITS := {
	"hair": [["Size", "%", 50.0, 180.0, "size", 100.0], ["Height", "%", -60.0, 60.0, "up", 100.0], ["Forward", "%", -60.0, 60.0, "forward", 100.0],
		["Turn", "°", -180.0, 180.0, "turn", 1.0], ["Tilt", "°", -45.0, 45.0, "tilt", 1.0]],
	"ears": [["Size", "%", 40.0, 200.0, "size", 100.0], ["Spread", "%", -60.0, 100.0, "spread", 100.0], ["Height", "%", -60.0, 60.0, "up", 100.0],
		["Forward", "%", -60.0, 60.0, "forward", 100.0], ["Tilt", "°", -60.0, 60.0, "tilt", 1.0]],
	"tail": [["Size", "%", 40.0, 200.0, "size", 100.0], ["Height", "%", -60.0, 60.0, "up", 100.0],
		["Lift", "°", -90.0, 90.0, "lift", 1.0], ["Swing", "°", -90.0, 90.0, "swing", 1.0]],
}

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

	# Scene: everything in the layer. What is picked here or on the canvas is what the part
	# under it sets (docs/ux-guide.md, The 3D panel).
	var scene := aux.block("scene", "Scene", "layers", not "scene" in folded)
	_objects = VBoxContainer.new()
	_objects.add_theme_constant_override("separation", roundi(2 * scale))
	scene.add_child(_objects)
	var add := _button(scene, "Add...", "plus", "PoseMode_add")
	add.toggle_mode = true
	var adds := _grid(scene, 2)
	adds.visible = false
	add.toggled.connect(func(on: bool) -> void: adds.visible = on)
	var extra := [["Copy figure", "users", "pose_copy_figure"]]
	if not PropLibrary.all().is_empty():
		extra.push_front(["Objects...", "library", "pose_props"])
	for t: Array in ADD + extra:
		var action: String = t[2]
		var b := _button(adds, t[0], t[1], "PoseMode_" + action)
		b.pressed.connect(func() -> void:
			add.button_pressed = false
			main._run_action(action))

	var picked := aux.section()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(8 * scale))
	picked.add_child(head)
	_head_name = Label.new()
	_head_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_head_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var named := _head_name
	named.ready.connect(func() -> void: named.add_theme_font_override("font", named.get_theme_font("font", "Heading")))
	head.add_child(_head_name)
	_tabs = _track(head, 2)
	_tabs.size_flags_horizontal = Control.SIZE_SHRINK_END
	for t: Array in [["look", "Look"], ["pose", "Pose"]]:
		var tab: String = t[0]
		var b := _button(_tabs.get_child(0), t[1], "", "PoseTab_" + tab)
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		_segment(b)
		b.custom_minimum_size.x = 64 * scale
		b.toggle_mode = true
		b.pressed.connect(func() -> void:
			_tab = tab
			refresh())
		_lit.append([b, func(_p: Dictionary) -> bool: return _tab == tab])
	for page: String in ["look", "pose", "object", "sun", "camera"]:
		_pages[page] = _slot(picked)
		_pages[page].add_theme_constant_override("separation", roundi(10 * scale))

	# Look: what the figure is, whatever it does.
	var look: VBoxContainer = _pages["look"]
	_figure_card(look)
	_caption(look, "WEARING")
	for kind: String in ["hair", "ears", "tail"]:
		_wear_slot(look, kind)
	var shape := _button(look, "Body shape", "chevron-right", "PoseMode_body_shape")
	shape.toggle_mode = true
	var shaped := _slot(look)
	shaped.visible = false
	shape.toggled.connect(func(on: bool) -> void:
		shaped.visible = on
		shape.icon = UiTheme.icon("chevron-down" if on else "chevron-right"))
	slots["body"] = shaped

	# Pose: what the figure does, the hands with it.
	var pose: VBoxContainer = _pages["pose"]
	var choose := _button(pose, "Choose pose...", "library", "PoseMode_pose_library")
	choose.pressed.connect(func() -> void: main._run_action("pose_library"))
	var keep_scene := _button(pose, "Save model, pose and place...", "bookmark-plus", "PoseMode_save_scene")
	keep_scene.tooltip_text = "Kept under the 3D galleries' Mine: the model, its pose, shape, camera and objects"
	keep_scene.pressed.connect(func() -> void: main._save_my_pose(null, true))
	_buttons(pose, 3, [["Mirror", "flip-horizontal", "pose_mirror"], ["Reset", "rotate-ccw", "pose_reset"],
			["From photo", "camera", "pose_scan"]], true)
	var pose_switches := _switches(pose)
	_switch(pose_switches, "Bone rotation", "pose_bone", func(_p: Dictionary) -> bool: return main.bone_box.visible)
	_switch(pose_switches, "Joint limits", "pose_limits", func(p: Dictionary) -> bool: return p.get("limits", true))
	slots["bone"] = _slot(pose)
	_caption(pose, "HANDS")
	_choices(pose, 4, PoseView.HAND_ORDER, HAND_NAMES, "Hands_",
			func(p: Dictionary) -> Variant: return p.get("hands", {}).get("l", "relaxed"), "pose_hands",
			func(next: Dictionary, v: Variant) -> void:
				next["hands"] = {"l": v, "r": v}
				main.current.pose_view.shape_model_hands(next, ["l", "r"]))
	var more := [["Each finger", "grab", "pose_fingers"]]
	if not PoseLibrary.poses("hand").is_empty():
		more.append(["Hand poses...", "library", "pose_hand_library"])
	more.append(["From photo", "camera", "pose_scan_hand"])
	_buttons(pose, 3, more, true)
	_lights("pose_fingers", func(_p: Dictionary) -> bool: return main.fingers_box.visible)
	slots["fingers"] = _slot(pose)

	# An object: its size, turn, copies.
	_buttons(_pages["object"], 2, PICKED)

	# The sun, and how the scene is drawn.
	var sun: VBoxContainer = _pages["sun"]
	var how := Label.new()
	how.text = "Drag the sun round the figure in the scene, or its dot here."
	how.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	how.add_theme_color_override("font_color", UiTheme.DIM)
	sun.add_child(how)
	slots["light"] = _slot(sun)
	_caption(sun, "SHADING")
	_choices(sun, 3, PoseView.SHADERS, SHADER_NAMES, "Shade_",
			func(p: Dictionary) -> Variant: return p.get("shader", "realistic"), "pose_shader",
			func(next: Dictionary, v: Variant) -> void: next["shader"] = v)
	_slider(sun, "Fog", "%", 0.0, 100.0, "fog", func(p: Dictionary) -> float: return float(p.get("fog", 0.0)) * 100.0,
			func(v: float) -> float: return v / 100.0)
	_buttons(sun, 2, [["Shadows", "sun", "pose_shadows"], ["Mannequin", "person-standing", "pose_figure"],
			["Panorama...", "image-plus", "pose_panorama"], ["Export 360°", "globe", "pose_export_panorama"]])
	_lights("pose_shadows", func(p: Dictionary) -> bool: return p.get("shadows", true))
	_switch(_switches(sun), "Guide lines", "pose_guides", func(p: Dictionary) -> bool: return p.get("guides", true))
	_lights("pose_figure", func(p: Dictionary) -> bool: return p.get("figure", true))

	var camera: VBoxContainer = _pages["camera"]
	_choices(camera, 4, VIEWS, VIEW_NAMES, "View_",
			func(p: Dictionary) -> Variant: return p.get("view", "three_quarter"), "pose_view", Callable())
	_slider(camera, "Lens", "°", 10.0, 90.0, "fov", func(p: Dictionary) -> float: return float(p.get("fov", 30.0)),
			func(v: float) -> float: return v)
	_slider(camera, "Distance", "", 1.0, 20.0, "dist", func(p: Dictionary) -> float: return float(p.get("dist", 4.5)),
			func(v: float) -> float: return v)
	_slider(camera, "Roll", "°", -90.0, 90.0, "roll", func(p: Dictionary) -> float: return rad_to_deg(float(p.get("roll", 0.0))),
			func(v: float) -> float: return deg_to_rad(v))
	for axis: int in [0, 1]:  # CSP's lens shift, in percent of the view
		_slider(camera, ["Shift across", "Shift up and down"][axis], "%", -100.0, 100.0, "shift",
				func(p: Dictionary) -> float: return Vector2(p.get("shift", Vector2.ZERO))[axis] * 100.0,
				func(v: float) -> Vector2:
					var now := Vector2(_pose().get("shift", Vector2.ZERO)) if _pose() != null else Vector2.ZERO
					now[axis] = v / 100.0
					return now)
	var cam_switches := _switches(camera)
	_switch(cam_switches, "Parallel projection", "pose_ortho", func(p: Dictionary) -> bool: return p.get("ortho", false))
	_switch(cam_switches, "Manga lens", "pose_manga", func(p: Dictionary) -> bool: return p.get("manga", false))
	_buttons(camera, 2, [["Look at figure", "locate-fixed", "pose_refocus"], ["From ruler", "ruler", "pose_match_ruler"]], true)
	_caption(camera, "SAVED VIEWS")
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

	bar = PanelContainer.new()
	bar.theme_type_variation = "Dock"
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(bar)
	var row := HFlowContainer.new()  # in two lines where the page is narrow
	row.add_theme_constant_override("h_separation", roundi(4 * scale))
	row.add_theme_constant_override("v_separation", roundi(4 * scale))
	bar.add_child(row)
	for t: Array in [["Pose", "person-standing", "pose"], ["Move", "move", "move"], ["Turn", "rotate-3d", "turn"], ["Light", "sun", "light"],
			["Paint", "brush", "paint"], ["Camera", "camera", "camera"]]:
		var mode: String = t[2]
		var b := _button(row, t[0], t[1], "PoseBar_" + t[0])
		b.size_flags_horizontal = Control.SIZE_FILL
		b.autowrap_mode = TextServer.AUTOWRAP_OFF
		b.toggle_mode = true
		b.tooltip_text = MODE_TIPS[mode]
		b.pressed.connect(func() -> void: main._set_pose_tool(mode))
		_lit.append([b, func(_p: Dictionary) -> bool: return main.pose_tool == mode])
	var pull := _button(row, "Pull", "link", "PoseBar_Pull")
	pull.autowrap_mode = TextServer.AUTOWRAP_OFF
	pull.toggle_mode = true
	pull.tooltip_text = "Pull: a hand or foot dragged brings the arm or leg and the body after it"
	pull.pressed.connect(main._toggle_pose_pull)
	_lit.append([pull, func(_p: Dictionary) -> bool: return bool(main.settings.get_value("interface", "pose_pull"))])
	var aim := _button(row, "Look at figure", "locate-fixed", "PoseBar_Look_at_figure")
	aim.autowrap_mode = TextServer.AUTOWRAP_OFF
	aim.pressed.connect(func() -> void: main._run_action("pose_refocus"))
	refresh()
	return slots


## One part the figure wears ("hair", "ears", "tail"): its name on a row that opens its fit
## sliders, Change... and Remove; with none worn, the row opens the library on its tab.
func _wear_slot(parent: Control, kind: String) -> void:
	var card := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.PANEL
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(ui_scale)))
	skin.set_corner_radius_all(roundi(9 * ui_scale))
	skin.set_content_margin_all(4 * ui_scale)
	card.add_theme_stylebox_override("panel", skin)
	parent.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", roundi(6 * ui_scale))
	card.add_child(column)
	var row := _button(column, kind.capitalize(), "chevron-right", "PoseWear_" + kind)
	row.flat = true
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	var fit := _slot(column)
	var under := kind + "_fit"
	for t: Array in FITS[kind]:
		var key: String = t[4]
		var per: float = t[5]  # the slider's numbers for one of the pose's
		var rest := 1.0 if key == "size" else 0.0
		_slider(fit, t[0], t[1], t[2], t[3], key, func(p: Dictionary) -> float: return float(p.get(under, {}).get(key, rest)) * per,
				func(v: float) -> float: return v / per, under)
	var acts := _grid(fit, 2)
	var change := _button(acts, "Change...", "", "PoseWear_change_" + kind)
	change.alignment = HORIZONTAL_ALIGNMENT_CENTER
	change.pressed.connect(func() -> void: main._run_action("pose_" + kind))
	var off := _button(acts, "Remove", "", "PoseWear_remove_" + kind)
	off.alignment = HORIZONTAL_ALIGNMENT_CENTER
	off.pressed.connect(func() -> void:
		if kind == "hair":
			main._set_pose_hair(PoseHair.NONE)
		else:
			main._set_pose_part(kind, ""))
	row.pressed.connect(func() -> void:
		if not _worn(_pose(), kind):
			main._run_action("pose_" + kind)
			return
		_open_slot = "" if _open_slot == kind else kind
		refresh())
	_wear[kind] = [row, fit]


func _worn(pose: Variant, kind: String) -> bool:
	if pose == null:
		return false
	var id := str(pose.get(kind, ""))
	return id != PoseHair.NONE if kind == "hair" else id != ""


## Segmented choices in one track: its grid is the track's child.
func _track(parent: Control, columns: int) -> PanelContainer:
	var track := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.BUTTON
	skin.set_corner_radius_all(roundi(9 * ui_scale))
	skin.set_content_margin_all(2 * ui_scale)
	track.add_theme_stylebox_override("panel", skin)
	parent.add_child(track)
	var g := _grid(track, columns)
	g.add_theme_constant_override("h_separation", roundi(2 * ui_scale))
	return track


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
		main._log_op("pose_camera" if under == "" else "pose_fit"))
	parent.add_child(s)
	_slid.append([s, read])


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


## The figure being posed, by name and picture; tapped, the figures to change it for.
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
	var go := TextureRect.new()
	go.texture = UiTheme.tinted("chevron-right", UiTheme.DIM, roundi(16 * ui_scale))
	go.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(go)
	for c: Control in [row, _fig_thumb, _fig_name, go]:
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	card.tooltip_text = "Change the figure"
	card.set_meta("ui_name", "PoseMode_pose_models")
	card.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed:
			main._run_action("pose_models"))


func _caption(parent: Control, words: String) -> void:
	var l := Label.new()
	l.text = words
	l.theme_type_variation = "Caption"
	parent.add_child(l)


## A place in a block for one of main's boxes (bone, fingers, body, light), where it reads.
func _slot(parent: Control) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(6 * ui_scale))
	parent.add_child(box)
	return box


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


## The panel brought level with the scene: what is picked, pressed, the sliders, the objects.
func refresh() -> void:
	var pose: Variant = _pose()
	if pose == null:
		return
	var props: Array = pose.get("props", [])
	var picked := int(pose.get("picked", -1))
	if picked != _seen_pick:  # picked on the canvas or in the list: the panel follows
		_seen_pick = picked
		var thing: bool = picked >= 0 and picked < props.size() and not props[picked]["kind"] in ["pfigure", "figure"]
		if thing:
			_inspect = "object"
		elif _inspect == "object":
			_inspect = "figure"
	if main.pose_tool != _seen_tool:
		_seen_tool = main.pose_tool
		_inspect = {"light": "sun", "camera": "camera"}.get(_seen_tool, "object" if _inspect == "object" else "figure")
	for lit: Array in _lit:
		(lit[0] as Button).set_pressed_no_signal(lit[1].call(pose))
	if not _dragging:
		for slid: Array in _slid:
			(slid[0] as ValueSlider).set_value_quietly(slid[1].call(pose))
	_tabs.visible = _inspect == "figure"
	for page: String in _pages:
		_pages[page].visible = page == (_tab if _inspect == "figure" else _inspect)
	for kind: String in _wear:
		var worn := _worn(pose, kind)
		var row: Button = _wear[kind][0]
		row.text = "%s · %s" % [kind.capitalize(), _part_name(pose, kind)] if worn else "+ %s" % kind.capitalize()
		var open := worn and _open_slot == kind
		row.icon = UiTheme.icon("chevron-down" if open else "chevron-right") if worn else null
		_wear[kind][1].visible = open
		if kind == "hair" and open:  # the figure's own hair has nothing to fit
			for c in _wear[kind][1].get_children():
				if c is ValueSlider:
					c.visible = str(pose.get("hair", "")) != ""
	_summarise(pose)
	var sig := "%d|%s|%s|%s" % [picked, _inspect, str(pose.get("model", "")), ",".join(props.map(func(p: Dictionary) -> String: return "%s%s" % [PoseObjectsPanel.name_of(p, 0), p.get("hidden", false)]))]
	if sig == _scene_sig:
		return
	_scene_sig = sig
	for c in _objects.get_children():
		_objects.remove_child(c)
		c.queue_free()
	var own: String = "Mannequin" if not pose.has("model") else _model_name(pose["model"])
	_object(own, "person-standing", "PoseScene_figure", _inspect == "figure", func() -> void:
		_inspect = "figure"
		if main.pose_tool in ["light", "camera"]:
			main._set_pose_tool("pose")
		main._pose_pick_object.call_deferred(-1))
	for i in props.size():
		var figure: bool = props[i]["kind"] in ["pfigure", "figure"]
		var at := i
		_object(PoseObjectsPanel.name_of(props[i], i),
				"eye-off" if props[i].get("hidden", false) else "person-standing" if figure else "box", "PoseScene_%d" % i,
				_inspect == "object" and i == picked, func() -> void:
					_inspect = "figure" if figure else "object"
					main._pose_pick_object.call_deferred(at))
	_object("Sun", "sun", "PoseScene_sun", _inspect == "sun", func() -> void:
		_inspect = "sun"
		main._set_pose_tool("light"))
	_object("Camera", "camera", "PoseScene_camera", _inspect == "camera", func() -> void:
		_inspect = "camera"
		refresh())


func _part_name(pose: Dictionary, kind: String) -> String:
	var id := str(pose.get(kind, ""))
	if kind != "hair":
		return PoseParts.name_of(id).trim_suffix(" ears").trim_suffix(" tail")
	if id == "":
		return "As made"
	for style: Dictionary in PoseHair.list():
		if style["id"] == id:
			return style["name"]
	return id.capitalize()


## The card, the picked thing's name and the scene block's summary brought level with the pose.
func _summarise(pose: Dictionary) -> void:
	var model := str(pose.get("model", ""))
	if model != _fig_shown:
		_fig_shown = model
		_fig_name.text = "Mannequin" if model == "" else _model_name(model)
		var thumb: Texture2D = PoseLibrary.model_thumb(model) if model != "" else null
		_fig_thumb.texture = thumb if thumb else UiTheme.tinted("person-standing", UiTheme.DIM, roundi(_touch))
	var cams: int = pose.get("cameras", []).size()
	_kept.text = "None saved" if cams == 0 else "1 saved" if cams == 1 else "%d saved" % cams
	_kept.disabled = cams == 0
	var props: Array = pose.get("props", [])
	var picked := int(pose.get("picked", -1))
	match _inspect:
		"object":
			_head_name.text = PoseObjectsPanel.name_of(props[picked], picked) if picked >= 0 and picked < props.size() else "Object"
		"sun":
			_head_name.text = "Sun"
		"camera":
			_head_name.text = "Camera"
		_:
			_head_name.text = _fig_name.text
	aux.summary("scene", "%d things" % (props.size() + 3))


func _object(words: String, icon_name: String, ui_name: String, on: bool, pick: Callable) -> void:
	var b := _button(_objects, words, icon_name, ui_name)
	b.toggle_mode = true
	b.set_pressed_no_signal(on)
	b.pressed.connect(pick)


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
	var row: HFlowContainer = bar.get_child(0)
	var line := float(row.get_theme_constant("h_separation")) * (row.get_child_count() - 1)
	for b: Control in row.get_children():
		line += ceilf(b.get_combined_minimum_size().x)
	row.custom_minimum_size.x = minf(line, rest.size.x - bar.get_theme_stylebox("panel").get_minimum_size().x)
	bar.reset_size()
	bar.position = Vector2(rest.position.x + maxf(0.0, (rest.size.x - bar.size.x) * 0.5), rest.position.y + 8.0 * ui_scale)
	return rest


func covers(p: Vector2) -> bool:
	return aux.get_global_rect().has_point(p) or bar.get_global_rect().has_point(p)

class_name PoseShell
extends Control

## The 3D mode: the page given over to a pose layer's scene, the drawing tools put away.
## PoseForge's galleries docked on the left (poses, hands, models, objects), what to add and
## adjust on the right (the bone inspector, fingers, light and body shape, main's own boxes
## lent while the mode is on), the scene's camera and look along the top, and its figure and
## objects along the bottom, each picked with a tap. Done gives the editor back.

var main: Node
var ui_scale := 1.0
var top: PanelContainer
var left: PanelContainer
var right: PanelContainer
var bottom: PanelContainer
var gallery: PoseGallery
var right_box: VBoxContainer  # main's bone, finger and body boxes go in here, under the buttons
var _scene_row: HBoxContainer
var _scene_sig := ""
var _since := 0.0
var _top_h := 0.0
var hint: Label  # the name of the button last touched or hovered, as the studio's tool info box says it

## [tip, icon, action] along the top; [] is a gap.
const TOP := [
	["Undo", "undo-2", "undo"], ["Redo", "redo-2", "redo"], ["Paint on objects with the pen (again: pose)", "brush", "pose_paint"], [],
	["Camera: front, three-quarter, side, back", "rotate-3d", "pose_view"], ["Distance", "zoom-in", "pose_distance"],
	["Lens: long to wide", "focus", "pose_lens"], ["Camera: roll and lens", "camera", "pose_camera"],
	["Parallel projection", "box", "pose_ortho"], ["Manga perspective", "scan", "pose_manga"],
	["Keep this camera", "bookmark-plus", "pose_keep_camera"], ["Next kept camera", "chevron-right", "pose_next_camera"],
	["Look at the figure being posed", "locate-fixed", "pose_refocus"], ["Lens shift", "move", "pose_shift"], ["Camera from the perspective ruler", "ruler", "pose_match_ruler"], [],
	["Shading: realistic, toon, outline, flat, clay", "palette", "pose_shader"], ["Fog", "cloud", "pose_fog"],
	["Shadows on or off", "sun", "pose_shadows"], ["Panorama background", "image-plus", "pose_panorama"], ["Export as panorama image (360°)", "globe", "pose_export_panorama"], [],
	["Mannequin poses: apply a kept one, or keep this one", "library", "pose_library"], ["Mirror the pose", "flip-horizontal", "pose_mirror"], ["Hands: relaxed, open, fist, pointing", "hand", "pose_hands"],
	["Bone inspector: exact turns of the picked bone", "bone", "pose_bone"], ["Each finger by its own slider", "grab", "pose_fingers"],
	["Joint limits", "lock", "pose_limits"], ["Pose from a photo", "camera", "pose_scan"], ["Hand from a photo", "hand", "pose_scan_hand"],
	["Mannequin on or off", "person-standing", "pose_figure"], ["Reset the figure", "rotate-ccw", "pose_reset"],
]

## [tip, icon, action] in the right column, four across.
const ADD := [
	["Add a box", "box", "pose_add_box"], ["Add a ball", "circle", "pose_add_ball"], ["Add a cylinder", "cylinder", "pose_add_cylinder"],
	["Add a floor", "square", "pose_add_floor"], ["Add a room", "layout-dashboard", "pose_add_room"], ["Add a model (.glb, .vrm, .obj)", "import", "pose_import_model"],
	["Copy the figure as another", "users", "pose_copy_figure"], ["Pose the picked figure", "refresh-cw", "pose_swap_figure"],
]
const PICKED := [
	["Bigger", "zoom-in", "pose_prop_bigger"], ["Smaller", "minimize-2", "pose_prop_smaller"], ["Turn", "rotate-cw", "pose_prop_turn"],
	["Equally spaced copies", "copy-plus", "pose_copies"], ["Hide or show", "eye-off", "pose_hide_picked"], ["Delete", "trash-2", "pose_prop_delete"],
]


func build(canvas: Node, scale: float) -> void:
	main = canvas
	ui_scale = scale
	position = Vector2.ZERO
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page between the panels takes the pen
	set_anchors_preset(Control.PRESET_FULL_RECT)
	# Along the top: Done first, then the camera and the look.
	top = _panel()
	var top_row := HBoxContainer.new()
	top.add_child(top_row)
	var done := Button.new()
	done.text = "Done"
	done.icon = UiTheme.icon("check")
	done.focus_mode = Control.FOCUS_NONE
	done.tooltip_text = "Back to drawing"
	done.set_meta("ui_name", "Pose_mode_done")
	done.custom_minimum_size = Vector2(110, 44) * ui_scale
	done.pressed.connect(func() -> void: main._exit_pose_mode())
	top_row.add_child(done)
	var title := Label.new()
	title.text = "3D MODE"
	title.theme_type_variation = "Caption"
	title.custom_minimum_size.x = 80 * ui_scale
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top_row.add_child(title)
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(flow)
	for t: Array in TOP:
		if t.is_empty():
			var gap := Control.new()
			gap.custom_minimum_size = Vector2(10, 10) * ui_scale
			flow.add_child(gap)
			continue
		flow.add_child(_icon(t[0], t[1], t[2]))
	var hint_box := PanelContainer.new()  # what a button does, readable, at the bar's end
	var hb := StyleBoxFlat.new()
	hb.bg_color = UiTheme.BUTTON
	hb.set_corner_radius_all(roundi(8 * ui_scale))
	hb.content_margin_left = 12 * ui_scale
	hb.content_margin_right = 12 * ui_scale
	hint_box.add_theme_stylebox_override("panel", hb)
	hint_box.custom_minimum_size = Vector2(300, 40) * ui_scale
	hint_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(hint_box)
	hint = Label.new()
	hint.text = "Pose the figure: drag its joints"
	hint.clip_text = true
	hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.add_child(hint)
	# On the left, the galleries.
	left = _panel()
	gallery = PoseGallery.new()
	gallery.can_add = true
	gallery.store = main.settings
	gallery.save_pose_requested.connect(func(whole: bool) -> void: main._save_my_pose(gallery, whole))
	gallery.scene_chosen.connect(func(entry: Dictionary) -> void: main._apply_my_scene(entry))
	left.add_child(gallery)
	gallery.build(main.current.pose().get("model", "") if main.current.pose() else "", ui_scale, "body", 104.0)
	gallery.pose_chosen.connect(func(entry: Dictionary) -> void: main._apply_library_pose(entry))
	gallery.model_chosen.connect(func(id: String) -> void: main._set_pose_model(id))
	gallery.model_added.connect(func(id: String) -> void: main._pose_add_figure(id))
	gallery.anim_frame.connect(func(anim: Dictionary, frame: int, first: bool) -> void: main._apply_anim_frame(anim, frame, first))
	gallery.anim_released.connect(func() -> void: main._log_op("pose_anim"))
	gallery.prop_chosen.connect(func(id: String) -> void: main._pose_add_prop(id))
	# On the right, what to add, what to do to the picked object, then main's boxes.
	right = _panel()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	right_box = VBoxContainer.new()
	right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(right_box)
	_caption("ADD TO THE SCENE", right_box)
	right_box.add_child(_grid(ADD))
	_caption("PICKED OBJECT", right_box)
	right_box.add_child(_grid(PICKED))
	# Along the bottom, the scene: the figure and each object, a tap to pick.
	bottom = _panel()
	var bscroll := ScrollContainer.new()
	bscroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	bottom.add_child(bscroll)
	_scene_row = HBoxContainer.new()
	bscroll.add_child(_scene_row)
	refresh_scene()


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Dock"
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(p)
	return p


func _caption(text: String, parent: Control) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Caption"
	parent.add_child(l)


func _icon(tip: String, icon_name: String, action: String) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(44, 44) * ui_scale
	b.set_meta("ui_name", "PoseMode_" + action)
	b.pressed.connect(func() -> void:
		main._run_action(action)
		hint.text = tip)
	b.mouse_entered.connect(func() -> void: hint.text = tip)
	return b


func _grid(items: Array) -> GridContainer:
	var g := GridContainer.new()
	g.columns = 4
	for t: Array in items:
		var b := _icon(t[0], t[1], t[2])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)
	return g


## The figure and each object as buttons, the picked one pressed; rebuilt when they change.
func refresh_scene() -> void:
	var pose: Variant = main.current.pose() if main.current.kind == "pose" else null
	if pose == null:
		return
	var props: Array = pose.get("props", [])
	var picked := int(pose.get("picked", -1))
	var sig := "%d|%s|%s" % [picked, str(pose.get("model", "")), ",".join(props.map(func(p: Dictionary) -> String: return "%s%s" % [PoseObjectsPanel.name_of(p, 0), p.get("hidden", false)]))]
	if sig == _scene_sig:
		return
	_scene_sig = sig
	if gallery.model_id != str(pose.get("model", "")):
		gallery.model_id = str(pose.get("model", ""))  # the figure being posed changed: its model is the one marked
		if gallery.tab == "models":
			gallery.show_tab("models")
	for c in _scene_row.get_children():
		_scene_row.remove_child(c)
		c.queue_free()
	var fig := Button.new()
	fig.text = ("Mannequin" if not pose.has("model") else _model_name(pose["model"])) + " (posing)"
	fig.icon = UiTheme.icon("person-standing")
	fig.toggle_mode = true
	fig.button_pressed = picked < 0
	fig.focus_mode = Control.FOCUS_NONE
	fig.set_meta("ui_name", "PoseScene_figure")
	fig.pressed.connect(func() -> void: main._pose_pick_object(-1))
	_scene_row.add_child(fig)
	for i in props.size():
		var b := Button.new()
		var figure: bool = props[i]["kind"] in ["pfigure", "figure"]
		b.text = (_model_name(props[i]["model"]) if props[i]["kind"] == "pfigure" else PoseObjectsPanel.name_of(props[i], i))
		b.icon = UiTheme.icon("eye-off" if props[i].get("hidden", false) else "person-standing" if figure else "box")
		if figure:
			b.tooltip_text = "Pose this figure"
		b.toggle_mode = true
		b.button_pressed = i == picked
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "PoseScene_%d" % i)
		b.pressed.connect(func() -> void: main._pose_pick_object(i))
		_scene_row.add_child(b)


func _model_name(id: String) -> String:
	for m: Dictionary in PoseLibrary.models():
		if m["id"] == id:
			return m["name"]
	return id.capitalize()


func _process(delta: float) -> void:
	_since += delta
	if _since > 0.25:  # the scene changes by many paths (undo, a drag, a gallery): looked at a few times a second
		_since = 0.0
		refresh_scene()


## The panels round the edges; what is left between them is the page's.
func layout(size: Vector2) -> Rect2:
	top.position = Vector2.ZERO
	top.size = Vector2(size.x, top.get_combined_minimum_size().y)
	var y := top.size.y
	if absf(y - _top_h) > 0.5:
		_top_h = y
		main._layout.call_deferred()  # the icons wrap once the bar has its width: its height is known a frame later
	bottom.reset_size()
	var bh := maxf(bottom.get_combined_minimum_size().y, 56 * ui_scale)
	var lw := minf(330.0 * ui_scale, size.x * 0.24)
	var rw := clampf(right.get_combined_minimum_size().x, 260.0 * ui_scale, size.x * 0.24)
	left.position = Vector2(0, y)
	left.size = Vector2(lw, size.y - y)
	right.position = Vector2(size.x - rw, y)
	right.size = Vector2(rw, size.y - y)
	bottom.position = Vector2(lw, size.y - bh)
	bottom.size = Vector2(size.x - lw - rw, bh)
	return Rect2(lw, y, size.x - lw - rw, size.y - y - bh)


func covers(p: Vector2) -> bool:
	for panel: Control in [top, left, right, bottom]:
		if panel.visible and panel.get_global_rect().has_point(p):
			return true
	return false

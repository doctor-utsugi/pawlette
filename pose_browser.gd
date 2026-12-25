class_name PoseBrowser
extends Control

## PoseForge's galleries (PoseGallery) in a window over the page: whatever is picked closes it,
## except an animation, whose frames are gone through with the slider.

signal pose_chosen(pose: Dictionary)
signal model_chosen(id: String)
signal prop_chosen(id: String)
signal closed
signal model_added(id: String)
signal anim_frame(anim: Dictionary, frame: int, first: bool)
signal anim_released
signal save_requested(gallery: PoseGallery, whole: bool)
signal scene_chosen(entry: Dictionary)
signal hair_chosen(id: String)
signal part_chosen(kind: String, id: String)

var store: Settings
var hair: Variant = null  # the posed figure's hairstyle, for the Hair tab
var parts := {}  # its "ears" and "tail", for their tabs
var look_pose := {}  # the posed figure, shown in T-pose beside the Look window; empty: no preview
var _pending := {}  # what Wear puts on: "model", "hair", "ears", "tail"
var _preview: PoseView
var _turn := 0.6  # the preview's yaw, turned by a drag over it
var _framing := {}  # "focus" and "dist" that fit the figure tried on, worked out when it changes
var can_add := false  # a "+" on each figure, for another one in the scene


const WINDOW := Vector2(1000, 700)  # dp, at least, room allowing
const LARGEST := Vector2(1700, 1150)  # dp, so a big monitor does not get a wall of thumbnails
const SHARE := 0.92  # of the window it takes otherwise


func open(current_model: String, ui_scale: float, start_tab := "body", desktop := false) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var full := OS.get_name() == "Android"
	var area := size if full else (size * SHARE).clamp(WINDOW * ui_scale, LARGEST * ui_scale).min(size - Vector2(48, 48) * ui_scale)
	var touch := (36.0 if desktop else 50.0) * ui_scale
	var narrow := area.x / ui_scale < 560.0  # tabs on top then, as docked in 3D mode

	var panel := PanelContainer.new()
	add_child(panel)
	var frame: StyleBoxFlat
	if full:
		frame = StyleBoxFlat.new()
		frame.bg_color = Color(UiTheme.DOCK, 1.0)
		panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	else:
		UiTheme.backdrop(self)
		panel.theme_type_variation = "Dialog"
		frame = panel.get_theme_stylebox("panel", "Dialog").duplicate() as StyleBoxFlat
	frame.set_content_margin_all(12.0 * ui_scale)
	panel.add_theme_stylebox_override("panel", frame)
	if not full:
		panel.size = area
		panel.position = ((size - area) * 0.5).round()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(8 * ui_scale))
	panel.add_child(box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", roundi(12 * ui_scale))
	box.add_child(head)
	var title := Label.new()
	title.text = "Poses"
	var only := ["fav", "mine", "body", "hand", "anim"]
	if start_tab in ["models", "hair", "ears", "tail"]:
		title.text = "Look"
		only = ["models", "hair", "ears", "tail"]
	elif start_tab == "props":
		title.text = "Objects"
		only = ["props"]
	title.theme_type_variation = "Heading"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var search := HBoxContainer.new()
	search.custom_minimum_size = Vector2(minf(460.0 * ui_scale, area.x * 0.5), touch)
	head.add_child(search)
	var shut := Button.new()
	shut.icon = UiTheme.icon("x")
	shut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.tooltip_text = "Close"
	shut.focus_mode = Control.FOCUS_NONE
	shut.custom_minimum_size = Vector2(touch, touch)
	shut.set_meta("ui_name", "Pose_close")
	shut.pressed.connect(close)
	head.add_child(shut)
	box.add_child(HSeparator.new())

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", roundi(12 * ui_scale))
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(middle)
	var tabs: VBoxContainer = null
	if not narrow:
		tabs = VBoxContainer.new()
		tabs.custom_minimum_size.x = (170.0 if desktop else 190.0) * ui_scale
		middle.add_child(tabs)
		middle.add_child(VSeparator.new())
	var gallery := PoseGallery.new()
	gallery.store = store
	gallery.can_add = can_add
	gallery.tabs_into = tabs
	gallery.only = only
	gallery.search_into = search
	gallery.tab_height = 36.0 if desktop else 50.0
	gallery.save_pose_requested.connect(func(whole: bool) -> void: save_requested.emit(gallery, whole))
	gallery.scene_chosen.connect(func(entry: Dictionary) -> void:
		scene_chosen.emit(entry)
		close())
	gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(gallery)
	gallery.hair = hair
	gallery.parts = parts
	gallery.build(current_model, ui_scale, start_tab)
	var looking := title.text == "Look" and not look_pose.is_empty()
	if looking:
		_build_preview(middle, ui_scale, touch)
	gallery.hair_chosen.connect(func(id: String) -> void:
		if looking:
			_try("hair", id)
			return
		hair_chosen.emit(id)
		close())
	gallery.part_chosen.connect(func(kind: String, id: String) -> void:
		if looking:
			_try(kind, id)
			return
		part_chosen.emit(kind, id)
		close())
	gallery.model_added.connect(func(id: String) -> void:
		model_added.emit(id)
		close())
	gallery.anim_frame.connect(func(anim: Dictionary, frame: int, first: bool) -> void: anim_frame.emit(anim, frame, first))
	gallery.anim_released.connect(func() -> void: anim_released.emit())
	gallery.pose_chosen.connect(func(entry: Dictionary) -> void:
		pose_chosen.emit(entry)
		close())
	gallery.model_chosen.connect(func(id: String) -> void:
		if looking:
			_try("model", id)
			return
		model_chosen.emit(id)
		close())
	gallery.prop_chosen.connect(func(id: String) -> void:
		prop_chosen.emit(id)
		close())


## The figure in T-pose wearing what is picked, with Cancel and Wear under it.
func _build_preview(middle: Container, ui_scale: float, touch: float) -> void:
	middle.add_child(VSeparator.new())
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 300.0 * ui_scale
	side.add_theme_constant_override("separation", roundi(8 * ui_scale))
	middle.add_child(side)
	var shown := SubViewportContainer.new()
	shown.stretch = true
	shown.size_flags_vertical = Control.SIZE_EXPAND_FILL
	shown.mouse_default_cursor_shape = Control.CURSOR_DRAG
	shown.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_turn -= e.relative.x * 0.012
			_show_preview()
			shown.accept_event())
	side.add_child(shown)
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	shown.add_child(vp)
	_preview = PoseView.new()
	vp.add_child(_preview)
	_preview.camera.keep_aspect = Camera3D.KEEP_WIDTH  # a tall narrow view: the arms' span decides
	shown.resized.connect(func() -> void:
		_framing = {}
		_show_preview.call_deferred())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(8 * ui_scale))
	side.add_child(row)
	for t: Array in [["Cancel", "DialogButton"], ["Wear", "PrimaryButton"]]:
		var b := Button.new()
		b.text = t[0]
		b.theme_type_variation = t[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = touch
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "PoseLook_" + String(t[0]).to_lower())
		row.add_child(b)
		if t[0] == "Cancel":
			b.pressed.connect(close)
		else:
			b.pressed.connect(_wear)
	_show_preview.call_deferred()


func _try(key: String, id: String) -> void:
	_pending[key] = id
	_framing = {}
	_show_preview()


func _show_preview() -> void:
	if _preview == null or not _preview.is_inside_tree():
		return
	var p := look_pose.duplicate(true)
	for key: String in _pending:
		p[key] = _pending[key]
		p[key + "_fit"] = {}  # as main puts a new piece on: unfitted
	p.erase("model_fit")
	for key: String in ["props", "panorama", "cameras", "focus"]:
		p.erase(key)
	p["bones"] = {}  # its rest pose
	p["picked"] = -1
	p["offset"] = Vector3.ZERO
	p["turn"] = 0.0
	p["fog"] = 0.0
	p["guides"] = false
	p["shift"] = Vector2.ZERO
	p["roll"] = 0.0
	p["fov"] = 30.0
	p["dist"] = 5.0
	p["ortho"] = false
	p["manga"] = false
	p["pitch"] = 0.05
	p["yaw"] = _turn
	if _framing.is_empty():
		_preview.apply(p)
		_framing = _fit_figure()
	p.merge(_framing, true)
	_preview.apply(p)


## Where the camera looks and how far back it stands for the figure, any model or body
## height, to fill the view: its height in a tall view, its arms' span in a wide one.
func _fit_figure() -> Dictionary:
	var shown: Node3D = _preview.model if _preview.model else _preview.figure
	var box := PoseView._bounds(shown, shown.get_parent().global_transform)
	# the mesh's box is its rest pose (arms down): the bones, to the fingertips, say where the posed arms reach
	var sk := _preview.skeleton
	if sk and _preview.model:
		for i in sk.get_bone_count():
			var at := sk.global_transform * sk.get_bone_global_pose(i).origin
			box = box.expand(at)
	var view := (_preview.get_viewport() as SubViewport).size
	if box.size == Vector3.ZERO or view.x <= 0 or view.y <= 0:
		return {}
	# the lens as the camera really has it: how wide and tall the view is one metre away
	var cam := _preview.camera
	var mid := Vector2(view) * 0.5
	var wide := cam.project_position(Vector2(view.x, mid.y), 1.0).distance_to(cam.project_position(Vector2(0, mid.y), 1.0)) * 0.5
	var tall := cam.project_position(Vector2(mid.x, view.y), 1.0).distance_to(cam.project_position(Vector2(mid.x, 0), 1.0)) * 0.5
	# turned any way, the figure stays inside the circle its arms sweep; a bit more for the nearer hand
	var reach := Vector2(box.size.x, box.size.z).length() * 0.5
	var across := reach * 1.1 / sin(atan(wide))
	var up := box.size.y * 0.55 / tall + reach
	return {"focus": box.get_center() - PoseView.TARGET, "dist": maxf(across, up)}


## What was tried on, put on the posed figure: the figure first, its parts over it.
func _wear() -> void:
	if _pending.has("model"):
		model_chosen.emit(_pending["model"])
	if _pending.has("hair"):
		hair_chosen.emit(_pending["hair"])
	for kind: String in ["ears", "tail"]:
		if _pending.has(kind):
			part_chosen.emit(kind, _pending[kind])
	close()


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

class_name PoseBrowser
extends Control

## PoseForge's galleries (PoseGallery) in a sheet over the page: a model or an object picked
## closes it, a pose is set and it stays for another.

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

var store: Settings
var hair: Variant = null  # the posed figure's hairstyle, for the Hair tab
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
	gallery.search_into = search
	gallery.tab_height = 36.0 if desktop else 50.0
	gallery.save_pose_requested.connect(func(whole: bool) -> void: save_requested.emit(gallery, whole))
	gallery.scene_chosen.connect(func(entry: Dictionary) -> void: scene_chosen.emit(entry))
	gallery.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	middle.add_child(gallery)
	gallery.hair = hair
	gallery.build(current_model, ui_scale, start_tab)
	gallery.hair_chosen.connect(func(id: String) -> void:
		hair_chosen.emit(id)
		close())
	gallery.model_added.connect(func(id: String) -> void:
		model_added.emit(id)
		close())
	gallery.anim_frame.connect(func(anim: Dictionary, frame: int, first: bool) -> void: anim_frame.emit(anim, frame, first))
	gallery.anim_released.connect(func() -> void: anim_released.emit())
	gallery.pose_chosen.connect(func(entry: Dictionary) -> void: pose_chosen.emit(entry))
	gallery.model_chosen.connect(func(id: String) -> void:
		model_chosen.emit(id)
		close())
	gallery.prop_chosen.connect(func(id: String) -> void:
		prop_chosen.emit(id)
		close())


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

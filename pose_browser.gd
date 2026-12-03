class_name PoseBrowser
extends Control

## PoseForge's galleries (PoseGallery) in a sheet over the page: a model or an object picked
## closes it, a pose is set and it stays for another.

signal pose_chosen(pose: Dictionary)
signal model_chosen(id: String)
signal prop_chosen(id: String)
signal closed
signal save_requested(gallery: PoseGallery, whole: bool)
signal scene_chosen(entry: Dictionary)

var store: Settings


func open(current_model: String, ui_scale: float, start_tab := "body") -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(minf(size.x - 40, 900 * ui_scale), size.y - 80 * ui_scale)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Poses"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	var gallery := PoseGallery.new()
	gallery.store = store
	gallery.save_pose_requested.connect(func(whole: bool) -> void: save_requested.emit(gallery, whole))
	gallery.scene_chosen.connect(func(entry: Dictionary) -> void: scene_chosen.emit(entry))
	gallery.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(gallery)
	gallery.build(current_model, ui_scale, start_tab)
	gallery.pose_chosen.connect(func(entry: Dictionary) -> void: pose_chosen.emit(entry))
	gallery.model_chosen.connect(func(id: String) -> void:
		model_chosen.emit(id)
		close())
	gallery.prop_chosen.connect(func(id: String) -> void:
		prop_chosen.emit(id)
		close())
	var close_b := Button.new()
	close_b.text = "Close"
	close_b.icon = UiTheme.icon("x")
	close_b.focus_mode = Control.FOCUS_NONE
	close_b.set_meta("ui_name", "Pose_close")
	close_b.pressed.connect(close)
	box.add_child(close_b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

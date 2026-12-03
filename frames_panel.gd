class_name FramesPanel
extends Control

## The timeline's frame commands in one sheet: go to a frame, a label or a key (CSP's Move frame),
## insert or delete several frames (CSP's insert / delete frame, on every layer or this one only),
## and the frame rate, its timing kept or not.

signal closed

var main: Node
var _scale := 1.0
var _count := 1
var _keep := true


func open(of: Node, ui_scale: float) -> void:
	main = of
	_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = minf(480 * ui_scale, size.x - 32)
	panel.add_child(box)
	var head := Label.new()
	head.text = "Frames"
	head.theme_type_variation = "Heading"
	box.add_child(head)

	_caption("GO TO", box)
	var at := _slider("Frame", 1.0, maxf(main.anim_frames, 1.0001), main.anim_frame + 1, box, "Frames_goto")
	at.value_changed.connect(func(v: float) -> void: main._goto_frame(int(v) - 1))
	var jumps := HFlowContainer.new()
	box.add_child(jumps)
	_btn("Previous key", "chevron-first", jumps, "Frames_key_prev").pressed.connect(func() -> void:
		main._goto_key(-1)
		at.set_value_quietly(main.anim_frame + 1))
	_btn("Next key", "chevron-last", jumps, "Frames_key_next").pressed.connect(func() -> void:
		main._goto_key(1)
		at.set_value_quietly(main.anim_frame + 1))
	var labels: Array = main.anim_labels.keys()
	labels.sort()
	for f: int in labels:
		_btn("%d: %s" % [f + 1, main.anim_labels[f]], "bookmark", jumps, "Frames_label_%d" % (f + 1)).pressed.connect(func() -> void:
			main._goto_frame(f)
			at.set_value_quietly(f + 1))

	_caption("INSERT OR DELETE", box)
	var count := _slider("How many", 1.0, 48.0, 1.0, box, "Frames_count")
	count.value_changed.connect(func(v: float) -> void: _count = int(v))
	var edits := HFlowContainer.new()
	box.add_child(edits)
	_btn("Insert after this frame", "plus", edits, "Frames_insert").pressed.connect(func() -> void:
		main._insert_frames(_count)
		close())
	_btn("Insert on this layer only", "layers", edits, "Frames_insert_layer").pressed.connect(func() -> void:
		main._insert_frames(_count, main._timing_lead())
		close())
	_btn("Delete from this frame", "minus", edits, "Frames_delete").pressed.connect(func() -> void:
		main._delete_frames(_count)
		close())

	_caption("FRAME RATE (now %d fps)" % main.anim_fps, box)
	var keep := _btn("Keep the timing (each frame held to last as long)", "timer", box, "Frames_keep")
	keep.toggle_mode = true
	keep.button_pressed = _keep
	keep.toggled.connect(func(on: bool) -> void: _keep = on)
	var rates := HFlowContainer.new()
	box.add_child(rates)
	for r in [6, 8, 12, 15, 24, 25, 30, 60]:
		var b := _btn("%d" % r, "", rates, "Frames_fps_%d" % r)
		b.disabled = r == main.anim_fps
		b.pressed.connect(func() -> void:
			main._change_fps(r, _keep)
			close())
	_btn("Done", "check", box, "Frames_done").pressed.connect(close)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _slider(text: String, lo: float, hi: float, v: float, parent: Control, ui_name: String) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = text
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.suffix = ""
	s.custom_minimum_size.y = 36 * _scale
	s.set_meta("ui_name", ui_name)
	parent.add_child(s)
	return s


func _btn(text: String, icon_name: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	if icon_name != "":
		b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 38 * _scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func _caption(text: String, parent: Control) -> void:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = "Caption"
	parent.add_child(l)


func close() -> void:
	closed.emit()
	queue_free()

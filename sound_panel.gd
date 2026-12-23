class_name SoundPanel
extends Control

## CSP's audio tracks: every sound the animation has, each starting at its frame and keyed for
## volume (a key at the frame showing; between keys the volume glides), added from files or taken
## away. The tracks are mixed again as they change.

signal closed

var main: Node
var _scale := 1.0
var _box: VBoxContainer


func open(of: Node, ui_scale: float) -> void:
	main = of
	_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(500 * ui_scale, size.x - 32), minf(size.y - 64, 640 * ui_scale))
	panel.add_child(scroll)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_box)
	_fill()
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var head := Label.new()
	head.text = "Sound"
	head.theme_type_variation = "Heading"
	_box.add_child(head)
	var adds := HFlowContainer.new()
	_box.add_child(adds)
	_btn("Add a sound file (from frame %d)" % (main.anim_frame + 1), "music", adds, "Sound_add").pressed.connect(func() -> void:
		main._pick_file("Sound", PackedStringArray(["*.mp3", "*.m4a", "*.aac", "*.ogg", "*.wav"]), func(path: String) -> void:
			if main._add_sound(main._picked_name(path, "Sound") + "." + path.get_extension().to_lower(), FileAccess.get_file_as_bytes(path), main.anim_frame):
				main._log_op("audio")
				_fill.call_deferred()
			else:
				main._hint("Could not read that sound")))
	var tracks: Array = main._sound_tracks()
	if tracks.is_empty():
		var none := Label.new()
		none.text = "No sound yet"
		none.theme_type_variation = "Caption"
		_box.add_child(none)
	for i in tracks.size():
		_row(i, tracks[i])
	_btn("Done", "check", _box, "Sound_done").pressed.connect(close)


func _row(i: int, t: Dictionary) -> void:
	var card := VBoxContainer.new()
	_box.add_child(card)
	var top := HBoxContainer.new()
	card.add_child(top)
	var name := Label.new()
	name.text = String(t["name"])
	name.clip_text = true
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(name)
	_btn("", "trash-2", top, "Sound_delete_%d" % i).pressed.connect(func() -> void:
		var list: Array = main._sound_tracks().duplicate()
		list.remove_at(i)
		main._set_audio({"tracks": list})
		_changed())
	var start := _slider("Starts at frame", 1.0, maxf(main.anim_frames, 1.0001), int(t["start"]) + 1, card, "Sound_start_%d" % i)
	start.released.connect(func(v: float) -> void:
		t["start"] = int(v) - 1
		_changed())
	var keys: Dictionary = t["keys"]
	var here := _slider("Volume at frame %d" % (main.anim_frame + 1), 0.0, 200.0, float(keys.get(main.anim_frame, _volume_at(keys, main.anim_frame))) * 100.0, card, "Sound_volume_%d" % i)
	here.suffix = "%"
	here.released.connect(func(v: float) -> void:
		keys[main.anim_frame] = v / 100.0  # a volume key here
		_changed())
	var row := HBoxContainer.new()
	card.add_child(row)
	var count := Label.new()
	count.text = "%d volume keys" % keys.size()
	count.theme_type_variation = "Caption"
	count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(count)
	_btn("No key here", "x", row, "Sound_unkey_%d" % i).pressed.connect(func() -> void:
		keys.erase(main.anim_frame)
		_changed())
	_btn("Clear keys", "trash-2", row, "Sound_clear_keys_%d" % i).pressed.connect(func() -> void:
		keys.clear()
		_changed())


## The volume the keys give at frame f (as the mix glides it), 1 with none.
func _volume_at(keys: Dictionary, f: int) -> float:
	if keys.is_empty():
		return 1.0
	var frames: Array = keys.keys()
	frames.sort()
	if f <= frames[0]:
		return keys[frames[0]]
	for k in range(1, frames.size()):
		if f <= frames[k]:
			return lerpf(keys[frames[k - 1]], keys[frames[k]], float(f - frames[k - 1]) / float(frames[k] - frames[k - 1]))
	return keys[frames[-1]]


func _changed() -> void:
	main._mix_sound()
	main.unsaved = true
	main._log_op("audio")
	_fill.call_deferred()


func _slider(text: String, lo: float, hi: float, v: float, parent: Control, ui_name: String) -> ValueSlider:
	var s := ValueSlider.new()
	s.label = text
	s.linear = true
	s.min_value = lo
	s.max_value = hi
	s.value = v
	s.suffix = ""
	s.custom_minimum_size.y = 34 * _scale
	s.set_meta("ui_name", ui_name)
	parent.add_child(s)
	return s


func _btn(text: String, icon_name: String, parent: Control, ui_name: String) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 38 * _scale
	b.set_meta("ui_name", ui_name)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()

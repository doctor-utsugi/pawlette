class_name QaHook
extends Node

## Debug builds only: the QA runner drives the app over adb, one command at a time from
## user://qa_cmd.txt (prep, run, end, who, has), answering in user://qa_out.txt.

const CMD := "user://qa_cmd.txt"
const OUT := "user://qa_out.txt"  # the last answer, also printed (this tablet's log rolls over in seconds)

var main: Node
var _busy := false


func _process(_delta: float) -> void:
	if _busy or not FileAccess.file_exists(CMD):
		return
	var line := FileAccess.get_file_as_string(CMD).strip_edges()
	DirAccess.remove_absolute(CMD)
	if line != "":
		_busy = true
		await _do(line.split("|"))
		_busy = false


func _say(text: String) -> void:
	print("PENQA " + text)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	if f:
		f.store_string(text)


func _wait(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _close_dialogs() -> void:
	for n in main.find_children("*", "ChoicePanel", true, false):
		n.queue_free()
	PickPanel.close_all(get_tree())
	if main.modal != null and is_instance_valid(main.modal) and main.modal.has_method("close"):
		main.modal.close()
	main.modal = null
	await _wait(4)


func _button(name: String) -> BaseButton:
	for n in main.find_children("*", "BaseButton", true, false):
		if n.has_meta("ui_name") and str(n.get_meta("ui_name")) == name and n.is_visible_in_tree():
			return n
	return null


func _do(c: PackedStringArray) -> void:
	var id := c[1] if c.size() > 1 else ""
	match c[0]:
		"prep":
			await _close_dialogs()
			main.unsaved = false
			main.save_in = -1.0
			var path: String = main.DRAWINGS + "/QA " + c[2] + ".can"
			Drafts.drop(path)
			for f in DirAccess.get_files_at(main.RECOVERY):
				DirAccess.remove_absolute(main.RECOVERY.path_join(f))
			main._open_document(path)
			await _wait(20)
			if c.size() > 3 and int(c[3]) >= 0:
				main._set_tool(int(c[3]))
			await _wait(10)
			_say("ready %s opened=%s layers=%d" % [id, main.doc_path == path, main.layers.size()])
		"run":
			var kind := c[2]
			var name := c[3]
			var layers_before: int = main.layers.size()
			var done := true
			match kind:
				"action":
					main._run_action(name)
				"call":
					if main.has_method(name):
						main.call(name)
					else:
						done = false
				_:
					var b := _button(name)
					if b == null:
						done = false
					else:
						var stays: bool = b.button_group != null and b.button_pressed and not b.button_group.allow_unpress
						if b.toggle_mode and not stays:  # as a tap does: a pressed radio button stays pressed
							b.button_pressed = not b.button_pressed
						b.pressed.emit()
			await _wait(45)
			var modal := "none"
			if main.modal != null and is_instance_valid(main.modal):
				modal = main.modal.get_script().get_global_name() if main.modal.get_script() else main.modal.get_class()
			_say("done %s ran=%s layers=%d->%d modal=%s" % [id, done, layers_before, main.layers.size(), modal])
		"end":
			await _close_dialogs()
			main.unsaved = false
			main.save_in = -1.0
			if main.doc_path.get_file().begins_with("QA "):
				Drafts.drop(main.doc_path)
				main._drop_tab(main.tab_index)
			await _wait(6)
			_say("ended %s" % id)
		"who":  # every button by that name, and its state
			var found := []
			for n in main.find_children("*", "BaseButton", true, false):
				if n.has_meta("ui_name") and str(n.get_meta("ui_name")) == c[2]:
					found.append("%s vis=%s tog=%s on=%s" % [n.get_path(), n.is_visible_in_tree(), n.toggle_mode, n.button_pressed])
			_say("who %s %s" % [id, " | ".join(found)])
		"set":  # a value by its path from main ("stabilizer.strength"), written as str_to_var reads it
			var at := _owner_of(c[2])
			at[0].set(at[1], str_to_var(c[3]))
			await _wait(10)
			_say("set %s %s=%s" % [id, c[2], var_to_str(at[0].get(at[1]))])
		"get":
			var at := _owner_of(c[2])
			_say("get %s %s=%s" % [id, c[2], var_to_str(at[0].get(at[1]))])
		"callv":  # a method of main with arguments, a JSON array
			var back: Variant = main.callv(c[2], JSON.parse_string(c[3]) if c.size() > 3 else [])
			await _wait(45)
			_say("called %s %s -> %s" % [id, c[2], var_to_str(back) if not back is Object else str(back)])
		"has":  # is this button on screen now?
			_say("has %s %s" % [id, _button(c[2]) != null])
		"probe":  # frame cost of each part on screen: hide it a moment and time the frames
			await _probe(c[2] if c.size() > 2 else "")


## The object holding the last part of a dotted path from main, and that part's name.
func _owner_of(path: String) -> Array:
	var parts := path.split(".")
	var obj: Object = main
	for k in parts.size() - 1:
		obj = obj.get(parts[k])
	return [obj, parts[-1]]


func _frame_ms(n := 40) -> float:
	await _wait(8)
	var t := Time.get_ticks_usec()
	await _wait(n)
	return (Time.get_ticks_usec() - t) / 1000.0 / n


func _probe(under: String) -> void:
	var vp := get_viewport()
	print("PENPROBE hdr=%s msaa=%d aa=%d size=%s" % [vp.use_hdr_2d, vp.msaa_2d, vp.screen_space_aa, vp.get_visible_rect().size])
	var host: Node = main.get_node_or_null(under) if under != "" else main
	if host == null:
		_say("probe none %s" % under)
		return
	var sync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)  # the real cost, under 16.6 ms too
	print("PENPROBE all %.1f" % await _frame_ms())
	for n in host.get_children():
		var shown := ""
		if n is CanvasItem and n.visible:
			shown = "visible"
		elif n is CanvasLayer and n.visible:
			shown = "visible"
		elif n is SubViewport and n.render_target_update_mode != SubViewport.UPDATE_DISABLED:
			shown = "render_target_update_mode"
		if shown == "":
			continue
		var was = n.get(shown)
		n.set(shown, false if shown == "visible" else SubViewport.UPDATE_DISABLED)
		var ms := await _frame_ms()
		n.set(shown, was)
		var what := ""
		if n is Sprite2D and n.texture:
			what = " tex=%s mat=%s" % [n.texture.get_size(), n.material.shader.code.length() if n.material is ShaderMaterial else 0]
		print("PENPROBE %.1f without %s (%s, %d below%s)" % [ms, n.get_path(), n.get_class(), n.get_child_count(), what])
	DisplayServer.window_set_vsync_mode(sync)
	_say("probed %s" % under)


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		print("PENPAD %s" % e.as_text())  # which pad presses reach the app at all

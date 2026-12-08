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
		"has":  # is this button on screen now?
			_say("has %s %s" % [id, _button(c[2]) != null])

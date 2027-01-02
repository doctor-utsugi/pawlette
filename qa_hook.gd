class_name QaHook
extends Node

## Debug builds only: the QA runner drives the app over adb, one command at a time from
## user://qa_cmd.txt (prep, run, end, who, has), answering in user://qa_out.txt.

const CMD := "user://qa_cmd.txt"
const OUT := "user://qa_out.txt"  # the last answer, also printed (this tablet's log rolls over in seconds)

var main: Node
var _busy := false


func _ready() -> void:
	main.plugin_finished.connect(func(input: Image, result: Image) -> void:  # for the runner to look at the pixels
		if input:
			input.save_png("user://qa_plugin_in.png")
		result.save_png("user://qa_plugin_out.png"))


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
			var path: String = main.DRAWINGS + "/QA " + c[2] + ".paw"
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
		"callv":  # a method by its path from main with arguments, a JSON array
			var on := _owner_of(c[2])
			var back: Variant = on[0].callv(on[1], JSON.parse_string(c[3]) if c.size() > 3 else [])
			await _wait(45)
			_say("called %s %s -> %s" % [id, c[2], var_to_str(back) if not back is Object else str(back)])
		"calld":  # the same for a method that awaits: started, its end not waited for
			var on := _owner_of(c[2])
			Callable(on[0], on[1]).bindv(JSON.parse_string(c[3]) if c.size() > 3 else []).call_deferred()
			await _wait(10)
			_say("started %s %s" % [id, c[2]])
		"ls":  # ls|id|filter: the buttons, fields and named controls on screen, their width and where to tap them, in screen px
			_say("ls %s\n%s" % [id, "\n".join(_on_screen(c[2] if c.size() > 2 else ""))])
		"has":  # is this button on screen now?
			_say("has %s %s" % [id, _button(c[2]) != null])
		"probe":  # frame cost of each part on screen: hide it a moment and time the frames
			await _probe(c[2] if c.size() > 2 else "")
		"shot":  # shot|id|file name: the screen as it is now, into user://
			await _wait(4)
			get_viewport().get_texture().get_image().save_png("user://" + c[2])
			_say("shot %s" % id)
		"layer":  # layer|id|file name: the current layer's pixels as the page holds them, into user://
			await _wait(4)
			main._layer_image(main.current).save_png("user://" + c[2])
			_say("layer %s" % id)
		"bakedabs":  # bakedabs|id|N: dabs a translucent stroke's bake draws a frame
			Layer.bake_dabs = int(c[2])
			_say("bakedabs %s %d" % [id, Layer.bake_dabs])
		"repaint":  # the current layer laid again from its strokes, waited for
			main.current.repaint()
			for i in 600:
				await _wait(1)
				if main.current.settled():
					break
			await _wait(6)
			_say("repainted %s" % id)
		"bench":  # bench|id|brush or tool:NAME|pigment 0/1|strokes: paints them and times every frame
			await _bench(id, c[2], c.size() > 3 and c[3] == "1", int(c[4]) if c.size() > 4 else 6, c[5] if c.size() > 5 else "")


func _on_screen(filter: String) -> PackedStringArray:
	var out := PackedStringArray()
	var to_screen := get_viewport().get_final_transform()
	var seen := get_viewport().get_visible_rect()
	for n in main.get_tree().root.find_children("*", "Control", true, false):
		if not (n is BaseButton or n is LineEdit or n is Range or n.has_meta("ui_name")) or not n.is_visible_in_tree():
			continue
		var at: Vector2 = n.get_global_transform_with_canvas() * (n.size / 2.0)
		if not seen.has_point(at) or _clipped(n, at):
			continue
		var label := "%s|%s|%s|%s" % [n.get_meta("ui_name", ""), n.get("text") if n.get("text") != null else "", n.tooltip_text.left(40), n.get_class()]
		if filter != "" and filter.to_lower() not in label.to_lower():
			continue
		var p: Vector2 = to_screen * at
		out.append("%s|%d|%d,%d" % [label.replace("\n", " "), n.size.x * to_screen.get_scale().x, p.x, p.y])
	return out


## True when a clipping parent (a scrolled list) hides the control's centre: a tap there lands on something else.
func _clipped(n: Control, at: Vector2) -> bool:
	var up := n.get_parent()
	while up is Control:
		if (up as Control).clip_contents and not (up.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, up.size)).has_point(at):
			return true
		up = up.get_parent()
	return false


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


## Strokes fed through the pen's own path at 240 samples a second, each a fast curve over the
## page in its own colour with pressure rising and falling, crossing the ones before. Every
## frame is timed with vsync off, as are its process step and its render, and each stroke's
## settle time: from the pen's lift until its layer has nothing left to paint.
func _bench(id: String, what: String, pigment: bool, strokes: int, shot := "") -> void:
	await _close_dialogs()
	if what.begins_with("tool:"):
		main._set_tool(main.Tool[what.substr(5)])
	else:
		var found: Brush = null
		for b: Brush in main.brushes:
			if b.title == what:
				found = b
		if found == null:
			_say("bench %s no brush %s" % [id, what])
			return
		main._set_tool(main.Tool.PEN)
		main._pick_brush(found)
	main.pen_paint.pigment = pigment
	if main.current.kind != "raster":
		main._run_action("add_raster_layer")
		await _wait(10)
	var vp := get_viewport()
	var views: Array[RID] = [vp.get_viewport_rid(), main.wet.get_viewport_rid(), main.current.ink.get_viewport_rid()]
	for v in views:
		RenderingServer.viewport_set_measure_render_time(v, true)
	var sync := DisplayServer.window_get_vsync_mode()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var colors := [Color(0.85, 0.2, 0.15), Color(0.15, 0.3, 0.8), Color(0.95, 0.8, 0.1), Color(0.1, 0.6, 0.3), Color(0.5, 0.2, 0.6), Color(0.95, 0.95, 0.9)]
	var page: Vector2 = main.view.page_size
	var xf: Transform2D = main.view.transform
	var frames := PackedFloat32Array()
	var rcpu := 0.0
	var painted := 0
	var rgpu := 0.0
	var settles := PackedFloat32Array()
	var samples := 0
	await _wait(10)
	for k in strokes:
		main._pick_color(colors[k % colors.size()], false)
		var t0 := Time.get_ticks_msec()
		var secs := 1.4
		var n := int(secs * 240.0)
		var sent := 0
		var last := Time.get_ticks_usec()
		while sent <= n:
			var now := Time.get_ticks_msec() - t0
			while sent <= n and sent * 1000.0 / 240.0 <= now:
				var u := float(sent) / n
				var a := u * TAU * 1.5 + k * 0.9
				var p := Vector2(0.5 + 0.32 * sin(a * 1.3 + k), 0.5 + 0.3 * sin(a * 2.1)) * page
				var s := PenSample.new()
				s.kind = PenSample.DOWN if sent == 0 else (PenSample.UP if sent == n else PenSample.MOVE)
				s.time_ms = t0 + sent * 1000.0 / 240.0
				s.position = xf * p
				s.pressure = 0.25 + 0.65 * pow(sin(u * PI), 0.6) * (0.8 + 0.2 * sin(u * 37.0))
				main.pen.feed(s)
				sent += 1
				samples += 1
			await get_tree().process_frame
			if shot != "" and k == 2 and sent > n / 2:
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png("user://" + shot)  # the screen mid-stroke
				shot = ""
			var t := Time.get_ticks_usec()
			frames.append((t - last) / 1000.0)
			last = t
			painted += 1
			for v in views:
				rcpu += RenderingServer.viewport_get_measured_render_time_cpu(v)
				rgpu += RenderingServer.viewport_get_measured_render_time_gpu(v)
		var lifted := Time.get_ticks_usec()
		while Time.get_ticks_usec() - lifted < 5_000_000 and (main.active != null or main.smearing or main.wet_sprite.visible or not main.current.settled()):
			await get_tree().process_frame
			var t := Time.get_ticks_usec()
			frames.append((t - last) / 1000.0)
			last = t
		settles.append((Time.get_ticks_usec() - lifted) / 1000.0)
		await _wait(6)
		last = Time.get_ticks_usec()
	DisplayServer.window_set_vsync_mode(sync)
	var sorted := frames.duplicate()
	sorted.sort()
	var sum := 0.0
	for f in frames:
		sum += f
	var at := func(q: float) -> float: return sorted[mini(sorted.size() - 1, int(q * sorted.size()))]
	_say("bench %s what=%s pigment=%s frames=%d mean=%.2f p50=%.2f p95=%.2f p99=%.2f worst=%.1f over20=%d over33=%d rcpu=%.2f rgpu=%.2f settle=%s samples=%d" % [
		id, what.replace(" ", "_"), pigment, frames.size(), sum / frames.size(), at.call(0.5), at.call(0.95), at.call(0.99), sorted[-1],
		Array(frames).filter(func(f: float) -> bool: return f > 20.0).size(),
		Array(frames).filter(func(f: float) -> bool: return f > 33.3).size(),
		rcpu / painted, rgpu / painted, ",".join(Array(settles).map(func(f: float) -> String: return "%d" % f)), samples])


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		print("PENPAD %s" % e.as_text())  # which pad presses reach the app at all

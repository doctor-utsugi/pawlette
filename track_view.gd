class_name TrackView
extends Control

## CSP's timeline tracks, under the frame strip: a row per animated layer (an animation folder
## counts as one, on its lead layer's timing), per keyed layer, and the camera. Each cell sits under
## its frame's button: a drawing of its own shows its cel name, a held frame carries a bar on,
## a frame showing an earlier cel names it after an arrow, and a key is a diamond. A tap picks that
## layer at that frame.

signal tapped(layer: Layer, frame: int)  # null layer: the camera row

const NAME_W := 110.0
const ROW_H := 30.0

var main: Node
var frame_row: Control  # the frame buttons, a name cell first
var tracks: Array = []  # [layer (null for the camera), title, lead with cels or null]
var ui_scale := 1.0


func refresh() -> void:
	tracks.clear()
	var seen := {}
	for i in range(main.layers.size() - 1, -1, -1):  # top first, as the layer list reads
		var l: Layer = main.layers[i]
		var folder: Layer = main._anim_folder_of(l)
		if folder:
			if seen.has(folder):
				continue
			seen[folder] = true
			var group: Array = main._timing_group(folder)
			if not group.is_empty():
				tracks.append([folder, folder.title, group[0]])
			continue
		if not l.cels.is_empty():
			tracks.append([l, l.title, l])
		elif not l.keys.is_empty():
			tracks.append([l, l.title, null])
	if not main.camera_keys.is_empty():
		tracks.append([null, "Camera", null])
	custom_minimum_size.y = tracks.size() * ROW_H * ui_scale
	visible = not tracks.is_empty()
	queue_redraw.call_deferred()


func _cell(f: int) -> Rect2:
	if frame_row == null or f + 1 >= frame_row.get_child_count():
		return Rect2()
	var b: Control = frame_row.get_child(f + 1)
	return Rect2(b.position.x, 0, b.size.x, ROW_H * ui_scale)


func _draw() -> void:
	var font := get_theme_default_font()
	var fs := roundi(11 * ui_scale)
	var h := ROW_H * ui_scale
	for r in tracks.size():
		var t: Array = tracks[r]
		var layer: Layer = t[0]
		var lead: Layer = t[2]
		var y := r * h
		var mine: bool = layer != null and (layer == main.current or (lead != null and lead == main.current) or main._anim_folder_of(main.current) == layer)
		draw_rect(Rect2(0, y, size.x, h), UiTheme.ACCENT_SOFT if mine else (UiTheme.INSET if r % 2 == 0 else UiTheme.DOCK))
		draw_string(font, Vector2(4 * ui_scale, y + h * 0.68), String(t[1]), HORIZONTAL_ALIGNMENT_LEFT, NAME_W * ui_scale - 8 * ui_scale, fs, UiTheme.TEXT)
		for f in main.anim_frames:
			var c := _cell(f)
			if c.size.x <= 0.0:
				continue
			c.position.y = y
			c = c.grow(-2 * ui_scale)
			if f == main.anim_frame:
				draw_rect(Rect2(c.position.x - 2 * ui_scale, y, c.size.x + 4 * ui_scale, h), Color(UiTheme.ACCENT, 0.12))
			if lead and f < lead.cels.size():
				var v: Variant = lead.cels[f]
				if v is Array:
					draw_rect(c, Color(UiTheme.ACCENT, 0.85 if mine else 0.55))
					draw_string(font, Vector2(c.position.x + 3 * ui_scale, c.position.y + c.size.y * 0.72), _name(lead, f), HORIZONTAL_ALIGNMENT_LEFT, c.size.x - 4 * ui_scale, fs, Color.WHITE)
				elif v is int:
					draw_rect(c, Color(UiTheme.ACCENT, 0.7), false, 1.5 * ui_scale)
					draw_string(font, Vector2(c.position.x + 3 * ui_scale, c.position.y + c.size.y * 0.72), "→" + _name(lead, int(v)), HORIZONTAL_ALIGNMENT_LEFT, c.size.x - 4 * ui_scale, fs, UiTheme.TEXT)
				else:  # held: the cel before carries on
					draw_line(Vector2(c.position.x - 2 * ui_scale, c.get_center().y), Vector2(c.end.x + 2 * ui_scale, c.get_center().y), Color(UiTheme.ACCENT, 0.6), 3 * ui_scale)
			var mark: Dictionary = main.track_marks.get(layer.uid if layer else -1, {}).get(f, {})
			if mark.get("mark", "") != "":
				draw_string(font, Vector2(c.end.x - 12 * ui_scale, c.position.y + 10 * ui_scale), "○" if mark["mark"] == "o" else "●", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiTheme.TEXT)
			var keyed: bool = (layer == null and main.camera_keys.has(f)) or (layer != null and layer.keys.has(f))
			if keyed:
				var k := Vector2(c.end.x - 6 * ui_scale, c.get_center().y)
				var d := 5 * ui_scale
				draw_colored_polygon(PackedVector2Array([k + Vector2(0, -d), k + Vector2(d, 0), k + Vector2(0, d), k + Vector2(-d, 0)]), Color("#e8a33d"))
		# Labels over the cells, a span reaching on past its first frame.
		var marks: Dictionary = main.track_marks.get(layer.uid if layer else -1, {})
		for f: int in marks:
			var text := String(marks[f].get("text", ""))
			var first := _cell(f)
			if text == "" or first.size.x <= 0.0:
				continue
			var last := _cell(mini(int(marks[f].get("to", f)), main.anim_frames - 1))
			var bar := Rect2(first.position.x + 2 * ui_scale, y + h - 11 * ui_scale, maxf(last.end.x - first.position.x - 4 * ui_scale, first.size.x - 4 * ui_scale), 9 * ui_scale)
			draw_rect(bar, Color("#e8a33d", 0.9))
			draw_string(font, Vector2(bar.position.x + 2 * ui_scale, bar.end.y - 1 * ui_scale), text, HORIZONTAL_ALIGNMENT_LEFT, bar.size.x - 4, roundi(8 * ui_scale), Color.WHITE)


func _name(lead: Layer, f: int) -> String:
	return String(lead.cel_names.get(f, str(f + 1)))


func _gui_input(e: InputEvent) -> void:
	var pressed: bool = (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed) or (e is InputEventScreenTouch and e.pressed)
	if not pressed:
		return
	var r := int(e.position.y / (ROW_H * ui_scale))
	if r < 0 or r >= tracks.size():
		return
	for f in main.anim_frames:
		var c := _cell(f)
		if e.position.x >= c.position.x and e.position.x < c.end.x:
			tapped.emit(tracks[r][0], f)
			accept_event()
			return

class_name PickPanel
extends Control

## A setting's choices, the current one marked: a dropdown at the pointer's control in the
## desktop layout, else a modal list. A press outside, Escape or Android back cancels.

const GROUP := "pick_panels"
const WIDTH := 340.0  # dp
const ROW := 44.0  # dp
const DROP_ROW := 30.0  # dp, a dropdown's
const DROP_MIN := 120.0  # dp

var _done: Callable
var _heading := ""
var _dropdown := false
var _anchor := Rect2()  # what a dropdown hangs from


## `current` is -1 for none; `done` gets the picked index.
## `from` is the asking control: the panel covers its scene at its scale.
## `listed` marks a setting's values (not a question): a dropdown in the desktop layout.
static func ask(from: Node, heading: String, labels: Array, current: int, done: Callable, listed := false) -> PickPanel:
	var tree := from.get_tree()
	close_all(tree)
	var panel := PickPanel.new()
	panel._done = done
	panel._heading = heading
	var host: Node = tree.current_scene
	panel._dropdown = listed and host.get("desktop") == true
	if panel._dropdown:  # read before the panel covers what was pressed
		var over: Control = from.get_viewport().gui_get_hovered_control()
		panel._anchor = over.get_global_rect() if over is BaseButton else Rect2(from.get_viewport().get_mouse_position(), Vector2.ZERO)
	host.add_child(panel)
	var scale: float = host.get("ui_scale") if host.get("ui_scale") != null else 1.0
	panel._build(labels, current, scale)
	return panel


## For a setting with a fixed set of values: `names` says each one ([] shows the
## values themselves), `now` is the one in use and `done` takes the picked value.
static func of(from: Node, heading: String, values: Array, names: Array, now: Variant, done: Callable) -> PickPanel:
	var labels: Array = names if not names.is_empty() else values.map(func(v: Variant) -> String: return str(v))
	return ask(from, heading, labels, values.find(now), func(k: int) -> void: done.call(values[k]), true)


static func is_open(tree: SceneTree) -> bool:
	return tree.get_node_count_in_group(GROUP) > 0


static func close_all(tree: SceneTree) -> void:
	for p in tree.get_nodes_in_group(GROUP):
		p.close()


func close() -> void:
	remove_from_group(GROUP)
	# The pen's own copy of the closing tap may still be on its way to the page.
	get_tree().current_scene.set("_popup_seen_ms", Time.get_ticks_msec())
	queue_free()


func _build(labels: Array, current: int, scale: float) -> void:
	name = "PickPanel"
	add_to_group(GROUP)
	get_viewport().gui_release_focus()  # no on-screen keyboard left over the list
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.0 if _dropdown else 0.35)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	panel.theme_type_variation = "Dock"
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(8 * scale))
	panel.add_child(box)
	var plain := StyleBoxEmpty.new()
	plain.set_content_margin_all(roundi(6 * scale))
	plain.content_margin_left = roundi(10 * scale)
	plain.content_margin_right = roundi(10 * scale)
	if _dropdown:
		panel.add_theme_stylebox_override("panel", get_theme_stylebox("panel", "PopupMenu"))
		panel.modulate.a = 0.0  # until it is in place
	else:
		var title := Label.new()
		title.text = _heading
		title.theme_type_variation = "Heading"
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		title.custom_minimum_size.x = WIDTH * scale
		box.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 0 if _dropdown else roundi(4 * scale))
	scroll.add_child(list)
	var marked: Button = null
	for k in labels.size():
		var b := Button.new()
		b.text = str(labels[k])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.button_pressed = k == current
		if _dropdown:
			b.add_theme_stylebox_override("normal", plain)
			b.custom_minimum_size.y = DROP_ROW * scale
		else:
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size.y = ROW * scale
		b.set_meta("ui_name", "Pick_%d" % k)
		b.pressed.connect(_picked.bind(k))
		list.add_child(b)
		if k == current:
			marked = b
	if not _dropdown:
		var cancel := Button.new()
		cancel.text = "Cancel"
		cancel.focus_mode = Control.FOCUS_NONE
		cancel.custom_minimum_size.y = ROW * scale
		cancel.set_meta("ui_name", "Pick_cancel")
		cancel.pressed.connect(close)
		box.add_child(cancel)
	await get_tree().process_frame
	var view := get_viewport_rect().size
	var tall := list.get_combined_minimum_size().y
	var rest := panel.get_combined_minimum_size().y - scroll.get_combined_minimum_size().y
	if _dropdown:
		_drop(panel, scroll, list, rest, view, scale)
	else:
		scroll.custom_minimum_size.y = minf(tall, view.y * 0.92 - rest)
		panel.reset_size()
		panel.size = panel.get_combined_minimum_size().min(view)
		panel.position = ((view - panel.size) * 0.5).round()
	if marked:
		await get_tree().process_frame
		scroll.ensure_control_visible(marked)


## Under what was pressed, or over it where there is more room; never off the window.
func _drop(panel: PanelContainer, scroll: ScrollContainer, list: Control, rest: float, view: Vector2, scale: float) -> void:
	var tall := list.get_combined_minimum_size().y
	var below := view.y - _anchor.end.y - rest
	var above := _anchor.position.y - rest
	var down := tall <= below or below >= above
	var room := maxf(below if down else above, minf(tall, DROP_ROW * scale * 6))
	scroll.custom_minimum_size.y = minf(tall, room)
	var bar := scroll.get_v_scroll_bar().get_combined_minimum_size().x if tall > room else 0.0
	scroll.custom_minimum_size.x = maxf(list.get_combined_minimum_size().x + bar, maxf(_anchor.size.x, DROP_MIN * scale) - panel.get_theme_stylebox("panel").get_minimum_size().x)
	panel.reset_size()
	panel.size = panel.get_combined_minimum_size().min(view)
	var at := Vector2(_anchor.position.x, _anchor.end.y if down else _anchor.position.y - panel.size.y)
	panel.position = at.clamp(Vector2.ZERO, view - panel.size).round()
	panel.modulate.a = 1.0


func _picked(index: int) -> void:
	var done := _done
	close()
	if done.is_valid():
		done.call(index)


func _gui_input(e: InputEvent) -> void:
	accept_event()
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		close()


func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

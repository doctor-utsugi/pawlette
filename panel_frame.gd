class_name PanelFrame
extends PanelContainer

## One panel module's frame, docked in a side column or floating over the canvas: the dock's
## card, a bar with the title (it folds the panel), the panel's menu and its grip, then the panel.
## A dock section brings its own bar; the frame only adds the menu to it.

signal grip_input(e: InputEvent, grip: Control)
signal menu_asked(button: Button)
signal folded
signal wants_changed  # what it needs to show whole: its least, or what scrolls in it

var id := ""
var content: Control
var bar: Control  # the title bar, for its height
var head: Button  # its title: a press folds the panel
var grip: Control
var menu: Button
var corner: Control  # the floating frame's resize handle, at its lower right
var ui_scale := 1.0
var on_fold := Callable()  # folds the panel its own way (the colours keep their two swatches): on_fold(open)
var _open := true
var _box: VBoxContainer
var _scroll: ScrollContainer
var _own_bar := false


func setup(module_id: String, title: String, scale: float, bar_height: float, section_bar: Control = null) -> void:
	id = module_id
	ui_scale = scale
	theme_type_variation = "Dock"
	set_notify_transform(true)  # the floating resize handle follows the frame
	set_meta("ui_name", "Panel_" + id)
	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", roundi(4 * scale))
	add_child(_box)
	menu = Button.new()
	menu.flat = true
	menu.focus_mode = Control.FOCUS_NONE
	menu.icon = UiTheme.icon("ellipsis")
	menu.expand_icon = false
	menu.tooltip_text = "Move or hide " + title
	menu.custom_minimum_size = Vector2(bar_height, bar_height) * scale
	menu.set_meta("ui_name", "Panel_menu_" + id)
	menu.pressed.connect(func() -> void: menu_asked.emit(menu))
	if section_bar:
		bar = section_bar
		return
	_own_bar = true
	var strip := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.bar_color()
	strip.add_theme_stylebox_override("panel", skin)
	_box.add_child(strip)
	bar = strip
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	strip.add_child(row)
	head = Button.new()
	head.text = title
	UiTheme.dock_head(head)
	head.icon = UiTheme.icon("chevron-down")
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.custom_minimum_size.y = bar_height * scale
	head.set_meta("ui_name", "Panel_head_" + id)
	var pad := StyleBoxEmpty.new()
	pad.content_margin_left = 6.0 * scale
	pad.content_margin_right = 6.0 * scale
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		head.add_theme_stylebox_override(state, pad)
	head.pressed.connect(func() -> void: set_open(not is_open()))
	row.add_child(head)
	row.add_child(menu)
	grip = _make_grip(bar_height, title)
	row.add_child(grip)


## The section's own grip and row get the menu, and the grip moves the panel.
func adopt_section_bar(row: Container, section_grip: Control) -> void:
	grip = section_grip
	if menu.get_parent() == null:
		row.add_child(menu)
		row.move_child(menu, section_grip.get_index())


## Puts `node` in the frame as its panel (taken from wherever it is). `scrolls`: in a scroll of
## the frame's own, so a short frame still shows its bar; a section's bar stays above it.
func hold(node: Control, scrolls := false) -> void:
	if content == node:
		return
	content = node
	var into: Control = _box
	if scrolls:
		_scroll = ScrollContainer.new()
		_scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
		_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_scroll.set_meta("scroll_list", true)
		_box.add_child(_scroll)
		into = _scroll
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if not node.minimum_size_changed.is_connected(wants_changed.emit):
			node.minimum_size_changed.connect(wants_changed.emit)
		if not _own_bar:
			bar.reparent(_box, false)
			_box.move_child(bar, 0)
	if node.get_parent():
		node.reparent(into, false)
	else:
		into.add_child(node)
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.visible = true if _own_bar else node.visible


## Gives the panel back (to the caller, which puts it where it belongs), its bar with it.
func release() -> Control:
	var node := content
	content = null
	if node and node.minimum_size_changed.is_connected(wants_changed.emit):
		node.minimum_size_changed.disconnect(wants_changed.emit)
	if node and node.get_parent():
		node.get_parent().remove_child(node)
	if node and not _own_bar and bar.get_parent() == _box:
		bar.reparent(node, false)
		node.move_child(bar, 0)
	if _scroll:
		_scroll.queue_free()
		_scroll = null
	return node


func scrolls() -> bool:
	return _scroll != null


## The height that shows the whole panel: more than the frame's least when it scrolls.
func want_height() -> float:
	var least := get_combined_minimum_size().y
	if _scroll == null or content == null or not content.visible:
		return least
	return least - _scroll.get_combined_minimum_size().y + content.get_combined_minimum_size().y


func is_open() -> bool:
	if on_fold.is_valid():
		return content != null and _open
	return content != null and (content.visible if _own_bar else true)


func set_open(open: bool) -> void:
	if not _own_bar or content == null or is_open() == open:
		return
	if on_fold.is_valid():
		_open = open
		on_fold.call(open)
	else:
		content.visible = open
	head.icon = UiTheme.icon("chevron-down" if open else "chevron-right")
	folded.emit()


## The height of the bar alone (what a folded frame takes).
func bar_height() -> float:
	return bar.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y if bar else 0.0


func _make_grip(bar_height: float, title: String) -> Control:
	var g := Control.new()
	g.custom_minimum_size = Vector2(bar_height + 4.0, bar_height) * ui_scale
	g.mouse_default_cursor_shape = Control.CURSOR_DRAG
	g.tooltip_text = "Drag to move " + title
	g.set_meta("ui_name", "Panel_grip_" + id)
	g.set_meta("no_drag_scroll", true)
	g.draw.connect(func() -> void:
		var middle := g.size * 0.5
		for x: float in [-3.0, 3.0]:
			for y: float in [-5.0, 0.0, 5.0]:
				g.draw_circle(middle + Vector2(x, y) * ui_scale, 1.5 * ui_scale, UiTheme.DIM, true, -1.0, true))
	g.gui_input.connect(func(e: InputEvent) -> void: grip_input.emit(e, g))
	return g


## The resize handle of a floating frame: shown, kept at its lower right corner.
func show_corner(on: bool, on_drag: Callable) -> void:
	if corner == null and on:
		corner = Control.new()
		corner.mouse_default_cursor_shape = Control.CURSOR_FDIAGSIZE
		corner.custom_minimum_size = Vector2(22, 22) * ui_scale
		corner.size = corner.custom_minimum_size
		corner.set_meta("ui_name", "Panel_resize_" + id)
		corner.set_meta("no_drag_scroll", true)
		corner.draw.connect(func() -> void:
			var s := corner.size
			for k in 3:
				var d := (6.0 + k * 5.0) * ui_scale
				corner.draw_line(Vector2(s.x - d, s.y - 3 * ui_scale), Vector2(s.x - 3 * ui_scale, s.y - d), UiTheme.DIM, maxf(1.0, ui_scale), true))
		corner.gui_input.connect(on_drag)
	if corner:
		corner.visible = on
		place_corner()


## Beside the frame, not in it (the frame would lay it out), and so under what opens over them.
func place_corner() -> void:
	if corner == null or not corner.visible or get_parent() == null:
		return
	if corner.get_parent() != get_parent():
		if corner.get_parent():
			corner.get_parent().remove_child(corner)
		get_parent().add_child(corner)
	get_parent().move_child(corner, get_index() + 1)
	corner.position = position + size - corner.size


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and is_instance_valid(corner):
		corner.queue_free()
	if what == NOTIFICATION_RESIZED or what == NOTIFICATION_TRANSFORM_CHANGED:
		place_corner.call_deferred()

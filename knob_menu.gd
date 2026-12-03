class_name KnobMenu
extends RefCounted

## The context menu of a slider or a curve (any knob): a right click or a
## long press opens it at the pointer, its first entry setting the knob
## back to its default. One popup per knob, made on first use.


## `items`: [label, Callable] each, or [] for a separator.
static func open(knob: Control, items: Array) -> void:
	var menu: PopupMenu = knob.get_meta("knob_menu") if knob.has_meta("knob_menu") else null
	if menu == null:
		menu = PopupMenu.new()
		knob.add_child(menu)
		knob.set_meta("knob_menu", menu)
		menu.id_pressed.connect(func(id: int) -> void:
			var calls: Array = menu.get_meta("calls")
			if id >= 0 and id < calls.size():
				(calls[id] as Callable).call())
	menu.clear()
	var calls := []
	for item: Array in items:
		if item.is_empty():
			menu.add_separator()
			continue
		menu.add_item(item[0], calls.size())
		calls.append(item[1])
	menu.set_meta("calls", calls)
	menu.reset_size()
	var at := knob.get_global_mouse_position()
	var room := knob.get_viewport_rect().size - Vector2(menu.size)
	menu.position = Vector2i(at.clamp(Vector2.ZERO, room.max(Vector2.ZERO)))
	menu.popup()

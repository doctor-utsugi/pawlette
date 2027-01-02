class_name CompactShell
extends Control

## The compact interface, laid out as Clip Studio Paint's Simple Mode on a
## tablet: a pill of tools down the left over the page, with the main, sub
## and transparent colours at its foot; undo and redo, the tool's name, the
## gallery and the menu at the top right; size and opacity sliders along the bottom; a
## column of layer thumbnails at the right with a drawer that opens it out;
## the mode switch in the bottom left corner.
##
## Tapping the tool in use again opens its drawer (brushes, options: the
## studio rail, placed beside the pill); tapping the colour in use opens the
## colour station. The tools in the pill are the user's (Settings > Compact
## toolbar), from main.gd's TOOLBAR_ITEMS.

var main: Node  # the canvas (main.gd)
var ui_scale := 1.0
var tool_pill: PanelContainer
var tool_box: VBoxContainer
var color_box: VBoxContainer
var top_left: HBoxContainer
var history_pill: PanelContainer  # undo and redo: in the main buttons' bar, or a pill of their own at the bottom left
var opts_pill: PanelContainer  # beside undo and redo: the basic controls of the tool in use and of what is picked
var _opts_row: HBoxContainer
var _opts_any := false  # the tool in use has buttons of its own to show
var _opts_key := ""  # what the bar shows now; rebuilt when it changes
var _lit_was := ""
var _last_tool_slot := ""  # the tool bar's entry tapped last: the one a sub tool assigned to the bar takes the place of
var top_right: HBoxContainer
var hint: Label  # its text set by main._hint; say() shows it
var hint_box: PanelContainer  # the hint as a toast over everything, top right, gone in 3 s
var _hint_fade: Tween
var bottom: BoxContainer  # the size and opacity sliders: a row, or turned upright beside the tools
var tools_inner_x := 0.0  # the page side of the tools and what stands beside them: the tool drawer opens from here
var layer_col: PanelContainer
var thumbs: VBoxContainer
var drawer_handle: Button
var _handle_arrow: TextureRect  # on the handle's tab: towards the page to open, back once open
var _handle_tab: Panel
var _handle_left := false  # the tab styled for a column at the left
var layer_top: HBoxContainer  # the add buttons over the layers; the folder and menu ones only while open
var layer_strip: VBoxContainer  # the open drawer's right edge: the current layer's commands
var _open_only := []  # what shows only while the drawer is open
var _strip_buttons := {}  # action -> Button, in the strip
var _closed_w := 0.0  # the column's width shut: the page's area stays as it is when the drawer opens over it
# The layer drawer on its way: its right edge stays put and its left one moves out, so the
# thumbnails travel with it and the names, then the commands, come into sight bit by bit.
const DRAWER_TIME := 0.22  # s from shut to open
const TAP_SLACK := 26.0  # dp a press may slide, on the handle or the column, and still be a tap
const SNAP_AT := 0.65  # pulled this far out, the drawer opens the rest of the way by itself
const KEEP_OPEN := 0.3  # let go: a drawer pulled out this far opens; pushed in this far, it shuts
var _drawer_clip: Control  # shows as much of _drawer_inner as the column is out
var _drawer_inner: HBoxContainer
var _closed_inner := 0.0  # what the shut column holds, across
var _full_w := 0.0  # the whole column, open
var _drawer := 0.0  # how far out: 0 shut, 1 open
var _drawer_to := false  # where it is going, or is
var _drawer_full := false  # the column built with the open drawer's names and commands
var _drawer_tween: Tween
var _window := Vector2.ZERO  # as of the last layout
var _held_handle := false
var _pulling := false  # the held handle has moved: no tap
var _pull_from := 0.0  # screen x where it was taken
var _pull_start := 0.0  # _drawer then
var _snapped := false
var _column_press := Vector2.INF  # where a press on the column began, while it may still become a pull
var _pulling_column := false
var mode_button: Button
var color_pop: PanelContainer
var station: ColorStation
var _tool_buttons := {}  # action -> Button
var _slot_buttons := {}  # "main" / "sub" / "clear" -> Button
var _round_buttons := {}  # action -> Button: the top left's, lit while what they switch is on


func build(canvas: Node, scale: float) -> void:
	main = canvas
	ui_scale = scale
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # the page under it takes the pen
	set_anchors_preset(Control.PRESET_FULL_RECT)

	tool_pill = _pill()
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", roundi(4 * scale))
	tool_pill.add_child(col)
	tool_box = VBoxContainer.new()
	tool_box.add_theme_constant_override("separation", roundi(4 * scale))
	col.add_child(tool_box)
	var rule := HSeparator.new()
	col.add_child(rule)
	color_box = VBoxContainer.new()
	color_box.add_theme_constant_override("separation", roundi(6 * scale))
	col.add_child(color_box)
	for slot in ["main", "sub", "clear"]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(36, 36) * scale
		b.tooltip_text = {"main": "Main colour", "sub": "Sub colour", "clear": "Transparent colour"}[slot]
		b.set_meta("ui_name", "Slot_" + slot)
		b.pressed.connect(_on_slot.bind(slot))
		if slot != "clear":
			b.gui_input.connect(_shade_drag.bind(slot, b))
		b.mouse_entered.connect(func() -> void: main._hint_name(b.tooltip_text))
		color_box.add_child(b)
		_slot_buttons[slot] = b

	top_left = HBoxContainer.new()
	add_child(top_left)
	refresh_buttons()
	main.view.changed.connect(refresh_lit)  # fitted, flipped: the page moved by hand changes them too

	top_right = HBoxContainer.new()
	top_right.alignment = BoxContainer.ALIGNMENT_END
	add_child(top_right)
	hint_box = PanelContainer.new()
	var card := StyleBoxFlat.new()
	card.bg_color = UiTheme.PANEL
	card.set_corner_radius_all(roundi(10 * scale))
	card.content_margin_left = 14 * scale
	card.content_margin_right = 14 * scale
	card.content_margin_top = 7 * scale
	card.content_margin_bottom = 7 * scale
	card.shadow_color = Color(0, 0, 0, 0.18)
	card.shadow_size = roundi(6 * scale)
	hint_box.add_theme_stylebox_override("panel", card)
	hint_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.z_index = 50  # over the bars and their options (_process lowers it under a window)
	hint_box.visible = false
	hint = Label.new()
	hint.theme_type_variation = "Caption"
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint_box.add_child(hint)
	var board := _round("Moodboard", "layout-template", "C_moodboard", func() -> void: pass)
	main._moodboard_button(board)
	top_right.add_child(board)
	top_right.add_child(_round("Menu", "ellipsis", "C_menu", main._toggle_menu))

	bottom = BoxContainer.new()
	bottom.add_theme_constant_override("separation", roundi(24 * scale))
	add_child(bottom)
	add_child(hint_box)  # the size and opacity sliders move in here (main.gd)

	# The layers: a column of thumbnails that is its own drawer, as CSP's: opened, the same
	# panel widens to show each layer's name, a row of add buttons on top and the layer's
	# commands down its right edge.
	layer_col = _pill()
	# The column's content is laid at full size inside a window that sets how much shows,
	# so the column grows leftwards and reveals it.
	_drawer_clip = Control.new()
	_drawer_clip.clip_contents = true
	_drawer_clip.mouse_filter = Control.MOUSE_FILTER_PASS
	layer_col.add_child(_drawer_clip)
	var lrow := HBoxContainer.new()
	lrow.add_theme_constant_override("separation", roundi(6 * scale))
	_drawer_clip.add_child(lrow)
	_drawer_inner = lrow
	lrow.minimum_size_changed.connect(func() -> void: _place_drawer.call_deferred())
	var lc := VBoxContainer.new()
	lc.add_theme_constant_override("separation", roundi(6 * scale))
	lc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lrow.add_child(lc)
	layer_top = HBoxContainer.new()
	layer_top.add_theme_constant_override("separation", roundi(6 * scale))
	lc.add_child(layer_top)
	var add := _flat("New layer", "plus", "C_add_layer", Callable())
	add.pressed.connect(_add_layer_menu.bind(add))
	add.custom_minimum_size = Vector2(56, 48) * scale
	layer_top.add_child(add)
	for spec in [["New folder", "folder-plus", "C_new_folder", "new_folder"], ["Layer menu", "ellipsis", "C_layer_more", ""]]:
		var b := _flat(spec[0], spec[1], spec[2], main._run_action.bind(spec[3]) if spec[3] != "" else _layer_more)
		b.custom_minimum_size = Vector2(56, 48) * scale
		layer_top.add_child(b)
		_open_only.append(b)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lc.add_child(scroll)
	thumbs = VBoxContainer.new()
	thumbs.add_theme_constant_override("separation", roundi(6 * scale))
	thumbs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(thumbs)
	layer_strip = VBoxContainer.new()
	layer_strip.add_theme_constant_override("separation", roundi(4 * scale))
	lrow.add_child(layer_strip)
	# Merging and deleting stand at the foot, apart: the open drawer's strip lies where the
	# shut column's thumbnails were, and a tap meant for one of those must not cost a layer.
	for spec in [["Duplicate layer", "copy-plus", "C_layer_duplicate", "duplicate_layer"],
			["Clip to layer below", "paperclip", "C_layer_clip", "clip_layer"], ["Lock layer", "lock", "C_layer_lock", "lock_layer"],
			["Layer menu", "ellipsis", "C_layer_menu", ""], [], ["Merge down", "merge-down", "C_layer_merge", "merge_down"],
			["Delete layer", "trash-2", "C_layer_delete", "delete_layer"]]:
		if spec.is_empty():
			var apart := Control.new()
			apart.size_flags_vertical = Control.SIZE_EXPAND_FILL
			apart.mouse_filter = Control.MOUSE_FILTER_PASS
			layer_strip.add_child(apart)
			continue
		var b := _flat(spec[0], spec[1], spec[2], _strip_action.bind(spec[3]))
		layer_strip.add_child(b)
		_strip_buttons[spec[3]] = b
	# The drawer's handle: a small tab on the column's inner edge, the one way to the
	# layers' details and options: tap it, or pull it left to open and push it right
	# to close; it travels with the drawer's edge. Its arrow says which way it goes.
	drawer_handle = Button.new()
	drawer_handle.focus_mode = Control.FOCUS_NONE
	drawer_handle.tooltip_text = "Pull out the layers"
	drawer_handle.set_meta("ui_name", "C_layers_handle")
	drawer_handle.gui_input.connect(_on_handle_input)
	# Slim to look at, but a finger's size to tap: the tab is the right edge of it.
	var clear := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus"]:
		drawer_handle.add_theme_stylebox_override(state, clear)
	var tab := Panel.new()
	tab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var look := StyleBoxFlat.new()
	look.bg_color = Color(UiTheme.PANEL, 1.0)
	look.corner_radius_top_left = roundi(8 * scale)
	look.corner_radius_bottom_left = roundi(8 * scale)
	tab.add_theme_stylebox_override("panel", look)
	tab.anchor_left = 1.0
	tab.anchor_right = 1.0
	tab.anchor_top = 0.5
	tab.anchor_bottom = 0.5
	tab.offset_left = -14.0 * scale
	tab.offset_top = -32.0 * scale  # 64 tall, the touch a little taller round it
	tab.offset_bottom = 32.0 * scale
	drawer_handle.add_child(tab)
	_handle_tab = tab
	_handle_arrow = TextureRect.new()
	_handle_arrow.texture = UiTheme.icon("chevron-left")
	_handle_arrow.modulate = UiTheme.DIM
	_handle_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_handle_arrow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_handle_arrow.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_handle_arrow.set_anchors_preset(Control.PRESET_FULL_RECT)
	_handle_arrow.offset_left = 1.0 * scale
	_handle_arrow.offset_right = -1.0 * scale
	tab.add_child(_handle_arrow)
	add_child(drawer_handle)

	mode_button = _round("Studio interface", "monitor", "C_mode", main._toggle_ui_mode)
	mode_button.gui_input.connect(main._on_mode_button_input.bind(mode_button))
	mode_button.tooltip_text = "Studio interface (right click: phone / desktop mode)"
	add_child(mode_button)

	color_pop = _pill()
	color_pop.visible = false
	station = main._make_color_station()
	station.custom_minimum_size.x = 300 * scale
	color_pop.add_child(station)
	main._add_swatch_grid(station)
	# The swatches take their size once laid out: the popover, placed by its height, goes again.
	station.minimum_size_changed.connect(func() -> void:
		if color_pop.visible:
			main._layout.call_deferred())
	refresh_tools()


## The pill's tools, as the user arranged them.
func refresh_tools() -> void:
	for c in tool_box.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	_tool_buttons.clear()
	var icons := {}
	for item in main.TOOLBAR_ITEMS:
		icons[item[0]] = item[1]
	for action: String in main.settings.get_value("interface", "compact_tools"):
		var b: Button
		if action.begins_with("sub:"):
			var sub: Brush = main._find_subtool(action.trim_prefix("sub:"))
			if sub == null:
				continue
			b = _flat(sub.title, _sub_icon(sub), "C_" + action.replace(" ", "_"), _on_tool.bind(action))
			b.toggle_mode = true
			_name_under(b, sub.title)
		elif icons.has(action):
			b = _flat(main.ACTIONS.get(action, action.capitalize()), icons[action], "C_" + action, _on_tool.bind(action))
			b.toggle_mode = main.TOOL_ACTIONS.has(action) or main.PEN_KINDS.has(action) or action == "eyedropper"
		else:
			continue
		tool_box.add_child(b)
		_tool_buttons[action] = b
	refresh_state()


## A sub tool on the bar shares its group's icon with the tool's own entry: its name, small
## under the icon, tells them apart.
func _name_under(b: Button, title: String) -> void:
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.custom_minimum_size.y = 54 * ui_scale
	var l := Label.new()
	l.text = title.get_slice(" ", 0).left(8)
	l.add_theme_font_size_override("font_size", UiTheme.font_px(10, ui_scale))
	l.add_theme_font_override("font", UiTheme.narrow())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -14 * ui_scale
	l.offset_bottom = -1 * ui_scale
	b.add_child(l)


## A sub tool's icon on the bar: its group's.
func _sub_icon(b: Brush) -> String:
	if b in main.erasers:
		return "eraser"
	return {"Pen": "pen-tool", "Sketch": "pencil-line", "Paint": "brush", "Airbrush": "wind", "Decoration": "sparkles"}.get(b.category, "star")


## Whether a sub tool is the tool bar's already.
func on_bar(b: Brush) -> bool:
	return main.settings.get_value("interface", "compact_tools").has("sub:" + main._subtool_key(b))


func _light_tools() -> void:
	_lit_was = _lit_entry()
	for action in _tool_buttons:
		if _tool_buttons[action].toggle_mode:
			_tool_buttons[action].set_pressed_no_signal(main.eyedrop_armed if action == "eyedropper" else action == _lit_was)


## The tool bar's entry for the tool in use: its own sub tool's if on the bar, else the tool's.
func _lit_entry() -> String:
	var t: int = main.tool
	var sub: Brush = main.current_brush if t == main.Tool.PEN else main.current_eraser if t == main.Tool.ERASER else null
	if sub and _tool_buttons.has("sub:" + main._subtool_key(sub)):
		return "sub:" + main._subtool_key(sub)
	for action: String in _tool_buttons:
		if main.action_lit(action):
			return action
	return ""


## The sub tool takes the place of the bar's entry for the tool in use (or the one tapped
## last): that one shrinks away while the new one flies in from where it was held.
func assign_to_bar(sub: Brush, from: Vector2) -> void:
	var list: Array = main.settings.get_value("interface", "compact_tools").duplicate()
	var slot := _lit_entry()
	if slot == "" or not list.has(slot):
		slot = _last_tool_slot if list.has(_last_tool_slot) else ""
	var at := list.find(slot) if slot != "" else list.size()
	var entry: String = "sub:" + main._subtool_key(sub)
	var old: Button = _tool_buttons.get(slot)
	var ghost := TextureRect.new()
	ghost.texture = UiTheme.icon(_sub_icon(sub))
	ghost.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ghost.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ghost.modulate = UiTheme.ACCENT
	ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ghost.top_level = true
	ghost.z_index = 10
	add_child(ghost)
	var s := 44.0 * ui_scale * tool_pill.scale.x
	ghost.size = Vector2(s, s) * 1.4
	ghost.position = from - ghost.size * 0.5
	var to := (old.get_global_rect().position if old else tool_box.get_global_rect().end - Vector2(s, 0)) + Vector2(s, s) * 0.5
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if old:
		old.pivot_offset = old.size * 0.5
		tw.tween_property(old, "scale", Vector2.ONE * 0.2, 0.22)
		tw.tween_property(old, "modulate:a", 0.0, 0.22)
	tw.tween_property(ghost, "position", to - Vector2(s, s) * 0.5, 0.45)
	tw.tween_property(ghost, "size", Vector2(s, s), 0.45)
	await tw.finished
	ghost.queue_free()
	list.erase(entry)  # moved, not twice
	at = list.find(slot) if slot != "" and list.has(slot) else mini(at, list.size())
	if slot != "" and list.has(slot):
		list[at] = entry
	else:
		list.insert(at, entry)
	main.settings.set_value("interface", "compact_tools", list)  # refresh_tools, through the setting
	_last_tool_slot = entry
	main._hint("%s is on the bar" % sub.title)
	var nb: Button = _tool_buttons.get(entry)
	if nb:
		nb.pivot_offset = nb.size * 0.5
		nb.scale = Vector2.ONE * 1.3
		create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(nb, "scale", Vector2.ONE, 0.2)


## The round buttons at the top left: the commands the "compact_buttons"
## setting names, in its order (Settings > Interface edits it).
func _process(_delta: float) -> void:
	_refresh_opts()
	var over := 0 if is_instance_valid(main.modal) else 50  # over the bars, under a window (the gallery, say)
	if hint_box.z_index != over:
		hint_box.z_index = over
	var lit := _lit_entry()  # a brush picked in the drawer moves the light between the pen and its own entry
	if lit != _lit_was:
		_light_tools()


## The tool's own controls, then what can be done with the selection or the picked lines:
## [tip, icon, ui name, callable, lit (-1: not a switch)], "|" between groups.
func _opts() -> Array:
	var o := []
	if not main.pixel_xform.is_empty():
		return [["Apply the transform", "check", "C_xform_ok", main._apply_pixel_xform, -1],
				["Cancel the transform", "x", "C_xform_cancel", main._cancel_pixel_xform, -1]]
	var tl: int = main.tool
	if tl == main.Tool.MARQUEE:
		for k in [["Rectangle", "square-dashed", "rect"], ["Ellipse", "circle-dashed", "ellipse"], ["Lasso", "lasso", "lasso"], ["Magic wand", "wand-sparkles", "wand"]]:
			o.append([k[0], k[1], "C_marquee_" + k[2], _press.bind("Marquee_" + k[2]), int(main.marquee_kind == k[2])])
		if main.marquee_kind == "wand":
			o.append(["How far a colour may be from the one tapped and still be taken", "sliders-horizontal", "C_wand_tolerance",
					main._pick_wand_tolerance, -1, "Tolerance %d%%" % roundi(main.wand_tolerance * 100.0)])
	elif tl == main.Tool.SHAPE:
		for k in [["Line", "minus", "line"], ["Rectangle", "square", "rect"], ["Ellipse", "circle", "ellipse"], ["Polygon", "hexagon", "polygon"]]:
			o.append([k[0], k[1], "C_shape_" + k[2], _press.bind("Shape_" + k[2]), int(main.shape_kind == k[2])])
	elif tl == main.Tool.ERASER:
		if main.current.kind != "raster":
			for k in [["Erase what it touches", "eraser", "area"], ["Erase up to crossing lines", "scissors", "crossing"], ["Erase whole lines", "trash-2", "whole"]]:
				o.append([k[0], k[1], "C_erase_" + k[2], _erase_mode.bind(k[2]), int(main.eraser_mode == k[2])])
	elif tl == main.Tool.PEN:
		if main.pen_paint.inside_lines:
			o.append(["The layer whose lines the colouring brush keeps inside", "layers", "C_colour_lines", main._pick_colour_lines, -1,
					"Lines: " + main.colour_lines_name()])
		if main.current.kind == "raster":
			var keep: String = main.paint_keep()
			o.append(["Where the paint may land: anywhere, only on paint already there, or inside the area the stroke starts in",
					"lock", "C_alpha_lock", main._pick_paint_keep, int(keep != "anywhere"),
					{"anywhere": "Paint anywhere", "on_paint": "Only on paint", "area": "Inside the area"}[keep]])
	elif tl == main.Tool.FILL:
		for k in [["Bucket", "paint-bucket", "bucket"], ["Enclose and fill", "square-dashed-mouse-pointer", "enclose"],
				["Paint the gaps left unpainted", "brush", "unpainted"], ["Lasso fill", "lasso", "lasso"]]:
			o.append([k[0], k[1], "C_fill_" + k[2], _press.bind("Fill_" + k[2]), int(main.fill_mode == k[2])])
		if main.fill_mode not in main.GRADIENT_MODES:
			o.append(["The layer whose lines fills stop at", "layers", "C_fill_lines", main._pick_colour_lines, -1,
					"Lines: " + main.colour_lines_name()])
			o.append(["Gaps in the lines a fill closes (px)", "unfold-horizontal", "C_fill_gap", _press.bind("Fill_gap"), -1,
					"Gap %d" % main.fill_gap])
	var picked: bool = main.selected != null
	var marquee: bool = main.selection != null and main.selection.has()
	if (picked or marquee) and not o.is_empty():
		o.append("|")
	if picked:
		o.append(["Cut", "scissors", "C_cut", main._run_action.bind("cut"), -1])
		o.append(["Copy", "copy", "C_copy", main._run_action.bind("copy"), -1])
		o.append(["Duplicate", "copy-plus", "C_duplicate", main._run_action.bind("duplicate"), -1])
		o.append(["Delete", "trash-2", "C_delete", main._run_action.bind("delete"), -1])
		o.append(["Let go of the lines", "x", "C_unpick", main._set_selected.bind(null), -1])
	elif marquee:
		o.append(["Cut", "scissors", "C_cut", main._run_action.bind("cut"), -1])
		o.append(["Copy", "copy", "C_copy", main._run_action.bind("copy"), -1])
		if main.current.kind == "raster" and not main.current.locked:
			o.append(["Transform", "scaling", "C_transform", main._run_action.bind("transform_pixels"), -1])
		elif main.current.kind == "vector" and not main.current.locked:
			o.append(["Pick the lines inside to move them", "move", "C_take_area", main._run_action.bind("take_area"), -1])
		o.append(["Invert the selection", "contrast", "C_invert", main._run_action.bind("invert_selection"), -1])
		o.append(["Deselect", "x", "C_deselect", main._run_action.bind("deselect"), -1])
	return o


func _refresh_opts() -> void:
	if _opts_row == null:
		return
	var o := _opts()
	var key := ""
	for e in o:
		key += "|" if e is String else "%s%d%s," % [e[2], e[4], e[5] if e.size() > 5 else ""]
	if key == _opts_key:
		return
	_opts_key = key
	for c in _opts_row.get_children():
		c.get_parent().remove_child(c)  # the button pressed may be among them, still in its signal
		c.queue_free()
	for e in o:
		if e is String:
			_opts_row.add_child(VSeparator.new())
			continue
		var b := _flat(e[0], e[1], e[2], e[3])
		if e.size() > 5:  # a choice that reads as words: what it is set to
			b.text = e[5]
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if e[2] in ["C_fill_lines", "C_colour_lines"] and main.colour_lines != null and main.layers.has(main.colour_lines):
			b.icon = main._layer_menu_thumb(main.colour_lines, roundi(32 * main.ui_scale))  # the lines' layer, as it looks
			b.add_theme_constant_override("icon_max_width", roundi(48 * main.ui_scale))
		if e[4] >= 0:
			b.toggle_mode = true
			b.set_pressed_no_signal(e[4] == 1)
		_opts_row.add_child(b)
	_opts_any = not o.is_empty()
	_show_options()
	main._layout.call_deferred()  # the bar grew or shrank: what sits beside it moves


## A control of the tool's drawer pressed from the bar, so the drawer shows the same choice.
func _press(ui_name: String) -> void:
	for b: Node in main.rail.find_children("*", "BaseButton", true, false):
		if b.get_meta("ui_name", "") == ui_name:
			if b.toggle_mode:
				b.button_pressed = true
			b.pressed.emit()
			_opts_key = "-"
			return


## The vector eraser's way of erasing, a setting of the eraser in hand as in CSP;
## with a plain one in hand, of the "Vector eraser".
func _erase_mode(mode: String) -> void:
	if main.current_eraser == null or main.current_eraser.vector_erase == "":
		for e: Brush in main.erasers:
			if e.title == "Vector eraser":
				main._pick_eraser(e)
	main.eraser_mode = mode
	main._keep_eraser_edits()
	_opts_key = "-"


func refresh_buttons() -> void:
	for apart in [opts_pill, history_pill]:  # pills of their own: built again with the rest
		if apart and apart.get_parent() == self:
			remove_child(apart)
			apart.queue_free()
	for c in top_left.get_children():
		c.get_parent().remove_child(c)
		c.queue_free()
	_round_buttons.clear()
	# Undo and redo first, where the hand that is not drawing finds them; paste beside
	# them (a picture copied in another app comes in as a layer of its own).
	var apart: bool = main.settings.get_value("interface", "compact_undo_apart")
	history_pill = _pill(self if apart else top_left)
	var hrow := HBoxContainer.new()
	history_pill.add_child(hrow)
	for spec in [["Undo", "undo-2", "C_undo", main._undo], ["Redo", "redo-2", "C_redo", main._redo]]:
		var step := _flat(spec[0], spec[1], spec[2], spec[3])
		hrow.add_child(step)
		main._history_on_hold(step)
	var paste := _flat("Paste", "clipboard-paste", "C_paste", main._run_action.bind("paste"))
	if apart:
		_pill(top_left).add_child(paste)
	else:
		hrow.add_child(paste)
	opts_pill = _pill(top_left)
	_opts_row = HBoxContainer.new()
	opts_pill.add_child(_opts_row)
	_opts_key = "-"  # nothing built yet: the first refresh builds, empty or not
	_refresh_opts()
	var icons := {}
	for item in main.TOOLBAR_ITEMS:
		icons[item[0]] = item[1]
	for action: String in main.settings.get_value("interface", "compact_buttons"):
		if icons.has(action):
			var b := _round(main.ACTIONS.get(action, action.capitalize()), icons[action], "C_" + action, _on_button.bind(action))
			b.toggle_mode = main._action_lit(action) >= 0
			top_left.add_child(b)
			_round_buttons[action] = b
	refresh_lit()


func _on_button(action: String) -> void:
	main._run_action(action)
	refresh_lit()


## The round buttons for things that switch on and off, lit while on.
func refresh_lit() -> void:
	for action: String in _round_buttons:
		var on: int = main._action_lit(action)
		if on >= 0:
			_round_buttons[action].set_pressed_no_signal(on == 1)


## The tool and colour in use, lit; the layer thumbnails, the current one framed.
func refresh_state() -> void:
	_light_tools()
	show_slot_colors()
	_refresh_thumbs()


## What a change of colour touches: the tool lit (the clear colour lights the eraser) and
## the colour buttons.
func refresh_colors() -> void:
	_light_tools()
	show_slot_colors()


## The colour in use on the strip's buttons and the Alpha track, and nothing else.
func show_slot_colors() -> void:
	main.opacity_slider.queue_redraw()  # its track ends in the colour in use
	for slot in _slot_buttons:
		var b: Button = _slot_buttons[slot]
		var on: bool = main.color_slot == slot
		var c: Color = {"main": main.main_color, "sub": main.sub_color, "clear": Color(0.8, 0.8, 0.85)}[slot]
		var box := StyleBoxFlat.new()
		box.bg_color = c
		box.set_corner_radius_all(roundi(18 * ui_scale))
		box.border_color = UiTheme.ACCENT if on else UiTheme.EDGE
		box.set_border_width_all(roundi((3 if on else 1) * ui_scale))
		for state in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(state, box)
		if slot == "clear":
			b.icon = UiTheme.icon("eraser")  # the transparent colour: paints by erasing
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_theme_color_override("icon_normal_color", UiTheme.DIM)


## The drawer taken to `open` from wherever it is, sliding (or at once, with Settings >
## Interface's slides off).
func _slide_drawer(open: bool) -> void:
	_drawer_to = open
	if _drawer_tween:
		_drawer_tween.kill()
		_drawer_tween = null
	if open and not _drawer_full:
		_drawer_full = true
		_refresh_thumbs()
	var to := 1.0 if open else 0.0
	if not main.settings.get_value("interface", "animations") or is_equal_approx(_drawer, to):
		_drawer = to
		_drawer_settled.call_deferred()
		return
	_drawer_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_method(_move_drawer, _drawer, to, maxf(0.08, DRAWER_TIME * absf(to - _drawer)))
	_drawer_tween.tween_callback(_drawer_settled)


func _move_drawer(out: float) -> void:
	_drawer = out
	_place_drawer()


## Arrived: a shut drawer's column goes back to thumbnails alone.
func _drawer_settled() -> void:
	_drawer_tween = null
	if _drawer_full and not _drawer_to and _drawer <= 0.0 and not _pulling:
		_drawer_full = false
		_refresh_thumbs()
		main._layout()
	main._report_buttons.call_deferred()


## Shut at once, nothing sliding: the interface changing round it.
func reset_drawer() -> void:
	if _drawer_tween:
		_drawer_tween.kill()
		_drawer_tween = null
	_drawer = 0.0
	_drawer_to = false
	_held_handle = false
	_pulling = false
	if _drawer_full:
		_drawer_full = false
		_refresh_thumbs()


func _place_drawer() -> void:
	if _drawer_inner == null or _window == Vector2.ZERO:
		return
	var m := 12.0 * ui_scale
	var out := _drawer if _drawer_full else 0.0
	_shape_rows(out)
	var full := _drawer_inner.get_combined_minimum_size()
	if not _drawer_full:
		_closed_inner = full.x
	var shown := lerpf(_closed_inner, full.x, out) if _drawer_full else full.x
	_drawer_clip.custom_minimum_size = Vector2(roundf(shown), full.y)
	layer_col.reset_size()
	var pad := layer_col.get_theme_stylebox("panel").get_minimum_size()
	_drawer_inner.position = Vector2.ZERO
	_drawer_inner.size = Vector2(maxf(full.x, shown), layer_col.size.y - pad.y)
	_full_w = full.x + pad.x
	if not _drawer_full:
		_closed_w = layer_col.size.x
	var left := _layers_left()
	if left != _handle_left:
		_style_handle(left)
	layer_col.position.x = m if left else _window.x - layer_col.size.x - m
	drawer_handle.position = Vector2(layer_col.position.x + layer_col.size.x if left else layer_col.position.x - drawer_handle.size.x,
			layer_col.position.y + (layer_col.size.y - drawer_handle.size.y) * 0.5)  # the tab against the column
	_handle_arrow.flip_h = out > 0.5


## The handle's tab on the column's page side: its rounded corners and arrow face the page.
func _style_handle(left: bool) -> void:
	_handle_left = left
	var r := roundi(8 * ui_scale)
	var look: StyleBoxFlat = _handle_tab.get_theme_stylebox("panel")
	look.corner_radius_top_left = 0 if left else r
	look.corner_radius_bottom_left = 0 if left else r
	look.corner_radius_top_right = r if left else 0
	look.corner_radius_bottom_right = r if left else 0
	_handle_tab.anchor_left = 0.0 if left else 1.0
	_handle_tab.anchor_right = _handle_tab.anchor_left
	_handle_tab.offset_left = 0.0 if left else -14.0 * ui_scale
	_handle_tab.offset_right = 14.0 * ui_scale if left else 0.0
	_handle_arrow.texture = UiTheme.icon("chevron-right" if left else "chevron-left")


func _layers_left() -> bool:
	return main.settings.get_value("interface", "compact_layers_side") == "left"


## 1 while the drawer opens leftwards (the column at the right), -1 the other way.
func _dir() -> float:
	return -1.0 if _layers_left() else 1.0


func _drawer_on() -> bool:
	return main.settings.get_value("interface", "compact_layers_drawer")


const THUMBS := {"small": 44.0, "medium": 56.0, "large": 72.0}  # dp, a thumbnail's side


func _thumb_side() -> float:
	return THUMBS.get(main.settings.get_value("interface", "compact_layers_thumbs"), 56.0) * ui_scale


## The open drawer's rows part way out: at 0 each looks as in the shut column, so nothing
## jumps as a pull begins; indent and the picked row's tint grow with the drawer, and the
## thumbnail's hidden mark fades (the open row's eye says it).
func _shape_rows(out: float) -> void:
	for b: Control in thumbs.get_children():
		if b.has_meta("shut"):  # the hidden mark on the thumbnail: the open row has its own eye
			(b.get_meta("shut") as Control).modulate = Color(UiTheme.DIM, UiTheme.DIM.a * (1.0 - out))
		if not b.has_meta("row"):
			continue
		b.custom_minimum_size.y = _thumb_side()  # the same height shut or open: rows never grow as it slides
		var row: Control = b.get_meta("row")
		row.offset_left = (6.0 + b.get_meta("depth") * 18.0) * ui_scale * out
		if b.has_meta("tint"):
			(b.get_meta("tint") as StyleBoxFlat).bg_color.a = 0.16 * out


## The handle: tapped, the drawer opens or shuts; dragged, it comes along with the finger or
## pen, and let go it goes the rest of the way. (Mouse events: touch makes them too.)
func _on_handle_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pull_take(e.global_position.x)
		elif _held_handle:
			_pull_let_go(true)
	elif e is InputEventMouseMotion and _held_handle:
		_pull_to(e.global_position.x)


## A drag across anywhere on the column pulls the drawer, taking over from what was pressed;
## vertical drags, taps and the opacity sliders keep working.
func _input(e: InputEvent) -> void:
	if main._letting_go or not is_visible_in_tree():
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_column_press = e.position if _column_takes(e.position) else Vector2.INF
		else:
			var pulled := _pulling_column
			_column_press = Vector2.INF
			_pulling_column = false
			if pulled:
				get_viewport().set_input_as_handled()
				_pull_let_go(false)
	elif e is InputEventMouseMotion and _column_press != Vector2.INF and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		if not _pulling_column:
			var by: Vector2 = e.position - _column_press
			if main._drag_layer or by.length() < TAP_SLACK * ui_scale:
				if main._drag_layer:  # a held layer being carried: its drag, not the drawer's
					_column_press = Vector2.INF
				return
			if absf(by.y) >= absf(by.x) or (not main.layers_drawer_open and by.x * _dir() > 0.0):
				_column_press = Vector2.INF  # the list's scroll, or nothing to push shut
				return
			if not main.layers_drawer_open and _on_row(_column_press):
				_column_press = Vector2.INF  # a hidden layer's row swiped left: its peek
				return
			_pulling_column = true
			_release_pressed()
			_pull_take(_column_press.x)
		_pull_to(e.position.x)
		get_viewport().set_input_as_handled()


## Whether `at` is on a hidden layer's folded row, whose left swipe is its peek.
func _on_row(at: Vector2) -> bool:
	for b: Control in thumbs.get_children():
		if b.has_meta("peek") and b.is_visible_in_tree() and b.get_global_rect().has_point(at):
			return true
	return false


## Whether a press at screen point `at` may turn into a pull of the column.
func _column_takes(at: Vector2) -> bool:
	if not _drawer_on() or not layer_col.get_global_rect().has_point(at) or main.modal or main.menu_panel.visible \
			or (main.layer_menu_back and main.layer_menu_back.visible):
		return false
	for slider: Control in layer_col.find_children("*", "ValueSlider", true, false):
		if slider.is_visible_in_tree() and slider.get_global_rect().has_point(at):
			return false
	return true


## What the press landed on lets go unpressed: the drag is the drawer's now.
func _release_pressed() -> void:
	var off := InputEventMouseButton.new()  # released far away from it: no press
	off.button_index = MOUSE_BUTTON_LEFT
	off.pressed = false
	off.position = Vector2(-10000, -10000)
	off.global_position = off.position
	main._letting_go = true
	get_viewport().push_input(off, true)
	main._letting_go = false
	main.layer_press_ms = 0  # nor does holding on lift a layer


func _pull_take(x: float) -> void:
	_held_handle = true
	_pulling = false
	_snapped = false
	_pull_from = x
	_pull_start = _drawer
	if _drawer_tween:
		_drawer_tween.kill()
		_drawer_tween = null


func _pull_to(x: float) -> void:
	var pulled := (_pull_from - x) * _dir()
	if not _pulling:
		if absf(pulled) < TAP_SLACK * ui_scale:
			return
		_pulling = true
		_pull_from = x  # from here on, or the slack would be a jump
		pulled = 0.0
		if not _drawer_full:
			_drawer_full = true
			_refresh_thumbs()
			main._layout()
	var out := clampf(_pull_start + pulled / maxf(1.0, _full_w - _closed_w), 0.0, 1.0)
	var snap := _pull_start < 0.5 and out >= SNAP_AT
	if snap != _snapped:
		_snapped = snap
		if _drawer_tween:
			_drawer_tween.kill()
			_drawer_tween = null
		if snap:
			_drawer_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_drawer_tween.tween_method(_move_drawer, _drawer, 1.0, 0.16)
	if not snap:
		_move_drawer(out)


## Let go: a drawer pulled far enough goes on to open or shut; the handle tapped (`tap`) toggles.
func _pull_let_go(tap: bool) -> void:
	_held_handle = false
	var open: bool = not main.layers_drawer_open if tap else main.layers_drawer_open
	if _pulling:
		open = _drawer >= (KEEP_OPEN if _pull_start < 0.5 else 1.0 - KEEP_OPEN)
	_pulling = false
	main._set_layers_drawer(open)


func _refresh_thumbs() -> void:
	var open: bool = _drawer_full or main.layers_drawer_open
	for c in _open_only:
		c.visible = open
	layer_strip.visible = open
	for c in thumbs.get_children():
		c.get_parent().remove_child(c)  # out now, freed later: the button pressed may be among them, still in its signal
		c.queue_free()
	var picked: int = main._picked_all().size()
	if open and (main.picking_several or picked > 1):  # several picked: said so, with the way back to one
		var bar := HBoxContainer.new()
		var words := Label.new()
		words.text = "%d layers picked" % picked if picked > 1 else "Tap layers to pick several"
		words.add_theme_color_override("font_color", UiTheme.ACCENT)
		words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(words)
		bar.add_child(_flat("Back to one layer at a time", "x", "C_picking_done",
				main._toggle_picking_several if main.picking_several else main._pick_one_layer))
		thumbs.add_child(bar)
	var rows := []
	for k in range(main.layers.size() - 1, -1, -1):
		var layer: Layer = main.layers[k]
		if not main._row_shown(layer):
			continue  # inside a folded folder
		var b := _layer_row(layer, open)
		thumbs.add_child(b)
		rows.append([b, layer, "compact"])
	main._set_drop_rows("compact", rows)
	_shape_rows(_drawer if _drawer_full else 0.0)
	if open:
		var cur: Layer = main.current
		var lit := {"clip_layer": cur.clipped, "lock_layer": cur.locked}
		for action: String in lit:
			_strip_buttons[action].toggle_mode = true
			_strip_buttons[action].set_pressed_no_signal(lit[action])


## One layer's place in the column: its thumbnail; with the drawer open, its name beside it.
func _layer_row(layer: Layer, open: bool) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var side := _thumb_side()
	b.custom_minimum_size = Vector2(maxf(256 * ui_scale, side * 4.0) if open else side, side)
	b.tooltip_text = layer.title
	b.set_meta("ui_name", "Thumb_" + layer.title.replace(" ", "_"))
	var on: bool = layer == main.current or layer == main.mask_owner or layer in main.picked_layers
	var box := StyleBoxFlat.new()
	box.bg_color = Color(UiTheme.ACCENT, 0.16) if on and open else Color(0, 0, 0, 0)
	box.set_corner_radius_all(roundi(8 * ui_scale))
	for state in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(state, box)
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", roundi(10 * ui_scale))
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(row)
	if open:  # set in by its folder, and sized, as far as the drawer is out (_shape_rows)
		b.set_meta("row", row)
		b.set_meta("depth", main._depth(layer))
		if on:
			b.set_meta("tint", box)
	else:
		row.add_theme_constant_override("separation", 0)
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.custom_minimum_size = Vector2(side, side)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(holder)
	var frame := Panel.new()  # square whatever the page's shape: the thumbnail fits the page inside it
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.size = Vector2(side, side)
	var inset := 14.0 * ui_scale if layer.clipped else 0.0  # set in, as clipped layers are in the full panel
	frame.position = Vector2(inset, inset * 0.5)
	frame.size -= Vector2(inset, inset)
	var fbox := StyleBoxFlat.new()
	fbox.bg_color = main.view.paper
	fbox.border_color = UiTheme.ACCENT if on else UiTheme.EDGE
	fbox.set_border_width_all(roundi((3 if on else 1) * ui_scale))
	fbox.set_corner_radius_all(roundi(6 * ui_scale))
	frame.add_theme_stylebox_override("panel", fbox)
	holder.add_child(frame)
	var tex: Control
	if layer.kind == "folder":
		var icon := TextureRect.new()
		icon.texture = UiTheme.icon("folder-open" if not layer.collapsed else "folder")
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex = icon
	else:
		var thumb := LayerThumb.new()  # where it lies on the page: its viewport covers only what is drawn on
		thumb.show_layer(layer)
		tex = thumb
	tex.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(4 * ui_scale))
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tex.modulate.a = 1.0 if layer.visible else 0.35  # a hidden layer reads faded
	frame.add_child(tex)
	b.set_meta("tex", tex)
	if not layer.visible:
		var shut := TextureRect.new()
		b.set_meta("shut", shut)
		shut.texture = UiTheme.icon("eye-off")
		shut.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		shut.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		shut.modulate = UiTheme.DIM
		shut.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shut.size = Vector2(18, 18) * ui_scale
		shut.position = Vector2(side - 22 * ui_scale, 4 * ui_scale)
		holder.add_child(shut)
	if layer.clipped:  # clipped to the layer below: the full panel's mark, in the gap the thumbnail left
		var clip := TextureRect.new()
		clip.texture = UiTheme.icon("corner-down-right")
		clip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		clip.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		clip.modulate = UiTheme.ACCENT
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		clip.size = Vector2(16, 16) * ui_scale
		clip.position = Vector2(-3 * ui_scale, side * 0.5 - 12 * ui_scale)
		clip.tooltip_text = "Clipped to the layer below"
		holder.add_child(clip)
	var kind_icon: String = KIND_ICONS.get(layer.kind, "")
	if kind_icon != "":  # what kind of layer, in the corner: lines that stay lines, or pixels
		var badge := Panel.new()
		var bbox := StyleBoxFlat.new()
		bbox.bg_color = Color(UiTheme.ACCENT if layer.kind == "raster" else UiTheme.TEXT, 0.85)
		bbox.set_corner_radius_all(roundi(9 * ui_scale))
		badge.add_theme_stylebox_override("panel", bbox)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.size = Vector2(18, 18) * ui_scale
		badge.position = Vector2(side - 21 * ui_scale, side - 21 * ui_scale)
		var kicon := TextureRect.new()
		kicon.texture = UiTheme.icon(kind_icon)
		kicon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		kicon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		kicon.modulate = Color.WHITE
		kicon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		kicon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(3 * ui_scale))
		badge.add_child(kicon)
		holder.add_child(badge)
	if layer.locked or layer.alpha_lock:  # a lock says so on the thumbnail, as a hidden layer's shut eye does
		var lock := TextureRect.new()
		lock.texture = UiTheme.icon("lock" if layer.locked else "grid-3x3")  # the whole layer, or only its transparency
		lock.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lock.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lock.modulate = UiTheme.ACCENT if layer.locked else UiTheme.DIM  # the whole layer, or only its transparency
		lock.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lock.size = Vector2(18, 18) * ui_scale
		lock.position = Vector2(4 * ui_scale, side - 22 * ui_scale)
		holder.add_child(lock)
	if open:
		# Its name over its opacity, and its eye at the end: what the open drawer has room for.
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_theme_constant_override("separation", 0)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info)
		var words := Label.new()
		words.text = layer.title
		words.clip_text = true
		words.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(words)
		var alpha := ValueSlider.new()
		alpha.ui_scale = ui_scale
		alpha.label = "Opacity"
		alpha.linear = true
		alpha.in_scroll = true
		alpha.min_value = 0.0
		alpha.max_value = 100.0
		alpha.suffix = "%"
		alpha.default_value = 100.0
		alpha.set_value_quietly(layer.opacity * 100.0)
		alpha.custom_minimum_size = Vector2(0, 26) * ui_scale
		alpha.set_meta("ui_name", "C_opacity_" + layer.title.replace(" ", "_"))
		alpha.value_changed.connect(func(v: float) -> void:
			layer.opacity = v / 100.0
			if layer.kind == "folder":
				main._apply_folders())
		alpha.released.connect(func(_v: float) -> void:
			if layer == main.current:
				main.layer_opacity.set_value_quietly(layer.opacity * 100.0)
			main._log_op("layer_opacity"))
		info.add_child(alpha)
		if layer.kind == "pose":  # its model, pose and 3D controls, on the row's side
			var three := _flat("Model, pose and 3D controls", "rotate-3d", "C_pose_" + layer.title.replace(" ", "_"), Callable())
			three.pressed.connect(func() -> void: _pose_layer_menu(layer, three))  # after: a lambda copies `three` as it is when made
			three.custom_minimum_size = Vector2(40, 40) * ui_scale
			three.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(three)
		var eye := _flat("Hide or show", "eye" if layer.visible else "eye-off", "C_eye_" + layer.title.replace(" ", "_"),
				main._toggle_layer.bind(layer))
		eye.custom_minimum_size = Vector2(40, 40) * ui_scale
		eye.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(eye)
		row.add_child(main._layer_grip(layer, b))
	else:  # the shut column: a thin grip down the thumbnail's left edge
		var grip: Control = main._layer_grip(layer, b)
		grip.custom_minimum_size = Vector2.ZERO
		grip.texture = UiTheme.tinted("equal", Color(UiTheme.TEXT, 0.45), roundi(12 * ui_scale))
		grip.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
		grip.offset_right = 16 * ui_scale
		b.add_child(grip)
	b.pressed.connect(func() -> void:
		if main.layer_held:  # the release of a long press: a drag, or the menu
			main.layer_held = false
			return
		if layer.kind == "folder" and open and layer == main.current:
			layer.collapsed = not layer.collapsed  # the open drawer's folders fold and unfold
			main._refresh_layers()
		elif on and not open and _drawer_on():
			main._set_layers_drawer(true)  # the current one again: the drawer
		elif main.picking_several:
			main._toggle_picked(layer)
		else:
			main.picked_layers.clear()
			main._pick_layer(layer))
	b.gui_input.connect(main._on_layer_row_input.bind(layer, b))  # held: dragged, or its menu
	if not open and not layer.visible and layer.kind != "folder":
		b.set_meta("peek", true)
		b.gui_input.connect(_peek_input.bind(layer, b))
	return b


var _peek_from := Vector2.INF  # where the finger went down on a folded row
var _peek_alpha := -1.0  # the hidden layer's own opacity while a peek shows it, else -1
var _peek_layer: Layer
var _peek_row: Control  # the row's insides, pulled along with the finger
var _peek_button: Button
var _peek_clips: Array[Control] = []  # what clips the row, not clipping while it is pulled out over the page
var _peek_tween: Tween


## A hidden layer's folded row pulled left shows the layer for as long as the finger stays
## down, more the further it goes; let go, and the row springs back as the layer fades out again.
func _peek_input(e: InputEvent, layer: Layer, row: Button) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_peek_from = row.get_global_transform_with_canvas() * e.position
		else:
			_peek_from = Vector2.INF
			if _peek_alpha >= 0.0:
				row.accept_event()
				_peek_let_go()
	elif e is InputEventMouseMotion and _peek_from != Vector2.INF and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var at: Vector2 = row.get_global_transform_with_canvas() * e.position
		var dx := maxf(0.0, (_peek_from.x - at.x) * _dir())
		if _peek_alpha < 0.0:
			if dx < 14.0 * ui_scale or absf(at.y - _peek_from.y) > dx:
				return
			if _peek_tween:
				_peek_tween.kill()
				_peek_end()
			_peek_alpha = layer.opacity
			_peek_layer = layer
			_peek_row = row.get_child(0)
			_peek_button = row
			var up := row.get_parent()
			while up and up != self:
				if up is Control and up.clip_contents:
					up.clip_contents = false
					_peek_clips.append(up)
				up = up.get_parent()
			_peek_row.pivot_offset = Vector2(_peek_row.size.x if _dir() > 0.0 else 0.0, _peek_row.size.y * 0.5)
			var shut: TextureRect = row.get_meta("shut", null)
			if shut:
				shut.texture = UiTheme.icon("eye")  # open while it peeks
				shut.modulate = UiTheme.ACCENT
			layer.opacity = 0.0
			layer.visible = true
			main.layer_press_ms = 0  # not a hold: no drag, no menu
			main.layer_held = true  # and the release is no tap
		row.accept_event()
		var t := clampf((dx - 14.0 * ui_scale) / (110.0 * ui_scale), 0.0, 1.0)
		layer.opacity = _peek_alpha * ease(t, 0.6)
		var tex: Control = row.get_meta("tex", null)
		if tex:
			tex.modulate.a = lerpf(0.35, 1.0, t)
		var reach := 44.0 * ui_scale  # a rubber band: the row follows less the further it goes
		var pull := 1.0 - exp(-dx / (reach * 1.6))
		_peek_row.position.x = -reach * pull * _dir()
		_peek_row.scale = Vector2(1.0 + 0.18 * pull, 1.0 - 0.08 * pull)  # stretched by the pull


func _peek_let_go() -> void:
	_peek_tween = create_tween().set_parallel()
	if is_instance_valid(_peek_row):
		var x0 := _peek_row.position.x
		var s0 := _peek_row.scale - Vector2.ONE
		var row := _peek_row
		_peek_tween.tween_method(func(t: float) -> void:  # a damped spring: back, past, and settling
			var k := exp(-5.0 * t) * cos(TAU * 2.6 * t)
			if is_instance_valid(row):
				row.position.x = x0 * k
				row.scale = Vector2.ONE + s0 * k, 0.0, 0.9, 0.9)
	if is_instance_valid(_peek_layer):
		_peek_tween.tween_property(_peek_layer, "opacity", 0.0, 0.2).set_ease(Tween.EASE_IN)
	var tex: Control = _peek_button.get_meta("tex", null) if is_instance_valid(_peek_button) else null
	if tex:
		_peek_tween.tween_property(tex, "modulate:a", 0.35, 0.2)
	_peek_tween.chain().tween_callback(_peek_end)


## The layer hidden again at its own opacity, the row back in place.
func _peek_end() -> void:
	if is_instance_valid(_peek_layer) and _peek_alpha >= 0.0:
		_peek_layer.visible = false
		_peek_layer.opacity = _peek_alpha
	if is_instance_valid(_peek_row):
		_peek_row.position.x = 0.0
		_peek_row.scale = Vector2.ONE
	for c in _peek_clips:
		if is_instance_valid(c):
			c.clip_contents = true
	_peek_clips.clear()
	if is_instance_valid(_peek_button):
		var shut: TextureRect = _peek_button.get_meta("shut", null)
		if shut:
			shut.texture = UiTheme.icon("eye-off")
			shut.modulate = UiTheme.DIM
		var tex: Control = _peek_button.get_meta("tex", null)
		if tex:
			tex.modulate.a = 0.35
	_peek_alpha = -1.0
	_peek_layer = null
	_peek_tween = null


const KIND_ICONS := {"vector": "spline", "raster": "brush", "frames": "layout-dashboard", "adjust": "sliders-horizontal",
	"pose": "person-standing", "fill": "paint-bucket", "gradient": "blend", "image": "image-plus"}  # as the studio's layer rows have them

var _add_popup: PopupMenu
var _pose_popup: PopupMenu


## A 3D reference row's button: change its model, choose its pose, or open its 3D controls.
func _pose_layer_menu(layer: Layer, from: Button) -> void:
	var r := from.get_global_rect()  # before picking the layer rebuilds the rows
	if layer != main.current:
		main.picked_layers.clear()
		main._pick_layer(layer)
	if _pose_popup == null:
		_pose_popup = PopupMenu.new()
		_pose_popup.add_theme_constant_override("icon_max_width", roundi(28 * ui_scale))
		_pose_popup.add_theme_constant_override("v_separation", roundi(24 * ui_scale))
		_pose_popup.add_theme_constant_override("h_separation", roundi(14 * ui_scale))
		add_child(_pose_popup)
		_pose_popup.id_pressed.connect(func(id: int) -> void:
			if id == 3:
				main._save_my_pose(null, true)
			else:
				main._run_action(["pose_models", "pose_library", "pose_mode"][id])
			refresh_state())
	_pose_popup.clear()
	if PoseLibrary.has_models():
		_pose_popup.add_icon_item(UiTheme.tinted(main.ICONS.get("Pose_models", "person-standing"), UiTheme.TEXT, roundi(28 * ui_scale)), "Change 3D model...", 0)
	_pose_popup.add_icon_item(UiTheme.tinted("person-standing", UiTheme.TEXT, roundi(28 * ui_scale)), "Choose pose...", 1)
	_pose_popup.add_icon_item(UiTheme.tinted("bookmark-plus", UiTheme.TEXT, roundi(28 * ui_scale)), "Save model, pose and place...", 3)
	_pose_popup.add_icon_check_item(UiTheme.tinted("rotate-3d", UiTheme.TEXT, roundi(28 * ui_scale)), "3D controls", 2)
	_pose_popup.set_item_checked(_pose_popup.get_item_index(2), main.posing)
	_pose_popup.reset_size()
	_pose_popup.position = Vector2i(Vector2(r.position.x + r.size.x - _pose_popup.size.x, r.end.y + 4 * ui_scale).clamp(Vector2.ZERO, get_viewport_rect().size - Vector2(_pose_popup.size)))
	_pose_popup.popup()


var _add_hidden_ms := -1000


## The new layer button: which kind, as a short menu under it.
func _add_layer_menu(from: Button) -> void:
	if _add_popup and (_add_popup.visible or Time.get_ticks_msec() - _add_hidden_ms < 300):
		_add_popup.hide()  # a second tap on + closes it: the tap outside already did, don't reopen
		return
	if _add_popup == null:
		_add_popup = PopupMenu.new()
		_add_popup.add_theme_constant_override("icon_max_width", roundi(28 * ui_scale))
		_add_popup.add_theme_constant_override("v_separation", roundi(24 * ui_scale))  # finger-sized rows
		_add_popup.add_theme_constant_override("h_separation", roundi(14 * ui_scale))
		add_child(_add_popup)
		_add_popup.popup_hide.connect(func() -> void: _add_hidden_ms = Time.get_ticks_msec())
		var kinds := [["Raster", "brush", main._menu_command.bind("@raster")], ["Vector", "spline", main._menu_command.bind("add_layer")],
				["3D reference", "person-standing", main._new_pose_layer], ["Panel", "layout-dashboard", main._add_frames_layer],
				["Adjustment", "sliders-horizontal", main._add_adjust_layer], ["Fill", "paint-bucket", main._run_action.bind("add_fill_layer")],
				["Gradient", "blend", main._run_action.bind("add_gradient_layer")]]
		for k in kinds.size():
			_add_popup.add_icon_item(UiTheme.tinted(kinds[k][1], UiTheme.TEXT, roundi(28 * ui_scale)), kinds[k][0], k)
		_add_popup.id_pressed.connect(func(id: int) -> void:
			kinds[id][2].call()
			refresh_state())
	_add_popup.reset_size()
	var r := from.get_global_rect()
	_add_popup.position = Vector2i(Vector2(r.position.x + r.size.x - _add_popup.size.x, r.end.y + 4 * ui_scale))
	_add_popup.popup()


func _strip_action(action: String) -> void:
	match action:
		"@eye":
			main._toggle_layer(main.current)
		"":
			_layer_more()
		_:
			main._run_action(action)


func _layer_more() -> void:
	main._open_layer_popup(main.current, main.get_global_mouse_position())


func _on_tool(action: String) -> void:
	_last_tool_slot = action
	if action.begins_with("sub:"):
		var sub: Brush = main._find_subtool(action.trim_prefix("sub:"))
		main._hint(sub.title if sub else action.trim_prefix("sub:"))
		if action == _lit_entry():
			main._toggle_tool_drawer()
		else:
			main._use_subtool(action.trim_prefix("sub:"))
		refresh_state()
		return
	main._hint(main.ACTIONS.get(action, action))
	if main.action_lit(action):
		main._toggle_tool_drawer()  # the tool in use again: its brushes and options
		return
	# From the bar the next touch on the page picks (there is no hover under a finger on the bar).
	main._run_action("eyedrop_tap" if action == "eyedropper" else action)
	refresh_state()


var _shade_from := Vector2.INF  # where the pen went down on a colour button
var _shade_steps := 0  # steps taken in this drag: up into light, down into shadow
var _shade_used := false  # the drag stepped or opened the settings: its release is no tap
var _shade_picking := false  # dragged out sideways: the eyedropper, not steps


## A colour button dragged up a step lighter, down a step darker, a step every so far;
## dragged sideways out over the page, the eyedropper; held still, the steps' settings.
func _shade_drag(e: InputEvent, slot: String, b: Button) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_shade_from = b.get_global_transform_with_canvas() * e.position
			_shade_steps = 0
			_shade_used = false
			var from := _shade_from
			await get_tree().create_timer(0.5).timeout
			if _shade_from == from and _shade_steps == 0 and get_global_mouse_position().distance_to(from) < 10.0 * ui_scale:
				_shade_used = true
				_shade_from = Vector2.INF
				main._shade_settings()
		else:
			_shade_from = Vector2.INF
			if _shade_picking:
				_shade_picking = false
				b.accept_event()
				main._drag_pick_end(b.get_global_transform_with_canvas() * e.position)
	elif e is InputEventMouseMotion and _shade_from != Vector2.INF and e.button_mask & MOUSE_BUTTON_MASK_LEFT:
		var at: Vector2 = b.get_global_transform_with_canvas() * e.position
		if _shade_picking:
			b.accept_event()
			main._drag_pick_move(at)
			return
		var off := at - _shade_from
		if _shade_steps == 0 and absf(off.x) > 24.0 * ui_scale and absf(off.x) > absf(off.y):  # sideways, out to the page
			_shade_picking = true
			_shade_used = true
			b.accept_event()
			main._drag_pick_begin(slot)
			main._drag_pick_move(at)
			return
		var want := int((_shade_from.y - at.y) / (22.0 * ui_scale))
		if want == _shade_steps:
			return
		b.accept_event()
		if main.color_slot != slot:
			main._choose_slot(slot)
		while _shade_steps != want:
			var dir := 1 if want > _shade_steps else -1
			main._shade_step(dir)
			_shade_steps += dir
		_shade_used = true
		var pulse := b.create_tween()  # a beat on each step
		b.pivot_offset = b.size * 0.5
		pulse.tween_property(b, "scale", Vector2(1.18, 1.18), 0.06)
		pulse.tween_property(b, "scale", Vector2.ONE, 0.1)


func _on_slot(slot: String) -> void:
	if _shade_used:
		_shade_used = false
		return
	if main.color_slot == slot and slot != "clear":
		main._toggle_color_popover()  # the colour in use again: the wheel
	else:
		main._choose_slot(slot)
	refresh_state()


## Shows `text` top right, over whatever is there, for three seconds.
func say(text: String) -> void:
	hint.text = text
	var wide := 520.0 * ui_scale
	hint.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint.custom_minimum_size.x = 0.0
	if hint.get_minimum_size().x > wide:  # a long one wraps rather than runs across the bar
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hint.custom_minimum_size.x = wide
	hint_box.visible = true
	hint_box.modulate.a = 1.0
	hint_box.reset_size()
	_place_hint()
	if _hint_fade:
		_hint_fade.kill()
	_hint_fade = hint_box.create_tween()
	_hint_fade.tween_interval(3.0)
	_hint_fade.tween_property(hint_box, "modulate:a", 0.0, 0.3)
	_hint_fade.tween_callback(hint_box.hide)


func _place_hint() -> void:
	var m := 12.0 * ui_scale
	hint_box.position = Vector2(top_right.position.x - hint_box.size.x - m * 0.5,
			top_right.position.y + (top_right.size.y - hint_box.size.y) * 0.5).round()


## Where everything goes, in a window of `size`; returns the work area the
## page is fitted into (between the tools and the layer column).
func layout(size: Vector2) -> Rect2:
	var m := 12.0 * ui_scale
	_window = size
	# However the drawer was told to open or shut (its handle, a tap on the page, another
	# panel opening), it slides there from here.
	if not _held_handle and (main.layers_drawer_open != _drawer_to \
			or (_drawer_tween == null and _drawer != (1.0 if _drawer_to else 0.0))):
		_slide_drawer(main.layers_drawer_open)
	_seat_options()
	var hide: Array = main.settings.get_value("interface", "compact_hide")
	var tools_right := _layers_left()  # the tools take the side the layers leave
	layer_col.visible = not "layers" in hide
	drawer_handle.visible = layer_col.visible and (_drawer_on() or main.layers_drawer_open)
	main.size_slider.visible = not "size" in hide
	main.opacity_slider.visible = not "opacity" in hide
	var board_on: bool = main.moodboard != null and main.moodboard.on
	bottom.visible = (main.size_slider.visible or main.opacity_slider.visible) and not board_on
	# The moodboard has no use for the tools, the layers or the options: only the top bars stay over it.
	tool_pill.visible = not board_on
	mode_button.visible = not board_on
	if board_on:
		layer_col.visible = false
		drawer_handle.visible = false
		opts_pill.visible = false
	else:
		_show_options()
	var sliders_at: String = main.settings.get_value("interface", "compact_sliders_at")
	var upright := sliders_at == "beside_tools"
	if bottom.vertical != upright:
		bottom.vertical = upright
		bottom.add_theme_constant_override("separation", roundi((8.0 if upright else 24.0) * ui_scale))
	bottom.rotation = -PI * 0.5 if upright else 0.0  # the low end at the foot
	bottom.scale = Vector2.ONE
	for c in [tool_pill, top_left, top_right, bottom, layer_col, mode_button, color_pop, opts_pill, history_pill]:
		c.reset_size()
	top_right.position = Vector2(size.x - top_right.size.x - m, m)
	mode_button.position = Vector2(m, size.y - mode_button.size.y - m)
	# Along the foot from the mode button: undo and redo when apart, then the main buttons when they go down there.
	var foot_from := mode_button.position.x + mode_button.size.x + m
	var foot_x := foot_from
	var foot_y := size.y - m  # the top of what stands along the foot
	if history_pill.get_parent() == self:
		history_pill.position = Vector2(foot_x, size.y - history_pill.size.y - m)
		foot_x = history_pill.position.x + history_pill.size.x + m
		foot_y = history_pill.position.y
	match main.settings.get_value("interface", "compact_main_at"):
		"top_right":
			top_left.position = Vector2(top_right.position.x - top_left.size.x - m, m)
		"bottom_left":
			top_left.position = Vector2(foot_x, size.y - top_left.size.y - m)
			foot_x = top_left.position.x + top_left.size.x + m
			foot_y = minf(foot_y, top_left.position.y)
		_:
			top_left.position = Vector2(m, m)
	var options_at: String = main.settings.get_value("interface", "compact_options_at")
	var apart := opts_pill.get_parent() == self
	if apart and options_at == "top_centre":
		opts_pill.position = Vector2(roundf((size.x - opts_pill.size.x) * 0.5), m)
	if hint_box.visible:
		_place_hint()
	var top := top_right.position.y + top_right.size.y + m
	# The tools (and their options, when under them) shrunk to fit between the top buttons and
	# the foot; at the left the mode button keeps its corner below them.
	var foot := size.y - m if tools_right else mode_button.position.y - m
	var under_h := opts_pill.size.y + m if apart and options_at == "under_tools" and opts_pill.visible else 0.0
	var room := foot - top - under_h
	tool_pill.scale = Vector2.ONE * minf(1.0, room / tool_pill.size.y)
	var pill := tool_pill.size * tool_pill.scale
	var pill_x := size.x - pill.x - m if tools_right else m
	tool_pill.position = Vector2(pill_x, clampf((size.y - pill.y - under_h) * 0.5 - m * 2.0, top, top + room - pill.y))
	if apart and options_at == "under_tools":
		opts_pill.position = Vector2(size.x - opts_pill.size.x - m if tools_right else m, tool_pill.position.y + pill.y + m)
	var inner := pill_x - m if tools_right else pill_x + pill.x + m  # the page side of the tools
	if upright:
		var low_end := foot if tools_right else minf(size.y - m, foot_y - m)
		var long := bottom.size.x
		var fit := minf(1.0, (low_end - top) / maxf(long, 1.0))
		bottom.scale = Vector2.ONE * fit
		var wide := bottom.size.y * fit
		var x := inner - wide if tools_right else inner
		place_part(bottom, Vector2(x, clampf(tool_pill.position.y + (pill.y - long * fit) * 0.5, top, low_end - long * fit)))
		if bottom.visible:
			inner = x - m if tools_right else x + wide + m
	tools_inner_x = inner
	var col_h := minf(size.y - top - mode_button.size.y - m * 3.0, 760.0 * ui_scale)
	layer_col.custom_minimum_size.y = col_h
	if _closed_w == 0.0:
		_closed_w = 80.0 * ui_scale
	layer_col.position.y = top
	drawer_handle.size = Vector2(44, 88) * ui_scale  # a finger wide, a little taller than the tab
	_place_drawer()
	var col_room := _closed_w + m + 14.0 * ui_scale if layer_col.visible else m  # the open drawer lies over the page, as CSP's
	var lo := col_room if tools_right else inner
	var hi := inner if tools_right else size.x - col_room
	var low := size.y - m  # the work area's foot
	if foot_x > foot_from:  # something stands along the foot past the mode button
		low = foot_y - m
	if sliders_at == "top":
		bottom.position = Vector2(lo + (hi - lo - bottom.size.x) * 0.5, top)
		if bottom.visible:
			top = bottom.position.y + bottom.size.y + m
	elif not upright:
		var from := maxf(lo, foot_x) if foot_x > foot_from else lo
		bottom.position = Vector2(from + (hi - from - bottom.size.x) * 0.5, size.y - bottom.size.y - m)
		if bottom.visible:
			low = minf(low, bottom.position.y - m)
	# The wheel opens beside the colours, kept clear of the sliders below.
	color_pop.position = Vector2(hi - color_pop.size.x if tools_right else lo,
			clampf(color_box.get_global_rect().position.y - color_pop.size.y * 0.5, top, low - color_pop.size.y))
	_put_moved(size)
	return Rect2(lo, top, hi - lo, low - top)


## Where the tool's drawer (`wide` across) goes: on the page side of the tools.
func drawer_x(wide: float) -> float:
	return tools_inner_x - wide if _layers_left() else tools_inner_x


## The parts the user moved by hand (Arrange on the screen), where they were left: kept on screen.
const MOVABLE := ["main", "undo", "options", "sliders", "tools"]


func part_node(part: String) -> Control:
	match part:
		"main": return top_left
		"undo": return history_pill if history_pill.get_parent() == self else null
		"options": return opts_pill if opts_pill.get_parent() == self else null
		"sliders": return bottom
		"tools": return tool_pill
		"fast": return main.fast_bar
	return null


## A part's box on screen, turned upright or not.
func screen_rect(c: Control) -> Rect2:
	return c.get_global_transform() * Rect2(Vector2.ZERO, c.size)


## A part moved so its box on screen starts at `at`.
func place_part(c: Control, at: Vector2) -> void:
	c.position = (c.position + at - screen_rect(c).position).round()


func _put_moved(window: Vector2) -> void:
	var spots: Dictionary = main.settings.get_value("interface", "compact_spots")
	for part: String in spots:
		var c := part_node(part) if part in MOVABLE else null
		if c == null or not c.visible or not (spots[part] is Array) or spots[part].size() < 2:
			continue
		var at := Vector2(float(spots[part][0]) * window.x, float(spots[part][1]) * window.y)
		place_part(c, at.clamp(Vector2.ZERO, (window - screen_rect(c).size).max(Vector2.ZERO)))


## The tool's own buttons: in the main buttons' bar, or a pill of their own (top centre, or under the tools).
func _seat_options() -> void:
	var apart: bool = main.settings.get_value("interface", "compact_options_at") in ["top_centre", "under_tools"]
	var want: Node = self if apart else top_left
	if opts_pill.get_parent() != want:
		opts_pill.get_parent().remove_child(opts_pill)
		want.add_child(opts_pill)
		if not apart:
			top_left.move_child(opts_pill, mini(1, top_left.get_child_count() - 1))  # after undo and redo
	_show_options()


func _show_options() -> void:
	opts_pill.visible = _opts_any \
			and not "options" in main.settings.get_value("interface", "compact_hide")


## Whether a screen point is over any of the shell's controls.
func covers(p: Vector2) -> bool:
	for c in [tool_pill, top_left, top_right, bottom, layer_col, drawer_handle, mode_button, color_pop, opts_pill, history_pill]:
		if c.visible and screen_rect(c).has_point(p):
			return true
	return false


func _pill(parent: Node = null) -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "Pill"
	(parent if parent else self).add_child(p)
	return p


func _flat(tip: String, icon_name: String, ui_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = UiTheme.icon(icon_name)
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.theme_type_variation = "PillButton"
	b.custom_minimum_size = Vector2(44, 44) * ui_scale
	b.set_meta("ui_name", ui_name)
	if cb.is_valid():
		b.pressed.connect(cb)
	if not ui_name in main.QUIET_TAPS:
		b.mouse_entered.connect(func() -> void: main._hint_name(tip))
	return b


func _round(tip: String, icon_name: String, ui_name: String, cb: Callable) -> Button:
	var b := _flat(tip, icon_name, ui_name, cb)
	b.theme_type_variation = "RoundButton"
	b.custom_minimum_size = Vector2(48, 48) * ui_scale
	return b

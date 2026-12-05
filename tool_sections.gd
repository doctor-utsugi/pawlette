class_name ToolSections
extends RefCounted

## The tool options in blocks: each tool's controls, as built, moved under bars saying
## what they are (what the tool does, how, and what can be done now).


## What each section holds, shown as a sign beside its name.
const ICONS := {"Settings": "sliders-horizontal", "Actions": "zap", "More": "ellipsis", "Brush": "brush", "Eraser": "eraser",
		"Edit mode": "mouse-pointer-2", "Points": "circle-dot", "Fill type": "paint-bucket", "Shape": "shapes", "Combine": "merge",
		"Panel tool": "layout-dashboard", "Page layouts": "layout-grid", "Effect lines": "wind", "Text": "type", "Selected text": "square-pen",
		"Balloon": "message-circle", "Tail": "corner-down-right", "Line and fill": "paint-bucket", "Ruler": "ruler", "Liquify": "waves",
		"Transform": "move", "Line shape": "spline", "Align": "align-left", "Flip and paste": "flip-horizontal-2"}


## A section's bar: its sign and its name.
static func bar(title: String, scale: float) -> PanelContainer:
	var out := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.bar_color()
	skin.content_margin_left = 8.0 * scale
	skin.content_margin_right = 8.0 * scale
	skin.content_margin_top = 6.0 * scale
	skin.content_margin_bottom = 6.0 * scale
	out.add_theme_stylebox_override("panel", skin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(7 * scale))
	out.add_child(row)
	var sign := TextureRect.new()
	sign.texture = UiTheme.tinted(ICONS.get(title, "sliders-horizontal"), UiTheme.TEXT, roundi(15 * scale))
	sign.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	row.add_child(sign)
	var label := Label.new()
	label.add_theme_color_override("font_color", UiTheme.TEXT)
	label.clip_text = true
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.text = title
	row.add_child(label)
	out.set_meta("title", title)
	out.set_meta("sign", sign.texture)
	out.set_meta("label", label)
	return out


## `box`'s controls into sections {title, take: [ui names], how: "rows"|"tiles"|"pairs"|"fold", rest}:
## rows keeps a control's row, tiles/pairs lift buttons into a grid, fold hides them; unnamed go to `rest`.
## marked `rest`.
static func arrange(box: Control, sections: Array, scale: float, touch: float, of := "") -> void:
	var named := {}
	for c in box.find_children("*", "Control", true, false):
		if c.has_meta("ui_name"):
			named[c.get_meta("ui_name")] = c
	var loose := box.get_children()
	var intos := []
	var made := []
	for spec: Dictionary in sections:
		var section := VBoxContainer.new()
		section.add_theme_constant_override("separation", roundi(6 * scale))
		box.add_child(section)
		section.add_child(bar(spec["title"], scale))
		if of != "":
			section.set_meta("key", of + "/" + String(spec["title"]))
		var how: String = spec.get("how", "rows")
		var into: Container = section
		if how == "tiles" or how == "pairs":
			var grid := GridContainer.new()
			grid.columns = 3 if how == "tiles" else 2
			section.add_child(grid)
			into = grid
		elif how == "fold":
			var body := VBoxContainer.new()
			body.visible = false
			var more := Button.new()
			more.text = "Show more options"
			more.focus_mode = Control.FOCUS_NONE
			more.custom_minimum_size.y = touch
			more.set_meta("ui_name", "Options_more_" + String(box.name))
			more.pressed.connect(func() -> void:
				body.visible = not body.visible
				more.text = "Hide extra options" if body.visible else "Show more options")
			section.add_child(more)
			section.add_child(body)
			into = body
		made.append(section)
		intos.append(into)
	# The named first, so that what `rest` takes is what they left.
	for i in sections.size():
		for key in sections[i].get("take", []):
			var node: Node = key if key is Node else named.get(key)
			if node == null:
				continue
			if sections[i].get("how", "rows") in ["rows", "fold"]:
				while node.get_parent() != box and node.get_parent() != null:
					node = node.get_parent()
				if node.get_parent() == null or node in made:
					continue
			_move(node, intos[i], sections[i].get("how", "rows"), scale, touch)
	for i in sections.size():
		if sections[i].get("rest", false):
			for c in loose:
				if c.get_parent() == box and not (c is Container and c.get_child_count() == 0):
					_move(c, intos[i], sections[i].get("how", "rows"), scale, touch)
	for i in sections.size():
		var content: Array = intos[i].get_children()
		_follow(made[i], content.slice(1) if intos[i] == made[i] else content, scale)  # its bar is not content
	# Rows and grids left with nothing in them.
	for c in loose:
		if c.get_parent() == box and c is Container and c.get_child_count() == 0:
			box.remove_child(c)
			c.queue_free()


static func _move(node: Control, into: Container, how: String, scale: float, touch: float) -> void:
	if node is Button and into is GridContainer:
		word(node, how == "tiles", scale, touch)
	node.get_parent().remove_child(node)
	into.add_child(node)
	if node is ValueSlider:
		node.custom_minimum_size.y = maxf(node.custom_minimum_size.y, touch)


## A section shows while something in it does; one with nothing is not kept.
static func _follow(section: Control, content: Array, scale: float) -> void:
	if content.is_empty():
		section.get_parent().remove_child(section)
		section.queue_free()
		return
	var gap := Control.new()
	gap.custom_minimum_size.y = 4.0 * scale
	section.add_child(gap)
	var show := func() -> void:
		section.visible = not section.get_meta("put_away", false) and content.any(func(c: Control) -> bool: return c.visible)
	section.set_meta("follow", show)
	for c: Control in content:
		c.visibility_changed.connect(show)
	show.call()


## A section put away by the user, or let show again.
static func put_away(section: Control, on: bool) -> void:
	section.set_meta("put_away", on)
	(section.get_meta("follow") as Callable).call()


## A button in a grid says its name: a tile has it under its icon, and none is
## left as an icon alone (a tablet has no tooltips to ask).
static func word(b: Button, tile: bool, scale: float, touch: float) -> void:
	b.set_meta("keep_words", true)
	if b.text == "":
		b.text = b.tooltip_text
	b.clip_text = false
	b.autowrap_mode = TextServer.AUTOWRAP_WORD  # a word is never broken in two
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var skin := b.get_theme_stylebox(state).duplicate() as StyleBox
		skin.content_margin_left = (2.0 if tile else 8.0) * scale
		skin.content_margin_right = 2.0 * scale
		b.add_theme_stylebox_override(state, skin)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", UiTheme.font_px(10, scale))
	b.custom_minimum_size = Vector2(0, touch * (1.6 if tile else 1.0))
	if tile:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	else:
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT

class_name BookPreviewPanel
extends Control

## CSP's book preview: the pages as the bound book opens, two facing pages at a time (the first
## on its own, a spread across both), turned with the arrows, a swipe or a tap on either side.

signal closed

var _openings: Array = []  # [left Image or null, right Image or null, caption]; a spread fills left alone
var _at := 0
var _left: TextureRect
var _right: TextureRect
var _caption: Label
var _scale := 1.0
var _rb := false  # bound on the right: the book turns from right to left


## `pages`: [Image, is a spread] in page order.
func open(pages: Array, right_bound: bool, ui_scale: float) -> void:
	_scale = ui_scale
	_rb = right_bound
	_openings = openings(pages, right_bound)
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0.08, 0.08, 0.1, 0.94)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, roundi(16 * ui_scale))
	add_child(box)
	var book := HBoxContainer.new()
	book.size_flags_vertical = Control.SIZE_EXPAND_FILL
	book.add_theme_constant_override("separation", maxi(1, roundi(2 * ui_scale)))  # the fold, a hairline between the pages
	book.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(book)
	for side in 2:
		var frame := AspectRatioContainer.new()  # each page against the fold
		frame.alignment_horizontal = AspectRatioContainer.ALIGNMENT_END if side == 0 else AspectRatioContainer.ALIGNMENT_BEGIN
		frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		book.add_child(frame)
		var t := TextureRect.new()
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_SCALE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(t)
		if side == 0:
			_left = t
		else:
			_right = t
	var bar := HBoxContainer.new()
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(bar)
	_btn("", "chevron-left", bar, "Book_back", func() -> void: _turn(1 if right_bound else -1))
	_caption = Label.new()
	_caption.custom_minimum_size.x = 220 * ui_scale
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.add_theme_color_override("font_color", Color(0.9, 0.9, 0.92))
	bar.add_child(_caption)
	_btn("", "chevron-right", bar, "Book_next", func() -> void: _turn(-1 if right_bound else 1))
	_btn("Close", "x", bar, "Book_close", close)
	_show()


## The book's openings: the first page alone on the side a book starts on (the right, bound on
## the left), then pairs; a spread takes an opening to itself.
static func openings(pages: Array, right_bound: bool) -> Array:
	var out := []
	var pending: Variant = null  # [image, number] waiting for its facing page
	var first := true
	for k in pages.size():
		var img: Image = pages[k][0]
		if pages[k][1]:
			if pending != null:
				out.append(_pair(pending, null, right_bound))
				pending = null
			out.append([img, null, "Page %d (spread)" % (k + 1)])
			first = false
			continue
		if first:
			out.append(_pair(null, [img, k], right_bound))
			first = false
		elif pending == null:
			pending = [img, k]
		else:
			out.append(_pair(pending, [img, k], right_bound))
			pending = null
	if pending != null:
		out.append(_pair(pending, null, right_bound))
	return out


## An opening from the earlier and the later page, laid as the binding reads them.
static func _pair(earlier: Variant, later: Variant, right_bound: bool) -> Array:
	var nums := PackedStringArray()
	for p: Variant in [earlier, later]:
		if p != null:
			nums.append(str(int(p[1]) + 1))
	var a: Variant = earlier[0] if earlier != null else null
	var b: Variant = later[0] if later != null else null
	var caption := ("Page " if nums.size() == 1 else "Pages ") + "-".join(nums)
	return [b, a, caption] if right_bound else [a, b, caption]


func _show() -> void:
	if _openings.is_empty():
		_caption.text = "No pages"
		return
	var o: Array = _openings[_at]
	var spread: bool = o[1] == null and o[0] != null and String(o[2]).ends_with("(spread)")
	var lone: Image = o[0] if o[0] != null else o[1]  # a page shown on one side keeps the other side's room
	for side: Array in [[_left, o[0]], [_right, o[1]]]:
		var t: TextureRect = side[0]
		var frame := t.get_parent() as AspectRatioContainer
		t.texture = ImageTexture.create_from_image(side[1]) if side[1] != null else null
		t.visible = side[1] != null
		var img: Image = side[1] if side[1] != null else lone
		frame.ratio = float(img.get_width()) / img.get_height()
	(_left.get_parent() as AspectRatioContainer).alignment_horizontal = AspectRatioContainer.ALIGNMENT_CENTER if spread else AspectRatioContainer.ALIGNMENT_END
	_right.get_parent().visible = not spread
	_caption.text = "%s   (%d of %d)" % [o[2], _at + 1, _openings.size()]
	print("PENBOOK %s" % o[2])


func _turn(by: int) -> void:
	_at = clampi(_at + by, 0, _openings.size() - 1)
	_show()


func _btn(text: String, icon_name: String, parent: Control, ui_name: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.icon = UiTheme.icon(icon_name)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(52, 44) * _scale
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		_turn((-1 if e.position.x < size.x * 0.5 else 1) * (-1 if _rb else 1))  # a tap on a side turns that way
	elif e is InputEventKey and e.pressed and e.keycode in [KEY_LEFT, KEY_RIGHT]:
		_turn((-1 if e.keycode == KEY_LEFT else 1) * (-1 if _rb else 1))
	accept_event()

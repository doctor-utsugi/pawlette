class_name FeedbackPanel
extends Control

## Help > Send feedback: a report posted to pawlette.art (see docs/feedback-and-rating.md).
## Only "What happened?" is required; both attachments are off until asked for.

signal closed

const ENDPOINT := "https://pawlette.art/feedback/"
const KINDS := [["bug", "Something is broken", "What happened?", "What you did, what you expected and what you got"],
		["idea", "An idea", "What would you like?", "What it should do, and when you would use it"],
		["question", "A question", "What do you want to know?", "What you are trying to do"]]
const LIMIT := 10 * 1048576  # bytes an attached file may weigh
const MOST_SHOWN := 5  # suggestions

var _names: PackedStringArray
var _shot: Image
var _drawing: PackedByteArray
var _drawing_name := ""
var _scale := 1.0
var _kind := "bug"
var _kind_buttons := {}
var _where: LineEdit
var _suggestions: HFlowContainer
var _question: Label
var _what: TextEdit
var _with_shot: CheckButton
var _with_drawing: CheckButton
var _send: Button
var _notice: Label
var _panel: PanelContainer
var _http: HTTPRequest


## `names`: tools and commands offered as "what is it about". `shot` and `drawing` are what
## the screen and the drawing held when the panel was asked for.
func open(names: PackedStringArray, shot: Image, drawing_name: String, drawing: PackedByteArray, ui_scale: float) -> void:
	_names = names
	_shot = shot
	_drawing_name = drawing_name
	_drawing = drawing
	_scale = ui_scale
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var view := get_viewport_rect().size
	var wide := view.x >= 900 * ui_scale  # narrower clips the three kinds
	var width := minf(880 * ui_scale, view.x - 32 * ui_scale)
	_panel = PanelContainer.new()
	add_child(_panel)
	var root := _column(_panel, 0)
	root.custom_minimum_size.x = width - 32 * ui_scale
	_header(root)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var body: BoxContainer = HBoxContainer.new() if wide else VBoxContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", roundi(24 * ui_scale))
	scroll.add_child(body)
	var left := _column(body, 16)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_form(left, wide)
	var right := _column(body, 10)
	if wide:
		right.custom_minimum_size.x = 270 * ui_scale
	_attachments(right)
	root.add_child(_gap(12))
	_footer(root)
	_pick_kind("bug")
	await get_tree().process_frame
	scroll.custom_minimum_size.y = minf(body.get_combined_minimum_size().y + 40 * ui_scale, view.y - 220 * ui_scale)  # room for suggestions
	await get_tree().process_frame
	UiTheme.place(self, _panel, "dialog")


func _column(into: Control, gap: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", roundi(gap * _scale))
	into.add_child(box)
	return box


func _gap(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = h * _scale
	return c


func _label(into: Control, text: String, variation := "") -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	into.add_child(l)
	return l


func _button(into: Control, text: String, ui_name: String, act: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 42 * _scale
	b.set_meta("ui_name", ui_name)
	b.pressed.connect(act)
	into.add_child(b)
	return b


## The accent filled whatever the state: the one action the panel is for.
func _primary(b: Button) -> void:
	for state: String in ["normal", "hover", "pressed", "disabled"]:
		var skin := StyleBoxFlat.new()
		skin.bg_color = UiTheme.ACCENT if state != "disabled" else Color(UiTheme.ACCENT, 0.45)
		if state in ["hover", "pressed"]:
			skin.bg_color = UiTheme.ACCENT.darkened(0.12)
		skin.set_corner_radius_all(roundi(8 * _scale))
		b.add_theme_stylebox_override(state, skin)
	for colour: String in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
		b.add_theme_color_override(colour, Color.WHITE)


func _card(into: Control) -> VBoxContainer:
	var card := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = Color.WHITE.lerp(UiTheme.DOCK, 0.25)
	skin.border_color = UiTheme.EDGE
	skin.set_border_width_all(maxi(1, roundi(_scale)))
	skin.set_corner_radius_all(roundi(10 * _scale))
	skin.set_content_margin_all(12 * _scale)
	card.add_theme_stylebox_override("panel", skin)
	into.add_child(card)
	return _column(card, 8)


func _header(into: Control) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", roundi(14 * _scale))
	into.add_child(row)
	var mark := PanelContainer.new()
	var skin := StyleBoxFlat.new()
	skin.bg_color = UiTheme.ACCENT
	skin.set_corner_radius_all(roundi(12 * _scale))
	skin.set_content_margin_all(11 * _scale)
	mark.add_theme_stylebox_override("panel", skin)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	var icon := TextureRect.new()
	icon.texture = UiTheme.icon("message-square")
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(24, 24) * _scale
	mark.add_child(icon)
	var words := _column(row, 2)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(words, "Send feedback", "Heading")
	var sub := _label(words, "What broke, or what you are missing. It goes to the people who make Pawlette.", "Caption")
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var shut := _button(row, "", "Feedback_close", close)
	shut.icon = UiTheme.icon("x")
	shut.expand_icon = true
	shut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	shut.custom_minimum_size = Vector2(42, 42) * _scale
	shut.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	into.add_child(_gap(10))
	var line := HSeparator.new()
	into.add_child(line)
	into.add_child(_gap(10))


func _form(into: Control, wide: bool) -> void:
	var kinds := HBoxContainer.new()
	kinds.add_theme_constant_override("separation", roundi(6 * _scale))
	into.add_child(kinds)
	for kind: Array in KINDS:
		var b := _button(kinds, kind[1], "Feedback_kind_" + kind[0], _pick_kind.bind(kind[0]))
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		_kind_buttons[kind[0]] = b
	var about := _column(into, 6)
	_label(about, "What is it about? (optional)")
	_where = LineEdit.new()
	_where.placeholder_text = "A tool or a menu entry, or your own words"
	_where.max_length = 120
	_where.custom_minimum_size.y = 42 * _scale
	_where.set_meta("ui_name", "Feedback_where")
	_where.text_changed.connect(_suggest)
	about.add_child(_where)
	_suggestions = HFlowContainer.new()  # side by side: the box below stays in sight
	_suggestions.add_theme_constant_override("h_separation", roundi(6 * _scale))
	_suggestions.add_theme_constant_override("v_separation", roundi(6 * _scale))
	about.add_child(_suggestions)
	var what := _column(into, 6)
	_question = _label(what, "")
	_what = TextEdit.new()
	_what.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_what.custom_minimum_size.y = (220 if wide else 160) * _scale
	_what.set_meta("ui_name", "Feedback_what")
	_what.text_changed.connect(_ready_to_send)
	what.add_child(_what)


func _attachments(into: Control) -> void:
	_label(into, "Attach")
	var shot := _card(into)
	_with_shot = CheckButton.new()
	_with_shot.text = "Screenshot"
	_with_shot.focus_mode = Control.FOCUS_NONE
	_with_shot.set_meta("ui_name", "Feedback_shot")
	shot.add_child(_with_shot)
	if _shot:
		var small := _shot.duplicate() as Image
		var k := minf(1.0, 480.0 / maxi(small.get_width(), 1))
		small.resize(maxi(1, roundi(small.get_width() * k)), maxi(1, roundi(small.get_height() * k)), Image.INTERPOLATE_LANCZOS)
		var look := TextureRect.new()
		look.texture = ImageTexture.create_from_image(small)
		look.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		look.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		look.custom_minimum_size.y = 130 * _scale
		shot.add_child(look)
	else:
		_with_shot.disabled = true
	var drawing := _card(into)
	_with_drawing = CheckButton.new()
	_with_drawing.text = "This drawing"
	_with_drawing.focus_mode = Control.FOCUS_NONE
	_with_drawing.set_meta("ui_name", "Feedback_drawing")
	drawing.add_child(_with_drawing)
	var fits := not _drawing.is_empty() and _drawing.size() <= LIMIT
	_with_drawing.disabled = not fits
	var told := "No drawing is open" if _drawing.is_empty() else "%s, %s" % [_drawing_name, Plugins.readable_size(_drawing.size())]
	if _drawing.size() > LIMIT:
		told += " (over %s, too large to attach)" % Plugins.readable_size(LIMIT)
	var line := _label(drawing, told, "Caption")
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var also := _label(into, "Also sent: %s. Attachments are kept private." % ", ".join(_facts()), "Caption")
	also.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	also.custom_minimum_size.x = 200 * _scale


func _footer(into: Control) -> void:
	_notice = _label(into, "", "Caption")
	_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_notice.visible = false
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", roundi(10 * _scale))
	into.add_child(row)
	_button(row, "Cancel", "Feedback_cancel", close).custom_minimum_size.x = 100 * _scale
	_send = _button(row, "Send", "Feedback_send", _post)
	_send.custom_minimum_size.x = 130 * _scale
	_primary(_send)


func _facts() -> PackedStringArray:
	var out := PackedStringArray(["Pawlette " + str(ProjectSettings.get_setting("application/config/version", "")),
			(OS.get_name() + " " + OS.get_version()).strip_edges()])
	if OS.has_feature("mobile"):
		out.append(OS.get_model_name())
	return out


func _pick_kind(kind: String) -> void:
	_kind = kind
	for id: String in _kind_buttons:
		_kind_buttons[id].set_pressed_no_signal(id == kind)
	for k: Array in KINDS:
		if k[0] == kind:
			_question.text = k[2]
			_what.placeholder_text = k[3]
	_ready_to_send()


## Names containing what is typed, those that start with it first.
func _suggest(typed: String) -> void:
	for c in _suggestions.get_children():
		c.queue_free()
	var wanted := typed.strip_edges().to_lower()
	if wanted == "":
		return
	var first: Array[String] = []
	var rest: Array[String] = []
	for name in _names:
		var low := name.to_lower()
		if low == wanted:
			return
		if low.begins_with(wanted):
			first.append(name)
		elif low.contains(wanted):
			rest.append(name)
	for name: String in (first + rest).slice(0, MOST_SHOWN):
		var b := _button(_suggestions, name, "Feedback_suggestion", func() -> void:
			_where.text = name
			_where.caret_column = name.length()
			_suggest(name))
		b.custom_minimum_size.y = 34 * _scale


func _ready_to_send() -> void:
	if _send:
		_send.disabled = _what.text.strip_edges() == "" or _http != null


func _say(words: String) -> void:
	_notice.text = words
	_notice.visible = words != ""


func _post() -> void:
	var edge := "pawlette-%d" % Time.get_ticks_usec()
	var form := PackedByteArray()
	var where := _where.text.strip_edges()
	var fields := {"kind": _kind, "where": where, "known": "1" if where in _names else "",
			"what": _what.text.strip_edges(), "platform": OS.get_name().to_lower(),
			"version": str(ProjectSettings.get_setting("application/config/version", "")), "system": ", ".join(_facts())}
	for field: String in fields:
		form.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [edge, field, fields[field]]).to_utf8_buffer())
	if _with_shot.button_pressed:
		_attach(form, edge, "screenshot", "screenshot.png", _shot.save_png_to_buffer())
	if _with_drawing.button_pressed:
		_attach(form, edge, "drawing", "drawing.can", _drawing)
	form.append_array(("--%s--\r\n" % edge).to_utf8_buffer())
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 90.0
	_http.request_completed.connect(_on_reply)
	add_child(_http)
	if _http.request_raw(ENDPOINT, PackedStringArray(["Content-Type: multipart/form-data; boundary=" + edge]), HTTPClient.METHOD_POST, form) != OK:
		_on_reply(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
		return
	_say("Sending...")
	_ready_to_send()


func _attach(form: PackedByteArray, edge: String, field: String, file: String, bytes: PackedByteArray) -> void:
	form.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"; filename=\"%s\"\r\nContent-Type: application/octet-stream\r\n\r\n" % [edge, field, file]).to_utf8_buffer())
	form.append_array(bytes)
	form.append_array("\r\n".to_utf8_buffer())


func _on_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	var reply: Variant = JSON.parse_string(body.get_string_from_utf8())
	print("PENFEEDBACK result=%d code=%d" % [result, code])
	if result == HTTPRequest.RESULT_SUCCESS and code == 200 and reply is Dictionary and reply.get("ok") == true:
		_thank()
		return
	var why: String = str(reply.get("error", "")) if reply is Dictionary else ""
	_say(why if why != "" else "It could not be sent. Check the connection and try again: what you wrote is still here.")
	_ready_to_send()


func _thank() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_panel = PanelContainer.new()
	add_child(_panel)
	var box := _column(_panel, 12)
	box.custom_minimum_size.x = minf(420 * _scale, get_viewport_rect().size.x - 64 * _scale)
	var title := _label(box, "Sent. Thank you", "Heading")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var line := _label(box, "Your report is in the queue to be read.", "Caption")
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_primary(_button(box, "Close", "Feedback_done", close))
	UiTheme.place(self, _panel, "dialog")


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

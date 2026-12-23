class_name StoryPanel
extends Control

## CSP EX's story editor: every text of every page in one list, in page
## order, each to rewrite where it is listed; Apply sets the changed ones
## back on their pages, their style and place left as they were.

signal applied(changes: Array)  # [[page, layer, stroke, new words], ...]
signal closed
signal import_requested  # main picks a text file and hands it to fill_from

var _fields := []  # [page, layer, stroke, TextEdit, the words as they were]


## `texts`: [[page, layer, stroke, words], ...] in page order.
func open(texts: Array, ui_scale: float) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 520 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Story editor"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	# CSP's Find and Replace, over every text listed.
	var find_row := HBoxContainer.new()
	box.add_child(find_row)
	var find := LineEdit.new()
	find.placeholder_text = "Find"
	find.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	find.set_meta("ui_name", "Story_find")
	find_row.add_child(find)
	var repl := LineEdit.new()
	repl.placeholder_text = "Replace with"
	repl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	repl.set_meta("ui_name", "Story_replace")
	find_row.add_child(repl)
	var go := Button.new()
	go.text = "Replace all"
	go.icon = UiTheme.icon("search")
	go.focus_mode = Control.FOCUS_NONE
	go.set_meta("ui_name", "Story_replace_all")
	go.pressed.connect(func() -> void:
		var n := replace_all(find.text, repl.text)
		title.text = "Story editor: %d replaced" % n)
	find_row.add_child(go)
	var scroll := ScrollContainer.new()
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(560.0 * ui_scale, size.y - 220.0 * ui_scale)
	scroll.set_meta("scroll_list", true)
	box.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	if texts.is_empty():
		var none := Label.new()
		none.text = "No text on any page yet: write some with the Text tool"
		none.theme_type_variation = "Caption"
		list.add_child(none)
	var page := -1
	for t: Array in texts:
		if t[0] != page:
			page = t[0]
			var head := Label.new()
			head.text = "PAGE %d" % (page + 1)
			head.theme_type_variation = "Caption"
			list.add_child(head)
		var te := TextEdit.new()
		te.text = t[3]
		te.scroll_fit_content_height = true
		te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		te.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		te.set_meta("ui_name", "Story_%d_%d" % [t[0], _fields.size()])
		list.add_child(te)
		_fields.append([t[0], t[1], t[2], te, t[3]])
	var row := HBoxContainer.new()
	box.add_child(row)
	var apply := Button.new()
	apply.text = "Apply"
	apply.icon = UiTheme.icon("check")
	apply.focus_mode = Control.FOCUS_NONE
	apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	apply.set_meta("ui_name", "Story_apply")
	apply.pressed.connect(func() -> void:
		var changes := []
		for f: Array in _fields:
			var words: String = f[3].text
			if words != f[4] and words.strip_edges() != "":
				changes.append([f[0], f[1], f[2], words])
		applied.emit(changes)
		close())
	row.add_child(apply)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.icon = UiTheme.icon("x")
	cancel.focus_mode = Control.FOCUS_NONE
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.set_meta("ui_name", "Story_cancel")
	cancel.pressed.connect(close)
	row.add_child(cancel)
	var imp := Button.new()
	imp.text = "Import text..."
	imp.icon = UiTheme.icon("import")
	imp.tooltip_text = "A text file's paragraphs (blank lines between them; else its lines) into the texts in order"
	imp.focus_mode = Control.FOCUS_NONE
	imp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	imp.set_meta("ui_name", "Story_import")
	imp.pressed.connect(func() -> void: import_requested.emit())
	box.add_child(imp)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel, "page")


## Every `what` in the texts listed made `with` (Apply sets them); how many were changed.
func replace_all(what: String, with: String) -> int:
	if what == "":
		return 0
	var n := 0
	for f: Array in _fields:
		var te: TextEdit = f[3]
		var count := te.text.count(what)
		if count > 0:
			te.text = te.text.replace(what, with)
			n += count
	return n


## CSP's story import: a script's pieces laid into the texts, first to first; texts past the
## script's end are left as they were. Returns how many were filled.
func fill_from(script: String) -> int:
	var text := script.replace("\r\n", "\n").strip_edges()
	var pieces := PackedStringArray()
	if text.contains("\n\n"):
		for p in text.split("\n\n"):
			if p.strip_edges() != "" and not p.strip_edges().begins_with("## Page "):
				pieces.append(p.strip_edges())
	else:
		for p in text.split("\n"):
			if p.strip_edges() != "":
				pieces.append(p.strip_edges())
	var n := mini(pieces.size(), _fields.size())
	for k in n:
		(_fields[k][3] as TextEdit).text = pieces[k]
	return n


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

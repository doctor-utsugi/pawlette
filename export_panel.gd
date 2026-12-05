class_name ExportPanel
extends Control

## Export the drawing: as a picture (PNG, JPG), with its layers (PSD), or as
## a printable page (PDF).

signal chosen(format: String)
signal area_chosen(area: String)  # a comic page: "trim", "bleed" or "marks"
signal scale_chosen(pct: int)  # pictures and PDF pages at this % of the page's pixels
signal watermark_changed(text: String)
signal icc_toggled(on: bool)
signal preset_kept(name: String)
signal preset_deleted(name: String)
const SCALES := [25, 50, 75, 100]

var _size_label: Label
signal closed


## With a comic page's manuscript: a preview of the page, its trim line and
## safe area drawn on it, what to export (finished, with bleed, with crop
## marks) and the size that comes out.
func open(ui_scale: float, manuscript := {}, page := Vector2.ZERO, thumb: Image = null, area := "trim", scale_pct := 100, out_size := Vector2i.ZERO, watermark := "", presets := [], last_format := "png", embed_icc := true) -> void:
	position = Vector2.ZERO
	size = get_viewport_rect().size
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var panel := PanelContainer.new()
	add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 560 * ui_scale
	panel.add_child(box)
	var title := Label.new()
	title.text = "Export"
	title.theme_type_variation = "Heading"
	box.add_child(title)
	if not manuscript.is_empty():
		var row := HBoxContainer.new()
		box.add_child(row)
		if thumb:
			var pv := TextureRect.new()
			pv.texture = ImageTexture.create_from_image(thumb)
			pv.custom_minimum_size = Vector2(thumb.get_width(), thumb.get_height()) * ui_scale * 0.6
			pv.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pv.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pv.set_meta("ui_name", "Export_preview")
			var lines := _Lines.new()
			lines.page = page
			lines.bleed = manuscript.get("bleed", 0)
			lines.safe = manuscript.get("safe", 0)
			lines.set_anchors_preset(Control.PRESET_FULL_RECT)
			pv.add_child(lines)
			row.add_child(pv)
		var opts := VBoxContainer.new()
		opts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(opts)
		var group := ButtonGroup.new()
		for a in [["Finished size", "trim"], ["With bleed", "bleed"], ["With crop marks", "marks"]]:
			var b := Button.new()
			b.text = a[0]
			b.toggle_mode = true
			b.button_group = group
			b.button_pressed = a[1] == area
			b.focus_mode = Control.FOCUS_NONE
			b.set_meta("ui_name", "Export_area_" + a[1])
			b.pressed.connect(func() -> void: area_chosen.emit(a[1]))
			opts.add_child(b)
	# CSP's output scale, for any drawing, and the size that comes out.
	var scales := HBoxContainer.new()
	box.add_child(scales)
	var scale_group := ButtonGroup.new()
	for pct: int in SCALES:
		var sb := Button.new()
		sb.text = "%d%%" % pct
		sb.toggle_mode = true
		sb.button_group = scale_group
		sb.button_pressed = pct == scale_pct
		sb.focus_mode = Control.FOCUS_NONE
		sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sb.set_meta("ui_name", "Export_scale_%d" % pct)
		sb.pressed.connect(func() -> void: scale_chosen.emit(pct))
		scales.add_child(sb)
	_size_label = Label.new()
	_size_label.theme_type_variation = "Caption"
	box.add_child(_size_label)
	show_size(out_size if out_size != Vector2i.ZERO else Vector2i(page))
	var mark := LineEdit.new()
	mark.text = watermark
	mark.placeholder_text = "Watermark on pictures (empty: none)"
	mark.set_meta("ui_name", "Export_watermark")
	mark.text_changed.connect(func(t: String) -> void: watermark_changed.emit(t.strip_edges()))
	box.add_child(mark)
	var icc := CheckButton.new()
	icc.text = "Embed the sRGB colour profile (PNG, JPG)"
	icc.button_pressed = embed_icc
	icc.focus_mode = Control.FOCUS_NONE
	icc.set_meta("ui_name", "Export_icc")
	icc.toggled.connect(func(on: bool) -> void: icc_toggled.emit(on))
	box.add_child(icc)
	_presets(box, presets, last_format, ui_scale)
	# The formats two to a row: one to a row they ran past the tablet's
	# screen with a comic page's preview above them. Cancel under them, whole.
	var formats := GridContainer.new()
	formats.columns = 2
	formats.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()  # the list scrolls; everything above it and Cancel stay put
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 120 * ui_scale
	scroll.set_meta("ui_name", "Export_list")
	scroll.add_child(formats)
	box.add_child(scroll)
	for f in [["PNG picture", "png"], ["PNG, black and white (threshold)", "png_mono"], ["JPG picture", "jpg"], ["WebP picture (lossless)", "webp"], ["BMP picture", "bmp"], ["TGA picture", "tga"], ["PSD, with layers", "psd"], ["OpenRaster (.ora), with layers", "ora"], ["Clip Studio (.clip), with layers", "clip"], ["Print TIFF, CMYK", "tiff"], ["Print PSD, CMYK (flat)", "psd_cmyk"], ["Print JPG, CMYK", "jpg_cmyk"], ["PDF pages", "pdf"], ["Booklet PDF (2 pages a sheet, folded and stapled)", "booklet"], ["SVG, vector layers", "svg"], ["Each page as a PNG (zipped)", "pages_png"], ["Each page as a JPG (zipped)", "pages_jpg"], ["Webtoon slices (zipped)", "slices"], ["EPUB e-book, Kindle-ready (pages)", "epub"],
			["Timelapse video (AVI)", "avi"]] + ([["Timelapse video (MP4)", "timelapse_mp4"]] if OS.get_name() == "Android" or ffmpeg() != "" else []) + [["Animation GIF", "gif"], ["Animation video (AVI)", "anim"], ["Animation frames (PNG, zipped)", "frames"], ["Animation frames (JPEG, zipped)", "frames_jpg"], ["Animation frames (WebP, zipped)", "frames_webp"], ["Animation GIF, transparent", "gif_clear"], ["Animation sound (WAV)", "wav"], ["Exposure sheet (CSV)", "csv"], ["Every page's text (TXT)", "txt"], ["Timesheet for OpenToonz / Toon Boom (XDTS + cels, zipped)", "xdts"],
			["Animated PNG, transparent (APNG)", "apng"], ["Animated WebP, transparent", "webp_anim"], ["Each layer comp as a PNG (zipped)", "comps"], ["Sprite sheet for games (PNG + JSON, zipped)", "sheet"], ["Each layer as a PNG (zipped)", "layers"]] \
			+ ([["Animation video (MP4)", "mp4"]] if OS.get_name() == "Android" or ffmpeg() != "" else []) + [["Cancel", ""]]:
		var b := Button.new()
		b.text = f[0]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.set_meta("ui_name", "Export_" + (f[1] if f[1] != "" else "cancel"))
		b.icon = UiTheme.icon({"png": "images", "jpg": "images", "psd": "layers", "ora": "layers", "clip": "layers", "tiff": "files", "psd_cmyk": "files", "jpg_cmyk": "files", "pdf": "files", "booklet": "book-open", "svg": "spline", "avi": "film",
				"gif": "film", "anim": "film", "frames": "images", "frames_jpg": "images", "frames_webp": "images", "gif_clear": "film", "wav": "music", "csv": "grid-3x3", "txt": "file-text", "xdts": "grid-3x3", "sheet": "grid-3x3", "apng": "film", "webp_anim": "film", "comps": "layers-2", "epub": "book-open", "layers": "layers", "pages_png": "files", "pages_jpg": "files", "slices": "scan-line", "png_mono": "contrast", "mp4": "film", "timelapse_mp4": "film", "": "x"}.get(f[1], "images"))  # any format without its own: a picture
		b.pressed.connect(func() -> void:
			if f[1] != "":
				chosen.emit(f[1])
			close())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.tooltip_text = f[0]
		(box if f[1] == "" else formats).add_child(b)
	await get_tree().process_frame
	panel.reset_size()
	UiTheme.place(self, panel)


## CSP's export presets: each a tap that exports as it was kept (format, scale, area, watermark);
## the settings as they are now kept under a name, with the last format exported.
func _presets(box: VBoxContainer, presets: Array, last_format: String, ui_scale: float) -> void:
	for p: Dictionary in presets:
		var row := HBoxContainer.new()
		box.add_child(row)
		var b := Button.new()
		b.text = "%s  (%s, %d%%)" % [p["name"], String(p["format"]).to_upper(), p["scale"]]
		b.icon = UiTheme.icon("bookmark")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_meta("ui_name", "Export_preset_" + String(p["name"]).replace(" ", "_"))
		b.pressed.connect(func() -> void:
			chosen.emit("preset:" + p["name"])
			close())
		row.add_child(b)
		var del := Button.new()
		del.icon = UiTheme.icon("trash-2")
		del.tooltip_text = "Delete the preset"
		del.focus_mode = Control.FOCUS_NONE
		del.custom_minimum_size = Vector2(40, 40) * ui_scale
		del.set_meta("ui_name", "Export_preset_delete_" + String(p["name"]).replace(" ", "_"))
		del.pressed.connect(func() -> void:
			preset_deleted.emit(p["name"])
			row.queue_free())
		row.add_child(del)
	var keep_row := HBoxContainer.new()
	box.add_child(keep_row)
	var field := LineEdit.new()
	field.placeholder_text = "Preset name: these settings, as %s" % last_format.to_upper()
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	field.set_meta("ui_name", "Export_preset_name")
	keep_row.add_child(field)
	var keep := Button.new()
	keep.text = "Keep preset"
	keep.icon = UiTheme.icon("bookmark-plus")
	keep.focus_mode = Control.FOCUS_NONE
	keep.set_meta("ui_name", "Export_preset_keep")
	keep.pressed.connect(func() -> void:
		var name := field.text.strip_edges()
		if name != "":
			preset_kept.emit(name)
			close())
	keep_row.add_child(keep)


static var _ffmpeg := "?"


## ffmpeg on a desktop (MP4 is written with it there; Android has its own
## encoder): its path, or "" when it is not installed.
static func ffmpeg() -> String:
	if _ffmpeg == "?":
		_ffmpeg = ""
		if OS.get_name() != "Android":
			var out := []
			var finder := "where" if OS.get_name() == "Windows" else "which"
			if OS.execute(finder, ["ffmpeg"], out) == 0 and not out.is_empty():
				_ffmpeg = String(out[0]).strip_edges().split("\n")[0].strip_edges()
	return _ffmpeg


func close() -> void:
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()


## What a picture export comes out at (main works it out: area and scale).
func show_size(out: Vector2i) -> void:
	_size_label.text = "Pictures: %d x %d px" % [out.x, out.y]


## The trim line and safe area drawn over the page's preview.
class _Lines extends Control:
	var page := Vector2.ONE
	var bleed := 0.0
	var safe := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var k := minf(size.x / page.x, size.y / page.y)
		var origin := (size - page * k) * 0.5
		var trim := Rect2(origin + Vector2.ONE * bleed * k, (page - Vector2.ONE * bleed * 2.0) * k)
		draw_rect(trim, Color(0.2, 0.4, 0.9, 0.9), false, 1.5)
		draw_rect(trim.grow(-safe * k), Color(0.2, 0.4, 0.9, 0.5), false, 1.0)

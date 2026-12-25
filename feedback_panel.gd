class_name FeedbackPanel
extends Control

## Help > Send feedback (F9): a report posted to pawlette.art (see docs/feedback-and-rating.md), filed
## in a private repository. Words or a voice note; the last minutes' steps go with it to be replayed.

signal closed

const ENDPOINT := "https://pawlette.art/feedback/"
const KINDS := [["bug", "Something is broken", "What happened?", "What you did, what you expected and what you got"],
		["idea", "An idea", "What would you like?", "What it should do, and when you would use it"],
		["question", "A question", "What do you want to know?", "What you are trying to do"]]
const LIMIT := 10 * 1048576  # bytes an attached file may weigh
const MOST_SHOWN := 5  # suggestions
const VOICE_MOST_S := 180
const VOICE_RATE := 16000  # mono, plenty for a voice: three minutes stay under LIMIT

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
var tester_code := ""  # sent with the report: the server labels it with the tester's name
var _steps := ""  # what was done in the last minutes (main's _recent_steps)
var _pen_rec := ""  # the pen's samples over them, in PenInput.replay's format
var _pick_file := Callable()  # main's file picker: _pick_file.call(callback(path))
var _with_steps: CheckButton
var _file_name := ""
var _file := PackedByteArray()
var _file_line: Label
var _file_clear: Button
var _voice: PackedByteArray  # a WAV, once recorded
var _voice_button: Button
var _voice_line: Label
var _voice_clear: Button
var _mic: AudioStreamPlayer
var _record: AudioEffectRecord
var _bus := -1
var _record_began := 0
var _capture: AudioEffectCapture  # the microphone's level while recording, for the wave
var _levels := PackedFloat32Array()  # the wave's bars, 0..1: live while recording, then the whole note
var _wave: Control
var _play: Button
var _player: AudioStreamPlayer
const WAVE_BARS := 64


## `names`: tools and commands offered as "what is it about". `shot` and `drawing` are what
## the screen and the drawing held when the panel was asked for.
func open(names: PackedStringArray, shot: Image, drawing_name: String, drawing: PackedByteArray, ui_scale: float,
		steps := "", pen_rec := "", pick_file := Callable()) -> void:
	_steps = steps
	_pen_rec = pen_rec
	_pick_file = pick_file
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
	scroll.scroll_hint_mode = ScrollContainer.SCROLL_HINT_MODE_ALL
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
	var voice := _card(into)
	var voice_row := HBoxContainer.new()
	voice.add_child(voice_row)
	_voice_button = _button(voice_row, "Record a voice note", "Feedback_voice", _toggle_voice)
	_voice_button.icon = UiTheme.icon("mic")
	_voice_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_play = _button(voice_row, "", "Feedback_voice_play", _toggle_play)
	_play.icon = UiTheme.icon("play")
	_play.tooltip_text = "Listen to the voice note"
	_play.visible = false
	_voice_clear = _button(voice_row, "", "Feedback_voice_clear", _clear_voice)
	_voice_clear.icon = UiTheme.icon("trash-2")
	_voice_clear.visible = false
	_wave = Control.new()
	_wave.custom_minimum_size.y = 40 * _scale
	_wave.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_wave.visible = false
	_wave.draw.connect(_draw_wave)
	voice.add_child(_wave)
	_voice_line = _label(voice, "Say it instead of typing it, up to %d minutes" % (VOICE_MOST_S / 60), "Caption")
	_voice_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var file := _card(into)
	var file_row := HBoxContainer.new()
	file.add_child(file_row)
	var add := _button(file_row, "Add a file...", "Feedback_file", _add_file)
	add.icon = UiTheme.icon("paperclip")
	add.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add.disabled = not _pick_file.is_valid()
	_file_clear = _button(file_row, "", "Feedback_file_clear", _clear_file)
	_file_clear.icon = UiTheme.icon("trash-2")
	_file_clear.visible = false
	_file_line = _label(file, "A picture, a brush, a file that does not open: up to %s" % Plugins.readable_size(LIMIT), "Caption")
	_file_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var steps := _card(into)
	_with_steps = CheckButton.new()
	_with_steps.text = "What I did just before"
	_with_steps.focus_mode = Control.FOCUS_NONE
	_with_steps.set_meta("ui_name", "Feedback_steps")
	_with_steps.button_pressed = _steps != "" or _pen_rec != ""
	_with_steps.disabled = not _with_steps.button_pressed
	steps.add_child(_with_steps)
	var steps_line := _label(steps, "The last few minutes' commands and pen strokes, so it can be played back as it happened. Not the drawing itself.", "Caption")
	steps_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
		_send.disabled = (_what.text.strip_edges() == "" and _voice.is_empty()) or _http != null or _record_began > 0


func _add_file() -> void:
	_pick_file.call(func(path: String) -> void:
		var bytes := FileAccess.get_file_as_bytes(path)
		if bytes.is_empty() or bytes.size() > LIMIT:
			_file_line.text = "%s is %s: too large to attach (%s at most)" % [path.get_file(), Plugins.readable_size(bytes.size()), Plugins.readable_size(LIMIT)] \
					if not bytes.is_empty() else "%s could not be read" % path.get_file()
			return
		_file = bytes
		_file_name = _shown_name(path)
		_file_line.text = "%s, %s" % [_file_name, Plugins.readable_size(bytes.size())]
		_file_clear.visible = true)


## A picked file's own name: Android hands over a content:// URI that only numbers it.
func _shown_name(path: String) -> String:
	if OS.get_name() == "Android" and path.begins_with("content://"):
		var tool: JavaClass = JavaClassWrapper.wrap("com.godot.game.FileTool")
		var told: String = tool.displayName(path) if tool else ""
		if told != "":
			return told
	return path.uri_decode().get_file()


func _clear_file() -> void:
	_file = PackedByteArray()
	_file_name = ""
	_file_line.text = "No file"
	_file_clear.visible = false


func _toggle_voice() -> void:
	if _record_began > 0:
		_stop_voice()
		return
	if OS.get_name() == "Android" and not "android.permission.RECORD_AUDIO" in OS.get_granted_permissions():
		OS.request_permission("android.permission.RECORD_AUDIO")
		_voice_line.text = "Allow the microphone, then press Record again"
		return
	if _bus < 0:
		_bus = AudioServer.bus_count
		AudioServer.add_bus(_bus)
		AudioServer.set_bus_name(_bus, "FeedbackVoice")
		AudioServer.set_bus_mute(_bus, true)  # heard by the recorder only, not played back
		_record = AudioEffectRecord.new()
		AudioServer.add_bus_effect(_bus, _record)
		_capture = AudioEffectCapture.new()
		AudioServer.add_bus_effect(_bus, _capture)
		_mic = AudioStreamPlayer.new()
		_mic.stream = AudioStreamMicrophone.new()
		_mic.bus = "FeedbackVoice"
		add_child(_mic)
	_stop_play()
	_capture.clear_buffer()
	_levels = PackedFloat32Array()
	_wave.visible = true
	_play.visible = false
	_mic.play()
	_record.set_recording_active(true)
	_record_began = Time.get_ticks_msec()
	_voice_button.text = "Stop"
	_voice_button.icon = UiTheme.icon("square")
	_voice_clear.visible = false
	_ready_to_send()


func _stop_voice() -> void:
	_record.set_recording_active(false)
	_mic.stop()
	var seconds := (Time.get_ticks_msec() - _record_began) / 1000.0
	_record_began = 0
	_voice = _mono_wav(_record.get_recording())
	var noise := _is_noise(_voice)
	if noise:
		_voice = PackedByteArray()
	_voice_button.text = "Record again"
	_voice_button.icon = UiTheme.icon("mic")
	_voice_clear.visible = not _voice.is_empty()
	_play.visible = not _voice.is_empty()
	_levels = _wav_levels(_voice)
	_wave.visible = not _voice.is_empty()
	_wave.queue_redraw()
	_voice_line.text = "Voice note, %d:%02d" % [int(seconds) / 60, int(seconds) % 60] if not _voice.is_empty() \
			else "The microphone sent only noise: choose another input in the system's sound settings" if noise \
			else "Nothing was heard: check the microphone"
	_ready_to_send()


func _clear_voice() -> void:
	_stop_play()
	_voice = PackedByteArray()
	_voice_clear.visible = false
	_play.visible = false
	_wave.visible = false
	_voice_button.text = "Record a voice note"
	_voice_line.text = "Say it instead of typing it, up to %d minutes" % (VOICE_MOST_S / 60)
	_ready_to_send()


func _process(_delta: float) -> void:
	if _record_began > 0:
		var s := (Time.get_ticks_msec() - _record_began) / 1000
		_voice_line.text = "Recording %d:%02d" % [s / 60, s % 60]
		var n := _capture.get_frames_available()
		if n > 0:
			var peak := 0.0
			for f in _capture.get_buffer(n):
				peak = maxf(peak, maxf(absf(f.x), absf(f.y)))
			_levels.append(sqrt(clampf(peak, 0.0, 1.0)))  # rooted, so a quiet voice still shows
			if _levels.size() > WAVE_BARS:
				_levels = _levels.slice(_levels.size() - WAVE_BARS)
			_wave.queue_redraw()
		if s >= VOICE_MOST_S:
			_stop_voice()
	elif _player and _player.playing:
		_wave.queue_redraw()


## The wave: a bar per level, centred; while the note plays, what has been heard is lit.
func _draw_wave() -> void:
	var count := WAVE_BARS
	var step := _wave.size.x / count
	var heard := -1.0
	if _player and _player.playing and _player.stream:
		heard = _player.get_playback_position() / maxf(_player.stream.get_length(), 0.01)
	var mid := _wave.size.y * 0.5
	var start := count - _levels.size() if _record_began > 0 else 0  # live: the newest at the right
	for i in _levels.size():
		var x := (start + i) * step + step * 0.5
		var h := maxf(2.0 * _scale, _levels[i] * _wave.size.y * 0.9)
		var lit := _record_began > 0 or (heard >= 0.0 and float(i) / _levels.size() <= heard)
		var c := UiTheme.ACCENT if lit or heard < 0.0 else Color(UiTheme.ACCENT, 0.35)
		_wave.draw_line(Vector2(x, mid - h * 0.5), Vector2(x, mid + h * 0.5), c, maxf(2.0, step * 0.55))


## The whole note's levels, WAVE_BARS of them, for the wave after recording.
func _wav_levels(wav: PackedByteArray) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var count := (wav.size() - 44) / 2
	if count <= 0:
		return out
	var per := maxi(1, count / WAVE_BARS)
	for b in WAVE_BARS:
		var peak := 0
		for i in range(b * per, mini(count, (b + 1) * per), 8):
			peak = maxi(peak, absi(wav.decode_s16(44 + i * 2)))
		out.append(sqrt(peak / 32768.0))
	return out


func _toggle_play() -> void:
	if _player and _player.playing:
		_stop_play()
		return
	if _voice.size() <= 44:
		return
	if _player == null:
		_player = AudioStreamPlayer.new()
		_player.finished.connect(_stop_play)
		add_child(_player)
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = _voice.decode_u32(24)
	stream.stereo = false
	stream.data = _voice.slice(44)
	_player.stream = stream
	_player.play()
	_play.icon = UiTheme.icon("pause")
	_play.tooltip_text = "Stop listening"


func _stop_play() -> void:
	if _player:
		_player.stop()
	if _play:
		_play.icon = UiTheme.icon("play")
		_play.tooltip_text = "Listen to the voice note"
	if _wave:
		_wave.queue_redraw()


## The recording (16-bit, stereo at the mix rate) as a mono WAV at VOICE_RATE.
func _mono_wav(rec: AudioStreamWAV) -> PackedByteArray:
	if rec == null or rec.data.is_empty() or rec.format != AudioStreamWAV.FORMAT_16_BITS:
		return PackedByteArray()
	var src := rec.data
	var channels := 2 if rec.stereo else 1
	var step := maxf(1.0, float(rec.mix_rate) / VOICE_RATE)
	var frames := src.size() / (2 * channels)
	var count := int(frames / step)
	var pcm := PackedByteArray()
	pcm.resize(count * 2)
	for i in count:
		var at := int(i * step) * 2 * channels
		var v := src.decode_s16(at) if channels == 1 else (src.decode_s16(at) + src.decode_s16(at + 2)) / 2
		pcm.encode_s16(i * 2, v)
	var rate := int(rec.mix_rate / step)
	var head := PackedByteArray()
	head.resize(44)
	head.encode_u32(0, 0x46464952)  # "RIFF"
	head.encode_u32(4, 36 + pcm.size())
	head.encode_u32(8, 0x45564157)  # "WAVE"
	head.encode_u32(12, 0x20746d66)  # "fmt "
	head.encode_u32(16, 16)
	head.encode_u16(20, 1)
	head.encode_u16(22, 1)
	head.encode_u32(24, rate)
	head.encode_u32(28, rate * 2)
	head.encode_u16(32, 2)
	head.encode_u16(34, 16)
	head.encode_u32(36, 0x61746164)  # "data"
	head.encode_u32(40, pcm.size())
	return head + pcm


## A recording pinned to the loudest level most of the time: a microphone sending static, not a voice.
func _is_noise(wav: PackedByteArray) -> bool:
	var count := (wav.size() - 44) / 2
	if count <= 0:
		return false
	var pinned := 0
	for i in range(0, count, 4):
		if absi(wav.decode_s16(44 + i * 2)) >= 32700:
			pinned += 1
	return pinned * 4 > count / 5


func _say(words: String) -> void:
	_notice.text = words
	_notice.visible = words != ""


func _post() -> void:
	var edge := "pawlette-%d" % Time.get_ticks_usec()
	var form := PackedByteArray()
	var where := _where.text.strip_edges()
	var fields := {"kind": _kind, "where": where, "known": "1" if where in _names else "",
			"what": _what.text.strip_edges() if _what.text.strip_edges() != "" else "(voice note)", "platform": OS.get_name().to_lower(),
			"version": str(ProjectSettings.get_setting("application/config/version", "")), "system": ", ".join(_facts()), "tester": tester_code}
	for field: String in fields:
		form.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [edge, field, fields[field]]).to_utf8_buffer())
	if _with_shot.button_pressed:
		var shot := _shot
		if maxi(shot.get_width(), shot.get_height()) > SHOT_MAX:  # a tablet's full screen was megabytes
			shot = _shot.duplicate() as Image
			var k := float(SHOT_MAX) / maxi(shot.get_width(), shot.get_height())
			shot.resize(maxi(1, roundi(shot.get_width() * k)), maxi(1, roundi(shot.get_height() * k)), Image.INTERPOLATE_BILINEAR)
		_attach(form, edge, "screenshot", "screenshot.png", shot.save_png_to_buffer())
	if _with_drawing.button_pressed:
		_attach(form, edge, "drawing", "drawing.paw", _drawing)
	if not _voice.is_empty():
		_attach(form, edge, "voice", "voice.wav", _voice)
	if not _file.is_empty():
		_attach(form, edge, "file", _file_name, _file)
	if _with_steps.button_pressed:
		_attach(form, edge, "steps", "steps.txt", _tail(_steps, TEXT_MAX))
		if _pen_rec != "":
			_attach(form, edge, "pen", "pen.rec", _tail(_pen_rec, TEXT_MAX))
	form.append_array(("--%s--\r\n" % edge).to_utf8_buffer())
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 60.0 + form.size() / 25000.0  # a slow connection still gets a big drawing through
	_http.request_completed.connect(_on_reply)
	add_child(_http)
	if _http.request_raw(ENDPOINT, PackedStringArray(["Content-Type: multipart/form-data; boundary=" + edge]), HTTPClient.METHOD_POST, form) != OK:
		_on_reply(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())
		return
	_say("Sending...")
	_ready_to_send()


const SHOT_MAX := 1600  # the screenshot's longest side, in px
const TEXT_MAX := 512 * 1024  # steps and pen samples: the newest part, in bytes


## The end of `text`, at most `most` bytes: the steps that led to the report are the last ones.
static func _tail(text: String, most: int) -> PackedByteArray:
	var bytes := text.to_utf8_buffer()
	if bytes.size() <= most:
		return bytes
	var cut := bytes.slice(bytes.size() - most).get_string_from_utf8()
	return cut.substr(cut.find("\n") + 1).to_utf8_buffer()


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
	if _record_began > 0:
		_record.set_recording_active(false)
	if _bus >= 0 and _bus < AudioServer.bus_count and AudioServer.get_bus_name(_bus) == "FeedbackVoice":
		AudioServer.remove_bus(_bus)
	closed.emit()
	queue_free()


func _gui_input(_e: InputEvent) -> void:
	accept_event()

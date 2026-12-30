class_name UiTheme
extends RefCounted

## Pawlette's look: dark panels that recede so the page stands out, flat
## rounded buttons, one blue accent for what is on. Built in code, scaled to
## the screen's density.
##
## The screen is docked, as a tablet painting app's should be: panels sit
## flush against the window's edges ("Dock"), what opens over them takes a
## dock's place ("Sheet") or the whole work area ("Page"), and nothing floats
## over the page with a margin round it. Buttons carry Lucide icons
## (icons/ui), tinted here by state.

## A pearl interface, as Clip Studio Paint's simple mode: warm off-white
## surfaces, a hairline where they meet, ink-dark text with a hint of the
## logo's navy, and the logo's blue as the one accent, for what is on and
## what is chosen. The desk round the page is a quiet grey, a step darker
## than the panels, so the page stands out and its colours read true.
static var PANEL := Color("#f7f5f1fa")
## Extra height (dp) for buttons' padding: 0 compact, 4 standard, 8 large (Settings > Interface > Controls).
static var control_extra := 0.0
static var BUTTON := Color("#e9e6e0")
static var HOVER := Color("#ddd9d1")
static var ACCENT := Color("#3d6cf0")  # the logo's blue
static var ACCENT_SOFT := Color("#3d6cf033")  # a wash of it, for what is chosen but not pressed
static var SLIDER_FILL := Color("#bfd0fa")  # a slider's filled part: light enough for dark text over it
static var TEXT := Color("#1d2030")
static var DIM := Color("#7b8094")
static var DOCK := Color("#f3f1ec")  # docked panels and pills: pearl
static var INSET := Color("#e8e5df")  # a section folded open inside a dock; fields
static var EDGE := Color("#d3cec5")  # the hairline where surfaces meet
static var DESK := Color("#c7c9d0")  # round the page: a cool grey, darker than the panels

## The themes to pick from (Settings > Interface): each made from a base
## colour, an accent and whether it is dark; Pearl is the one above, as it
## was designed. The rest are derived (theme_colors) so every one keeps
## the same steps between surfaces and readable text.
const THEMES := [
	["Pearl", "#f3f1ec", "#3d6cf0", false],
	["Sakura", "#f7eef0", "#d9668a", false],
	["Mint", "#edf5f0", "#2f9e7a", false],
	["Lavender", "#f1eef7", "#7b61d6", false],
	["Peach", "#f8efe8", "#e0794b", false],
	["Sky", "#edf3f8", "#2f84d0", false],
	["Sand", "#f4efe4", "#b0802f", false],
	["Sage", "#eef2ea", "#6a8f4e", false],
	["Lemon", "#f7f5e6", "#c9a21a", false],
	["Coral", "#f8eeec", "#e05a4f", false],
	["Lilac", "#f4eef5", "#b05fbf", false],
	["Paper", "#f4f4f2", "#55595f", false],
	["Midnight", "#1e2230", "#6f9bff", true],
	["Graphite", "#26272b", "#8ab4f8", true],
	["Nord", "#2e3440", "#88c0d0", true],
	["Plum", "#2a2131", "#c48ef0", true],
	["Forest", "#1f2a24", "#6fcf97", true],
	["Mocha", "#2b2420", "#e0a96d", true],
	["Ocean", "#16252e", "#4fc3d9", true],
	["Ember", "#2a2222", "#ff8a65", true],
]
static var dark := false  # the theme in use is a dark one


## The theme's colours, by THEMES' name: Pearl as designed, the rest from
## their base and accent.
static func theme_colors(name: String) -> Dictionary:
	var entry: Array = THEMES[0]
	for t: Array in THEMES:
		if t[0] == name:
			entry = t
	if entry[0] == "Pearl":
		return {"panel": Color("#f7f5f1fa"), "button": Color("#e9e6e0"), "hover": Color("#ddd9d1"), "accent": Color("#3d6cf0"),
				"slider_fill": Color("#bfd0fa"), "text": Color("#1d2030"), "dim": Color("#7b8094"), "dock": Color("#f3f1ec"),
				"inset": Color("#e8e5df"), "edge": Color("#d3cec5"), "desk": Color("#c7c9d0"), "dark": false}
	var base := Color(entry[1])
	var accent := Color(entry[2])
	var is_dark: bool = entry[3]
	if is_dark:
		# The accent a little deeper: it is what pressed buttons are filled
		# with, under white text and icons.
		return {"panel": Color(base.lightened(0.03), 0.98), "button": base.lightened(0.09), "hover": base.lightened(0.16), "accent": accent.darkened(0.25),
				"slider_fill": accent.lerp(base, 0.55), "text": Color("#e9e7f0"), "dim": Color("#9b9db0"), "dock": base,
				"inset": base.lightened(0.06), "edge": base.lightened(0.2), "desk": base.darkened(0.35), "dark": true}
	return {"panel": Color(base.lightened(0.25), 0.98), "button": base.darkened(0.045), "hover": base.darkened(0.09), "accent": accent,
			"slider_fill": accent.lerp(Color.WHITE, 0.68), "text": Color("#1d2030").lerp(accent.darkened(0.7), 0.15), "dim": Color("#7b8094"),
			"dock": base, "inset": base.darkened(0.05), "edge": base.darkened(0.14), "desk": base.darkened(0.2).lerp(Color("#c7c9d0"), 0.5), "dark": false}


## The colours above set to a theme's; before build(), as the app starts.
static func use_theme(name: String) -> void:
	var c := theme_colors(name)
	PANEL = c["panel"]
	BUTTON = c["button"]
	HOVER = c["hover"]
	ACCENT = c["accent"]
	ACCENT_SOFT = Color(c["accent"], 0.2)
	SLIDER_FILL = c["slider_fill"]
	TEXT = c["text"]
	DIM = c["dim"]
	DOCK = c["dock"]
	INSET = c["inset"]
	EDGE = c["edge"]
	DESK = c["desk"]
	dark = c["dark"]
	_badged.clear()  # badged icons are drawn in the theme's colours

const FONT := "res://fonts/Inter.ttf"  # Inter (OFL), a variable font; see fonts/OFL.txt
const NARROW_FONT := "res://fonts/IBMPlexSansCondensed-Medium.ttf"  # IBM Plex Sans Condensed (OFL), see fonts/OFL-IBMPlex.txt

static var _narrow: Font


## A condensed face for names in tight rows (the sub tool lists), so a long
## name takes less of the row from what sits beside it.
static func narrow() -> Font:
	if _narrow == null and ResourceLoader.exists(NARROW_FONT):
		_narrow = load(NARROW_FONT)
	return _narrow

## Where sheets and pages go, set by the canvas's layout: the right dock's
## rect, and the whole work area under the top bar.
static var sheet_rect := Rect2()
static var page_rect := Rect2()
## Above 0 (the desktop layout), a page opens as a window at this scale, not over the work area.
static var window_scale := 0.0
const WINDOW := Vector2(1000, 740)  # dp, such a window at least, room allowing

const BACKDROP := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec3 sum = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE * 6.0, 2.5).rgb;
		}
	}
	COLOR = vec4(sum / 9.0 * 0.62, 1.0);
}"""
## The same blur from the full-size copy: under ANGLE the reduced ones come out black.
const BACKDROP_ANGLE := """shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, filter_linear;
void fragment() {
	vec3 sum = vec3(0.0);
	for (int x = -3; x <= 3; x++) {
		for (int y = -3; y <= 3; y++) {
			sum += textureLod(screen, SCREEN_UV + vec2(float(x), float(y)) * SCREEN_PIXEL_SIZE * 2.5, 0.0).rgb;
		}
	}
	COLOR = vec4(sum / 49.0 * 0.62, 1.0);
}"""


## Behind a window, what cannot be pressed meanwhile: blurred and dimmed.
static func backdrop(root: Control) -> void:
	if root.has_node("Backdrop"):
		return
	var copy := BackBufferCopy.new()  # the screen as it is under this window, others included
	copy.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	var veil := ColorRect.new()
	veil.name = "Backdrop"
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader := Shader.new()
	shader.code = BACKDROP_ANGLE if RenderingServer.get_video_adapter_name().begins_with("ANGLE") else BACKDROP
	var blur := ShaderMaterial.new()
	blur.shader = shader
	veil.material = blur
	root.add_child(copy)
	root.add_child(veil)
	root.move_child(copy, 0)
	root.move_child(veil, 1)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Follow the window when it changes size after opening (a maximised window settling).
	if root.position == Vector2.ZERO and root.size == root.get_viewport_rect().size:
		root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var was := [root.size]
		root.resized.connect(func() -> void:
			for c in root.get_children():
				if c is Control and c.anchor_right == 0.0 and ((was[0] - c.size) * 0.5).round().distance_to(c.position) < 2.0:
					c.position = ((root.size - c.size) * 0.5).max(Vector2.ZERO).round()  # it was centred: keep it so
			was[0] = root.size)


const DESKTOP_TEXT := 1.35  # a monitor is read from farther than a tablet
## The Android look: on a phone or tablet, or on a computer started with `-- --android`
## (the "Pawlette Android" launcher, to see the tablet layout there).
static var android_look := OS.has_feature("mobile") or OS.get_cmdline_user_args().has("--android")
static var text_scale := 1.0  # the letters' size over the interface's: set before build()


static func font_px(pt: float, scale: float) -> int:
	return roundi(pt * scale * text_scale)


static func build(scale: float) -> Theme:
	var t := Theme.new()
	# Inter, firm enough to read on the pearl panels: a medium-heavy weight
	# for everything, bold for headings and captions.
	# On a phone or tablet the docks are narrow and every word in them
	# counts: IBM Plex Sans Condensed instead, its headings emboldened (the
	# face has the one weight here).
	if android_look and narrow():
		var body := FontVariation.new()
		body.base_font = narrow()
		t.default_font = body
		var strong := FontVariation.new()
		strong.base_font = narrow()
		strong.variation_embolden = 0.7
		_heading_styles(t, strong, scale)
	elif ResourceLoader.exists(FONT):
		var base: FontFile = load(FONT)
		var body := FontVariation.new()
		body.base_font = base
		body.variation_opentype = {"wght": 560}
		t.default_font = body
		var strong := FontVariation.new()
		strong.base_font = base
		strong.variation_opentype = {"wght": 720}
		_heading_styles(t, strong, scale)
	if t.default_font:  # kana, kanji and full-width marks the Latin faces lack (the special characters, Japanese text)
		var cjk: Array[Font] = [load(Fonts.BUNDLED["mochiy_pop"])]
		t.default_font.fallbacks = cjk
	t.default_font_size = font_px(12, scale)  # CSP's palettes read small: about 12-13 pt
	return _build_rest(t, scale)


static func _heading_styles(t: Theme, strong: Font, scale: float) -> void:
	t.set_type_variation("Heading", "Label")
	t.set_font("font", "Heading", strong)
	t.set_font_size("font_size", "Heading", font_px(17, scale))
	t.set_color("font_color", "Heading", TEXT)
	t.set_type_variation("Caption", "Label")
	t.set_font("font", "Caption", strong)
	t.set_font_size("font_size", "Caption", font_px(10, scale))
	t.set_color("font_color", "Caption", DIM)


static func _build_rest(t: Theme, scale: float) -> Theme:
	var radius := roundi(6 * scale)
	var pad := 6.0 * scale  # dense as CSP's palettes
	var extra := control_extra * scale

	var normal := _box(BUTTON, radius, pad, extra)
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", _box(HOVER, radius, pad, extra))
	t.set_stylebox("pressed", "Button", _box(ACCENT, radius, pad, extra))
	t.set_stylebox("hover_pressed", "Button", _box(ACCENT.lightened(0.1), radius, pad, extra))
	t.set_stylebox("disabled", "Button", _box(BUTTON.darkened(0.3), radius, pad, extra))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	for state in ["font_color", "font_hover_color", "font_focus_color"]:
		t.set_color(state, "Button", TEXT)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", DIM)
	# A switch that is on turns only the switch accent: its row's dark words stay readable.
	for state: Array in [["pressed", "normal"], ["hover_pressed", "hover"]]:
		t.set_stylebox(state[0], "CheckButton", t.get_stylebox(state[1], "Button"))
	for state: String in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, "CheckButton", TEXT)
	t.set_color("button_checked_color", "CheckButton", ACCENT)

	t.set_stylebox("panel", "PanelContainer", _box(PANEL, roundi(10 * scale), 8.0 * scale))
	# Docked panels and what takes their place: square, flush, a hairline
	# on the side that faces the page.
	t.set_type_variation("Dock", "PanelContainer")
	t.set_stylebox("panel", "Dock", _dock(DOCK, scale))
	_dialog_styles(t, scale)
	t.set_type_variation("Inset", "PanelContainer")
	t.set_stylebox("panel", "Inset", _box(INSET, roundi(6 * scale), 6.0 * scale))
	# The compact interface's floating pieces, as CSP's simple mode has them:
	# pills over the page with a soft shadow; flat buttons inside them; round
	# buttons on their own.
	var pill := _box(DOCK, roundi(22 * scale), 6.0 * scale)
	pill.shadow_color = Color(0.1, 0.12, 0.25, 0.16)
	pill.shadow_size = roundi(8 * scale)
	pill.shadow_offset = Vector2(0, 2 * scale)
	pill.border_color = EDGE
	pill.set_border_width_all(maxi(1, roundi(scale)))
	t.set_type_variation("Pill", "PanelContainer")
	t.set_stylebox("panel", "Pill", pill)
	# The tool column's buttons: the controls setting sets their height itself, so no extra padding.
	t.set_type_variation("RailButton", "Button")
	t.set_stylebox("normal", "RailButton", _box(BUTTON, radius, pad))
	t.set_stylebox("hover", "RailButton", _box(HOVER, radius, pad))
	t.set_stylebox("pressed", "RailButton", _box(ACCENT, radius, pad))
	t.set_stylebox("hover_pressed", "RailButton", _box(ACCENT.lightened(0.1), radius, pad))
	t.set_type_variation("PillButton", "Button")
	t.set_stylebox("normal", "PillButton", _box(Color(0, 0, 0, 0), roundi(14 * scale), pad, extra))
	t.set_stylebox("hover", "PillButton", _box(HOVER, roundi(14 * scale), pad, extra))
	t.set_stylebox("pressed", "PillButton", _box(ACCENT, roundi(14 * scale), pad, extra))
	t.set_stylebox("hover_pressed", "PillButton", _box(ACCENT.lightened(0.1), roundi(14 * scale), pad, extra))
	t.set_type_variation("RoundButton", "Button")
	var round := _box(DOCK, roundi(26 * scale), pad)
	round.shadow_color = Color(0.1, 0.12, 0.25, 0.16)
	round.shadow_size = roundi(6 * scale)
	round.border_color = EDGE
	round.set_border_width_all(maxi(1, roundi(scale)))
	t.set_stylebox("normal", "RoundButton", round)
	var round_hover := round.duplicate()
	round_hover.bg_color = HOVER
	t.set_stylebox("hover", "RoundButton", round_hover)
	var round_on := round.duplicate()
	round_on.bg_color = ACCENT
	t.set_stylebox("pressed", "RoundButton", round_on)
	# Icons: no wider than the type is tall, tinted like the text.
	t.set_constant("icon_max_width", "Button", roundi(22 * scale))
	t.set_constant("h_separation", "Button", roundi(8 * scale))
	for state in ["icon_normal_color", "icon_hover_color", "icon_focus_color"]:
		t.set_color(state, "Button", TEXT)
	t.set_color("icon_pressed_color", "Button", Color.WHITE)
	t.set_color("icon_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("icon_disabled_color", "Button", DIM)
	t.set_color("font_color", "Label", TEXT)
	t.set_constant("separation", "HBoxContainer", roundi(4 * scale))
	t.set_constant("separation", "VBoxContainer", roundi(4 * scale))
	t.set_constant("h_separation", "GridContainer", roundi(4 * scale))
	t.set_constant("v_separation", "GridContainer", roundi(4 * scale))

	var track := _box(BUTTON, roundi(3 * scale), 0.0)
	track.content_margin_top = 3.0 * scale
	track.content_margin_bottom = 3.0 * scale
	t.set_stylebox("slider", "HSlider", track)
	var fill := _box(ACCENT, roundi(3 * scale), 0.0)
	fill.content_margin_top = 3.0 * scale
	fill.content_margin_bottom = 3.0 * scale
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)

	# Fields: sunk into the dock, the accent round the one being typed in.
	var field := _box(INSET, radius, pad)
	field.border_color = EDGE
	field.set_border_width_all(maxi(1, roundi(scale)))
	var field_on := field.duplicate()
	field_on.border_color = ACCENT
	for type in ["LineEdit", "TextEdit"]:
		t.set_stylebox("normal", type, field)
		t.set_stylebox("focus", type, field_on)
		t.set_stylebox("read_only", type, field)
		t.set_color("font_color", type, TEXT)
		t.set_color("font_placeholder_color", type, DIM)
		t.set_color("caret_color", type, ACCENT)
		t.set_color("selection_color", type, ACCENT_SOFT)
	# A dropdown: a field showing the value in use, a chevron at its end (Dropdown draws it).
	t.set_type_variation(Dropdown.FIELD, "Button")
	for state: Array in [["normal", INSET, EDGE], ["hover", INSET, DIM], ["pressed", INSET, ACCENT],
			["hover_pressed", INSET, ACCENT], ["disabled", Color(INSET, 0.5), EDGE]]:
		var box := _box(state[1], radius, pad, extra)
		box.border_color = state[2]
		box.set_border_width_all(maxi(1, roundi(scale)))
		box.content_margin_right = pad + Dropdown.CHEVRON * scale + 4.0 * scale
		t.set_stylebox(state[0], Dropdown.FIELD, box)
	for state in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(state, Dropdown.FIELD, TEXT)
	for state in ["icon_pressed_color", "icon_hover_pressed_color"]:
		t.set_color(state, Dropdown.FIELD, TEXT)
	# Scroll bars: thin, a pill to grab, dark enough to see on the pearl
	# docks (a light one there read as nothing: what was below went unseen),
	# on a faint lane that shows how far it runs.
	for type in ["VScrollBar", "HScrollBar"]:
		var lane := StyleBoxFlat.new()
		lane.bg_color = Color(DIM, 0.12)
		lane.set_corner_radius_all(roundi(4 * scale))
		var grab := _box(Color(DIM, 0.7), roundi(4 * scale), 0.0)
		grab.content_margin_left = 3.5 * scale
		grab.content_margin_right = 3.5 * scale
		grab.content_margin_top = 3.5 * scale
		grab.content_margin_bottom = 3.5 * scale
		t.set_stylebox("scroll", type, lane)
		t.set_stylebox("grabber", type, grab)
		t.set_stylebox("grabber_highlight", type, _box(DIM, roundi(4 * scale), 3.0 * scale))
		t.set_stylebox("grabber_pressed", type, _box(ACCENT, roundi(4 * scale), 3.0 * scale))
	# The shade a scrolling list shows at an edge more lies past.
	t.set_color("scroll_hint_vertical_color", "ScrollContainer", Color(TEXT, 0.28))
	t.set_color("scroll_hint_horizontal_color", "ScrollContainer", Color(TEXT, 0.28))
	# Tooltips (desktop) and menus: the dock's colours, a hairline round.
	var tip := _box(INSET, radius, pad)
	tip.border_color = EDGE
	tip.set_border_width_all(maxi(1, roundi(scale)))
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	var menu := _dock(DOCK, scale)
	t.set_stylebox("panel", "PopupMenu", menu)
	t.set_stylebox("hover", "PopupMenu", _box(ACCENT, radius, pad))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_color("font_accelerator_color", "PopupMenu", DIM)
	# Check boxes in the text's colour: Godot's own are grey squares on light.
	for pair in [["checked", "square-check"], ["unchecked", "square"], ["radio_checked", "circle-dot"], ["radio_unchecked", "circle"]]:
		var box := tinted(pair[1], TEXT, roundi(16 * scale))
		if box:
			t.set_icon(pair[0], "PopupMenu", box)
	t.set_stylebox("separator", "PopupMenu", _line(EDGE, scale))
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		t.set_stylebox(state, "MenuBar", _box(HOVER if state in ["hover", "pressed", "hover_pressed"] else Color(0, 0, 0, 0), radius, pad))
	# Dark text in every state: Godot's own hover and pressed colours are near
	# white, unreadable on the light hover.
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "MenuBar", TEXT)
	t.set_color("font_disabled_color", "MenuBar", DIM)

	return t


## The strip behind the desktop's menu bar: the dock's pearl with a hairline
## under it, not Godot's default dark panel.
static func menu_strip(scale: float) -> StyleBoxFlat:
	var strip := _box(DOCK, 0, 0.0)
	strip.border_color = EDGE
	strip.border_width_bottom = maxi(1, roundi(scale))
	return strip


static func _line(color: Color, scale: float) -> StyleBoxLine:
	var l := StyleBoxLine.new()
	l.color = color
	l.thickness = maxi(1, roundi(scale))
	return l


const DANGER := Color("#d64550")


## A question's window and its buttons: the answer expected, filled; one that throws work away, in red.
static func _dialog_styles(t: Theme, scale: float) -> void:
	var win := _box(Color(DOCK, 1.0), roundi(14 * scale), 0.0)
	win.set_content_margin_all(22.0 * scale)
	win.border_color = EDGE
	win.set_border_width_all(maxi(1, roundi(scale)))
	win.shadow_color = Color(0, 0, 0, 0.28)
	win.shadow_size = roundi(24 * scale)
	win.shadow_offset = Vector2(0, 8 * scale)
	t.set_type_variation("Dialog", "PanelContainer")
	t.set_stylebox("panel", "Dialog", win)
	for v in [["DialogButton", BUTTON, HOVER, TEXT], ["PrimaryButton", ACCENT, ACCENT.lightened(0.12), Color.WHITE],
			["DangerButton", Color(DANGER, 0.1), Color(DANGER, 0.2), DANGER], ["DangerPrimaryButton", DANGER, DANGER.lightened(0.12), Color.WHITE]]:
		t.set_type_variation(v[0], "Button")
		for state in [["normal", v[1]], ["hover", v[2]], ["pressed", v[2]], ["hover_pressed", v[2]]]:
			var box := _box(state[1], roundi(8 * scale), 0.0)
			box.content_margin_left = 16.0 * scale
			box.content_margin_right = 16.0 * scale
			t.set_stylebox(state[0], v[0], box)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			t.set_color(state, v[0], v[3])


## `extra`: height added to a button's padding for bigger controls (px, split above and below).
static func _box(color: Color, radius: int, pad: float, extra := 0.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.content_margin_left = pad
	b.content_margin_right = pad
	b.content_margin_top = pad * 0.6 + extra * 0.5
	b.content_margin_bottom = pad * 0.6 + extra * 0.5
	return b


static func _dock(color: Color, scale: float) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.border_color = EDGE
	b.set_border_width_all(maxi(1, roundi(scale)))
	b.content_margin_left = 8.0 * scale
	b.content_margin_right = 8.0 * scale
	b.content_margin_top = 8.0 * scale
	b.content_margin_bottom = 8.0 * scale
	return b


## Lays an opened panel into its place: `panel` (inside `root`, a modal
## covering the window) takes the right dock's place ("sheet") or the whole
## work area ("page"). A tap outside a sheet closes it, as a tap outside a
## menu does.
## One section of a side dock as a card of its own, so that no section runs into the next.
## The fill of a section's bar, in both side panels: a step off the dock's own.
static func bar_color() -> Color:
	return DOCK.lightened(0.09) if dark else DOCK.darkened(0.07)


## A dock section's title: dark words, not a small grey caption.
static func dock_head(b: Button) -> void:
	b.theme_type_variation = ""
	b.flat = true
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "icon_normal_color", "icon_hover_color", "icon_pressed_color"]:
		b.add_theme_color_override(state, TEXT)


## Moves a placed panel up or down off `point` (where the user was just tapping), so a
## tap too many does not land on one of its buttons. A negative point leaves it.
static func keep_clear(panel: Control, point: Vector2, margin: float) -> void:
	if point.x < 0.0 or not panel.get_rect().grow(margin).has_point(point):
		return
	var above := point.y - margin - panel.size.y
	var view := panel.get_viewport_rect().size
	panel.position.y = roundf(above if above >= 8.0 else minf(point.y + margin, view.y - panel.size.y))


static func place(root: Control, panel: Control, how := "sheet") -> void:
	if how == "sheet" and root.get_window() != root.get_tree().root:
		how = "dialog"  # the docks a sheet lines up with are in the main window
	if how in ["dialog", "question"]:
		# A question to answer before going on: centred on the window at its
		# own size, the rest dimmed behind it (not docked beside the page).
		panel.theme_type_variation = "Dialog"
		panel.custom_minimum_size = Vector2.ZERO
		panel.reset_size()
		var view := root.get_viewport_rect().size
		panel.size = panel.get_combined_minimum_size().min(view)
		panel.position = ((view - panel.size) * 0.5).round()
		if how == "dialog":
			backdrop(root)
		else:
			var dim := ColorRect.new()
			dim.color = Color(0, 0, 0, 0.35)
			dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(dim)
			root.move_child(dim, 0)
			dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		return
	if how == "page" and window_scale > 0.0:
		for c in root.get_children():
			if c is ColorRect:
				c.color.a = 0.0  # a page's own dim gives way to the backdrop
		panel.theme_type_variation = "Dialog"
		panel.custom_minimum_size = Vector2.ZERO
		panel.reset_size()
		var view := root.get_viewport_rect().size
		var margin := Vector2(48, 48) * window_scale
		panel.size = panel.get_combined_minimum_size().max((WINDOW * window_scale).min(view - margin))
		panel.position = ((view - panel.size) * 0.5).max(Vector2.ZERO).round()
		backdrop(root)
		return
	var r := sheet_rect if how == "sheet" else page_rect
	if r.size == Vector2.ZERO:
		r = root.get_viewport_rect()
	panel.theme_type_variation = "Dock"
	panel.custom_minimum_size = Vector2.ZERO
	# A sheet keeps to the right edge, as wide as the dock or as its content needs.
	var w := r.size.x if how == "page" else maxf(r.size.x, panel.get_combined_minimum_size().x)
	panel.custom_minimum_size = Vector2(w, r.size.y)
	var left := r.get_center().x < root.get_viewport_rect().size.x * 0.5  # a left-handed layout docks on the left: grow rightwards
	panel.position = Vector2(maxf(0.0, r.position.x if left else r.end.x - w), r.position.y)
	panel.size = panel.custom_minimum_size
	for c in root.get_children():
		if c is ColorRect:
			c.color.a = 0.0  # nothing dims: the sheet sits beside the page, not over it
	if how == "sheet" and not root.gui_input.is_connected(_outside.bind(root, panel)):
		root.gui_input.connect(_outside.bind(root, panel))


static func _outside(e: InputEvent, root: Control, panel: Control) -> void:
	var pressed: bool = (e is InputEventMouseButton or e is InputEventScreenTouch) and e.pressed
	if pressed and not panel.get_global_rect().has_point(e.position) and root.has_method("close"):
		root.close()


static var _badged := {}
static var _tinted := {}


## An icon in a colour, at a size (px): for places that draw icons as they
## are (popup menus), where the white glyphs would not show on light.
static func tinted(name: String, color: Color, side: int) -> Texture2D:
	var key := "%s|%s|%d" % [name, color.to_html(), side]
	if _tinted.has(key):
		return _tinted[key]
	var base := icon(name)
	if base == null:
		return null
	var img := base.get_image()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(side, side, Image.INTERPOLATE_LANCZOS)
	for y in side:
		for x in side:
			var a := img.get_pixel(x, y).a
			img.set_pixel(x, y, Color(color, a * color.a))
	var tex := ImageTexture.create_from_image(img)
	_tinted[key] = tex
	return tex


## An icon by name; "kind+" is that icon with a plus on its lower right (a
## new layer of that kind), made once.
static func icon(name: String) -> Texture2D:
	if name.ends_with("+"):
		return _with_plus(name.trim_suffix("+"))
	var path := "res://icons/ui/%s.png" % name
	return load(path) if ResourceLoader.exists(path) else null


## The icon a little smaller towards the top left, a plus on its lower
## right with a clear ring cut round it so it reads over the drawing.
static func _with_plus(base: String) -> Texture2D:
	if _badged.has(base):
		return _badged[base]
	var a := icon(base)
	var p := icon("plus")
	if a == null or p == null:
		return a
	var size := 96
	var out := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var glyph := a.get_image()
	glyph.convert(Image.FORMAT_RGBA8)
	glyph.resize(78, 78, Image.INTERPOLATE_LANCZOS)
	out.blend_rect(glyph, Rect2i(0, 0, 78, 78), Vector2i(0, 0))
	var plus := p.get_image()
	plus.convert(Image.FORMAT_RGBA8)
	plus.resize(52, 52, Image.INTERPOLATE_LANCZOS)
	var at := Vector2i(size - 52, size - 52)
	var centre := Vector2(at) + Vector2(26, 26)
	for y in range(at.y - 6, size):
		for x in range(at.x - 6, size):
			if Vector2(x + 0.5, y + 0.5).distance_to(centre) < 30.0:
				out.set_pixel(x, y, Color(0, 0, 0, 0))  # the ring: the plus stands clear of the glyph
	out.blend_rect(plus, Rect2i(0, 0, 52, 52), at)
	out.generate_mipmaps()
	var tex := ImageTexture.create_from_image(out)
	_badged[base] = tex
	return tex

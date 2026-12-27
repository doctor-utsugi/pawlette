class_name Settings
extends RefCounted

## The app's preferences, in user://settings.cfg: read at start, written on
## every change. Keyboard shortcuts, the pen's side button and finger taps
## are bindings to named actions (see main.gd's ACTIONS).

const PATH := "user://settings.cfg"

const DEFAULTS := {
	"rate": {"day": "", "days": 0, "saves": 0, "asks": 0, "after": 0},  # see rate_prompt.gd
	"interface": {
		"keys_asked": false,  # the first launch asked which app's keys to use (KeysWelcome)
		"tester_code": "",  # a tester's code (pawlette.art/feedback/tester.php): the feedback button shows
		"tester_name": "",
		"tester_spot": Vector2(-1, -1),  # where the tester dragged the feedback button, as a share of the window
		"launches": 0,  # how many times the app has started: the desktop asks for support every SUPPORT_EVERY
		"support_never": false,  # "Don't show this again" on that ask
		"recent_materials": [],  # [name, path, category] of the materials last used, newest first
		"theme": "Pearl",  # the app's colours: a name from UiTheme.THEMES
		"pose_pull": true,  # a joint dragged on a 3D figure pulls the limb and body after it (PoseView.follow)
		"left_handed": false,  # tools on the right, layers and colours on the left
		"show_hud": false,
		"cycle_widget": true,  # a key with several actions shows them as it goes through them
		"ui_scale": 1.0,  # on top of the screen's density and UI_BASE_SCALE: 1 is the interface's normal size
		"text_scale": 1.0,  # the letters alone; 1 is already larger on a desktop (UiTheme.DESKTOP_TEXT)
		"ui_scale_rebased": false,  # ui_scale saved before UI_BASE_SCALE existed has been converted
		"control_size": "standard",  # buttons and rows: "compact" (31 dp), "standard" (40) or "large" (48); applies on restart
		"ui_mode": "studio",  # "compact" (CSP's simple mode) or "studio" (docked panels)
		# CSP's simple mode, tool for tool, and the ruler.
		"compact_tools": ["pen", "pencil_tool", "brush_tool", "eraser", "select", "marquee", "fill", "shape", "text", "eyedropper"],
		"compact_buttons": ["tool_help", "fit", "flip_view"],  # the compact shell's round buttons at the top left (Export is in the menu)
		"compact_hide": [],  # compact parts put away: "layers", "size", "opacity", "options", "fast" (the Fast palette)
		"compact_main_at": "top_left",  # undo, redo and the round buttons: "top_left", "top_right" or "bottom_left"
		"compact_undo_apart": false,  # undo and redo in a pill of their own, at the bottom left, out of the main buttons
		"compact_options_at": "beside",  # the tool's own buttons: "beside" the main ones, at the "top_centre" or "under_tools"
		"compact_sliders_at": "bottom",  # size and opacity: "bottom", "top" or "beside_tools" (upright)
		"compact_layers_side": "right",  # the layer column: "right" or "left" (the tools take the other side)
		"compact_layers_thumbs": "medium",  # its thumbnails: "small", "medium" or "large"
		"compact_layers_drawer": true,  # the column opens out into the drawer; off, it stays a column of thumbnails
		"compact_spots": {},  # parts moved by hand on the screen: part -> [x, y] as shares of the window
		"radial_menu": ["undo", "redo", "pen", "eraser", "eyedropper", "fill", "flip_view", "fit"],  # clockwise from the top
		"remote": false,  # the phone remote (remote_control.gd), off until turned on
		"remote_buttons": ["undo", "redo", "pen", "eraser", "select", "fill", "eyedropper", "size_down", "size_up", "swap_colors",
				"transparent_color", "zoom_in", "zoom_out", "fit", "flip_view", "toggle_panels", "save"],
		# CSP's command bar, in the studio top bar. Clear layer left it (10 Oct 2026): its eraser
		# icon read as the eraser tool, and it wipes the layer.
		"command_bar": ["save", "gallery", "moodboard", "export", "select_all", "deselect", "flip_view"],
		"moodboard_effect": "grow",  # how canvas and moodboard change places: grow (from the button), cards, flip
		"moodboard_window": false,  # on a desktop the board opens in a window of its own, the canvas staying up
		"moodboard_rect": [],  # that window's place: x, y, width, height
		"moodboard_time": 0.2,  # seconds the change takes; 0: at once
		"moodboard_hold": 0.3,  # seconds: the Moodboard button or key held this long shows the board only while held
		"menu_quick": ["settings", "shortcuts", "save", "gallery", "export", "adjust_pressure"],  # the top of the menu, six at most
		"quick_access": ["undo", "redo", "add_layer", "duplicate_layer", "merge_down", "clear_layer", "flip_view", "fill"],
		"auto_actions": {},  # name: the action names it runs, in order (see QuickDock)
		"animations": true,  # the side docks slide in and out
		"show_tools": true,  # the tool dock; put away from the top bar for room to draw
		"show_layers": true,  # the layer and colour dock
		"hidden_sections": [],  # tool option sections put away, as "Tool/Section"
		"color_folded": false,  # the colour area showing only the two colours
		"color_split": 0.0,  # no longer read: the grip only shows or folds the wheel (color_wheel)
		"color_wheel": false,  # folded: more brushes show; the grip unfolds it
		"eraser": "Hard",  # the eraser picked from its list, by name
		"brush": "",  # the brush in use, by name
		"tools_width": 0.0,  # the tools side's width as dragged (0: as wide as it needs)
		"layers_width": 0.0,  # the layer dock's, likewise  # the share of the tools side the colours take, as dragged (0: as the layout fits)
		"layout": "auto",  # "tablet", "desktop" (menu bar, docked panels) or "auto": desktop off mobile
		"panel_layout": {},  # where each panel module sits: the columns, floating, hidden (see panels.gd)
		"workspaces": {},  # CSP's workspaces the user kept: name -> the interface keys and folded sections (see main.gd's WORKSPACE_KEYS)
		"workspace": "",  # the one last brought back or saved, shown picked
		"dock_order": [],  # the right dock's sections, by key, as the user arranged them
		"dock_folds": {},  # key -> whether that section is open
		"key_presets": {},  # the user's own key sets: name -> chord -> action (see ShortcutsPanel)
	},
	# CSP's modifier key settings: what a press does with a key held, for
	# every tool ("none", "eyedropper", "select", "pick_layer", "eraser").
	"modifiers": {
		"alt": "eyedropper",
		"ctrl": "select",
		"ctrl_shift": "pick_layer",
		"ctrl_alt": "resize_brush",  # CSP's: a sideways drag sizes the brush
		"alt_shift": "none",
		"shift": "none",
	},
	# The shadow and light steps on the colour in use (ShadeStep).
	"shade": {
		"step": 0.07,
		"hue": 8.0,
		"saturation": 0.04,
		"shadow_hue": 265.0,
		"light_hue": 60.0,
	},
	"pen": {
		"layer_color": true,  # each layer keeps the colours and opacity last used on it
		"layer_brush": true,  # and the brush and its size
		"colouring_clip": false,  # the colouring brush trimmed at lines (its "Lines:" menu); off, it paints freely
		"prediction": true,
		"kind_brushes": {},  # the pen's tools (main.PEN_KINDS): the last brush each one used
		"front_ink": false,  # experimental, Android: the wet stroke drawn in the front buffer
		"palm_rejection": true,  # fingers leave the page alone while the pen draws
		"stab_mode_smooth": false,  # the move from the old default ("average") to "smooth" done once
		"stab_mode": "follow",  # the stabilizer: "follow" (the line's end settles behind the pen), "smooth" (CSP's lag, measured), "average" or "string"
		"finger_gestures": true,  # pan, pinch and turn with two fingers
		"turn_lock": false,
		"smart_shape": true,  # CSP 5.0's Smart Shape: a stroke held still at its end becomes a line, ellipse or polygon
		"eraser_pass_t": false,  # true: the vector eraser "up to crossing" goes past a line that only ends on it (a T); CSP stops there
		"pressure_curve": "0,0;1,1;",  # the pen's own: reported pressure in, pressure the brushes get out (see PressurePanel)
		"pressure_floor": 0.0,  # the least pressure that inks: below it the line is as thin as it goes
		"pressure_smooth": 0.0,  # pressure eased from sample to sample, 0 (off) to 1
		"speed_stab": false,
		"tablet_driver": "",
		"pressure_offered": false,  # the first desktop pen stroke offered the pressure adjustment  # the system's tablet API (Windows: "winink" or "wintab"); "" leaves Godot's
		"mouse_taper": true,  # CSP 4.0: lines from a mouse or finger thin at their start and end
		"smart_smoothing": 0,  # CSP's smart smoothing once the pen lifts: 0 off, 1 light, 2 medium, 3 strong (corners kept)  # CSP's stabilization adjusted by speed: fast lines steadied less
		"vector_magnet": false,  # CSP's snap to vector: a line's ends join lines they end near
	},
	"canvas": {
		"page_width": 2480,  # for new documents, in pixels (A4 at 300 dpi)
		"page_height": 3508,
		"selection_step": 8,
		"page_rulers": false,  # CSP's rulers on the canvas edges, to drag guides out of
		"snap_guides": true,
		"spread_view": false,  # CSP's two pages side by side: the facing page shown beside the one open
		"grid_spacing": 100.0,  # View > Grid: px between lines
		"grid_major": 4,  # a stronger line every this many
		"snap_grid": false,
		"snap_objects": true,  # CSP 4.0: a moved selection lines up with the other items, the page and the panels
		"eyedrop_layer": false,  # the eyedropper reads the current layer's own colour, not what the canvas shows
		"cursor": "outline_cross",  # the brush cursor: its outline and a cross, the outline, the cross, or a dot
		"desk_color": "",  # round the page: "" the theme's grey, else a colour (html)
		"fill_skip_balloons": true,  # the bucket's reference leaves out balloon and text layers (CSP 4.0)
		"loupe_offset": 60.0,  # how far above the pen the eyedropper's magnifier shows (more for a finger)
		"zoom_min": 0.05,  # how far out and in the view goes
		"zoom_max": 16.0,
		"extract_presets": [],  # line and tone extraction settings kept by name
		"snap_reach": 1.0,  # how near counts for snapping, as a share of the usual distances
		"point_size": 6.0,  # control points' size on screen (CSP 4.0's handle size preference)
		"navigator_frame": true,  # the navigator outlines what the canvas shows
		"auto_scroll": true,  # a line drawn into the canvas's edge scrolls the page (CSP)
		"pixel_zoom": true,  # past 100% the page's own pixels show (CSP); off, vector layers are drawn again sharp
		"eyedrop_hold": false,  # a pen held still while drawing picks the colour under it
		"eyedrop_skip": 0,  # what the eyedropper leaves out (bits: 1 draft layers, 2 text, 4 the paper, 8 locked layers)
		"eyedrop_area": 1,  # px a side the eyedropper averages (CSP's 1, 3, 5 or 9)
		"transform_interpolation": 1,
		"mesh_cells": 3,  # the mesh transform's grid, a side (CSP: up to 20)
		"liquify_aa": true,  # liquify blends pixels smoothly; off, it moves them whole (pixel art)
		"proof_intent": 1,  # the CMYK proof's ICC rendering intent: 0 perceptual, 1 relative, 2 saturation, 3 absolute
		"mask_color": "#8c40e699",  # how a shown mask area is tinted (CSP's mask area colour and opacity)
		"frame_gutter": 40.0,  # the gap a panel cut leaves, kept between sessions
		"grid_offset": Vector2.ZERO,  # where the grid starts, in page px  # how transformed pixels are resampled: 0 nearest, 1 bilinear, 2 bicubic
		"unit": "px",  # what lengths are shown in: "px", "mm", "cm", "in", "pt" or "Q" (CSP's unit of length)
		"tone_density": 0.3,  # a new tone from the selection: how dark (CSP's density), 0.1 to 0.8
		"onion_colors": "red_blue",  # the frames before / after, tinted (see main.gd's ONION_PAIRS)
		"onion_opacity": 0.3,  # the nearest frame's; those further fade from it
		"onion_range": 1,  # what the onion button last set either side, 1 to 3
		"stack_cache": true,  # the layers under and over the one drawn on composited into one picture each
		"play_all": false,  # CSP's play all frames (none skipped, slower if need be) rather than in real time
		"onion_before": 1,  # CSP's onion skin settings: cels shown before and after, apart
		"onion_after": 1,
		"onion_step": 0.6,  # each cel further away this much fainter than the one nearer
		"onion_mode": "color",  # CSP's colour mode: "color" (tinted), "half" (its own colours half tinted) or "mono" (grey)
	},
	"updates": {
		"skipped": "",  # the version the user asked not to be told about again
		"channel": "stable",  # or "nightly": the builds of main too (update_check.gd)
	},
	"files": {
		"gif_plays": 0,  # CSP's GIF loop count: how many times an exported GIF plays (0: forever)
		"autosave_delay": 2.0,
		"recent_boards": [],  # moodboards opened lately, newest first: their paths
		"undo_steps": 100,  # how many steps back history goes (CSP's number of undo levels)
		"backup_every": 120.0,
		"timelapse_small": false,  # CSP's "prioritize file size": 720 px high, a lower bitrate
		"timelapse_seconds": 10,  # how long a timelapse video runs (CSP's timelapse length)
		"export_scale": 100,  # pictures and PDF pages exported at this % of the page's pixels
		"export_area": "trim",  # a comic page exported: "trim" (finished size), "bleed", or "marks" (with crop marks)  # seconds between recovery copies while the drawing changes
		"embed_icc": true,  # PNG and JPG exports carry an sRGB profile (CSP's embed colour profile)
		"watermark": "",
		"export_presets": [],  # CSP's export presets: {name, format, scale, area, watermark}
		"export_dir": "",  # the folder the last export went to (Android's in-app place picker)
		"last_export": "png",  # the format a new preset keeps  # text stamped in a corner of exported pictures; "" for none
		"sync": false,  # two-way with sync_folder, see Sync
		"sync_folder": "",  # "" is Documents/Pawlette
		"places": [],  # the gallery's folders besides its own: {"path", "name", "dav"?}
		"dav_servers": [],  # {"url", "user", "id"}; passwords in Dav.KEYS
		"save_place": "",  # where new drawings go: a place's path, "" for the gallery's own
		"gallery_at": "",  # the folder the gallery last showed
		"recent": [],  # the drawings last opened or saved, newest first
	},
	"pose": {
		"library": {},  # the user's 3D poses: name -> {joint: Quaternion}
		"folded": ["light", "scene", "look"],  # the 3D panel's blocks put away
		# The 3D galleries' starred entries, "kind:id" (body, hand, anim, props, models, mine).
		# Until the user stars or unstars one: some of the app's own figures and poses.
		"favorites": ["models:free_man", "models:free_woman", "models:free_anime_man", "models:free_anime_woman", "models:free_chibi",
				"body:free_callharvey3d_sittingdefault", "body:free_callharvey3d_sittingnatural", "body:free_callharvey3d_sittinglegscrossed",
				"body:free_callharvey3d_lotus", "body:free_wolgade_sit_on_ground_01", "body:free_elvs_yoga_star_pose_1",
				"body:free_callharvey3d_archer_square_stance", "body:free_joachip_tennis_serve", "body:free_henny_cyclist_normal",
				"body:free_culturalibre_floating"],
		"mine": [],  # the user's own poses for PoseForge's figures: {id, name, set, bones, png (base64 thumbnail)}
	},
	# The user's own brushes, as Brush.to_dict() writes them.
	"brushes": {
		"custom": [],
		"erasers": [],  # the user's own erasers
		"eraser_tweaks": {},  # title -> {min_size, curve}: the built-in erasers' pressure as the user set it
		"edits": {},  # a built-in brush's title -> the settings the user changed in it (the rest follows the preset)
	},
	"text": {
		"favourite_fonts": [],  # font ids starred in the font list (FontPanel)
		"recent_fonts": [],  # the last five fonts chosen, newest first
	},
	"gradient": {
		"sets": {},  # name: [[0..1, Color], ...], the user's own gradient sets (GradientSetPanel)
	},
	"brush": {
		"sizes": [1, 2, 3, 5, 8, 12, 16, 24, 32, 48, 64, 96, 128, 200],  # the brush size palette (QuickDock)
	},
	# The user's own colours, kept across documents.
	"colors": {
		"custom": [],  # of Color
		"quick": [],  # the quick swatches, of Color; empty: the default twelve
		"sets": {},  # name: Array of Color, read from .gpl, .aco and .cls files
		"set": "",  # the set showing under the wheel: "" is the user's own (custom)
	},
	# Key chord (as Godot writes it, "Ctrl+Z") -> action.
	"keys": {
		# As Clip Studio Paint's defaults, where the action is the same.
		# Edit.
		"Ctrl+Z": "undo",
		"Ctrl+Shift+Z": "redo",
		"Ctrl+Y": "redo",
		"K": "moodboard",  # tap switches canvas and moodboard, held shows it while held (free in every key set)
		"Ctrl+C": "copy",
		"Ctrl+X": "cut",
		"Ctrl+V": "paste",
		"Ctrl+J": "duplicate",
		"Delete": "delete",
		"Backspace": "clear_pixels",
		"Ctrl+T": "transform_pixels",
		"Alt+Delete": "fill_selection",
		"Shift+Delete": "delete_outside",
		"Ctrl+Alt+C": "canvas_size",
		# Selection.
		"Ctrl+A": "select_all",
		"Ctrl+D": "deselect",
		"Ctrl+Shift+D": "reselect",
		"Ctrl+Shift+I": "invert_selection",
		# Tools.
		"P": "pen,pencil_tool",  # CSP's: a press more goes to the next tool on the key
		"B": "brush_tool,airbrush_tool,decoration_tool",
		"J": "airbrush_tool",
		"V": "select",
		"O": "select",
		"E": "eraser",
		"G": "fill",
		"U": "shape",
		"Shift+U": "ruler",
		"T": "text",
		"F": "frame",
		"M": "marquee",
		"I": "eyedropper",
		"Q": "palette",
		"Shift+Q": "radial_menu",
		# Colour and brush.
		"X": "swap_colors",
		"C": "transparent_color",
		"BracketRight": "size_up",
		"BracketLeft": "size_down",
		"Ctrl+BracketRight": "opacity_up",
		"Ctrl+BracketLeft": "opacity_down",
		# View.
		"Ctrl+Equal": "zoom_in",
		"Ctrl+Minus": "zoom_out",
		"Ctrl+0": "fit",
		"Ctrl+Alt+0": "actual",
		"Ctrl+1": "actual",
		"Ctrl+2": "zoom_200",
		"H": "flip_view",
		"R": "rotate_right",
		"Shift+R": "rotate_left",
		"Tab": "toggle_panels",
		"Ctrl+R": "page_rulers",
		"Ctrl+Apostrophe": "grid",
		"F11": "fullscreen",
		# Layers.
		"Ctrl+Shift+N": "add_layer",
		"Ctrl+Shift+Alt+N": "add_raster_layer",
		"Ctrl+G": "new_folder",
		"Ctrl+E": "merge_down",
		"Ctrl+Shift+E": "merge_visible_new",
		# Pages and animation.
		"PageDown": "next_page",
		"PageUp": "prev_page",
		"Period": "next_frame",
		"Comma": "prev_frame",
		"Ctrl+Alt+F": "add_frame",
		"Ctrl+Enter": "play",
		# Files and the app.
		"Ctrl+S": "save",
		"Ctrl+O": "gallery",
		"Ctrl+N": "new_page",
		"Ctrl+Tab": "tab_next",  # CSP's: the open drawings' tabs in turn
		"Ctrl+Shift+Tab": "tab_prev",
		"Ctrl+W": "tab_close",
		"Ctrl+Alt+E": "export",
		"Ctrl+P": "print",
		"Ctrl+Shift+S": "sync",
		"Ctrl+Comma": "settings",
		"Ctrl+Q": "quit",
		"F1": "manual",
		"F9": "feedback",
		# Clip Studio's second chords, on keys that were free.
		"Ctrl+Shift+V": "paste_here",
		"Ctrl+Shift+G": "ungroup_folder",
		"Ctrl+Alt+G": "clip_layer",
		"Shift+F7": "invert_selection",
		"Shift+Backspace": "delete_outside",
		"Alt+Backspace": "fill_selection",
		"Ctrl+K": "settings",
		"F2": "cut",
		"F3": "copy",
		"F4": "paste",
	},
	# What the pen's side button and finger taps do.
	"gestures": {
		"side_button": "palette",
		"side_button_2": "eyedropper",  # the pen's other button
		"two_finger_tap": "undo",
		"three_finger_tap": "redo",
		"four_finger_tap": "fit",
	},
}

signal changed(section: String, key: String)

var _cfg := ConfigFile.new()
var _path: String


func _init(path := PATH) -> void:
	_path = path
	SafeCfg.load(_cfg, _path)  # a missing file just means defaults
	_migrate()


## Values kept in the file that were only ever the defaults of their day,
## brought up to today's, in the file itself and in the workspaces kept: the
## compact tools (Text out on 4 Oct 2026, CSP's simple mode on 10 Oct, the ruler out on 11 Oct, the mixer
## out and back on 27 Nov) and buttons.
func _migrate() -> void:
	var old := {
		"compact_tools": [["pen", "eraser", "select", "fill", "shape", "ruler", "text", "eyedropper"],
				["pen", "eraser", "select", "fill", "shape", "ruler", "eyedropper"],
				["pen", "eraser", "select", "marquee", "fill", "transform_pixels", "shape", "eyedropper", "mixer", "ruler"],
				["pen", "eraser", "select", "marquee", "fill", "transform_pixels", "shape", "eyedropper"],  # the mixer back, 27 Nov
				["pen", "eraser", "select", "marquee", "fill", "transform_pixels", "shape", "eyedropper", "mixer"],  # Pencil and Brush tools, 9 Dec
				["pen", "pencil_tool", "brush_tool", "eraser", "select", "marquee", "fill", "transform_pixels", "shape", "eyedropper", "mixer"],  # no mixer or transform, 9 Dec
				["pen", "pencil_tool", "brush_tool", "eraser", "select", "marquee", "fill", "shape", "eyedropper"]],  # Text back, 25 Dec
		"compact_buttons": [["gallery", "export", "fit", "flip_view"],  # the gallery moved to the top right, 10 Oct 2026
				["export", "tool_help", "fit", "flip_view"]],  # Export left to the menu, 25 Dec 2026
		"command_bar": [["save", "gallery", "export", "select_all", "deselect", "clear_layer"],
				["save", "gallery", "export", "select_all", "deselect", "flip_view"]],  # the moodboard, 27 Dec 2026
	}
	for section in _cfg.get_sections():
		for key in _cfg.get_section_keys(section):
			var was: Variant = _cfg.get_value(section, key)
			var now_named: Variant = _renamed(was)
			if now_named != was:
				_cfg.set_value(section, key, now_named)
	var spaces: Dictionary = _cfg.get_value("interface", "workspaces", {})
	for key: String in old:
		var now: Array = DEFAULTS["interface"][key]
		if _cfg.get_value("interface", key, []) in old[key]:
			_cfg.set_value("interface", key, now.duplicate())
		for name in spaces:
			if spaces[name] is Dictionary and spaces[name].get(key, []) in old[key]:
				spaces[name][key] = now.duplicate()
	if not spaces.is_empty():
		_cfg.set_value("interface", "workspaces", spaces)


## `v` with the built-in brushes' former names replaced, inside lists and dictionaries too.
static func _renamed(v: Variant) -> Variant:
	if v is String:
		for head: String in ["", "sub:"]:
			if v.begins_with(head) and BRUSH_RENAMES.has(v.trim_prefix(head)):
				return head + BRUSH_RENAMES[v.trim_prefix(head)]
	elif v is Array and not v.is_typed():
		return v.map(_renamed)
	elif v is Dictionary and not v.is_typed():
		var out := {}
		for k: Variant in v:
			out[_renamed(k)] = _renamed(v[k])
		return out
	return v


func get_value(section: String, key: String) -> Variant:
	return _cfg.get_value(section, key, DEFAULTS.get(section, {}).get(key))


func has_value(section: String, key: String) -> bool:
	return _cfg.has_section_key(section, key)


func set_value(section: String, key: String, value: Variant) -> void:
	_cfg.set_value(section, key, value)
	SafeCfg.save(_cfg, _path)
	changed.emit(section, key)


## Key chord -> action, defaults overlaid with what the user changed. An
## action bound to "" in the file is unbound.
func key_bindings() -> Dictionary:
	var out: Dictionary = DEFAULTS["keys"].duplicate()
	if _cfg.has_section("keys"):
		for chord in _cfg.get_section_keys("keys"):
			var action: String = _cfg.get_value("keys", chord)
			if action == "":
				out.erase(chord)
			else:
				out[chord] = action
	return out


## Binds `chord` to `action`, dropping whatever chord the action had before.
## Shared, the chord keeps its actions too and each press runs the next.
func bind_key(action: String, chord: String, shared := false) -> void:
	var bound := key_bindings()
	for old: String in bound:
		var list := actions_for(old)
		if action in list:
			list.remove_at(list.find(action))
			_cfg.set_value("keys", old, ",".join(list))
	if chord != "":
		var list := actions_for(chord) if shared else PackedStringArray()
		list.append(action)
		_cfg.set_value("keys", chord, ",".join(list))
	SafeCfg.save(_cfg, _path)
	changed.emit("keys", chord)


func chord_for(action: String) -> String:
	var keys := key_bindings()
	for chord: String in keys:
		if action in keys[chord].split(","):
			return chord
	return ""


## Where drawings sync to: the chosen folder, or Documents/Pawlette.
static func sync_folder(s: Settings) -> String:
	var chosen: String = s.get_value("files", "sync_folder")
	if chosen != "":
		return chosen
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	var now := docs.path_join("Pawlette")
	var old := docs.path_join("DigiCanva")  # drawings synced before the rename stay found
	return old if DirAccess.dir_exists_absolute(old) and not DirAccess.dir_exists_absolute(now) else now


## The chord an action has out of the box ("" for none).
func default_chord_for(action: String) -> String:
	var keys: Dictionary = DEFAULTS["keys"]
	for chord in keys:
		if keys[chord] == action:
			return chord
	return ""


## The actions a chord runs now, in the order its presses go through them.
func actions_for(chord: String) -> PackedStringArray:
	return String(key_bindings().get(chord, "")).split(",", false)


const PAWLETTE_OWN_KEYS := ["Q", "Shift+Q", "Ctrl+Shift+S"]  # the default keys CSP has not: the palettes and sync
## The modifier keys a key set changes from the defaults (Krita sizes the brush with Shift held).
## Built-in brushes renamed after 0.5: old name -> new, for what the settings keep by name.
const BRUSH_RENAMES := {"Real G-pen": "Soft G-pen", "Paint and apply": "Paint and blend",
	"Running color spray": "Mixing spray", "Round mixing brush": "Round mixer"}
const PRESET_MODIFIERS := {"Krita": {"shift": "resize_brush"}}
const DEFAULT_PRESET := "Default"  # DEFAULTS["keys"]: Clip Studio Paint's, with Pawlette's own
const CUSTOM_PRESET := "Custom"  # keys that are no set's
## Other sets, by the app their keys come from, onto the actions Pawlette
## has. Keys a set does not name are left with no action.
const KEY_PRESETS := {
	"Photoshop": {
		"K": "moodboard",
		"Ctrl+Z": "undo", "Ctrl+Shift+Z": "redo", "Ctrl+C": "copy", "Ctrl+X": "cut", "Ctrl+V": "paste", "Ctrl+Shift+V": "paste_here",
		"Delete": "clear_pixels", "Alt+Backspace": "fill_selection", "Ctrl+T": "transform_pixels",
		"Ctrl+A": "select_all", "Ctrl+D": "deselect", "Ctrl+Shift+D": "reselect", "Ctrl+Shift+I": "invert_selection", "Q": "quick_mask",
		"B": "brush_tool", "E": "eraser", "G": "fill", "I": "eyedropper", "M": "marquee", "V": "select", "T": "text", "U": "shape",
		"H": "hand_tool", "S": "clone", "X": "swap_colors", "BracketRight": "size_up", "BracketLeft": "size_down", "F5": "brush_settings",
		"Ctrl+Equal": "zoom_in", "Ctrl+Minus": "zoom_out", "Ctrl+0": "fit", "Ctrl+1": "actual", "F": "fullscreen", "Tab": "toggle_panels",
		"Ctrl+R": "page_rulers", "Ctrl+Apostrophe": "grid",
		"Ctrl+Shift+N": "add_layer", "Ctrl+J": "duplicate_layer", "Ctrl+G": "new_folder", "Ctrl+Shift+G": "ungroup_folder",
		"Ctrl+Alt+G": "clip_layer", "Ctrl+E": "merge_down", "Ctrl+Shift+E": "merge_visible",
		"Ctrl+BracketRight": "layer_up", "Ctrl+BracketLeft": "layer_down",
		"Ctrl+N": "new_page", "Ctrl+O": "gallery", "Ctrl+S": "save", "Ctrl+Alt+C": "canvas_size", "Ctrl+Shift+Alt+S": "export",
		"Ctrl+P": "print", "F12": "revert", "Ctrl+W": "tab_close", "Ctrl+Tab": "tab_next", "Ctrl+Shift+Tab": "tab_prev",
		"Ctrl+K": "settings", "Ctrl+Q": "quit", "Ctrl+Shift+Alt+E": "merge_visible_new",
	},
	"GIMP": {
		"K": "moodboard",
		"Ctrl+Z": "undo", "Ctrl+Y": "redo", "Ctrl+C": "copy", "Ctrl+X": "cut", "Ctrl+V": "paste", "Ctrl+Alt+V": "paste_here",
		"Delete": "clear_pixels", "Ctrl+Comma": "fill_selection",
		"Ctrl+A": "select_all", "Ctrl+Shift+A": "deselect", "Ctrl+I": "invert_selection", "Shift+Q": "quick_mask",
		"N": "pen", "P": "brush_tool", "A": "airbrush_tool", "Shift+E": "eraser", "Shift+B": "fill", "R": "marquee", "M": "select",
		"O": "eyedropper", "C": "clone", "S": "smudge", "Shift+U": "blur", "T": "text",
		"X": "swap_colors", "BracketRight": "size_up", "BracketLeft": "size_down",
		"Equal": "zoom_in", "Minus": "zoom_out", "1": "actual", "Ctrl+Shift+J": "fit", "F11": "fullscreen", "Tab": "toggle_panels",
		"Ctrl+Shift+R": "page_rulers",
		"Ctrl+Shift+N": "add_layer", "Ctrl+Shift+D": "duplicate_layer",
		"Ctrl+M": "merge_visible",
		"Ctrl+N": "new_page", "Ctrl+O": "gallery", "Ctrl+S": "save", "Ctrl+E": "export", "Ctrl+W": "tab_close", "Ctrl+Q": "quit",
	},
	"SAI": {
		"K": "moodboard",
		"Ctrl+Z": "undo", "Ctrl+Y": "redo", "Ctrl+C": "copy", "Ctrl+X": "cut", "Ctrl+V": "paste",
		"Ctrl+T": "transform_pixels", "Ctrl+A": "select_all", "Ctrl+D": "deselect",
		"N": "pen", "B": "airbrush_tool", "V": "brush_tool", "E": "eraser",
		"M": "marquee", "X": "swap_colors", "BracketRight": "size_up", "BracketLeft": "size_down",
		"Ctrl+Equal": "zoom_in", "Ctrl+Minus": "zoom_out", "H": "flip_view",
		"Tab": "toggle_panels",
		"Ctrl+N": "new_page", "Ctrl+S": "save", "Ctrl+E": "merge_down",
		"Ctrl+J": "duplicate_layer",
		"D": "clear_layer", "Ctrl+Shift+0": "actual", "F11": "fullscreen",
	},
	"Krita": {
		"K": "moodboard",
		"Ctrl+Z": "undo", "Ctrl+Shift+Z": "redo", "Ctrl+C": "copy", "Ctrl+X": "cut", "Ctrl+V": "paste",
		"Delete": "clear_pixels", "Shift+Backspace": "fill_selection", "Ctrl+T": "transform_pixels",
		"Ctrl+A": "select_all", "Ctrl+Shift+A": "deselect", "Ctrl+Shift+D": "reselect", "Ctrl+Shift+I": "invert_selection",
		"B": "brush_tool", "E": "transparent_color", "F": "fill", "Ctrl+R": "marquee", "T": "select", "P": "eyedropper",  # Krita has no eraser tool: E makes the brush erase
		"X": "swap_colors", "BracketRight": "size_up", "BracketLeft": "size_down", "O": "opacity_up", "I": "opacity_down",
		"F6": "brush_settings",
		"Ctrl+Equal": "zoom_in", "Ctrl+Minus": "zoom_out", "Ctrl+0": "actual", "2": "fit", "M": "flip_view",
		"Ctrl+BracketRight": "rotate_right", "Ctrl+BracketLeft": "rotate_left", "Tab": "toggle_panels",
		"Ctrl+Shift+Apostrophe": "grid", "Ctrl+Shift+F": "fullscreen",
		"Insert": "add_layer", "Ctrl+J": "duplicate_layer", "Shift+Delete": "delete_layer", "Ctrl+E": "merge_down",
		"Ctrl+Shift+E": "flatten",
		"Ctrl+N": "new_page", "Ctrl+S": "save", "Ctrl+Alt+C": "canvas_size", "Ctrl+P": "print",
	},
}


## Every key set to pick from, name -> chord -> action: the default ({}), the other apps', the user's own.
func all_key_presets() -> Dictionary:
	var out := {DEFAULT_PRESET: {}}
	out["Clip Studio Paint"] = csp_keys()
	out.merge(KEY_PRESETS)
	out.merge(get_value("interface", "key_presets"))
	return out


## Clip Studio Paint's own keys: the defaults without what Pawlette adds to them.
static func csp_keys() -> Dictionary:
	var out: Dictionary = DEFAULTS["keys"].duplicate()
	for chord: String in PAWLETTE_OWN_KEYS:
		out.erase(chord)
	return out


func current_key_preset() -> String:
	var now := key_bindings()
	var sets := all_key_presets()
	for name: String in sets:
		if now == (DEFAULTS["keys"] if sets[name].is_empty() else sets[name]):
			return name
	return CUSTOM_PRESET


## Takes a set by name; keys of the user's that are in no set are kept first, as one of theirs.
func choose_key_preset(name: String) -> void:
	var sets := all_key_presets()
	if not sets.has(name):
		return
	if current_key_preset() == CUSTOM_PRESET:
		var own: Dictionary = get_value("interface", "key_presets").duplicate(true)
		var kept := "My keys"
		var n := 2
		while sets.has(kept):
			kept = "My keys %d" % n
			n += 1
		own[kept] = key_bindings()
		set_value("interface", "key_presets", own)
	use_key_preset(sets[name])
	_use_preset_modifiers(name)


## A set's modifier keys, on the chords it names: only where the user has not set them their own way.
func _use_preset_modifiers(name: String) -> void:
	var chords := {}
	for set_name: String in PRESET_MODIFIERS:
		chords.merge(PRESET_MODIFIERS[set_name])
	for chord: String in chords:
		var now: String = get_value("modifiers", chord)
		var stock := [DEFAULTS["modifiers"][chord]]
		for set_name: String in PRESET_MODIFIERS:
			stock.append(PRESET_MODIFIERS[set_name].get(chord, ""))
		if now in stock:
			_cfg.set_value("modifiers", chord, PRESET_MODIFIERS.get(name, {}).get(chord, DEFAULTS["modifiers"][chord]))
	SafeCfg.save(_cfg, _path)
	changed.emit("modifiers", "")


## The bindings as `preset` has them, every other key left free; {} for the defaults.
func use_key_preset(preset: Dictionary) -> void:
	if _cfg.has_section("keys"):
		_cfg.erase_section("keys")
	if not preset.is_empty():
		for chord in DEFAULTS["keys"]:
			if not preset.has(chord):
				_cfg.set_value("keys", chord, "")
		for chord in preset:
			if preset[chord] != "" and DEFAULTS["keys"].get(chord, "") != preset[chord]:
				_cfg.set_value("keys", chord, preset[chord])
	SafeCfg.save(_cfg, _path)
	changed.emit("keys", "")


func reset_keys() -> void:
	if _cfg.has_section("keys"):
		_cfg.erase_section("keys")
	SafeCfg.save(_cfg, _path)
	changed.emit("keys", "")

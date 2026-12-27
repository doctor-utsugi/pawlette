class_name ToolbarSections
extends RefCounted

## Which section of the button editor each tool or command is listed under.

const ORDER := ["Tools", "Brushes", "Colour", "Selection", "Layers", "Edit and view", "Files", "Canvas and pages",
		"Rulers and guides", "Comics and text", "Animation", "3D figures", "App", "Plugins", "Other"]
const PREFIXES := {"plugin:": "Plugins", "pose_": "3D figures", "ruler": "Rulers and guides", "balloon_": "Comics and text",
		"brush_": "Brushes", "subtool_": "Brushes", "frame_": "Comics and text", "grid": "Rulers and guides",
		"snap": "Rulers and guides", "camera_": "Animation", "onion": "Animation", "import_": "Files", "export": "Files"}
const NAMED := {
	"Tools": "pen eraser select fill shape frame text balloon blur smudge clone clone_source hand_tool marquee mixer liquify pencil_tool brush_tool airbrush_tool decoration_tool tool_help",
	"Brushes": "adjust_pressure taper_unit import_abr import_sut import_brush symmetry_lines",
	"Colour": "eyedropper eyedrop_tap eyedrop_source eyedrop_area eyedrop_skip fast_palette palette palette_from_picture swap_colors transparent_color transparent_hold paper_color paper_toggle pigment_mix approx_axis color_match next_color_set delete_color_set import_colors export_colors proof_intent colorize_hints",
	"Selection": "select_all deselect reselect invert_selection fill_selection stroke_selection tone_from_selection tone_density clear_pixels transform_pixels mesh_transform puppet_warp expand_selection shrink_selection border_selection blur_selection delete_outside mask_from_selection quick_mask pick_several copy_svg delete",
	"Layers": "add_layer add_raster_layer delete_layer duplicate_layer merge_down merge_visible merge_visible_new flatten clear_layer lock_layer clip_layer rename_layer new_folder leave_folder ungroup_folder layer_up layer_down layer_search layer_keys layer_comps layer_color mask_selection selection_add_layer selection_sub_layer selection_and_layer selection_to_layer selection_from_layer solo_layer transfer_down mask_on mask_link add_mask edit_mask delete_mask apply_mask show_mask alpha_lock reference_layer draft_layer hide_drafts delete_empty_layers delete_hidden_layers rasterize vectorize brightness_to_opacity tone_pattern tone_angle tone_opacity tone_offset tones_to_grey filter_layer adjust_layer apply_adjust expression_color clip_to_panel border_effect watercolor_edge watercolor_settings recolor_layer vector_magnet extract_line pick_layer_at blend_next",
	"Edit and view": "undo redo copy paste paste_image paste_here history undo_steps fit actual flip_view zoom_200 navigator navigator_frame toggle_panels toggle_tools toggle_layers fit_toggle turn_lock smart_shape polygon_sides show_paths show_tones radial_menu replay_pen unit",
	"Files": "save gallery moodboard moodboard_switch moodboard_peek moodboard_new moodboard_open moodboard_use_another moodboard_unlink open_file material_import new_from_movie new_from_clipboard save_duplicate revert print submit_loader materials material_save item_bank file_object file_objects_reload reference_image tab_next tab_prev tab_close",
	"Canvas and pages": "pages canvas_size crop_to_selection rotate_left rotate_right rotate_canvas_cw rotate_canvas_ccw flip_canvas_h flip_canvas_v canvas_band inner_border print_size page_rulers folio goto_page preflight book_preview spread_view webtoon_screen",
	"Rulers and guides": "perspective_grid field_guides focus_target draw_along_ruler clear_guides",
	"Comics and text": "special_chars story story_info restyle_texts shade_assist",
	"Animation": "toggle_timeline next_frame prev_frame play add_frame duplicate_frame cels_interval split_clip auto_record import_audio remove_audio import_video import_frames hold_cel range_start range_end specify_cel new_cel light_table timesheet",
	"App": "themes workspaces remote about manual feedback manage_plugins command_bar_edit quick_access_edit menu_quick_edit settings shortcuts tool_sections",
}


static func of(action: String) -> String:
	for section: String in NAMED:
		if (" " + NAMED[section] + " ").contains(" " + action + " "):
			return section
	for prefix: String in PREFIXES:
		if action.begins_with(prefix):
			return PREFIXES[prefix]
	return "Other"

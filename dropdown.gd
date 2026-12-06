class_name Dropdown
extends RefCounted

## The one look for a control that lists a setting's values (PickPanel.of): a field with the
## value in use and a chevron at its end; an icon-only button gets a small chevron in its corner.

const FIELD := "DropdownField"
const CHEVRON := 14.0  # dp


static func mark(b: Button) -> Button:
	if b.has_meta("dropdown"):
		return b
	b.set_meta("dropdown", true)
	if b.icon_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		b.icon = null  # an older chevron drawn as the icon
		b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_settle.call_deferred(b)  # its words and icon are often set just after it is made
	b.draw.connect(_chevron.bind(b))
	return b


static func _settle(b: Button) -> void:
	if not is_instance_valid(b) or _corner(b):
		return
	b.theme_type_variation = FIELD
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## Icon-only buttons, and those in a bar of their own kind, keep their look and get the corner caret.
static func _corner(b: Button) -> bool:
	return (b.text.is_empty() and b.icon != null) or b.theme_type_variation in ["RailButton", "PillButton", "RoundButton"]


static func _chevron(b: Button) -> void:
	var corner := _corner(b)
	var ui := 1.0
	var host := b.get_tree().current_scene if b.is_inside_tree() else null
	if host and host.get("ui_scale") != null:
		ui = host.get("ui_scale")
	var ink := UiTheme.DIM if b.disabled else (Color.WHITE if b.button_pressed and corner else UiTheme.TEXT)
	if corner:  # a small filled caret, as toolbars mark a button with a menu
		var s := 4.0 * ui
		var tip := b.size - Vector2(3.0, 3.0) * ui
		b.draw_colored_polygon(PackedVector2Array([tip, tip - Vector2(s, 0), tip - Vector2(0, s)]), Color(ink, 0.8))
		return
	var w := CHEVRON * ui * 0.5
	var c := Vector2(b.size.x - 8.0 * ui - w * 0.5 - 2.0 * ui, b.size.y * 0.5)
	var h := w * 0.5
	b.draw_polyline(PackedVector2Array([c + Vector2(-h, -h * 0.5), c + Vector2(0, h * 0.5), c + Vector2(h, -h * 0.5)]), ink, maxf(1.5, 1.6 * ui), true)

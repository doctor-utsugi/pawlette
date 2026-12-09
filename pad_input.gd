class_name PadInput
extends RefCounted

## Pad presses named for key bindings: buttons ("Pad 3") and axes past half ("Pad axis 0-"). A press
## sent as a button and an axis together (L2 on 8BitDo pads) counts once, within TWIN_MS.

const TWIN_MS := 60
static var _axis_down := {}  # "device:axis" -> the name it pressed
static var _swallowed := {}  # names whose press was a twin, so their release is too
static var _last_ms := -1000


## On Android, pads as they report themselves: the desktop mapping some get
## (8BitDo's) scrambles them there, X and Y turning into a stick, the d-pad lost.
static func setup() -> void:
	if OS.get_name() != "Android":
		return
	for id in Input.get_connected_joypads():
		Input.remove_joy_mapping(Input.get_joy_guid(id))
	Input.joy_connection_changed.connect(func(id: int, connected: bool) -> void:
		if connected:
			Input.remove_joy_mapping(Input.get_joy_guid(id)))


## [name, pressed] for a pad event that presses or lets go, else [].
static func press_of(e: InputEvent) -> Array:
	var out: Array = []
	if e is InputEventJoypadButton:
		out = ["Pad %d" % e.button_index, e.pressed]
	elif e is InputEventJoypadMotion:
		var k := "%d:%d" % [e.device, e.axis]
		if not _axis_down.has(k) and absf(e.axis_value) > 0.6:
			_axis_down[k] = "Pad axis %d%s" % [e.axis, "+" if e.axis_value > 0 else "-"]
			out = [_axis_down[k], true]
		elif _axis_down.has(k) and absf(e.axis_value) < 0.3:
			out = [_axis_down[k], false]
			_axis_down.erase(k)
	if out.is_empty():
		return out
	var now := Time.get_ticks_msec()
	if out[1]:
		if now - _last_ms < TWIN_MS:
			_swallowed[out[0]] = true
			return []
		_last_ms = now
	elif _swallowed.has(out[0]):
		_swallowed.erase(out[0])
		return []
	return out

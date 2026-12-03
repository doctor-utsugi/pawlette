class_name PenSample
extends RefCounted

## One pen report. kind matches PenChannel's record kinds.

const DOWN := 0
const MOVE := 1
const UP := 2
const CANCEL := 3
const BUTTON := 4  # the side button pressed
const HOVER := 5  # the pen over the screen, not touching
const HOVER_EXIT := 6
const SIDE_BUTTON := 32  # Android's BUTTON_STYLUS_PRIMARY, in `buttons`
const SIDE_BUTTON_2 := 64  # BUTTON_STYLUS_SECONDARY: the pen's other button
const SIDE_BUTTONS := SIDE_BUTTON | SIDE_BUTTON_2 | 2 | 4  # with BUTTON_SECONDARY and BUTTON_TERTIARY, which some pens send instead


## Which of the pen's two buttons `buttons` holds: 1, 2, or 0 for neither.
## The upper (primary) one wins when a pen reports both.
static func which_button(buttons: int) -> int:
	if buttons & (SIDE_BUTTON | 2):
		return 1
	if buttons & (SIDE_BUTTON_2 | 4):
		return 2
	return 0

var kind := MOVE
var time_ms := 0.0
var position := Vector2.ZERO
var pressure := 1.0
var tilt := Vector2.ZERO
var eraser := false
var buttons := 0


func duplicate_sample() -> PenSample:
	var out := PenSample.new()
	out.kind = kind
	out.time_ms = time_ms
	out.position = position
	out.pressure = pressure
	out.tilt = tilt
	out.eraser = eraser
	out.buttons = buttons
	return out

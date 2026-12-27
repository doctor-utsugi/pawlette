class_name PenInput
extends Node

## One stream of pen samples for the canvas, whatever the platform.
##
## On Android the pen comes from PenChannel (see android/build/.../PenChannel.java):
## every sample the digitizer reported, with its real time and the system's
## prediction. Godot's own input keeps one sample per event and no time, so
## there it only drives the UI. On an iPad Godot tells the Apple Pencil and
## the fingers alike, as touches: they are told apart here. Elsewhere, main.gd
## feeds Godot's mouse/pen events in through feed(), timed on arrival.

signal down(s: PenSample)
signal moved(s: PenSample)
signal up(s: PenSample)
## The pen's side button: hovering, or held as the pen touches down.
signal side_button(position: Vector2, which: int)  # which: 1 or 2, the pen's two buttons
## The pen hovering at a position, or (over false) gone out of range.
signal hover(position: Vector2, over: bool)
## The buttons held while the pen hovers (PenSample.SIDE_BUTTON among them).
signal hover_buttons(position: Vector2, buttons: int)
## A finger went down, moved or lifted (kind is a PenSample kind); id tells
## fingers apart for as long as each stays down.
signal finger(kind: int, id: int, position: Vector2, size: float)

const STRIDE := 9
const FINGER_STRIDE := 5  # kind, id, x, y, touch size

var _channel: JavaClass
var _overlay: JavaClass  # PenOverlay: the wet stroke in Android's front buffer
var _predicted := PackedFloat64Array()
var apple := OS.get_name() == "iOS"
var _undecided := {}  # iPad: a touch's id -> where it landed, until its first move or APPLE_WAIT_S tells what it is
var _landings := 0
var _landed := {}  # iPad: a touch's id -> which landing it is, counting them all
var _pencil := -1  # iPad: the touch that is the Pencil
var _pencil_last: PenSample
const APPLE_WAIT_S := 0.05  # the Pencil's force changes all the time, so its first move comes well before this


func _ready() -> void:
	process_priority = -10  # drain before the canvas runs its frame
	if OS.get_name() == "Android":
		_channel = JavaClassWrapper.wrap("com.godot.game.PenChannel")
		_overlay = JavaClassWrapper.wrap("com.godot.game.PenOverlay")


## True when the pen arrives through the Android channel, and Godot's own pen
## events must be left to the UI.
func is_native() -> bool:
	return apple or (_channel != null and _channel.active())


## True when fingers arrive through finger(): on Android Godot sends no finger
## drags during a pinch, and on an iPad the Pencil comes among them.
func has_native_fingers() -> bool:
	return apple or _channel != null


func _unhandled_input(e: InputEvent) -> void:
	if apple and (e is InputEventScreenTouch or e is InputEventScreenDrag):
		_apple_touch(e)


## Only the Pencil has a force and a lean on an iPad; a finger's force comes as 0 / 0.
func _apple_touch(e: InputEvent) -> void:
	var id: int = e.index
	if e is InputEventScreenDrag:
		if _undecided.has(id):
			if _pencil < 0 and (e.pressure > 0.0 or e.tilt.length() > 0.01):
				_pencil = id
				_pencil_sample(PenSample.DOWN, _undecided[id], e)
				_undecided.erase(id)
			else:
				_is_finger(id)
		if id == _pencil:
			_pencil_sample(PenSample.MOVE, e.position, e)
		else:
			finger.emit(PenSample.MOVE, id, e.position, 0.0)
	elif e.pressed:
		_undecided[id] = e.position
		_landings += 1
		var landing := _landings
		_landed[id] = landing
		get_tree().create_timer(APPLE_WAIT_S).timeout.connect(func() -> void:
			if _landed.get(id) == landing:  # not a later touch with the same id
				_is_finger(id))
	else:
		_is_finger(id)
		var gone: bool = e.canceled or (e.position.x < 0.0 and e.position.y < 0.0)  # taken by the system
		var kind := PenSample.CANCEL if gone else PenSample.UP
		if id == _pencil:
			_pencil = -1
			_pencil_sample(kind, _pencil_last.position if gone else e.position)
		else:
			finger.emit(kind, id, e.position, 0.0)


func _is_finger(id: int) -> void:
	if _undecided.has(id):
		finger.emit(PenSample.DOWN, id, _undecided[id], 0.0)
		_undecided.erase(id)


func _pencil_sample(kind: int, at: Vector2, drag: InputEventScreenDrag = null) -> void:
	var s := PenSample.new()
	s.kind = kind
	s.time_ms = Time.get_ticks_usec() / 1000.0
	s.position = at
	s.pressure = clampf(drag.pressure, 0.0, 1.0) if drag else 0.0
	s.tilt = drag.tilt if drag else _pencil_last.tilt
	_pencil_last = s
	_emit(s)


func feed(s: PenSample) -> void:
	_emit(s)


## Where the system expects the pen to be shortly, or null.
func predicted() -> PenSample:
	if _predicted.size() < STRIDE:
		return null
	return _sample_at(_predicted, 0)


## A recorded run of pen samples played back at its own pace, as if the
## pen had made them (the e2e suite cannot set pressure or tilt through adb:
## it writes them to a file and plays it, through the very path the Android
## channel's samples take). Lines: kind ms x y pressure tilt orientation.
var _replay: Array[PenSample] = []
var _replay_start := 0.0
var _replay_total := 0


func replay(path: String) -> int:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return 0
	_replay.clear()
	while not f.eof_reached():
		var v := f.get_line().split_floats(" ", false)
		if v.size() < 7:
			continue
		var s := PenSample.new()
		s.kind = int(v[0])
		s.time_ms = v[1]
		s.position = Vector2(v[2], v[3])
		s.pressure = v[4]
		s.tilt = Vector2(v[5], v[6])
		_replay.append(s)
	_replay_start = Time.get_ticks_msec() - (_replay[0].time_ms if not _replay.is_empty() else 0.0)
	_replay_total = _replay.size()
	return _replay_total


func _process(_delta: float) -> void:
	while not _replay.is_empty() and _replay[0].time_ms <= Time.get_ticks_msec() - _replay_start:
		_emit(_replay.pop_front())
		if _replay.is_empty():
			print("PENREPLAY done samples=%d" % _replay_total)
	if _channel == null:
		return
	drain()
	_predicted = _channel.predicted()
	var touch: PackedFloat64Array = _channel.drainFingers()
	for i in range(0, touch.size(), FINGER_STRIDE):
		finger.emit(int(touch[i]), int(touch[i + 1]), Vector2(touch[i + 2], touch[i + 3]), touch[i + 4])


## Lets the stroke now under the pen show ahead of Godot's frames (see
## PenOverlay.java for what `data` holds).
func arm_front_ink(data: PackedFloat64Array) -> void:
	if _overlay != null:
		_overlay.arm(data)


## Delivers the pen samples the channel still holds, ahead of the next frame.
func drain() -> void:
	if _channel == null:
		return
	var data: PackedFloat64Array = _channel.drain()
	for i in range(0, data.size(), STRIDE):
		_emit(_sample_at(data, i))


func _sample_at(data: PackedFloat64Array, i: int) -> PenSample:
	var s := PenSample.new()
	s.kind = int(data[i])
	s.time_ms = data[i + 1]
	s.position = Vector2(data[i + 2], data[i + 3])
	s.pressure = data[i + 4]
	s.tilt = Vector2(data[i + 5], data[i + 6])
	s.eraser = data[i + 7] > 0.5
	s.buttons = int(data[i + 8])
	return s


## Set while a held pen button picks colours: the touch is then part of the
## pick (told through hover_buttons), not a stroke.
var button_picking := false
var _button_held := false  # a pen button was down in the last sample that told


const RECENT_MOST := 24000  # samples kept for a feedback report: a few minutes of drawing
var recent := PackedStringArray()  # the latest samples, as replay() reads them


func _emit(s: PenSample) -> void:
	if s.kind in [PenSample.DOWN, PenSample.MOVE, PenSample.UP]:
		if OS.is_debug_build() and _channel != null:  # Android's pen as its channel gave it (the desktop's: main's PENRAW)
			print("PENRAW %s t=%.1f at=%.1f,%.1f p=%.4f tilt=%.2f,%.2f buttons=%d" % [["down", "move", "up"][s.kind], s.time_ms, s.position.x, s.position.y,
					s.pressure, s.tilt.x, s.tilt.y, s.buttons])
		recent.append("%d %d %.1f %.1f %.4f %.3f %.3f" % [s.kind, s.time_ms, s.position.x, s.position.y, s.pressure, s.tilt.x, s.tilt.y])
		if recent.size() > RECENT_MOST + 2000:
			recent = recent.slice(recent.size() - RECENT_MOST)
	var held := s.buttons & PenSample.SIDE_BUTTONS != 0
	if button_picking and s.kind in [PenSample.MOVE, PenSample.UP, PenSample.CANCEL]:
		hover_buttons.emit(s.position, s.buttons)
		return
	if button_picking and s.kind == PenSample.DOWN and not held:
		hover_buttons.emit(s.position, 0)  # let go before this touch: it draws as any other
	match s.kind:
		PenSample.BUTTON:
			print("PENBUTTON state=%d" % s.buttons)  # what this pen reports, for binding its buttons
			if not _button_held:
				side_button.emit(s.position, maxi(1, PenSample.which_button(s.buttons)))
			_button_held = true
		PenSample.HOVER:
			hover.emit(s.position, true)
			# Some pens tell a button pressed in the air only here, in the hover's state.
			if held and not _button_held:
				print("PENBUTTON state=%d hover" % s.buttons)
				side_button.emit(s.position, maxi(1, PenSample.which_button(s.buttons)))
			_button_held = held
			hover_buttons.emit(s.position, s.buttons)
		PenSample.HOVER_EXIT:
			hover.emit(s.position, false)
		PenSample.DOWN when s.buttons & PenSample.SIDE_BUTTONS:
			print("PENBUTTON state=%d down" % s.buttons)
			side_button.emit(s.position, maxi(1, PenSample.which_button(s.buttons)))  # and no stroke: the button means its action
		PenSample.DOWN:
			down.emit(s)
		PenSample.MOVE:
			moved.emit(s)
		_:
			up.emit(s)

class_name Stabilizer
extends RefCounted

## Steadies the line while it is drawn: each point put down is the average of
## the last few pen samples, which irons out the hand's tremor at the cost of
## the ink trailing the pen a little. When the pen lifts, the line is carried
## on to where it lifted, so stabilizing never shortens a stroke.

const WINDOW_PER_LEVEL := 4  # samples averaged per strength level, when the samples carry no time
## How quickly the filter's speed estimate follows the pen, in Hz. The filter's authors use 1; at
## that a stroke's first tenth of a second trailed half as far again as CSP's, the speed still
## catching up with the hand.
static var SPEED_CUTOFF := 4.0
const MS_PER_LEVEL := 12.0  # the average's window per strength level, in time: the same at any sample rate

var strength := 0.0  # 0 is off; whole steps from the button, tenths from its fine slider, up to 10
## "average": each point the mean of the last samples (the line lags and
## cuts corners as it grows); "string": the ink pulled behind the pen on a
## string, moving only when the pen is further than the string's length
## (Krita's and CSP's smooth stabilizing: clean lines that keep their shape);
## "smooth": smoothing that follows the pen's speed (the One Euro filter),
## strong while the pen goes slowly, where the hand's tremor shows, and
## light when it goes fast, where lag is what shows. An average over a span
## of time lags the same at every speed and, shorter than the tremor's own
## period (a tenth of a second), leaves it in.
var mode := "smooth"
var _euro := Vector2.INF  # the smoothed position so far
var _euro_1 := Vector2.ZERO  # its first stage (two in a row: the tremor falls with the square of its frequency)
var _euro_d := Vector2.ZERO  # its smoothed velocity, screen px per second
var _euro_t := -1.0
const STAGES_OPEN := 2.0
var gamma := 0.000015  # opens it further with the square of the speed: hardly at all slowly, much in a fast stroke
var beta := 0.008  # how quickly speed opens the smoothing up (per screen px/s)
var _euro_raw := Vector2.ZERO  # the previous raw sample: the speed is the pen's, not the smoothed line's (that adds its lag)
var _euro_pressure := 1.0
var _euro_pressure_1 := 1.0
var unit := 1.0  # page px per screen px (1 / zoom): the string's length is on screen
## CSP's "adjust by speed": a fast line steadied less than a slow one, so a
## quick flick stays where it was thrown while a slow line is ironed out.
var speed_adjust := false
var _speed := 0.0  # screen px per ms, eased
var _last := []  # the previous raw sample, [position, time]
var _anchor := Vector2.INF
var _anchor_pressure := 1.0
var _raw := []  # the last raw sample, [position, pressure]
var _raw_before := []  # the one before it
var _history: Array = []  # the last raw samples, [position, pressure, time]
var _recent: Array = []  # [position, pressure] of the last raw samples


func reset() -> void:
	_euro = Vector2.INF
	_euro_d = Vector2.ZERO
	_euro_t = -1.0
	_speed = 0.0
	_last = []
	_recent.clear()
	_anchor = Vector2.INF
	_raw = []
	_raw_before = []
	_history.clear()


func _string_length() -> float:
	return strength * 4.0 * unit * _speed_factor()


## 1 when slow, down to a quarter at 3 screen px a millisecond and faster
## (with speed_adjust); always 1 without it.
func _speed_factor() -> float:
	if not speed_adjust:
		return 1.0
	return lerpf(1.0, 0.25, clampf(_speed / 3.0, 0.0, 1.0))


func _track_speed(p: Vector2, t_ms: float) -> void:
	if speed_adjust and t_ms >= 0.0:
		if not _last.is_empty() and t_ms > float(_last[1]):
			var v: float = p.distance_to(_last[0]) / unit / (t_ms - float(_last[1]))
			_speed = lerpf(_speed, v, 0.3)
		_last = [p, t_ms]


## The points to add for one raw pen sample: none, while the window first
## fills, then one per sample.
func push(p: Vector2, pressure: float, t_ms := -1.0) -> Array:
	if strength == 0:
		return [[p, pressure]]
	_track_speed(p, t_ms)
	if mode == "smooth":
		_raw_before = _raw
		_raw = [p, pressure]
		_history.append([p, pressure, t_ms])
		if _history.size() > 24:
			_history.pop_front()
		return [_one_euro(p, pressure, t_ms)]
	if mode == "string":
		_raw = [p, pressure]
		if _anchor == Vector2.INF:
			_anchor = p
			_anchor_pressure = pressure
			return [[p, pressure]]  # the stroke starts exactly where the pen touched
		var d := p - _anchor
		var dist := d.length()
		var length := _string_length()
		if dist <= length:
			return []  # the string is slack: the ink waits
		_anchor += d * ((dist - length) / dist)
		_anchor_pressure = lerpf(_anchor_pressure, pressure, 0.35)
		return [[_anchor, _anchor_pressure]]
	_recent.append([p, pressure, t_ms])
	if t_ms >= 0.0:
		# The window is a span of time, not a count: a desktop's mouse or pen
		# sends hundreds of samples a second, a tablet's far fewer, and a count
		# smoothed the desktop over a few milliseconds only.
		while _recent.size() > 1 and t_ms - float(_recent[0][2]) > strength * MS_PER_LEVEL * _speed_factor():
			_recent.pop_front()
	elif _recent.size() > maxi(1, roundi(strength * WINDOW_PER_LEVEL)):
		_recent.pop_front()
	if _recent.size() == 1:
		return [[p, pressure]]  # the stroke starts exactly where the pen touched
	return [_average()]


## The pen lifted: the line is carried on to where the pen was `lag_ms` before (CSP's ink trails it
## by a time, measured from quick dashes: a sample for its pens, about 22 ms for its brush pen); 0, the
## sample before the last.
func lift(lag_ms := 0.0) -> void:
	if lag_ms <= 0.0 or _history.size() < 2 or float(_history[-1][2]) < 0.0:  # (samples without times: a sample)
		if not _raw_before.is_empty():
			_raw = _raw_before
		return
	var at: float = _history[-1][2] - lag_ms
	for k in range(_history.size() - 1, 0, -1):
		var b: Array = _history[k]
		var a: Array = _history[k - 1]
		if float(a[2]) <= at:
			var t := clampf((at - float(a[2])) / maxf(float(b[2]) - float(a[2]), 0.001), 0.0, 1.0)
			_raw = [Vector2(a[0]).lerp(b[0], t), lerpf(a[1], b[1], t)]
			return
	_raw = [_history[0][0], _history[0][1]]


## The points that carry the line from where the average has got to on to
## the last raw sample.
func finish() -> Array:
	if strength == 0:
		return []
	if mode == "smooth":
		# Brought on to where the pen last was, in a few short steps, as CSP
		# does (measured on the tablet: a quick ring closes as near in both;
		# left where the smoothing had got to, it ended 10 px short).
		if _raw.is_empty() or _euro == Vector2.INF:
			return []
		var to: Vector2 = _raw[0]
		if _history.size() >= 2 and (to - _euro).dot(_history[-1][0] - _history[0][0]) < 0.0:
			return []  # the ink is already past where it should end: it stays where it is
		var steps := clampi(ceili(_euro.distance_to(to) / maxf(2.0 * unit, 0.5)), 1, 12)
		var out := []
		for k in range(1, steps + 1):
			var t := float(k) / steps
			out.append([_euro.lerp(to, t), lerpf(_euro_pressure, float(_raw[1]), t)])
		return out
	if mode == "string":
		# Reeled in to where the pen lifted, in short steps.
		if _raw.is_empty() or _anchor == Vector2.INF:
			return []
		var to: Vector2 = _raw[0]
		var steps := maxi(1, ceili(_anchor.distance_to(to) / maxf(_string_length() * 0.25, 1.0)))
		var out := []
		for k in range(1, steps + 1):
			var t := float(k) / steps
			out.append([_anchor.lerp(to, t), lerpf(_anchor_pressure, float(_raw[1]), t)])
		return out
	if _recent.size() < 2:
		return []
	var last: Array = _recent[-1]
	var out := []
	for i in _recent.size() - 1:
		_recent.append(last)
		_recent.pop_front()
		out.append(_average())
	return out


## (PenOverlay.java repeats this filter for the front-buffer ink: change both.)
## The One Euro filter (Casiez, Roussel and Vogel, 2012) on the position:
## a low-pass whose cut-off rises with speed. Strength sets how low it
## goes when the pen is still (5: about 1.1 Hz, below the tremor's 8 to 12)
## and how far speed may open it up again; with speed_adjust, all the way.
func _one_euro(p: Vector2, pressure: float, t_ms: float) -> Array:
	var t := t_ms if t_ms >= 0.0 else (_euro_t + 8.0 if _euro_t >= 0.0 else 0.0)  # samples without times: a 120 Hz pen's
	if _euro == Vector2.INF:
		_euro = p
		_euro_1 = p
		_euro_raw = p
		_euro_t = t
		_euro_pressure = pressure
		_euro_pressure_1 = pressure
		return [p, pressure]  # the stroke starts exactly where the pen touched
	var dt := maxf((t - _euro_t) / 1000.0, 0.001)
	_euro_t = maxf(_euro_t, t)  # a late sample stamped before the last (seen at strokes' ends) must not set the clock back
	var v := (p - _euro_raw) / unit / dt  # screen px per second
	_euro_raw = p
	_euro_d = _euro_d.lerp(v, _alpha(SPEED_CUTOFF, dt))
	# Two first-order stages in a row, each opened by STAGES_OPEN: against
	# a 10 Hz tremor, at the same lag as one stage, they leave about a
	# quarter less (simulated: 16% of it left, not 22%, at strength 4).
	var speed := _euro_d.length()
	var opening := beta * speed + gamma * speed * speed
	if not speed_adjust:
		# Speed opens it less the stronger it is set: opened fully at any strength, an ordinary
		# stroke (500 px/s) got 23 Hz at 1 and still 17 Hz at 10, next to no steadying.
		opening /= 1.0 + strength * strength
	var cutoff := (8.0 / (1.0 + strength * 1.2) + opening) * STAGES_OPEN
	var a := _alpha(cutoff, dt)
	_euro_1 = _euro_1.lerp(p, a)
	_euro = _euro.lerp(_euro_1, a)
	# The pressure through the very same stages: kept in step with the
	# position, or each point is drawn with the pressure of a little further
	# on (measured against CSP on a pressure ramp: the rising side came out
	# twice as thick, the falling side thin).
	_euro_pressure_1 = lerpf(_euro_pressure_1, pressure, a)
	_euro_pressure = lerpf(_euro_pressure, _euro_pressure_1, a)
	return [_euro, _euro_pressure]


static func _alpha(cutoff: float, dt: float) -> float:
	var tau := 1.0 / (TAU * cutoff)
	return 1.0 / (1.0 + tau / dt)


func _average() -> Array:
	var p := Vector2.ZERO
	var pressure := 0.0
	for r in _recent:
		p += r[0]
		pressure += r[1]
	return [p / _recent.size(), pressure / _recent.size()]

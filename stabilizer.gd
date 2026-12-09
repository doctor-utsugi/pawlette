class_name Stabilizer
extends RefCounted

## Steadies the line while it is drawn: each point put down is the average of
## the last few pen samples, which irons out the hand's tremor at the cost of
## the ink trailing the pen a little. When the pen lifts, the line is carried
## on to where it lifted, so stabilizing never shortens a stroke.

const WINDOW_PER_LEVEL := 4  # samples averaged per strength level, when the samples carry no time
const MS_PER_LEVEL := 12.0  # the average's window per strength level, in time: the same at any sample rate
## "smooth" is CSP's stabilization, measured on the tablet against CSP's G-pen at 5, 15 and 30 with
## the same S and U strokes at three speeds: two low-pass stages in a row whose time constant grows
## with the setting, and which take hold over the stroke's first stretch. A level here is CSP's 10.
const TAU_BASE_MS := 4.0
const TAU_PER_LEVEL_MS := 12.0
const RAMP_PER_LEVEL_MS := 83.0

var strength := 0.0  # 0 is off; whole steps from the button, tenths from its fine slider, up to 10
## "average": each point the mean of the last samples (the line lags and
## cuts corners as it grows); "string": the ink pulled behind the pen on a
## string, moving only when the pen is further than the string's length;
## "smooth": CSP's own (see TAU_BASE_MS): the ink trails the pen by a time,
## so a quick curve comes out rounder and tighter, as it does in CSP.
## "follow": the ink reaches the pen at once and its last stretch settles behind it, each point the
## mean of the samples around it in time (before and after), so it steadies without trailing.
var mode := "smooth"
const FOLLOW_MS_PER_LEVEL := 32.0  # "follow": the window's half width per level, in ms (16 left a 9 Hz tremor at 3)
var _follow: Array = []  # "follow": [position, pressure, time] of the samples still needed
var _follow_done := 0  # the first of them not yet put down for good
var _follow_t0 := 0.0
var _euro := Vector2.INF  # the smoothed position so far
var _euro_1 := Vector2.ZERO  # its first stage
var _euro_t := -1.0
var _euro_t0 := 0.0  # when the stroke began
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
	_follow.clear()
	_follow_done = 0
	_euro = Vector2.INF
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
	if mode == "follow":
		return _follow_push(p, pressure, t_ms)
	if mode == "smooth":
		_raw_before = _raw
		_raw = [p, pressure]
		_history.append([p, pressure, t_ms])
		if _history.size() > 24:
			_history.pop_front()
		return [_steady(p, pressure, t_ms)]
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
	if mode == "follow":
		return  # the line ends where it was seen, at the pen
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
	if mode == "follow":
		var out := provisional()
		_follow_done = _follow.size()
		return out
	if mode == "smooth":
		# Brought on to where the pen last was through the same filter, held there (CSP's ink curls
		# in to the lift as it went; a straight run to it showed as a kink at a quick line's end).
		if _raw.is_empty() or _euro == Vector2.INF:
			return []
		var to: Vector2 = _raw[0]
		if _history.size() >= 2 and (to - _euro).dot(_history[-1][0] - _history[0][0]) < 0.0:
			return []  # the ink is already past where it should end: it stays where it is
		var out := []
		var a := 0.25  # each step closes a quarter of what is left
		for k in 24:
			if _euro.distance_to(to) < 0.5 * unit:
				break
			_euro_1 = _euro_1.lerp(to, a)
			_euro = _euro.lerp(_euro_1, a)
			_euro_pressure_1 = lerpf(_euro_pressure_1, float(_raw[1]), a)
			_euro_pressure = lerpf(_euro_pressure, _euro_pressure_1, a)
			out.append([_euro, _euro_pressure])
		out.append([to, float(_raw[1])])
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
func tau_ms() -> float:
	return TAU_BASE_MS + TAU_PER_LEVEL_MS * strength


func _steady(p: Vector2, pressure: float, t_ms: float) -> Array:
	var t := t_ms if t_ms >= 0.0 else (_euro_t + 8.0 if _euro_t >= 0.0 else 0.0)  # samples without times: a 120 Hz pen's
	if _euro == Vector2.INF:
		_euro = p
		_euro_1 = p
		_euro_t = t
		_euro_t0 = t
		_euro_pressure = pressure
		_euro_pressure_1 = pressure
		return [p, pressure]  # the stroke starts exactly where the pen touched
	var dt := maxf(t - _euro_t, 0.5)
	if _euro_t == _euro_t0 and dt > 100.0:
		_euro_t0 = t  # a first sample stamped long before the rest (seen injected): the ramp starts with the line
	_euro_t = maxf(_euro_t, t)  # a late sample stamped before the last (seen at strokes' ends) must not set the clock back
	var tau := tau_ms() * clampf((t - _euro_t0) / (RAMP_PER_LEVEL_MS * strength), 0.0, 1.0) * _speed_factor()
	var a := dt / (tau + dt)
	_euro_1 = _euro_1.lerp(p, a)
	_euro = _euro.lerp(_euro_1, a)
	# The pressure through the very same stages, in step with the position (ahead of it, the
	# rising side of a stroke came out thick and the falling side thin).
	_euro_pressure_1 = lerpf(_euro_pressure_1, pressure, a)
	_euro_pressure = lerpf(_euro_pressure, _euro_pressure_1, a)
	return [_euro, _euro_pressure]


func _follow_push(p: Vector2, pressure: float, t_ms: float) -> Array:
	var t := t_ms if t_ms >= 0.0 else (float(_follow[-1][2]) + 8.0 if not _follow.is_empty() else 0.0)  # untimed: a 120 Hz pen's
	if _follow.is_empty():
		_follow_t0 = t
	elif t < float(_follow[-1][2]):
		t = float(_follow[-1][2])  # a late sample stamped before the last must not set the clock back
	_follow.append([p, pressure, t])
	var reach := FOLLOW_MS_PER_LEVEL * strength
	var out := []
	while _follow_done < _follow.size():  # down for good once the samples after it fill its window
		var r := minf(reach, float(_follow[_follow_done][2]) - _follow_t0)
		if t - float(_follow[_follow_done][2]) < r:
			break
		out.append(_follow_mean(_follow_done, r))
		_follow_done += 1
	var keep_from := float(_follow[mini(_follow_done, _follow.size() - 1)][2]) - reach - 1.0
	while _follow_done > 0 and float(_follow[0][2]) < keep_from:
		_follow.pop_front()
		_follow_done -= 1
	return out


## "follow": the stretch not put down yet, as it lies now: each point's window narrows towards the
## pen, so the line ends exactly at it and bends as the samples after it come.
func provisional() -> Array:
	if mode != "follow" or strength == 0:
		return []
	var out := []
	var reach := FOLLOW_MS_PER_LEVEL * strength
	var last := float(_follow[-1][2]) if not _follow.is_empty() else 0.0
	for i in range(_follow_done, _follow.size()):
		var t := float(_follow[i][2])
		out.append(_follow_mean(i, minf(reach, minf(t - _follow_t0, last - t))))
	return out


## The samples within `r` ms either side of sample i, weighted as a bell; at r 0, the sample itself.
func _follow_mean(i: int, r: float) -> Array:
	if r < 0.5:
		return [_follow[i][0], _follow[i][1]]
	var t := float(_follow[i][2])
	var sigma := r * 0.5
	var p := Vector2.ZERO
	var pressure := 0.0
	var total := 0.0
	for j in _follow.size():
		var d := float(_follow[j][2]) - t
		if absf(d) > r:
			continue
		var w := exp(-0.5 * d * d / (sigma * sigma))
		p += Vector2(_follow[j][0]) * w
		pressure += float(_follow[j][1]) * w
		total += w
	return [p / total, pressure / total]


func _average() -> Array:
	var p := Vector2.ZERO
	var pressure := 0.0
	for r in _recent:
		p += r[0]
		pressure += r[1]
	return [p / _recent.size(), pressure / _recent.size()]

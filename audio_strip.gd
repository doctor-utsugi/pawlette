class_name AudioStrip
extends Control

## The animation's sound under the timeline's frames: under each frame's
## button, the loudest of the samples its time on screen covers (its hold
## counted), so a sound lines up with the drawing it goes with.

var main: Node
var _peaks := PackedFloat32Array()  # the loudest sample in each hundredth of a second, 0..1
const PEAKS_PER_SECOND := 100.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_sound(pcm: PackedByteArray, rate: int, channels: int) -> void:
	_peaks.clear()
	if pcm.is_empty():
		queue_redraw()
		return
	var frame_bytes := 2 * channels
	var per := maxi(1, roundi(rate / PEAKS_PER_SECOND))
	var count := pcm.size() / frame_bytes
	for start in range(0, count, per):
		var top := 0
		for i in range(start, mini(start + per, count), maxi(1, per / 32)):  # a sampling of the samples: enough for a peak
			top = maxi(top, absi(pcm.decode_s16(i * frame_bytes)))
		_peaks.append(top / 32768.0)
	queue_redraw()


func _draw() -> void:
	if _peaks.is_empty() or main == null or main.frame_row == null:
		return
	var mid := size.y * 0.5
	var color := Color(UiTheme.ACCENT, 0.7)
	for f in mini(main.anim_frames, main.frame_row.get_child_count() - 1):
		var b: Control = main.frame_row.get_child(f + 1)  # after the tracks' name cell
		var t0: float = main._time_of_frame(f)
		var t1: float = main._time_of_frame(f + 1)
		var x0 := b.position.x
		var w := maxf(b.size.x, 1.0)
		var n := maxi(1, int(w / 3.0))
		for k in n:
			var a := int((t0 + (t1 - t0) * k / n) * PEAKS_PER_SECOND)
			var z := int((t0 + (t1 - t0) * (k + 1) / n) * PEAKS_PER_SECOND)
			var top := 0.0
			for i in range(a, maxi(a + 1, z)):
				if i < _peaks.size():
					top = maxf(top, _peaks[i])
			var h := maxf(top * mid, 0.5)
			draw_line(Vector2(x0 + (k + 0.5) * w / n, mid - h), Vector2(x0 + (k + 0.5) * w / n, mid + h), color, 2.0)

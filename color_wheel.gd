class_name ColorWheel
extends Control

## A hue ring around a saturation/value square, the colour selector Krita
## puts in the middle of its popup palette. Drag on the ring to turn the hue,
## in the square to set saturation (across) and value (up).

signal color_changed(color: Color)  # while dragging: at most once a frame
signal color_committed(color: Color)  # the drag let go: the colour chosen

const RING := 0.12  # ring thickness, as a fraction of the radius
## Ring and square drawn per pixel: a quad with a colour at each corner is
## split into two triangles by the GPU, and the square came out with a pale
## seam down its diagonal instead of true saturation x value.
const SHADER := "shader_type canvas_item;\nuniform float hue = 0.0;\nuniform float inner = 0.88;\nuniform float half_sq = 0.6;\nvec3 hsv(vec3 c) {\n\tvec4 K = vec4(1.0, 2.0 / 3.0, 1.0 / 3.0, 3.0);\n\tvec3 p = abs(fract(c.xxx + K.xyz) * 6.0 - K.www);\n\treturn c.z * mix(K.xxx, clamp(p - K.xxx, 0.0, 1.0), c.y);\n}\nvoid fragment() {\n\tvec2 p = UV * 2.0 - 1.0;\n\tfloat r = length(p);\n\tfloat aa = max(fwidth(r), 0.002);\n\tfloat ring = smoothstep(inner - aa, inner, r) * (1.0 - smoothstep(1.0 - aa, 1.0, r));\n\tvec4 col = vec4(hsv(vec3(fract(atan(p.y, p.x) / 6.2831853), 1.0, 1.0)), ring);\n\tvec2 q = p / half_sq * 0.5 + 0.5;\n\tif (q.x >= 0.0 && q.x <= 1.0 && q.y >= 0.0 && q.y <= 1.0) {\n\t\tcol = vec4(hsv(vec3(hue, q.x, 1.0 - q.y)), 1.0);\n\t}\n\tCOLOR = col;\n}\n"
const SQUARE := 0.97  # how much of the inner circle the square takes, corner to corner

static var _shader: Shader
const SEGMENTS := 72

var hue := 0.0
var saturation := 0.0
var value := 0.1
var _dragging := ""  # "ring", "square" or ""
var _pending := false  # a colour change to report this frame (motion comes faster than frames)
var _surface: ColorRect  # the shaded ring and square
var _marks: Control  # the hue and colour markers, over them


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_PASS  # presses outside ring and square go on to the palette
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER
	_surface = ColorRect.new()
	_surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.material = ShaderMaterial.new()
	_surface.material.shader = _shader
	add_child(_surface)
	_marks = Control.new()
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.draw.connect(_draw_marks)
	add_child(_marks)
	resized.connect(_fit_surface)


func _ready() -> void:
	_fit_surface()  # sized before it was added (as the popup palette does), resized never fired


func _fit_surface() -> void:
	var side := minf(size.x, size.y)
	_surface.position = (size - Vector2(side, side)) * 0.5
	_surface.size = Vector2(side, side)
	_marks.size = size
	var m: ShaderMaterial = _surface.material
	m.set_shader_parameter("inner", 1.0 - RING)
	m.set_shader_parameter("half_sq", (1.0 - RING) * 0.70710678 * SQUARE)
	queue_redraw()


func set_color(c: Color) -> void:
	if c.s > 0.001:  # a grey has no hue of its own: keep the ring where it was
		hue = c.h
	saturation = c.s
	value = c.v
	queue_redraw()


func color() -> Color:
	return Color.from_hsv(hue, saturation, value)


func _radius() -> float:
	return minf(size.x, size.y) * 0.5


## The square inscribed in the ring's inner circle.
func _square() -> Rect2:
	var half := _radius() * (1.0 - RING) * 0.70710678 * SQUARE
	return Rect2(size * 0.5 - Vector2(half, half), Vector2(half, half) * 2.0)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			var d: float = e.position.distance_to(size * 0.5)
			if d >= _radius() * (1.0 - RING) - 4.0 and d <= _radius():
				_dragging = "ring"
			elif _square().grow(6.0).has_point(e.position):
				_dragging = "square"
			else:
				return  # not ours: let the palette under it have the press
			_pick(e.position)
		elif _dragging != "":
			_dragging = ""
			color_committed.emit(color())
		accept_event()
	elif e is InputEventMouseMotion and _dragging != "":
		_pick(e.position)
		accept_event()


func _pick(p: Vector2) -> void:
	if _dragging == "ring":
		hue = fposmod((p - size * 0.5).angle() / TAU, 1.0)
	else:
		var sq := _square()
		saturation = clampf((p.x - sq.position.x) / sq.size.x, 0.0, 1.0)
		value = clampf(1.0 - (p.y - sq.position.y) / sq.size.y, 0.0, 1.0)
	queue_redraw()
	if not _pending:
		_pending = true
		_report.call_deferred()


func _report() -> void:
	_pending = false
	color_changed.emit(color())


func _draw() -> void:
	(_surface.material as ShaderMaterial).set_shader_parameter("hue", hue)
	_marks.queue_redraw()


func _draw_marks() -> void:
	var c := size * 0.5
	var outer := _radius()
	var inner := outer * (1.0 - RING)
	var line := maxf(2.0, outer * 0.012)
	var mark := Vector2.from_angle(hue * TAU) * (inner + outer) * 0.5 + c
	var r := outer * RING * 0.42
	_marks.draw_arc(mark, r + line, 0.0, TAU, 32, Color(0, 0, 0, 0.35), line, true)
	_marks.draw_arc(mark, r, 0.0, TAU, 32, Color.WHITE, line, true)
	var sq := _square()
	var at := sq.position + Vector2(saturation, 1.0 - value) * sq.size
	var dot := maxf(6.0, outer * 0.045)
	_marks.draw_circle(at, dot, color(), true, -1.0, true)  # the colour chosen, inside its mark
	_marks.draw_arc(at, dot + line, 0.0, TAU, 32, Color(0, 0, 0, 0.45), line, true)
	_marks.draw_arc(at, dot, 0.0, TAU, 32, Color.WHITE, line, true)

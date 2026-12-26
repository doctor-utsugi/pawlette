class_name RunPainter
extends Node2D

## Paints a layer's items in order when they need different materials: ink
## mixes over what is there, a pixel eraser multiplies it away, a grainy
## brush lets the paper's grain through. One canvas item draws with one
## material, so consecutive items of a kind go to one InkPainter (a run) and a
## change of kind starts the next; runs draw in tree order, which keeps the
## order the items were drawn in.
##
## Plain ink never needs more than the first run.

const ERASE_SHADER := "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment() {\n\tfloat a = COLOR.a;\n\tCOLOR = vec4(1.0 - a);\n}\n"

## The grain's density at a pixel as CSP's texture settings shape it, and what it does to alpha.
## The texture's grain against the paint's coverage `a`, by `amount`: multiply, subtract, compare,
## and CSP's overlay, dodge, burn, hard mix and height (paint reaching up the grain as it thickens).
const TEXTURE_FN := """uniform bool invert = false;
uniform float contrast = 1.0;
uniform float brightness = 0.0;
uniform float angle = 0.0;
uniform int tex_mode = 0;
float textured(float a, float amount) {
	vec2 q = mat2(vec2(cos(angle), sin(angle)), vec2(-sin(angle), cos(angle))) * (page / scale);
	vec2 texels = vec2(textureSize(grain, 0));
	float g = texture(grain, (floor(q * texels) + 0.5) / texels).r;  // a texel whole: on screen the view's fraction of a px blurred four, halving the tooth
	if (invert) g = 1.0 - g;
	g = clamp(g + brightness, 0.0, 1.0);
	g = smoothstep(0.3, 0.7, clamp((g - 0.5) * contrast + 0.5, 0.0, 1.0));
	if (tex_mode == 1) return max(a - (1.0 - g) * amount, 0.0);
	if (tex_mode == 2) return a * step(amount, g);
	float o = a * g;
	if (tex_mode == 3) o = (g < 0.5 ? 2.0 * g * a : 1.0 - 2.0 * (1.0 - g) * (1.0 - a)) * min(a * 4.0, 1.0);  // the grain overlaid by the paint: holes only in its valleys, none past the stroke
	else if (tex_mode == 4) o = a * min(g * 1.8, 1.0);  // dodge: the grain lightened, fewer holes
	else if (tex_mode == 5) o = a * g * g;  // burn: the valleys deeper
	else if (tex_mode == 6) o = a * step(0.5, g);  // hard mix: all or nothing
	else if (tex_mode == 7) o = smoothstep(g - 0.2, g + 0.2, a * 0.9) * min(a * 4.0, 1.0);  // height: thicker paint fills further up the grain; none past the stroke
	else if (tex_mode == 8) o = (g < (a - 0.15) / 0.85 ? 1.0 : 0.0) * (0.5 + 0.5 * a);  // speckle: thin paint lies in grey specks, as many and as dark as it is thick
	if (tex_mode == 7 || tex_mode == 8) amount = mix(1.0, amount, smoothstep(0.2, 0.6, a));  // thin charcoal crumbles to bare paper, thick keeps its depth
	return mix(a, o, amount);
}
"""
## paper_origin (a global) moves with the drawing when the canvas grows, so the grain stays put.
## The paper's texture, fixed to the page (not the screen), so it stays put as
## the view moves: read from the vertex as drawn, which every painter draws in page px (the
## model matrix held the view's zoom on the wet layer and the screen's on the sharp one, and
## the grain jumped when the pen lifted): a textured stroke's bake (premultiplied, as a viewport
## renders it) is laid down once with its opacity scaled by the texture.
const GRAIN_SHADER := "shader_type canvas_item;\nglobal uniform vec2 paper_origin;\nuniform sampler2D grain : repeat_enable, filter_linear;\nuniform float strength = 0.5;\nuniform float scale = 192.0;\nvarying vec2 page;\nvarying vec4 tint;\n" + TEXTURE_FN + "void vertex() {\n\tpage = VERTEX - paper_origin;\n\ttint = COLOR;\n}\nvoid fragment() {\n\tvec4 t = texture(TEXTURE, UV);\n\tvec4 c = vec4(t.rgb / max(t.a, 0.001), t.a) * tint;\n\tc.a = textured(c.a, strength);\n\tCOLOR = c;\n}\n"
## The same for a stroke whose texture follows pressure: its bake holds each place's pressure
## in place of colour (InkPainter, raw), the colour coming through the tint.
const GRAIN_PRESSURE_SHADER := "shader_type canvas_item;\nglobal uniform vec2 paper_origin;\nuniform sampler2D grain : repeat_enable, filter_linear;\nuniform float strength = 0.5;\nuniform float scale = 192.0;\nvarying vec2 page;\nvarying vec4 tint;\n" + TEXTURE_FN + "void vertex() {\n\tpage = VERTEX - paper_origin;\n\ttint = COLOR;\n}\nvoid fragment() {\n\tvec4 t = texture(TEXTURE, UV);\n\tfloat pressed = t.r / max(t.a, 0.001);\n\tvec4 c = vec4(tint.rgb, t.a * tint.a);\n\tc.a = textured(c.a, strength * (1.0 - pressed));\n\tCOLOR = c;\n}\n"

## Watercolour, laid down from a stroke's bake: the wash gets a definite
## edge where the water reached (its soft falloff is cut short), and pixels
## with unpainted paper a few pixels away (the band inside that edge) hold
## more pigment, as a wash does when it dries from the edge in; the paper's
## grain lets it through unevenly. The band is found by looking for the
## paper around, not by alpha levels, which vary with the brush's flow.
const WATERCOLOR_SHADER := "shader_type canvas_item;\nglobal uniform vec2 paper_origin;\nuniform sampler2D grain : repeat_enable, filter_linear;\nuniform sampler2D tooth_tex : repeat_enable, filter_nearest;\nuniform float tooth = 0.0;\nuniform float edge = 0.5;\nuniform float reach = 1.0;\nuniform float bleed = 0.0;\nvarying vec2 page;\nvarying vec4 tint;\nvoid vertex() {\n\tpage = VERTEX - paper_origin;\n\ttint = COLOR;\n}\nfloat wet(float a) {\n\treturn smoothstep(0.02, 0.1, a);\n}\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat body = wet(c.a);\n\tfloat ring = 0.0;  // the pooled rim: only ever scaled by edge, so not looked for without one\n\tif (edge > 0.0 && reach <= 1.5) {\n\t\tfloat near = 1.0;\n\t\tfloat far = 1.0;\n\t\tfor (int k = 0; k < 12; k++) {\n\t\t\tvec2 d = vec2(cos(float(k) * 0.5236), sin(float(k) * 0.5236)) * TEXTURE_PIXEL_SIZE;\n\t\t\tnear = min(near, wet(texture(TEXTURE, UV + d * 3.0 * reach).a));\n\t\t\tfar = min(far, wet(texture(TEXTURE, UV + d * 7.0 * reach).a));\n\t\t}\n\t\tring = body * (1.0 - 0.5 * (near + far));\n\t}\n\tif (reach > 1.5) {\n\t\tif (edge > 0.0) {\n\t\t\tfloat inside = 0.0;\n\t\t\tfloat shift = texture(grain, page / 23.0).r - 0.5;  // the six depths blurred together, not six bands\n\t\t\tfor (int r = 1; r <= 6; r++) {\n\t\t\t\tfloat m = 1.0;\n\t\t\t\tfor (int k = 0; k < 8; k++) {\n\t\t\t\t\tm = min(m, wet(texture(TEXTURE, UV + vec2(cos(float(k) * 0.7854), sin(float(k) * 0.7854)) * TEXTURE_PIXEL_SIZE * (float(r) + shift) * reach * 1.2).a));\n\t\t\t\t}\n\t\t\t\tinside += m;\n\t\t\t}\n\t\t\tring = body * (1.0 - inside / 6.0);\n\t\t}\n\t\tfloat feather = wet(c.a);\n\t\tfloat dens = c.a > 0.01 ? c.r / c.a : 0.0;\n\t\tfor (int r = 1; r <= 3; r++) {\n\t\t\tfor (int k = 0; k < 8; k++) {\n\t\t\t\tvec4 t = texture(TEXTURE, UV + vec2(cos(float(k) * 0.7854 + 0.39), sin(float(k) * 0.7854 + 0.39)) * TEXTURE_PIXEL_SIZE * float(r) * reach * 0.8 * (1.0 + bleed));\n\t\t\t\tfeather += wet(t.a);\n\t\t\t\tif (t.a > 0.01) dens = max(dens, t.r / t.a);\n\t\t\t}\n\t\t}\n\t\tbody = clamp(feather / 25.0 * 1.6 - 0.3 + (texture(grain, page / 40.0).r - 0.5) * 0.5, 0.0, 1.0);\n\t\tif (bleed > 0.0) body = clamp(pow(feather / 25.0, 1.0 + bleed) + (texture(grain, page / 40.0).r - 0.5) * 0.3, 0.0, 1.0);  // a soft bleed: further out, fading in a curve\n\t\tc = vec4(vec3(dens), 1.0);\n\t}\n\tfloat g = texture(grain, page / 160.0).r;\n\tvec3 rgb = c.rgb / max(c.a, 0.001);\n\trgb *= 1.0 - ring * 0.6 * edge;\n\tfloat a = clamp(body * (0.55 + ring * 1.4 * edge) * mix(0.8, 1.1, g) * clamp(1.0 + (texture(tooth_tex, (floor(page) + 0.5) / 256.0).r - 0.5) * tooth, 0.0, 2.0), 0.0, 1.0);\n\tCOLOR = vec4(rgb, a) * tint;\n}\n"

## CSP's round watercolour: the wash cut off where the water reached, a pixel wide at any zoom (the
## soft tip's falloff left a blurred rim), pooled within 1.5 px of it, the paper's tooth showing through.
const CRISP_WASH_SHADER := "shader_type canvas_item;\nglobal uniform vec2 paper_origin;\nuniform sampler2D grain : repeat_enable, filter_nearest;\nuniform float tooth = 0.65;\nuniform float edge = 0.5;\nuniform float cut = 0.5;\nvarying vec2 page;\nvarying vec4 tint;\nvoid vertex() {\n\tpage = VERTEX - paper_origin;\n\ttint = COLOR;\n}\nvoid fragment() {\n\tvec4 c = texture(TEXTURE, UV);\n\tfloat inside = (c.a - cut) / max(fwidth(c.a), 0.0001);\n\tfloat body = clamp(inside + 0.5, 0.0, 1.0);\n\tfloat rim = 0.0;\n\tfor (int k = 0; k < 8; k++) {\n\t\tvec2 d = vec2(cos(float(k) * 0.7854), sin(float(k) * 0.7854)) * TEXTURE_PIXEL_SIZE * 1.5;\n\t\trim = max(rim, 1.0 - smoothstep(cut - 0.05, cut + 0.05, texture(TEXTURE, UV + d).a));\n\t}\n\tfloat g = texture(grain, (floor(page) + 0.5) / 256.0).r;\n\tvec3 rgb = vec3(1.0 - rim * 0.6 * edge);\n\tfloat a = clamp(body * c.r / max(c.a, 0.001) * (1.0 + rim * 1.85 * edge) * clamp(1.0 + (g - 0.5) * tooth, 0.0, 2.0), 0.0, 1.0);\n\tCOLOR = vec4(rgb, a) * tint;\n}\n"

const COVER_TAIL := "\tvec4 d = texture(under, SCREEN_UV);\n\tvec3 db = d.rgb / max(d.a, 0.001);\n\tfloat lack = max(c.a - d.a, 0.0) / max(1.0 - d.a, 0.001);\n\tc.a = mix(lack, c.a, clamp(distance(db, c.rgb) * 3.0, 0.0, 1.0) * step(0.01, d.a) + step(d.a, 0.01));\n\tCOLOR = c;\n}"

static var _materials := {}  # mode -> ShaderMaterial (null for plain ink)
static var _grain_texture: Texture2D
static var _wash_texture: Texture2D
const WASH_CELL := 0.16  # the paper's cells, about 6 px across
const WASH_VEIN := 0.1
const WASH_SPECK := 0.55
const WASH_SOFT := 0.8
const WASH_DARK := 0.9
const WASH_WARP := 5.0
const WASH_VARY := 0.6
const WASH_GRAIN := 0.41  # a sum of six back to one speck's spread

var budget := InkPainter.DABS_PER_FRAME:
	set(v):
		budget = v
		for r in _runs:
			r.budget = v
var sliced := false:  # see InkPainter.sliced
	set(v):
		sliced = v
		for r in _runs:
			r.sliced = v
var bake_of: Callable  # see InkPainter.bake_of
var bake_used: Callable  # see InkPainter.bake_used
var clip := Rect2():  # see InkPainter.clip
	set(v):
		clip = v
		for r in _runs:
			r.clip = v
var _runs: Array[InkPainter] = []
var _modes: Array[String] = []
var _open := -1  # the run this frame's items are going to


func _ready() -> void:
	process_priority = -100  # start the frame's runs afresh before anything paints
	# The ink run exists from the start: a run first made while a repaint was
	# being queued (right after a frame) drew nothing on a freshly restored page.
	_ensure(0, "ink")


func _process(_delta: float) -> void:
	_open = -1
	_release()


func _release() -> void:
	while not holding and not _held.is_empty() and not _slow_busy():
		var h: Array = _held.pop_front()
		_paint_now(h[0], h[1], h[2], h[3])


## Everything painted waits while set (the layer is growing: its pixels are being copied out).
var holding := false


## Lets go of what holding kept, into this frame.
func hold_off() -> void:
	holding = false
	_release()


const TEXTURE_MODES := ["multiply", "subtract", "compare", "overlay", "dodge", "burn", "hard_mix", "height", "speckle"]


var on_paint := Callable()  # told of every paint: the layer wakes its viewport to render it


## Paints that wait for a run laying one bake a frame (it reads the layer as the strokes before
## left it): drawn meanwhile, what comes after it would land under its later strokes.
var _held: Array = []


func paint(stroke: Stroke, from: int, to: int, samples := false) -> void:
	if on_paint.is_valid():
		on_paint.call()
	var mode := _mode_of(stroke)
	if holding or not _held.is_empty() or (_slow_busy() and not (_open >= 0 and _modes[_open] == mode and _runs[_open].one_bake_a_frame)):
		_held.append([stroke, from, to, samples])
		return
	_paint_now(stroke, from, to, samples)


func _slow_busy() -> bool:
	for k in _runs.size():
		if _runs[k].one_bake_a_frame and _runs[k].is_busy():
			return true
	return false


func _paint_now(stroke: Stroke, from: int, to: int, samples: bool) -> void:
	if stroke is Fill and stroke.replace:
		_paint_as("erase", stroke, -1, -1, false)  # from -1: InkPainter clears the patch's rect
	if stroke.mix_lift > 0.0 and not stroke.mixed.is_empty() and not stroke.erase and not stroke.translucent():
		_paint_as("erase", stroke, from, to, false, true)  # mixing replaces: the bare layer it carries takes paint away first
	_paint_as(_mode_of(stroke), stroke, from, to, samples)


func _paint_as(mode: String, stroke: Stroke, from: int, to: int, samples: bool, lift := false) -> void:
	if _open < 0 or _modes[_open] != mode:
		# Reuse the first run while it is still the right kind: a budgeted
		# repaint left over in it from last frame keeps going there.
		if _open < 0 and _modes[0] == mode:
			_open = 0
		else:
			_open += 1
			_ensure(_open, mode)
	_runs[_open].paint(stroke, from, to, samples, lift)


static func _mode_of(stroke: Stroke) -> String:
	if stroke.erase:
		return "erase"
	if stroke.flat_wash and stroke.translucent():
		# The pooled rim's reach, a share of the brush's size; past 1.5 the rim fades evenly inwards
		# and the outer edge feathers (CSP's wet blotting ink), sampled at six depths.
		var reach := roundi(float(stroke.texture_opts.get("edge_reach", 0.0)) * stroke.width / 7.0)
		# "p": no paper mottle (CSP's pointillism); "t": the round watercolour's cells, "n": a fine speckle
		var tooth: Variant = stroke.texture_opts.get("tooth", false)
		var grain := float(stroke.texture_opts.get("wash_grain", 1.0))
		var plain := "" if stroke.crisp_wash else ("p" if grain < 0.5 else "m" if grain > 1.5 else "") + ("n" if str(tooth) == "noise" else "t" if tooth is bool and tooth else "")
		var bleed := roundi(float(stroke.texture_opts.get("bleed", 0.0)) * 10.0)
		return "%s%d%s%s%s%s" % ["crispwash" if stroke.crisp_wash else "flatwash", roundi(stroke.watercolor_edge * 10.0), "r%d" % reach if reach > 1 else "", "b%d" % bleed if bleed > 0 and reach > 1 else "", plain, "v" if stroke.watercolor_vivid else ""]
	if stroke.watercolor and stroke.translucent():
		# A wash whose pigment follows pressure (its own opacity curve) keeps
		# that pigment's amount; older washes, laid flat, keep their look.
		var kind := "wetload" if stroke.flow_curve != "" else "watercolor"
		return "%s%d%s" % [kind, roundi(stroke.watercolor_edge * 10.0), "v" if stroke.watercolor_vivid else ""]  # edge in tenths: a run each
	if stroke.pigment and stroke.translucent() and stroke.grain <= 0.02:
		return "pigment"  # laid as paint mixes, against what is under it (PigmentShader)
	if stroke.grain > 0.02:
		# strength in tenths, the texture and its scale: a few runs at most
		var t := stroke.texture_opts
		return ("cover:" if stroke.replaces else "") + "grain%s%d|%s|%d|%d|%d|%d|%d|%d" % ["p" if stroke.texture_pressure else "", roundi(stroke.grain * 10.0), stroke.paper, roundi(stroke.paper_scale * 10.0),
				int(t.get("invert", false)), roundi(float(t.get("contrast", 1.0)) * 10.0), roundi(float(t.get("angle", 0.0))),
				TEXTURE_MODES.find(t.get("mode", "multiply")), roundi(float(t.get("brightness", 0.0)) * 100.0)]
	return "ink"


func clear() -> void:
	holding = false
	_held.clear()
	for r in _runs:
		r.clear()


## Paints already handed to the runs, not yet laid (held ones not counted).
func laying() -> bool:
	return _runs.any(func(r: InkPainter) -> bool: return r.is_busy())


func is_busy() -> bool:
	return not _held.is_empty() or _runs.any(func(r: InkPainter) -> bool: return r.is_busy())


## See InkPainter.backlog.
func backlog() -> bool:
	return not _held.is_empty() or _runs.any(func(r: InkPainter) -> bool: return r.backlog())


## See InkPainter.missing_bake.
func missing_bakes() -> Array[Stroke]:
	var out: Array[Stroke] = []
	for r in _runs:
		var s := r.missing_bake()
		if s:
			out.append(s)
	return out


func lays_now(s: Stroke) -> bool:
	return _runs.any(func(r: InkPainter) -> bool: return r.lays_now(s))


func _ensure(k: int, mode: String) -> void:
	while _runs.size() <= k:
		var r := InkPainter.new()
		r.budget = budget
		r.sliced = sliced
		r.after = _runs.back() if not _runs.is_empty() else null
		r.bake_of = bake_of
		r.bake_used = bake_used
		r.clip = clip
		add_child(r)
		_runs.append(r)
		_modes.append("ink")
	_modes[k] = mode
	_runs[k].material = _material(mode)
	_runs[k].one_bake_a_frame = mode == "pigment"  # each reads the layer as the one before left it
	_runs[k].one_bake_a_frame = _runs[k].one_bake_a_frame or mode.begins_with("cover:")  # it reads the layer too (Stroke.replaces)


static func _material(mode: String) -> ShaderMaterial:
	if mode == "ink":
		return null
	if mode.begins_with("cover:") and not _materials.has(mode):
		# Stroke.replaces: over the same colour only what it lacks of its own depth is added (never
		# deeper than one stroke); over another colour it lays as usual, covering it.
		var inner := _material(mode.trim_prefix("cover:"))
		var cover: ShaderMaterial = inner.duplicate()
		var code := Shader.new()
		code.code = inner.shader.code.replace("varying vec2 page;", "uniform sampler2D under : hint_screen_texture, filter_nearest;\nvarying vec2 page;").replace("\tCOLOR = c;\n}", COVER_TAIL)
		cover.shader = code
		_materials[mode] = cover
	if not _materials.has(mode):
		var shader := Shader.new()
		var m := ShaderMaterial.new()
		if mode == "pigment":
			shader.code = PigmentShader.CODE
			m.shader = shader
		elif mode == "erase":
			shader.code = ERASE_SHADER
			m.shader = shader
		elif mode.begins_with("crispwash"):
			shader.code = CRISP_WASH_SHADER
			if mode.ends_with("v"):
				shader.code = shader.code.replace("vec3 rgb = vec3(1.0 - rim * 0.6 * edge);", "vec3 rgb = vec3(1.0 - rim * 0.2 * edge);")
			m.shader = shader
			m.set_shader_parameter("grain", _wash_tooth())
			m.set_shader_parameter("edge", mode.trim_prefix("crispwash").trim_suffix("v").to_float() / 10.0)
		elif mode.begins_with("watercolor") or mode.begins_with("wetload") or mode.begins_with("flatwash"):
			# The same wash; "wetload" scales it by the pigment there (the
			# bake's alpha), where "watercolor" lays every wet pixel alike.
			shader.code = WATERCOLOR_SHADER if mode.begins_with("watercolor") else \
					WATERCOLOR_SHADER.replace("float a = clamp(body * (0.55 + ring * 1.4 * edge)", "float a = clamp(body * c.a * (1.0 + ring * 1.4 * edge)")
			if mode.begins_with("flatwash"):  # the density in the bake's colour, the colour from the tint
				shader.code = WATERCOLOR_SHADER.replace("float a = clamp(body * (0.55 + ring * 1.4 * edge)", "float a = clamp(body * c.r * (1.0 + ring * 1.4 * edge)").replace("vec3 rgb = c.rgb / max(c.a, 0.001);", "vec3 rgb = vec3(1.0);")
			var flags := mode.trim_suffix("v")
			var tooth := flags.right(1) if flags.ends_with("t") or flags.ends_with("n") else ""
			if flags.trim_suffix(tooth).ends_with("p"):
				shader.code = shader.code.replace("mix(0.8, 1.1, g)", "1.0")
			elif flags.trim_suffix(tooth).ends_with("m"):  # a broad mottle, the paint pooling in patches (CSP's wet wash)
				shader.code = shader.code.replace("mix(0.8, 1.1, g)", "mix(0.8, 1.13, texture(grain, page / 1600.0).r)")
			if mode.ends_with("v"):  # CSP 5.1's vivid edge: the pooled rim more saturated and only a little darker
				shader.code = shader.code.replace("rgb *= 1.0 - ring * 0.6 * edge;", "float lum = dot(rgb, vec3(0.299, 0.587, 0.114));\n\trgb = clamp(mix(vec3(lum), rgb, 1.0 + ring * 1.5 * edge) * (1.0 - ring * 0.2 * edge), 0.0, 1.0);")
			m.shader = shader
			m.set_shader_parameter("grain", _grain())
			if mode.begins_with("flatwash") and tooth != "":
				m.set_shader_parameter("tooth_tex", _wash_tooth() if tooth == "t" else PaperTextures.texture("pencil"))
				m.set_shader_parameter("tooth", 0.4 if tooth == "t" else 0.22)  # fainter than the round watercolour's: under a soft bleed's mottle
			var parts := flags.trim_suffix(tooth).trim_suffix("p").trim_suffix("m").trim_prefix("watercolor").trim_prefix("wetload").trim_prefix("flatwash").split("r")
			m.set_shader_parameter("edge", parts[0].to_float() / 10.0)
			if parts.size() > 1:
				m.set_shader_parameter("reach", parts[1].get_slice("b", 0).to_float())
				if "b" in parts[1]:
					m.set_shader_parameter("bleed", parts[1].get_slice("b", 1).to_float() / 10.0)
		else:
			shader.code = GRAIN_PRESSURE_SHADER if mode.begins_with("grainp") else GRAIN_SHADER
			m.shader = shader
			var parts := mode.trim_prefix("grain").trim_prefix("p").split("|")
			m.set_shader_parameter("grain", PaperTextures.texture(parts[1] if parts.size() > 1 else ""))
			m.set_shader_parameter("strength", parts[0].to_float() / 10.0)
			if parts.size() > 2:
				m.set_shader_parameter("scale", 192.0 * parts[2].to_float() / 10.0)
			if parts.size() > 6:
				m.set_shader_parameter("invert", parts[3] == "1")
				m.set_shader_parameter("contrast", parts[4].to_float() / 10.0)
				m.set_shader_parameter("angle", deg_to_rad(parts[5].to_float()))
				m.set_shader_parameter("tex_mode", maxi(parts[6].to_int(), 0))
			if parts.size() > 7:
				m.set_shader_parameter("brightness", parts[7].to_float() / 100.0)
		_materials[mode] = m
	return _materials[mode]


## The paper's grain, made at once the first time it is asked for (a
## NoiseTexture2D makes its image on a thread, and the first grainy stroke of
## a session painted before it was ready came out flat, and stayed so).
## CSP's watercolour paper, a texel a page px: a pixel's own speckle and thin dark veins
## where the pigment settled between the paper's cells (a cellular noise's F2 - F1).
static func _wash_tooth() -> Texture2D:
	if _wash_texture == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.cellular_return_type = FastNoiseLite.RETURN_DISTANCE2_SUB
		noise.fractal_type = FastNoiseLite.FRACTAL_NONE
		noise.frequency = WASH_CELL
		noise.domain_warp_enabled = true  # bent, broken veins: straight ones showed the cells' polygons
		noise.domain_warp_type = FastNoiseLite.DOMAIN_WARP_SIMPLEX
		noise.domain_warp_amplitude = WASH_WARP
		noise.domain_warp_frequency = 0.05
		var cells := noise.get_seamless_image(256, 256)
		noise.cellular_return_type = FastNoiseLite.RETURN_CELL_VALUE
		var depth := noise.get_seamless_image(256, 256)  # a value a cell: some veins faint, some deep, as CSP's
		var dice := RandomNumberGenerator.new()
		dice.seed = 4141
		var speck := PackedFloat32Array()
		for k in 256 * 256:
			speck.append(dice.randf() - 0.5)
		var img := Image.create(256, 256, false, Image.FORMAT_L8)
		for y in 256:
			for x in 256:
				var vein := (1.0 - smoothstep(0.0, WASH_VEIN, cells.get_pixel(x, y).r)) * lerpf(1.0 - WASH_VARY, 1.0 + WASH_VARY, depth.get_pixel(x, y).r)
				var own := speck[y * 256 + x]
				var grain := 0.0  # in grains 3 px across and 2 down: CSP's paper lies along the stroke
				for gy in 2:
					for gx in 3:
						grain += speck[(y + gy) % 256 * 256 + (x + gx) % 256]
				grain *= WASH_GRAIN
				var v := lerpf(own, grain, WASH_SOFT) * WASH_SPECK
				img.set_pixel(x, y, Color.from_hsv(0, 0, clampf(0.5 + v + vein * WASH_DARK - 0.22, 0.0, 1.0)))
		_wash_texture = ImageTexture.create_from_image(img)
	return _wash_texture


static func _grain() -> Texture2D:
	if _grain_texture == null:
		var noise := FastNoiseLite.new()
		noise.noise_type = FastNoiseLite.TYPE_CELLULAR
		noise.frequency = 0.09
		noise.fractal_type = FastNoiseLite.FRACTAL_FBM
		noise.fractal_octaves = 3
		_grain_texture = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	return _grain_texture

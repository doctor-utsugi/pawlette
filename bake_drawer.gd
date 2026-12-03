class_name BakeDrawer
extends Node2D

## Lays a stroke's bake down on a plain ink run. A bake is a viewport's
## texture, its colour already multiplied by alpha; drawn as plain colour it
## came out darker wherever it was not fully opaque. This undoes that.

# (COLOR in fragment() already holds the texture times the tint: the tint
# alone comes through a varying.)
const SHADER := "shader_type canvas_item;\nvarying vec4 tint;\nvoid vertex() {\n\ttint = COLOR;\n}\nvoid fragment() {\n\tvec4 t = texture(TEXTURE, UV);\n\tCOLOR = vec4(t.rgb / max(t.a, 0.001), t.a) * tint;\n}\n"

## CSP's brush blending modes, the shader's `mode` by their place here.
const BLENDS := ["normal", "multiply", "screen", "overlay", "darken", "lighten", "color_burn", "color_dodge",
		"hard_light", "soft_light", "difference", "add", "subtract"]

## A brush's blending mode against the paint already on the layer, read back from the
## viewport: W3C's compositing, Cs' = (1 - ab) Cs + ab B(Cb, Cs), then laid over as usual,
## so on clear ground the stroke is as it would be in normal.
const BLEND_FUNCS := "uniform int mode = 1;
float burn(float b, float s) { return b >= 1.0 ? 1.0 : (s <= 0.0 ? 0.0 : 1.0 - min(1.0, (1.0 - b) / s)); }
float dodge(float b, float s) { return b <= 0.0 ? 0.0 : (s >= 1.0 ? 1.0 : min(1.0, b / (1.0 - s))); }
float hard(float b, float s) { return s <= 0.5 ? b * 2.0 * s : 1.0 - (1.0 - b) * (1.0 - (2.0 * s - 1.0)); }
float soft(float b, float s) {
	float d = b <= 0.25 ? ((16.0 * b - 12.0) * b + 4.0) * b : sqrt(b);
	return s <= 0.5 ? b - (1.0 - 2.0 * s) * b * (1.0 - b) : b + (2.0 * s - 1.0) * (d - b);
}
float one(float b, float s) {
	if (mode == 1) return b * s;
	if (mode == 2) return b + s - b * s;
	if (mode == 3) return hard(s, b);
	if (mode == 4) return min(b, s);
	if (mode == 5) return max(b, s);
	if (mode == 6) return burn(b, s);
	if (mode == 7) return dodge(b, s);
	if (mode == 8) return hard(b, s);
	if (mode == 9) return soft(b, s);
	if (mode == 10) return abs(b - s);
	if (mode == 11) return min(1.0, b + s);
	if (mode == 12) return max(0.0, b - s);
	return s;
}
"
const BLEND_SHADER := "shader_type canvas_item;
uniform sampler2D under : hint_screen_texture, filter_nearest;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
" + BLEND_FUNCS + "
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec4 src = vec4(t.rgb / max(t.a, 0.001), t.a) * tint;
	vec4 dst = texture(under, SCREEN_UV);
	vec3 cb = dst.rgb / max(dst.a, 0.001);
	vec3 mixed = vec3(one(cb.r, src.r), one(cb.g, src.g), one(cb.b, src.b));
	COLOR = vec4(mix(src.rgb, mixed, dst.a), src.a);
}
"
## The same while the stroke is drawn, on the wet layer over its own: the layer read by
## page place (its texture lies at layer_rect; the wet one covers the page).
const WET_BLEND_SHADER := "shader_type canvas_item;
uniform sampler2D layer_tex : filter_linear;
uniform vec4 layer_rect;
uniform vec2 page;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
" + BLEND_FUNCS + "
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	vec4 src = vec4(t.rgb / max(t.a, 0.001), t.a) * tint;
	vec2 luv = (UV * page - layer_rect.xy) / layer_rect.zw;
	vec4 dst = (luv.x < 0.0 || luv.y < 0.0 || luv.x > 1.0 || luv.y > 1.0) ? vec4(0.0) : texture(layer_tex, luv);
	vec3 cb = dst.rgb / max(dst.a, 0.001);
	vec3 mixed = vec3(one(cb.r, src.r), one(cb.g, src.g), one(cb.b, src.b));
	COLOR = vec4(mix(src.rgb, mixed, dst.a), src.a);
}
"

static var _material: ShaderMaterial
static var _blend_materials := {}
static var _wet_materials := {}


static func wet_material(blend: String) -> ShaderMaterial:
	if not _wet_materials.has(blend):
		var sh := Shader.new()
		sh.code = WET_BLEND_SHADER
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("mode", BLENDS.find(blend))
		_wet_materials[blend] = m
	return _wet_materials[blend]
var _pending: Array = []  # [texture, origin, opacity]
var _has_commands := false  # the last redraw laid something, still held by the canvas item
var _blended := {}  # blending mode -> the child that lays bakes in it


func _ready() -> void:
	if _material == null:
		var sh := Shader.new()
		sh.code = SHADER
		_material = ShaderMaterial.new()
		_material.shader = sh
	if material == null:
		material = _material


## `rect` on the page: a bake at the screen's resolution is drawn into the
## same page rect as one at the page's.
func lay(tex: Texture2D, rect: Rect2, opacity: float, blend := "normal") -> void:
	if blend != "normal" and BLENDS.has(blend):
		_blender(blend).lay(tex, rect, opacity)
		return
	_pending.append([tex, rect, opacity])
	queue_redraw()


## One child a mode, each with its shader: a node draws with one material.
func _blender(blend: String) -> BakeDrawer:
	if not _blended.has(blend):
		if not _blend_materials.has(blend):
			var sh := Shader.new()
			sh.code = BLEND_SHADER
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("mode", BLENDS.find(blend))
			_blend_materials[blend] = m
		var child := BakeDrawer.new()
		child.material = _blend_materials[blend]
		add_child(child)
		_blended[blend] = child
	return _blended[blend]


func _process(_delta: float) -> void:
	if _has_commands or not _pending.is_empty():
		queue_redraw()  # an empty redraw drops what was drawn last frame


func _draw() -> void:
	_has_commands = not _pending.is_empty()
	for job in _pending:
		draw_texture_rect(job[0], job[1], false, Color(1, 1, 1, job[2]))
	_pending.clear()

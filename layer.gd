class_name Layer
extends RefCounted

## One layer: its strokes as vector data, the raster cache they are painted
## into (a transparent SubViewport that is never cleared, shown by a Sprite2D
## on the page), and the index the eraser and selection search.
##
## Strokes are never changed in place, so undo hands a layer an earlier list
## and set_strokes() repaints only around what differs.

signal flushed(layer: Layer)  # a repaint went out: the layer shows its strokes as they are (itself as the argument: bound at connect time it held itself and was never freed)

var title := "Layer"
## "vector": strokes stay editable, the eraser cuts to crossings.
## "raster": painted pixels, a pixel eraser and the paint bucket.
## "frames": comic panels (Frame items), drawn whole by a FramesPainter.
## "adjust": no content of its own; changes everything under it (levels,
## hue/saturation, curves, invert), see ADJUST_SHADER.
var kind := "vector"
var strokes: Array[Stroke] = []
## An animated layer's drawing in each frame (Array[Stroke] each; empty when
## the layer is not animated). The frame on show lives in `strokes`, its slot
## here is out of date until the frame changes (see main.gd's _cels_of).
var cels: Array = []
var index := StrokeIndex.new()
var ink: SubViewport
var _laying: Stroke = null  # a stroke lay_on_top is putting down
var _page := Vector2i.ONE  # the page's size in pixels
## The part of the page the layer's viewport covers: what its strokes reach,
## in whole TILEs. A drawing on a big page holds only the parts it is drawn
## on, layer by layer (a 10000 px page took 400 MB a layer, whatever was on
## it). The viewport draws in page coordinates all the same (its canvas
## transform), and the sprite shows it in place (its offset, so keyframes
## can move the sprite as they like). Kinds that draw the whole page
## (frames, pose, adjust) cover it all.
var _area := Rect2i()
const TILE := 512
## Every growth lays all the strokes again (about a millisecond each), so a layer with this many
## takes the whole page at its next growth, if the page is small enough to afford it (pixels).
const WHOLE_PAGE_STROKES := 60
const WHOLE_PAGE_MAX := 12_000_000
signal area_changed  # the area moved or changed size: what reads its texture by page place must know
var painter: RunPainter
var frames_painter: FramesPainter  # only on a frames layer
var pose_view: PoseView  # only on a pose layer: its one item is a PoseItem
var region: RegionRepaint
var sprite: Sprite2D
var dirty := Rect2()  # the part of the layer to repaint this frame
var _dirty_parts: Array[Rect2] = []  # what within it changed, in small boxes (see _parts_of)
## Sharp at any zoom (a vector layer's lines, as CSP keeps them): past 100%
## the layer's page-sized image would be stretched and soft, so the strokes
## on screen are painted again at the screen's resolution, into `sharp`,
## and shown through `sharp_sprite` (a child of the layer's sprite, so the
## stack and the opacity hold) in its place. Made when wanted, freed after.
var sharp: SubViewport
var sharp_painter: RunPainter
var sharp_sprite: Sprite2D
var _sharp_holder: Node2D
var _sharp_xform := Transform2D.IDENTITY  # the view it was painted for
var _sharp_state := ""  # "" off, "painting", "shown", "stale" (the view moved since)
var _sharp_wait := 0
var _sharp_began := 0  # for PENSHARP: how long a new view took to show sharp
var _sharp_bakes := {}  # Stroke -> [SubViewport, page rect, ready]: translucent strokes baked at the screen's resolution
var _sharp_scale := 0.0  # the zoom those bakes were made for
var _sharp_region: RegionRepaint  # a dirty part repainted on the sharp image too, so an erase keeps it sharp
## The sharp image no longer matches the layer (a stroke laid, the whole layer repainted): the
## next _paint_sharp paints it again. A part repainted on it as well (an erase) leaves it so.
var sharp_behind := false
var _sharp_back := []  # the other sharp image (_new_sharp_slot), a repaint painted into it out of sight
var _sharp_back_wait := -1  # frames since its painting went out; -1: none under way
var _sharp_back_xform := Transform2D.IDENTITY  # the view the back image is painted for
var _sharp_pending := Rect2()  # a part to repaint on the sharp image once its translucent strokes' bakes are ready
var _full := false  # a repaint of the whole layer is waiting on bakes
var _veiled := false  # back from history and painted again: hidden until done, not shown stroke by stroke
var _veil_frames := 0
const VEIL_MOST := 240  # frames: a repaint stuck that long shows what it has rather than nothing


func _show_sprite() -> void:
	sprite.visible = visible and shown_by_folders and kind != "folder" and not _veiled
var visible := true:
	set(v):
		visible = v
		_show_sprite()
var opacity := 1.0:
	set(v):
		opacity = clampf(v, 0.0, 1.0)
		_style()
## How the layer combines with what is under it, as Krita and CSP name the
## modes (the hue, saturation, colour and luminosity ones by the W3C
## compositing formulas, which are Photoshop's and CSP's).
var blend := "normal":
	set(v):
		blend = v
		_style()

const BLENDS := ["normal", "multiply", "screen", "overlay", "add", "darken", "lighten", "color_burn", "color_dodge",
		"linear_burn", "soft_light", "hard_light", "difference", "hue", "saturation", "color", "luminosity",
		# CSP's others (glow dodge and add glow differ from dodge and add only where the layer is part clear).
		"subtract", "darker_color", "glow_dodge", "add_glow", "lighter_color", "vivid_light", "linear_light", "pin_light",
		"hard_mix", "exclusion", "divide"]
## A fresh copy of the page under it, for a layer that reads it (see
## reads_under): Godot copies the screen once, before the first item that
## reads it, so a second such layer saw the page as it was before the first.
var backbuffer: BackBufferCopy
const ADJUSTS := ["levels", "hsv", "curves", "invert", "bc", "balance", "threshold", "posterize", "gradient_map"]
## An adjustment layer's shader: what is under it, changed.
const ADJUST_SHADER := "shader_type canvas_item;\nuniform sampler2D under : hint_screen_texture, filter_linear;\nuniform int kind = 0;\nuniform float lo = 0.0;\nuniform float hi = 1.0;\nuniform float gamma = 1.0;\nuniform float hue = 0.0;\nuniform float sat = 1.0;\nuniform float val = 1.0;\nuniform sampler2D lut : filter_linear;\nuniform float opacity = 1.0;\nuniform float bright = 0.0;\nuniform float contrast = 1.0;\nuniform float cr = 0.0;\nuniform float mg = 0.0;\nuniform float yb = 0.0;\nuniform float thresh = 0.5;\nuniform float steps = 4.0;\nuniform vec4 map_dark : source_color;\nuniform vec4 map_light : source_color;\nuniform sampler2D map_lut : filter_linear;\nuniform bool clipped = false;\nuniform sampler2D clip_base : filter_linear;\nuniform vec4 clip_rect = vec4(0.0, 0.0, 1.0, 1.0);\nuniform bool masked = false;\nuniform sampler2D mask_tex : filter_linear;\nuniform vec4 mask_rect = vec4(0.0, 0.0, 1.0, 1.0);\nvarying vec2 page;\nvoid vertex() {\n\tpage = VERTEX;\n}\nvec3 rgb2hsv(vec3 c) {\n\tvec4 K = vec4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);\n\tvec4 p = mix(vec4(c.bg, K.wz), vec4(c.gb, K.xy), step(c.b, c.g));\n\tvec4 q = mix(vec4(p.xyw, c.r), vec4(c.r, p.yzx), step(p.x, c.r));\n\tfloat d = q.x - min(q.w, q.y);\n\treturn vec3(abs(q.z + (q.w - q.y) / (6.0 * d + 1e-10)), d / (q.x + 1e-10), q.x);\n}\nvec3 hsv2rgb(vec3 c) {\n\tvec3 p = abs(fract(c.xxx + vec3(1.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0);\n\treturn c.z * mix(vec3(1.0), clamp(p - 1.0, 0.0, 1.0), c.y);\n}\nvoid fragment() {\n\tvec3 b = texture(under, SCREEN_UV).rgb;\n\tvec3 r = b;\n\tif (kind == 0) r = pow(clamp((b - lo) / max(hi - lo, 0.001), 0.0, 1.0), vec3(1.0 / max(gamma, 0.01)));\n\telse if (kind == 1) {\n\t\tvec3 h = rgb2hsv(b);\n\t\th.x = fract(h.x + hue);\n\t\th.y = clamp(h.y * sat, 0.0, 1.0);\n\t\th.z = clamp(h.z * val, 0.0, 1.0);\n\t\tr = hsv2rgb(h);\n\t}\n\telse if (kind == 2) r = vec3(texture(lut, vec2(b.r, 0.5)).r, texture(lut, vec2(b.g, 0.5)).g, texture(lut, vec2(b.b, 0.5)).b);\n\telse if (kind == 3) r = 1.0 - b;\n\telse if (kind == 4) r = clamp((b - 0.5) * contrast + 0.5 + bright, 0.0, 1.0);\n\telse if (kind == 5) r = clamp(b + vec3(cr, mg, yb), 0.0, 1.0);\n\telse if (kind == 6) r = vec3(step(thresh, dot(b, vec3(0.299, 0.587, 0.114))));\n\telse if (kind == 7) r = min(floor(b * steps) / max(steps - 1.0, 1.0), vec3(1.0));\n\telse r = texture(map_lut, vec2(dot(b, vec3(0.299, 0.587, 0.114)), 0.5)).rgb;\n\tfloat k = opacity;\n\tif (clipped) {\n\t\tvec2 u = (page - clip_rect.xy) / clip_rect.zw;\n\t\tk *= texture(clip_base, u).a * step(0.0, u.x) * step(0.0, u.y) * step(u.x, 1.0) * step(u.y, 1.0);\n\t}\n\tif (masked) {\n\t\tvec2 u = (page - mask_rect.xy) / mask_rect.zw;\n\t\tk *= 1.0 - texture(mask_tex, u).a * step(0.0, u.x) * step(0.0, u.y) * step(u.x, 1.0) * step(u.y, 1.0);\n\t}\n\tCOLOR = vec4(r, k);\n}\n"
static var _adjust_shader: Shader
## An adjustment layer's settings: "kind" (one of ADJUSTS) and its values.
var adjust := {"kind": "levels", "lo": 0.0, "hi": 1.0, "gamma": 1.0, "hue": 0.0, "sat": 1.0, "val": 1.0, "curve": "0,0;1,1;",
		"bright": 0.0, "contrast": 1.0, "cr": 0.0, "mg": 0.0, "yb": 0.0, "thresh": 0.5, "steps": 4.0,
		"map_dark": Color(0.1, 0.05, 0.25), "map_light": Color(1.0, 0.85, 0.6),
		"curve_r": "0,0;1,1;", "curve_g": "0,0;1,1;", "curve_b": "0,0;1,1;", "map_stops": []}
## Screentone densities, in lines per inch at the page's 300 dpi (CSP's usual ones); 0 is off.
const TONES := [0, 30, 40, 50, 55, 60, 65, 70, 75, 80, 85, 100, 120, 150]
## Screentone patterns, as the shader numbers them, and the angles offered.
const TONE_PATTERNS := ["dots", "lines", "cross", "noise", "square", "diamond", "ellipse", "star", "heart", "flower", "plus", "sugar plum"]  # CSP's dot shapes among them
const TONE_ANGLES := [45, 0, 15, 30, 60, 75, 90]
var tone_pattern := "dots":
	set(v):
		tone_pattern = v
		_style()
var tone_angle := 45:
	set(v):
		tone_angle = v
		_style()
var tone_offset := Vector2.ZERO:  # the screen moved under the paint, in page px (CSP's tone position)
	set(v):
		tone_offset = v
		_style()
var tone_lpi := 0:
	set(v):
		tone_lpi = v
		_style()
var tone_by_opacity := false:  # CSP's reflect layer opacity: the opacity makes the dots smaller, not fainter
	set(v):
		tone_by_opacity = v
		_style()
## A clipping mask: the layer shows only where the layer it clips to (the
## nearest unclipped one below, set by the canvas) has ink, as in CSP.
var clipped := false:
	set(v):
		clipped = v
		_style()
var clip_base: Layer:
	set(v):
		if clip_base and clip_base.area_changed.is_connected(_style):
			clip_base.area_changed.disconnect(_style)
		clip_base = v
		if v and not v.area_changed.is_connected(_style):
			v.area_changed.connect(_style)
		_style()
var locked := false  # nothing is drawn on, erased from or edited on it
var alpha_lock := false  # CSP's "lock transparent pixels": paint lands only where there is paint
var reference := false  # CSP's reference layer: what the bucket and magic wand look at
## CSP's layer colour: the layer shown in one colour, dark as it and white
## as white (the blue sketch under the inks). Alpha 0 is off.
var tint := Color(0, 0, 0, 0):
	set(v):
		tint = v
		_style()
## CSP's border effect: an outline this many px wide round what is drawn, in
## border_color. 0 is off.
var border := 0.0:
	set(v):
		border = v
		if _bounded() and is_instance_valid(sprite):
			_fit_area()  # the outline reaches past the strokes: room for it
		_style()
## CSP's expression colour: "color", "grey", or "mono" (black or white,
## and either there or not: line art for print).
var expression := "color":
	set(v):
		expression = v
		_style()
## CSP's watercolour edge: the paint darker towards its edges over this many px, as
## watercolour dries. 0 is off.
var watercolor := 0.0:
	set(v):
		watercolor = v
		_style()
## The edge's look: "opacity" (how much more solid it gets, 0.4 as it was), "darkness" (0.55)
## and "blur" (0 crisp .. 1 spread over twice the width).
var watercolor_opts := {}:
	set(v):
		watercolor_opts = v
		_style()
var border_color := Color.WHITE:
	set(v):
		border_color = v
		_style()
var draft := false  # CSP's draft layer: shown, but left out of exports and of what the bucket sees
var folder: Layer  # the folder it is in, or null
## CSP's frame folder: a folder given a panel (its index among the frames
## layer's panels; -1 none) shows what is inside it only within that panel.
var panel := -1
## The panel a layer is clipped to (from its folders; main.gd sets it): a
## page-sized mask, white inside the panel. null: not clipped to one.
var panel_mask: Texture2D:
	set(v):
		if v == panel_mask:
			return
		panel_mask = v
		_style()
var collapsed := false  # a folder's layers hidden in the list
var anim_folder := false  # CSP's animation folder: the layers in it share one cel timing
## A folder whose layers blend among themselves first, the result laid with its own blend and
## opacity (CSP's folder in a mode); off, it passes through (CSP's Through).
var group_blend := false
## A folder's visibility and opacity reach the layers inside it.
var shown_by_folders := true:
	set(v):
		shown_by_folders = v
		_show_sprite()
## CSP EX's keyframes on a layer: frame -> {"x", "y" (px moved), "scale",
## "turn" (radians, round the page's middle), "opacity"}; between keys the
## layer glides (see main.gd's _key_at).
var keys := {}
## CSP's layer mask keyframes: the mask's own place over frames (as `keys`, less the opacity),
## moving it across the layer; none, it goes with the layer.
var mask_keys := {}
## Who it is across saves (layer comps name layers by it): made at random,
## kept in the file.
var uid := 0
## CSP's file object: the picture file this layer shows, read again when it changes; "" for none.
var linked := ""
var linked_time := 0
var group_opacity := 1.0:
	set(v):
		group_opacity = v
		_style()
## CSP's show mask area: what the mask hides tinted over the layer instead of hidden (on
## screen only, not saved).
var cel_names := {}  # CSP's cel names: own cel number -> its name
var mask_on := true:  # CSP's Enable mask: off, the layer shows whole, the mask kept
	set(v):
		mask_on = v
		_style()
var mask_linked := true  # CSP's link mask to layer: moving the layer moves its mask too
static var mask_tint := Color(0.55, 0.25, 0.9, 0.6)  # Settings > Canvas: the mask area's colour and opacity when shown
var show_mask := false:
	set(v):
		show_mask = v
		_style()
## A layer mask: a raster layer of its own, never shown, whose ink hides
## this layer where it is painted (and the eraser shows it again).
var mask: Layer:
	set(v):
		if mask and mask.area_changed.is_connected(_style):
			mask.area_changed.disconnect(_style)
		mask = v
		if v and not v.area_changed.is_connected(_style):
			v.area_changed.connect(_style)
		_style()
## Blend modes other than normal are a shader reading what is under the
## layer (the screen behind its sprite): the fixed blend modes ignore alpha,
## and a multiply over the layer's empty, transparent pixels would turn them
## black.
## Any mode but normal reads what is under the layer and combines here.
## Tone, CSP's layer property, turns the layer into halftone dots: density
## from its grey (and alpha), dots on a rotated grid fixed to the page.
const LAYER_SHADER := "shader_type canvas_item;\nrender_mode blend_premul_alpha;\nuniform sampler2D under : hint_screen_texture, filter_linear;\nuniform int mode = 0;\nuniform float opacity = 1.0;\nuniform float tone_cell = 0.0;\nuniform float tone_angle = 0.785398;\nuniform vec2 tone_offset = vec2(0.0);\nuniform int tone_pattern = 0;\nuniform bool tone_by_opacity = false;\nuniform bool clipped = false;\nuniform bool clip_under = false;\nuniform bool masked = false;\nuniform bool show_mask = false;\nuniform vec4 mask_tint = vec4(0.55, 0.25, 0.9, 0.6);\nuniform sampler2D mask_tex : filter_linear;\nuniform sampler2D clip_base : filter_linear;\nuniform vec4 clip_rect = vec4(0.0, 0.0, 1.0, 1.0);\nuniform vec4 mask_rect = vec4(0.0, 0.0, 1.0, 1.0);\nuniform vec2 mask_x = vec2(1.0, 0.0);\nuniform vec2 mask_y = vec2(0.0, 1.0);\nuniform vec2 mask_o = vec2(0.0);\nfloat in_rect(vec2 u) { return step(0.0, u.x) * step(0.0, u.y) * step(u.x, 1.0) * step(u.y, 1.0); }\nuniform vec4 tint = vec4(0.0);\nuniform bool paneled = false;\nuniform bool erasing = false;\nuniform bool keeping = false;\nuniform sampler2D keep_tex : filter_nearest;\nuniform sampler2D before_tex : filter_nearest;\nuniform sampler2D erase_tex : filter_linear;\nuniform float erase_k = 1.0;\nuniform sampler2D panel_tex : filter_linear;\nuniform int expression = 0;\nuniform vec2 page_size = vec2(1.0);\nuniform bool sharp = false;\nuniform vec2 sharp_x = vec2(1.0, 0.0);\nuniform vec2 sharp_y = vec2(0.0, 1.0);\nuniform vec2 sharp_o = vec2(0.0);\nvarying vec2 page_uv;\nuniform float border = 0.0;\nuniform vec4 border_color : source_color = vec4(1.0);\nuniform float wc_edge = 0.0;\nuniform float wc_dark = 0.55;\nuniform float wc_alpha = 0.4;\nuniform float wc_blur = 0.0;\nvarying vec2 page;\nfloat lum(vec3 c) { return dot(c, vec3(0.3, 0.59, 0.11)); }\nvec3 clipc(vec3 c) {\n\tfloat l = lum(c);\n\tfloat n = min(min(c.r, c.g), c.b);\n\tfloat x = max(max(c.r, c.g), c.b);\n\tif (n < 0.0) c = l + (c - l) * l / max(l - n, 0.00001);\n\tif (x > 1.0) c = l + (c - l) * (1.0 - l) / max(x - l, 0.00001);\n\treturn c;\n}\nvec3 setlum(vec3 c, float l) { return clipc(c + (l - lum(c))); }\nfloat sat(vec3 c) { return max(max(c.r, c.g), c.b) - min(min(c.r, c.g), c.b); }\nvec3 setsat(vec3 c, float s) {\n\tfloat mn = min(min(c.r, c.g), c.b);\n\tfloat mx = max(max(c.r, c.g), c.b);\n\treturn mx > mn ? (c - mn) * s / (mx - mn) : vec3(0.0);\n}\nvec3 softlight(vec3 b, vec3 s) {\n\tvec3 d = mix(sqrt(b), ((16.0 * b - 12.0) * b + 4.0) * b, step(b, vec3(0.25)));\n\treturn mix(b + (2.0 * s - 1.0) * (d - b), b - (1.0 - 2.0 * s) * b * (1.0 - b), step(s, vec3(0.5)));\n}\nvoid vertex() {\n\tpage = sharp ? sharp_x * VERTEX.x + sharp_y * VERTEX.y + sharp_o : VERTEX;\n\tpage_uv = page / page_size;\n}\nvoid fragment() {\n\tvec4 s = texture(TEXTURE, UV);\n\tif (keeping) s = mix(texture(before_tex, page_uv), s, texture(keep_tex, page_uv).r);\n\ts.rgb = s.rgb / max(s.a, 0.0001);\n\tif (expression == 1) s.rgb = vec3(dot(s.rgb, vec3(0.299, 0.587, 0.114)));\n\telse if (expression == 2) {\n\t\ts.rgb = vec3(step(0.5, dot(s.rgb, vec3(0.299, 0.587, 0.114))));\n\t\ts.a = step(0.5, s.a);\n\t}\n\tif (tint.a > 0.0) s.rgb = mix(tint.rgb, vec3(1.0), dot(s.rgb, vec3(0.299, 0.587, 0.114)));\n\tif (wc_edge > 0.0 && s.a > 0.0) {\n\t\tfloat around = 0.0;\n\t\tfor (int k = 0; k < 16; k++) {\n\t\t\tvec2 d = vec2(cos(float(k) * 0.7854), sin(float(k) * 0.7854)) * TEXTURE_PIXEL_SIZE * wc_edge * (k < 8 ? 1.0 : 0.5);\n\t\t\taround += texture(TEXTURE, UV + d).a;\n\t\t}\n\t\tfloat edge = clamp((1.0 - around / 16.0 / s.a) * 1.6, 0.0, 1.0);\n\t\tif (wc_blur > 0.0) {\n\t\t\tfloat far = 0.0;\n\t\t\tfor (int k = 0; k < 8; k++) {\n\t\t\t\tvec2 d = vec2(cos(float(k) * 0.7854 + 0.39), sin(float(k) * 0.7854 + 0.39)) * TEXTURE_PIXEL_SIZE * wc_edge * (1.0 + wc_blur);\n\t\t\t\tfar += texture(TEXTURE, UV + d).a;\n\t\t\t}\n\t\t\tedge = mix(edge, clamp((1.0 - far / 8.0 / s.a) * 1.6, 0.0, 1.0), 0.5);\n\t\t}\n\t\ts.rgb *= 1.0 - wc_dark * edge;\n\t\ts.a = min(1.0, s.a * (1.0 + wc_alpha * edge));\n\t}\n\tif (border > 0.0) {\n\t\tfloat ring = 0.0;\n\t\tfor (int k = 0; k < 16; k++) {\n\t\t\tvec2 d = vec2(cos(float(k) * 0.3927), sin(float(k) * 0.3927)) * TEXTURE_PIXEL_SIZE * border;\n\t\t\tring = max(ring, max(texture(TEXTURE, UV + d).a, texture(TEXTURE, UV + d * 0.5).a));\n\t\t}\n\t\ts.rgb = mix(border_color.rgb, s.rgb, s.a);\n\t\ts.a = max(s.a, ring);\n\t}\n\tif (clipped) {\n\t\tvec2 u = (page - clip_rect.xy) / clip_rect.zw;\n\t\ts.a *= texture(clip_base, u).a * in_rect(u);\n\t}\n\tif (clip_under) s.a *= texture(under, SCREEN_UV).a;\n\tif (masked) {\n\t\tvec2 mp = mask_x * page.x + mask_y * page.y + mask_o;\n\t\tvec2 u = (mp - mask_rect.xy) / mask_rect.zw;\n\t\tfloat mk = texture(mask_tex, u).a * in_rect(u);\n\t\tif (show_mask) {\n\t\t\tfloat a = max(s.a, mk * mask_tint.a);\n\t\t\ts.rgb = mix(s.rgb, mask_tint.rgb, mk * mask_tint.a / max(a, 0.001));\n\t\t\ts.a = a;\n\t\t} else s.a *= 1.0 - mk;\n\t}\n\tif (paneled) s.a *= texture(panel_tex, page_uv).r;\n\tif (erasing) s.a *= 1.0 - texture(erase_tex, page_uv).a * erase_k;\n\tif (tone_cell > 0.0) {\n\t\tfloat density = s.a * (1.0 - dot(s.rgb, vec3(0.299, 0.587, 0.114))) * (tone_by_opacity ? opacity : 1.0);\n\t\tvec2 q = mat2(vec2(cos(tone_angle), sin(tone_angle)), vec2(-sin(tone_angle), cos(tone_angle))) * (page - tone_offset) / tone_cell;\n\t\tfloat ink = 0.0;\n\t\tif (tone_pattern == 0) {\n\t\t\tfloat d = length(fract(q) - 0.5);\n\t\t\tfloat radius = sqrt(density / 3.14159);\n\t\t\tfloat aa = max(fwidth(d), 0.02);\n\t\t\tink = 1.0 - smoothstep(radius - aa, radius + aa, d);\n\t\t} else if (tone_pattern == 1 || tone_pattern == 2) {\n\t\t\tfloat each = tone_pattern == 2 ? 1.0 - sqrt(1.0 - density) : density;\n\t\t\tfloat d = abs(fract(q.y) - 0.5);\n\t\t\tfloat aa = max(fwidth(d), 0.02);\n\t\t\tink = 1.0 - smoothstep(each * 0.5 - aa, each * 0.5 + aa, d);\n\t\t\tif (tone_pattern == 2) {\n\t\t\t\tfloat e = abs(fract(q.x) - 0.5);\n\t\t\t\tink = max(ink, 1.0 - smoothstep(each * 0.5 - aa, each * 0.5 + aa, e));\n\t\t\t}\n\t\t} else if (tone_pattern == 4) {\n\t\t\tvec2 f = abs(fract(q) - 0.5);\n\t\t\tfloat d = max(f.x, f.y);\n\t\t\tfloat half_side = sqrt(density) * 0.5;\n\t\t\tfloat aa = max(fwidth(d), 0.02);\n\t\t\tink = 1.0 - smoothstep(half_side - aa, half_side + aa, d);\n\t\t} else if (tone_pattern == 5) {\n\t\t\tvec2 f = abs(fract(q) - 0.5);\n\t\t\tfloat d = f.x + f.y;\n\t\t\tfloat reach = sqrt(density * 0.5);\n\t\t\tfloat aa = max(fwidth(d), 0.02);\n\t\t\tink = 1.0 - smoothstep(reach - aa, reach + aa, d);\n\t\t} else if (tone_pattern == 6) {\n\t\t\tfloat d = length((fract(q) - 0.5) * vec2(1.0, 1.6));\n\t\t\tfloat reach = sqrt(density * 1.6 / 3.14159);\n\t\t\tfloat aa = max(fwidth(d), 0.02);\n\t\t\tink = 1.0 - smoothstep(reach - aa, reach + aa, d);\n\t\t} else if (tone_pattern >= 7) {\n\t\t\tvec2 p = fract(q) - 0.5;\n\t\t\tfloat area = tone_pattern == 7 ? 1.4792 : tone_pattern == 8 ? 2.087 : tone_pattern == 9 ? 2.1781 : tone_pattern == 10 ? 2.31 : 2.8151;\n\t\t\tfloat r = min(sqrt(density / area), 0.5);\n\t\t\tfloat f;\n\t\t\tif (tone_pattern == 10) {\n\t\t\t\tvec2 b = abs(p);\n\t\t\t\tf = min(max(b.x, b.y / 0.35), max(b.x / 0.35, b.y));\n\t\t\t} else {\n\t\t\t\tvec2 h = tone_pattern == 8 ? vec2(p.x, -p.y) + vec2(0.0, -0.685) * r : p;\n\t\t\t\tfloat a = atan(h.y, h.x);\n\t\t\t\tfloat edge;\n\t\t\t\tif (tone_pattern == 7) edge = 0.45 + 0.55 * pow(abs(cos(2.5 * a + 3.927)), 4.0);\n\t\t\t\telse if (tone_pattern == 8) edge = (2.0 - 2.0 * sin(a) + sin(a) * sqrt(abs(cos(a))) / (sin(a) + 1.4)) / 2.45;\n\t\t\t\telse if (tone_pattern == 9) edge = 0.5 + 0.5 * abs(cos(2.5 * a + 3.927));\n\t\t\t\telse edge = 0.85 + 0.15 * abs(cos(6.0 * a));\n\t\t\t\tf = length(h) / edge;\n\t\t\t}\n\t\t\tfloat aa = clamp(fwidth(f), 0.02, 0.06);\n\t\t\tink = 1.0 - smoothstep(r - aa, r + aa, f);\n\t\t} else {\n\t\t\tfloat h = fract(sin(dot(floor(q * 2.0), vec2(12.9898, 78.233))) * 43758.5453);\n\t\t\tink = step(h, density);\n\t\t}\n\t\ts = vec4(0.0, 0.0, 0.0, ink * step(0.004, density));\n\t}\n\tvec3 b = texture(under, SCREEN_UV).rgb;\n\tvec3 r = s.rgb;\n\tif (mode == 1) r = b * s.rgb;\n\telse if (mode == 2) r = 1.0 - (1.0 - b) * (1.0 - s.rgb);\n\telse if (mode == 3) r = mix(2.0 * b * s.rgb, 1.0 - 2.0 * (1.0 - b) * (1.0 - s.rgb), step(0.5, b));\n\telse if (mode == 4) r = min(b + s.rgb, vec3(1.0));\n\telse if (mode == 5) r = min(b, s.rgb);\n\telse if (mode == 6) r = max(b, s.rgb);\n\telse if (mode == 7) r = mix(1.0 - min(vec3(1.0), (1.0 - b) / max(s.rgb, vec3(0.00001))), vec3(1.0), step(vec3(0.99999), b));\n\telse if (mode == 8) r = mix(min(vec3(1.0), b / max(1.0 - s.rgb, vec3(0.00001))), vec3(0.0), step(b, vec3(0.00001)));\n\telse if (mode == 9) r = max(b + s.rgb - 1.0, vec3(0.0));\n\telse if (mode == 10) r = softlight(b, s.rgb);\n\telse if (mode == 11) r = mix(2.0 * b * s.rgb, 1.0 - 2.0 * (1.0 - b) * (1.0 - s.rgb), step(0.5, s.rgb));\n\telse if (mode == 12) r = abs(b - s.rgb);\n\telse if (mode == 13) r = setlum(setsat(s.rgb, sat(b)), lum(b));\n\telse if (mode == 14) r = setlum(setsat(b, sat(s.rgb)), lum(b));\n\telse if (mode == 15) r = setlum(s.rgb, lum(b));\n\telse if (mode == 16) r = setlum(b, lum(s.rgb));\n\telse if (mode == 17) r = max(b - s.rgb, vec3(0.0));\n\telse if (mode == 18) r = lum(s.rgb) < lum(b) ? s.rgb : b;\n\telse if (mode == 19) r = mix(min(vec3(1.0), b / max(1.0 - s.rgb, vec3(0.00001))), vec3(0.0), step(b, vec3(0.00001)));\n\telse if (mode == 20) r = min(b + s.rgb, vec3(1.0));\n\telse if (mode == 21) r = lum(s.rgb) > lum(b) ? s.rgb : b;\n\telse if (mode == 22) r = mix(1.0 - min(vec3(1.0), (1.0 - b) / max(2.0 * s.rgb, vec3(0.00001))), min(vec3(1.0), b / max(2.0 * (1.0 - s.rgb), vec3(0.00001))), step(0.5, s.rgb));\n\telse if (mode == 23) r = clamp(b + 2.0 * s.rgb - 1.0, 0.0, 1.0);\n\telse if (mode == 24) r = mix(min(b, 2.0 * s.rgb), max(b, 2.0 * s.rgb - 1.0), step(0.5, s.rgb));\n\telse if (mode == 25) r = step(vec3(1.0), b + s.rgb);\n\telse if (mode == 26) r = b + s.rgb - 2.0 * b * s.rgb;\n\telse if (mode == 27) r = min(vec3(1.0), b / max(s.rgb, vec3(0.00001)));\n\tfloat op = tone_cell > 0.0 && tone_by_opacity ? 1.0 : opacity;\n\tCOLOR = vec4(r * s.a * op, s.a * op);\n\tif (mode == 19 || mode == 20) {\n\t\tfloat k = s.a * op;\n\t\tvec3 g = s.rgb * k;\n\t\tvec3 t = mode == 20 ? min(b + g, vec3(1.0)) : mix(min(vec3(1.0), b / max(1.0 - g, vec3(0.00001))), vec3(0.0), step(b, vec3(0.00001)));\n\t\tCOLOR = vec4(t - b * (1.0 - k), k);\n\t}\n}\n"

static var _blend_shader: Shader
static var _premul: CanvasItemMaterial


## For showing a viewport's texture as it really is (colour times alpha).
static func layer_shader() -> Shader:
	if _blend_shader == null:
		_blend_shader = Shader.new()
		_blend_shader.code = LAYER_SHADER
	return _blend_shader


## Under half size the page shows each layer through smooth_material: viewport textures have no
## mipmaps, and one sample a screen pixel skipped texels (thin lines broke up, tones shimmered).
static var zoomed_out := false
static var _smooth: ShaderMaterial


## premul_material's colour times alpha, averaged over the texels a screen pixel covers.
static func smooth_material() -> ShaderMaterial:
	if _smooth == null:
		_smooth = ShaderMaterial.new()
		_smooth.shader = Shader.new()
		_smooth.shader.code = """shader_type canvas_item;
render_mode blend_premul_alpha;
varying vec4 tint;
void vertex() {
	tint = COLOR;
}
void fragment() {
	vec2 d = fwidth(UV) * 0.25;
	vec4 sum = texture(TEXTURE, UV + vec2(-d.x, -d.y)) + texture(TEXTURE, UV + vec2(d.x, -d.y))
			+ texture(TEXTURE, UV + vec2(-d.x, d.y)) + texture(TEXTURE, UV + vec2(d.x, d.y));
	COLOR = sum * 0.25 * tint;  // the modulate alone: on some GPUs (Android's) COLOR comes in times the texture already
}"""
	return _smooth


var _mask_place := Transform2D.IDENTITY


## Where the mask sits over the layer (its keys at the frame showing): the layer shader reads the
## mask through the inverse.
func set_mask_place(place: Transform2D) -> void:
	_mask_place = place
	if sprite.material is ShaderMaterial and own_shader(sprite.material):
		var inv := place.affine_inverse()
		sprite.material.set_shader_parameter("mask_x", inv.x)
		sprite.material.set_shader_parameter("mask_y", inv.y)
		sprite.material.set_shader_parameter("mask_o", inv.origin)


func restyle() -> void:
	_style()


## Whether a layer's look is its own shader (blend modes, tones...), not a plain way of showing it.
static func own_shader(m: Material) -> bool:
	return m is ShaderMaterial and m != _smooth


static func premul_material() -> CanvasItemMaterial:
	if _premul == null:
		_premul = CanvasItemMaterial.new()
		_premul.blend_mode = CanvasItemMaterial.BLEND_MODE_PREMULT_ALPHA
	return _premul


func _init(name: String, page_size: Vector2, of_kind := "vector") -> void:
	title = name
	kind = of_kind
	uid = randi() | 1
	ink = SubViewport.new()
	ink.transparent_bg = true
	ink.disable_3d = true
	ink.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	ink.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	ink.size = page_size
	_page = Vector2i(page_size)
	_area = Rect2i(Vector2i.ZERO, _page)
	painter = RunPainter.new()
	painter.on_paint = wake
	ink.add_child(painter)
	region = RegionRepaint.new()
	ink.add_child(region)
	if kind == "frames":
		frames_painter = FramesPainter.new()
		frames_painter.page_size = page_size
		frames_painter.paper = CanvasView.PAPER
		ink.add_child(frames_painter)
		ink.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS  # it redraws whole
	if kind == "pose":
		ink.disable_3d = false
		ink.own_world_3d = true
		ink.msaa_3d = Viewport.MSAA_4X
		ink.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		ink.render_target_update_mode = SubViewport.UPDATE_ONCE  # PoseView asks for a frame on each change
		pose_view = PoseView.new()
		ink.add_child(pose_view)
	sprite = Sprite2D.new()
	sprite.texture = ink.get_texture()
	sprite.centered = false
	if kind == "adjust":
		_style()  # its shader from the start: it has no ink to show
	if _bounded():
		_set_area(Rect2i())  # empty: a pixel until it is drawn on


## Puts the layer's viewport under `host` and its sprite under `page`. A
## viewport that left the tree comes back empty, so it is repainted, once its
## first frame is out (ink sent before then is lost).
func attach(host: Node, page: Node) -> void:
	if _parked and ink.get_parent() != null:  # its pixels kept: shown again as they were
		_parked = false
		if mask and mask.is_parked():  # (unstash may have put it back already: not painted again)
			mask.attach_hidden(host)
		if sprite.get_parent() == null:
			page.add_child(sprite)
		wake()
		return
	_parked = false
	_fit_area()  # back from history: painted again below; empty: a pixel until it is drawn on
	ink.size = _area.size if _area.has_area() else Vector2i.ONE
	if ink.get_parent() == null:
		host.add_child(ink)
	ink.canvas_transform = Transform2D(0.0, -Vector2(_area.position))  # page coordinates, over its area
	if mask:
		mask.attach_hidden(host)  # detach took it out with the layer
	if sprite.get_parent() == null:
		page.add_child(sprite)
	_veiled = not strokes.is_empty()
	_veil_frames = 0
	_show_sprite()
	await RenderingServer.frame_post_draw
	repaint()


## For a mask: its viewport rendering under `host`, no sprite on the page.
func attach_hidden(host: Node) -> void:
	if _parked and ink.get_parent() != null:
		_parked = false
		wake()
		return
	_parked = false
	_fit_area()
	ink.size = _area.size if _area.has_area() else Vector2i.ONE
	if ink.get_parent() == null:
		host.add_child(ink)
	ink.canvas_transform = Transform2D(0.0, -Vector2(_area.position))
	await RenderingServer.frame_post_draw
	repaint()


## The page's size in pixels (its viewport may be a pixel while it is empty).
func page_px() -> Vector2i:
	return _page


## The part of the page its viewport covers (see _area); empty while the
## layer has no ink.
func area() -> Rect2i:
	return _area


## Whether its viewport covers only what it draws on (see _area).
func _bounded() -> bool:
	return kind in ["vector", "raster", "mask"] and pose_view == null and frames_painter == null


## A page rect grown out to whole tiles, within the page.
func _tiles(r: Rect2) -> Rect2i:
	var lo := Vector2i((r.position / TILE).floor()) * TILE
	var hi := Vector2i((r.end / TILE).ceil()) * TILE
	return Rect2i(lo, hi - lo).intersection(Rect2i(Vector2i.ZERO, _page))


## What a stroke reaches on the page, with room for its edge and the border effect.
func _reach(s: Stroke) -> Rect2:
	return s.bounds.grow(s.ink_margin() + 4.0 + border)


## The area every stroke needs.
func _needed() -> Rect2i:
	if not _bounded() or _takes_whole_page():
		return Rect2i(Vector2i.ZERO, _page)
	var out := Rect2i()
	for s in strokes:
		var t := _tiles(_reach(s))
		if t.has_area():
			out = t if not out.has_area() else out.merge(t)
	return out


## A crowded layer on a page of modest size covers it all from the start: growing under a new
## stroke clears it and paints every stroke again (near half a second on the tablet with 700).
func _takes_whole_page() -> bool:
	return strokes.size() >= WHOLE_PAGE_STROKES and _page.x * _page.y <= WHOLE_PAGE_MAX


func _fit_area() -> void:
	_set_area(_needed())


## The viewport over `a` from now on, empty: painted whole again.
func _set_area(a: Rect2i) -> void:
	_cancel_regrow()
	if a == _area:
		return
	_area = a
	_drop_snaps()
	if ink.get_parent() != null or not a.has_area():
		ink.size = a.size if a.has_area() else Vector2i.ONE
	if ink.is_inside_tree():  # (out of the tree its canvas is not there to move: attach does it)
		ink.canvas_transform = Transform2D(0.0, -Vector2(a.position))
	sprite.offset = Vector2(a.position)
	_full = true
	area_changed.emit()  # those that read it by page place (a clipped layer, the mask's owner) restyle


## The area grown to take in `r` (a stroke being drawn, or an edit), in
## whole tiles. Growing clears the viewport: everything is laid again.
func _grow_to(r: Rect2) -> void:
	if not _bounded():
		_grow()
		return
	var t := _tiles(r)
	if keep_bounds.has_area():  # a stroke into a selection: what lies outside it is never drawn
		t = t.intersection(keep_bounds)
	if not t.has_area() or _area.encloses(t):
		return
	if _takes_whole_page():
		t = Rect2i(Vector2i.ZERO, _page)
	if _regrow and _regrow_stage <= 2:
		_regrow_to = _regrow_to.merge(t)
	elif _regrow:  # grown already, its copy still on show: the next growth waits for it, painting held
		_regrow_more = _regrow_more.merge(t) if _regrow_more.has_area() else t
		painter.holding = true
	elif _area.has_area() and ink.is_inside_tree() and ink.size == _area.size and not _full and not _veiled and _cached.is_empty() \
			and not region.is_busy():
		_begin_regrow(_area.merge(t))
	else:
		_set_area(t if not _area.has_area() else _area.merge(t))


## A growing layer keeps its pixels: copied out on the GPU, then drawn back into the bigger viewport,
## what is painted meanwhile held. Laying every stroke again took the tablet ~100 ms mid-stroke.
var _regrow: SubViewport  # the copy, while growing
var _regrow_to := Rect2i()
var _regrow_stage := 0
var _regrow_put: Sprite2D  # the copy drawn back, the frame the viewport grows
var _regrow_frame := 0  # the frame it last stepped in: one step a frame, the first the frame after it began
var _regrow_more := Rect2i()  # asked for once grown, while the copy was still drawn back


func _begin_regrow(a: Rect2i) -> void:
	_regrow_to = a
	_regrow_stage = 0
	_regrow_frame = Engine.get_process_frames()
	painter.holding = true
	_regrow = SubViewport.new()
	_regrow.transparent_bg = true
	_regrow.disable_3d = true
	_regrow.size = ink.size
	_regrow.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
	_regrow.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var copy := Sprite2D.new()
	copy.centered = false
	copy.texture = ink.get_texture()
	copy.material = _copy()
	_regrow.add_child(copy)
	ink.add_child(_regrow)
	wake()


## One step a frame: the copy renders once the ink has laid what was pending, then the ink grows
## and draws it back first, under what was held; then the copy goes.
func _step_regrow() -> void:
	if Engine.get_process_frames() == _regrow_frame:
		return
	_regrow_frame = Engine.get_process_frames()
	match _regrow_stage:
		0:
			# What was painted before the hold must be in the ink before the copy: the copy renders
			# ahead of the ink in a frame, so dabs the ink laid in the copy's frame were lost.
			if painter.laying():
				wake()
				return
		1:
			_regrow.render_target_update_mode = SubViewport.UPDATE_ONCE
		2:
			var old := _area
			_area = _regrow_to
			_drop_snaps()
			ink.size = _area.size
			ink.canvas_transform = Transform2D(0.0, -Vector2(_area.position))
			ink.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
			sprite.offset = Vector2(_area.position)
			_regrow_put = Sprite2D.new()
			_regrow_put.centered = false
			_regrow_put.texture = _regrow.get_texture()
			_regrow_put.material = _copy()
			_regrow_put.position = Vector2(old.position)
			ink.add_child(_regrow_put)
			ink.move_child(_regrow_put, 0)
			painter.hold_off()
			area_changed.emit()
			print("PENREGROW layer=%s from=%s to=%s" % [title, old, _area])
		_:
			if _regrow_more.has_area():
				var more := _regrow_more
				_regrow_more = Rect2i()
				_regrow_put.queue_free()
				_regrow_put = null
				_regrow.queue_free()
				_regrow = null
				_begin_regrow(_area.merge(more))  # the paint still held, for the bigger ink
				return
			_cancel_regrow()
			return
	_regrow_stage += 1
	wake()


func _cancel_regrow() -> void:
	_regrow_more = Rect2i()
	if _regrow == null:
		return
	if _regrow_put:
		_regrow_put.queue_free()
		_regrow_put = null
	_regrow.queue_free()
	_regrow = null
	if painter.holding:
		painter.hold_off()

## An empty layer that is only drawn on stroke by stroke: its page-sized
## viewport waits for its first ink (a page of empty layers held a page of
## memory each: 35 MB at A4, 190 MB at 6000 x 8000).
func _idle() -> bool:
	return strokes.is_empty() and _bounded()


## Its viewport at the page's size before any ink goes into it (see _idle);
## grown, it is empty, so everything is laid again.
func _grow() -> void:
	if ink.size == _page:
		return
	ink.size = _page
	_full = true


## Whether the layer's look depends on what is under it: an adjustment, or
## a blend mode other than normal.
func reads_under() -> bool:
	return kind == "adjust" or blend != "normal" or clips_to_folder()


## Clipped onto a folder: drawn in the folder's own picture, kept where that picture has paint.
func clips_to_folder() -> bool:
	return clipped and clip_base != null and clip_base.kind == "folder"


## Out of the drawing (deleted, merged, a page left), kept only for undo:
## its page-sized viewport shrinks to a pixel and its fills let their
## textures go (70 MB a layer on the tablet, a hundred steps of history
## deep); attach makes them again from its strokes.
## Out of sight with its pixels kept, for a drawing left for another tab: attach shows it again
## as it was, nothing repainted (thousands of strokes took seconds, and what was erased showed
## first). Half painted, there is nothing worth keeping: detached instead.
func park() -> void:
	_cancel_regrow()
	if ink.get_parent() == null or not settled() or (mask and not mask.settled()):
		detach()
		return
	_drop_snaps()
	_drop_rest()
	if backbuffer and backbuffer.get_parent():
		backbuffer.get_parent().remove_child(backbuffer)
	if sprite.get_parent():
		sprite.get_parent().remove_child(sprite)
	drop_sharp()
	ink.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_parked = true
	if mask:
		mask.park()


func is_parked() -> bool:
	return _parked


var _parked := false


## `keep_pixels`: its pixels kept, compressed, so undo puts it back as it was instead of laying
## its strokes again (a layer's whole history, what was erased included, shown as it went down).
func detach(keep_pixels := false) -> void:
	_cancel_regrow()
	if keep_pixels and _cached.is_empty():
		var c := pixels_for_cache()
		if not c.is_empty():
			var raw: PackedByteArray = c["bytes"]
			c["size"] = raw.size()
			c["bytes"] = raw.compress(FileAccess.COMPRESSION_ZSTD)
			_cached = c
	_parked = false
	_drop_snaps()
	_drop_rest()
	if backbuffer and backbuffer.get_parent():
		backbuffer.get_parent().remove_child(backbuffer)
	if ink.get_parent():
		ink.get_parent().remove_child(ink)
	if sprite.get_parent():
		sprite.get_parent().remove_child(sprite)
	drop_sharp()
	ink.size = Vector2i.ONE
	for s in strokes:
		if s is Fill:
			s.release_texture()
	if mask:
		mask.detach()


func is_attached() -> bool:
	return sprite.get_parent() != null


## Clears the layer and draws every stroke again from its vectors, once
## every translucent stroke's bake is ready.
func repaint() -> void:
	if _bounded():
		_fit_area()  # it may shrink too: what was erased lets its tiles go
	elif not strokes.is_empty():
		_grow()
	if pose_view:
		pose_view.apply(pose())
		return
	if frames_painter:
		frames_painter.set_frames(strokes)
		wake()
		return
	if not _cached.is_empty():
		var c := _cached
		_cached = {}
		if c.get("area") == _area and c.get("sig") == signature() and _put_cached(c):
			return
		print("PENCACHE stale layer=%s" % title)
	for s in strokes:
		_ensure_bake(s)
	_full = true


var _quiet := 0  # frames since the layer last had anything to paint


## The viewport renders again (it rests while nothing is painted into it: a page-sized viewport
## rendered every frame for nothing cost the tablet's GPU a reload of all its pixels, and twenty
## layers held a drawing at 24 fps doing nothing).
func wake() -> void:
	_quiet = 0
	_rest_stale = true
	if ink.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		ink.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _wake_sharp() -> void:
	_quiet = 0  # it gets its frames to render too: a repaint with nothing left to draw only clears
	if sharp and sharp.render_target_update_mode == SubViewport.UPDATE_DISABLED:
		sharp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


## Nothing waiting to be painted.
func settled() -> bool:
	if pose_view or frames_painter:
		return true
	return not (_full or _regrow or dirty.size != Vector2.ZERO or painter.is_busy() or region.is_busy())


var _stalled := 0  # frames in a row with a repaint still owed (dirty, a full paint, or the sharp image)


## A repaint owed for over a second is stuck on something (a bake never made, a queue never
## drained): it says what (PENSTALL) and makes again whatever bake it waits on, so the layer
## catches up instead of showing a step that undo already took away.
func _watch_stall() -> void:
	var owed := _full or dirty.size != Vector2.ZERO or _sharp_pending.has_area() or painter.backlog() or region.backlog()
	if not owed:
		_stalled = 0
		return
	_stalled += 1
	if _stalled < 60 or _stalled % 120 != 60:
		return
	var area := dirty if dirty.size != Vector2.ZERO else _sharp_pending
	var gone := 0
	var unready := 0
	var dropped := 0
	var sharp_unready := 0
	for s in strokes:
		if not s.translucent() or not (_full or s.bounds.grow(s.ink_margin() + 4.0).intersects(area)):
			continue
		if not is_instance_valid(s.bake):
			gone += 1
			s.bake = null
			s.bake_ready = false
			s.bake_dropped = false
			_ensure_bake(s)
		elif not s.bake_ready:
			unready += 1
		if s.bake_dropped:
			dropped += 1
		if _sharp_bakes.has(s):
			var b: Array = _sharp_bakes[s]
			if not is_instance_valid(b[0]):
				_sharp_bakes.erase(s)  # made again on the next try
				sharp_unready += 1
			elif not b[2]:
				sharp_unready += 1
	print("PENSTALL layer=%s frames=%d full=%s dirty=%s sharp_pending=%s sharp=%s laying=%s painter_busy=%s painter_backlog=%s region_busy=%s region_backlog=%s bake_gone=%d bake_unready=%d bake_dropped=%d sharp_unready=%d" % [
		title, _stalled, _full, dirty, _sharp_pending, _sharp_state, _laying != null, painter.is_busy(), painter.backlog(),
		region.is_busy(), region.backlog(), gone, unready, dropped, sharp_unready])
	if _stalled >= 180 and _sharp_pending.has_area() and dirty.size == Vector2.ZERO:
		drop_sharp()  # the sharp image never caught up: the layer's own ink, already right, shows instead
		_sharp_pending = Rect2()


## Once a frame (main.gd): a viewport with nothing left to paint for a few frames rests.
func tick() -> void:
	if pose_view:
		return  # it sets its own updates
	if frames_painter:
		_quiet += 1  # drawn whole each time it renders: it rests between changes (wake on set_frames)
		if _quiet >= 3 and ink.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
			ink.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	_watch_stall()
	if _regrow:
		_step_regrow()
		return
	if _sharp_pending.has_area() and dirty.size == Vector2.ZERO:
		var r := _sharp_pending
		_sharp_pending = Rect2()
		if not _sharp_repaint(r):
			sharp_behind = true
	if painter.is_busy() or region.is_busy() or _full or dirty.size != Vector2.ZERO or _laying:
		# A stroke whose bake went before it was ready held its painter for good: nothing on the
		# layer repainted again, so an undo stayed on screen.
		var lost := region.missing_bakes()
		for s in painter.missing_bakes() + lost:
			print("PENBAKEMISS layer=%s born=%d region=%s" % [title, s.born, s in lost])
			s.bake = null
			s.bake_ready = false
			s.bake_dropped = false
			_ensure_bake(s)
		if not lost.is_empty():
			# The part was cleared and half drawn: finished later, it showed as squares. It is done
			# again whole once every bake is in (flush waits for them).
			var rects := region.armed.duplicate()
			region.cancel()
			for r: Rect2 in rects:
				mark_dirty_rect(r)
		wake()
		return
	_quiet += 1
	_rest_refresh()
	if _quiet >= 3 and ink.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
		ink.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if _quiet >= 3 and sharp and _sharp_state == "shown" and sharp.render_target_update_mode == SubViewport.UPDATE_ALWAYS and not sharp_painter.is_busy() \
			and not _sharp_region.is_busy():
		sharp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # its picture is out: kept as it is


## Part of the page to repaint, as a rect (no stroke made to say where).
func mark_dirty_rect(rect: Rect2) -> void:
	_grow_to(rect)
	var r := rect.intersection(Rect2(Vector2.ZERO, Vector2(_page)))
	if r.size == Vector2.ZERO:
		return
	_add_dirty(r, [r])


func _add_dirty(r: Rect2, parts: Array) -> void:
	if dirty.size == Vector2.ZERO:
		_dirty_parts.clear()
	dirty = r if dirty.size == Vector2.ZERO else dirty.merge(r)
	for p: Rect2 in parts:
		_dirty_parts.append(p)


## Splits a repaint into up to RegionRepaint.PARTS tight strips: a long diagonal's single box cost over 1 s.
## Stays whole if little is saved or a stroke may exceed a frame (translucent, aliased): strips go out together.
func _parts_of() -> Array[Rect2]:
	var one: Array[Rect2] = [dirty]
	if _dirty_parts.size() < 2:
		return one
	for s in strokes:
		if (s.translucent() or s.antialias == 0) and s.bounds.grow(s.ink_margin()).intersects(dirty):
			return one
	var wide := dirty.size.x >= dirty.size.y
	var lo := floorf(dirty.position.x if wide else dirty.position.y)
	var hi := ceilf(dirty.end.x if wide else dirty.end.y)
	var step := maxf(ceilf((hi - lo) / RegionRepaint.PARTS), 32.0)
	var out: Array[Rect2] = []
	var area := 0.0
	var at := lo
	while at < hi:
		var strip := Rect2(at, dirty.position.y, step, dirty.size.y) if wide else Rect2(dirty.position.x, at, dirty.size.x, step)
		var got := Rect2()
		for p in _dirty_parts:
			var q := strip.intersection(p)
			if q.has_area():
				got = q if not got.has_area() else got.merge(q)
		if got.has_area():
			out.append(got)
			area += got.get_area()
		at += step
	if out.is_empty() or out.size() > RegionRepaint.PARTS or area > dirty.get_area() * 0.7:
		return one
	return out


func mark_dirty(s: Stroke) -> void:
	if pose_view:
		pose_view.apply(pose())
		return
	if frames_painter:
		frames_painter.set_frames(strokes)
		wake()
		return
	_snaps_lose_under(s)
	_grow_to(_reach(s))  # (a stroke taken away grows it too, harmlessly: the next repaint fits it again)
	var tail := Rect2()
	if s == _live:
		_live = null  # down now: painted as one of the strokes
		if s in strokes:  # only its end changed; taken away (an undo), all of it goes
			tail = _tail_to_repaint(s)
	_ensure_bake(s)
	var page := Rect2(Vector2.ZERO, Vector2(_page))
	var r := (tail if tail.has_area() else s.bounds).grow(s.ink_margin() + 2.0).intersection(page)
	if r.size == Vector2.ZERO:
		return  # off the page
	var parts := []
	if not tail.has_area() and not s.translucent() and not s.drawn_whole():
		# A line changes only along itself: its chunks' boxes, with room for the curve's bow.
		var step := 0.0  # between samples far apart the curve bows out past them (see Stroke.add_sample)
		for i in range(1, s.points.size()):
			step = maxf(step, s.points[i - 1].distance_to(s.points[i]))
		var room := s.ink_margin() + 4.0 + step * 0.25
		for from in range(0, s.points.size() - 1, 4):  # short runs: a chunk's box is much taller than the line
			var box := Rect2(s.points[from], Vector2.ZERO)
			for i in range(from + 1, mini(from + 5, s.points.size())):
				box = box.expand(s.points[i])
			parts.append(box.grow(room).intersection(r))
	_add_dirty(r, parts if not parts.is_empty() else [r])


## Repaints what changed: the whole layer, or the dirty part of it. Waits a
## frame while a translucent stroke there has no bake yet, rather than draw
## out of order.
func flush() -> void:
	if _veiled:
		_veil_frames += 1
		if settled() or _veil_frames > VEIL_MOST:
			_veiled = false
			_show_sprite()
	# Told in the frame the stroke goes down, so the wet layer goes in that same frame: a frame
	# later both showed (darker), a frame earlier neither (a blink).
	if _laying and (painter.lays_now(_laying) or not painter.is_busy()):
		_laying = null
		if sharp_follows():
			sharp_behind = true
		else:
			_sharp_outdated()
		flushed.emit(self)
	if _full and not _cached.is_empty():
		return  # its kept pixels go back on the repaint attach is about to make: nothing to paint
	if _full:
		var waiting := false
		for s in strokes:
			if s.translucent() and not _baked(s):
				s.bake_dropped = false  # one let go for the budget, or never made, is made now
				_ensure_bake(s)
				waiting = true
		if waiting:
			return
		_full = false
		dirty = Rect2()
		painter.clear()
		region.cancel()
		ink.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
		for s in strokes:
			painter.paint(s, 0, s.points.size() - 1)
		if _live and _live not in strokes:  # the area grew under a stroke being drawn: so far, again
			painter.paint(_live, 0, mini(_live_to, _live.points.size() - 1))
		if sharp_follows():
			sharp_behind = true
		else:
			_sharp_outdated()
		flushed.emit(self)
		return
	if dirty.size == Vector2.ZERO or _regrow:
		return
	# A pending repaint holds an older stroke list and would restore what undo or the eraser removed;
	# a second part over an unfinished one would also move its clip.
	if painter.backlog() or region.backlog() or _laying:
		return
	# The same reach as RegionRepaint draws with: a stroke whose box lies outside the part but
	# whose ink reaches in was drawn with no bake made for it, and held the layer's repaints.
	var waiting := false
	for s in strokes:
		if s.translucent() and s.bounds.grow(s.ink_margin() + 4.0).intersects(dirty) and not _baked(s):
			s.bake_dropped = false  # one let go for the budget, or never made, is made now
			_ensure_bake(s)
			waiting = true
	if waiting:
		return
	wake()  # the region's eraser clears even where no stroke is drawn again
	var parts := _parts_of()
	region.repaint(parts, strokes, _live, _live_to)
	if not _sharp_repaint(dirty, parts):
		_sharp_outdated()
	dirty = Rect2()
	flushed.emit(self)


## Whether the sharp image follows the layer's edits part by part: while it is on show. Turned
## or flipped too: the part is a straight rect of the image's own pixels either way.
func sharp_follows() -> bool:
	return _sharp_state == "shown"


## The page's `rect` repainted on the shown sharp image, on its whole pixels: the stretched
## image never shows through (blurred past 100%) while a vector eraser works.
func _sharp_repaint(rect: Rect2, parts: Array[Rect2] = []) -> bool:
	if not sharp_follows():
		return false
	if _sharp_pending.has_area():
		rect = rect.merge(_sharp_pending)  # still waiting for bakes: they go out together
		parts = []
	if parts.is_empty():
		parts = [rect]
	for g in _sharp_bakes.keys():
		if g not in strokes:  # cut away by the eraser: its bake goes now, not at the next full paint
			_sharp_bakes[g][0].queue_free()
			_sharp_bakes.erase(g)
	var on := _sharp_xform * rect.grow(1.0)
	var lo := on.position.floor()
	on = Rect2(lo, on.end.ceil() - lo).intersection(Rect2(Vector2.ZERO, Vector2(sharp.size)))
	if on.size == Vector2.ZERO:
		return true  # off screen: nothing shown changed
	var page := _sharp_xform.affine_inverse() * on
	# A translucent stroke there is drawn from a bake made for the sharp view, ready frames later:
	# cleared before it was, the part showed the paper (white squares). It waits for them, the
	# sharp image as it was meanwhile (tick tries again), never the blurred stretched one.
	var ready := true
	for s in strokes:
		if s.translucent() and s.bounds.grow(s.ink_margin() + 4.0).intersects(page) and not _sharp_bake(s)[2]:
			ready = false
	if not ready or sharp_painter.backlog() or _sharp_region.backlog():  # (see flush)
		_sharp_pending = rect if not _sharp_pending.has_area() else _sharp_pending.merge(rect)
		return true
	_sharp_pending = Rect2()
	_drop_sharp_back()
	_wake_sharp()
	var views: Array[Rect2] = []
	for part in parts:
		var v := _sharp_xform * part.grow(1.0)
		var from := v.position.floor()
		v = Rect2(from, v.end.ceil() - from).intersection(on)
		if v.has_area():
			views.append(v)
	_sharp_region.repaint_view(views, _sharp_xform, strokes, _live, _live_to)
	return true


## A translucent stroke rendered alone, once, into a texture of its own size:
## the layer lays that down at the stroke's opacity, so the stroke never
## darkens where its dabs overlap. Lives under the layer's viewport.
## Whether a stroke's bake is there to lay. A bake goes with the nodes it was made under (a
## page left frees them) while the stroke lives on in the page: made again then.
func _baked(s: Stroke) -> bool:
	if not is_instance_valid(s.bake) and (s.bake_ready or s.bake != null):  # gone, ready or not: made again
		s.bake = null
		s.bake_ready = false
		_ensure_bake(s)
	return s.bake_ready


func _ensure_bake(s: Stroke) -> void:
	if not s.translucent() or is_instance_valid(s.bake):
		return
	var area := s.bounds.grow(s.ink_margin() + 4.0).intersection(Rect2(Vector2.ZERO, Vector2(_page)).grow(4.0))  # what is off the page is never shown
	if area.size == Vector2.ZERO:
		area = Rect2(s.bounds.position, Vector2.ONE)
	# On whole pixels: a bake laid at a fraction of one is resampled, its edge blurred against the wet stroke's.
	area = Rect2(area.position.floor(), area.end.ceil() - area.position.floor())
	var vp := _new_bake(area, 1.0)
	_bakes_held.append([weakref(s), weakref(self), vp.size.x * vp.size.y])
	_bake_px += vp.size.x * vp.size.y
	s.bake = vp
	s.bake_origin = area.position
	s.bake_ready = false
	_fill_bake(s, vp, area, 1.0, func() -> void:
		if is_instance_valid(s.bake) and s.bake == vp:
			s.bake_ready = true)


## Bakes are page-sized for a stroke across the page (54 MB each on the
## tablet: twenty long translucent strokes took a gigabyte). They are kept
## for repaints, the oldest let go past a budget and made again when a
## repaint needs them. [stroke, layer (weak refs), pixels], oldest first.
var _sharp_view := Rect2()  # the page part (with a margin) the sharp bakes cover
static var bake_budget := 24_000_000  # pixels; a bake costs over twice its RGBA on the tablet, so about 210 MB
static var _bakes_held: Array = []
static var _bake_px := 0
static var _bakes_reported := -1


## Lets the oldest bakes go while over budget: only those laid down already,
## on layers not repainting now (a painter may be about to draw from one).
static func trim_bakes() -> void:
	if _bakes_held.size() != _bakes_reported:
		_bakes_reported = _bakes_held.size()
		print("PENBAKES held=%d mpx=%.1f" % [_bakes_held.size(), _bake_px / 1e6])
	if _bake_px <= bake_budget:
		return
	var k := 0
	while k < _bakes_held.size() and _bake_px > bake_budget:
		var e: Array = _bakes_held[k]
		var s: Stroke = e[0].get_ref()
		var layer: Layer = e[1].get_ref()
		if s == null or layer == null or not is_instance_valid(s.bake):
			_bake_px -= e[2]  # gone already (the stroke freed, or made again)
			_bakes_held.remove_at(k)
			continue
		if not s.bake_ready or layer.painter.is_busy() or layer.region.is_busy() or layer.dirty.size != Vector2.ZERO or layer._full:
			k += 1
			continue
		s.bake.queue_free()
		s.bake = null
		s.bake_ready = false
		s.bake_dropped = true
		_bake_px -= e[2]
		_bakes_held.remove_at(k)


## A viewport `area` (page px) in size times `k`, under the layer's own, with
## a painter in page coordinates; it renders until _fill_bake is through.
func _new_bake(area: Rect2, k: float) -> SubViewport:
	var vp := SubViewport.new()
	vp.size = Vector2i((area.size * k).ceil()).max(Vector2i.ONE)
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var holder := Node2D.new()
	holder.transform = Transform2D(0.0, Vector2(k, k), 0.0, -area.position * k)
	vp.add_child(holder)
	var p := InkPainter.new()
	p.raw = true
	p.budget = bake_dabs
	holder.add_child(p)
	ink.add_child(vp)
	return vp


## Dabs a bake draws a frame: a long Oil paint stroke's all in one frame took the tablet 80-100 ms
## as the pen lifted; 2000 kept it under 40 (the wet stroke shows meanwhile).
static var bake_dabs := 2000


static var _dual_sub: Shader

static func _dual_subtract_shader() -> Shader:
	if _dual_sub == null:
		_dual_sub = Shader.new()
		_dual_sub.code = "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment() {\n\tCOLOR = vec4(1.0 - texture(TEXTURE, UV).a);\n}\n"
	return _dual_sub


static var _keep_cut: Shader = null


## Multiplies what is drawn under it by a coverage mask (L8): Stroke.keep_mask.
static func _keep_cut_shader() -> Shader:
	if _keep_cut == null:
		_keep_cut = Shader.new()
		_keep_cut.code = "shader_type canvas_item;\nrender_mode blend_mul;\nvoid fragment() {\n\tCOLOR = vec4(texture(TEXTURE, UV).r);\n}\n"
	return _keep_cut


## Paints `s` into its bake; two frames out it has rendered and stops, and
## `done` is called. A dual brush stroke first has its second tip's line
## rendered alone, then laid over the stroke multiplied: only where both
## cover is left (CSP's dual brush), and that helper bake goes.
func _fill_bake(s: Stroke, vp: SubViewport, area: Rect2, k: float, done: Callable) -> void:
	var holder: Node2D = vp.get_child(0)
	var painter: InkPainter = holder.get_child(0)
	var mask: SubViewport = null
	var cut: Sprite2D = null
	if not s.dual.is_empty():
		mask = _new_bake(area, k)
		var d := s.dual_stroke()
		var mask_painter: InkPainter = mask.get_child(0).get_child(0)
		mask_painter.paint(d, 0, d.points.size() - 1)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # nothing to render until the mask is in
		await RenderingServer.frame_post_draw
		while is_instance_valid(mask_painter) and mask_painter.is_busy():
			await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_instance_valid(vp):
			mask.queue_free()
			return
		cut = Sprite2D.new()
		cut.texture = mask.get_texture()
		cut.centered = false
		cut.position = area.position
		cut.scale = Vector2.ONE / k
		if s.dual.get("mode", "multiply") == "subtract":  # CSP's dual brush subtract: the second tip takes paint away where it lands
			var sm := ShaderMaterial.new()
			sm.shader = _dual_subtract_shader()
			cut.material = sm
		else:
			var m := CanvasItemMaterial.new()
			m.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL  # premultiplied white times the stroke: its coverage
			cut.material = m
		holder.add_child(cut)  # after the painter: drawn over its dabs
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var keep: Sprite2D = null
	if s.keep_mask:
		keep = Sprite2D.new()
		keep.texture = s.keep_texture()
		keep.centered = false
		keep.position = s.keep_origin  # the holder is in page px
		var km := ShaderMaterial.new()
		km.shader = _keep_cut_shader()
		keep.material = km
		holder.add_child(keep)  # after the painter: its dabs cut to the mask
	painter.paint(s, 0, s.points.size() - 1)
	await RenderingServer.frame_post_draw
	while is_instance_valid(painter) and painter.is_busy():
		await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(vp):
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	if cut:
		cut.queue_free()
	if keep:
		keep.queue_free()
	if mask:
		mask.queue_free()
	done.call()


## Moves to another list of strokes, repainting only around those that differ.
func set_strokes(next: Array[Stroke]) -> void:
	if _undo_from_snap(next) or _redo_over_snap(next):
		return
	if _live and _live not in next:
		_live = null  # taken away (an undo): repainted whole, not as a stroke whose end just changed
	var had := {}
	for s in strokes:
		had[s.get_instance_id()] = s
	for s in next:
		var id := s.get_instance_id()
		if had.has(id):
			had.erase(id)
		else:
			index.add(s)
			mark_dirty(s)
	for s in had.values():
		if s is Fill:
			s.release_texture()  # off this layer: undo may bring it back, drawn from its image
		index.remove(s)
		mark_dirty(s)
	strokes = next
	if frames_painter:
		frames_painter.set_frames(strokes)
		wake()
	if pose_view:
		pose_view.apply(pose())


## Whether flatten() can take the layer: a raster one with `least` strokes or more, all of them
## plain strokes and fills, every one of them on its ink.
func can_flatten(least: int) -> bool:
	if kind != "raster" or strokes.size() < least or not cels.is_empty() or pose_view or frames_painter:
		return false
	if not settled() or _live or _laying or not ink.is_inside_tree() or not _area.has_area() or Vector2i(ink.size) != _area.size:
		return false
	for s in strokes:
		if s is Fill:
			if s.kept or s.tile:
				return false
		elif s.get_script() != Stroke:  # texts, balloons, gradients stay what they are
			return false
	return true


## What the file saves of this layer: one picture of what its strokes show, made by flatten()
## while they stay the same, or the strokes themselves.
func file_strokes() -> Array[Stroke]:
	if not _flat.is_empty() and _flat["of"] == strokes:
		var one: Array[Stroke] = [_flat["fill"]]
		return one
	return strokes


## Whether the file already has its picture of these strokes (nothing to flatten again).
func flat_current() -> bool:
	return not _flat.is_empty() and _flat["of"] == strokes


## The picture of its strokes (`img`, the part of the ink's area un-multiplied that has paint, `offset`
## into it) kept for the file only: the
## strokes stay, so undo, which holds stroke lists, never has to lay them all again.
func flatten(img: Image, offset := Vector2.ZERO) -> Fill:
	var f := Fill.new()
	f.setup_flat(img, Vector2(_area.position) + offset)
	_flat = {"of": strokes.duplicate(), "fill": f}
	return f


## Whether shift can take the layer: not an animated, pose or frames one, nor one with a repaint
## under way.
func can_shift() -> bool:
	return cels.is_empty() and settled() and _live == null and pose_view == null and frames_painter == null \
			and (mask == null or mask.can_shift())


## The page grown or cut by `d` px at its top left, with the strokes moved: the ink keeps and its
## area shifts, repainted only where the page cut it or for a page-wide layer. Needs can_shift().
func shift(d: Vector2i, page: Vector2i, moved: Array[Stroke], moved_mask: Array[Stroke] = []) -> void:
	if mask:
		mask.shift(d, page, moved_mask)
	drop_sharp()
	strokes = moved
	index.rebuild(strokes)
	_page = page
	if not _bounded():
		if ink.size != Vector2i.ONE:
			ink.size = page
		_area = Rect2i(Vector2i.ZERO, page)
		if not strokes.is_empty():
			repaint()
		return
	var a := Rect2i(_area.position + d, _area.size)
	if _area.has_area() and not Rect2i(Vector2i.ZERO, page).encloses(a):
		repaint()  # part of it now off the page: what is left is laid again
	elif _area.has_area():
		_area = a
		ink.canvas_transform = Transform2D(0.0, -Vector2(a.position))
		sprite.offset = Vector2(a.position)
		area_changed.emit()


## A pose layer's pose, or null when it has none.
func pose() -> Variant:
	for s in strokes:
		if s is PoseItem:
			return s.pose
	return null


func set_adjust(values: Dictionary) -> void:
	adjust.merge(values, true)
	_style()


var style_rev := 0  # counts the look's changes, for main.gd's layer caches to see one


func _style() -> void:
	style_rev += 1
	if kind == "adjust":
		_style_adjust()
		return
	if blend == "normal" and tone_lpi == 0 and not (clipped and clip_base) and mask == null and tint.a == 0.0 and border <= 0.0 and watercolor <= 0.0 \
			and expression == "color" and panel_mask == null and _erase_tex == null and _keep_tex == null:
		# The layer's viewport holds colour multiplied by alpha (as Godot
		# renders): shown as plain colour, every soft edge came out darker.
		sprite.material = smooth_material() if zoomed_out else premul_material()
		var k := opacity * group_opacity
		sprite.modulate = Color(k, k, k, k)
		return
	sprite.modulate = Color.WHITE
	if not own_shader(sprite.material):
		sprite.material = ShaderMaterial.new()
		sprite.material.shader = layer_shader()
	sprite.modulate.a = 1.0
	sprite.material.set_shader_parameter("page_size", Vector2(_page))
	sprite.material.set_shader_parameter("mode", BLENDS.find(blend))
	sprite.material.set_shader_parameter("tint", tint)
	sprite.material.set_shader_parameter("expression", ["color", "grey", "mono"].find(expression))
	sprite.material.set_shader_parameter("border", border)
	sprite.material.set_shader_parameter("border_color", border_color)
	sprite.material.set_shader_parameter("wc_edge", watercolor)
	sprite.material.set_shader_parameter("wc_dark", float(watercolor_opts.get("darkness", 0.55)))
	sprite.material.set_shader_parameter("wc_alpha", float(watercolor_opts.get("opacity", 0.4)))
	sprite.material.set_shader_parameter("wc_blur", float(watercolor_opts.get("blur", 0.0)))
	sprite.material.set_shader_parameter("opacity", opacity * group_opacity)
	sprite.material.set_shader_parameter("tone_cell", 300.0 / tone_lpi if tone_lpi > 0 else 0.0)
	sprite.material.set_shader_parameter("tone_pattern", TONE_PATTERNS.find(tone_pattern))
	sprite.material.set_shader_parameter("tone_by_opacity", tone_by_opacity)
	sprite.material.set_shader_parameter("tone_angle", deg_to_rad(tone_angle))
	sprite.material.set_shader_parameter("tone_offset", tone_offset)
	sprite.material.set_shader_parameter("clipped", clipped and clip_base != null and not clips_to_folder())
	sprite.material.set_shader_parameter("clip_under", clips_to_folder())
	sprite.material.set_shader_parameter("masked", mask != null and mask_on)
	sprite.material.set_shader_parameter("show_mask", show_mask)
	sprite.material.set_shader_parameter("mask_tint", mask_tint)
	sprite.material.set_shader_parameter("paneled", panel_mask != null)
	sprite.material.set_shader_parameter("erasing", _erase_tex != null)
	sprite.material.set_shader_parameter("keeping", _keep_tex != null)
	if _keep_tex:
		sprite.material.set_shader_parameter("keep_tex", _keep_tex)
		sprite.material.set_shader_parameter("before_tex", _before_tex)
	if _erase_tex:
		sprite.material.set_shader_parameter("erase_tex", _erase_tex)
		sprite.material.set_shader_parameter("erase_k", _erase_k)
	if panel_mask:
		sprite.material.set_shader_parameter("panel_tex", panel_mask)
	if mask:
		sprite.material.set_shader_parameter("mask_tex", mask.ink.get_texture())
		sprite.material.set_shader_parameter("mask_rect", mask.texture_rect())
		set_mask_place(_mask_place)
	if clipped and clip_base:
		sprite.material.set_shader_parameter("clip_base", clip_base.ink.get_texture())
		sprite.material.set_shader_parameter("clip_rect", clip_base.texture_rect())
	if _sharp_state == "shown":
		_sharp_show()  # the new look on the sharp image too, the stretched one kept hidden


var _erase_tex: Texture2D
var _erase_k := 0.0
var keep_bounds := Rect2i()  # while a stroke is drawn into a selection: the area may not grow past it
var _keep_tex: Texture2D  # while a stroke is drawn into a selection: the selection (page-sized, L8)
var _before_tex: Texture2D  # and the layer as it was (page-sized), shown outside it


## A stroke being drawn into a selection shown already cut to it: outside the selection the layer
## shows as `before` (it was when the pen went down), not the paint the lift takes away. null: off.
func keep_preview(keep: Texture2D, before: Texture2D) -> void:
	if keep == _keep_tex and before == _before_tex:
		return
	_keep_tex = keep
	_before_tex = before
	_style()


## A partial erase being drawn shown on the layer: `tex` (page-sized, the stroke's coverage) takes
## `k` of the layer away where it covers. null: none.
func erase_preview(tex: Texture2D, k := 1.0) -> void:
	if tex == _erase_tex and is_equal_approx(k, _erase_k):
		return
	_erase_tex = tex
	_erase_k = k
	_style()


## Where its texture lies on the page, for a shader reading it by page
## place: x, y, width, height. An empty layer's lies off the page.
func texture_rect() -> Vector4:
	if not _area.has_area():
		return Vector4(-10.0, -10.0, 1.0, 1.0)
	return Vector4(_area.position.x, _area.position.y, _area.size.x, _area.size.y)


func _style_adjust() -> void:
	if _adjust_shader == null:
		_adjust_shader = Shader.new()
		_adjust_shader.code = ADJUST_SHADER
	if not sprite.material is ShaderMaterial or sprite.material.shader != _adjust_shader:
		sprite.material = ShaderMaterial.new()
		sprite.material.shader = _adjust_shader
	var m: ShaderMaterial = sprite.material
	m.set_shader_parameter("kind", ADJUSTS.find(adjust["kind"]))
	for k in ["lo", "hi", "gamma", "hue", "sat", "val", "bright", "contrast", "cr", "mg", "yb", "thresh", "steps", "map_dark", "map_light"]:
		m.set_shader_parameter(k, adjust[k])
	m.set_shader_parameter("opacity", opacity * group_opacity)
	m.set_shader_parameter("clipped", clipped and clip_base != null)
	m.set_shader_parameter("masked", mask != null and mask_on)
	if mask:
		m.set_shader_parameter("mask_tex", mask.ink.get_texture())
		m.set_shader_parameter("mask_rect", mask.texture_rect())
	if clipped and clip_base:  # CSP's correction layers come clipped to the layer under them
		m.set_shader_parameter("clip_base", clip_base.ink.get_texture())
		m.set_shader_parameter("clip_rect", clip_base.texture_rect())
	# Curves go to the shader as a 256-wide lookup texture: the RGB curve, then each channel's.
	var curve := CubicCurve.from_string(adjust["curve"])
	var per := [CubicCurve.from_string(adjust["curve_r"]), CubicCurve.from_string(adjust["curve_g"]), CubicCurve.from_string(adjust["curve_b"])]
	var lut := Image.create(256, 1, false, Image.FORMAT_RGBF)
	for i in 256:
		var v := curve.value(i / 255.0)
		lut.set_pixel(i, 0, Color(per[0].value(v), per[1].value(v), per[2].value(v)))
	m.set_shader_parameter("lut", ImageTexture.create_from_image(lut))
	m.set_shader_parameter("map_lut", ImageTexture.create_from_image(map_image(adjust)))


## The gradient map as 256 colours from dark to light: its stops, or its two ends.
static func map_image(values: Dictionary) -> Image:
	var stops: Array = values.get("map_stops", [])
	if stops.size() < 2:
		stops = [[0.0, values["map_dark"]], [1.0, values["map_light"]]]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s: Array) -> float: return s[0]))
	g.colors = PackedColorArray(stops.map(func(s: Array) -> Color: return s[1]))
	var img := Image.create(256, 1, false, Image.FORMAT_RGBA8)
	var perceptual: bool = values.get("map_perceptual", true)
	for i in 256:
		var t := i / 255.0
		if not perceptual:
			img.set_pixel(i, 0, g.sample(t))
			continue
		var k := 1
		while k < stops.size() - 1 and t > float(stops[k][0]):
			k += 1
		var a: Array = stops[k - 1]
		var b: Array = stops[k]
		var span := maxf(float(b[0]) - float(a[0]), 0.00001)
		img.set_pixel(i, 0, ColorMix.mix(a[1], b[1], clampf((t - float(a[0])) / span, 0.0, 1.0)))
	return img


## Whether the layer can be shown sharp: vector lines (with any blend, clip,
## mask, tone, colour or border: the layer shader runs on the sharp image
## too, told where the page is).
func can_be_sharp() -> bool:
	return kind == "vector" and visible and shown_by_folders  # an animated layer too: the sharp pass paints the cel on show


## Paints the strokes inside `page_rect` again for the view `xform`, at
## `screen` size; shown once painted (update_sharp). While the view moves
## the stretched image shows instead (sharp_stale).
func paint_sharp(xform: Transform2D, screen: Vector2i, page_rect: Rect2) -> void:
	if sharp == null:
		var slot := _new_sharp_slot()
		sharp = slot[0]
		_sharp_holder = slot[1]
		sharp_painter = slot[2]
		_sharp_region = slot[3]
		sharp_sprite = Sprite2D.new()
		sharp_sprite.centered = false
		sharp_sprite.material = premul_material()
		sharp_sprite.texture = sharp.get_texture()
		sharp_sprite.visible = false
		sprite.add_child(sharp_sprite)
	if _sharp_back_wait >= 0:
		_sharp_back[2].clear()
	_sharp_back_wait = -1  # a back image being painted is out of date now
	_sharp_began = Time.get_ticks_msec()
	if _sharp_state == "stale" and sharp_sprite.visible and sharp.size == screen:
		# A new view: the old image stays in sight (riding the pinch) while the new one is painted
		# behind it; hiding it first showed the stretched image a few frames on every zoom.
		sharp.render_target_update_mode = SubViewport.UPDATE_DISABLED  # its picture is final
		_sharp_view_for(xform, page_rect)
		_paint_sharp_back(page_rect, xform)
		return
	if sharp.size != screen:
		sharp.size = screen
	if _sharp_state == "shown" and _sharp_xform == xform:
		_paint_sharp_back(page_rect, xform)
		return
	if sharp_sprite.visible and _sharp_state != "shown":
		# The old sharp image rode along with the pinch; the viewport now takes the new view, which
		# its sprite would show at the old one's scale (a jump) until update_sharp moves it.
		sharp_sprite.visible = false
		if sprite.material is ShaderMaterial and sprite.material.shader == _around:
			_style()
	_sharp_xform = xform
	_sharp_holder.transform = xform
	_sharp_view_for(xform, page_rect)
	sharp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	sharp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sharp_behind = false
	_sharp_pending = Rect2()
	sharp_painter.sliced = _sharp_state != "shown"  # out of sight until it is through
	sharp_painter.clear()
	sharp_painter.clip = page_rect.grow(8.0)  # a long stroke's segments off screen are not worked out
	for s in strokes:
		if s.bounds.grow(s.ink_margin() + 4.0).intersects(page_rect):
			sharp_painter.paint(s, 0, s.points.size() - 1)
	if _sharp_state != "shown":
		_sharp_state = "painting"
		_sharp_wait = 0


## The zoom and the part of the page the sharp bakes are made for.
func _sharp_view_for(xform: Transform2D, page_rect: Rect2) -> void:
	var scale := xform.get_scale().abs().x
	if not is_equal_approx(scale, _sharp_scale):
		_free_sharp_bakes()  # made for another zoom
		_sharp_scale = scale
	# Translucent strokes are baked at this zoom for the part on screen only
	# (whole, one across the page was 4096 px square: at 200%, twenty of them
	# took 1.4 GB on the tablet); a view moved past that part bakes again.
	var view := page_rect.grow(64.0 / scale)
	if not _sharp_view.encloses(page_rect):
		_free_sharp_bakes()
		_sharp_view = view
	for s in _sharp_bakes.keys():
		if s not in strokes:
			_sharp_bakes[s][0].queue_free()
			_sharp_bakes.erase(s)


## One sharp image and what paints it: [viewport, holder (the view's transform), painter,
## region repaint]. Two of them: the one on show and the one a repaint is painted into.
func _new_sharp_slot() -> Array:
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var holder := Node2D.new()
	vp.add_child(holder)
	var p := RunPainter.new()
	p.budget = 1 << 30  # in one frame: no half-painted view
	p.bake_of = _sharp_bake
	p.bake_used = _sharp_bake_used
	p.on_paint = _wake_sharp  # a stroke drawn on the shown sharp image renders live
	holder.add_child(p)
	var region := RegionRepaint.new()  # in the viewport's own pixels, not the page's (repaint_view)
	region.bake_of = _sharp_bake  # its bakes stay (no bake_used): an erase comes back to them every frame
	vp.add_child(region)  # after the holder: drawn over what its painter laid
	ink.add_child(vp)  # beside the layer's own viewport, out of sight
	return [vp, holder, p, region]


## The drawing changed under a sharp image on show (a stroke laid, an undo): the new one is
## painted into the other image, the one on show left as it is, and they change places once
## it is out (update_sharp). Cleared and painted in place, the layer showed nothing, or the
## blurred stretched image, for the frames the painting took: every line laid down blinked.
func _paint_sharp_back(page_rect: Rect2, xform: Transform2D) -> void:
	if _sharp_back.is_empty():
		_sharp_back = _new_sharp_slot()
	var vp: SubViewport = _sharp_back[0]
	if vp.size != sharp.size:
		vp.size = sharp.size
	_sharp_back[1].transform = xform
	_sharp_back_xform = xform
	vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sharp_behind = false
	_sharp_pending = Rect2()
	var p: RunPainter = _sharp_back[2]
	p.budget = InkPainter.DABS_PER_FRAME  # its usual pace: it may have been the one on show
	p.sliced = true
	p.clear()
	p.clip = page_rect.grow(8.0)
	for s in strokes:
		if s.bounds.grow(s.ink_margin() + 4.0).intersects(page_rect):
			p.paint(s, 0, s.points.size() - 1)
	_sharp_back_wait = 0


## Drawing changed with no current sharp image: show the stretched one (it has the change)
## and repaint the sharp one, else the change is hidden or missing.
func _sharp_outdated() -> void:
	sharp_behind = true
	if _sharp_state == "painting":
		sharp_painter.clear()
		_sharp_state = "stale"
	if _sharp_state == "stale" and sharp_sprite.visible:
		sharp_sprite.visible = false
		_style()  # the hole cut for the old image, closed
	_drop_sharp_back()


## A change made on the image on show while the back one was being painted (a stroke, an
## erase) is not in that one: it is let go, and painted again after.
func _drop_sharp_back() -> void:
	if _sharp_back_wait >= 0:
		_sharp_back_wait = -1
		_sharp_back[2].clear()  # it would go on taking each frame's slice
		sharp_behind = true


## A translucent stroke rendered alone at the sharp view's scale, as the
## layer's own bake is at the page's: [texture, page rect, ready].
func _sharp_bake(s: Stroke) -> Array:
	if not _sharp_bakes.has(s):
		var area := s.bounds.grow(s.ink_margin() + 4.0).intersection(_sharp_view)
		if area.size.x < 1.0 or area.size.y < 1.0:
			area = Rect2(s.bounds.position, Vector2.ONE)
		var k := minf(_sharp_scale, 4096.0 / maxf(area.size.x, area.size.y))  # a viewport has its limits
		var vp := _new_bake(area, k)
		_sharp_bakes[s] = [vp, area, false]
		_fill_bake(s, vp, area, k, func() -> void:
			if _sharp_bakes.has(s) and _sharp_bakes[s][0] == vp:
				_sharp_bakes[s][2] = true)
	var b: Array = _sharp_bakes[s]
	return [b[0].get_texture(), b[1], b[2]]


## A sharp bake drawn into the sharp view is not needed any more (that view
## keeps what was drawn into it): it goes once the frame that drew it is
## out, so one or two exist at a time however many strokes are on screen.
func _sharp_bake_used(s: Stroke) -> void:
	if not _sharp_bakes.has(s):
		return
	var vp: SubViewport = _sharp_bakes[s][0]
	_sharp_bakes.erase(s)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(vp):
		vp.queue_free()


func _free_sharp_bakes() -> void:
	for s in _sharp_bakes:
		_sharp_bakes[s][0].queue_free()
	_sharp_bakes.clear()


## Called each frame: the sharp image takes over once its painting is out.
func update_sharp() -> void:
	if _sharp_back_wait >= 0:
		if _sharp_back[2].is_busy():
			_sharp_back_wait = 0
		else:
			_sharp_back_wait += 1
			if _sharp_back_wait >= 2:  # drawn, then rendered: the two change places
				_sharp_back_wait = -1
				var front := [sharp, _sharp_holder, sharp_painter, _sharp_region]
				sharp = _sharp_back[0]
				_sharp_holder = _sharp_back[1]
				sharp_painter = _sharp_back[2]
				sharp_painter.budget = 1 << 30  # on show: what it paints goes out whole, in its frame
				sharp_painter.sliced = false
				_sharp_region = _sharp_back[3]
				_sharp_back = front
				sharp_sprite.texture = sharp.get_texture()
				front[0].render_target_update_mode = SubViewport.UPDATE_DISABLED  # kept for the next repaint
				if _sharp_state == "stale":  # painted for a new view: it goes where that view puts it
					_sharp_xform = _sharp_back_xform
					_sharp_state = "shown"
					print("PENSHARP ms=%d" % (Time.get_ticks_msec() - _sharp_began))
					sharp_sprite.transform = _sharp_xform.affine_inverse()
					_sharp_show()
				elif own_shader(sharp_sprite.material):
					_sharp_show()
	if _sharp_state != "painting":
		return
	if sharp_painter.is_busy():
		_sharp_wait = 0
		return
	_sharp_wait += 1
	if _sharp_wait >= 2:  # drawn, then rendered
		_sharp_state = "shown"
		print("PENSHARP ms=%d first" % (Time.get_ticks_msec() - _sharp_began))
		sharp_painter.sliced = false
		sharp_sprite.transform = _sharp_xform.affine_inverse()
		sharp_sprite.visible = not _veiled
		_sharp_show()


## The sharp image in the stretched one's place, with its look: the plain
## premultiplied path, or the layer shader told where the page is.
func _sharp_show() -> void:
	if sprite.material is ShaderMaterial and sprite.material.shader == _around:
		_style()  # the hole a pinch cut in the stretched image, closed
	if own_shader(sprite.material):
		var m := ShaderMaterial.new()
		m.shader = sprite.material.shader
		for u in m.shader.get_shader_uniform_list():
			m.set_shader_parameter(u["name"], sprite.material.get_shader_parameter(u["name"]))
		var to_page := _sharp_xform.affine_inverse()
		m.set_shader_parameter("sharp", true)
		m.set_shader_parameter("sharp_x", to_page.x)
		m.set_shader_parameter("sharp_y", to_page.y)
		m.set_shader_parameter("sharp_o", to_page.origin)
		m.set_shader_parameter("border", border * _sharp_xform.get_scale().abs().x)  # in the sharp image's px
		m.set_shader_parameter("wc_edge", watercolor * _sharp_xform.get_scale().abs().x)
		sharp_sprite.material = m
		sprite.material.set_shader_parameter("opacity", 0.0)  # the stretched image hides: it draws nothing at no opacity
		sprite.self_modulate = Color.WHITE
	else:
		sharp_sprite.material = premul_material()
		sprite.self_modulate = Color(0, 0, 0, 0)  # the stretched image hides (all of it: it blends premultiplied); its child shows


## The view moved: the stretched image again until a new sharp one is painted. A plain layer
## keeps its last sharp image in sight meanwhile (it lies on the page, so it follows a pinch),
## the stretched one filling in only around it: zooming showed every line blurred till it
## settled. Shown both at once, translucent ink would double.
func sharp_stale() -> void:
	if _sharp_state in ["", "stale"]:
		return
	if _sharp_state == "painting":
		sharp_painter.clear()
	if _sharp_back_wait >= 0:
		_sharp_back[2].clear()
	_sharp_back_wait = -1  # painted for the view that was
	_sharp_state = "stale"
	sprite.self_modulate = Color.WHITE
	_style()  # the stretched image's own opacity back
	if sharp_sprite and sharp_sprite.visible and not own_shader(sprite.material):
		var m := ShaderMaterial.new()
		m.shader = _around_shader()
		var to_sharp := _sharp_xform
		m.set_shader_parameter("area_pos", sprite.offset)
		m.set_shader_parameter("to_x", to_sharp.x)
		m.set_shader_parameter("to_y", to_sharp.y)
		m.set_shader_parameter("to_o", to_sharp.origin)
		m.set_shader_parameter("sharp_size", Vector2(sharp.size))
		sprite.material = m
	elif sharp_sprite:
		sharp_sprite.visible = false


static var _around: Shader

## The stretched image with a hole where the sharp image lies (premultiplied, as the plain path).
static func _around_shader() -> Shader:
	if _around == null:
		_around = Shader.new()
		_around.code = """shader_type canvas_item;
render_mode blend_premul_alpha;
uniform vec2 area_pos;
uniform vec2 to_x;
uniform vec2 to_y;
uniform vec2 to_o;
uniform vec2 sharp_size;
void fragment() {
	vec2 page = area_pos + UV / TEXTURE_PIXEL_SIZE;
	vec2 s = to_x * page.x + to_y * page.y + to_o;
	if (s.x >= 1.0 && s.y >= 1.0 && s.x < sharp_size.x - 1.0 && s.y < sharp_size.y - 1.0) {
		discard;
	}
	COLOR = texture(TEXTURE, UV) * COLOR;
}
"""
	return _around


func sharp_shown() -> bool:
	return _sharp_state in ["shown", "painting"]


## Back to the page-sized image only, its viewport freed.
func drop_sharp() -> void:
	_free_sharp_bakes()
	_sharp_scale = 0.0
	_sharp_view = Rect2()
	if sharp:
		sharp.queue_free()
		sharp_sprite.queue_free()
	sharp = null
	sharp_sprite = null
	sharp_painter = null
	_sharp_region = null
	if not _sharp_back.is_empty():
		_sharp_back[0].queue_free()
	_sharp_back = []
	_sharp_back_wait = -1
	_sharp_holder = null
	_sharp_state = ""
	sprite.self_modulate = Color.WHITE
	_style()


## A live stroke's dabs, to the layer and, while it is sharp, to that too.
## A translucent stroke just finished, the topmost: its bake laid over the
## layer as it is, rather than its whole box cleared and every stroke under
## it drawn again (on a crowded layer that was a 150 ms frame a stroke).
## The same pixels, as it goes on top either way. flushed goes out once it
## A stroke just drawn into the layer whole, as it is: only its end changes as it comes down (the
## end taper, unknown while it was drawn), so only that part is painted again, not everything
## under the whole stroke (a long line over a busy layer held the tablet 130 ms as the pen lifted).
## An empty rect: the whole stroke.
func _tail_to_repaint(s: Stroke) -> Rect2:
	if s.translucent() or s.points.size() < 8 or s is Fill or s.drawn_whole():
		return Rect2()
	var lengths := s._length_table()
	var total: float = lengths[-1]
	if s.taper_in + s.taper_out > total * 0.9:
		return Rect2()  # the tapers share the line out: all of it changes
	# From the end taper, or from the last sample drawn live if samples came after it (the
	# stabiliser catching up as the pen lifts), whichever is earlier.
	var from := minf(total - s.taper_out - s.width * 2.0, lengths[clampi(_live_to, 0, s.points.size() - 1)] - s.width * 2.0)
	var box := Rect2(s.points[-1], Vector2.ZERO)
	for i in s.points.size():
		if lengths[i] >= from:
			box = box.expand(s.points[i])
	return box.grow(1.0)


## is down, which puts the wet preview away.
func lay_on_top(s: Stroke) -> void:
	_grow_to(_reach(s))
	if s == _live:
		_live = null
	_ensure_bake(s)
	_snap_starts(s)
	painter.paint(s, 0, s.points.size() - 1)
	region.follow(s, 0, s.points.size() - 1)
	_laying = s
	_snap_take(s)  # whole now: its rect is known


## A stroke laid on top (lay_on_top) is not on show yet.
func laying() -> bool:
	return _laying != null


## The pen lifted from stroke s: it is no longer being drawn, so a later repaint of the whole layer
## draws it only if it is still among the strokes (left as live, a stroke taken away since came back).
func end_live(s: Stroke) -> void:
	if _live == s:
		_live = null
	_snap_take(s)


var _live: Stroke = null  # the stroke being drawn into the layer, and how far
var _live_to := 0


func paint_live(s: Stroke, from: int, to: int, samples := false) -> void:
	_live = s
	_live_to = to
	_grow_to(_reach(s))
	_snap_starts(s)
	painter.paint(s, from, to, samples)
	region.follow(s, from, to, samples)
	_drop_sharp_back()
	if sharp_painter and _sharp_state == "shown":
		# The shown sharp image takes the same dabs: it is up to date, and the pen's lift
		# need not paint the whole view again (what the lift changes is marked dirty).
		sharp_painter.paint(s, from, to)
		_sharp_region.follow(s, from, to)
	else:
		_sharp_outdated()


func samples() -> int:
	var total := 0
	for s in strokes:
		total += s.points.size()
	return total


func _notification(what: int) -> void:
	# A layer dropped from history takes its nodes with it.
	# (Its own methods cannot be called this late, hence the inline checks.)
	if what != NOTIFICATION_PREDELETE:
		return
	if is_instance_valid(sprite) and sprite.get_parent() == null:
		sprite.free()
	if is_instance_valid(ink) and ink.get_parent() == null:
		ink.free()
	for n in [backbuffer, sharp, sharp_sprite, _sharp_holder]:  # the sharp view's is screen-sized
		if n != null and is_instance_valid(n) and n.get_parent() == null:
			n.free()


# --- Undo from a picture: the layer as it was before a stroke, put back instead of repainted ---
# Undo used to clear the stroke's rect and draw every stroke through it again, dab by dab (thousands
# on a busy layer: half a second and more on the tablet). While the layer rests, a copy of its ink
# is kept on the GPU (_rest); a stroke going into the ink takes the part it covers from it, and its
# undo lays that part back in one frame. It holds while the strokes under it are the same ones.

class _Snap:
	var stroke: Stroke
	var rect := Rect2()  # page px
	var area := Rect2i()  # the layer's area when taken: the picture is in its viewport's px
	var count := 0  # strokes under it
	var sig := 0  # and which (_sig)
	var vp: SubViewport
	var px := 0
	var undone := false  # laid back: a redo draws the stroke again over it

const SNAP_BUDGET := 12_000_000  # pixels kept for all layers together, the oldest let go first
static var _snaps_px := 0
static var _snaps_all: Array = []  # [layer weakref, _Snap], oldest first
static var _copy_material: ShaderMaterial
static var _rest_owner: WeakRef = null  # the one layer keeping a resting copy (a page each)

var _snaps: Array = []  # _Snap, this layer's
var _rest: SubViewport  # the ink as it rests, copied
var _rest_stale := true
var _rest_ready_at := -1  # the process frame from which the copy is whole
var _snap_for: Stroke = null  # the stroke whose picture-before is the resting copy


static func _copy() -> ShaderMaterial:
	if _copy_material == null:
		_copy_material = ShaderMaterial.new()
		_copy_material.shader = Shader.new()
		_copy_material.shader.code = RegionRepaint.COPY_SHADER
	return _copy_material


func _sig(list: Array[Stroke], count: int) -> int:
	var h := count
	for k in count:
		h = hash([h, list[k].get_instance_id()])
	return h


func _snap_capable() -> bool:
	return pose_view == null and frames_painter == null and cels.is_empty() and kind != "adjust"


## The ink rests: copied once whole (on the GPU, a frame), for the next stroke's picture-before.
func _rest_refresh() -> void:
	if _quiet < 2 or not _rest_stale or not _snap_capable() or not ink.is_inside_tree() or not _area.has_area():
		return
	if _rest_owner == null or _rest_owner.get_ref() != self:
		return  # only the layer being drawn on keeps one
	if painter.is_busy() or region.is_busy() or _full or dirty.size != Vector2.ZERO or _live or _laying:
		return
	_rest_stale = false
	if _rest == null:
		_rest = SubViewport.new()
		_rest.transparent_bg = true
		_rest.disable_3d = true
		_rest.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
		var copy := Sprite2D.new()
		copy.centered = false
		copy.texture = ink.get_texture()
		copy.material = _copy()
		_rest.add_child(copy)
		ink.add_child(_rest)
	_rest.size = ink.size
	_rest.render_target_update_mode = SubViewport.UPDATE_ONCE
	_rest_ready_at = Engine.get_process_frames() + 2


func _drop_rest() -> void:
	if _rest:
		_rest.queue_free()
		_rest = null
	_snap_for = null  # a stroke over several layers drops it half way
	_rest_stale = true
	_rest_ready_at = -1


## This layer is the one drawn on next: it keeps the resting copy, another layer's let go.
func keep_rest() -> void:
	if _rest_owner and _rest_owner.get_ref() == self:
		return
	var old: Layer = _rest_owner.get_ref() if _rest_owner else null
	if old:
		old._drop_rest()
	_rest_owner = weakref(self)
	_rest_stale = true
	_quiet = max(_quiet, 2)  # resting already: copied on its next tick


## Stroke s starts going into the ink: the resting copy is its picture-before, if whole and current.
func _snap_starts(s: Stroke) -> void:
	if _snap_for == s or not _snap_capable():
		return
	keep_rest()
	_snap_for = null
	if _rest and not _rest_stale and _rest_ready_at >= 0 and Engine.get_process_frames() >= _rest_ready_at and _rest.size == ink.size:
		_snap_for = s


## Stroke s is whole in the ink: the part it covers is cut from the picture-before and kept.
func _snap_take(s: Stroke) -> void:
	if _snap_for != s:
		return
	_snap_for = null
	_rest_stale = true
	if strokes.is_empty() or strokes[-1] != s:
		return
	var rect := _reach(s).intersection(Rect2(_area))
	rect = Rect2(rect.position.floor(), rect.end.ceil() - rect.position.floor())
	if not rect.has_area():
		return
	var snap := _Snap.new()
	snap.stroke = s
	snap.rect = rect
	snap.area = _area
	snap.count = strokes.size() - 1
	snap.sig = _sig(strokes, snap.count)
	snap.vp = SubViewport.new()
	snap.vp.transparent_bg = true
	snap.vp.disable_3d = true
	snap.vp.size = Vector2i(rect.size)
	snap.vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE
	snap.vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var cut := Sprite2D.new()
	cut.centered = false
	cut.texture = _rest.get_texture()
	cut.material = _copy()
	cut.position = -(rect.position - Vector2(_area.position))
	snap.vp.add_child(cut)
	ink.add_child(snap.vp)
	snap.px = snap.vp.size.x * snap.vp.size.y
	_snaps.append(snap)
	_snaps_all.append([weakref(self), snap])
	_snaps_px += snap.px
	# The cut renders once from the resting copy: it lets go of it after, a picture of its own.
	_settle_snap.call_deferred(snap, cut)
	while _snaps_px > SNAP_BUDGET and not _snaps_all.is_empty():
		var oldest: Array = _snaps_all.pop_front()
		var owner: Layer = oldest[0].get_ref()
		if owner:
			owner._forget(oldest[1])
		else:
			_snaps_px -= oldest[1].px


func _settle_snap(snap: _Snap, cut: Sprite2D) -> void:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if is_instance_valid(cut):
		cut.texture = null  # rendered: the copy stays in the viewport's own target


func _forget(snap: _Snap) -> void:
	if snap in _snaps:
		_snaps.erase(snap)
		_snaps_px -= snap.px
		if is_instance_valid(snap.vp):
			snap.vp.queue_free()
	for k in _snaps_all.size():
		if _snaps_all[k][1] == snap:
			_snaps_all.remove_at(k)
			break


func _drop_snaps() -> void:
	for snap in _snaps.duplicate():
		_forget(snap)
	_snap_for = null


## Stroke s is repainted for a change of its own: pictures taken over it (later strokes') are out.
func _snaps_lose_under(s: Stroke) -> void:
	if _snaps.is_empty():
		return
	var at := strokes.find(s)
	if at < 0:
		return
	for snap in _snaps.duplicate():
		if snap.stroke != s and at < snap.count and snap.rect.intersects(_reach(s)):
			_forget(snap)


func _snap_of(s: Stroke) -> _Snap:
	for snap in _snaps:
		if snap.stroke == s:
			return snap
	return null


func _snap_usable(snap: _Snap, under: Array[Stroke]) -> bool:
	return snap != null and snap.area == _area and snap.count == under.size() and snap.sig == _sig(under, under.size()) \
			and not painter.is_busy() and not region.is_busy() and not _full and dirty.size == Vector2.ZERO and not _laying \
			and _snap_capable()


## An undo of the last stroke alone: its picture-before laid back, nothing repainted.
func _undo_from_snap(next: Array[Stroke]) -> bool:
	if strokes.size() != next.size() + 1 or strokes.is_empty():
		return false
	var s: Stroke = strokes[-1]
	if _live == s:
		return false
	for k in next.size():
		if next[k] != strokes[k]:
			return false
	var snap := _snap_of(s)
	if not _snap_usable(snap, next) or not region.put_back(snap.rect, snap.vp.get_texture()):
		return false
	if s is Fill:
		s.release_texture()
	index.remove(s)
	strokes = next
	snap.undone = true
	wake()
	if not _sharp_repaint(snap.rect):
		_sharp_outdated()
	print("PENUNDOSNAP layer=%s rect=%dx%d" % [title, snap.rect.size.x, snap.rect.size.y])
	return true


## A redo of that stroke: drawn again over the picture, alone.
func _redo_over_snap(next: Array[Stroke]) -> bool:
	if next.size() != strokes.size() + 1:
		return false
	for k in strokes.size():
		if next[k] != strokes[k]:
			return false
	var s: Stroke = next[-1]
	var snap := _snap_of(s)
	if snap == null or not snap.undone or not _snap_usable(snap, strokes):
		return false
	snap.undone = false
	index.add(s)
	strokes = next
	_ensure_bake(s)
	painter.paint(s, 0, s.points.size() - 1)
	if not _sharp_repaint(snap.rect):
		_sharp_outdated()
	print("PENREDOSNAP layer=%s" % title)
	return true


# --- Pixels kept between openings (PixelCache) ---

var cache_sig := 0  # the signature of the strokes whose pixels were last kept or put back
var _cached := {}  # pixels read for this layer, put back by the first repaint if they still fit
var _flat := {}  # "of": the strokes a picture was made of, "fill": that picture, saved in their place


## The strokes, cheaply: a change to any of them (added, taken away, moved, recoloured) shows.
func signature() -> int:
	var h := hash([strokes.size(), kind])
	for s in strokes:
		var n := s.points.size()
		h = hash([h, n, s.points[0] if n else Vector2.ZERO, s.points[n - 1] if n else Vector2.ZERO,
				s.bounds, s.color, s.width, s.erase, s.get_script().resource_path])  # (the script itself hashes by its id: new each run)
		if s is Fill:
			h = hash([h, (s as Fill).content_sig()])
	return h


func use_cached(c: Dictionary) -> void:
	_cached = c


## The ink read back as it is (colour times alpha), for PixelCache, or {} when not worth it.
func pixels_for_cache() -> Dictionary:
	if not _snap_capable() or not settled() or _live or _laying or not ink.is_inside_tree() \
			or not _area.has_area() or Vector2i(ink.size) != _area.size or strokes.is_empty():
		return {}
	var img := ink.get_texture().get_image()
	if img == null or img.get_format() != Image.FORMAT_RGBA8:
		return {}
	return {"area": _area, "sig": signature(), "w": img.get_width(), "h": img.get_height(), "bytes": img.get_data()}


func _put_cached(c: Dictionary) -> bool:
	if not _snap_capable() or Vector2i(c["w"], c["h"]) != Vector2i(ink.size):
		return false
	var bytes: PackedByteArray = c["bytes"] if not c.has("size") else PackedByteArray(c["bytes"]).decompress(c["size"], FileAccess.COMPRESSION_ZSTD)
	var img := Image.create_from_data(c["w"], c["h"], false, Image.FORMAT_RGBA8, bytes)
	painter.clear()
	region.cancel()
	if not region.put_back(Rect2(_area), ImageTexture.create_from_image(img)):
		return false
	_full = false
	dirty = Rect2()
	cache_sig = c["sig"]
	wake()
	_sharp_outdated()
	print("PENCACHE put layer=%s" % title)
	return true


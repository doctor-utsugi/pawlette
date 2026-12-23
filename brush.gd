class_name Brush
extends RefCounted

## A brush preset: its width, how it answers pressure, its taper and its
## paint settings (see Stroke). The colour is separate and stays as it is
## when the brush changes. Ink brushes draw solid lines; paint brushes are
## Krita-style pixel brushes, soft and built up dab by dab.

const PENCIL_GRAIN := 256.0 / 192.0  # the pencil texture at a texel a page px (RunPainter's scale is 192 px a tile)

var title: String
var width: float
var min_size: float  # radius at no pressure, as a fraction of full width
var curve: String  # pressure in, size out; Krita's curve text (see CubicCurve)
var taper_in := 0.0  # px over which the line starts from nothing
var taper_out := 0.0  # and ends in nothing
var hardness := 1.0
var flow := 1.0
var spacing := 0.3
var even_spacing := false  # see Stroke.even_spacing
var grain := 0.0
var pressure_flow := false
var paint := false  # listed with the paint brushes rather than the ink ones
var opacity := 1.0
var watercolor := false
var tilt := 0.0  # CSP's tilt effector on size: 0 none, 1 an upright pen draws at 40% of a tilted one
var speed := 0.0  # CSP's speed effector on size: 0 none, 1 a fast line thins to 30%
var speed_opacity := 0.0  # CSP 4.0's velocity dynamics on opacity: 1, a fast line fades to 20%
var speed_curve := ""  # how speed (slow to fast) turns into the effect; "" straight
var post := 0  # CSP's post correction: smoothing passes over the line once the pen lifts
var stab := -1.0  # the stabilizer it brings (-1: leaves it as it is); CSP keeps it per brush
var custom := false  # the user's own, saved in the settings
var pack := ""  # the brush pack plugin it comes with, "" for none
var initial := {}  # the user's own: its settings as made or last kept, which a reset goes back to (CSP's initial settings)
var deco := ""  # the decoration group it is listed under, when not by its kind (see deco_group)
var category := "Pen"  # CSP's sub tool groups: "Pen", "Sketch", "Paint", "Airbrush", "Decoration" (and "Eraser")
var vector_erase := ""  # an eraser on a vector layer: "area", "crossing" or "whole" ("": as "area", it bites)
var taper_percent := false  # taper_in and taper_out are % of the stroke's length, not px (CSP's "by percentage")
var cut_taper := 0.0
var snaps := false  # an eraser that follows the ruler, as the pen does when snapping (CSP's Snap eraser)
var refer_all := false  # a vector eraser "up to crossing" that counts other layers' lines as crossings (CSP's Refer all layers)
var all_layers := false  # an eraser that takes ink off every visible layer at once (CSP's Multiple layers)  # a vector eraser's cut ends fade out over this many line widths (0: square, as CSP's), shorter the harder it is pressed
var scatter := 0.0  # see Stroke: CSP's spray, droplet and decoration brushes
var density := 1
var size_jitter := 0.0
var angle_jitter := 0.0
var opacity_jitter := 0.0
var hue_jitter := 0.0
var sat_jitter := 0.0
var val_jitter := 0.0
var jitter_target := "main"  # CSP 4.0: which colour the per-stroke jitter moves: "main", "sub" or "both"
var tip := ""
var particle := 1.0
var tip_follow := false
var ribbon := ""  # CSP's ribbon brush (see Ribbons)
var paper := ""
var paper_scale := 1.0
var pigment := false  # colours mix as paint (Kubelka-Munk): see Stroke.pigment
var dual := {}  # CSP's dual brush: see Stroke.dual
var flow_curve := ""  # see Stroke.flow_curve
var scatter_curve := ""  # see Stroke.scatter_curve
var density_curve := ""
var tip_angle := ""  # see Stroke.tip_angle
var tip_opts := {}  # see Stroke.tip_opts
var watercolor_edge := 0.5  # see Stroke.watercolor_edge
var watercolor_vivid := false
var antialias := 2  # see Stroke.antialias
var taper_affects := 0  # see Stroke.taper_affects
var sub_mix := 0.0  # see Stroke.sub_mix
var blend := "normal"  # see Stroke.blend
var texture_pressure := false  # see Stroke.texture_pressure
var flat_wash := false  # see Stroke.flat_wash
var crisp_wash := false  # see Stroke.crisp_wash
var replaces := false  # see Stroke.replaces
var brush_tool := false  # one of CSP's Brush tool, not its Pen: a tap that never moves still lays a dot
var erases := false  # takes paint away as it goes, more as it is pressed (CSP's watery brush, diluting)
var pressure_ease := 0.0  # its pressure eased from sample to sample as the pen's setting does (CSP's brushes that lag the pen's pressure); the more of the two
var size_scale := 1.0  # the width laid for each px of the size shown (CSP's wet wash: its 30 lays 128)
var lift_lag := 0.0  # ms the line's end trails the pen as it lifts (Stabilizer.lift); 0, a sample
var texture_opts := {}  # see Stroke.texture_opts
var mix_mode := ""  # CSP's colour mixing: "", "blend" (with what is under each dab) or "running" (carried along)
var mix_amount := 0.6  # CSP's amount of paint: how much of the brush's own colour, against what it picks up
var mix_amount_curve := ""  # CSP's pressure on the amount of paint (pressure in, share out; "" none): a light touch only moves what is there
var mix_density := 1.0  # CSP's density of paint: how solid the mixed paint lies
var mix_perceptual := true  # CSP 2.0's perceptual mixing (OkLab); off: as RGB
var mix_stretch := 0.5  # CSP's color stretch: how far a colour picked up is carried before it gives way
var sprays := false  # see Stroke.sprays
var screen_size := false  # CSP's brush size by screen: the size is screen px, so a line is as wide zoomed in or out
var anti_overflow := false  # CSP's "do not cross lines of reference layer": a stroke stays in the area it began in
var inside_lines := false  # colouring: the colour follows the pen and stops at lines (its reference layers', else its own)
var magnet := 0  # CSP's vector magnet for this brush: 0 off, 1 weak, 2 medium, 3 strong
var magnet_range := 0.0  # CSP 4.0's magnet reach as a number (screen px, up to 200); 0: by the strength
## CSP's colour jitter per stroke: each stroke's colour moved from the one
## picked by up to these, in hue, saturation and value (0..1).
var stroke_hue := 0.0
var stroke_sat := 0.0
var stroke_val := 0.0


func _init(t: String, w: float, m: float, c: String) -> void:
	title = t
	width = w
	min_size = m
	curve = c


## Any settings by name, for presets that need more than the builders give.
func with_settings(values: Dictionary) -> Brush:
	for k: String in values:
		set(k, values[k])
	return self


func tapered(t_in: float, t_out: float) -> Brush:
	taper_in = t_in
	taper_out = t_out
	return self


func painting(h: float, f: float, sp: float, g := 0.0) -> Brush:
	hardness = h
	flow = f
	spacing = sp
	grain = g
	pressure_flow = true
	paint = true
	return self


## Its opacity along pressure on a curve of its own (Stroke.flow_curve),
## apart from its width's.
func opacity_by(c: String) -> Brush:
	flow_curve = c
	pressure_flow = true
	return self


## Its ink as dense whatever the pressure (the width still follows it).
func even_ink() -> Brush:
	pressure_flow = false
	return self


func washed() -> Brush:
	watercolor = true
	opacity = 0.7  # watercolour is translucent, and goes through a bake
	return self


## A scatter brush: dabs thrown about the line.
func scattered(sc: float, dens: int, size_j: float, angle_j := 0.0, opacity_j := 0.0, hue_j := 0.0, shape := "") -> Brush:
	scatter = sc
	density = dens
	size_jitter = size_j
	angle_jitter = angle_j
	opacity_jitter = opacity_j
	hue_jitter = hue_j
	tip = shape
	return self


## Painted through a paper texture (PaperTextures) at `strength`.
func on_paper(name: String, strength: float, scale := 1.0) -> Brush:
	paper = name
	grain = strength
	paper_scale = scale
	paint = true
	pressure_flow = true
	return self


## A ribbon brush: the picture laid along the line as one strip.
func ribboned(name: String) -> Brush:
	ribbon = name
	pressure_flow = false
	return self


## A pattern brush (CSP's chains, stitches, lace): the tip turned with the
## line, dabs a tip's length apart (spacing in radii), nothing thrown about.
func patterned(shape: String, sp: float) -> Brush:
	tip = shape
	tip_follow = true
	spacing = sp
	pressure_flow = false  # solid links: the pressure is not let fade them
	return self


## The stabilizer it brings (0 to 10): CSP's pens come steadied, the
## paint, airbrush and decoration brushes do not.
## Hard pixels, no anti-aliasing (CSP's dot pen).
func aliased() -> Brush:
	antialias = 0
	return self


func steadied(n: float) -> Brush:
	stab = n
	return self


func specks(size: float) -> Brush:
	particle = size
	return self


func in_group(c: String) -> Brush:
	category = c
	return self


## A decoration of one of CSP's decoration groups ("Background", "Ruled line", "Hatching").
func in_deco(group: String) -> Brush:
	category = "Decoration"
	deco = group
	return self


## Its heading in the Decoration list: its group, or what kind of decoration it is.
func deco_group() -> String:
	if deco != "":
		return deco
	return "Ribbon" if ribbon != "" else ("Pattern" if tip_follow else "Scatter")


## Ways of drawing to start a brush from, as the popular pens draw: how
## pressure sizes the line (least size and curve), the stabilizer, the
## tapers, and ink or grain. Size and colour stay as they are.
const FEELS := {
	"ink": {"title": "Clean ink", "icon": "pen-tool", "min": 0.1, "curve": "0,0;0.4,0.3;1,1;", "stab": 3, "taper": [0.0, 0.0], "paint": false},  # the G-pen's: thin to bold, crisp
	"liner": {"title": "Fine liner", "icon": "pencil-line", "min": 0.35, "curve": "0,0;1,1;", "stab": 4, "taper": [0.0, 0.0], "paint": false},  # the mapping pen's: fine, even
	"brushpen": {"title": "Brush pen", "icon": "brush", "min": 0.0, "curve": "0,0;0.3,0.5;1,1;", "stab": 2, "taper": [40.0, 80.0], "paint": false},  # swells quickly, sharp ends
	"sketch": {"title": "Sketch", "icon": "pencil-line", "min": 0.5, "curve": "0,0;0.5,0.7;1,1;", "stab": 1, "taper": [0.0, 0.0], "paint": true},  # a pencil on the paper's tooth
	"marker": {"title": "Marker", "icon": "highlighter", "min": 1.0, "curve": "0,0;1,1;", "stab": 2, "taper": [0.0, 0.0], "paint": false},  # one width whatever the pressure
}


static func presets() -> Array[Brush]:
	var list: Array[Brush] = _preset_list()
	for b in list:
		if b.stab < 0.0:
			b.stab = 0.0  # a preset says its own: paint, airbrush and decoration come unsteadied, as CSP's do
	return list


static func _preset_list() -> Array[Brush]:
	return [
		# Pens: the inking tools, crisp and pressure-driven (CSP's Pen group).
		# Their width along pressure is CSP's own, measured on the tablet by
		# playing the same strokes into both apps (tools/penreplay): the
		# curves pass through the widths CSP gave at each pressure.
		Brush.new("G-pen", 10.0, 0.0, "0,0;0.16,0.19;0.45,0.54;0.71,0.84;0.95,1;1,1;").steadied(1.5),  # thin to bold, full a little before full pressure; steadied as CSP's at 15
		Brush.new("Real G-pen", 9.0, 0.0, "0,0;0.31,0.177;0.59,0.392;0.81,0.67;1,0.84;").steadied(0.5),  # thin under a light hand, swells late
		Brush.new("Mapping pen", 3.5, 0.0, "0,0;0.31,0.24;0.59,0.48;0.81,0.76;0.95,0.97;1,1;").steadied(4),  # fine, nearly even along pressure
		Brush.new("Fine", 4.0, 0.15, "0,0;0.6,0.35;1,1;").steadied(4),  # stays fine
		Brush.new("Turnip pen", 8.0, 0.0, "0,0;0.16,0.38;0.31,0.62;0.45,0.81;0.71,0.95;1,1;").steadied(4),  # thick quickly
		Brush.new("Textured pen", 9.0, 0.1106, "0,0;1,1;").painting(0.75, 1.0, 0.75, 0.0).scattered(0.0, 1, 0.2).with_settings({"pressure_flow": false, "even_spacing": true, "particle": 1.22}).steadied(2.0),  # CSP's: solid ink to a soft edge in uneven scallops, round dabs of a size each
		Brush.new("Calligraphy", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.05).even_ink().scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "flat").nib(-30.0).steadied(3),  # CSP's, measured: a flat nib held at 30 degrees, its width the line's direction, not the pressure
		Brush.new("Milli pen", 6.0, 0.8, "0,0;1,1;").with_settings({"speed": 0.17, "speed_curve": "0,0;0.15,0;0.58,1;1,1;"}).steadied(1),  # nearly one width (CSP's gives a fifth to pressure), hardly steadied, as CSP's
		Brush.new("Dot pen", 1.0, 1.0, "0,0;1,1;").aliased().steadied(0),  # CSP's: pixel art, one hard pixel, no pressure, no smoothing
		Brush.new("Felt pen", 14.0, 0.775, "0,0;1,1;").painting(1.0, 1.0, 0.05, 0.0).even_ink().scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "oval").nib(0.0).with_settings({"speed": 0.4069, "speed_curve": "0,0;0.15,0;0.58,1;1,1;", "pressure_ease": 0.0}).steadied(0.0),  # CSP's, measured: a broad oval tip, a little wider pressed, a third thinner in a quick line
		Brush.new("Marker", 14.0, 1.0, "0,0;1,1;").steadied(3),  # one width, bolder
		Brush.new("Brush", 24.0, 0.0, "0,0;0.16,0.015;0.31,0.14;0.45,0.36;0.59,0.57;0.71,0.67;0.81,0.76;0.89,0.81;1,0.86;").scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "teardrop").nib(45.0).opacity_by("0,0;0.3,0.8;0.6,0.86;1,1;").with_settings({"even_spacing": true, "spacing": 0.05, "particle": 1.12, "speed": 0.49, "speed_curve": "0,0;0.15,0;0.58,1;1,1;", "brush_tool": true, "lift_lag": 22.0}).steadied(2),  # CSP's brush pen, measured: thin to full along pressure, a third thinner in a quick line; its tip a streaked drop held at 45 degrees, so a tap leaves a grey drop
		Brush.new("Taper", 12.0, 0.2, "0,0;1,1;").tapered(120.0, 160.0).steadied(4),  # sharp ends, for hair
		# CSP 2.0-4.0's added pens: a rough edge, ink that dries patchy, and ink that runs.
		Brush.new("Rough pen", 10.0, 0.1084, "0,0;0.3,0.345;1,1;").painting(0.9375, 1.0, 0.06, 0.0).with_settings({"dual": {"scatter": 0.0963, "size": 1.2714, "tip": "stone", "tumble": 1.0}, "speed": 0.7442, "pressure_ease": 0.0}).steadied(3.0),  # CSP's: a whole line, only its edge ragged
		Brush.new("Dry ink", 60.0, 0.0, "0,0;0.156,0.03;0.454,0.16;0.707,0.31;0.891,0.404;1,0.47;").painting(0.7969, 1.0, 0.1, 0.22).even_ink().with_settings({"paper": "charcoal", "paper_scale": PENCIL_GRAIN, "texture_opts": {"brightness": 0.2, "contrast": 0.72, "mode": "subtract"}, "even_spacing": true, "size_jitter": 0.3, "particle": 1.12, "speed": 0.39, "speed_curve": "0,0;0.15,0;0.58,1;1,1;", "brush_tool": true, "opacity": 1.0, "pressure_ease": 0.0}).steadied(0.37),  # CSP's, measured: near black in dry clumps, half the size wide at full pressure, thinner in a quick line
		Brush.new("Watery ink", 100.0, 0.0, "0,0;0.45,0.157;0.7,0.453;0.89,0.64;1,0.7;").painting(0.55, 1.0, 0.08).opacity_by("0,0;0.45,0.008;0.6,0.015;0.7,0.042;0.85,0.113;1,0.15;").with_settings({"opacity": 0.99, "even_spacing": true, "size_jitter": 0.3, "particle": 1.12, "brush_tool": true}).steadied(3.0),  # CSP's, measured: a wash that pools darker as it is pressed, faint under a light hand
		Brush.new("Wet blotting ink", 30.0, 0.0, "0,0;0.156,0.03;0.454,0.1875;0.6,0.413;0.707,0.413;0.891,0.69;1,1;").painting(0.4, 1.0, 0.08).opacity_by("0,0.0;0.2,0.225;0.5,0.378;0.6,0.378;0.8,0.63;1,0.693;").with_settings({"flat_wash": true, "watercolor_edge": 0.4, "opacity": 0.99, "even_spacing": true, "size_jitter": 0.25, "particle": 4.0, "texture_opts": {"edge_reach": 0.9}, "speed": -0.65, "speed_curve": "0,1;0.06,0.65;0.15,0.2;0.6,0;1,0;", "brush_tool": true, "size_scale": 1.4}).steadied(0.14),  # CSP's, measured: ink soaking out three times the size, wider the slower, a pooled rim fading in
		# Sketch (CSP's Pencil group), measured against CSP's on the tablet and fitted (tools/penreplay
		# pencil.py): a pass leaves part of its ink, so going over it again darkens it as in CSP; the
		# tooth is a page-fixed grain about a pixel fine; dabs are spaced along the line whatever the
		# pen's speed. Charcoal and chalk are narrow sticks held one way, as CSP's (TipShapes._stick);
		# the crayon's tip is clumps of wax (TipShapes._crayon).
		Brush.new("Pencil", 6.0, 0.0, "0,0;1,0.68;").painting(0.7, 0.5, 0.15, 0.9).opacity_by("0,0;0.16,0.165;0.31,0.237;0.45,0.23;0.7,0.245;0.9,0.41;1,0.443;").with_settings({"even_spacing": true, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"brightness": 0.08, "contrast": 0.775}}).in_group("Sketch").steadied(1),  # wider and darker together as it is pressed
		Brush.new("Mechanical pencil", 3.0, 0.0, "0,0;0.156,0.02;0.309,0.02;0.454,0.734;0.588,0.734;0.707,0.887;0.809,0.978;0.891,0.988;0.951,0.988;0.988,1;1,1;").painting(1.0, 0.75, 0.12, 0.18).opacity_by("0,0;0.16,0.015;0.45,0.029;0.6,0.048;0.7,0.058;0.9,0.073;1,0.092;").with_settings({"even_spacing": true, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"mode": "subtract", "brightness": 0.1, "contrast": 0.7}}).in_group("Sketch").steadied(2),  # one width, faint under a light hand
		Brush.new("Charcoal", 26.0, 0.3, "0,0;0.16,0.11;0.45,0.46;0.7,0.59;0.95,0.8;1,0.8;").painting(0.55, 0.175, 0.12, 0.637).even_ink().with_settings({"tip": "charcoal", "particle": 1.4, "paper": "charcoal", "paper_scale": PENCIL_GRAIN, "texture_opts": {"mode": "height", "brightness": -0.02, "contrast": 0.53}}).in_group("Sketch").steadied(1),  # dense along its top edge, crumbling below; narrow drawn downwards
		Brush.new("Crayon", 16.0, 0.0, "0,0;0.156,0;0.309,0.237;0.454,0.765;0.588,0.835;0.707,0.871;0.809,0.94;0.891,0.962;0.951,1;0.988,1;1,1;").painting(0.5, 3.0, 0.12, 0.9).opacity_by("0,0;0.2,0;0.31,0.011;0.45,0.1;0.59,0.17;0.71,0.25;0.81,0.31;0.9,0.36;1,0.5;").with_settings({"tip": "crayon", "size_jitter": 0.3, "angle_jitter": 0.15, "paper": "rough", "paper_scale": 1.0, "texture_opts": {"mode": "subtract", "brightness": 0.28, "contrast": 1.5}}).in_group("Sketch").steadied(1),  # waxy clumps and a ragged edge; nothing under a light touch
		Brush.new("Pastel", 30.0, 0.5, "0,0;1,1;").painting(0.625, 0.656, 0.12, 0.88).opacity_by("0,0;0.16,0.004;0.31,0.025;0.45,0.035;0.59,0.045;0.71,0.06;1,0.065;").with_settings({"even_spacing": true, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"brightness": -0.08, "contrast": 0.7}}).in_group("Sketch").steadied(1),  # soft, the paper showing through
		Brush.new("Chalk", 22.0, 0.0, "0,0;0.156,0.744;0.309,0.838;0.454,0.893;0.588,0.924;0.707,0.924;0.809,0.94;0.891,0.94;0.951,0.94;0.988,0.94;1,0.94;").painting(0.587, 0.263, 0.12, 0.525).even_ink().with_settings({"tip": "chalk", "particle": 1.15, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"mode": "subtract", "brightness": 0.18, "contrast": 4.4}}).in_group("Sketch").steadied(1),  # broad and dense, round-ended, lighter along its lower edge; narrow drawn downwards
		Brush.new("Hatching pencil", 8.0, 0.5, "0,0;1,1;").painting(0.9, 0.7, 0.12).on_paper("crosshatch", 0.8, 0.8).in_group("Sketch").steadied(2),
		Brush.new("Tapered pencil", 6.0, 0.0, "0,0;1,0.68;").painting(0.85, 0.75, 0.15, 0.8).opacity_by("0,0;0.16,0.2;0.31,0.19;0.45,0.18;0.7,0.24;0.9,0.42;1,0.45;").tapered(60.0, 90.0).in_group("Sketch").steadied(1),  # the Pencil, with sharp ends
		# Paint (CSP's Brush group).
		Brush.new("Colouring", 30.0, 0.6, "0,0;1,1;").painting(1.0, 1.0, 0.08).even_ink().with_settings({"inside_lines": true}).in_group("Paint"),  # solid colour that does not run over the lines
		Brush.new("Soft", 36.0, 0.4, "0,0;1,1;").painting(0.35, 0.12, 0.12).in_group("Paint"),
		Brush.new("Gouache", 60.0, 0.0, "0,0;0.3,0;0.45,0.55;0.59,0.75;0.71,0.75;0.81,0.86;0.9,0.88;1,0.88;").painting(0.9, 0.75, 0.1, 0.8).opacity_by("0,0;0.3,0;0.31,0.01;0.45,0.075;0.59,0.116;0.71,0.18;0.81,0.26;0.9,0.32;1,0.38;").with_settings({"even_spacing": true, "opacity": 0.93, "replaces": true, "texture_pressure": true, "paper": "charcoal", "paper_scale": 2.0, "texture_opts": {"brightness": 0.0375, "contrast": 1.2, "mode": "subtract"}, "pressure_ease": 0.0}).in_group("Paint").steadied(4.46),  # CSP's, measured: nothing under a light touch, then wider and denser; the paper's tooth showing where it is thin, filled where pressed
		Brush.new("Oil paint", 60.0, 0.1509, "0,0;0.16,0.11;0.31,0.225;0.45,0.35;0.59,0.46;0.71,0.631;0.81,0.7;0.89,0.82;1,0.84;").painting(0.6, 0.62, 0.08, 0.15).even_ink().with_settings({"opacity": 0.96, "even_spacing": true, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"brightness": 0.19, "contrast": 1.375}}).in_group("Paint"),  # CSP's, measured: dense, widening with pressure
		Brush.new("Flat marker", 50.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.05, 0.0).opacity_by("0,0;0.156,0.015;0.454,0.15;0.6,0.24;0.7,0.485;0.8,0.88;0.9,0.97;1,1;").scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "chisel").nib(0.0).with_settings({"flat_wash": true, "watercolor_edge": 0.0, "opacity": 0.99, "even_spacing": true, "tip_opts": {"thickness": 1.275}, "pressure_ease": 0.9}).steadied(0.34),  # CSP's, measured: a flat tip held level, thin drawn across, wide drawn down; even ink, deeper as it is pressed
		Brush.new("Oil on canvas", 34.0, 0.6, "0,0;1,1;").painting(0.85, 0.8, 0.08).on_paper("canvas", 0.6).in_group("Paint"),
		Brush.new("Dry brush", 28.0, 0.5, "0,0;1,1;").painting(0.9, 0.7, 0.08).on_paper("rough", 0.85, 0.6).in_group("Paint"),
		Brush.new("Watercolor paper", 44.0, 0.5, "0,0;1,1;").painting(0.3, 0.3, 0.1).washed().on_paper("watercolor", 0.5, 1.5).in_group("Paint"),
		Brush.new("Tapered watercolor", 40.0, 0.0, "0,0;0.156,0.289;0.309,0.739;0.454,0.931;0.588,0.931;0.707,0.95;0.809,0.965;0.891,0.98;0.951,0.99;0.988,1;1,1;").painting(0.062, 2.25, 0.1).opacity_by("0,0;0.16,0.07;0.31,0.114;0.45,0.136;0.59,0.169;0.71,0.169;0.81,0.23;0.89,0.23;1,0.24;").washed().with_settings({"flat_wash": true, "crisp_wash": true, "even_spacing": true, "watercolor_edge": 0.2, "opacity": 0.875}).tapered(80.0, 140.0).in_group("Paint").steadied(0.11),
		Brush.new("Wet wash", 30.0, 0.0, "0,0;0.156,0.403;0.309,0.569;0.454,0.744;0.588,0.753;0.707,0.86;0.809,0.905;0.891,0.953;0.951,0.98;0.988,1;1,1;").painting(0.1, 1.0, 0.1).washed().with_settings({"flow_curve": "0,0;0.15,0.36;0.3,0.52;0.6,0.731;0.8,0.95;1,1;", "flat_wash": true, "even_spacing": true, "watercolor_edge": 0.3, "opacity": 0.99, "size_scale": 4.1632, "texture_opts": {"bleed": 0.5, "edge_reach": 0.1, "hold": true, "tooth": "noise", "wash_grain": 2.0}, "speed": -0.626}).in_group("Paint").steadied(1.0),  # CSP's, measured: a broad wash (its 30 lays 128 px), near black pressed hard, soft-edged
		Brush.new("Thin gouache brush", 20.0, 0.0, "0,0;0.156,0.15;0.454,0.43;0.6,0.65;0.707,0.71;0.891,0.86;1,0.903;").painting(1.0, 0.92, 0.08, 0.0).even_ink().with_settings({"even_spacing": true, "opacity": 0.82, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"mode": "subtract", "brightness": 0.3, "contrast": 1.0}, "speed": 0.16, "speed_curve": "0,0;0.03,0;0.15,0.6;0.58,1;1,1;", "brush_tool": true}).in_group("Paint").steadied(1.0),  # CSP's, fitted: a thin even grey line
		Brush.new("Dry gouache", 80.0, 0.0, "0,0.6;0.3,0.906;0.6,0.906;1,1;").painting(0.5, 1.0, 0.3, 0.3).opacity_by("0,0;0.3,0.02;0.454,0.045;0.6,0.101;0.707,0.155;0.891,0.38;1,0.6;").scattered(0.12, 2, 0.4).with_settings({"even_spacing": true, "opacity": 0.88, "particle": 1.15, "paper": "charcoal", "paper_scale": 2.0, "texture_opts": {"mode": "speckle", "contrast": 0.75, "brightness": 0.015}, "brush_tool": true, "pressure_ease": 0.594}).in_group("Paint"),  # CSP's: dry paint dragged, as wide at any pressure; specks of it at the edge and under a light hand, filling the paper's tooth as it is pressed
		Brush.new("Streak brush", 40.0, 0.3, "0,0;0.5,0.8;1,1;").painting(0.9, 1.0, 0.05).even_ink().scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "bristles").with_settings({"tip_follow": true, "even_spacing": true, "opacity": 0.95, "brush_tool": true, "tip_opts": {"dry_out": 14.0, "dry_in": 2.0}}).in_group("Paint").steadied(2),  # streaky as it touches down, then full, breaking into bristle streaks as its paint runs out
		Brush.new("Flat bristle", 70.0, 0.45, "0,0;1,1;").painting(0.95, 1.0, 0.04).even_ink().scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "bristles").on_paper("canvas", 0.35).with_settings({"tip_follow": true, "even_spacing": true, "opacity": 0.97, "brush_tool": true, "tip_opts": {"dry_out": 9.0, "dry_in": 1.5}}).in_group("Paint").steadied(1),  # a broad stiff brush for backgrounds: drags dry quickly
		Brush.new("Dry-out round", 24.0, 0.15, "0,0;0.45,0.5;1,1;").painting(0.75, 1.0, 0.05).even_ink().with_settings({"tip_follow": true, "even_spacing": true, "brush_tool": true, "tip_opts": {"dry_out": 20.0, "dry_in": 2.5}}).tapered(0.0, 60.0).in_group("Paint").steadied(2),  # soft and round, drying out into a thin streaked tail: hair, grass
		Brush.new("Pointillism", 80.0, 0.7, "0,0;1,1;").painting(1.0, 1.0, 0.2).opacity_by("0,0.81;1,0.88;").scattered(0.5, 7, 0.4, 0.05, 0.14, 0.0, "chisel").with_settings({"particle": 0.6188, "tip_follow": true, "texture_opts": {"wash_grain": 0.0}, "flat_wash": true, "watercolor_edge": 0.0, "opacity": 0.95, "brush_tool": true, "scatter": 0.5}).in_group("Paint"),  # CSP's: flat dabs of paint along the line, each its own size and shade, the last laid on top
		Brush.new("Flat watercolor brush", 100.0, 0.0, "0,0.6;0.156,0.64;0.454,0.648;0.707,0.887;0.891,1;1,1;").painting(1.0, 1.0, 0.05).opacity_by("0,0.1;0.156,0.3;0.454,0.433;0.707,0.56;0.891,0.62;1,0.65;").scattered(0.0, 1, 0.0, 0.0, 0.0, 0.0, "slab").nib(90.0).with_settings({"flat_wash": true, "crisp_wash": true, "watercolor_edge": 0.4, "opacity": 0.95, "even_spacing": true, "brush_tool": true}).in_group("Paint"),  # CSP's: a flat wash brush held across the line, its ends cut square, crisp edged
		Brush.new("Rough wash", 150.0, 0.0, "0,0;0.156,0.1;0.454,0.4;0.707,0.75;1,1;").painting(0.6, 1.0, 0.3).opacity_by("0,0;0.156,0.02;0.454,0.2;0.6,0.33;0.707,0.661;0.891,0.85;1,1;").scattered(0.1507, 2, 0.45, 1.0, 0.0, 0.0, "bloom").with_settings({"particle": 1.0, "flat_wash": true, "watercolor_edge": 0.3, "opacity": 0.9203, "brush_tool": true, "texture_opts": {"wash_grain": 0.0}, "pressure_ease": 0.9, "size_scale": 1.0031}).in_group("Paint"),  # CSP's: ragged blots, dark at the core, lighter blots about it
		Brush.new("Soft bleed", 120.0, 0.6, "0,0;1,1;").painting(0.1, 1.0, 0.06).opacity_by("0,0;0.156,0.183;0.454,0.254;0.707,0.36;1,0.465;").with_settings({"flat_wash": true, "watercolor_edge": 0.0, "texture_opts": {"bleed": 0.5, "edge_reach": 0.5, "tooth": true}, "opacity": 0.95, "even_spacing": true, "size_jitter": 0.3, "particle": 0.8, "brush_tool": true, "speed": -0.2, "speed_curve": "0,1;0.06,0.65;0.15,0.2;0.6,0;1,0;"}).in_group("Paint"),  # CSP's: a pale wash as wide at any pressure, the paper's cells in it, bleeding out softly at its edge
		Brush.new("Round mixing brush", 50.0, 0.06, "0,0;0.156,0.143;0.454,0.656;0.707,0.95;1,1;").painting(1.0, 1.0, 0.08, 0.0).even_ink().with_settings({"even_spacing": true, "mix_mode": "running", "mix_amount": 1.0, "mix_amount_curve": "0,0.4;0.3,0.65;0.6,0.9;1,1;", "mix_density": 0.95, "mix_stretch": 0.3, "brush_tool": true}).in_group("Paint"),  # CSP's: paint carried along, picking up the colours it passes and starting from the canvas under it
		Brush.new("Gouache blender", 80.0, 0.3, "0,0;1,1;").painting(0.5, 1.0, 0.08, 0.0).even_ink().with_settings({"even_spacing": true, "mix_mode": "smear", "mix_amount": 0.0, "mix_density": 0.105, "mix_stretch": 0.525, "brush_tool": true}).in_group("Paint"),  # CSP's: no paint of its own, the paint under it dragged and blended
		Brush.new("Paint and apply", 40.0, 0.0, "0,0;0.156,0.25;0.3,0.433;0.454,0.693;0.707,1;1,1;").painting(0.8, 1.0, 0.08).opacity_by("0,0;0.2,0.45;0.45,1.0;1,1;").with_settings({"even_spacing": true, "mix_mode": "running", "mix_amount": 1.0, "mix_amount_curve": "0,0;0.3,0;0.45,0.55;0.6,1;1,1;", "mix_density": 0.9463, "mix_stretch": 0.3, "brush_tool": true, "opacity": 1.0}).in_group("Paint"),  # CSP's: soft paint, carrying on what it passes
		Brush.new("Watery brush", 120.0, 0.3, "0,0;1,1;").painting(0.4, 1.0, 0.08).opacity_by("0,0;0.3,0.022;0.6,0.028;1,0.043;").with_settings({"erases": true, "even_spacing": true, "brush_tool": true}).in_group("Paint"),  # CSP's: water on the brush, the paint under it thinned, the more as it is pressed
		Brush.new("Watercolor splash", 300.0, 0.8, "0,0;1,1;").painting(0.4, 1.0, 0.4475, 0.12).opacity_by("0,0.95;1,1;").scattered(0.4065, 1, 0.8257, 1.0, 0.05, 0.0, "blot").with_settings({"particle": 0.3, "opacity": 1.0, "paper": "fibre", "paper_scale": 0.667, "tip_opts": {"tips": ["blot", "blot", "spatter", "blot", "blot", "blot"]}, "sprays": true}).in_group("Paint"),  # CSP's, measured at its 300: soft-edged blooms of every size along the line, more the longer it is drawn (sprayed on a clock), the paper's fibres in them
		Brush.new("Thick oil", 60.0, 0.0, "0,0;0.156,0.091;0.309,0.556;0.454,0.624;0.588,0.731;0.707,0.731;0.809,0.899;0.891,0.899;0.951,0.905;0.988,0.92;1,0.92;").painting(0.9881, 1.0, 0.06, 0.0).even_ink().with_settings({"even_spacing": true, "mix_mode": "blend", "mix_amount": 0.65, "mix_density": 1.0}).in_group("Paint").steadied(3.82),  # CSP's, measured: solid, mixing only with the paint already on the layer
		Brush.new("Watercolor", 60.0, 0.0, "0,0;0.156,0.289;0.309,0.739;0.454,0.931;0.588,0.931;0.707,0.95;0.809,0.965;0.891,0.98;0.951,0.99;0.988,1;1,1;").painting(0.062, 2.25, 0.1).opacity_by("0,0;0.16,0.07;0.31,0.114;0.45,0.136;0.59,0.169;0.71,0.169;0.81,0.23;0.89,0.23;1,0.24;").washed().with_settings({"flat_wash": true, "crisp_wash": true, "even_spacing": true, "watercolor_edge": 0.2, "opacity": 0.875, "pressure_ease": 0.0}).in_group("Paint").steadied(0.11),  # CSP's round watercolor, measured: an even wash, deeper as it is pressed; going back over it leaves it as it was, a crossing deepens it
		# Airbrush.
		# Airbrush: CSP's Soft, measured on the tablet: density rising with
		# pressure to about three fifths of full ink. Fewer dabs, each less
		# faint: twenty-five dabs of 6/255 overlapping stalled in the 8-bit
		# layer (density fell as pressure rose); sixteen of up to 15/255 (the soft tip overlaps that many) do not.
		Brush.new("Airbrush", 150.0, 1.0, "0,0;1,1;").painting(0.05, 0.36, 0.25, 0.0).opacity_by("0,0;0.16,0.089;0.31,0.169;0.45,0.237;0.59,0.304;0.71,0.374;0.81,0.374;0.89,0.456;1,0.48;").with_settings({"even_spacing": true}).in_group("Airbrush").steadied(1.0),  # CSP's soft airbrush, measured: one width, pressure only deepening it; as dense slow or quick
		Brush.new("Soft airbrush", 160.0, 1.0, "0,0;1,1;").painting(0.05, 0.22, 0.25, 0.0).opacity_by("0,0;0.16,0.089;0.31,0.169;0.45,0.237;0.59,0.304;0.71,0.374;0.81,0.374;0.89,0.456;1,0.48;").with_settings({"even_spacing": true}).in_group("Airbrush").steadied(1.0),  # the same, lighter: about two thirds of its density
		Brush.new("Grain spray", 250.0, 0.0, "0,0;0.156,0.198;0.309,0.32;0.454,0.544;0.588,0.598;0.707,0.78;0.809,0.78;0.891,0.8;1,0.8;").painting(0.2, 0.125, 0.1, 0.6).with_settings({"flow_curve": "0,0;1,1;", "even_spacing": true, "paper": "pencil", "paper_scale": PENCIL_GRAIN, "texture_opts": {"brightness": 0.16, "contrast": 0.45}, "pressure_ease": 0.0}).in_group("Airbrush").steadied(2.5),  # CSP's noise airbrush, measured: a soft cloud of fine grain all through it
		Brush.new("Spray", 150.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.9).scattered(0.5844, 67, 0.6, 0.0, 0.0, 0.0, "dot").specks(0.0293).with_settings({"density_curve": "0,0.05;0.3,0.12;0.6,0.35;1,1;", "opacity": 1.0, "speed_opacity": 0.3}).in_group("Airbrush"),  # CSP's, fitted: fine dark specks about the line, many more the harder it is pressed, fewer drawn quickly
		Brush.new("Droplet", 150.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.0).scattered(0.3761, 105, 0.9839, 1.0, 0.0, 0.0, "droplet").specks(0.09).even_ink().with_settings({"density_curve": "0,0.1;0.3,0.5;0.6,0.75;1,1;", "tip_opts": {"thickness": 0.45}, "opacity": 1.0}).in_group("Airbrush"),  # CSP's, measured: solid seed-like drops of every size, most of them small, thrown every way, more the harder it is pressed
		Brush.new("Running color spray", 200.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.6, 0.75).scattered(0.5328, 10, 0.6, 1.0, 0.35, 0.0, "blot").specks(0.4).even_ink().with_settings({"paper": "pencil", "paper_scale": PENCIL_GRAIN, "speed": -0.4, "speed_curve": "0,1;0.06,0.65;0.15,0.2;0.6,0;1,0;"}).in_group("Airbrush"),  # CSP's, measured: soft grainy puffs crowding along the line
		# Decoration (CSP's): shapes thrown along the line.
		# Sizes, spacing and spread as CSP's own make them (measured on the tablet, 5 Oct 2026).
		Brush.new("Sparkle", 100.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.8).scattered(0.7, 1, 0.75, 0.15, 0.3, 0.0, "sparkle").specks(0.6).in_group("Decoration"),
		Brush.new("Stars", 80.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.4).scattered(0.8, 1, 0.7, 1.0, 0.2, 0.0, "star").specks(0.55).in_group("Decoration"),
		Brush.new("Glitter", 100.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.0).scattered(0.4, 50, 0.8, 0.0, 0.6, 0.08, "dot").specks(0.1).in_group("Decoration"),
		Brush.new("Hearts", 80.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.6).scattered(0.8, 1, 0.6, 0.35, 0.1, 0.05, "heart").specks(0.6).in_group("Decoration"),
		Brush.new("Petals", 200.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.65).scattered(0.36, 1, 0.5, 1.0, 0.25, 0.04, "petal").specks(0.55).in_group("Decoration"),
		Brush.new("Feather", 200.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 2.0).scattered(0.5, 1, 0.4, 1.0, 0.0, 0.0, "feather").specks(0.95).in_group("Decoration"),
		Brush.new("Leaves", 150.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.3).scattered(0.5, 1, 0.5, 1.0, 0.2, 0.1, "leaf").specks(0.55).in_group("Decoration"),
		Brush.new("Dappled light", 140.0, 0.8, "0,0;1,1;").painting(0.0, 0.5, 1.1).scattered(0.9, 3, 0.7, 0.0, 0.6, 0.0, "dot").specks(0.45).with_settings({"val_jitter": 0.3, "hue_jitter": 0.05}).in_group("Decoration"),  # soft spots of light through leaves
		Brush.new("Zipper", 30.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("zipper", 1.0).in_group("Decoration"),
		Brush.new("Rain", 60.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.0).scattered(0.9, 2, 0.6, 0.0, 0.4, 0.0, "droplet").specks(0.4).in_group("Decoration"),
		# Patterns strung along the line (CSP's decoration brushes); one size
		# all along, so the spacing leaves no gaps where the pen presses light.
		Brush.new("Chain", 30.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("chain", 1.55).in_group("Decoration"),
		Brush.new("Stitches", 24.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("stitch", 2.2).in_group("Decoration"),
		Brush.new("Rope", 30.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("rope", 0.75).in_group("Decoration"),
		Brush.new("Lace", 34.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("scallop", 1.9).in_group("Decoration"),
		Brush.new("Dashes", 16.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 1.0).patterned("dash", 2.6).in_group("Decoration"),
		Brush.new("Film", 60.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("film").in_group("Decoration"),
		Brush.new("Washi tape", 56.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("tape").in_group("Decoration"),
		Brush.new("Vine", 50.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("vine").in_group("Decoration"),
		Brush.new("Rail track", 44.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("rail").in_group("Decoration"),
		Brush.new("Lace trim", 40.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("lace").in_group("Decoration"),
		# CSP's Background decorations: scenery stamped or laid along a line.
		Brush.new("Clouds", 260.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.9).scattered(0.5, 1, 0.45, 0.0, 0.15, 0.0, "cloud").specks(0.6).in_deco("Background"),
		Brush.new("Stones", 90.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.2).scattered(0.8, 2, 0.6, 1.0, 0.3, 0.0, "stone").specks(0.5).in_deco("Background"),
		Brush.new("Grass tufts", 120.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.9).scattered(0.6, 1, 0.45, 0.2, 0.15, 0.04, "tuft").specks(0.6).in_deco("Background"),
		Brush.new("Bushes", 220.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.75).scattered(0.4, 1, 0.4, 0.0, 0.1, 0.05, "bush").specks(0.6).in_deco("Background"),
		Brush.new("Bricks", 70.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("bricks").in_deco("Background"),
		Brush.new("Fence", 90.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("fence").in_deco("Background"),
		Brush.new("Grass verge", 70.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("grass").in_deco("Background"),
		# CSP's Ruled line decorations: lines that run together along the stroke.
		Brush.new("Double line", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("double").in_deco("Ruled line"),
		Brush.new("Triple line", 26.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("triple").in_deco("Ruled line"),
		Brush.new("Wavy line", 22.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("wavy").in_deco("Ruled line"),
		Brush.new("Zigzag line", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("zigzag").in_deco("Ruled line"),
		Brush.new("Dot-dash line", 14.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("dotdash").in_deco("Ruled line"),
		# CSP's Hatching decorations: a band of hatching along the stroke, as wide as the brush.
		Brush.new("Hatching", 40.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("hatch").in_deco("Hatching"),
		Brush.new("Cross hatching", 40.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("crosshatch").in_deco("Hatching"),
		Brush.new("Fine hatching", 30.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("hatch_fine").in_deco("Hatching"),
		Brush.new("Hatching across", 40.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("hatch_across").in_deco("Hatching"),
		Brush.new("Rough hatching", 46.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.1).ribboned("hatch_rough").in_deco("Hatching"),
	]


## CSP's eraser sub tools, each a way of taking ink away, listed with a
## stroke preview as the brushes are. On a raster layer each erases with its
## own tip, hardness, flow and pressure; on a vector layer the vector ones
## cut as their mode says and the rest bite what they touch.
static func erasers() -> Array[Brush]:
	var out: Array[Brush] = [
		# Hard and Soft as CSP's, measured on the tablet (an eraser's ramp across
		# a band of ink): the hard one's bite follows pressure as a pen does;
		# the soft one takes ink off wholly only in its middle, and only past
		# half the pressure.
		Brush.new("Hard", 20.0, 0.0, "0,0;0.16,0.14;0.31,0.33;0.45,0.48;0.59,0.67;0.71,0.76;0.81,0.86;0.89,0.9;1,0.95;").painting(1.0, 1.0, 0.15).as_eraser(""),
		Brush.new("Soft", 60.0, 1.0, "0,0;1,1;").painting(0.0, 0.12, 0.1).opacity_by("0,0;0.3,0.1;0.6,0.5;1,1;").as_eraser(""),
		Brush.new("Vector eraser", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.15).as_eraser("crossing").referring_all(),  # CSP's "Vector" comes so
		Brush.new("Vector taper", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.15).as_eraser("area").tapering_cuts(4.0),
		Brush.new("Vector whole line", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.15).as_eraser("whole"),
		Brush.new("Multiple layers", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.15).as_eraser("area").on_all_layers(),
		Brush.new("Snap eraser", 20.0, 1.0, "0,0;1,1;").painting(1.0, 1.0, 0.15).as_eraser("area").snapping_to_rulers(),
		Brush.new("Kneaded", 44.0, 0.9, "0,0;1,1;").painting(0.15, 0.08, 0.08).as_eraser(""),
		Brush.new("Rough", 32.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 0.5).scattered(0.35, 6, 0.6, 1.0, 0.5, 0.0, "dot").specks(0.35).as_eraser(""),
		Brush.new("Pencil eraser", 8.0, 0.35, "0,0;0.5,0.4;1,1;").painting(0.85, 1.0, 0.12).as_eraser(""),
		Brush.new("Dynamic", 30.0, 0.0, "0,0;0.3,0.08;0.7,0.6;1,1;").painting(0.6, 1.0, 0.12).opacity_by("0,0;0.4,0.5;1,1;").as_eraser(""),  # CSP's dynamic eraser: a light touch takes a little off thinly, a firm one a lot, wide
		Brush.new("Dots", 28.0, 0.8, "0,0;1,1;").painting(1.0, 1.0, 1.4).scattered(1.1, 3, 0.7, 0.0, 0.3, 0.0, "dot").specks(0.3).as_eraser(""),
	]
	return out


## A flat nib held at `degrees` (Stroke.tip_angle "fixed:"), as a
## calligraphy pen: thick across that angle, thin along it.
func nib(degrees: float) -> Brush:
	tip_angle = "fixed:%s" % degrees
	return self


## An eraser that follows the ruler.
func snapping_to_rulers() -> Brush:
	snaps = true
	return self


## An eraser that works on every visible, unlocked layer at once.
func referring_all() -> Brush:
	refer_all = true
	return self


func on_all_layers() -> Brush:
	all_layers = true
	return self


## A vector eraser whose cuts fade out instead of stopping square.
func tapering_cuts(widths: float) -> Brush:
	cut_taper = widths
	return self


func as_eraser(mode: String) -> Brush:
	category = "Eraser"
	vector_erase = mode
	paint = false
	if flow >= 1.0:
		pressure_flow = false  # it takes the ink away wholly where it passes; the soft ones fade with pressure
	return self


## As the settings keep a brush of the user's own.
func to_dict() -> Dictionary:
	return {"title": title, "width": width, "min_size": min_size, "curve": curve, "taper_in": taper_in,
		"taper_out": taper_out, "hardness": hardness, "flow": flow, "spacing": spacing, "even_spacing": even_spacing, "grain": grain,
		"pressure_flow": pressure_flow, "paint": paint, "opacity": opacity, "watercolor": watercolor, "stab": stab, "post": post, "tilt": tilt, "speed": speed, "speed_opacity": speed_opacity, "speed_curve": speed_curve,
		"scatter": scatter, "density": density, "size_jitter": size_jitter, "angle_jitter": angle_jitter,
		"opacity_jitter": opacity_jitter, "hue_jitter": hue_jitter, "sat_jitter": sat_jitter, "val_jitter": val_jitter, "jitter_target": jitter_target, "tip": tip, "category": category, "deco": deco, "particle": particle,
		"tip_follow": tip_follow, "ribbon": ribbon, "paper": paper, "paper_scale": paper_scale, "pigment": pigment, "dual": dual, "flow_curve": flow_curve, "scatter_curve": scatter_curve,
		"density_curve": density_curve, "tip_angle": tip_angle, "tip_opts": tip_opts,
		"watercolor_edge": watercolor_edge, "watercolor_vivid": watercolor_vivid, "antialias": antialias, "taper_affects": taper_affects, "sub_mix": sub_mix, "magnet": magnet, "magnet_range": magnet_range, "blend": blend, "texture_pressure": texture_pressure, "flat_wash": flat_wash, "crisp_wash": crisp_wash, "replaces": replaces, "brush_tool": brush_tool, "lift_lag": lift_lag, "size_scale": size_scale, "pressure_ease": pressure_ease, "erases": erases, "texture_opts": texture_opts, "anti_overflow": anti_overflow, "inside_lines": inside_lines, "sprays": sprays, "screen_size": screen_size, "mix_mode": mix_mode, "mix_amount": mix_amount, "mix_amount_curve": mix_amount_curve, "mix_density": mix_density, "mix_stretch": mix_stretch, "mix_perceptual": mix_perceptual, "stroke_hue": stroke_hue, "stroke_sat": stroke_sat, "stroke_val": stroke_val,
		"vector_erase": vector_erase, "cut_taper": cut_taper, "taper_percent": taper_percent, "all_layers": all_layers, "refer_all": refer_all, "snaps": snaps}


## d's settings laid on this brush, in place (rows and the pen keep pointing at it).
func take(d: Dictionary) -> void:
	title = d.get("title", title)
	width = d.get("width", 10.0)
	min_size = d.get("min_size", 0.05)
	curve = d.get("curve", "0,0;1,1;")
	taper_in = d.get("taper_in", 0.0)
	taper_percent = d.get("taper_percent", false)
	all_layers = d.get("all_layers", false)
	refer_all = d.get("refer_all", false)
	snaps = d.get("snaps", false)
	taper_out = d.get("taper_out", 0.0)
	hardness = d.get("hardness", 1.0)
	flow = d.get("flow", 1.0)
	spacing = d.get("spacing", 0.3)
	even_spacing = d.get("even_spacing", false)
	grain = d.get("grain", 0.0)
	pressure_flow = d.get("pressure_flow", false)
	paint = d.get("paint", false)
	opacity = d.get("opacity", 1.0)
	watercolor = d.get("watercolor", false)
	stab = d.get("stab", -1)
	vector_erase = d.get("vector_erase", "")
	cut_taper = d.get("cut_taper", 0.0)
	post = d.get("post", 0)
	tilt = d.get("tilt", 0.0)
	speed = d.get("speed", 0.0)
	speed_opacity = d.get("speed_opacity", 0.0)
	speed_curve = d.get("speed_curve", "")
	scattered(d.get("scatter", 0.0), d.get("density", 1), d.get("size_jitter", 0.0), d.get("angle_jitter", 0.0),
			d.get("opacity_jitter", 0.0), d.get("hue_jitter", 0.0), d.get("tip", ""))
	sat_jitter = d.get("sat_jitter", 0.0)
	jitter_target = d.get("jitter_target", "main")
	val_jitter = d.get("val_jitter", 0.0)
	category = d.get("category", "Pen")
	deco = d.get("deco", "")
	particle = d.get("particle", 1.0)
	tip_follow = d.get("tip_follow", false)
	ribbon = d.get("ribbon", "")
	paper = d.get("paper", "")
	paper_scale = d.get("paper_scale", 1.0)
	pigment = d.get("pigment", false)
	dual = d.get("dual", {}).duplicate()
	flow_curve = d.get("flow_curve", "")
	scatter_curve = d.get("scatter_curve", "")
	density_curve = d.get("density_curve", "")
	tip_angle = d.get("tip_angle", "")
	tip_opts = (d.get("tip_opts", {}) as Dictionary).duplicate(true)
	watercolor_edge = d.get("watercolor_edge", 0.5)
	watercolor_vivid = d.get("watercolor_vivid", false)
	antialias = int(d.get("antialias", 2))
	taper_affects = int(d.get("taper_affects", 0))
	sub_mix = float(d.get("sub_mix", 0.0))
	magnet = int(d.get("magnet", 0))
	magnet_range = float(d.get("magnet_range", 0.0))
	blend = d.get("blend", "normal")
	texture_pressure = d.get("texture_pressure", false)
	flat_wash = d.get("flat_wash", false)
	crisp_wash = d.get("crisp_wash", false)
	replaces = d.get("replaces", false)
	brush_tool = d.get("brush_tool", false)
	lift_lag = d.get("lift_lag", 0.0)
	size_scale = d.get("size_scale", 1.0)
	pressure_ease = d.get("pressure_ease", 0.0)
	erases = d.get("erases", false)
	texture_opts = (d.get("texture_opts", {}) as Dictionary).duplicate()
	anti_overflow = d.get("anti_overflow", false)
	inside_lines = d.get("inside_lines", false)
	sprays = d.get("sprays", false)
	screen_size = d.get("screen_size", false)
	mix_mode = d.get("mix_mode", "")
	mix_amount = d.get("mix_amount", 0.6)
	mix_amount_curve = d.get("mix_amount_curve", "")
	mix_density = d.get("mix_density", 1.0)
	mix_stretch = d.get("mix_stretch", 0.5)
	mix_perceptual = d.get("mix_perceptual", true)
	stroke_hue = d.get("stroke_hue", 0.0)
	stroke_sat = d.get("stroke_sat", 0.0)
	stroke_val = d.get("stroke_val", 0.0)


static func from_dict(d: Dictionary) -> Brush:
	var b := Brush.new("Brush", 10.0, 0.05, "0,0;1,1;")
	b.take(d)
	b.initial = (d.get("initial", {}) as Dictionary).duplicate(true)
	b.custom = true
	return b


## What a brush is that the pen does not carry: it never changes by drawing with it.
const NOT_FROM_PEN := ["title", "category", "deco", "vector_erase", "cut_taper", "all_layers", "refer_all", "snaps"]


## The settings in `now` that differ from `base`: a built-in brush keeps only what the user changed,
## so a later fix to the preset still reaches everything else.
static func edits(base: Dictionary, now: Dictionary) -> Dictionary:
	var out := {}
	for k: String in now:
		if k not in NOT_FROM_PEN and not _same(base.get(k), now[k]):
			out[k] = now[k]
	return out


static func _same(a: Variant, b: Variant) -> bool:
	if typeof(a) in [TYPE_INT, TYPE_FLOAT] and typeof(b) in [TYPE_INT, TYPE_FLOAT]:
		return is_equal_approx(float(a), float(b))  # the settings file brings ints back as floats
	if a is Dictionary and b is Dictionary:
		if a.size() != b.size():
			return false
		for k: Variant in a:
			if not b.has(k) or not _same(a[k], b[k]):
				return false
		return true
	return typeof(a) == typeof(b) and a == b

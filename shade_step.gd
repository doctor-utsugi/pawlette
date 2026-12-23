class_name ShadeStep
extends RefCounted

## A colour a step into shadow or light, as Krita's darker/lighter keys but turning the hue
## as painters do: shadows cooler and a little richer, lights warmer and paler.
## `cfg` is Settings' "shade" section: step (OK lightness), hue (degrees a step at most),
## saturation (a step's change), shadow_hue and light_hue (where the hue turns towards).


## `dir` -1 for shadow, +1 for light.
static func step(c: Color, dir: int, cfg: Dictionary) -> Color:
	var h := c.ok_hsl_h * 360.0
	var s := c.ok_hsl_s
	var colourful := clampf(s * 5.0, 0.0, 1.0)  # a grey has no hue to turn and takes none on
	var target: float = cfg["shadow_hue"] if dir < 0 else cfg["light_hue"]
	h += clampf(wrapf(target - h, -180.0, 180.0), -cfg["hue"], cfg["hue"]) * colourful
	s = clampf(s - dir * cfg["saturation"] * colourful, 0.0, 1.0)
	var l := clampf(c.ok_hsl_l + dir * cfg["step"], 0.0, 1.0)
	return Color.from_ok_hsl(wrapf(h, 0.0, 360.0) / 360.0, s, l, c.a)


## `n` steps into shadow, the colour itself, `n` into light: darkest first.
static func ramp(c: Color, n: int, cfg: Dictionary) -> Array[Color]:
	var out: Array[Color] = [c]
	var dark := c
	var light := c
	for i in n:
		dark = step(dark, -1, cfg)
		light = step(light, 1, cfg)
		out.push_front(dark)
		out.push_back(light)
	return out

class_name ColorMix
extends RefCounted

## CSP 2.0's perceptual mixing: colours blended in OkLab (Ottosson 2020), where halfway reads as
## halfway to the eye and a mix keeps its brightness, instead of in sRGB, where red and green
## make a muddy brown and blue with yellow turns grey.


## `a` to `b` by `t`: in OkLab when `perceptual`, else as Color.lerp. Alpha always linearly.
static func mix(a: Color, b: Color, t: float, perceptual := true) -> Color:
	if not perceptual:
		return a.lerp(b, t)
	var la := to_oklab(a)
	var lb := to_oklab(b)
	var l := la.lerp(lb, t)
	var out := from_oklab(l)
	out.a = lerpf(a.a, b.a, t)
	return out


static func to_oklab(c: Color) -> Vector3:
	var r := _linear(c.r)
	var g := _linear(c.g)
	var b := _linear(c.b)
	var l := pow(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b, 1.0 / 3.0)
	var m := pow(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b, 1.0 / 3.0)
	var s := pow(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b, 1.0 / 3.0)
	return Vector3(0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
			1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
			0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


static func from_oklab(lab: Vector3) -> Color:
	var l := lab.x + 0.3963377774 * lab.y + 0.2158037573 * lab.z
	var m := lab.x - 0.1055613458 * lab.y - 0.0638541728 * lab.z
	var s := lab.x - 0.0894841775 * lab.y - 1.2914855480 * lab.z
	l = l * l * l
	m = m * m * m
	s = s * s * s
	return Color(_srgb(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
			_srgb(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
			_srgb(-0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s))


## CIE L*a*b* (D65) for the colour slider's Lab: L 0-100, a and b about -128 to 127.
static func to_lab(c: Color) -> Vector3:
	var r := _linear(c.r)
	var g := _linear(c.g)
	var b := _linear(c.b)
	var x := (0.4124 * r + 0.3576 * g + 0.1805 * b) / 0.95047
	var y := 0.2126 * r + 0.7152 * g + 0.0722 * b
	var z := (0.0193 * r + 0.1192 * g + 0.9505 * b) / 1.08883
	var fx := _f(x)
	var fy := _f(y)
	var fz := _f(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))


static func from_lab(lab: Vector3) -> Color:
	var fy := (lab.x + 16.0) / 116.0
	var fx := fy + lab.y / 500.0
	var fz := fy - lab.z / 200.0
	var x := _finv(fx) * 0.95047
	var y := _finv(fy)
	var z := _finv(fz) * 1.08883
	return Color(_srgb(3.2406 * x - 1.5372 * y - 0.4986 * z), _srgb(-0.9689 * x + 1.8758 * y + 0.0415 * z), _srgb(0.0557 * x - 0.2040 * y + 1.0570 * z))


static func _f(t: float) -> float:
	return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0


static func _finv(t: float) -> float:
	return t * t * t if t > 0.206893 else (t - 16.0 / 116.0) / 7.787


static func _linear(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)


static func _srgb(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * 12.92 if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055

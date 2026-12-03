# Pawlette - (c) 2026 Doctor Utsugi. All rights reserved. See LICENSE.
class_name BrushTip
extends RefCounted

## The round tip, hard to soft: a disc solid in its core that fades to nothing
## at its rim, the core's size set by the hardness. Gives the fade as a
## function and the tip textures the painter stamps, one per hardness step.

const SIZE := 128
const LEVELS := 20

static var _soft_tips := {}  # hardness level -> its ImageTexture, built on first use


## The tip to stamp for `hardness`, rounded to one of LEVELS + 1 steps. The
## hardest step is InkPainter's own dab, the very object: the painter tells
## hard tips apart by identity. `antialias` only matters for that one.
static func texture(hardness: float, antialias := 2) -> Texture2D:
	var level := roundi(clampf(hardness * LEVELS, 0.0, LEVELS))
	if level >= LEVELS:
		return InkPainter.dab_texture(antialias)
	var tip: Texture2D = _soft_tips.get(level)
	if tip == null:
		tip = _make_soft_tip(level)
		_soft_tips[level] = tip
	return tip


## Opacity at (x, y) px from the centre of a tip `diameter` px across.
static func opacity(x: float, y: float, diameter: float, hardness: float) -> float:
	# Scale factors first, then products: dividing by the radius instead
	# rounds differently, and at the rim of an over-hard tip that flips 0 and 1.
	var k := 2.0 / diameter
	var kc := 2.0 / (maxf(hardness, 0.01) * diameter)
	var q := (x * k) * (x * k) + (y * k) * (y * k)
	if q > 1.0:
		return 0.0
	# One pixel further out on each axis: the core's own edge gets antialiased.
	var cx := (absf(x) + 1.0) * kc
	var cy := (absf(y) + 1.0) * kc
	var p := cx * cx + cy * cy
	if p < 1.0:
		return 1.0
	return 1.0 - q * (p - 1.0) / (p - q)


static func _make_soft_tip(level: int) -> ImageTexture:
	var img := Image.create(SIZE, SIZE, false, Image.FORMAT_RGBA8)
	var hardness := float(level) / LEVELS
	var centre := (SIZE - 1) / 2.0
	for j in SIZE:
		for i in SIZE:
			var a := clampf(opacity(i - centre, j - centre, SIZE, hardness), 0.0, 1.0)
			img.set_pixel(i, j, Color(1.0, 1.0, 1.0, a))
	img.generate_mipmaps()  # previews draw it a few px wide
	return ImageTexture.create_from_image(img)

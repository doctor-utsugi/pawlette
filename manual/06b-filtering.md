<!-- icon: sliders-horizontal -->
# Filters and colour adjustments

A **filter** changes the pixels of a raster layer. An **adjustment layer** changes how the layers below look and can be edited at any time.

## Using a filter {#filter-use}

1. Pick a raster layer. To change only a part of it, select that part first.
2. Choose **Filter...** and pick a filter.
3. Move the sliders. The preview shows the result; **Preview** switches it off to compare.
4. Press **Apply**, or **Cancel** to leave the layer as it was. Undo takes an applied filter back.

Filters with a centre (zoom, spin, whirlpool and others) let you tap the page to place it. The row of buttons at the top runs Blur, Sharpen, Artistic, Retro film, Chromatic aberration or Noise with one tap and default settings. On a vector layer, rasterize it first.

## Blurs {#filter-blur}

![The blurs and the glow](img/fx-filters-blur.png)

- **Gaussian blur** (radius): an even softening. Use it to push a background out of focus or to soften a painted shadow.
- **Blur (stronger)** (radius 10 to 300): the same blur with a much wider range, for backgrounds reduced to patches of colour.
- **Motion blur** (length, angle): smears along one direction. Use it behind something running or a passing car.
- **Zoom blur** (amount, centre): smears out from a point, to make something rush at the reader.
- **Spin blur** (angle, centre): smears around a point, for turning wheels and spinning moves.
- **Lens blur** (radius): blurs like a camera, turning bright spots into discs. Use it for city lights behind a figure.
- **Glow** (radius, amount): light parts bloom over their surroundings. Use it on lamps, magic effects and sunlit edges.

## Sharpening {#filter-sharpen}

![A soft picture and the three ways of sharpening it](img/fx-filters-sharpen.png)

- **Sharpen** (amount): a light sharpening, for a picture that went soft after scaling.
- **Sharpen more** (amount): twice as strong over a wider reach.
- **Unsharp mask** (radius, amount): you choose both how wide and how strong. Use it to firm up scanned pencil lines. Too much leaves haloes.

## Distortions {#filter-distort}

![The distortion filters](img/fx-filters-distort.png)

- **Wave** (amplitude, wavelength): ripples the picture sideways. Use it for heat haze or a dream.
- **Ripple** (amplitude, wavelength, centre): rings spreading from a point, like a drop in water.
- **Zigzag** (turn, ridges, centre): rings twisted back and forth, for a shock or dizziness.
- **Whirlpool** (turn, reach, centre): swirls the middle. Use it for portals and swirling smoke.
- **Fish-eye** (amount, centre): bulges outwards, for a wide-angle look.
- **Pinch** (amount, centre): draws the picture in towards the centre.
- **Polar coordinates** (amount): wraps the width of the picture around its middle. Draw straight vertical lines, apply it, and you get radiating lines.
- **Curved surface** (curve, across or up and down): wraps the picture around a cylinder, to put a label on a bottle.
- **Geometric distortion**: barrel with a positive value, pincushion with a negative one. Use it to match or correct a lens.
- **Chromatic aberration** (offset, centre): splits the red and blue apart, for a glitch or old-lens look.

## Styles and textures {#filter-style}

![Filters that restyle the picture](img/fx-filters-style.png)

- **Desaturate** (amount): removes colour. Use it to check values or to grey out a flashback.
- **Posterize** (levels): reduces each channel to a few steps, for poster-like flat colour.
- **Mosaic** (cell size): big square pixels, to censor something or as a pixel effect.
- **Crystallize** (cell size): irregular polygons, for a stained-glass or shattered look.
- **Noise** (amount): grain on the painted pixels, so flat areas look less digital.
- **Perlin noise** (size, contrast): replaces the layer with soft grey clouds. Use it on a new layer with Multiply or Screen for fog and texture.
- **Artistic** (colour steps, outlines): flat colours with drawn outlines, to turn a photo into a background.
- **Pencil drawing** (lines, shading): grey graphite on white from any picture, as a sketch reference.
- **Retro film** (dark rim, grain, sepia): an old photograph.
- **Normal map** (depth): reads lightness as height and writes the colours a game or 3D program uses for lighting.

## Quick filter {#filter-quick}

**Quick filter** gives the layer a ready-made look. The **Look** slider picks it by number and **amount** sets how strongly. Use it to set the mood of a finished page in one step.

![Quick filter looks 0 to 6](img/fx-filters-quick.png)

## Shape and depth {#filter-shape}

![Drop shadow, Inflate and Normal map](img/fx-filters-shape.png)

- **Drop shadow** (across, down, softness, opacity, colour from black to the main colour): a shadow behind what is on the layer, to lift lettering or a cut-out off the page.
- **Inflate** (roundness, depth): lights the shapes as if puffed up, for buttons, bubbles and quick volume.

## Cleaning up {#filter-clean}

![Line width, dust, tone, grain and JPEG cleaning](img/fx-filters-clean.png)

- **Line width** (-10 to 10): thickens or thins raster lines. Use it when scanned or finished line art came out too light or too heavy.
- **Remove dust** (largest speck size): erases small separate blobs, for scanner dirt. Dots in your drawing that are small enough go too, and faint traces can remain.
- **Smoothing** (radius 1 or 2): removes grain. Edges stay sharper than with a blur.
- **Remove tone (dots to grey)** (dot spacing): turns a printed screentone back into grey. Solid black areas and lines with straight stretches longer than the dots stay sharp, along with the dots they run through; small marks and tight curls are averaged with the rest.
- **Remove JPEG noise** (tolerance): evens out the blocks and speckle of a badly compressed picture you imported.

## Adjustment layers {#adjustments}

Add one with **New adjustment layer**. It changes everything below it; clip it to change only the layer below, or give it a mask to change only a part. **Adjust...** reopens its settings. **Apply adjustment down** writes the change into the raster layer below, or into the layers you picked.

![The kinds of adjustment layer](img/fx-adjust.png)

- **Levels** (black, white, gamma): sets what counts as black and white. Use it to clean a grey scan or add punch.
- **Hue/Sat** (hue, saturation, value): shifts every colour, to try another colour scheme.
- **Curves** (RGB, red, green, blue): fine control of tones with a curve you drag.
- **Bright/Contr.**: brighter or darker, flatter or stronger.
- **Balance** (cyan-red, magenta-green, yellow-blue): leans the colours one way, for warm evening or cold night.
- **Binarize** (threshold): pure black and white, to check line art before print.
- **Posterize** (levels): a few steps per channel.
- **Gradient map**: replaces dark to light with the colours of a gradient. Use it to colour a grey painting at once. Move the stops, use **Main colour to the stop** or **Remove stop**, or start from Rainbow, Sky, Sunset, Black to white or Metal. **Perceptual mixing** blends the stops as the eye sees them.
- **Invert**: the negative.

## Converting layers {#convert}

![Brightness to opacity, drawing colour, line extraction and colour match](img/fx-convert.png)

- **Brightness to opacity**: white becomes transparent and the ink takes the main colour. See [Scanned line art](#scanned-lines).
- **Change to drawing colour** (To drawing colour in the layer menu): repaints what is on the layer with the main colour. On a vector layer, fills, texts, balloons and gradients keep their colours. Use it to turn black line art into brown.
- **Extract line...** (thickness, detail, solid black, middle greys as a tone layer): makes line art from a picture on a new layer and hides the original. Use it to get a background from a photo.
- **Color match...** (25, 50, 75 or 100 percent): moves a raster layer's colours towards those of a picture file you choose, so a background fits the mood of a reference.
- **Vectorize**: traces the lines of a raster layer into a new vector layer, to edit inked scans as lines.
- **Rasterize**: turns a vector layer into pixels, to paint on it or filter it.

## Shading from flat colours {#filter-shade}

**Shading assist...** puts shadows and highlights on a layer of its own from a sun you drag. Use it for a first pass of lighting. See [Shading assist](#shading).

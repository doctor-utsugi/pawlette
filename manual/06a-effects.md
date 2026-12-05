<!-- icon: blend -->
# Blend modes and layer effects

These settings change how a layer is shown and leave your drawing as it is, so you can switch any of them off again. Find them in the layer menu (hold or right-click a layer) and in the layer buttons.

## Opacity {#opacity}

**Opacity** makes the whole layer more or less see-through. Use it to fade a rough sketch before inking over it, or to soften a shadow that came out too strong.

## Blend modes {#blend-modes}

The **Blend** setting decides how the colours of a layer combine with the layers below. In the pictures, the same grey ramp, pink disc and rainbow bar lie over the same landscape.

![The two layers, then the first blend modes](img/fx-blend-1.png)

![The other blend modes](img/fx-blend-2.png)

## Darkening modes {#blend-darken}

White on the top layer changes nothing.

- **Normal**: the top layer covers what is below. Use it for lines and flat colours.
- **Multiply**: multiplies the two colours, so the result is darker. Use it for shadows over flat colours, or to put a scanned pencil drawing over paint.
- **Darken**: keeps the darker value of each channel. Use it to add dark detail without touching areas that are already darker.
- **Darker Color**: keeps whichever of the two colours is darker as a whole, without mixing channels.
- **Color Burn**: darkens and raises contrast. Use it for deep, saturated shadows.
- **Linear Burn**: adds the darkness of both. Stronger than Multiply, for heavy night shading.
- **Subtract**: takes the top colour away from the one below. White gives black.

## Lightening modes {#blend-lighten}

Black on the top layer changes nothing.

- **Screen**: lightens softly. Use it for haze, mist or light through a window.
- **Lighten**: keeps the lighter value of each channel.
- **Lighter Color**: keeps whichever colour is lighter as a whole.
- **Add**: adds the two colours. Use it for lamps, sparks and glints.
- **Add Glow**: like Add, but half-transparent paint glows brighter.
- **Color Dodge**: brightens and raises contrast. Use it for strong highlights on metal or water.
- **Glow Dodge**: like Color Dodge, with softer edges where the paint is half transparent.

## Contrast modes {#blend-contrast}

These modes darken some places and lighten others. In most of them middle grey has little or no effect.

- **Overlay**: darkens the dark parts below and lightens the light parts. Use it to add colour variation or texture and keep the shading.
- **Soft Light**: a gentle Overlay, for tinting skin, skies or paper.
- **Hard Light**: as Overlay, but the top layer decides what darkens and what lightens. Use it for painted light and shadow on one layer.
- **Vivid Light**: burns or dodges by the top colour, very strongly.
- **Linear Light**: adds or takes away brightness, strongly.
- **Pin Light**: replaces only the colours that are much darker or lighter than the top one.
- **Hard Mix**: pushes every channel to full or nothing, leaving a few flat colours.

## Comparing and colour modes {#blend-colour}

- **Difference**: shows how far apart the two colours are. Use it to line up two versions of a drawing: where they match it is black.
- **Exclusion**: a softer Difference.
- **Divide**: divides the colour below by the top one. Dividing by the paper colour of a scan removes its tint.
- **Hue**: takes the hue of the top layer and keeps the saturation and lightness below. Use it to change the colour of a jacket already painted.
- **Saturation**: takes only the saturation of the top layer. Paint grey to drain colour from a background.
- **Color**: takes hue and saturation, keeping the lightness below. Use it to colour a grey painting.
- **Luminosity**: takes only the lightness of the top layer, keeping the colours below.

A **folder** also has **Through**, its normal setting: the layers inside blend with everything below as if there were no folder. With any other mode the folder's layers are combined first, and the result is blended.

## Layer colour and expression colour {#layer-colour}

![One layer shown with different effects](img/fx-layer-effects.png)

- **Layer colour**: shows the dark parts of the layer in blue and leaves white as it is. The colour cannot be chosen. Use it on a sketch you are going to ink over, to tell it from the ink.
- **Expression colour**: Colour, Grey or Monochrome. Grey shows the layer without colour, to check your values. Monochrome shows pure black and white, as line art for print.
- **To drawing colour** repaints the layer for good with the main colour.

## Borders and watery edges {#layer-border}

- **Border effect**: Off, 3, 6 or 10 px of outline in the sub colour around everything on the layer. Use it for a white edge around a sticker, or to lift lettering off a busy background.
- **Watercolour edge**: Off, 4, 8 or 16 px of darker rim where the paint ends, like dried watercolour. Use it on flat washes of colour.
- **Watercolour settings...** sets the width of that rim, its opacity, its darkness and its blur.

## Screentone {#layer-tone}

**Tone** turns the layer's greys into a printed pattern: darker greys give bigger dots. You keep painting in grey.

![A grey ramp as tone, coarse, finer and at another angle](img/fx-tone-ramp.png)

- **Tone**: Off, or from 30 to 150 lines, measured at 300 dpi. Fewer lines give big dots for effects; more lines give a fine, even grey.
- **Tone pattern**: dots, lines, cross, noise, square, diamond, ellipse, star, heart, flower, plus or sugar plum. Dots suit skin and shading, lines suit speed and gloom, the shapes suit decoration.
- **Tone angle**: 45, 0, 15, 30, 60, 75 or 90 degrees. Change it when two tones overlap and make a moire.
- **Tone position...** shifts the pattern, so a dot does not sit across an eye or a thin shape.
- **Opacity sets dot size**: the layer's opacity changes the size of the dots instead of fading them, which prints cleanly.
- **Every tone to grey** switches every screentone off and shows plain grey, for export at small sizes.

![The twelve tone patterns](img/fx-tone-patterns.png)

## Clipping and masks {#layer-clip}

![Clipping a layer, and hiding part of one with a mask](img/fx-layer-clip.png)

- **Clip** shows the layer only where the layer below has paint. Use it to shade inside flat colours without going over the edge.
- **Add mask** hides parts of a layer without erasing them. Ink on the mask hides, the eraser shows again. See [Masks](#masks).

<!-- icon: layers -->
# Layers

## Kinds of layer {#layer-kinds}

- **Vector**: lines you can edit after drawing them.
- **Raster**: pixels, for painting, filters and effects.
- **Panel**: comic panels.
- **Adjustment**: changes the colours of the layers below.
- **Fill** and **Gradient**: a flat colour or a blend.
- **3D pose**: figures and objects to draw from. See [3D figures](#pose-layer).
- **Folder**: keeps layers together.

Draw line art on vector layers and paint on raster layers. A fill layer covers the page with the main colour, for a flat background; a gradient layer opens the gradient editor, for a sky.

**Rasterize** turns a layer into pixels, and **Vectorize** turns the lines of a raster layer into vector lines. See [Converting layers](#convert).

## Working with layers {#layer-list}

Tap a layer to draw on it. Hold it for half a second to lift it, then drag it to a new place. A line shows where it will land. Let go without moving to open its menu, or right-click it on a computer.

![The layer list](img/layers.png)

The menu holds the settings below. You can set each layer's opacity and [blend mode](#blend-modes), and hide it.

The buttons by the list add a vector or raster layer, and **More** adds a panel, adjustment, 3D pose, fill or gradient layer or a folder.

- **Rename**: name layers such as ink, flats or sky so you find them later.
- **Duplicate**: a copy, to try a change and keep the original.
- **Merge down**: joins the layer with the one below, or merges the picked layers, when you no longer need them apart.
- **Clear**: empties the layer, to redo it from scratch.
- **Layer up** and **Layer down**: change what covers what.
- **Delete layer**: removes it. Undo brings it back.
- **New folder** and **Out of folder**: group the layers of one character or background, and take one out again.
- **Clip to panel**: shows a folder only inside a comic panel, so art does not spill into the margins.
- **Find layers**: search by name, kind or blend mode in a long list.
- **Pick several layers** (or Ctrl or Shift and a tap): move, merge, delete or group them together.
- **Keyframes**: animate the layer's position and opacity. See [Keys and camera](#camera).

## Clip, lock, reference and draft {#layer-flags}

- **Clip** shows the layer only over the one below. Use it for shading that must stay inside a flat colour.
- **Lock** protects it from drawing and erasing, so you do not paint on the line art by mistake.
- **Lock transparency** (raster layers) lets you paint only where there is paint already, to recolour lines or add a gradient inside a shape.
- **Reference layer** marks a layer for tools to read, so the fill follows your line art while you paint on another layer.
- **Draft layer** marks a rough sketch: it is shown, but left out of exports and of what the fill reads, and you can hide all drafts in one go.

## Scanned line art {#scanned-lines}

To keep only the lines of a scanned or photographed drawing, select its layer and choose **Image > Brightness to opacity** (on a tablet, Menu > EDIT). White becomes transparent, black becomes solid and greys stay half see-through, with no selection or wand needed. The lines take the colour you are using, so pick black first for plain ink.

If the paper is not quite white a faint veil is left: undo, add a [Levels adjustment](#adjustments) above, raise the paper to white, use **Apply adjustment down** and run it again.

## Masks {#masks}

**Add mask** hides parts of a layer without erasing them. Ink on the mask hides and the eraser shows again. Use it to try trimming a background behind a figure and still be able to change your mind.

- **Mask / layer**: switches between drawing on the mask and on the layer.
- **Show mask area**: tints what is hidden, so you can check the edges.
- **Mask on/off**: compares with and without the mask.
- **Link mask**: linked, the mask moves with the layer; unlink it to slide the picture inside a fixed window.
- **Apply mask** (raster layers): erases what was hidden for good.
- **Delete mask**: removes the mask and shows everything again.

## Effects and filters {#filters}

Layers can have a [layer colour, an expression colour](#layer-colour), a [border or watercolour edge](#layer-border) and a [screentone](#layer-tone). These can be switched off again.

**Filter...** works on raster layers and changes their pixels. See [every filter](#filter-use), with pictures.

## Layer comps {#comps}

**Layer comps** keep which layers are visible, with their opacity and blend, under a name you can return to. Use them to switch between day and night versions or two expressions, and to export each one.

## Shading assist {#shading}

**Shading assist** adds shadows to a raster layer of flat colours. Drag the sun to set where the light comes from and the ring for how far it reaches. The result goes on a layer of its own, which you can open again to move the light.

**Width** sets how far the shadow comes in, **softness** how gradual its edge is, **highlight** adds light on the sunny side, **tinted** colours the shadow instead of only darkening, and **new separate layer** keeps an earlier shading as it is.

# Pawlette UX guide

How a control decides where it lives and how it opens. Check new UI against this before writing
it, and fix the old UI that breaks it when you touch it.

## Where a control goes

Place it by what the person is doing with it.

| They are... | It goes | Example |
|---|---|---|
| Changing a value of what they are working on | Inline, in its block of the side panel (slider, choices, switch). It applies as they drag. | Lens, lens shift, fog, hair fit, shader |
| Running an action that needs settings first | A page that slides over the same side panel, with Back on its head and Done / Cancel at the foot | Equally spaced copies |
| Browsing a collection to pick one item | A gallery window | Poses, hairstyles, figures, objects, brushes, plugins |
| Answering a question before going on | A centred dialog: title, body text, the main action highlighted | Delete a drawing, unsaved changes |
| Picking a file | The system file picker | Import a model, panorama |

What follows from the table:

- A value is never behind a window. If it has a block in the side panel, it is edited there.
- A page over the side panel replaces the panel's content; it does not float beside it or leave
  part of the panel showing. Back returns to the panel as it was.
- Sheets beside the page (`UiTheme.place(..., "sheet")`) are for tools that have no side panel.
  Opened while a side panel is showing, they go in it as a page (`AuxPanel.open_page`).

## The 3D panel

What is picked decides what the panel shows. The Scene list at its top holds everything in the
layer: the figures, the objects, the sun and the camera. Picking one there or on the canvas shows
its settings under the list:

| Picked | Shows |
|---|---|
| A figure | Two tabs. Look: the figure card, the worn parts (hair, ears, tail) and body shape. Pose: choose pose, mirror, reset, from photo, joint switches, hands and fingers |
| An object | Bigger, smaller, turn, copies, hide, delete |
| Sun | Light direction and strength, shading, fog, shadows, mannequin, panorama, guide lines |
| Camera | View, lens, distance, roll, lens shift, saved views |

Every worn part is a slot that works the same way: its row opens its fit sliders, Change... and
Remove; with nothing worn the row opens the library on its tab. Choosing a new piece resets that
slot's fit and nothing else.

The bar over the canvas holds the modes: Pose (joints and objects), Light (only here does the sun
show in the scene, to be dragged), Paint and Camera (every drag turns the view).

Library windows show only what their opener changes: Poses (poses, hands, animations, saved) and
Look (figures, hair, ears, tails), Objects. Picking an item applies it and closes the window.

## Buttons and labels

- A label ends in "..." only when the button opens a window, a page or a file picker.
- Options are listed, never cycled through by repeated taps: segmented choices in a panel, a
  dropdown on desktop, a modal list on Android.
- Sentence case, words instead of abbreviations, and the thing's name as people know it (CSP's
  names where we copy a CSP feature).
- Switches for on/off states; buttons that light up only when they also run an action.

## Changes

- Everything that changes the drawing can be undone, one step per gesture: a whole slider drag
  is one step, not one per value.
- Cancel puts back exactly what was there when the page or window opened.
- Live preview while dragging; nothing waits for an Apply button.

## Known places that still break the guide

- 3D: "Each finger" opens a floating box over the canvas instead of a page of the panel.
- 3D: the menu entries "3D: fog" and "3D: lens shift..." still open their own pickers; the panel
  has them inline.
- The rest of the app has not been checked against this guide yet.

# Animation: what Pawlette lacks against CSP

Checked against docs/csp-animation-features.md (CSP 1.5.4 to 5.1.5).

Already there: a frame strip with thumbnails (add, duplicate, delete, hold a frame longer), animated layers with a
cel per frame (hold a cel, show an earlier cel, cels on ones to fours, split clip, animation
folders, cel names), frame labels, playback range, loop, fps, onion skin (1 to 3 frames, colour
pairs, opacity), a light table (one cel behind every frame), layer keyframes (move, size, turn,
opacity, an easing curve per key), the 2D camera (keys, turn, glide curve, path, field guides),
a timesheet panel, sound (waveform, scrubbing), image sequence and movie import (rotoscoping),
and export to GIF, APNG, animated WebP, AVI, MP4, PNG frames, XDTS and sprite sheets.

## Timeline
- [x] Tracks: a row per animated layer under the frame strip, its cels shown where they change
- [x] Insert or delete several frames at once (here, or on one layer only)
- [x] Go to a frame by number, to a label, to the previous or next keyframe
- [x] Change the frame rate keeping the timing (frames rescaled)
- [x] Ranged labels (a span) and in-between marks (○ ●) on a layer's track
- [x] Scrub by dragging across the canvas (CSP's Edit timeline tool)

## Cels
- [x] Assign several cels at once: from, to, frames per cel, repeats, gaps, skipping
- [x] Rename cels in timeline order (cels are not layers here, so layer order does not apply)
- [x] Flip through cels (CSP's check cel motion): hold and slide, or number and arrow keys
- [x] Show the edited cel only

## Onion skin and light table
- [x] Onion skin: before and after counted apart, opacity falling off per cel, colour, half colour or monochrome
- [x] Light table per cel (references that follow the cel being drawn) beside the general one
- [x] Any layer, or a picture file, registered on a light table
- [x] A light table reference moved, sized, turned or flipped without changing it

## Keyframes
- [x] Hold interpolation (the value jumps at the next key): it was there already, in the glide button's cycle
- [x] Copy, paste and delete all keys of a layer
- [x] Keyframes on a layer's mask

## Playback
- [x] Play every frame (no drops) or in real time; frames rendered before playing (that and the fps readout were there)
- [x] The playback fps shown while playing

## Sound and video
- [x] Sound volume keyed over time; more than one sound track
- [x] A movie's sound brought in with its frames; a new drawing made to a movie's size and rate

## Export
- [x] Image sequence: PNG, JPEG or WebP, named after the drawing and numbered from 1, the playback range only
- [x] Each track's cels exported as pictures, a folder each (inside the XDTS export, which had it)
- [x] Sound exported (WAV, the tracks as mixed)
- [x] Exposure sheet as CSV (cels and track labels)
- [x] GIF: how many times it plays (Settings) and a transparent one
- [ ] OpenToonz scene (.tnz): not made; the XDTS export with its cels opens in OpenToonz

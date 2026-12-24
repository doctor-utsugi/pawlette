class_name RegionRepaint
extends Node2D

## Repaints a few rectangles of the ink layer from the vectors, for edits that
## touch a small part of a big canvas: every stroke that touches a rect is drawn
## again in stacking order onto a stage of its own, out of sight, and the rect
## is put back on the layer in one frame, cleared and copied whole.
##
## On the stage it may take frames (a pigment stroke is laid one a frame, each reading
## the ones before; a bake may not be ready): drawn straight into the layer, the
## rect showed half done meanwhile, flat or with later strokes under earlier ones.
## The layer shows as it was until the stage is through.

## The most rects one repaint is split into (Layer._parts_of).
const PARTS := 8

const COPY_SHADER := "shader_type canvas_item;\nrender_mode blend_premul_alpha;\nvoid fragment() {\n\tCOLOR = texture(TEXTURE, UV);\n}\n"

var _slots: Array[_Slot] = []
var armed: Array[Rect2] = []  # the page rects of the last repaint, to be done again whole if it cannot finish
var bake_of: Callable  # set before it enters the tree: where translucent strokes' bakes come from (RunPainter.bake_of)
var bake_used: Callable
var _since := -1  # the frame the repaint drawing now began (PENREGION)
var _front: Node2D  # the clears and copies, first in the viewport: a stroke the main painter lays in the
# frame a rect goes back is drawn over it, not cut away by it (it was also drawn on the stage)


class _Slot:
	var eraser: _Rect
	var copy: _Rect
	var stage: SubViewport
	var painter: RunPainter
	var on := Rect2()  # where it goes back, in its viewport's px
	var state := "idle"  # "drawing" on the stage, "copying" this frame, "idle"


func _ready() -> void:
	_front = Node2D.new()
	get_parent().add_child.call_deferred(_front)
	get_parent().move_child.call_deferred(_front, 0)
	var copy_material := ShaderMaterial.new()
	copy_material.shader = Shader.new()
	copy_material.shader.code = COPY_SHADER
	# All made now: a node made while a repaint is being queued does not draw that frame.
	for k in PARTS:
		var slot := _Slot.new()
		# Cleared by multiplying with transparent black: a blend_disabled transparent shader
		# came out black under the Compatibility renderer.
		slot.eraser = _Rect.new()
		slot.eraser.color = Color(0, 0, 0, 0)
		var multiply := CanvasItemMaterial.new()
		multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		slot.eraser.material = multiply
		_front.add_child(slot.eraser)
		# The stage as it is, premultiplied as a viewport renders it, over the cleared rect: the
		# very pixels the layer would have had.
		slot.copy = _Rect.new()
		slot.copy.material = copy_material
		_front.add_child(slot.copy)
		slot.stage = SubViewport.new()
		slot.stage.transparent_bg = true
		slot.stage.disable_3d = true
		slot.stage.size = Vector2i.ONE
		slot.stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(slot.stage)
		slot.painter = RunPainter.new()
		slot.painter.budget = 1 << 30  # as much as it can each frame: the stage is out of sight either way
		slot.painter.bake_of = bake_of
		slot.painter.bake_used = bake_used
		slot.stage.add_child(slot.painter)
		_slots.append(slot)


func _process(_delta: float) -> void:
	# After the RunPainters' own (process_priority -100): a stage whose painter has nothing left
	# has drawn its last in the frame before, so its texture is whole. The parts of one repaint
	# go back together, once all are through: one at a time, seconds apart when one waited on
	# bakes, the layer showed old and new squares side by side.
	var waiting := 0
	var through := 0
	for slot in _slots:
		if slot.state == "drawing":
			if slot.painter.is_busy():
				waiting += 1
			else:
				through += 1
	if through > 0 and waiting == 0 and _since >= 0:
		print("PENREGION back parts=%d frames=%d" % [through, Engine.get_process_frames() - _since])
		_since = -1
	for slot in _slots:
		if slot.state == "copying" and not slot.copy.armed():
			slot.state = "idle"
			slot.stage.render_target_update_mode = SubViewport.UPDATE_DISABLED
			slot.stage.size = Vector2i.ONE  # its memory goes
		elif slot.state == "drawing" and waiting == 0:
			slot.state = "copying"
			slot.eraser.arm(slot.on)
			slot.copy.arm(slot.on, slot.stage.get_texture())


## Still drawing a repaint, or putting one back this frame.
func is_busy() -> bool:
	return _slots.any(func(s: _Slot) -> bool: return s.state != "idle")


## See InkPainter.missing_bake.
func missing_bakes() -> Array[Stroke]:
	var out: Array[Stroke] = []
	for s in _slots:
		if s.state == "drawing":
			out.append_array(s.painter.missing_bakes())
	return out


## A repaint not put back yet (see InkPainter.backlog): another over it would start from a layer
## that does not have it.
func backlog() -> bool:
	return is_busy()


## Drops what is left of a repaint, for when the whole layer is painted again: the layer keeps
## what it shows, none of the stage goes back.
func cancel() -> void:
	_since = -1
	for s in _slots:
		s.painter.clear()
		if s.state == "drawing":
			s.state = "idle"
			s.stage.render_target_update_mode = SubViewport.UPDATE_DISABLED


## A stroke the main painter lays while a repaint is on its stage goes on the stage too, after
## what is there: put back without it, the rect cut it away (a straight-edged piece missing).
func follow(stroke: Stroke, from: int, to: int, samples := false) -> void:
	for s in _slots:
		if s.state == "drawing":
			s.painter.paint(stroke, from, to, samples)


## Puts `texture` (premultiplied, as a viewport renders it) back over `on` this frame, the rect
## cleared first: an undo laid back from the picture taken before the stroke (Layer._snaps).
func put_back(on: Rect2, texture: Texture2D) -> bool:
	for slot in _slots:
		if slot.state == "idle":
			slot.state = "copying"
			slot.on = on
			slot.eraser.arm(on)
			slot.copy.arm(on, texture)
			return true
	return false


## `rects` (at most PARTS) in page px. More than one only for strokes that all go out in the same
## frame: where two overlap by a pixel the later one clears and draws it again, in order.
func repaint(rects: Array[Rect2], strokes: Array[Stroke], live: Stroke = null, live_to := -1) -> void:
	armed.clear()
	for k in mini(rects.size(), PARTS):
		# Whole pixels outwards: else the clear covers a fractional column the copy misses,
		# leaving a one-pixel seam.
		var lo := rects[k].position.floor()
		var rect := Rect2(lo, rects[k].end.ceil() - lo)
		armed.append(rect)
		_arm(k, rect, Transform2D(0.0, -rect.position), rect, strokes, live, live_to)  # strokes stay in page coordinates


## The same in a viewport that shows the page through `xform` (a layer's sharp image): `rects` are
## in the viewport's own pixels, whole ones, so each clear and its copy cover the very same
## pixels (worked out on the page and carried through the zoom they missed by a fraction, and
## every repaint left its rect's outline cut into the lines).
func repaint_view(rects: Array[Rect2], xform: Transform2D, strokes: Array[Stroke], live: Stroke = null, live_to := -1) -> void:
	for k in mini(rects.size(), PARTS):
		var on := rects[k]
		_arm(k, on, Transform2D(xform.x, xform.y, xform.origin - on.position), xform.affine_inverse() * on, strokes, live, live_to)


## Slot k draws what reaches `page` through `place` on a stage the size of `on` (its viewport's
## px), put back there once it is through. `live`, the stroke being drawn, so far (to `live_to`):
## it is not among the strokes yet and follow brings only what comes after, so left out the
## rect went back with that piece of it missing (a square hole, until its own repaint).
func _arm(k: int, on: Rect2, place: Transform2D, page: Rect2, strokes: Array[Stroke], live: Stroke = null, live_to := -1) -> void:
	var slot := _slots[k]
	if _since < 0:
		_since = Engine.get_process_frames()
	slot.painter.clear()
	slot.on = on
	slot.state = "drawing"
	slot.stage.size = Vector2i(on.size.ceil()).max(Vector2i.ONE)
	slot.stage.render_target_clear_mode = SubViewport.CLEAR_MODE_ONCE  # the stage starts empty
	slot.stage.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	slot.painter.transform = place
	_paint_in(slot.painter, page, strokes)
	if live and live not in strokes and live_to > 0 and live.bounds.grow(live.ink_margin()).intersects(page):
		slot.painter.paint(live, 0, mini(live_to, live.points.size() - 1))


func _paint_in(painter: RunPainter, rect: Rect2, strokes: Array[Stroke]) -> void:
	painter.clip = rect  # only segments reaching the rect are worked out
	# Only the chunks inside the rect are stamped: a long stroke crossing a
	# small region costs a few segments, not its whole length.
	for s in strokes:
		if not s.bounds.grow(s.ink_margin()).intersects(rect):
			continue
		var boxes := s.chunks()
		if boxes.is_empty() or s.translucent() or s.drawn_whole():  # once, whole: from its bake, or drawn as a piece
			painter.paint(s, 0, s.points.size() - 1)
			continue
		for c in boxes.size():
			if boxes[c].grow(s.ink_margin()).intersects(rect):
				# Chunk c is segments c*CHUNK .. its end; painting sample i
				# stamps the segment that ends at i.
				var from := 0 if c == 0 else c * Stroke.CHUNK + 1
				painter.paint(s, from, mini((c + 1) * Stroke.CHUNK, s.points.size() - 1))


## Draws one rect on the frame it was armed, nothing afterwards: a colour, or a texture over it.
class _Rect:
	extends Node2D

	var color := Color.WHITE
	var _rect := Rect2()
	var _texture: Texture2D
	var _frame := -1

	## Drawn in the next frame rendered, then taken away. (Once by the process frame, an arm made
	## after a frame was drawn, as a layer opening does, went before any frame drew it.)
	func arm(r: Rect2, texture: Texture2D = null) -> void:
		_rect = r
		_texture = texture
		_frame = Engine.get_process_frames()
		queue_redraw()
		if not RenderingServer.frame_post_draw.is_connected(_drawn):
			RenderingServer.frame_post_draw.connect(_drawn, CONNECT_ONE_SHOT)

	func armed() -> bool:
		return _frame >= 0

	func _drawn() -> void:
		_frame = -1
		_texture = null
		queue_redraw()

	func _draw() -> void:
		if _frame < 0:
			return
		if _texture:
			draw_texture_rect(_texture, _rect, false)
		else:
			draw_rect(_rect, color)

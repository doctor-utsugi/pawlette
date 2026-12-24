class_name RegionRepaint
extends Node2D

## Repaints a few rectangles of the ink layer from the vectors, for edits that
## touch a small part of a big canvas: the rect is cleared to transparent, then
## every stroke that touches it is drawn again in stacking order, clipped to
## the rect so nothing outside it is drawn twice or out of order.
##
## Lives in the ink SubViewport after the main painter. It acts for one frame
## and then draws nothing, like InkPainter, since the layer is never cleared.

## The most rects one repaint is split into (Layer._parts_of).
const PARTS := 8

var _slots: Array = []  # [eraser, clip, painter] each, drawn in order
var armed: Array[Rect2] = []  # the page rects of the last repaint, to be done again whole if it cannot finish
var bake_of: Callable  # set before it enters the tree: where translucent strokes' bakes come from (RunPainter.bake_of)
var bake_used: Callable


func _ready() -> void:
	# All made now: a node made while a repaint is being queued does not draw that frame, and its
	# rect would show cleared.
	for k in PARTS:
		# Cleared by multiplying with transparent black: a blend_disabled transparent shader
		# came out black under the Compatibility renderer.
		var eraser := _Rect.new()
		eraser.color = Color(0, 0, 0, 0)
		var multiply := CanvasItemMaterial.new()
		multiply.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		eraser.material = multiply
		add_child(eraser)

		# A scissor, not clip_children: its mask turned uninked pixels of transparent layers
		# opaque black under the Compatibility renderer.
		var clip := Control.new()
		clip.clip_contents = true
		clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(clip)
		var painter := RunPainter.new()
		painter.budget = 1 << 30  # a region is drawn whole, in its one frame
		painter.bake_of = bake_of
		painter.bake_used = bake_used
		clip.add_child(painter)
		_slots.append([eraser, clip, painter])


## Still drawing a repaint (its painter may yet need a stroke's bake).
func is_busy() -> bool:
	return _slots.any(func(s: Array) -> bool: return s[2].is_busy())


## See InkPainter.missing_bake.
func missing_bakes() -> Array[Stroke]:
	var out: Array[Stroke] = []
	for s in _slots:
		out.append_array(s[2].missing_bakes())
	return out


## See InkPainter.backlog.
func backlog() -> bool:
	return _slots.any(func(s: Array) -> bool: return s[2].backlog())


## Drops what is left of a repaint, for when the whole layer is painted again.
func cancel() -> void:
	for s in _slots:
		s[2].clear()


## `rects` (at most PARTS) in page px. More than one only for strokes that all go out in the same
## frame: where two overlap by a pixel the later one clears and draws it again, in order.
func repaint(rects: Array[Rect2], strokes: Array[Stroke]) -> void:
	armed.clear()
	for k in mini(rects.size(), PARTS):
		# Whole pixels outwards: else the clear covers a fractional column the scissor drops,
		# leaving a one-pixel seam.
		var lo := rects[k].position.floor()
		var rect := Rect2(lo, rects[k].end.ceil() - lo)
		armed.append(rect)
		_arm(k, rect, Transform2D(0.0, -rect.position), rect, strokes)  # strokes stay in page coordinates


## The same in a viewport that shows the page through `xform` (a layer's sharp image): `rects` are
## in the viewport's own pixels, whole ones, so each clear and its scissor cover the very same
## pixels (worked out on the page and carried through the zoom they missed by a fraction, and
## every repaint left its rect's outline cut into the lines).
func repaint_view(rects: Array[Rect2], xform: Transform2D, strokes: Array[Stroke]) -> void:
	for k in mini(rects.size(), PARTS):
		var on := rects[k]
		_arm(k, on, Transform2D(xform.x, xform.y, xform.origin - on.position), xform.affine_inverse() * on, strokes)


## Slot k clears and clips `on` (its viewport's px) and draws what reaches `page` through `place`.
func _arm(k: int, on: Rect2, place: Transform2D, page: Rect2, strokes: Array[Stroke]) -> void:
	_slots[k][0].arm(on)
	_slots[k][1].position = on.position
	_slots[k][1].size = on.size
	_slots[k][2].transform = place
	_paint_in(_slots[k][2], page, strokes)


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


## Draws one rect on the frame it was armed, nothing afterwards.
class _Rect:
	extends Node2D

	var color := Color.WHITE
	var _rect := Rect2()
	var _frame := -1

	func arm(r: Rect2) -> void:
		_rect = r
		_frame = Engine.get_process_frames()
		queue_redraw()

	func _process(_delta: float) -> void:
		if _frame >= 0 and Engine.get_process_frames() > _frame:
			_frame = -1
			queue_redraw()

	func _draw() -> void:
		if _frame >= 0:
			draw_rect(_rect, color)

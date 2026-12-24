class_name CanvasView
extends Node2D

## The page on screen. Strokes live in page coordinates; this node's transform
## maps them to the screen, and to_page() maps the pen back. Pan, zoom and
## rotation all keep the page point under the fingers (or the cursor) where it
## is, which is what makes a gesture feel attached to the page.

signal changed

static var MIN_ZOOM := 0.05  # CSP 4.0's display scale limits for gestures and tools (Settings)
static var MAX_ZOOM := 16.0
const SNAP := deg_to_rad(4.0)  # a rotation this close to upright snaps to it
## Two fingers turn the page only when they are this far apart (screen
## px, set by main from dp): a fist or a resting hand touches with points
## close together, and the angle between close points jitters. From there
## to TURN_FULL the turn fades in, so crossing it is not a jump.
var turn_spread := 110.0
var turn_full := 150.0
var _before_gesture := []  # [transform, zoom, angle, fitted] as the gesture began

var page_size := Vector2(2480, 3508)  # A4 at 300 dpi
const PAPER := Color(0.96, 0.95, 0.92)
var paper := PAPER
## CSP's paper layer shown or hidden: hidden, the page shows a checkerboard
## (what is drawn, on nothing) and a PNG export comes out transparent.
var paper_shown := true:
	set(v):
		paper_shown = v
		if _checker:
			_checker.visible = not v
		queue_redraw()
## The paper is in the picture of the layers under the current one (main's stack cache): not drawn twice.
var paper_cached := false:
	set(v):
		if v != paper_cached:
			paper_cached = v
			queue_redraw()
var _checker: Node2D
var zoom := 1.0
var angle := 0.0
var fitted := false  # still as fit() left it: nobody has moved the page since
var lock_turn := false  # two fingers pan and zoom only: the page keeps its turn
## CSP's spread view: the facing page's picture beside this one (read
## only), on the side it faces (-1 left, 1 right); null when alone.
var facing: Texture2D = null
var facing_side := 1
var mirrored := false  # the view flipped left to right, as artists do to check a drawing
var _pan_rest := Vector2.ZERO  # what snapping took off the panned offset


func to_page(screen: Vector2) -> Vector2:
	return transform.affine_inverse() * screen


## The whole page on screen, upright, with a margin.
func fit(screen: Vector2) -> void:
	zoom = minf(screen.x / page_size.x, screen.y / page_size.y) * 0.92
	angle = 0.0
	_place(page_size * 0.5, screen * 0.5)
	fitted = true


## The whole page in a part of the screen (what the docks leave), upright.
func fit_rect(r: Rect2) -> void:
	var across := page_size.x * (2.0 if facing else 1.0)  # with a facing page, the spread fits
	zoom = minf(r.size.x / across, r.size.y / page_size.y) * 0.94
	angle = 0.0
	var centre := page_size * 0.5 + (Vector2(page_size.x * 0.5 * facing_side, 0.0) if facing else Vector2.ZERO)
	_place(centre, r.get_center())
	fitted = true


## Page rect `r` filling most of screen rect `screen`, the view's turn kept (CSP 4.0's focus on
## the editing target).
func focus_on(r: Rect2, screen: Rect2) -> void:
	var side := r.size.max(Vector2.ONE * 8.0)
	zoom = clampf(minf(screen.size.x / side.x, screen.size.y / side.y) * 0.8, MIN_ZOOM, MAX_ZOOM)
	_place(r.get_center(), screen.get_center())
	fitted = false


## One page pixel per screen pixel, the page's corner at `origin` (the
## corner of the work area the docks leave).
func actual(origin := Vector2.ZERO) -> void:
	zoom = 1.0
	angle = 0.0
	_place(Vector2.ZERO, origin)


func zoom_at(screen: Vector2, factor: float) -> void:
	var anchor := to_page(screen)
	zoom = clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	_place(anchor, screen)


## Flips the view left to right about a screen point; the page itself, and
## every stroke on it, stay as they are.
func flip(screen: Vector2) -> void:
	var anchor := to_page(screen)
	mirrored = not mirrored
	_place(anchor, screen)


## Turns the page to `to` radians about a screen point.
func turn_to(to: float, screen: Vector2) -> void:
	var anchor := to_page(screen)
	angle = to
	_place(anchor, screen)


func pan(by: Vector2) -> void:
	fitted = false
	position += by + _pan_rest
	var at := position
	_snap()
	_pan_rest = at - position  # a finger's fractions of a px add up instead of being rounded away
	changed.emit()


## At 100%, 200%... upright, the page's pixels on whole screen pixels, as CSP shows them: a fraction
## over blurred every layer four pixels together, and halved a pencil's grain.
func _snap() -> void:
	if angle == 0.0 and zoom >= 1.0 and absf(zoom - roundf(zoom)) < 0.0001:
		position = position.round()


## Two fingers moved from (old_a, old_b) to (new_a, new_b): the page follows
## their midpoint, scales with their spread and turns with their angle.
func pinch(old_a: Vector2, old_b: Vector2, new_a: Vector2, new_b: Vector2) -> void:
	var anchor := to_page((old_a + old_b) * 0.5)
	var spread := new_a.distance_to(new_b) / maxf(old_a.distance_to(old_b), 1.0)
	zoom = clampf(zoom * spread, MIN_ZOOM, MAX_ZOOM)
	var turn := wrapf((new_b - new_a).angle() - (old_b - old_a).angle(), -PI, PI)
	# The page turns with the fingers from the first movement, as far as
	# they are apart enough to mean it (no threshold to cross, no catch).
	var apart := minf(old_a.distance_to(old_b), new_a.distance_to(new_b))
	var by := 0.0 if lock_turn else turn * smoothstep(turn_spread, turn_full, apart)
	if by != 0.0:
		angle = wrapf(angle + by, -PI, PI)  # mirrored too: the flip is applied before the turn, so the screen turns as the fingers do
	_place(anchor, (new_a + new_b) * 0.5)


## A new two-finger gesture: the view as it starts, to go back to if a
## touch in it turns out to be a palm.
func begin_gesture() -> void:
	_before_gesture = [transform, zoom, angle, fitted]


## The gesture was a palm after all: the view as it was before it.
func cancel_gesture() -> void:
	if _before_gesture.is_empty():
		return
	transform = _before_gesture[0]
	zoom = _before_gesture[1]
	angle = _before_gesture[2]
	fitted = _before_gesture[3]
	_before_gesture = []
	changed.emit()


## When a gesture ends: a page left almost upright is set upright, about the
## screen point it was turned around.
func settle(screen_center: Vector2) -> void:
	if angle != 0.0 and absf(angle) < SNAP:
		var anchor := to_page(screen_center)
		angle = 0.0
		_place(anchor, screen_center)


## Sets the transform so page point `anchor` lands on screen point `screen`.
func _place(anchor: Vector2, screen: Vector2) -> void:
	fitted = false
	var scale_xy := Vector2(-zoom if mirrored else zoom, zoom)
	var basis := Transform2D(angle, scale_xy, 0.0, Vector2.ZERO)
	transform = Transform2D(angle, scale_xy, 0.0, screen - basis * anchor)
	_snap()
	_pan_rest = Vector2.ZERO
	changed.emit()


func _ready() -> void:
	_checker = _Checker.new()  # under the layers too: the view's first child
	_checker.view = self
	_checker.visible = not paper_shown
	add_child(_checker)
	move_child(_checker, 0)


func _draw() -> void:
	var page := Rect2(Vector2.ZERO, page_size)
	if paper_shown and not paper_cached:
		draw_rect(page, paper)  # under every layer, which are all transparent
	if facing:
		var other := Rect2(Vector2(page_size.x * facing_side, 0.0), page_size)
		draw_texture_rect(facing, other, false)
		draw_line(Vector2(page_size.x if facing_side > 0 else 0.0, 0.0), Vector2(page_size.x if facing_side > 0 else 0.0, page_size.y),
				Color(0, 0, 0, 0.25), 2.0 / maxf(zoom, 0.01))  # the fold
	if _checker:
		_checker.queue_redraw()



## The checkerboard under a page whose paper is hidden: one tiled texture,
## in a node of its own so only it repeats its texture (the layers' sprites
## would bleed at the page's edge if they did).
class _Checker extends Node2D:
	var view: Node2D
	static var _tile: Texture2D

	func _ready() -> void:
		texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func _draw() -> void:
		if _tile == null:
			var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
			img.fill(Color(0.86, 0.86, 0.86))
			img.fill_rect(Rect2i(0, 0, 32, 32), Color(0.98, 0.98, 0.98))
			img.fill_rect(Rect2i(32, 32, 32, 32), Color(0.98, 0.98, 0.98))
			_tile = ImageTexture.create_from_image(img)
		draw_texture_rect(_tile, Rect2(Vector2.ZERO, view.page_size), true)

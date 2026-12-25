class_name Fill
extends Stroke

## A paint-bucket fill on a raster layer: an image patch at a page position.
## It is a Stroke only so that it sits in the layer's one ordered list with
## the strokes, and undoes, saves and repaints with them.

var image: Image:
	get:
		if _image == null and not _png.is_empty():  # a layer's flattened picture: kept as PNG only
			_image = Image.new()
			_image.load_png_from_buffer(_png)
		return _image
	set(v):
		_image = v
var _image: Image
var _flat := false  # a layer's strokes flattened: its picture let go once encoded, the PNG kept
var _png_task := -1
var _png_job := {}
## Made from the image when drawn; let go while the fill is off every layer
## (kept for undo only), so history holds no copies in video memory.
var texture: Texture2D:
	get:
		if _texture == null and image:
			_texture = ImageTexture.create_from_image(image)
		return _texture
	set(v):
		_texture = v
var _texture: Texture2D
var origin := Vector2.ZERO
## A patch that replaces what is under it (a blur or smudge's result) rather
## than going on top: its rect is cleared first, so semi-transparent pixels
## are not doubled.
var replace := false
## CSP's image material: the picture kept as it came, laid by `place` (its pixels to the page),
## so moving, scaling and turning it change `place` alone and lose nothing; `tile` repeats it.
var kept := false
var place := Transform2D.IDENTITY
var tile := false


var _png := PackedByteArray()  # the image as PNG, made once for saving (a fill's image never changes after setup)


## Whether png() returns without waiting for its encode.
func png_ready() -> bool:
	return _png_task < 0 or WorkerThreadPool.is_task_completed(_png_task)


func png() -> PackedByteArray:
	if _png_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_png_task)
		_png_task = -1
		_png = _png_job["png"]
		if _flat:
			_image = null  # the layer's ink has it: made again from the PNG if it is ever painted
	if _png.is_empty():
		_png = image.save_png_to_buffer()
	return _png


func setup(img: Image, at: Vector2) -> void:
	image = img
	_png = PackedByteArray()
	origin = at
	_texture = ImageTexture.create_from_image(img)
	# Its corners as its "samples": they give it bounds for repaints.
	add_sample(at, 1.0)
	add_sample(at + Vector2(img.get_size()), 1.0)


## A layer's strokes as one picture of what they show, `img` already on its ink: no texture made,
## and the PNG encoded on a worker.
func setup_flat(img: Image, at: Vector2) -> void:
	_image = img
	_png = PackedByteArray()
	_flat = true
	origin = at
	add_sample(at, 1.0)
	add_sample(at + Vector2(img.get_size()), 1.0)
	var job := {}
	_png_job = job
	_png_task = WorkerThreadPool.add_task(func() -> void: job["png"] = img.save_png_to_buffer())


## A picture kept whole (an image layer's item), laid by `xform`.
func setup_kept(img: Image, xform: Transform2D, tiled := false) -> void:
	image = img
	_png = PackedByteArray()
	kept = true
	place = xform
	tile = tiled
	origin = xform.origin
	_texture = ImageTexture.create_from_image(img)
	if tiled:  # it reaches every page
		add_sample(Vector2(-20000, -20000), 1.0)
		add_sample(Vector2(20000, 20000), 1.0)
		return
	var r := Rect2(Vector2.ZERO, Vector2(img.get_size()))
	var corners := [xform * r.position, xform * Vector2(r.end.x, 0), xform * r.end, xform * Vector2(0, r.end.y)]
	var box := Rect2(corners[0], Vector2.ZERO)
	for c: Vector2 in corners:
		box = box.expand(c)
	add_sample(box.position, 1.0)  # its box's corners as its samples: they give it bounds
	add_sample(box.end, 1.0)


func _kept_copy(xform: Transform2D) -> Fill:
	var f := Fill.new()
	f.setup_kept(image, xform, tile)
	f.set_born(born)
	return f


## The picture drawn by its place: whole, or repeated over `page` when tiled.
func draw_kept(canvas: CanvasItem, page: Rect2) -> void:
	canvas.draw_set_transform_matrix(place)
	var size := Vector2(image.get_size())
	if not tile:
		canvas.draw_texture(texture, Vector2.ZERO)
	else:
		var inv := place.affine_inverse()
		var box := Rect2(inv * page.position, Vector2.ZERO)
		for c in [Vector2(page.end.x, page.position.y), page.end, Vector2(page.position.x, page.end.y)]:
			box = box.expand(inv * c)
		var x0 := floori(box.position.x / size.x)
		var y0 := floori(box.position.y / size.y)
		var x1 := mini(ceili(box.end.x / size.x), x0 + 60)
		var y1 := mini(ceili(box.end.y / size.y), y0 + 60)
		for y in range(y0, y1):
			for x in range(x0, x1):
				canvas.draw_texture(texture, Vector2(x, y) * size)
	canvas.draw_set_transform_matrix(Transform2D.IDENTITY)


## The patch moved: the same pixels, elsewhere.
func translated(by: Vector2) -> Stroke:
	if kept:
		return _kept_copy(place.translated(by))
	var f := Fill.new()
	f.setup(image, origin + by)
	f.replace = replace
	f.erase = erase
	f.set_born(born)
	return f


## The patch through any affine transform: its pixels resampled onto where
## its corners land (Masks.warp_quad, which also takes a perspective quad).
func transformed(xform: Transform2D) -> Stroke:
	if kept:
		return _kept_copy(xform * place)
	var flips := absf(xform.x.x) == 1.0 and absf(xform.y.y) == 1.0 and xform.x.y == 0.0 and xform.y.x == 0.0
	if flips and Vector2(xform * origin).round() == xform * origin:  # a canvas flip: the pixels mirrored as they are, not resampled
		var img := image.duplicate()
		if xform.x.x < 0.0:
			img.flip_x()
		if xform.y.y < 0.0:
			img.flip_y()
		var f := Fill.new()
		f.setup(img, Rect2(xform * origin, xform.basis_xform(Vector2(image.get_size()))).abs().position)
		f.replace = replace
		f.erase = erase
		return f
	var r := Rect2(origin, Vector2(image.get_size()))
	var quad := PackedVector2Array([xform * r.position, xform * Vector2(r.end.x, r.position.y), xform * r.end,
			xform * Vector2(r.position.x, r.end.y)])
	var f := Fill.warped(image, quad, replace)
	if f:
		f.erase = erase
	return f


## An image laid onto a quadrilateral of the page, as a patch (or null when
## it lands on nothing).
## The pixels of `img` laid on a mesh (Masks.warp_mesh), as a fill.
static func meshed(img: Image, mesh: PackedVector2Array, cols: int, rows: int) -> Fill:
	var src := img
	if src.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate()
		src.convert(Image.FORMAT_RGBA8)
	var got: Dictionary = Masks.warp_mesh(src.get_data(), src.get_width(), src.get_height(), mesh, cols, rows)
	if got.is_empty():
		return null
	var rect: Rect2i = got["rect"]
	var f := Fill.new()
	f.setup(Image.create_from_data(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8, got["rgba"]), Vector2(rect.position))
	return f


static func warped(img: Image, quad: PackedVector2Array, replaces := false) -> Fill:
	var src := img
	if src.get_format() != Image.FORMAT_RGBA8:
		src = img.duplicate()
		src.convert(Image.FORMAT_RGBA8)
	var got: Dictionary = Masks.warp_quad(src.get_data(), src.get_width(), src.get_height(), quad)
	if got.is_empty():
		return null
	var rect: Rect2i = got["rect"]
	var f := Fill.new()
	f.setup(Image.create_from_data(rect.size.x, rect.size.y, false, Image.FORMAT_RGBA8, got["rgba"]), Vector2(rect.position))
	f.replace = replaces
	return f


func release_texture() -> void:
	_texture = null


func _bows() -> bool:
	return false  # its samples are corners

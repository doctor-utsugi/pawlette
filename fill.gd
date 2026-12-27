class_name Fill
extends Stroke

## A paint-bucket fill on a raster layer: an image patch at a page position.
## It is a Stroke only so that it sits in the layer's one ordered list with
## the strokes, and undoes, saves and repaints with them.

var image: Image:
	get:
		if _image == null and not _packed.is_empty():  # a layer's flattened picture: kept packed only
			_image = unpack(_packed, _packed_size)
		return _image
	set(v):
		_image = v
var _image: Image
var _flat := false  # a layer's strokes flattened: its picture let go once encoded, the PNG kept
var _pack_task := -1
var _pack_job := {}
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


## The image as the file keeps it: its RGBA8 pixels zstd-compressed, made once (a fill's image never
## changes after setup). Ten times faster both ways than the PNG it was until file version 4.
var _packed := PackedByteArray()
var _packed_size := Vector2i.ZERO


static func pack(img: Image) -> PackedByteArray:
	if img.get_format() != Image.FORMAT_RGBA8:
		img = img.duplicate()
		img.convert(Image.FORMAT_RGBA8)
	return img.get_data().compress(FileAccess.COMPRESSION_ZSTD)


static func unpack(bytes: PackedByteArray, size: Vector2i) -> Image:
	var raw := bytes.decompress(size.x * size.y * 4, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size.x * size.y * 4:
		return null
	return Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, raw)


var _kept_png := PackedByteArray()
var _content_sig := 0


## A kept picture (an image layer's photo or scan) as PNG: there raw pixels compress far worse.
func png() -> PackedByteArray:
	if _kept_png.is_empty():
		_kept_png = image.save_png_to_buffer()
	return _kept_png


## Whether packed() returns without waiting for its encode.
func packed_ready() -> bool:
	return _pack_task < 0 or WorkerThreadPool.is_task_completed(_pack_task)


## [bytes, size] for the file.
func packed() -> Array:
	if _pack_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_pack_task)
		_pack_task = -1
		_packed = _pack_job["bytes"]
		if _flat:
			_image = null  # the layer's ink has it: made again from the bytes if it is ever painted
	if _packed.is_empty():
		_packed = pack(image)
		_packed_size = image.get_size()
	return [_packed, _packed_size]


## What the picture holds, for a layer's pixel-cache signature: flipped, a fill keeps its corners.
func content_sig() -> int:
	if kept:
		return hash([place, tile])
	if _content_sig == 0 and (not _packed.is_empty() or image != null):
		_content_sig = hash(packed()[0])
	return _content_sig


## A file's copy of the pixels kept as read: saved again without encoding them again.
func keep_packed(bytes: PackedByteArray, size: Vector2i) -> void:
	_packed = bytes
	_packed_size = size


func keep_kept_png(bytes: PackedByteArray) -> void:
	_kept_png = bytes


func setup(img: Image, at: Vector2) -> void:
	image = img
	_packed = PackedByteArray()
	origin = at
	_texture = ImageTexture.create_from_image(img)
	# Its corners as its "samples": they give it bounds for repaints.
	add_sample(at, 1.0)
	add_sample(at + Vector2(img.get_size()), 1.0)


## A layer's strokes as one picture of what they show, `img` already on its ink: no texture made,
## and the pixels packed on a worker.
func setup_flat(img: Image, at: Vector2) -> void:
	_image = img
	_packed = PackedByteArray()
	_packed_size = img.get_size()
	_flat = true
	origin = at
	add_sample(at, 1.0)
	add_sample(at + Vector2(img.get_size()), 1.0)
	var job := {}
	_pack_job = job
	_pack_task = WorkerThreadPool.add_task(func() -> void: job["bytes"] = Fill.pack(img))


## A picture kept whole (an image layer's item), laid by `xform`.
func setup_kept(img: Image, xform: Transform2D, tiled := false) -> void:
	image = img
	_packed = PackedByteArray()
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


## The patch cut at page height `y`: the part above (ending at `top_end` when that is higher,
## for a band taken out), then the part below; null for a part with no rows.
func split_at(y: float, top_end := INF) -> Array[Fill]:
	var h := image.get_height()
	var cut := clampi(int(roundf(y - origin.y)), 0, h)
	var top := clampi(int(roundf(minf(y, top_end) - origin.y)), 0, cut)
	var parts: Array[Fill] = []
	for r in [Rect2i(0, 0, image.get_width(), top), Rect2i(0, cut, image.get_width(), h - cut)]:
		if r.size.y <= 0:
			parts.append(null)
			continue
		var f := Fill.new()
		f.setup(image.get_region(r), origin + Vector2(r.position))
		f.replace = replace
		f.erase = erase
		f.set_born(born)
		parts.append(f)
	return parts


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

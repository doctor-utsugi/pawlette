class_name ColorSets
extends RefCounted

## Colour sets read from other programs' files: GIMP's and Krita's .gpl,
## Photoshop's .aco, and Clip Studio's .cls. Each gives its colours in order,
## or none for a file it cannot read.


static func read(path: String) -> Array[Color]:
	var bytes := FileAccess.get_file_as_bytes(path)
	return parse(bytes, path.get_extension().to_lower())


## By the file's own signature first (a picked content:// file may have no
## extension), the extension as a fallback.
static func parse(bytes: PackedByteArray, ext := "") -> Array[Color]:
	if bytes.size() >= 4 and bytes.slice(0, 4).get_string_from_ascii() == "SLCC":
		return cls(bytes)
	if bytes.size() >= 12 and bytes.slice(0, 12).get_string_from_utf8().begins_with("GIMP Palette"):
		return gpl(bytes.get_string_from_utf8())
	if ext == "aco" or (bytes.size() >= 4 and bytes[0] == 0 and bytes[1] in [1, 2]):
		return aco(bytes)
	return []


const TWINS := 0.11  # RGB distance under which two colours read as one

## Up to `count` main colours of a picture, most used first, near twins and clear pixels left out.
static func from_image(img: Image, count: int) -> Array[Color]:
	var small := img.duplicate() as Image
	small.convert(Image.FORMAT_RGBA8)
	var k := minf(1.0, 96.0 / maxi(small.get_width(), small.get_height()))
	small.resize(maxi(1, roundi(small.get_width() * k)), maxi(1, roundi(small.get_height() * k)), Image.INTERPOLATE_NEAREST)
	var data := small.get_data()
	var first: Array = []
	for i in range(0, data.size(), 4):
		if data[i + 3] >= 128:
			first.append(Vector3i(data[i], data[i + 1], data[i + 2]))
	var boxes: Array = [first] if not first.is_empty() else []
	while boxes.size() < count * 2:  # spare ones, for those that come out alike
		var pick := -1
		var channel := 0
		var worst := 0.0
		for b in boxes.size():
			var low := Vector3i(255, 255, 255)
			var high := Vector3i.ZERO
			for p: Vector3i in boxes[b]:
				low = low.min(p)
				high = high.max(p)
			var span := high - low
			var axis := span.max_axis_index()
			var score: float = span[axis] * sqrt(boxes[b].size())
			if span[axis] > 8 and score > worst:
				worst = score
				pick = b
				channel = axis
		if pick < 0:
			break
		var box: Array = boxes[pick]
		box.sort_custom(func(a: Vector3i, b: Vector3i) -> bool: return a[channel] < b[channel])
		# Cut between the two values round the middle's, so one flat colour is never split.
		var cut := box.size() / 2
		while cut < box.size() and box[cut][channel] == box[cut - 1][channel]:
			cut += 1
		if cut >= box.size():
			cut = box.size() / 2
			while cut > 1 and box[cut][channel] == box[cut - 1][channel]:
				cut -= 1
		boxes[pick] = box.slice(0, cut)
		boxes.append(box.slice(cut))
	boxes.sort_custom(func(a: Array, b: Array) -> bool: return a.size() > b.size())
	var out: Array[Color] = []
	for box: Array in boxes:
		var sum := Vector3i.ZERO
		for p: Vector3i in box:
			sum += p
		var c := Vector3(sum) / box.size()
		var colour := Color8(roundi(c.x), roundi(c.y), roundi(c.z))
		if out.size() < count and not out.any(func(o: Color) -> bool:
				return Vector3(o.r - colour.r, o.g - colour.g, o.b - colour.b).length() < TWINS):
			out.append(colour)
	return out


## "R G B name" a line, after a "GIMP Palette" header; # starts a comment.
static func gpl(text: String) -> Array[Color]:
	var out: Array[Color] = []
	for line in text.split("\n"):
		var l := line.strip_edges()
		if l == "" or l.begins_with("#") or l.begins_with("GIMP") or l.begins_with("Name:") or l.begins_with("Columns:"):
			continue
		var nums := l.replace("\t", " ").split(" ", false)
		if nums.size() >= 3 and nums[0].is_valid_int() and nums[1].is_valid_int() and nums[2].is_valid_int():
			out.append(Color8(nums[0].to_int(), nums[1].to_int(), nums[2].to_int()))
	return out


## Big-endian: a version (1, or 2 with names), a count, then per colour a
## colour space and four 16-bit values. Version 1 is read when there; a
## file of version 2 alone has a name after each colour.
static func aco(b: PackedByteArray) -> Array[Color]:
	var out: Array[Color] = []
	if b.size() < 4:
		return out
	var version := _u16(b, 0)
	var count := _u16(b, 2)
	var at := 4
	for k in count:
		if at + 10 > b.size():
			break
		var space := _u16(b, at)
		var w := _u16(b, at + 2)
		var x := _u16(b, at + 4)
		var y := _u16(b, at + 6)
		var z := _u16(b, at + 8)
		at += 10
		if version == 2:
			if at + 4 > b.size():
				break
			at += 4 + _u16(b, at + 2) * 2  # a zero, then the name's length in UTF-16 units, the name
		match space:
			0:
				out.append(Color(w / 65535.0, x / 65535.0, y / 65535.0))
			1:
				out.append(Color.from_hsv(w / 65535.0, x / 65535.0, y / 65535.0))
			2:
				var c := 1.0 - w / 65535.0  # stored inverted: 65535 is no ink
				var m := 1.0 - x / 65535.0
				var yy := 1.0 - y / 65535.0
				var kk := 1.0 - z / 65535.0
				out.append(Color((1.0 - c) * (1.0 - kk), (1.0 - m) * (1.0 - kk), (1.0 - yy) * (1.0 - kk)))
			8:
				var g := 1.0 - w / 10000.0
				out.append(Color(g, g, g))
	return out


## "SLCC", a version, the header (its length first, then the set's name),
## the channel count, the colour count, the colours' length, then per colour
## a block (its length first) starting with R, G, B, A. Little-endian as CSP
## writes it on Windows and Android.
static func cls(b: PackedByteArray) -> Array[Color]:
	var out: Array[Color] = []
	if b.size() < 10:
		return out
	var at := 6
	at += 4 + b.decode_u32(at)
	if at + 12 > b.size():
		return out
	var count := b.decode_u32(at + 4)
	at += 12
	for k in count:
		if at + 4 > b.size():
			break
		var block := b.decode_u32(at)
		if block < 4 or at + 4 + block > b.size():
			break
		out.append(Color8(b[at + 4], b[at + 5], b[at + 6]))
		at += 4 + block
	return out


static func _u16(b: PackedByteArray, at: int) -> int:
	return (b[at] << 8) | b[at + 1]


## A set as GIMP writes one (.gpl): plain text, a colour a line.
static func to_gpl(colors: Array, name: String) -> PackedByteArray:
	var out := "GIMP Palette\nName: %s\nColumns: 8\n#\n" % name
	for c: Color in colors:
		out += "%3d %3d %3d\t#%s\n" % [c.r8, c.g8, c.b8, c.to_html(false)]
	return out.to_utf8_buffer()


## A set as Photoshop writes one (.aco, version 1): big-endian, RGB a colour in 0..65535.
static func to_aco(colors: Array) -> PackedByteArray:
	var b := PackedByteArray()
	var u16 := func(v: int) -> void:
		b.append((v >> 8) & 0xFF)
		b.append(v & 0xFF)
	u16.call(1)
	u16.call(colors.size())
	for c: Color in colors:
		u16.call(0)  # RGB
		u16.call(c.r8 * 257)
		u16.call(c.g8 * 257)
		u16.call(c.b8 * 257)
		u16.call(0)
	return b

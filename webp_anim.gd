class_name WebpAnim
extends RefCounted

## An animated WebP (RIFF: VP8X, ANIM, then an ANMF chunk a frame) from still WebPs: each
## frame's image chunks are lifted out of its own file as they are.


## `frames`: [webp bytes, duration in ms] each, all `w` x `h`; loops forever.
static func write(w: int, h: int, frames: Array) -> PackedByteArray:
	var body := PackedByteArray("WEBP".to_ascii_buffer())
	var vp8x := PackedByteArray([0x12, 0, 0, 0])  # animation and alpha
	vp8x.append_array(_u24(w - 1))
	vp8x.append_array(_u24(h - 1))
	body.append_array(_chunk("VP8X", vp8x))
	body.append_array(_chunk("ANIM", PackedByteArray([0, 0, 0, 0, 0, 0])))  # clear background, loop for ever
	for f: Array in frames:
		var anmf := PackedByteArray()
		anmf.append_array(_u24(0))
		anmf.append_array(_u24(0))
		anmf.append_array(_u24(w - 1))
		anmf.append_array(_u24(h - 1))
		anmf.append_array(_u24(maxi(1, f[1])))
		anmf.append(0x02)  # drawn over nothing, not blended with the frame before
		anmf.append_array(_image_chunks(f[0]))
		body.append_array(_chunk("ANMF", anmf))
	var out := PackedByteArray("RIFF".to_ascii_buffer())
	out.append_array(_u32(body.size()))
	out.append_array(body)
	return out


## The ALPH/VP8/VP8L chunks of a still WebP, headers and padding included.
static func _image_chunks(webp: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	var at := 12
	while at + 8 <= webp.size():
		var tag := webp.slice(at, at + 4).get_string_from_ascii()
		var n := webp.decode_u32(at + 4)
		var whole := 8 + n + (n & 1)
		if tag in ["ALPH", "VP8 ", "VP8L"]:
			out.append_array(webp.slice(at, at + whole))
		at += whole
	return out


static func _chunk(tag: String, data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray(tag.to_ascii_buffer())
	out.append_array(_u32(data.size()))
	out.append_array(data)
	if data.size() & 1:
		out.append(0)
	return out


static func _u24(v: int) -> PackedByteArray:
	return PackedByteArray([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff])


static func _u32(v: int) -> PackedByteArray:
	return PackedByteArray([v & 0xff, (v >> 8) & 0xff, (v >> 16) & 0xff, (v >> 24) & 0xff])

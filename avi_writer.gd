class_name AviWriter
extends RefCounted

## A Motion-JPEG AVI: each frame a JPEG, in a RIFF AVI with the index most
## players want. What a timelapse is written as (VLC and most desktop
## players open it).


static func write(frames: Array[PackedByteArray], width: int, height: int, fps: int) -> PackedByteArray:
	var movi := StreamPeerBuffer.new()
	movi.big_endian = false
	var index := StreamPeerBuffer.new()
	index.big_endian = false
	var offset := 4  # chunk offsets in idx1 count from the 'movi' fourcc
	var biggest := 0
	for jpeg in frames:
		var padded := jpeg.size() + (jpeg.size() & 1)
		movi.put_data("00dc".to_ascii_buffer())
		movi.put_32(jpeg.size())
		movi.put_data(jpeg)
		if jpeg.size() & 1:
			movi.put_8(0)
		index.put_data("00dc".to_ascii_buffer())
		index.put_32(0x10)  # a keyframe
		index.put_32(offset)
		index.put_32(jpeg.size())
		offset += 8 + padded
		biggest = maxi(biggest, jpeg.size())

	var strf := StreamPeerBuffer.new()  # BITMAPINFOHEADER
	strf.big_endian = false
	strf.put_32(40)
	strf.put_32(width)
	strf.put_32(height)
	strf.put_16(1)
	strf.put_16(24)
	strf.put_data("MJPG".to_ascii_buffer())
	strf.put_32(width * height * 3)
	for i in 4:
		strf.put_32(0)

	var strh := StreamPeerBuffer.new()
	strh.big_endian = false
	strh.put_data("vids".to_ascii_buffer())
	strh.put_data("MJPG".to_ascii_buffer())
	for v in [0, 0, 0]:  # flags, priority + language, initial frames
		strh.put_32(v)
	strh.put_32(1)  # scale
	strh.put_32(fps)  # rate: fps frames per second
	strh.put_32(0)  # start
	strh.put_32(frames.size())  # length
	strh.put_32(biggest)  # suggested buffer size
	strh.put_32(0xFFFFFFFF)  # quality: default
	strh.put_32(0)  # sample size
	strh.put_16(0)
	strh.put_16(0)
	strh.put_16(width)
	strh.put_16(height)

	var avih := StreamPeerBuffer.new()
	avih.big_endian = false
	avih.put_32(1000000 / fps)  # microseconds per frame
	avih.put_32(biggest * fps)
	avih.put_32(0)
	avih.put_32(0x10)  # has an index
	avih.put_32(frames.size())
	avih.put_32(0)
	avih.put_32(1)  # streams
	avih.put_32(biggest)
	avih.put_32(width)
	avih.put_32(height)
	for i in 4:
		avih.put_32(0)

	var strl := _list("strl", _chunk("strh", strh.data_array) + _chunk("strf", strf.data_array))
	var hdrl := _list("hdrl", _chunk("avih", avih.data_array) + strl)
	var body := "AVI ".to_ascii_buffer() + hdrl + _list("movi", movi.data_array) + _chunk("idx1", index.data_array)
	return _riff(body)


static func _chunk(id: String, data: PackedByteArray) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_data(id.to_ascii_buffer())
	b.put_32(data.size())
	b.put_data(data)
	if data.size() & 1:
		b.put_8(0)
	return b.data_array


static func _list(kind: String, data: PackedByteArray) -> PackedByteArray:
	return _chunk("LIST", kind.to_ascii_buffer() + data)


static func _riff(body: PackedByteArray) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.big_endian = false
	b.put_data("RIFF".to_ascii_buffer())
	b.put_32(body.size())
	b.put_data(body)
	return b.data_array

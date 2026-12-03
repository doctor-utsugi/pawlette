class_name PdfWriter
extends RefCounted

## The smallest PDF that holds pages of pictures: each page one JPEG at its
## physical size (page pixels at `dpi`), and its title and author if given.


## `info`: {"title", "author"}, either may be missing.
static func write(pages: Array[Image], dpi: float, info := {}) -> PackedByteArray:
	var objects: Array[PackedByteArray] = []
	var page_ids: Array[int] = []
	# 1: catalog, 2: page tree; then per page: page, content, image.
	for k in pages.size():
		page_ids.append(3 + k * 3)
	objects.append("<< /Type /Catalog /Pages 2 0 R >>".to_utf8_buffer())
	var kids := " ".join(page_ids.map(func(id: int) -> String: return "%d 0 R" % id))
	objects.append(("<< /Type /Pages /Kids [%s] /Count %d >>" % [kids, pages.size()]).to_utf8_buffer())
	for k in pages.size():
		var img := pages[k]
		var w := img.get_width() * 72.0 / dpi
		var h := img.get_height() * 72.0 / dpi
		var id := page_ids[k]
		objects.append(("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %.2f %.2f] /Contents %d 0 R /Resources << /XObject << /Im%d %d 0 R >> >> >>"
				% [w, h, id + 1, k, id + 2]).to_utf8_buffer())
		var draw := ("q %.2f 0 0 %.2f 0 0 cm /Im%d Do Q" % [w, h, k]).to_utf8_buffer()
		var content := ("<< /Length %d >>\nstream\n" % draw.size()).to_utf8_buffer()
		content.append_array(draw)
		content.append_array("\nendstream".to_utf8_buffer())
		objects.append(content)
		var rgb := img.duplicate() as Image
		rgb.convert(Image.FORMAT_RGB8)
		var jpeg := rgb.save_jpg_to_buffer(0.92)
		var image := ("<< /Type /XObject /Subtype /Image /Width %d /Height %d /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length %d >>\nstream\n"
				% [img.get_width(), img.get_height(), jpeg.size()]).to_utf8_buffer()
		image.append_array(jpeg)
		image.append_array("\nendstream".to_utf8_buffer())
		objects.append(image)

	var meta := ""
	for key in ["title", "author"]:
		if String(info.get(key, "")) != "":
			meta += "/%s %s " % [key.capitalize(), _text(info[key])]
	if meta != "":
		objects.append(("<< %s/Producer (Pawlette) >>" % meta).to_utf8_buffer())
	var out := "%PDF-1.4\n".to_utf8_buffer()
	var offsets: Array[int] = []
	for k in objects.size():
		offsets.append(out.size())
		out.append_array(("%d 0 obj\n" % (k + 1)).to_utf8_buffer())
		out.append_array(objects[k])
		out.append_array("\nendobj\n".to_utf8_buffer())
	var xref := out.size()
	var table := "xref\n0 %d\n0000000000 65535 f \n" % (objects.size() + 1)
	for o in offsets:
		table += "%010d 00000 n \n" % o
	var info_ref := " /Info %d 0 R" % objects.size() if meta != "" else ""
	table += "trailer\n<< /Size %d /Root 1 0 R%s >>\nstartxref\n%d\n%%%%EOF\n" % [objects.size() + 1, info_ref, xref]
	out.append_array(table.to_utf8_buffer())
	return out


## A PDF text string: UTF-16 with its byte order mark, in hex, so any script reads right.
static func _text(words: String) -> String:
	var hex := "FEFF"
	var le := words.to_utf16_buffer()  # little-endian: each pair swapped
	for i in range(0, le.size(), 2):
		hex += "%02X%02X" % [le[i + 1], le[i]]
	return "<" + hex + ">"

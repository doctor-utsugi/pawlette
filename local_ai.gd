class_name LocalAi
extends Node

## `local_ai` engine: work done by a ComfyUI server the user runs, at an address only they set.
## "redraw" inpaints the selection with stock nodes; "graph" runs a graph the plugin brings.

signal done(image: Image, error: String)

const SERVER := "http://127.0.0.1:8188"
const SIDE := 1024  # the model is asked for about SIDE x SIDE pixels
const NEGATIVE := "worst quality, low quality, blurry, watermark, text"

var _http: HTTPRequest
var _server := ""
var _stopped := false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 30.0
	add_child(_http)


static func address(typed: String) -> String:
	var s := typed.strip_edges().trim_suffix("/")
	if s == "":
		return SERVER
	return s if s.begins_with("http://") or s.begins_with("https://") else "http://" + s


## The checkpoints `server` offers; empty if it does not answer.
func models(server: String) -> Array:
	var reply: Array = await _ask(address(server) + "/object_info/CheckpointLoaderSimple")
	var v: Variant = JSON.parse_string(reply[1].get_string_from_utf8()) if reply[0] == 200 else null
	if not v is Dictionary:
		return []
	var field: Variant = v.get("CheckpointLoaderSimple", {}).get("input", {}).get("required", {}).get("ckpt_name", [])
	if not field is Array or field.is_empty():
		return []
	if field[0] is Array:
		return field[0]
	return field[1].get("options", []) if field.size() > 1 else []


## The size the model works at for a box of `size`: its shape, in steps of 8 px.
static func working(size: Vector2i) -> Vector2i:
	var k := sqrt(float(SIDE * SIDE) / (size.x * size.y))
	return Vector2i(maxi(64, roundi(size.x * k / 8.0) * 8), maxi(64, roundi(size.y * k / 8.0) * 8))


## `picture` is the box around the selection, `mask` its selected pixels (one byte each).
## The answer comes in `done`, at the working size.
func redraw(server: String, model: String, prompt: String, strength: float, picture: Image, mask: PackedByteArray) -> void:
	_server = address(server)
	var png: PackedByteArray = await _off_thread(_masked_png.bind(picture, mask))
	if _stopped:
		return
	var name := await _upload(png)
	if name != "":
		await _queue(_graph(name, model, prompt, strength), "8")


## The picture flattened on white, at the working size, the selection as its clear pixels.
static func _masked_png(picture: Image, mask: PackedByteArray) -> PackedByteArray:
	var size := picture.get_size()
	var flat := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	flat.fill(Color.WHITE)
	flat.blend_rect(picture, Rect2i(Vector2i.ZERO, size), Vector2i.ZERO)
	var to := working(size)
	flat.resize(to.x, to.y, Image.INTERPOLATE_LANCZOS)
	var picked := Image.create_from_data(size.x, size.y, false, Image.FORMAT_L8, mask)
	picked.resize(to.x, to.y, Image.INTERPOLATE_BILINEAR)
	var rgba := flat.get_data()
	var m := picked.get_data()
	for i in m.size():
		rgba[i * 4 + 3] = 255 - m[i]  # LoadImage reads clear pixels as the area to redo
	return Image.create_from_data(to.x, to.y, false, Image.FORMAT_RGBA8, rgba).save_png_to_buffer()


static func _flat_png(picture: Image) -> PackedByteArray:
	var flat := Image.create(picture.get_width(), picture.get_height(), false, Image.FORMAT_RGBA8)
	flat.fill(Color.WHITE)  # clear paper would reach the model as black
	flat.blend_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i.ZERO)
	var long := maxi(flat.get_width(), flat.get_height())
	if long > 2048:
		flat.resize(maxi(1, flat.get_width() * 2048 / long), maxi(1, flat.get_height() * 2048 / long), Image.INTERPOLATE_LANCZOS)
	return flat.save_png_to_buffer()


## `work`'s result, worked out on a worker thread while the frames go on (the pictures are big).
func _off_thread(work: Callable) -> Variant:
	var job := {}
	var task := WorkerThreadPool.add_task(func() -> void: job["out"] = work.call())
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return job["out"]


## A plugin's own `graph` (ComfyUI's API format) run on `picture`. Its inputs written "$image",
## "$prompt", "$negative", "$seed" or "$denoise" get the picture sent and `values`.
func run_graph(server: String, graph: Dictionary, picture: Image, values: Dictionary) -> void:
	_server = address(server)
	var png: PackedByteArray = await _off_thread(_flat_png.bind(picture))
	if _stopped:
		return
	var name := await _upload(png)
	if name == "":
		return
	var fill := values.duplicate()
	fill["$image"] = name
	fill["$seed"] = randi()
	var filled := {}
	for id: String in graph:
		var node: Dictionary = graph[id].duplicate(true)
		var inputs: Dictionary = node.get("inputs", {})
		for k: String in inputs:
			if inputs[k] is String and fill.has(inputs[k]):
				inputs[k] = fill[inputs[k]]
			elif inputs[k] is Array and inputs[k].size() == 2 and inputs[k][0] is String:
				inputs[k] = [inputs[k][0], int(inputs[k][1])]  # a link: Godot's JSON read its output index as a float
		filled[id] = node
	await _queue(filled, "")


## The uploaded file's name on the server, "" (and `done` told) if it did not take it.
func _upload(png: PackedByteArray) -> String:
	var edge := "pawlette-%d" % Time.get_ticks_usec()
	var form := ("--%s\r\nContent-Disposition: form-data; name=\"image\"; filename=\"pawlette.png\"\r\nContent-Type: image/png\r\n\r\n" % edge).to_utf8_buffer()
	form.append_array(png)
	form.append_array(("\r\n--%s\r\nContent-Disposition: form-data; name=\"overwrite\"\r\n\r\ntrue\r\n--%s--\r\n" % [edge, edge]).to_utf8_buffer())
	var reply: Array = await _ask(_server + "/upload/image", ["Content-Type: multipart/form-data; boundary=" + edge], HTTPClient.METHOD_POST, form)
	if _stopped:
		return ""
	var up: Variant = JSON.parse_string(reply[1].get_string_from_utf8()) if reply[0] == 200 else null
	if not up is Dictionary:
		done.emit(null, "ComfyUI is not answering at " + _server)
		return ""
	return str(up.get("name", ""))


func _queue(graph: Dictionary, out: String) -> void:
	var reply: Array = await _ask(_server + "/prompt", ["Content-Type: application/json"], HTTPClient.METHOD_POST, JSON.stringify({"prompt": graph}).to_utf8_buffer())
	if _stopped:
		return
	var queued: Variant = JSON.parse_string(reply[1].get_string_from_utf8())
	if reply[0] != 200 or not queued is Dictionary:
		done.emit(null, "ComfyUI refused the job: " + reply[1].get_string_from_utf8().left(200))
		return
	await _collect(str(queued.get("prompt_id", "")), out)


## The picture of node `out`, or of the first node that made one when `out` is "".
func _collect(id: String, out: String) -> void:
	var lost := 0
	while not _stopped:
		await get_tree().create_timer(1.0).timeout
		if _stopped:
			return
		var reply: Array = await _ask(_server + "/history/" + id.uri_encode())
		if _stopped:
			return
		var v: Variant = JSON.parse_string(reply[1].get_string_from_utf8()) if reply[0] == 200 else null
		if not v is Dictionary:
			lost += 1
			if lost > 10:
				done.emit(null, "ComfyUI stopped answering")
				return
			continue
		lost = 0
		if not v.has(id):
			continue  # still queued or running
		var outputs: Dictionary = v[id].get("outputs", {})
		var images: Array = outputs.get(out, {}).get("images", [])
		for node: String in ([] if out != "" else outputs.keys()):
			if images.is_empty():
				images = outputs[node].get("images", [])
		if images.is_empty():
			done.emit(null, "ComfyUI could not make the picture: see its log")
			return
		var file: Dictionary = images[0]
		var got: Array = await _ask("%s/view?filename=%s&subfolder=%s&type=%s" % [_server, str(file.get("filename", "")).uri_encode(),
				str(file.get("subfolder", "")).uri_encode(), str(file.get("type", "temp")).uri_encode()])
		if _stopped:
			return
		var bytes: PackedByteArray = got[1]
		var image: Image = null if got[0] != 200 else await _off_thread(func() -> Variant:
			var img := Image.new()
			if img.load_png_from_buffer(bytes) != OK and img.load_jpg_from_buffer(bytes) != OK:
				return null
			img.convert(Image.FORMAT_RGBA8)
			return img)
		if _stopped:
			return
		if image == null:
			done.emit(null, "ComfyUI sent no picture back")
			return
		done.emit(image, "")
		return


static func _graph(picture: String, model: String, prompt: String, strength: float) -> Dictionary:
	var node := func(kind: String, inputs: Dictionary) -> Dictionary: return {"class_type": kind, "inputs": inputs}
	return {
		"1": node.call("CheckpointLoaderSimple", {"ckpt_name": model}),
		"2": node.call("CLIPTextEncode", {"clip": ["1", 1], "text": prompt}),
		"3": node.call("CLIPTextEncode", {"clip": ["1", 1], "text": NEGATIVE}),
		"4": node.call("LoadImage", {"image": picture}),
		"5": node.call("VAEEncode", {"pixels": ["4", 0], "vae": ["1", 2]}),
		"9": node.call("SetLatentNoiseMask", {"samples": ["5", 0], "mask": ["4", 1]}),
		"6": node.call("KSampler", {"model": ["1", 0], "positive": ["2", 0], "negative": ["3", 0], "latent_image": ["9", 0],
				"seed": randi(), "steps": 26, "cfg": 5.5, "sampler_name": "euler_ancestral", "scheduler": "normal",
				"denoise": clampf(strength, 0.05, 1.0)}),
		"7": node.call("VAEDecode", {"samples": ["6", 0], "vae": ["1", 2]}),
		"8": node.call("PreviewImage", {"images": ["7", 0]}),  # kept in the server's temp folder
	}


## [status code (0: no answer), body].
func _ask(url: String, headers: Array = [], method := HTTPClient.METHOD_GET, body := PackedByteArray()) -> Array:
	if _http.request_raw(url, PackedStringArray(headers), method, body) != OK:
		return [0, PackedByteArray()]
	var r: Array = await _http.request_completed
	return [r[1] if r[0] == HTTPRequest.RESULT_SUCCESS else 0, r[3]]


func cancel() -> void:
	_stopped = true
	_http.cancel_request()
	if _server != "":
		var stop := HTTPRequest.new()
		get_parent().add_child(stop)
		stop.request_completed.connect(func(_r: int, _c: int, _h: PackedStringArray, _b: PackedByteArray) -> void: stop.queue_free())
		stop.request(_server + "/interrupt", PackedStringArray(), HTTPClient.METHOD_POST)

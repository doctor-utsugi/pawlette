class_name AiImage
extends Node

## `cloud_image` engine: a picture and a prompt sent to an image service the user holds a key
## for. The services' addresses are the app's own: a plugin only suggests models and prompts.

signal done(image: Image, error: String)

const SETTINGS := "user://ai_image.cfg"  # the keys: on this device only, never in a drawing
const PROVIDERS := {"gemini": "Google Gemini", "openai": "OpenAI"}
const COMPANY := {"gemini": "Google", "openai": "OpenAI"}
const LONGEST := 2048  # px of the side sent
const SAFETY_OFF := [  # Gemini's adjustable filters at their loosest; its fixed ones still apply
	{"category": "HARM_CATEGORY_SEXUALLY_EXPLICIT", "threshold": "OFF"},
	{"category": "HARM_CATEGORY_HARASSMENT", "threshold": "OFF"},
	{"category": "HARM_CATEGORY_HATE_SPEECH", "threshold": "OFF"},
	{"category": "HARM_CATEGORY_DANGEROUS_CONTENT", "threshold": "OFF"},
	{"category": "HARM_CATEGORY_CIVIC_INTEGRITY", "threshold": "OFF"}]

var _http: HTTPRequest
var _provider := ""
var _cancelled := false


static func kept(key: String, fallback: String) -> String:
	var cfg := ConfigFile.new()
	return str(cfg.get_value("ai", key, fallback)) if cfg.load(SETTINGS) == OK else fallback


static func keep(values: Dictionary) -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	for key: String in values:
		cfg.set_value("ai", key, values[key])
	cfg.save(SETTINGS)


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.timeout = 240.0
	_http.request_completed.connect(_on_reply)
	add_child(_http)


## "" once it is on its way, else what is wrong. The answer comes in `done`. A coroutine: the
## picture is flattened and encoded on a worker thread.
func send(provider: String, model: String, key: String, prompt: String, picture: Image) -> String:
	_provider = provider
	var png: PackedByteArray = await _off_thread(func() -> Variant: return _png_of(picture))
	var err: Error
	if provider == "gemini":
		var body := {"contents": [{"parts": [{"text": prompt}, {"inline_data": {"mime_type": "image/png", "data": Marshalls.raw_to_base64(png)}}]}],
				"generationConfig": {"responseModalities": ["IMAGE"]},
				"safetySettings": SAFETY_OFF}
		err = _http.request("https://generativelanguage.googleapis.com/v1beta/models/%s:generateContent" % model.uri_encode(),
				PackedStringArray(["Content-Type: application/json", "x-goog-api-key: " + key]), HTTPClient.METHOD_POST, JSON.stringify(body))
	elif provider == "openai":
		var edge := "pawlette-%d" % Time.get_ticks_usec()
		var form := PackedByteArray()
		for field: Array in [["model", model], ["prompt", prompt]]:
			form.append_array(("--%s\r\nContent-Disposition: form-data; name=\"%s\"\r\n\r\n%s\r\n" % [edge, field[0], field[1]]).to_utf8_buffer())
		form.append_array(("--%s\r\nContent-Disposition: form-data; name=\"image\"; filename=\"picture.png\"\r\nContent-Type: image/png\r\n\r\n" % edge).to_utf8_buffer())
		form.append_array(png)
		form.append_array(("\r\n--%s--\r\n" % edge).to_utf8_buffer())
		err = _http.request_raw("https://api.openai.com/v1/images/edits",
				PackedStringArray(["Content-Type: multipart/form-data; boundary=" + edge, "Authorization: Bearer " + key]), HTTPClient.METHOD_POST, form)
	else:
		return "Unknown service"
	return "" if err == OK else "The request could not start"


static func _png_of(picture: Image) -> PackedByteArray:
	var flat := Image.create(picture.get_width(), picture.get_height(), false, Image.FORMAT_RGBA8)
	flat.fill(Color.WHITE)  # clear paper would reach the model as black
	flat.blend_rect(picture, Rect2i(Vector2i.ZERO, picture.get_size()), Vector2i.ZERO)
	var long := maxi(flat.get_width(), flat.get_height())
	if long > LONGEST:
		flat.resize(maxi(1, flat.get_width() * LONGEST / long), maxi(1, flat.get_height() * LONGEST / long), Image.INTERPOLATE_LANCZOS)
	return flat.save_png_to_buffer()


## `work`'s result, worked out on a worker thread while the frames go on.
func _off_thread(work: Callable) -> Variant:
	var job := {}
	var task := WorkerThreadPool.add_task(func() -> void: job["out"] = work.call())
	while not WorkerThreadPool.is_task_completed(task):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	return job["out"]


func cancel() -> void:
	_cancelled = true
	_http.cancel_request()


## The reply read (its JSON and picture decoded) on a worker thread, `done` told here.
func _on_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var read: Array = await _off_thread(_read_reply.bind(_provider, result, code, body))
	if not _cancelled:
		done.emit(read[0], read[1])


## [Image or null, error]: touches nothing shared, so a worker thread can run it.
static func _read_reply(provider: String, result: int, code: int, body: PackedByteArray) -> Array:
	if result != HTTPRequest.RESULT_SUCCESS:
		return [null, "No answer: check the connection"]
	var v: Variant = JSON.parse_string(body.get_string_from_utf8())
	var reply: Dictionary = v if v is Dictionary else {}
	if code != 200:
		var said: Variant = reply.get("error")
		return [null, "%s says: %s" % [COMPANY[provider], str(said.get("message", code)).left(200) if said is Dictionary else str(code)]]
	var data := ""
	var why := ""  # the service's own reason when no picture comes
	if provider == "openai":
		var items: Array = reply.get("data", [])
		if not items.is_empty():
			data = str(items[0].get("b64_json", ""))
	else:
		why = str(reply.get("promptFeedback", {}).get("blockReason", ""))
		for candidate: Dictionary in reply.get("candidates", []):
			if str(candidate.get("finishReason", "STOP")) != "STOP":
				why = str(candidate.get("finishReason"))
			for part: Dictionary in candidate.get("content", {}).get("parts", []):
				var inline: Dictionary = part.get("inlineData", part.get("inline_data", {}))
				if not inline.is_empty():
					data = str(inline.get("data", ""))
				elif part.has("text") and why == "":
					why = str(part["text"]).left(160)
	var bytes := Marshalls.base64_to_raw(data) if data != "" else PackedByteArray()
	var image := Image.new()
	var read := ERR_PARSE_ERROR
	if bytes.size() > 12 and bytes.slice(1, 4).get_string_from_ascii() == "PNG":
		read = image.load_png_from_buffer(bytes)
	elif bytes.size() > 12 and bytes[0] == 0xFF:
		read = image.load_jpg_from_buffer(bytes)
	elif bytes.size() > 12:
		read = image.load_webp_from_buffer(bytes)
	if read != OK:
		return [null, "%s sent no picture back%s" % [COMPANY[provider], (": " + why) if why != "" else ""]]
	image.convert(Image.FORMAT_RGBA8)
	return [image, ""]

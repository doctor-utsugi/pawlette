class_name Dav
extends RefCounted

## WebDAV requests (native `WebDav`, awaited per frame) and server passwords, kept
## encrypted in KEYS so they stay out of the settings file.

const DIR := "user://dav"
const KEYS := "user://dav/keys.cfg"
const SECRET := "user://dav/.secret"


## Runs `op` (see WebDav.start) without blocking the frame.
static func run(op: String, server: Dictionary, args: Array) -> Dictionary:
	if not ClassDB.class_exists("WebDav"):
		return {"ok": false, "status": 0, "error": "no native extension", "entries": [], "etag": ""}
	var id: int = WebDav.start(op, server.get("url", ""), server.get("user", ""), password_of(server),
			PackedStringArray(args.map(func(a: Variant) -> String: return str(a))))
	if id == 0:
		return {"ok": false, "status": 0, "error": "unknown request " + op, "entries": [], "etag": ""}
	var tree := Engine.get_main_loop() as SceneTree
	while not WebDav.done(id):
		await tree.process_frame
	return WebDav.take(id)


static func say(r: Dictionary) -> String:
	var status: int = r.get("status", 0)
	var low := String(r.get("error", "")).to_lower()
	if status == 401:
		return "Wrong user name or password"
	if status == 403:
		return "No access"
	if status == 404:
		return "Folder not found"
	if status in [301, 302, 307, 308, 405] or low == "not a webdav folder":
		return "Not a WebDAV address"
	if status == 507:
		return "Server full"
	if status >= 500:
		return "Server error %d" % status
	if "certificate" in low or "tls" in low:
		return "Untrusted certificate"
	if status == 0:
		return "Cannot reach the server"
	return "Error %d" % status


static func password_of(server: Dictionary) -> String:
	if server.has("password"):
		return server["password"]
	var keys := ConfigFile.new()
	if keys.load_encrypted_pass(KEYS, _secret()) != OK:
		return ""
	return keys.get_value("passwords", server.get("server", server.get("id", "")), "")  # a place names its server


static func keep_password(id: String, password: String) -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	var keys := ConfigFile.new()
	keys.load_encrypted_pass(KEYS, _secret())
	keys.set_value("passwords", id, password)
	keys.save_encrypted_pass(KEYS, _secret())


static func forget_password(id: String) -> void:
	var keys := ConfigFile.new()
	if keys.load_encrypted_pass(KEYS, _secret()) != OK or not keys.has_section_key("passwords", id):
		return
	keys.erase_section_key("passwords", id)
	keys.save_encrypted_pass(KEYS, _secret())


static func _secret() -> String:
	if FileAccess.file_exists(SECRET):
		return FileAccess.get_file_as_string(SECRET)
	DirAccess.make_dir_recursive_absolute(DIR)
	var made := Marshalls.raw_to_base64(Crypto.new().generate_random_bytes(32))
	var f := FileAccess.open(SECRET, FileAccess.WRITE)
	if f:
		f.store_string(made)
	return made


static func new_id() -> String:
	return Crypto.new().generate_random_bytes(6).hex_encode()


static func host_of(url: String) -> String:
	var rest := url.get_slice("://", 1) if "://" in url else url
	return rest.get_slice("/", 0)


## Adds https:// when no scheme was typed, and the trailing slash.
static func tidy_url(url: String) -> String:
	url = url.strip_edges()
	if url != "" and not "://" in url:
		url = "https://" + url
	return url if url.ends_with("/") else url + "/"

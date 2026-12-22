class_name Seafile
extends RefCounted

## Small previews from Seafile's own API, so a picture's card needs no download of the whole
## file. Other WebDAV servers, or a Seafile whose API refuses, get no preview.

static var _tokens := {}  # server id: API token, "" once the server has said no
static var _repos := {}  # server id: {library name: repo id}
static var _asking := {}  # server id: true while its token and libraries are fetched


static func may_try(dav: Dictionary) -> bool:
	return "/seafdav/" in String(dav.get("url", "")) and _tokens.get(_server(dav), "-") != ""


## Writes the preview of `rel` (inside the place) to `out`; false when there is none.
static func preview(dav: Dictionary, rel: String, size: int, out: String) -> bool:
	if not await _ready(dav):
		return false
	var sid := _server(dav)
	var full := (String(dav["root"]).trim_suffix("/") + "/" + rel).trim_prefix("/")
	var library := full.get_slice("/", 0)
	var repo: String = _repos[sid].get(library, "")
	if repo == "":
		return false
	var inner := "/" + full.substr(library.length() + 1)
	DirAccess.make_dir_recursive_absolute(out.get_base_dir())
	var r: Dictionary = await Dav.run("fetch", dav,
			["api2/repos/%s/thumbnail/?p=%s&size=%d" % [repo, inner.uri_encode(), size], _tokens[sid], out])
	if r["status"] == 401:  # the token went stale: a new one next time
		_tokens.erase(sid)
		_repos.erase(sid)
	return r["ok"]


static func _ready(dav: Dictionary) -> bool:
	var sid := _server(dav)
	var tree := Engine.get_main_loop() as SceneTree
	while _asking.has(sid):
		await tree.process_frame
	if _tokens.has(sid):
		return _tokens[sid] != "" and _repos.has(sid)
	_asking[sid] = true
	var got: Dictionary = await Dav.run("token", dav, [])
	var read: Variant = JSON.parse_string(String(got["body"])) if got["ok"] else null
	var token := String(read.get("token", "")) if read is Dictionary else ""
	if token != "":
		var listed: Dictionary = await Dav.run("fetch", dav, ["api2/repos/", token, ""])
		var repos: Variant = JSON.parse_string(String(listed["body"])) if listed["ok"] else null
		if repos is Array:
			var names := {}
			for r: Variant in repos:
				if r is Dictionary and not r.get("encrypted", false):
					names[String(r.get("name", ""))] = String(r.get("id", ""))
			_repos[sid] = names
	if token != "" and _repos.has(sid):
		_tokens[sid] = token
	elif got["status"] != 0:  # unreachable is worth another try; a refusal is not
		_tokens[sid] = ""
	_asking.erase(sid)
	return _tokens.get(sid, "") != ""


static func _server(dav: Dictionary) -> String:
	return String(dav.get("server", dav.get("id", "")))

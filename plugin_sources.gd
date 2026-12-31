class_name PluginSources
extends RefCounted

## The plugin repositories the user added, besides the app's own catalog. A repository holds
## one plugin (plugin.json at its root) or several (catalog.json).

const FILE := "user://plugin_sources.cfg"


## [{"url", "token"}], in the order they were added.
static func all() -> Array:
	var cfg := ConfigFile.new()
	if not Plugins.scripts_allowed() or cfg.load(FILE) != OK:
		return []
	var out := []
	for section in cfg.get_sections():
		var url := address(str(cfg.get_value(section, "url", "")))
		if url != "":
			out.append({"url": url, "token": str(cfg.get_value(section, "token", ""))})
	return out


static func _keep(list: Array) -> void:
	var cfg := ConfigFile.new()
	for i in list.size():
		cfg.set_value("source_%d" % i, "url", list[i]["url"])
		cfg.set_value("source_%d" % i, "token", list[i]["token"])
	cfg.save(FILE)


## Added, or its token changed if it was there.
static func add(url: String, token: String) -> void:
	var list := all().filter(func(s: Dictionary) -> bool: return s["url"] != url)
	list.append({"url": url, "token": token})
	_keep(list)


static func remove(url: String) -> void:
	_keep(all().filter(func(s: Dictionary) -> bool: return s["url"] != url))


## What was typed as a repository's https address, "" if it is not one.
static func address(typed: String) -> String:
	var s := typed.strip_edges().trim_suffix("/").trim_suffix(".git")
	if s != "" and not s.contains("://"):
		s = "https://" + s
	return s if RegEx.create_from_string("^https://[A-Za-z0-9.:-]+/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+$").search(s) != null else ""


## Where a file of the repository is read: GitHub's raw host, or the Gitea and Forgejo API.
static func file_url(url: String, path: String) -> String:
	var parts := url.trim_prefix("https://").split("/")
	if parts[0] == "github.com":
		return "https://raw.githubusercontent.com/%s/%s/HEAD/%s" % [parts[1], parts[2], path]
	return "https://%s/api/v1/repos/%s/%s/raw/%s" % [parts[0], parts[1], parts[2], path]


static func headers(source: Dictionary) -> PackedStringArray:
	return PackedStringArray(["Authorization: token " + source["token"]] if source["token"] != "" else [])


## A repository's plugin as a catalog entry, {} if it is not one. Its files are always read from
## the repository itself, so its token goes nowhere else.
static func entry(source: Dictionary, e: Variant, folder: String) -> Dictionary:
	if not (e is Dictionary and Plugins.safe_id(str(e.get("id", ""))) and e.get("engine") in Plugins.ENGINES and e.get("files") is Array):
		return {}
	var files := []
	var names := {}
	for f: Variant in e["files"]:
		var said: Dictionary = f if f is Dictionary else {}
		var file := str(said.get("name", "")) if f is Dictionary else str(f)
		if not Plugins.safe_file(file):
			return {}
		names[file] = true
		files.append({"name": file, "url": file_url(source["url"], (folder + file).uri_encode().replace("%2F", "/")),
				"size": int(said.get("size", 0)), "sha256": str(said.get("sha256", ""))})
	if not names.has("plugin.json"):
		files.append({"name": "plugin.json", "url": file_url(source["url"], folder + "plugin.json"), "size": 0, "sha256": ""})
	var out: Dictionary = e.duplicate()
	out.erase("preview")
	out["files"] = files
	out["source"] = source
	return out

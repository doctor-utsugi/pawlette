class_name Banners
extends RefCounted

## The artwork on the launch window: one of banners/banners.json each week, in the list's order.
## An entry is {"file", "title", "artist", "url", "license"}; with none, the built-in drawing.

const DIR := "res://banners/"
const LIST := DIR + "banners.json"
const FALLBACK := {"file": "default.svg"}


static func of_week() -> Dictionary:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(LIST)) if FileAccess.file_exists(LIST) else null
	var list: Array = (read if read is Array else []).filter(func(e: Variant) -> bool:
		return e is Dictionary and ResourceLoader.exists(DIR + String(e.get("file", "-"))))
	if list.is_empty():
		return FALLBACK
	@warning_ignore("integer_division")
	var week := (int(Time.get_unix_time_from_system()) + 3 * 86400) / (7 * 86400)  # weeks from Monday
	return list[week % list.size()]


static func picture(entry: Dictionary) -> Texture2D:
	return load(DIR + String(entry["file"]))


## "Title by Artist", or "" for an entry that credits nobody.
static func credit(entry: Dictionary) -> String:
	if String(entry.get("artist", "")) == "":
		return ""
	var title := String(entry.get("title", ""))
	return "%s by %s" % [title, entry["artist"]] if title != "" else "Art by %s" % entry["artist"]

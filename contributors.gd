class_name Contributors
extends RefCounted

## Who has put work into Pawlette, as GitHub lists its repository's contributors; the
## last list read is kept for the next time and for being offline.

const URL := "https://api.github.com/repos/doctor-utsugi/pawlette/contributors?per_page=100"
const CACHE := "user://contributors.json"
const NAMES := {"doctor-utsugi": "Doctor Utsugi"}  # logins shown by another name


static func known() -> PackedStringArray:
	var text := FileAccess.get_file_as_string(CACHE) if FileAccess.file_exists(CACHE) else ""
	var read: Variant = JSON.parse_string(text) if text.strip_edges() != "" else null
	var who := PackedStringArray()
	for login: Variant in (read if read is Array else []):
		who.append(NAMES.get(str(login), str(login)))
	return who if not who.is_empty() else PackedStringArray(["Doctor Utsugi"])


static func refresh(host: Node) -> void:
	var body := await Banners.fetch(host, URL, 1 << 20)
	var read: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	if not read is Array:
		return
	var logins: Array = read.filter(func(c: Variant) -> bool: return c is Dictionary and c.get("type") == "User") \
			.map(func(c: Dictionary) -> String: return str(c.get("login", "")))
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f and not logins.is_empty():
		f.store_string(JSON.stringify(logins))

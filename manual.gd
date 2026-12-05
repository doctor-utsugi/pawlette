class_name Manual
extends RefCounted

## The user manual, read from manual/*.md (a chapter a file). The manual window, the tool help
## and the website (tools/manual/build_web.py) all come from these files.

const DIR := "res://manual"

static var _chapters: Array = []


## [{id, title, icon, sections: [{id, title, blocks: [[kind, content]]}]}], the first section being the
## introduction. Kinds: "p" and "code" (String), "ul", "ol" (Array), "table" (rows), "img" ([path, caption]).
static func chapters() -> Array:
	if _chapters.is_empty():
		var files := Array(DirAccess.get_files_at(DIR))
		files.sort()
		for file: String in files:
			if file.ends_with(".md"):
				_chapters.append(_parse(file, FileAccess.get_file_as_string(DIR.path_join(file))))
	return _chapters


## [chapter index, section index] of a chapter's or section's id; [] if there is none.
static func find(anchor: String) -> Array:
	var all := chapters()
	for c in all.size():
		var sections: Array = all[c]["sections"]
		for s in sections.size():
			if sections[s]["id"] == anchor:
				return [c, s]
	return []


## Text with the markdown's marks taken out.
static func plain(text: String) -> String:
	return RegEx.create_from_string("\\[([^\\[\\]]+)\\]\\(#[a-z0-9-]+\\)").sub(text, "$1", true).replace("**", "")


## Inline markdown (bold, links to sections) as BBCode.
static func bbcode(text: String, link: Color) -> String:
	var links := RegEx.create_from_string("\\[([^\\[\\]]+)\\]\\(#([a-z0-9-]+)\\)")
	var out := ""
	var from := 0
	for m in links.search_all(text):
		out += text.substr(from, m.get_start() - from).replace("[", "[lb]")
		out += "[color=#%s][url=%s]%s[/url][/color]" % [link.to_html(false), m.get_string(2), m.get_string(1)]
		from = m.get_end()
	out += text.substr(from).replace("[", "[lb]")
	return RegEx.create_from_string("\\*\\*(.+?)\\*\\*").sub(out, "[b]$1[/b]", true)


## A section's words, plain, for searching.
static func words(section: Dictionary) -> String:
	var out: PackedStringArray = [section["title"]]
	for block: Array in section["blocks"]:
		if block[0] == "p" or block[0] == "code" or block[0] == "img":
			out.append(block[1][1] if block[0] == "img" else block[1])
		elif block[0] == "table":
			for row: PackedStringArray in block[1]:
				out.append(" ".join(row))
		else:
			out.append_array(PackedStringArray(block[1]))
	return plain("\n".join(out))


## A section's first paragraph, plain: the short help for what it describes.
static func first_paragraph(anchor: String) -> String:
	var at := find(anchor)
	if at.is_empty():
		return ""
	for block: Array in chapters()[at[0]]["sections"][at[1]]["blocks"]:
		if block[0] == "p":
			return plain(block[1])
	return ""


static func _parse(file: String, text: String) -> Dictionary:
	var id := file.get_basename()
	id = id.substr(id.find("-") + 1)
	var chapter := {"id": id, "title": id, "icon": "book-open", "sections": [{"id": id, "title": "", "blocks": []}]}
	var open := ""  # the block the next line may go on
	for line: String in text.split("\n"):
		var blocks: Array = chapter["sections"][-1]["blocks"]
		if line.begins_with("```"):
			if open != "code":
				blocks.append(["code", ""])
			open = "" if open == "code" else "code"
		elif open == "code":
			blocks[-1][1] += ("\n" if blocks[-1][1] != "" else "") + line
		elif line.strip_edges() == "":
			open = ""
		elif line.begins_with("<!-- icon:"):
			chapter["icon"] = line.trim_prefix("<!-- icon:").trim_suffix("-->").strip_edges()
		elif line.begins_with("# "):
			chapter["title"] = line.substr(2).strip_edges()
			chapter["sections"][0]["title"] = chapter["title"]
		elif line.begins_with("## "):
			var head := line.substr(3).strip_edges()
			var at := head.find(" {#")
			chapter["sections"].append({"id": head.substr(at + 3).trim_suffix("}"), "title": head.substr(0, at), "blocks": []})
			open = ""
		elif line.begins_with("!["):  # ![caption](img/name.png), on a line of its own
			var at := line.find("](")
			blocks.append(["img", [DIR.path_join(line.substr(at + 2).trim_suffix(")")), line.substr(2, at - 2)]])
			open = ""
		elif line.begins_with("|"):
			if line.begins_with("|---"):
				continue
			var row := PackedStringArray()
			for cell in line.trim_prefix("|").trim_suffix("|").split("|"):
				row.append(cell.strip_edges())
			if open != "table":
				blocks.append(["table", []])
				open = "table"
			blocks[-1][1].append(row)
		else:
			var kind := "p"
			var item := line.strip_edges()
			if item.begins_with("- "):
				kind = "ul"
				item = item.substr(2)
			elif RegEx.create_from_string("^\\d+\\. ").search(item):
				kind = "ol"
				item = item.substr(item.find(" ") + 1)
			if kind == "p":
				if open == "p":
					blocks[-1][1] += " " + item
				else:
					blocks.append(["p", item])
			else:
				if open != kind:
					blocks.append([kind, []])
				blocks[-1][1].append(item)
			open = kind
	return chapter

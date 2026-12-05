class_name ToolHelp
extends RefCounted

## Each tool's name and short help, taken from the manual's section on it (manual/04-tools.md).

## The sections' ids after "tool-", in main.gd's Tool order.
const IDS := ["pen", "object", "eraser", "fill", "frame", "ruler", "figure", "text", "balloon", "blur", "smudge", "selection", "mix", "liquify", "stamp"]


## [title, text] for tool `which`.
static func of(which: int) -> Array:
	var at := Manual.find("tool-" + IDS[which]) if which >= 0 and which < IDS.size() else []
	if at.is_empty():
		return ["Tool", ""]
	return [Manual.chapters()[at[0]]["sections"][at[1]]["title"], Manual.first_paragraph("tool-" + IDS[which])]

class_name PickedFile

## What a picked file is called: Android's picker may hand over a content:// URI that only
## numbers it, with neither name nor extension.

static var _told := {}  # asked of Android once per file: a sort by name asks many times


static func name_of(path: String) -> String:
	if OS.get_name() == "Android" and path.begins_with("content://"):
		if not _told.has(path):
			var tool: JavaClass = JavaClassWrapper.wrap("com.godot.game.FileTool")
			_told[path] = str(tool.displayName(path)) if tool else ""
		if _told[path] != "":
			return _told[path]
	return path.uri_decode().get_file()


static func ext_of(path: String) -> String:
	return name_of(path).get_extension().to_lower()


## A path plain file access opens: a copy of the picked file under user:// when it is a URI.
static func local(path: String) -> String:
	if not path.begins_with("content://"):
		return path
	var copy := "user://picked." + ext_of(path)
	var f := FileAccess.open(copy, FileAccess.WRITE)
	if f == null:
		return path
	f.store_buffer(FileAccess.get_file_as_bytes(path))
	f.close()
	return copy

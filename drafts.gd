class_name Drafts
extends RefCounted

## Changes not saved yet, kept apart from the drawing's file so that closing the app loses
## nothing and writes nothing the user did not ask for.

const DIR := "user://unsaved"


## Where the draft of the drawing at `path` goes; the same extension, so the same format.
static func of(path: String) -> String:
	return DIR.path_join(path.get_file())


static func has(path: String) -> bool:
	return path != "" and FileAccess.file_exists(of(path))


static func drop(path: String) -> void:
	if has(path):
		DirAccess.remove_absolute(of(path))


## The draft becomes the drawing.
static func commit(path: String) -> Error:
	return DirAccess.rename_absolute(of(path), path)


static func move(from: String, to: String) -> void:
	if has(from):
		DirAccess.rename_absolute(of(from), of(to))

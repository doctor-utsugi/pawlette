class_name Drafts
extends RefCounted

## Changes not saved yet, kept apart from the drawing's file so that closing the app loses
## nothing and writes nothing the user did not ask for.

const DIR := "user://unsaved"


## Where the draft of the drawing at `path` goes; the same extension, so the same format.
## A file opened from outside the gallery is told from others of its name by its path.
static func of(path: String) -> String:
	var mark := "" if path.get_base_dir() == "user://drawings" else "%08x " % path.hash()  # names repeat across folders
	return DIR.path_join(mark + path.get_file())


static func has(path: String) -> bool:
	return path != "" and FileAccess.file_exists(of(path))


static func drop(path: String) -> void:
	if has(path):
		DirAccess.remove_absolute(of(path))


## The draft becomes the drawing.
static func commit(path: String) -> Error:
	if DirAccess.rename_absolute(of(path), path) == OK:
		return OK
	var err := DirAccess.copy_absolute(of(path), path)  # another disk: a rename does not cross
	if err == OK:
		drop(path)
	return err


static func move(from: String, to: String) -> void:
	if has(from):
		DirAccess.rename_absolute(of(from), of(to))

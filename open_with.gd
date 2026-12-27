class_name OpenWith
extends RefCounted

## A file opened from the desktop's file manager ("Open with Pawlette"): its path comes on the
## command line. With Pawlette already running, the path is left for that window, which picks
## it up a moment later, and the new launch quits.

const PID := "user://instance.pid"  # the running window's process, rewritten every couple of seconds
const ALIVE_S := 6  # a PID file older than this was left by a window that is gone
const REQUEST := "user://open_request.txt"  # paths left for it, one a line
const KINDS := ["paw", "can", "dgc", "psd", "clip", "ora", "png", "jpg", "jpeg", "webp", "moo"]  # what Pawlette opens (main.OPENABLE)


## The file named on the command line, if any (desktop only).
static func path_given() -> String:
	if OS.has_feature("mobile"):
		return ""
	for a in OS.get_cmdline_args():
		if a.get_extension().to_lower() in KINDS and FileAccess.file_exists(a):
			return a if a.is_absolute_path() else OS.get_environment("PWD").path_join(a)
	return ""


## Leaves the given file for a Pawlette already running; true when it took it.
static func hand_to_running() -> bool:
	var path := path_given()
	if path == "" or not FileAccess.file_exists(PID):
		return false
	# Liveness by the file's age: OS.is_process_running only sees this process's own children.
	var pid := FileAccess.get_file_as_string(PID).strip_edges().to_int()
	if pid <= 0 or pid == OS.get_process_id() or Time.get_unix_time_from_system() - FileAccess.get_modified_time(PID) > ALIVE_S:
		return false
	if DirAccess.dir_exists_absolute("/proc/self") and not DirAccess.dir_exists_absolute("/proc/%d" % pid):
		return false  # Linux can tell at once: a window closed (or crashed) a moment ago
	var f := FileAccess.open(REQUEST, FileAccess.READ_WRITE if FileAccess.file_exists(REQUEST) else FileAccess.WRITE)
	if f == null:
		return false
	f.seek_end()
	f.store_line(path)
	return true


## This window is the one later launches hand their files to.
static func claim() -> void:
	beat()
	DirAccess.remove_absolute(REQUEST)  # a stale one, from a window that is gone


## The window is closing: no later launch hands it a file.
static func release() -> void:
	if FileAccess.file_exists(PID) and FileAccess.get_file_as_string(PID).strip_edges().to_int() == OS.get_process_id():
		DirAccess.remove_absolute(PID)


static var _beat_at := 0


## Still here: the PID file rewritten, every couple of seconds.
static func beat() -> void:
	if Time.get_ticks_msec() - _beat_at < 2000 and _beat_at > 0:
		return
	_beat_at = Time.get_ticks_msec()
	var f := FileAccess.open(PID, FileAccess.WRITE)
	if f:
		f.store_string(str(OS.get_process_id()))


## The paths left by later launches since the last look, taken.
static func take_requests() -> PackedStringArray:
	if not FileAccess.file_exists(REQUEST):
		return PackedStringArray()
	var lines := FileAccess.get_file_as_string(REQUEST).strip_edges().split("\n", false)
	DirAccess.remove_absolute(REQUEST)
	return lines

class_name MoodboardHost
extends Node

## The moodboard, in the canvas's place or in a window of its own on a desktop: shows and hides it,
## finds or creates the drawing's board, saves it when it goes quiet, answers its menus.

const SAVE_IDLE := 2.0
const SNAPSHOT_MAX := 2048
const RECENT := 5
const PICTURES := ["png", "jpg", "jpeg", "webp"]

var main: Control  # main.gd
var stage: Control  # in the canvas's place: the board and, while switching, a picture of the canvas
var view: MoodboardView
var shot: TextureRect
var on := false  # in the canvas's place
var win: Window
var lone := false  # shown without belonging to the drawing on screen ("Just look", or no drawing open)

var _press_ms := -1
var _press_action := ""
var _press_opened := false  # this press brought the board up: let go after a long hold, it goes again
var _press_from := Rect2()
var _tween: Tween
var _save_timer: Timer
var _task := -1
var _dirty := false
var _hidden: Array = []  # [node, was visible] put away while the board shows
var _undo_mark := -1  # the drawing's history length when the board came up
var _canvas_picture: Image
var _seen_link := {}  # the drawing's link the window last answered to
var _for_board := false  # the next material tapped goes to the board in its window


func setup(m: Control) -> void:
	main = m
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = SAVE_IDLE
	_save_timer.timeout.connect(save)
	add_child(_save_timer)


func _build() -> void:
	if stage:
		return
	stage = Control.new()
	stage.clip_contents = true
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.visible = false
	stage.set_meta("ui_name", "Moodboard")
	main.add_child(stage)
	shot = TextureRect.new()
	shot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	shot.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shot.stretch_mode = TextureRect.STRETCH_SCALE
	shot.visible = false
	stage.add_child(shot)
	view = MoodboardView.new()
	view.build(main.ui_scale)
	stage.add_child(view)
	view.changed.connect(_on_changed)
	view.colour_picked.connect(func(c: Color) -> void:
		main._pick_color(c)
		main._hint("Colour taken from the moodboard"))
	view.board_menu_requested.connect(board_menu)
	view.import_menu_requested.connect(import_menu)
	view.item_menu_requested.connect(item_menu)
	view.key_pressed.connect(_window_key)
	view.snapshot_requested.connect(snapshot)
	view.window_requested.connect(change_place)
	view.find_requested.connect(find_board)
	view.start_new_requested.connect(func() -> void:
		main._set_moodboard_link({})
		_show_for_drawing())


## Over the canvas area in the studio; the whole window in compact, where the page shows under
## the floating bars.
func rect() -> Rect2:
	if main.compact and main.compact.visible:
		return main.get_viewport_rect()
	return main.canvas_rect


func layout() -> void:
	if stage == null or not on:
		return
	var r := rect()
	stage.position = r.position
	stage.size = r.size
	for c: Control in [view, shot]:
		c.position = Vector2.ZERO
		c.size = r.size
	var room := Rect2(main.canvas_rect.position - r.position, main.canvas_rect.size)
	if main.compact and main.compact.visible:
		var top: float = main.compact.top_right.position.y + main.compact.top_right.size.y
		room = Rect2(0.0, top, r.size.x, r.size.y - top)
	view.set_room(room)


func covers(p: Vector2) -> bool:
	return on and stage != null and Rect2(stage.global_position, stage.size).has_point(p)


func _restack() -> void:
	var top: int = main.view.get_index()
	for n: Node in [main.page_rulers, main.no_drawing_view, main.cursor]:
		if n and n.get_parent() == main:
			top = maxi(top, n.get_index())
	main.move_child(stage, top if stage.get_index() <= top else top + 1)


# --- Pressing the button or key -----------------------------------------------------------

## A press of the Moodboard button or key; `from` is the button, for the effect to grow from.
func press(action: String, from := Rect2()) -> void:
	_press_ms = Time.get_ticks_msec()
	_press_action = action
	_press_from = from
	_press_opened = false
	match action:
		"moodboard":
			if showing():
				hide_board(from)
			else:
				_press_opened = true
				show_board(from)
		"moodboard_peek":
			if not showing():
				_press_opened = true
				show_board(from)
		_:
			switch(from)


func release() -> void:
	if _press_ms < 0:
		return
	var held := (Time.get_ticks_msec() - _press_ms) / 1000.0 >= float(main.settings.get_value("interface", "moodboard_hold"))
	if _press_opened and showing() and (held or _press_action == "moodboard_peek"):
		hide_board(_press_from)
	_press_ms = -1


func switch(from := Rect2()) -> void:
	if showing():
		hide_board(from)
	else:
		show_board(from)


## Where a key's switch grows from: the canvas's top right corner.
func _key_spot() -> Rect2:
	var r: Rect2 = main.canvas_rect
	return Rect2(Vector2(r.end.x - 40.0 * main.ui_scale, r.position.y + 40.0 * main.ui_scale), Vector2.ZERO)


# --- Showing and hiding --------------------------------------------------------------------

func show_board(from := Rect2(), animate := true) -> void:
	if on or main.modal:
		return
	_build()
	if not lone:
		_show_for_drawing()
	if can_window() and main.settings.get_value("interface", "moodboard_window"):
		_open_window()
		return
	var came_home := view.get_parent() != stage
	if came_home:
		view.reparent(stage, false)
	view.set_window(can_window(), false)
	_canvas_picture = _capture()
	on = true
	_undo_mark = main.undo_stack.size()
	main._fast_off()
	for n: CanvasItem in [main.page_rulers, main.fast_bar]:
		if n and n.visible:
			_hidden.append(n)
			n.visible = false
	_restack()
	stage.visible = true
	layout()
	if main.compact and main.compact.visible:
		main.compact.layout(main.size)
		main._layout()
	if came_home:
		view.fit()
	view.fit_if_new()
	print("PENMOODBOARD shown items=%d lone=%s" % [view.board.items.size() if view.board else 0, lone])
	_play(true, from if from.size != Vector2.ZERO or from.position != Vector2.ZERO else _key_spot(), animate)


func hide_board(to := Rect2(), animate := true) -> void:
	if apart():
		_close_window()
		return
	if not on:
		return
	on = false
	_press_ms = -1
	save()
	var changed: bool = main.undo_stack.size() != _undo_mark
	if changed or _canvas_picture == null:
		animate = false  # the canvas under it is not the one pictured: no picture to play its part
	_play(false, to if to.size != Vector2.ZERO or to.position != Vector2.ZERO else _key_spot(), animate)
	for n: CanvasItem in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	if main.fast_bar and main.fast_bar.visible:
		main.fast_bar.refresh(main.canvas_rect)
	if main.compact and main.compact.visible:
		main.compact.layout(main.size)
	main._layout()
	lone = false
	print("PENMOODBOARD hidden")


## The board put away at once, saved: the drawing on screen is about to change. One in its own
## window stays, and turns to the new drawing's board (_process).
func leave() -> void:
	if on:
		hide_board(Rect2(), false)
	save()


# --- In a window of its own --------------------------------------------------------------------

func can_window() -> bool:
	return main.desktop and DisplayServer.has_feature(DisplayServer.FEATURE_SUBWINDOWS)


func apart() -> bool:
	return win != null and win.visible


func showing() -> bool:
	return on or apart()


## From the canvas's place to its own window, or back; the Moodboard button opens it there from then on.
func change_place() -> void:
	var stays: bool = lone or main.no_drawing
	main.settings.set_value("interface", "moodboard_window", not apart())
	hide_board(Rect2(), false)
	lone = stays
	show_board()


func _open_window() -> void:
	if win == null:
		win = Window.new()
		win.visible = false
		win.force_native = true  # Godot refuses it on a visible window
		win.transient = true  # over Pawlette's own window, wherever it is put
		win.close_requested.connect(hide_board)
		win.size_changed.connect(_fill_window)
		win.files_dropped.connect(drop)
		win.focus_exited.connect(func() -> void: PickPanel.close_all(get_tree()))
		win.window_input.connect(_window_touch)
		main.add_child(win)
	var moved := view.get_parent() != win
	if moved:
		view.reparent(win, false)
		view.position = Vector2.ZERO
		view.scale = Vector2.ONE
		view.modulate.a = 1.0
		view.visible = true
	view.set_window(true, true)
	if not win.visible:
		_place_window()
		win.show()
	_fill_window()
	if moved:
		view.fit()
	view.fit_if_new()
	_seen_link = main.moodboard_link.duplicate()
	print("PENMOODBOARD window items=%d lone=%s" % [view.board.items.size() if view.board else 0, lone])


## Where it was last, if that is still on a screen; the middle of Pawlette's window otherwise. Always
## given: left to the system, Godot does not learn on X11 where it went, and that is kept for next time.
func _place_window() -> void:
	win.min_size = Vector2i(ceili(view.least_width()), roundi(320.0 * main.ui_scale))
	win.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	var last: Array = main.settings.get_value("interface", "moodboard_rect")
	if last.size() == 4:
		var r := Rect2i(int(last[0]), int(last[1]), int(last[2]), int(last[3]))
		for k in DisplayServer.get_screen_count():
			if DisplayServer.screen_get_usable_rect(k).has_point(r.position + Vector2i(r.size.x / 2, 20)):
				win.position = r.position
				win.size = r.size
				return
	var home: Window = main.get_window()
	win.size = Vector2i((Vector2(900, 640) * main.ui_scale).min(Vector2(DisplayServer.screen_get_usable_rect(home.current_screen).size) * 0.8))
	win.position = home.position + (home.size - win.size) / 2


func _keep_place() -> void:
	if apart() and win.mode == Window.MODE_WINDOWED:
		main.settings.set_value("interface", "moodboard_rect", [win.position.x, win.position.y, win.size.x, win.size.y])


func _fill_window() -> void:
	if view.get_parent() == win:
		view.size = win.size
		view.set_room(Rect2())


func _close_window() -> void:
	_press_ms = -1
	_keep_place()
	if main.modal and win.is_ancestor_of(main.modal):
		main.modal.close()  # a hidden dialog would hold the whole app
	view.finish_note()
	save()
	win.hide()
	lone = false
	_for_board = false
	print("PENMOODBOARD window closed")


## The window follows the drawing on screen, and goes with the desktop layout.
func _process(_delta: float) -> void:
	if not apart():
		return
	if not can_window():
		_close_window()
		return
	var title := (view.board.title + " - Moodboard") if view.board and view.board.title != "" else "Moodboard"
	if win.title != title:
		win.title = title
	if main.moodboard_link == _seen_link:
		return
	_seen_link = main.moodboard_link.duplicate()
	if view.board and view.board.id == _seen_link.get("id", ""):
		return  # the board on show was just linked, its file maybe not written yet
	view.finish_note()
	save_now()
	lone = false
	_show_for_drawing()


func _window_touch(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		view.finger(PenSample.DOWN if e.pressed else PenSample.UP, e.index, e.position)
	elif e is InputEventScreenDrag:
		view.finger(PenSample.MOVE, e.index, e.position)


func _window_key(e: InputEventKey) -> void:
	if not apart() or e.echo:
		return
	view.get_viewport().set_input_as_handled()
	if not e.pressed:
		if e.keycode == main._moodboard_key:
			main._moodboard_key = KEY_NONE
			release()
		return
	if e.keycode == KEY_ESCAPE:
		if main.modal:
			main.modal.close()
		else:
			hide_board()
		return
	if main.modal:
		return
	match main._next_bound(e.as_text_keycode()):
		"undo": view.undo()
		"redo": view.redo()
		"paste", "paste_image": paste()
		"moodboard": press("moodboard")
		"moodboard_switch": switch()


## Whose window the board's menus open in.
func _by() -> Control:
	return view if apart() else main


func _capture() -> Image:
	var img: Image = main.get_viewport().get_texture().get_image()
	if img == null:
		return null
	var r := Rect2i(rect()).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	return img.get_region(r) if r.has_area() else null


func _play(showing: bool, spot: Rect2, animate: bool) -> void:
	if _tween:
		_tween.kill()
	var size := stage.size
	for c: Control in [view, shot]:
		c.position = Vector2.ZERO
		c.rotation = 0.0
		c.scale = Vector2.ONE
		c.modulate.a = 1.0
		c.pivot_offset = size * 0.5
	if _canvas_picture:
		shot.texture = ImageTexture.create_from_image(_canvas_picture)
	var effect: String = main.settings.get_value("interface", "moodboard_effect")
	var seconds := float(main.settings.get_value("interface", "moodboard_time"))
	if not animate or seconds <= 0.0 or not main.settings.get_value("interface", "animations") or shot.texture == null:
		shot.visible = false
		view.visible = showing
		stage.visible = showing
		return
	stage.visible = true
	shot.visible = true
	view.visible = true
	var incoming: Control = view if showing else shot
	var outgoing: Control = shot if showing else view
	stage.move_child(incoming, -1)  # the one arriving is drawn over
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_parallel(true)
	_tween.set_speed_scale(0.4 / seconds)  # the times below are for an effect of 0.4 s
	match effect:
		"cards":
			var dx := size.x * 0.09 * (1.0 if showing else -1.0)
			outgoing.pivot_offset = size * 0.5
			incoming.position = Vector2(dx, 0)
			incoming.rotation = deg_to_rad(3.0 if showing else -3.0)
			incoming.scale = Vector2(0.86, 0.86)
			incoming.modulate.a = 0.0
			_tween.tween_property(outgoing, "position", Vector2(-dx, 0), 0.38)
			_tween.tween_property(outgoing, "rotation", deg_to_rad(-3.0 if showing else 3.0), 0.38)
			_tween.tween_property(outgoing, "scale", Vector2(0.84, 0.84), 0.38)
			_tween.tween_property(outgoing, "modulate:a", 0.0, 0.3)
			_tween.tween_property(incoming, "position", Vector2.ZERO, 0.38)
			_tween.tween_property(incoming, "rotation", 0.0, 0.38)
			_tween.tween_property(incoming, "scale", Vector2.ONE, 0.38)
			_tween.tween_property(incoming, "modulate:a", 1.0, 0.25)
		"flip":
			incoming.scale = Vector2(0.0, 0.96)
			_tween.set_parallel(false)
			_tween.tween_property(outgoing, "scale", Vector2(0.0, 0.96), 0.28).set_ease(Tween.EASE_IN)
			_tween.tween_property(incoming, "scale", Vector2.ONE, 0.28)
		_:  # grows from the button
			var p := spot.get_center() - stage.global_position
			var growing: Control = view
			var behind: Control = shot
			growing.pivot_offset = p
			behind.pivot_offset = size * 0.5
			stage.move_child(view, -1)
			if showing:
				view.scale = Vector2(0.05, 0.05)
				view.modulate.a = 0.0
				_tween.tween_property(view, "scale", Vector2.ONE, 0.42)
				_tween.tween_property(view, "modulate:a", 1.0, 0.25)
				_tween.tween_property(shot, "scale", Vector2(0.92, 0.92), 0.3)
				_tween.tween_property(shot, "modulate:a", 0.0, 0.3)
			else:
				shot.scale = Vector2(0.92, 0.92)
				shot.modulate.a = 0.0
				_tween.tween_property(view, "scale", Vector2(0.05, 0.05), 0.42).set_ease(Tween.EASE_IN_OUT)
				_tween.tween_property(view, "modulate:a", 0.0, 0.3).set_delay(0.12)
				_tween.tween_property(shot, "scale", Vector2.ONE, 0.36)
				_tween.tween_property(shot, "modulate:a", 1.0, 0.3)
	_tween.chain().tween_callback(func() -> void:
		shot.visible = false
		view.scale = Vector2.ONE
		view.modulate.a = 1.0
		view.position = Vector2.ZERO
		view.rotation = 0.0
		view.visible = showing
		stage.visible = showing)


# --- The drawing's board ---------------------------------------------------------------------

## Shows the board the drawing links to: found, missing, or none yet (an empty board).
func _show_for_drawing() -> void:
	_build()
	var link: Dictionary = main.moodboard_link
	if link.is_empty():
		if view.board == null or view.board.path != "" or not view.board.items.is_empty():
			view.show_board(null)
		return
	var p := find(link)
	if p == "":
		view.show_missing(str(link.get("path", "")).get_file().get_basename())
		return
	if view.board and view.board.path == p:
		return
	var mb := Moodboard.read(p)
	if mb == null:
		view.show_missing(p.get_file().get_basename())
		return
	view.show_board(mb)
	view.set_status("saved")
	_remember(p)
	if _relative(p) != link.get("path", ""):
		main._set_moodboard_link({"path": _relative(p), "id": mb.id})  # it moved: the link follows


## The file a link points at: its path (beside the drawing when relative), else a board with
## the same id in the drawing's folder, the drawings folder and the recent ones. "" when none.
func find(link: Dictionary) -> String:
	var id := str(link.get("id", ""))
	var given := str(link.get("path", ""))
	var p := given if given.is_absolute_path() else _folder().path_join(given)
	if given != "" and FileAccess.file_exists(p) and (id == "" or Moodboard.read_id(p) == id):
		return p
	if id == "":
		return ""
	var places: Array = []
	for dir: String in [_folder(), "user://drawings"]:
		var d := DirAccess.open(dir)
		if d == null:
			continue
		for f: String in d.get_files():
			if Moodboard.is_board(f):
				places.append(dir.path_join(f))
	places.append_array(main.settings.get_value("files", "recent_boards"))
	for q: String in places:
		if FileAccess.file_exists(q) and Moodboard.read_id(q) == id:
			return q
	return ""


func _folder() -> String:
	var p: String = main.doc_path
	return p.get_base_dir() if p != "" and not p.begins_with("content://") else main._save_dir()


func _relative(p: String) -> String:
	return p.get_file() if p.get_base_dir() == _folder() else p


func _remember(p: String) -> void:
	var list: Array = main.settings.get_value("files", "recent_boards").duplicate()
	list.erase(p)
	list.push_front(p)
	list.resize(mini(list.size(), RECENT))
	main.settings.set_value("files", "recent_boards", list)


## A new board's file: beside the drawing, with its name.
func _new_path() -> String:
	var base: String = main.doc_path.get_file().get_basename() if main.doc_path != "" and not main.doc_path.begins_with("content://") else "Moodboard"
	var p := _folder().path_join(base + "." + Moodboard.EXT)
	var n := 2
	while FileAccess.file_exists(p):
		p = _folder().path_join("%s %d.%s" % [base, n, Moodboard.EXT])
		n += 1
	return p


func _on_changed() -> void:
	var mb := view.board
	if mb == null:
		return
	if mb.path == "":
		mb.path = _new_path()
		if mb.title == "":
			mb.title = mb.path.get_file().get_basename()
		view.show_name(mb.title)
		_remember(mb.path)
		if not lone and not main.no_drawing:
			main._set_moodboard_link({"path": _relative(mb.path), "id": mb.id})
		print("PENMOODBOARD created path=%s" % mb.path)
	_dirty = true
	view.set_status("saving")
	_save_timer.start()


# --- Saving ----------------------------------------------------------------------------------

## Writes a changed board, on a worker thread; waits for one under way first.
func save() -> void:
	_save_timer.stop()
	_wait()
	if not _dirty or view == null or view.board == null or view.board.path == "":
		return
	_dirty = false
	var pack := view.board.packed()
	var p := view.board.path
	_task = WorkerThreadPool.add_task(func() -> void:
		var err := Moodboard.write(p, pack)
		(func() -> void:
			if view:
				view.set_status("saved" if err == OK else "could not save")
			print("PENMOODBOARD saved path=%s err=%d" % [p, err])).call_deferred())


## Waits for a save under way: before quitting, and before another starts.
func _wait() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Everything written before the app goes.
func save_now() -> void:
	_keep_place()
	save()
	_wait()


# --- Opening a board file --------------------------------------------------------------------

## Android's picked file (content://) cannot be read as a zip or written back: a copy beside the
## drawing, kept and saved to from then on. Any other path as it is.
func real_file(p: String) -> String:
	if not p.begins_with("content://"):
		return p
	var to := _new_path()
	DirAccess.copy_absolute(p, to)
	return to


## A zip holding board.json. A picked content:// file is looked at through a scratch copy.
static func looks_like(p: String) -> bool:
	var probe := p
	if p.begins_with("content://"):
		probe = "user://moodboard_probe.zip"
		if DirAccess.copy_absolute(p, probe) != OK:
			return false
	var zip := ZIPReader.new()
	var ok := zip.open(probe) == OK and zip.file_exists("board.json")
	zip.close()
	if probe != p:
		DirAccess.remove_absolute(probe)
	return ok


## A .moo opened from outside (double click, a drop, Open file...).
func open_path(p: String) -> void:
	p = real_file(p)
	var mb := Moodboard.read(p)
	if mb == null:
		main._toast("That moodboard could not be read", "triangle-alert")
		return
	_remember(p)
	if main.no_drawing:
		_show_lone(mb)
		return
	if main.moodboard_link.is_empty() or find(main.moodboard_link) == p:
		_use(mb)
		return
	PickPanel.ask(_by(), "\"%s\"\nThis drawing has another moodboard." % mb.title, ["Use it for this drawing", "Just look"], -1,
			func(k: int) -> void:
				if k == 0:
					_use(mb)
				else:
					_show_lone(mb))


func _use(mb: Moodboard) -> void:
	leave()
	main._set_moodboard_link({"path": _relative(mb.path), "id": mb.id})
	_build()
	view.show_board(mb)
	view.set_status("saved")
	show_board()


func _show_lone(mb: Moodboard) -> void:
	leave()
	_build()
	lone = true
	view.show_board(mb)
	view.set_status("just looking" if not main.no_drawing else "saved")
	show_board()


func _pick_board(title: String, then: Callable) -> void:
	main._pick_file(title, PackedStringArray(["*.moo"]), func(p: String) -> void:
		p = real_file(p)
		if not looks_like(p):
			main._toast("That is not a moodboard", "triangle-alert")
			return
		then.call(p))


func find_board() -> void:
	_pick_board("Find the moodboard", func(p: String) -> void:
		var mb := Moodboard.read(p)
		if mb:
			_use(mb))


# --- Menus -----------------------------------------------------------------------------------

func board_menu(_from: Control = null) -> void:
	var labels := ["New moodboard", "Open moodboard..."]
	var acts := ["new", "open"]
	var recent: Array = main.settings.get_value("files", "recent_boards").filter(func(p: String) -> bool:
		return FileAccess.file_exists(p) and (view.board == null or p != view.board.path))
	for p: String in recent:
		labels.append("Recent: " + p.get_file().get_basename())
		acts.append("recent:" + p)
	if view.board and view.board.path != "":
		labels.append_array(["Rename...", "Save a copy as..."])
		acts.append_array(["rename", "copy"])
		if not OS.has_feature("mobile"):
			labels.append("Show in folder")
			acts.append("folder")
	if can_window():
		labels.append("Back in the canvas's place" if apart() else "In its own window")
		acts.append("window")
	if not main.no_drawing:
		labels.append("Use another for this drawing...")
		acts.append("another")
		if not main.moodboard_link.is_empty():
			labels.append("Unlink from this drawing")
			acts.append("unlink")
	PickPanel.ask(_by(), view.board.title if view.board and view.board.title != "" else "Moodboard", labels, -1,
			func(k: int) -> void: run(acts[k]), true)


## A board command, from its menu or the app's menus.
func run(act: String) -> void:
	if act.begins_with("recent:"):
		open_path(act.trim_prefix("recent:"))
		return
	match act:
		"new":
			if main.no_drawing:
				_build()
				lone = true
				view.show_board(null)
				if not showing():
					show_board()
				return
			leave()
			main._set_moodboard_link({})
			_build()
			view.show_board(null)
			show_board()
		"window":
			change_place()
		"open":
			_pick_board("Open a moodboard", open_path)
		"another":
			_pick_board("A moodboard for this drawing", func(p: String) -> void:
				var mb := Moodboard.read(p)
				if mb:
					_remember(p)
					_use(mb))
		"unlink":
			leave()
			main._set_moodboard_link({})
			if view:
				view.show_board(null)
			main._toast("The moodboard is no longer linked to this drawing", "link")
		"rename":
			_rename()
		"copy":
			_save_copy()
		"folder":
			OS.shell_show_in_file_manager(ProjectSettings.globalize_path(view.board.path))


func _rename() -> void:
	var panel := RenamePanel.new()
	main.modal = panel
	(win if apart() else main).add_child(panel)
	panel.closed.connect(main._on_modal_closed)
	panel.name_chosen.connect(func(title: String) -> void:
		title = title.strip_edges().validate_filename()
		var mb := view.board
		if title == "" or mb == null:
			return
		save_now()
		var to := mb.path.get_base_dir().path_join(title + "." + Moodboard.EXT)
		if to != mb.path:
			if FileAccess.file_exists(to):
				main._toast("A moodboard by that name is already there", "triangle-alert")
				return
			if DirAccess.rename_absolute(mb.path, to) != OK:
				main._toast("The moodboard could not be renamed", "triangle-alert")
				return
			var list: Array = main.settings.get_value("files", "recent_boards").duplicate()
			list.erase(mb.path)
			main.settings.set_value("files", "recent_boards", list)
			mb.path = to
			_remember(to)
			if not lone and not main.no_drawing and main.moodboard_link.get("id", "") == mb.id:
				main._set_moodboard_link({"path": _relative(to), "id": mb.id})
		mb.title = title
		view.show_name(title)
		_dirty = true
		save())
	panel.open(view.board.title, main.ui_scale, "Rename the moodboard")


func _save_copy() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		return
	save_now()
	var mb := view.board
	DisplayServer.file_dialog_show("Save a copy of the moodboard", mb.path.get_base_dir(), mb.title + " copy.moo", false,
			DisplayServer.FILE_DIALOG_MODE_SAVE_FILE, PackedStringArray(["*.moo"]),
			func(ok: bool, paths: PackedStringArray, _f: int) -> void:
				if not ok or paths.is_empty():
					return
				var to := paths[0] if paths[0].get_extension().to_lower() == Moodboard.EXT else paths[0] + ".moo"
				var pack := mb.packed()
				pack["id"] = Moodboard.new_id()  # a copy is a board of its own: links find the original
				pack["title"] = to.get_file().get_basename()
				if Moodboard.write(to, pack) == OK:
					_remember(to)
					main._toast("Copy saved", "copy")
				else:
					main._toast("The copy could not be saved", "triangle-alert"))


func import_menu(_from: Control = null) -> void:
	var labels := ["Pictures from a file...", "Paste", "From materials..."]
	var chosen := func(k: int) -> void:
		match k:
			0: _import_files()
			1: paste()
			2:
				main._open_materials()
				_for_board = apart()
				main._hint("Tap a picture in the materials to put it on the board")
	PickPanel.ask(_by(), "Put on the moodboard", labels, -1, chosen, true)


func _import_files() -> void:
	if not DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		return
	DisplayServer.file_dialog_show("Pictures for the moodboard", "", "", false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILES,
			PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp"]),
			func(ok: bool, paths: PackedStringArray, _f: int) -> void:
				if ok and not paths.is_empty():
					add_files(paths))


func item_menu(item_id: String, _at: Vector2) -> void:
	var it := view.board.item(item_id)
	if it.is_empty():
		return
	var labels: Array = []
	var acts: Array = []
	if it["kind"] in ["picture", "snapshot"]:
		labels.append_array(["Put in the drawing", "Palette from this"])
		acts.append_array(["put", "palette"])
	if it["kind"] == "note":
		labels.append_array(["Write...", "Another colour"])
		acts.append_array(["write", "tint"])
	if it.has("rot"):
		labels.append("Set upright")
		acts.append("upright")
	labels.append_array(["Bring to front", "Send to back", "Remove from the board"])
	acts.append_array(["front", "back", "remove"])
	var title: String = {"picture": "Picture", "snapshot": "Snapshot", "note": "Note", "palette": "Palette"}.get(it["kind"], "")
	var chosen := func(k: int) -> void:
		match acts[k]:
			"put": _put_in_drawing(item_id)
			"palette":
				var img := view.board.shown(it.get("file", ""))
				if img:
					view.add_palette(Moodboard.palette_of(img), item_id)
			"write": view.edit_note(item_id)
			"tint": view.next_tint(item_id)
			"upright": view.straighten(item_id)
			"front": view.to_front(item_id, true)
			"back": view.to_front(item_id, false)
			"remove": view.remove(item_id)
	PickPanel.ask(_by(), title, labels, -1, chosen, true)


# --- Things onto the board ---------------------------------------------------------------------

func add_files(paths: PackedStringArray) -> void:
	var list: Array = []
	for p in paths:
		list.append(FileAccess.get_file_as_bytes(p))
	var n := view.add_pictures(list)
	if n < paths.size():
		main._hint("Not a picture this can read: PNG, JPEG or WebP")
	print("PENMOODBOARD added=%d" % n)


## Dropped files while the board shows: pictures go on it, a board opens, a drawing opens.
func drop(paths: PackedStringArray) -> bool:
	for p in paths:
		if Moodboard.is_board(p):
			open_path(p)
			return true
	var pictures := PackedStringArray()
	for p in paths:
		if p.get_extension().to_lower() in PICTURES:
			pictures.append(p)
	if pictures.is_empty():
		return false
	add_files(pictures)
	return true


func paste() -> void:
	if DisplayServer.clipboard_has_image():
		var img := DisplayServer.clipboard_get_image()
		if img and not img.is_empty():
			view.add_picture_image(img)
			return
	var file: String = main._copied_file() if DisplayServer.clipboard_has() else ""
	if file != "":
		add_files(PackedStringArray([file]))
		return
	main._hint("No picture on the clipboard")


func takes_material() -> bool:
	return on or (apart() and _for_board)


func add_material(entry: Dictionary) -> bool:
	_for_board = false
	var img: Image = Materials.image(entry)
	if img == null or img.is_empty():
		main._hint("Only pictures go on the moodboard")
		return false
	view.add_picture_image(img)
	return true


func snapshot() -> void:
	if main.no_drawing:
		main._hint("No drawing open to take a picture of")
		return
	var img: Image = await main._render_page(false)
	if img == null or img.is_empty():
		return
	var side := maxi(img.get_width(), img.get_height())
	if side > SNAPSHOT_MAX:
		var k := float(SNAPSHOT_MAX) / side
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	view.add_picture_image(img, "snapshot", {"taken": int(Time.get_unix_time_from_system())})


func _put_in_drawing(item_id: String) -> void:
	if main.no_drawing:
		main._hint("No drawing open to put it in")
		return
	var it := view.board.item(item_id)
	var bytes: PackedByteArray = view.board.images.get(it.get("file", ""), PackedByteArray())
	var img := Image.new()
	var err := ERR_FILE_UNRECOGNIZED
	match str(it.get("file", "")).get_extension():
		"png": err = img.load_png_from_buffer(bytes)
		"jpg": err = img.load_jpg_from_buffer(bytes)
		"webp": err = img.load_webp_from_buffer(bytes)
	if err != OK:
		return
	img.convert(Image.FORMAT_RGBA8)
	if on:
		hide_board(Rect2(), false)
	main._image_layer_from_image(img, "Moodboard picture" if it["kind"] == "picture" else "Snapshot")
	main._toast("Put in the drawing as an image layer", "image-plus")

extends Node

## The first scene. On a desktop the launch window stays while the app loads, for a second at
## least; on Android, headless and in e2e runs the app opens at once.

const MIN_SHOWN_MS := 1000


func _ready() -> void:
	_bring_old_data()  # before anything reads user://
	if OpenWith.hand_to_running():  # opened from the file manager with Pawlette already open
		get_tree().quit()
		return
	var launcher: Launcher = null
	var shown := 0
	if DisplayServer.get_name() != "headless" \
			and not (FileAccess.file_exists("user://e2e") or OS.get_cmdline_user_args().has("--e2e")):
		var over := CanvasLayer.new()
		over.layer = 128  # the app builds itself underneath
		add_child(over)
		launcher = Launcher.new()
		if OS.has_feature("mobile"):  # no launch window there: the card in the middle of the screen, the rest in its colour
			var back := ColorRect.new()
			back.color = Launcher.BACK
			back.size = get_viewport().get_visible_rect().size
			over.add_child(back)
			var view := back.size
			var zoom := clampf(minf(view.x / Launcher.SIZE.x, view.y / Launcher.SIZE.y) * 0.75, 1.0, 3.0)
			launcher.scale = Vector2.ONE * zoom
			launcher.position = ((view - Vector2(Launcher.SIZE) * zoom) * 0.5).floor()
		over.add_child(launcher)
		for i in 2:  # on screen before the app's long load starts
			await RenderingServer.frame_post_draw
		shown = Time.get_ticks_msec()
		launcher.step("Loading the app", 0.05)
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame  # the root takes no children while it is being set up
	var main: Node = (await _load_main(launcher)).instantiate()
	main.session.tracking = false  # the launch window is not the one to remember
	if launcher:
		main.startup_step = launcher.step  # its _ready says each part as it goes (main's _ready_mark)
	get_tree().root.add_child(main)
	main.startup_step = Callable()
	if launcher:
		var left := (MIN_SHOWN_MS if not OS.has_feature("mobile") else 0) - (Time.get_ticks_msec() - shown)
		launcher.step("Ready", 0.98)
		if left > 0:
			create_tween().tween_property(launcher.bar, "value", 1.0, left / 1000.0)
			await get_tree().create_timer(left / 1000.0).timeout
	get_tree().current_scene = main  # what a theme change reloads
	if launcher:
		Banners.refresh(main)  # for the next launch
	_hand_over(main)
	UpdateCheck.run(main)
	queue_free()


## The app's scene loaded on a thread while the launch card shows, its bar
## following the load; where that cannot start, loaded at once.
func _load_main(launcher: Launcher) -> PackedScene:
	const PATH := "res://main.tscn"
	if launcher == null or ResourceLoader.load_threaded_request(PATH) != OK:
		return load(PATH)
	var progress := []
	while ResourceLoader.load_threaded_get_status(PATH, progress) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		launcher.step("Loading the app", 0.05 + 0.33 * float(progress[0]) if not progress.is_empty() else 0.05)
		await get_tree().process_frame
	var scene := ResourceLoader.load_threaded_get(PATH) as PackedScene
	return scene if scene else load(PATH)


## A desktop's data from before the rename moves to the new folder, nothing overwritten.
## settings.cfg goes last: it marks the move as done, so one cut short is taken up again.
func _bring_old_data() -> void:
	var now := OS.get_user_data_dir()
	var old := now.get_base_dir().path_join("DigiCanva")
	if OS.has_feature("mobile") or not DirAccess.dir_exists_absolute(old) or FileAccess.file_exists("user://settings.cfg"):
		return
	var names: Array = Array(DirAccess.get_directories_at(old)) + Array(DirAccess.get_files_at(old))
	names.erase("logs")  # the engine has made its own already, and of shader_cache
	names.erase("shader_cache")
	if "settings.cfg" in names:
		names.erase("settings.cfg")
		names.append("settings.cfg")
	var failed := 0
	for entry: String in names:
		var to := now.path_join(entry)
		if FileAccess.file_exists(to) or DirAccess.dir_exists_absolute(to) or DirAccess.rename_absolute(old.path_join(entry), to) != OK:
			failed += 1
	print("PENDATA moved=%d left=%d" % [names.size() - failed, failed])


## The launch window becomes the app's: framed, the usual size, then as it was last left.
func _hand_over(main: Node) -> void:
	if not Session.has_window():
		return
	var window := get_window()
	if window.borderless:
		window.borderless = false
		var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
		window.size = Vector2i(ProjectSettings.get_setting("display/window/size/viewport_width"),
				ProjectSettings.get_setting("display/window/size/viewport_height")).min(usable.size)
		window.position = usable.position + (usable.size - window.size) / 2
	if main._keeps_session():
		main.session.restore_window(window)
	main.session.tracking = true
	main.started_ms = Time.get_ticks_msec()  # the page follows the window to its size

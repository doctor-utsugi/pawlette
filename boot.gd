extends Node

## The first scene. On a desktop the launch window stays while the app loads, for a second at
## least; on Android, headless and in e2e runs the app opens at once.

const MIN_SHOWN_MS := 1000


func _ready() -> void:
	var launcher: Launcher = null
	var shown := 0
	if not OS.has_feature("mobile") and DisplayServer.get_name() != "headless" \
			and not (FileAccess.file_exists("user://e2e") or OS.get_cmdline_user_args().has("--e2e")):
		var over := CanvasLayer.new()
		over.layer = 128  # the app builds itself underneath
		add_child(over)
		launcher = Launcher.new()
		over.add_child(launcher)
		for i in 2:  # on screen before the app's long load starts
			await RenderingServer.frame_post_draw
		shown = Time.get_ticks_msec()
		launcher.bar.value = 0.35
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
	else:
		await get_tree().process_frame  # the root takes no children while it is being set up
	var main: Node = load("res://main.tscn").instantiate()
	main.session.tracking = false  # the launch window is not the one to remember
	get_tree().root.add_child(main)
	if launcher:
		var left := MIN_SHOWN_MS - (Time.get_ticks_msec() - shown)
		launcher.bar.value = 0.8
		if left > 0:
			create_tween().tween_property(launcher.bar, "value", 1.0, left / 1000.0)
			await get_tree().create_timer(left / 1000.0).timeout
	get_tree().current_scene = main  # what a theme change reloads
	if launcher:
		Banners.refresh(main)  # for the next launch
	_hand_over(main)
	queue_free()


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

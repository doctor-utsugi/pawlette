class_name UpdateCheck
extends RefCounted

## Says at launch that a newer version is out: the repository's latest GitHub release, its tag
## "v<version>". Not in the Google Play build, which the store updates.

const LATEST := "https://api.github.com/repos/doctor-utsugi/pawlette/releases/latest"
const PAGES := "https://github.com/doctor-utsugi/pawlette/releases/"


static func run(main: Node) -> void:
	if OS.has_feature("play") or DisplayServer.get_name() == "headless" \
			or FileAccess.file_exists("user://e2e") or OS.get_cmdline_user_args().has("--e2e"):
		return
	var body := await Banners.fetch(main, LATEST, 1 << 20)  # empty offline, or with no release yet
	var release: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	if not release is Dictionary or not is_instance_valid(main):
		return
	var version := String(release.get("tag_name", "")).trim_prefix("v")
	var current := String(ProjectSettings.get_setting("application/config/version"))
	if not is_newer(version, current) or version == main.settings.get_value("updates", "skipped"):
		return
	while main.modal != null or PickPanel.is_open(main.get_tree()):  # after the recovery offer and such
		await main.get_tree().create_timer(1.0).timeout
		if not is_instance_valid(main):
			return
	var page := String(release.get("html_url", ""))
	var ask := ChoicePanel.new()
	main.modal = ask
	main.add_child(ask)
	ask.chosen.connect(func(answer: String) -> void:
		main.modal = null
		if answer == "get":
			OS.shell_open(page if page.begins_with(PAGES) else PAGES)
		elif answer == "skip":
			main.settings.set_value("updates", "skipped", version))
	ask.open("Pawlette %s is out" % version, "You have version %s." % current,
			[["Download", "get", "Update_get", "import"], ["Not now", "later", "Update_later", "x"],
			["Skip this version", "skip", "Update_skip", "eye-off"]], main.ui_scale, "later")
	main._report_buttons.call_deferred()
	print("PENUPDATE offered=%s" % version)


## Dotted numbers compared part by part: 0.10 is newer than 0.9, and 1.0 the same as 1.
static func is_newer(version: String, than: String) -> bool:
	var a := version.split(".")
	var b := than.split(".")
	for i in maxi(a.size(), b.size()):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false

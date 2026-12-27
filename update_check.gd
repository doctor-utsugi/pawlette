class_name UpdateCheck
extends RefCounted

## Says at launch that a newer version is out: the repository's latest GitHub release, its tag
## "v<version>", and on the nightly channel also its nightlies, prereleases with the tag
## "<version>-nightly.<run>" (.github/workflows/nightly.yml). Not in the Google Play build nor
## one from the Microsoft Store (in WindowsApps), which their stores update.

const LATEST := "https://api.github.com/repos/doctor-utsugi/pawlette/releases/latest"
const RECENT := "https://api.github.com/repos/doctor-utsugi/pawlette/releases?per_page=30"
const PAGES := "https://github.com/doctor-utsugi/pawlette/releases/"

static var _runs := 0  # a later check, on another channel, takes over from one still going


## Installed by a store, which brings its updates.
static func from_store() -> bool:
	return OS.has_feature("play") or "/WindowsApps/" in OS.get_executable_path().replace("\\", "/")


static func run(main: Node) -> void:
	if from_store() or DisplayServer.get_name() == "headless" \
			or FileAccess.file_exists("user://e2e") or OS.get_cmdline_user_args().has("--e2e"):
		return
	var current := String(ProjectSettings.get_setting("application/config/version"))
	if is_nightly(current) and not main.settings.has_value("updates", "channel"):
		main.settings.set_value("updates", "channel", "nightly")  # kept past the next stable version; main checks on the change
		return
	_runs += 1
	var mine := _runs
	var nightly: bool = main.settings.get_value("updates", "channel") == "nightly" and not OS.has_feature("mobile")
	var body := await Banners.fetch(main, RECENT if nightly else LATEST, 4 << 20)  # empty offline, or with no release yet
	var got: Variant = JSON.parse_string(body.get_string_from_utf8()) if not body.is_empty() else null
	var release: Variant = _newest(got) if got is Array else got
	if not release is Dictionary or not is_instance_valid(main) or mine != _runs:
		return
	var version := String(release.get("tag_name", "")).trim_prefix("v")
	if not is_newer(version, current) or version == main.settings.get_value("updates", "skipped"):
		return
	while main.modal != null or PickPanel.is_open(main.get_tree()):  # after the recovery offer and such
		await main.get_tree().create_timer(1.0).timeout
		if not is_instance_valid(main) or mine != _runs:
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
	var told := "You have version %s." % current
	if is_nightly(version):
		told = "A nightly from %s: the latest changes, less tested. %s" % [String(release.get("published_at", "")).left(10), told]
	ask.open("Pawlette %s is out" % version, told,
			[["Download", "get", "Update_get", "import"], ["Not now", "later", "Update_later", "x"],
			["Skip this version", "skip", "Update_skip", "eye-off"]], main.ui_scale, "later")
	main._report_buttons.call_deferred()
	print("PENUPDATE offered=%s" % version)


## The release with the highest version in GitHub's list, or null.
static func _newest(releases: Array) -> Variant:
	var shape := RegEx.create_from_string("^(v[0-9.]+|[0-9.]+-nightly\\.[0-9]+)$")
	var best: Variant = null
	for release: Variant in releases:
		if not release is Dictionary or release.get("draft", false):
			continue
		var tag := String(release.get("tag_name", ""))
		if shape.search(tag) and (best == null or is_newer(tag.trim_prefix("v"), String(best["tag_name"]).trim_prefix("v"))):
			best = release
	return best


static func is_nightly(version: String) -> bool:
	return "-nightly." in version


## Dotted numbers compared part by part: 0.10 is newer than 0.9, and 1.0 the same as 1. A nightly
## is newer than the stable version it is named for, and older than the next.
static func is_newer(version: String, than: String) -> bool:
	var base := version.get_slice("-nightly.", 0)
	var than_base := than.get_slice("-nightly.", 0)
	if is_nightly(version) or is_nightly(than):
		if is_newer(base, than_base) or is_newer(than_base, base):
			return is_newer(base, than_base)
		var night := int(version.get_slice("-nightly.", 1)) if is_nightly(version) else 0
		return night > (int(than.get_slice("-nightly.", 1)) if is_nightly(than) else 0)
	var a := version.split(".")
	var b := than.split(".")
	for i in maxi(a.size(), b.size()):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return x > y
	return false

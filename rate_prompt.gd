class_name RatePrompt
extends RefCounted

## Google Play build only: asks for a rating once the app has been used a while, at start,
## never over a recovery offer. The stars are decoration: no score is asked before the store.

const PACKAGE := "com.doctorutsugi.pawlette"
const DAYS := 5  # different days of use first
const SAVES := 3  # drawings saved or exported first
const AGAIN := 30 * 86400  # after "Not now"
const MOST := 2  # asks in all


static func count_day(settings) -> void:
	var today := Time.get_date_string_from_system()
	if str(settings.get_value("rate", "day")) == today:
		return
	settings.set_value("rate", "day", today)
	settings.set_value("rate", "days", int(settings.get_value("rate", "days")) + 1)


static func count_save(settings) -> void:
	settings.set_value("rate", "saves", mini(int(settings.get_value("rate", "saves")) + 1, SAVES))


static func due(settings) -> bool:
	return OS.has_feature("play") and int(settings.get_value("rate", "days")) >= DAYS \
			and int(settings.get_value("rate", "saves")) >= SAVES and int(settings.get_value("rate", "asks")) < MOST \
			and int(Time.get_unix_time_from_system()) >= int(settings.get_value("rate", "after"))


static func ask(main) -> void:
	if main.modal != null:
		return  # another question first: asked on a later start
	var settings = main.settings
	var panel := ChoicePanel.new()
	main.modal = panel
	main.add_child(panel)
	settings.set_value("rate", "asks", int(settings.get_value("rate", "asks")) + 1)
	settings.set_value("rate", "after", int(Time.get_unix_time_from_system()) + AGAIN)
	panel.chosen.connect(func(answer: String) -> void:
		main.modal = null
		if answer == "never" or answer == "rate":
			settings.set_value("rate", "asks", MOST)
		if answer == "rate" and OS.shell_open("market://details?id=" + PACKAGE) != OK:
			OS.shell_open("https://play.google.com/store/apps/details?id=" + PACKAGE)
		print("PENRATE %s" % answer))
	panel.open("Enjoying Pawlette?", "A rating on Google Play helps other people find it.", [
			["Rate on Google Play", "rate", "Rate_yes", "heart"], ["Not now", "later", "Rate_later", "x"],
			["Don't ask again", "never", "Rate_never", "eye-off"]], main.ui_scale, "later")
	_add_stars(panel, main.ui_scale)
	main._report_buttons.call_deferred()
	print("PENRATE asked")


## Five gold stars under the heading.
static func _add_stars(panel: ChoicePanel, ui_scale: float) -> void:
	var box: Control = panel.get_child(0).get_child(0)
	var stars := Label.new()
	stars.text = "★ ★ ★ ★ ★"
	stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	stars.add_theme_font_size_override("font_size", roundi(36 * ui_scale))
	stars.add_theme_color_override("font_color", Color("e8a317"))
	box.add_child(stars)
	box.move_child(stars, 1)

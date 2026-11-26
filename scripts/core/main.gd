extends Node
## Boot: load content and the save file, configure the UI kit, start the flow.


func _ready() -> void:
	GameData.load_all()
	Save.setup(Progress.DEFAULTS, Progress.SAVE_VERSION, Callable(), Progress.sanitize)
	var font: FontFile = load("res://assets/fonts/Baloo2-Variable.ttf")
	UI.configure(Pal.ui(), UI.weight(font, 600), UI.weight(font, 700), UI.weight(font, 800), 18.0)
	UI.text_scale = 1.15 if bool(Save.setting("large_text", false)) else 1.0

	App.start(self, {
		"screens": {
			"home": load("res://scenes/home.tscn"),
			"game": load("res://scenes/game.tscn"),
			"results": load("res://scenes/results.tscn"),
			"garage": load("res://scenes/garage.tscn"),
			"museum": load("res://scenes/museum.tscn"),
		},
		"first": "home",
		"bg": Pal.DARK,
		"pause_modal": _pause_modal,
		"how_to_play": _replay_tutorial,
		"extra_toggles": [{"label": "BOOST button on the left", "key": "left_handed", "icon": "hand"}],
		"version": "Mole Velocity %s" % str(ProjectSettings.get_setting("application/config/version", "1.0.0")),
		"credits": "Mole Velocity\nGame design, code, art and sound are original to this project.\n\nFont: Baloo 2, used under the SIL Open Font License 1.1.",
	})


func _replay_tutorial() -> void:
	Save.data["tutorial_complete"] = false
	Save.commit()
	App.go("game", {})


## Pause menu. Leaving keeps the dig resumable from its last seam; starting over
## ends it (what was dug up goes to the garage and the museum), so that one asks.
func _pause_modal() -> KitModal:
	var m := KitModal.new("Paused", true, 340.0)
	m.add_button("Resume", "primary", "resume", Callable(), "play")
	m.add_action("New dig", "secondary", func() -> void:
		var sure: bool = await App.confirm("Start a new dig?", "This dig ends here. The ore and fossils you have found are kept.", "New dig", "Keep digging")
		if sure and App.current != null and App.current.has_method("restart"):
			App.current.call("restart"), "retry", "PauseNewRun")
	m.add_action("Settings", "secondary", func() -> void: Panels.open_settings(), "gear")
	m.add_action("Save & go home", "ghost", func() -> void:
		if App.current != null and App.current.has_method("leave_to_home"):
			App.current.call("leave_to_home"), "home", "PauseHome")
	return m

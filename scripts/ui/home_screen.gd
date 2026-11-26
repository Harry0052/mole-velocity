extends Screen
## Title screen: one prominent PLAY / CONTINUE button, the mode switch, a
## compact progress badge, and secondary entries for the garage, the museum
## and settings.

var _mode_note: Label
var _mode_buttons: Dictionary = {}
var _best: Label


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	add_child(ShaftBackdrop.new(0.45))

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)

	# top row: ore account + settings
	var top := UI.hbox(8)
	col.add_child(top)
	var wallet := UI.card(0.0, Draw.alpha(Pal.DEEP, 0.82), false)
	wallet.name = "Wallet"
	var wsb := wallet.get_theme_stylebox("panel") as StyleBoxFlat
	wsb.set_corner_radius_all(26)
	wsb.content_margin_left = 12
	wsb.content_margin_right = 16
	wsb.content_margin_top = 8
	wsb.content_margin_bottom = 8
	var wrow := UI.hbox(6)
	wrow.add_child(Glyph.new("ore", 24.0))
	wrow.add_child(UI.label("%d ore" % int(Save.data["ore"]), 18, Pal.CREAM, true))
	wallet.add_child(wrow)
	wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(wallet)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	col.add_child(UI.spacer(false, Vector2(0, 10)))
	# the logo: fixed size (it is big enough without "Larger text"), and its two words sit close together
	var logo := UI.vbox(2)
	logo.name = "Logo"
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(logo)
	var t1 := UI.title("MOLE", 66.0 / UI.text_scale, Pal.OCHER)
	_outlined(t1)
	logo.add_child(UI.snug(t1, 0.6))
	var t2 := UI.title("VELOCITY", 50.0 / UI.text_scale, Pal.EMERALD)
	_outlined(t2)
	logo.add_child(UI.snug(t2, 0.6))
	var tag := UI.label("Dig deep. Come back with treasure.", 17, Pal.CREAM, true)
	_outlined(tag, 6)
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	# the two ways to dig
	var modes := UI.hbox(8)
	modes.name = "ModeSwitch"
	col.add_child(modes)
	for entry in [["casual", "Casual"], ["challenge", "Challenge"]]:
		var b := UI.button(str(entry[1]), "secondary")
		b.name = "Mode%sButton" % str(entry[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var id := str(entry[0])
		b.pressed.connect(func() -> void: _set_mode(id))
		modes.add_child(b)
		_mode_buttons[id] = b
	_mode_note = UI.label("", 14, Pal.CREAM, true)
	_mode_note.name = "ModeNote"
	_mode_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_outlined(_mode_note, 5)
	col.add_child(_mode_note)

	# progress badge
	var badge := UI.card(10.0, Draw.alpha(Pal.DEEP, 0.82), false)
	badge.name = "BestBadge"
	var brow := UI.hbox(10)
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_child(KitIcon.new("trophy", Pal.OCHER, 24))
	_best = UI.label("", 16, Pal.CREAM, true)
	_best.name = "BestLabel"
	brow.add_child(_best)
	badge.add_child(brow)
	col.add_child(badge)

	# the one prominent call to action
	var resumable := Progress.has_resumable_session(Save.data)
	var play := UI.button("CONTINUE DIG" if resumable else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("game", {"resume": resumable}))
	col.add_child(play)
	if resumable:
		var session: Dictionary = Save.data["session"]
		var depth := int(session["row"]) - (int(GameData.tuning["surface_rows"]) - 1)
		var note := UI.label("Saved at %d m with %d ore (%s)" % [depth, int(session["ore"]), str(session["mode"])], 14, Pal.CREAM, true)
		_outlined(note, 5)
		col.add_child(note)
		var fresh := UI.button("New dig", "secondary", "retry")
		fresh.name = "NewRunButton"
		fresh.pressed.connect(func() -> void: App.go("game", {"resume": false}))
		col.add_child(fresh)

	var row := UI.hbox(10)
	col.add_child(row)
	var garage := UI.button("Garage", "secondary", "gear")
	garage.name = "GarageButton"
	garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	garage.pressed.connect(func() -> void: App.go("garage"))
	row.add_child(garage)
	var museum := UI.button("Museum", "secondary", "book")
	museum.name = "MuseumButton"
	museum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	museum.pressed.connect(func() -> void: App.go("museum"))
	row.add_child(museum)
	col.add_child(UI.spacer(false, Vector2(0, 4)))

	_refresh_mode()
	Fx.rise_in(play, 0.05)
	Fx.rise_in(row, 0.12)


func _set_mode(mode: String) -> void:
	if str(Save.data["mode"]) == mode:
		return
	Save.data["mode"] = mode
	Save.commit()
	_refresh_mode()


func _refresh_mode() -> void:
	var mode := str(Save.data["mode"])
	for id in _mode_buttons:
		var b: KitButton = _mode_buttons[id]
		b.modulate = Color.WHITE if id == mode else Color(1, 1, 1, 0.55)
		b.text = ("> %s <" if id == mode else "%s") % str(id).capitalize()  # the choice is marked with more than colour
	_mode_note.text = "Your drill, with its garage upgrades. A new shaft every dig." if mode == "casual" else "The stock drill in the same shaft every time. No upgrades: a fair test."
	var depth := int(Save.data["best_depth"][mode])
	_best.text = "Best %s dig: %d m" % [mode, depth] if depth > 0 else "No %s dig yet" % mode


func _outlined(l: Label, width: int = 12) -> void:
	l.add_theme_color_override("font_outline_color", Pal.DEEP)
	l.add_theme_constant_override("outline_size", width)


func on_back() -> bool:
	return false

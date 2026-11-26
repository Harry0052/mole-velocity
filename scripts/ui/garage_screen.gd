extends Screen
## Garage: spend banked ore on the drill motor and the heat sink. Upgrades
## count in casual digs; the challenge always uses the stock drill.

var _list: VBoxContainer
var _wallet: Label
var _burst: Burst


func _enter() -> void:
	App.set_state("HOME")
	add_child(ShaftBackdrop.new(0.78))

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Garage", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var wallet_row := UI.hbox(4)
	wallet_row.custom_minimum_size.x = 52
	wallet_row.alignment = BoxContainer.ALIGNMENT_END
	wallet_row.add_child(Glyph.new("ore", 24.0))
	_wallet = UI.label("0", 20, Pal.OCHER, true)
	_wallet.name = "WalletLabel"
	wallet_row.add_child(_wallet)
	header.add_child(wallet_row)

	_list = UI.vbox(10)
	_list.name = "ItemList"
	col.add_child(UI.scroll(_list))
	_burst = Burst.new()
	add_child(_burst)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_wallet.text = str(int(Save.data["ore"]))
	var stats := Progress.stats_for(Save.data, "casual")
	var stock := Progress.stats_for(Save.data, "challenge")
	_list.add_child(UI.label("YOUR DRILL", 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
	_list.add_child(_card("speed", "bolt", "%.1f tiles of soft earth a second (stock %.1f)" % [float(stats["speed"]), float(stock["speed"])]))
	_list.add_child(_card("heat", "flame", "Overheats at %d (stock %d)" % [int(float(stats["heat_max"])), int(float(stock["heat_max"]))]))
	var foot := UI.label("Ore comes only from the gems you dig up. Upgrades count in casual digs; the challenge always uses the stock drill.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(foot)


func _card(id: String, glyph: String, now: String) -> Control:
	var info: Dictionary = GameData.tuning["upgrades"][id]
	var lvl := Progress.level(Save.data, id)
	var top := Progress.max_level(id)
	var cost := Progress.upgrade_cost(Save.data, id)
	var short := cost - int(Save.data["ore"])

	var card := UI.card(12.0, Pal.SURFACE, false)
	card.name = "Card_" + id
	var row := UI.hbox(12)
	card.add_child(row)
	row.add_child(Glyph.new(glyph, 56.0))

	var info_col := UI.vbox(3)
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_child(UI.label(str(info["name"]), 18, Pal.CREAM, true, HORIZONTAL_ALIGNMENT_LEFT))
	# level pips: filled squares for levels owned
	var pips := Control.new()
	pips.name = "Pips"
	pips.custom_minimum_size = Vector2(float(top) * 20.0, 14)
	pips.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pips.draw.connect(func() -> void:
		for i in top:
			var r := Rect2(float(i) * 20.0, 1.0, 15.0, 12.0)
			Draw.rounded_rect(pips, r, Pal.OCHER if i < lvl else Draw.alpha(Pal.CREAM, 0.16), 3.0))
	info_col.add_child(pips)
	var level_label := UI.label("Level %d of %d" % [lvl, top], 13, Pal.OCHER, true, HORIZONTAL_ALIGNMENT_LEFT)
	level_label.name = "Level"
	info_col.add_child(level_label)
	var text := UI.label("%s %s." % [str(info["text"]), now], 13, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_col.add_child(text)
	row.add_child(info_col)

	var action: KitButton
	if cost < 0:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif short <= 0:
		action = UI.button("Buy %d" % cost, "accent")
		action.pressed.connect(func() -> void: _buy(id))
	else:
		action = UI.button("%d" % cost, "ghost", "lock")
		action.sound = "deny"
		action.pressed.connect(func() -> void: App.toast("%d more ore for the next %s level" % [short, str(info["name"])]))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


func _buy(id: String) -> void:
	var info: Dictionary = GameData.tuning["upgrades"][id]
	var cost := Progress.upgrade_cost(Save.data, id)
	var sure: bool = await App.confirm("Upgrade the %s?" % str(info["name"]), "This uses %d of your %d ore." % [cost, int(Save.data["ore"])], "Upgrade", "Not now")
	if not sure:
		return
	if Progress.buy_upgrade(Save.data, id) != "ok":  # e.g. a double tap: the first purchase already went through
		_rebuild()
		return
	Save.flush()
	Audio.play("buy")
	App.haptic(30)
	_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.OCHER, Pal.EMERALD, Pal.CREAM], 44)
	App.toast("%s is now level %d" % [str(info["name"]), Progress.level(Save.data, id)])
	_rebuild()


func on_back() -> bool:
	App.go("home")
	return true

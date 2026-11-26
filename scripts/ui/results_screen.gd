extends Screen
## Dig summary: says what happened and why, shows the ore and finds that were
## really banked (only if any were) and anything they opened, and offers an
## instant retry.

const HEADINGS := {"fuel": "OUT OF FUEL", "heat": "OVERHEATED"}
const REASONS := {
	"fuel": "The tank ran dry. Every dotted seam has two fuel cans: steer to one on the way down.",
	"heat": "The drill overheated. Hard rock, hot rock and lava heat it up; soft earth cools it down.",
}


func _enter() -> void:
	App.set_state("RESULTS")
	var summary: Dictionary = screen_args.get("summary", {})
	var banked: Dictionary = screen_args.get("banked", {})
	var paid := bool(banked.get("banked", false))
	var ore := int(banked.get("ore", 0)) if paid else 0
	var found: Array = banked.get("fossils", []) if paid else []
	var unlocked: Array = banked.get("unlocked", []) if paid else []
	var new_best := bool(banked.get("new_best", false))
	var reason_id := str(summary.get("reason", ""))
	var mode := str(summary.get("mode", "casual"))
	var gems: Dictionary = summary.get("gems", {})

	add_child(ShaftBackdrop.new(0.72))
	var burst := Burst.new()
	add_child(burst)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	# the summary scrolls if a small screen (or larger text) cannot show all of it; the buttons stay pinned below
	var page := UI.scroll_page(safe, 10.0)
	var col: VBoxContainer = page["body"]
	var actions: VBoxContainer = page["actions"]

	var heading := UI.title(str(HEADINGS.get(reason_id, "DIG ENDED")), 40, Pal.LAVA if not reason_id.is_empty() else Pal.CREAM)
	heading.name = "Heading"
	heading.add_theme_color_override("font_outline_color", Pal.DEEP)
	heading.add_theme_constant_override("outline_size", 10)
	col.add_child(heading)
	var reason := UI.label(str(REASONS.get(reason_id, "This dig was ended early.")), 15, Pal.CREAM, true)
	reason.name = "ReasonLabel"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.add_theme_color_override("font_outline_color", Pal.DEEP)
	reason.add_theme_constant_override("outline_size", 6)
	col.add_child(reason)

	var card := UI.card(18.0, Draw.alpha(Pal.SURFACE, 0.96))
	card.name = "SummaryCard"
	col.add_child(card)
	var body := UI.vbox(7)
	card.add_child(body)
	body.add_child(UI.label("DEPTH (%s)" % mode.to_upper(), 14, Pal.TEXT_DIM, true))
	var depth := UI.title("%d m" % int(summary.get("depth", 0)), 54, Pal.CREAM)
	depth.name = "DepthValue"
	body.add_child(UI.snug(depth, 0.62))
	if new_best:
		var nb := UI.center(UI.badge("NEW BEST", Pal.OCHER, Color("3A2206"), 15))
		nb.name = "NewBestBadge"
		body.add_child(nb)
	else:
		body.add_child(UI.label("Best %d m" % int(Save.data["best_depth"][mode]), 15, Pal.TEXT_DIM, true))
	body.add_child(_rule())
	# three facts side by side: the summary has to fit a small phone with larger text
	var bands := GameData.bands()
	var facts := UI.hbox(6)
	facts.name = "FactsRow"
	body.add_child(facts)
	var score := _fact("Score", str(int(summary.get("score", 0))))
	score.name = "ScoreRow"
	facts.add_child(score)
	facts.add_child(_fact("Reached", str(bands[clampi(int(summary.get("band", 0)), 0, bands.size() - 1)]["name"])))
	facts.add_child(_fact("Boosts", str(int(summary.get("boosts", 0)))))
	body.add_child(_rule())
	# what the dig brought back, in one compact row however much there is: gems, then fossils
	var loot := UI.hbox(4)
	loot.name = "RewardRow"
	loot.alignment = BoxContainer.ALIGNMENT_CENTER
	if ore > 0:
		for g in GameData.gems():
			var n := int(gems.get(str(g["id"]), 0))
			if n > 0:
				loot.add_child(Glyph.new("gem", 24.0, {"id": str(g["id"])}))
				loot.add_child(UI.label("x%d " % n, 15, Pal.CREAM, true))
	var names: PackedStringArray = []
	for k in found.size():
		if k < 3:
			var fossil := Glyph.new("fossil", 28.0, {"id": str(found[k])})
			fossil.name = "FossilIcon%d" % k
			loot.add_child(fossil)
		var title := str(GameData.find("fossils", str(found[k])).get("name", "Fossil"))
		if not names.has(title):
			names.append(title)
	if loot.get_child_count() > 0:
		body.add_child(loot)
	else:
		loot.free()
	if ore > 0:
		var ol := UI.label("+%d ore for the garage (%d in all)" % [ore, int(Save.data["ore"])], 15, Pal.OCHER, true)
		ol.name = "OreLabel"
		ol.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(ol)
	else:
		var tip := UI.body("No gems this time. They sit in the darker, harder rock.", 15)
		tip.name = "NoRewardTip"
		body.add_child(tip)
	if not found.is_empty():
		var fl := UI.label("%d fossil%s for the museum: %s" % [found.size(), "" if found.size() == 1 else "s", ", ".join(names)], 15, Pal.EMERALD, true)
		fl.name = "FossilLabel"
		fl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(fl)
	if not unlocked.is_empty():
		var unames: PackedStringArray = []
		for b in unlocked:
			unames.append(str(b["name"]))
		var ul := UI.label("Museum backdrop opened: %s" % ", ".join(unames), 15, Pal.EMERALD, true)
		ul.name = "UnlockedLabel"
		ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		body.add_child(ul)

	var retry := UI.button("RETRY", "primary", "retry")
	retry.name = "RetryButton"
	retry.custom_minimum_size.y = 66
	retry.pressed.connect(func() -> void: App.go("game", {}))
	actions.add_child(retry)
	var row := UI.hbox(10)
	actions.add_child(row)
	var home := UI.button("Home", "secondary", "home")
	home.name = "HomeButton"
	home.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	home.pressed.connect(func() -> void: App.go("home"))
	row.add_child(home)
	if not found.is_empty() or not unlocked.is_empty():
		var museum := UI.button("Museum", "accent", "book")
		museum.name = "MuseumButton"
		museum.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		museum.pressed.connect(func() -> void: App.go("museum"))
		row.add_child(museum)
	else:
		var affordable := false
		for id in GameData.tuning["upgrades"]:
			var cost := Progress.upgrade_cost(Save.data, str(id))
			affordable = affordable or (cost >= 0 and cost <= int(Save.data["ore"]))
		var garage := UI.button("Garage", "accent" if affordable else "secondary", "gear")
		garage.name = "GarageButton"
		garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		garage.pressed.connect(func() -> void: App.go("garage"))
		row.add_child(garage)

	Fx.rise_in(card, 0.05)
	Fx.rise_in(retry, 0.15)
	if new_best or not found.is_empty():
		Audio.play("new_best")
		burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.OCHER, Pal.EMERALD, Pal.CREAM], 46)
	elif ore > 0:
		Audio.play("gem")


## One fact as a small column: the value over what it is.
func _fact(label_text: String, value: String) -> VBoxContainer:
	var box := UI.vbox(-8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := UI.label(value, 17, Pal.CREAM, true)
	v.clip_text = true
	box.add_child(v)
	box.add_child(UI.label(label_text, 13, Pal.TEXT_DIM))
	return box


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Draw.alpha(Pal.CREAM, 0.12)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func on_back() -> bool:
	App.go("home")
	return true

extends Bot
## End-to-end play-test: drives the real game with real touch events through
## every screen and captures screenshots as evidence.
##   tools/run_bot.sh bot_smoke.gd /tmp/shots 390x844
##
## The first dig is dug with real multi-touch input: one finger drags across
## the screen to steer, another taps the BOOST button. Where the drill goes is
## decided by the reference driller's decide(); only the delivery is different
## from autoplay.

const STEER_FINGER := 0
const BOOST_FINGER := 1

var _steering: bool = false
var _steer_at: Vector2 = Vector2.ZERO
var _pilot: DrillAutopilot


func _game() -> Node:
	return App.current


func _sim() -> DrillSim:
	return App.current.get("sim")


func _view() -> ShaftView:
	return App.current.get("view")


func _hud() -> GameHud:
	return App.current.get("hud")


## Drags the steering finger so that the game's target lands on a column. The
## target moves by how far the finger moves, so the finger can rest anywhere:
## it goes down in the middle of the screen and is lifted and put down again
## when it would run off the edge.
func _steer(col: int) -> void:
	var vp := App.viewport_size()
	var view := _view()
	var game := _game()
	if not _steering:
		_steer_at = Vector2(vp.x * 0.5, vp.y * 0.62)
		touch_down(_steer_at, STEER_FINGER)
		_steering = true
		await wait_frames(1)
	var per_column := view.tile_px * view.unit / float(game.get("STEER_GAIN"))
	var want := (float(col) + 0.5 - float(game.get("steer_x"))) * per_column
	if absf(want) < 0.5:
		return
	if _steer_at.x + want < 24.0 or _steer_at.x + want > vp.x - 24.0:
		touch_up(_steer_at, STEER_FINGER)
		await wait_frames(1)
		_steer_at = Vector2(vp.x * (0.8 if want < 0.0 else 0.2), vp.y * 0.62)
		touch_down(_steer_at, STEER_FINGER)
		await wait_frames(1)
		want = (float(col) + 0.5 - float(game.get("steer_x"))) * per_column
	_steer_at.x += want
	touch_move(_steer_at, STEER_FINGER)


func _let_go() -> void:
	if _steering:
		touch_up(_steer_at, STEER_FINGER)
		_steering = false


## One real tap on the BOOST button.
func _tap_boost() -> void:
	var at := _hud().boost_button().get_center()
	touch_down(at, BOOST_FINGER)
	await wait_frames(2)
	touch_up(at, BOOST_FINGER)
	await wait_frames(1)


## Delivers one tick of the reference driller's decision through touches.
func _touch_drive(boosts: bool) -> void:
	_pilot.decide()
	if _pilot.want_col >= 0:
		await _steer(_pilot.want_col)
	else:
		_let_go()
	if boosts and _pilot.want_boost:
		var at := _hud().boost_button().get_center()
		touch_down(at, BOOST_FINGER)
		touch_up(at, BOOST_FINGER)


## Digs with real touches until `done` is true (or the timeout passes).
func _dig_until(done: Callable, timeout: float = 30.0, boosts: bool = true) -> bool:
	var sim := _sim()
	_pilot = DrillAutopilot.new(sim)
	_pilot.lookahead = true  # touches arrive a frame late, so steer a tile ahead like a thumb would
	for i in int(timeout * 60.0):
		if done.call() or sim.dead:
			break
		await _touch_drive(boosts)
		await wait_frames(1)
	_let_go()
	await wait_frames(2)
	return done.call()


func _colour_distance(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length()


## G1/G2 evidence: what is drawn is where the rules say it is. Every bedrock
## tile on screen shows bedrock at its middle, every drilled-out tile shows the
## dark of an open tunnel, and the mole is drawn in the tile the drill is in.
func _check_drawing_matches_rules(label: String) -> void:
	var game := _game()
	var sim := _sim()
	var view := _view()
	var hud := _hud()
	game.set_process(false)
	await wait_frames(80)  # let pop-ups and particles fade
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform()
	var vp := App.viewport_size()
	var boost := hud.boost_button().grow(10.0)
	var bedrock := Color("2A211F")
	var solids := 0
	var tunnels := 0
	var wrong: PackedStringArray = []
	var top := view.world_to_screen(Vector2.ZERO)
	var first_row := int(floor(-top.y / (view.tile_px * view.unit)))
	for y in range(maxi(first_row, sim.surface), first_row + 30):
		var band := DigArt.band_colors(sim.grid.band_index(y))
		for x in sim.grid.width:
			var on := view.world_to_screen(Vector2(float(x) + 0.5, float(y) + 0.5))
			if on.x < 8.0 or on.x > vp.x - 8.0 or on.y < hud.top_reserved() + 8.0 or on.y > vp.y - 8.0 or boost.has_point(on):
				continue
			if on.distance_to(view.world_to_screen(view.draw_at + Vector2(0.5, 0.5))) < view.tile_px * view.unit * 1.3:
				continue  # the drill itself is drawn over these
			var kind := sim.grid.kind(x, y)
			var pixel := img.get_pixelv(Vector2i(xf * on))
			if kind == Tile.SOLID:
				solids += 1
				# the plate between two hatch lines, a little left of the middle of the tile
				var plate := img.get_pixelv(Vector2i(xf * (on + Vector2(-0.13, 0.0) * view.tile_px * view.unit)))
				if _colour_distance(plate, bedrock) > 0.08:
					wrong.append("bedrock (%d, %d)" % [x, y])
			elif kind == Tile.AIR and sim.grid.item(x, y) == Tile.ITEM_NONE:
				tunnels += 1
				# an open tile is the band's tunnel colour (a speck of grit may sit on the first sample)
				var other := img.get_pixelv(Vector2i(xf * (on + Vector2(-0.22, 0.24) * view.tile_px * view.unit)))
				var air := Color(str(band["air"]))
				if _colour_distance(pixel, air) > 0.06 and _colour_distance(other, air) > 0.06:
					wrong.append("tunnel (%d, %d)" % [x, y])
	# the mole: its face (or nose) at the middle of the tile the drill is in
	var centre := img.get_pixelv(Vector2i(xf * view.world_to_screen(view.draw_at + Vector2(0.5, 0.5))))
	var mole_ok := _colour_distance(centre, Color("F2A0A0")) < 0.15 or _colour_distance(centre, Color("6B4A3A")) < 0.15 or _colour_distance(centre, Color("F8EEDC")) < 0.15
	game.set_process(true)
	expect(tunnels >= 1 and solids + tunnels >= 3 and wrong.is_empty(), "%s: every bedrock tile and open tunnel tile on screen is drawn where the rules have it (%d bedrock, %d tunnel tiles%s)" % [label, solids, tunnels, "" if wrong.is_empty() else "; off: " + ", ".join(wrong.slice(0, 6))])
	expect(mole_ok, "%s: the mole is drawn in the tile the drill is in" % label)


## The controls are big enough, on screen, and the gauges are where they belong.
func _check_controls(label: String) -> void:
	var hud := _hud()
	var view := _view()
	var vp := App.viewport_size()
	var boost := hud.boost_button()
	expect(boost.size.x >= 80.0 and boost.size.y >= 80.0, "%s: the BOOST button is %d px wide" % [label, int(boost.size.x)])
	expect(boost.position.x >= 0.0 and boost.end.x <= vp.x and boost.end.y <= vp.y, "%s: the BOOST button is fully on screen" % label)
	var drill_on := view.world_to_screen(view.draw_at + Vector2(0.5, 0.5))
	expect(drill_on.y > hud.top_reserved() + 20.0 and drill_on.y < boost.position.y - 40.0, "%s: the drill sits clear of the gauges above and the BOOST button below" % label)
	for node_name in ["PauseButton", "DepthPill", "OreBadge", "HeatGauge", "FuelGauge"]:
		var c := find(node_name)
		expect(c != null and c.get_global_rect().end.y <= hud.top_reserved() + 1.0 and c.get_global_rect().position.x >= 0.0 and c.get_global_rect().end.x <= vp.x, "%s: %s sits in the top band, on screen" % [label, node_name])
	var tile_on_screen := view.tile_px * view.unit
	expect(tile_on_screen >= 26.0, "%s: tiles are %d px on screen, big enough to tell gems apart" % [label, int(tile_on_screen)])
	expect(vp.y / tile_on_screen >= 20.0, "%s: at least 20 rows are in view (%d)" % [label, int(vp.y / tile_on_screen)])


func run() -> void:
	var vp := App.viewport_size()
	var t := GameData.tuning

	await wait_state("HOME")
	if App.args.has("large-text"):  # accessibility pass: run the whole scenario with larger text
		Save.set_setting("large_text", true)
		UI.text_scale = 1.15
		App.go("home")
		await wait(0.5)
	step("home screen")
	await wait_state("HOME")
	await wait(0.6)
	audit_layout()
	expect(find("PlayButton") != null, "home shows a PLAY button")
	expect(find("NewRunButton") == null, "no 'New dig' on a fresh save")
	await shot("home")
	await tap_node("ModeChallengeButton")
	await wait(0.2)
	expect(str(Save.data["mode"]) == "challenge", "the mode switch selects the challenge")
	await tap_node("ModeCasualButton")
	await wait(0.2)
	expect(str(Save.data["mode"]) == "casual", "and back to casual")

	step("settings from home")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	await shot("settings")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	expect(find("LeftHandedToggle") != null, "settings offer the left-handed toggle")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)
	expect(App.modal_count() == 0, "settings closed")

	step("first dig: onboarding card")
	await tap_node("PlayButton")
	await wait_screen("game")
	expect(App.state == "TUTORIAL", "first dig starts in TUTORIAL state")
	await wait_for("IntroModal")
	await wait(0.3)
	audit_layout()
	await shot("onboarding")
	var sim := _sim()
	var frozen := sim.tick
	await wait(0.3)
	expect(sim.tick == frozen, "the dig waits while the onboarding card is open")
	await tap_node("GoButton")
	await wait(0.3)
	var hud := _hud()
	_check_controls("first dig")

	step("practice: the drill digs down by itself and bedrock stops it (T04, T05)")
	expect(await wait_until(func() -> bool: return sim.blocked, 8.0), "hands off, the drill digs down until it is blocked")
	expect(sim.cell == Vector2i(10, 7) and sim.grid.kind(10, 8) == Tile.SOLID, "it stands on the bedrock slab, which is untouched (T04)")
	var depth := sim.depth
	var score := sim.score
	await wait(2.0)
	expect(sim.depth == depth and sim.score == score, "two seconds of standing still add no depth and no score (T05)")
	expect(not sim.dead and App.state == "TUTORIAL", "and a practice dig is not lost by waiting")
	await shot("practice_blocked")

	step("practice: drag to steer (real touches)")
	touch_down(Vector2(vp.x * 0.5, vp.y * 0.62), STEER_FINGER)
	_steering = true
	_steer_at = Vector2(vp.x * 0.5, vp.y * 0.62)
	await wait_frames(3)
	expect(sim.target_col == 10 and sim.cell == Vector2i(10, 7), "a finger resting on the screen does not move the drill")
	await _steer(15)
	await wait_frames(3)
	expect(sim.steering and sim.target_col == 15, "dragging the finger moves the target with it (column %d)" % sim.target_col)
	expect(await wait_until(func() -> bool: return sim.cell.x == 15 and sim.cell.y >= 9, 6.0), "the drill digs across and goes down past the slab")
	expect(sim.grid.kind(14, 8) == Tile.SOLID and sim.grid.kind(14, 9) == Tile.SOLID, "without breaking any bedrock")
	await shot("practice_steer")
	await _steer(10)
	expect(await wait_until(func() -> bool: return sim.cell.x == 10, 6.0), "dragging the finger back steers the other way")
	_let_go()
	await wait_frames(3)
	expect(not sim.steering, "lifting the finger lets the drill go straight down")

	step("practice: fuel can (T02) and BOOST (real touches)")
	var before_fuel := sim.fuel
	expect(await wait_until(func() -> bool: return sim.fuel_cans >= 1, 8.0), "straight down from here is the fuel can")
	expect(sim.fuel > before_fuel - 20.0 and sim.fuel <= sim.fuel_max, "the refill tops up the tank without overfilling it (T02): %.0f of %.0f" % [sim.fuel, sim.fuel_max])
	expect(await wait_until(func() -> bool: return sim.moving and sim.grid.kind(sim.next_cell.x, sim.next_cell.y) == Tile.HARD, 8.0), "the drill reaches the hard rock")
	var heat_before := sim.heat
	await _tap_boost()
	expect(sim.boosts == 1 and sim.boosting(), "a tap on BOOST starts a boost")
	var fuel_after := sim.fuel
	await _tap_boost()
	expect(sim.boosts == 1 and absf(sim.fuel - fuel_after) < 1.0, "a second tap during the boost is refused and costs nothing")
	await shot("practice_boost")
	expect(await wait_until(func() -> bool: return sim.cascades >= 1, 8.0), "it punches through into the brittle seam")
	expect(sim.heat >= heat_before, "the hard rock heated the drill (%.0f)" % sim.heat)
	expect(await wait_until(func() -> bool: return sim.fossils.size() >= 1, 4.0), "the seam shatters and reveals the fossil")
	await wait_frames(20)
	await shot("practice_cascade")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 20.0), "past the authored stretch the tutorial ends by itself")
	expect(sim.fossils.size() == 1 and sim.fossils[0] == "fern", "the fern is found exactly once (T01)")
	expect(bool(Save.data["tutorial_complete"]), "tutorial completion is saved")
	expect(not sim.practice, "fuel and heat count from here")
	await shot("practice_done")

	step("touch-dug from one seam to the next (T03), then the auto-driller takes over")
	expect(await wait_until(func() -> bool: return sim.deepest >= 31, 10.0), "hands off, the drill carries on down past the first seam")
	expect(int(Save.data["session"]["row"]) == 30, "passing a seam saves a checkpoint")
	var cans_before := sim.fuel_cans
	var seam_cans: Array = sim.grid.chunk_meta(2)["fuel"]
	expect(await _dig_until(func() -> bool: return sim.deepest >= 61, 40.0), "touch-dug a whole stretch, down past the next seam")
	expect(sim.fuel_cans > cans_before, "steering by touch reached a fuel can on that seam (T03: refills within reach) - cans at columns %s, drill at %s" % [str(seam_cans.map(func(c: Vector2i) -> int: return c.x)), str(sim.cell)])
	expect(int(Save.data["session"]["row"]) == 60, "and the checkpoint moved down with it")
	expect(sim.fossils.count("fern") == 1, "still one fern: nothing is awarded twice (T01)")
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return sim.depth >= 75 or sim.dead, 60.0), "auto-driller reaches the clay beds")
	await wait_until(func() -> bool: return not sim.moving or sim.dead, 3.0)
	await shot("gameplay_1")
	await _check_drawing_matches_rules("clay beds")
	expect(await wait_until(func() -> bool: return (sim.depth >= 190 and sim.ore >= 70) or sim.depth >= 600 or sim.dead, 240.0), "auto-driller reaches the deep basalt with ore in hand")
	await shot("gameplay_2")
	await _check_drawing_matches_rules("deep basalt")
	_check_controls("mid-dig")
	expect(not sim.dead, "auto-driller is still digging")
	expect(sim.depth >= 190 and sim.score > sim.depth and sim.ore >= 60, "depth, ore and fossils are adding up (%d m, %d ore, %d fossils, score %d)" % [sim.depth, sim.ore, sim.fossils.size(), sim.score])

	step("pause freezes the dig; resume continues")
	await tap_node("PauseButton")
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "pause button pauses")
	var frozen_tick := sim.tick
	var frozen_fuel := sim.fuel
	await wait(1.5)
	expect(sim.tick == frozen_tick and sim.fuel == frozen_fuel, "the drill does not move and no fuel is used while the pause menu is open")
	audit_layout()
	await shot("paused")

	step("settings from the pause menu: the BOOST button can move to the left")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.3)
	await tap_node("LeftHandedToggle")
	expect(bool(Save.setting("left_handed")), "left-handed toggle switches on")
	await tap_node("DoneButton")
	await wait(0.3)
	await tap_node("ResumeButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "resume returns to PLAYING")
	await wait(0.5)
	expect(sim.tick > frozen_tick, "the dig runs again after resume")
	expect(hud.boost_button().get_center().x < vp.x * 0.5, "the BOOST button is now on the left")
	_check_controls("left-handed")
	await shot("left_handed")
	Save.set_setting("left_handed", false)
	hud.set_layout(false)

	step("back button pauses and resumes")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "back pauses during play")
	frozen_tick = sim.tick
	await wait(0.5)
	expect(sim.tick == frozen_tick, "the drill waits there as well")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "back again resumes")

	step("app sent to background auto-pauses")
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "backgrounding the app pauses the dig")
	expect(Save.flush(), "save is flushed on background")

	step("save & go home keeps the dig resumable from its last seam")
	var seam := (sim.deepest / sim.grid.rows_per_chunk) * sim.grid.rows_per_chunk
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.4)
	expect(find("NewRunButton") != null, "home offers CONTINUE DIG + New dig")
	audit_layout()
	await shot("home_continue")
	var saved_ore := int(Save.data["session"]["ore"])
	await tap_node("PlayButton")
	await wait_screen("game")
	sim = _sim()
	hud = _hud()
	expect(sim.deepest >= seam and sim.deepest <= seam + 3 and sim.ore >= saved_ore and sim.ore <= saved_ore + 80, "resumed at the last seam (row %d) with the ore it had there (%d)" % [seam, saved_ore])
	expect(App.state == "PLAYING" and sim.fuel >= sim.fuel_max * 0.6, "resumed straight into PLAYING with fuel to work with")
	await wait(0.4)
	await shot("resumed")

	step("nobody steering: the dig ends -> results; the finished dig is on disk (T06)")
	expect(await wait_until(func() -> bool: return sim.dead, 120.0), "left alone, the dig ends")
	expect(sim.game_overs == 1 and sim.death_reason in ["fuel", "heat"], "exactly one ending, by fuel or heat (%s)" % sim.death_reason)
	var ore := sim.ore
	var final_depth := sim.depth
	var fossils := sim.fossils.size()
	await wait_frames(20)
	await shot("dig_over")
	await wait_screen("results", 8.0)
	await wait(0.6)
	expect(App.state == "RESULTS", "state is RESULTS")
	audit_layout()
	expect(find("ReasonLabel") != null, "results explain why the dig ended")
	var shown := find("DepthValue") as Label
	expect(shown != null and shown.text == "%d m" % final_depth, "results show the depth reached (%s)" % (shown.text if shown != null else "?"))
	expect(int(Save.data["ore"]) == ore, "all the ore reached the garage account exactly once (%d)" % ore)
	expect(Progress.total_fossils(Save.data) == fossils, "and every fossil reached the museum (%d)" % fossils)
	var disk := SaveStore.new(Save.store.path, Save.store.defaults, Progress.SAVE_VERSION)
	disk.sanitize_fn = Progress.sanitize
	disk.load_data()
	expect(int(disk.data["total_runs"]) == 1 and int(disk.data["ore"]) == ore and int(disk.data["best_depth"]["casual"]) == final_depth, "the finished dig is already in the save file on disk (T06)")
	expect(find("RewardRow") != null and find("NewBestBadge") != null, "the ore banked and the new best are shown")
	await shot("results")

	step("retry starts a fresh dig")
	await tap_node("RetryButton")
	await wait_screen("game")
	sim = _sim()
	hud = _hud()
	expect(sim.depth <= 1 and sim.ore == 0 and sim.fossils.is_empty() and sim.heat < 1.0 and sim.fuel > sim.fuel_max * 0.9, "retry starts at the surface with a full tank and a cold drill")
	expect(App.state == "PLAYING", "no tutorial the second time")
	expect(int(Save.data["ore"]) == ore, "the garage account is unchanged (nothing banked twice)")

	step("pause menu: starting a new dig asks first, then really restarts")
	_game().set("autoplay", true)
	await wait_until(func() -> bool: return sim.depth >= 35 or sim.dead, 30.0)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await wait(0.3)
	audit_layout()
	await shot("confirm_new_dig")
	await tap_node("NoButton")
	await wait(0.3)
	expect(App.state == "PAUSED" and _sim() == sim, "'Keep digging' leaves the dig untouched")
	var in_hand := sim.ore
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING" and _sim() != sim and not App.transitioning, 4.0), "confirming starts a fresh dig")
	sim = _sim()
	expect(sim.depth <= 1 and sim.ore == 0, "the new dig starts from the surface")
	expect(int(Save.data["ore"]) == ore + in_hand and int(Save.data["total_runs"]) == 2, "the ore from the abandoned dig still reached the garage, and it counts as a dig")
	await wait(0.4)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")

	step("garage: ore buys an upgrade; what cannot be afforded stays as it is")
	var wallet := int(Save.data["ore"])
	await tap_node("GarageButton")
	await wait_screen("garage")
	await wait(0.5)
	audit_layout()
	var wallet_label := find("WalletLabel") as Label
	expect(wallet_label != null and wallet_label.text == str(wallet), "the garage shows the real ore account (%s)" % (wallet_label.text if wallet_label != null else "?"))
	await shot("garage")
	var cost := Progress.upgrade_cost(Save.data, "speed")
	expect(wallet >= cost, "enough ore for the first drill motor level (%d of %d)" % [wallet, cost])
	await tap_node("Action_speed")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	await wait(0.6)
	expect(Progress.level(Save.data, "speed") == 1 and int(Save.data["ore"]) == wallet - cost, "the drill motor is level 1 and %d ore was spent, once" % cost)
	wallet_label = find("WalletLabel") as Label
	expect(wallet_label != null and wallet_label.text == str(wallet - cost), "the account shows what is left")
	await shot("garage_bought")
	if int(Save.data["ore"]) < Progress.upgrade_cost(Save.data, "heat"):
		await tap_node("Action_heat")
		await wait(0.4)
		expect(Progress.level(Save.data, "heat") == 0, "an upgrade that cannot be afforded is not bought")
	App.handle_back()
	await wait_screen("home")

	step("the upgrade counts in a casual dig and never in the challenge")
	await tap_node("PlayButton")
	await wait_screen("game")
	sim = _sim()
	expect(absf(sim.speed - float(t["drill"]["speed"]) * (1.0 + float(t["upgrades"]["speed"]["step"]))) < 0.001, "a casual dig runs with the faster drill (%.2f)" % sim.speed)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.3)
	await tap_node("ModeChallengeButton")
	await wait(0.2)
	await tap_node("NewRunButton" if find("NewRunButton") != null else "PlayButton")
	await wait_screen("game")
	sim = _sim()
	expect(_game().get("session").mode == "challenge" and absf(sim.speed - float(t["drill"]["speed"])) < 0.001, "a challenge dig uses the stock drill (%.2f)" % sim.speed)
	expect(_game().get("session").seed_value == int(t["challenge_seed"]), "in the fixed challenge shaft")
	await wait(0.5)
	await shot("challenge")
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.3)
	await tap_node("ModeCasualButton")

	step("museum shows what was really found and can be decorated")
	await tap_node("MuseumButton")
	await wait_screen("museum")
	await wait(0.5)
	audit_layout()
	var count := find("FossilCount") as Label
	var have := Progress.total_fossils(Save.data)
	expect(count != null and count.text == str(have), "the museum counts the real fossils (%s)" % (count.text if count != null else "?"))
	expect(have >= 1 and find("DisplayCase") != null and str(Save.data["display"]["centre"]) != "", "the first fossil found is on the centre plinth")
	await shot("museum")
	if have >= 2 and Progress.owns(Save.data, "back_emerald"):
		await _scroll_to("Action_back_emerald")
		await tap_node("Action_back_emerald")
		await wait(0.4)
		expect(str(Save.data["display"]["backdrop"]) == "back_emerald", "an opened backdrop can be hung")
	else:
		await _scroll_to("Action_back_emerald")
		await tap_node("Action_back_emerald")
		await wait(0.4)
		expect(str(Save.data["display"]["backdrop"]) == "back_earth", "a backdrop that has not been earned cannot be hung")
	await _scroll_to("Action_back_night")
	await tap_node("Action_back_night")
	await wait(0.4)
	expect(Progress.owns(Save.data, "back_night") == (have >= 5), "the Night Gallery opens only with five fossils")
	await shot("museum_decorated")
	App.handle_back()
	await wait_screen("home")
	await wait(0.3)
	await shot("home_end")


func _scroll_to(node_name: String) -> void:
	var target := await wait_for(node_name)
	if target == null:
		return
	var p := target.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p != null:
		(p as ScrollContainer).ensure_control_visible(target)
		await wait(0.3)

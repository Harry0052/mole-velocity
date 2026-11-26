extends TestCase
## Boots the real main scene headless and walks the whole screen flow:
## BOOT -> HOME -> TUTORIAL -> PLAYING -> PAUSED -> PLAYING -> RESULTS -> PLAYING -> HOME.
## Checks that transitions are idempotent, that the dig answers real touch
## events, that the first dig cannot be lost, that pausing freezes the drill,
## that an idle drill scores nothing (blueprint T05), that bedrock stops it
## (T04) and that every finished dig is on disk exactly once (T06).


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


## A real touch event, delivered to the game screen's input handler.
func _touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	App.current.call("_unhandled_input", ev)


func _drag(index: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	App.current.call("_unhandled_input", ev)


func _disk() -> Dictionary:
	var store := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	return store.data


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.reset_for_tests()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add(main)
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq(App.screen_name, "home", "home screen is showing")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")

	# settings and the chosen mode persist
	Save.set_setting("reduced_motion", true)
	Save.set_setting("sfx", 0.25)
	Save.set_setting("left_handed", true)
	App.current.call("_set_mode", "challenge")
	ok(Save.flush(), "settings flushed to disk")
	var reread := _disk()
	eq(bool(reread["settings"]["reduced_motion"]), true, "reduced-motion setting survives a reload")
	near(float(reread["settings"]["sfx"]), 0.25, 0.001, "volume setting survives a reload")
	eq(bool(reread["settings"]["left_handed"]), true, "left-handed setting survives a reload")
	eq(str(reread["mode"]), "challenge", "the chosen mode survives a reload")
	Save.set_setting("reduced_motion", false)
	Save.set_setting("left_handed", false)
	App.current.call("_set_mode", "casual")

	# first dig: practice, which cannot be lost
	var navs := App.nav_count
	App.go("game", {})
	App.go("game", {})
	App.go("home")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "game screen loaded")
	eq(App.nav_count, navs + 1, "repeated go() calls during a transition are ignored")
	eq(App.state, "TUTORIAL", "a first dig starts in TUTORIAL")
	var sim: DrillSim = App.current.get("sim")
	ok(sim != null and not sim.dead and sim.practice, "a live practice dig is ready")
	eq(sim.cell, Vector2i(10, 2), "the drill waits at the surface, in the middle of the shaft")
	var before := sim.tick
	await frames(30)
	eq(sim.tick, before, "the dig does not start under the onboarding card")
	ok(App.top_modal() != null, "the onboarding card is showing")
	App.top_modal().close("go")
	ok(await _wait(func() -> bool: return sim.tick > 10), "closing the card starts the drill")

	# hands off: the drill digs down by itself and stops on the bedrock (T04); standing there scores nothing (T05)
	ok(await _wait(func() -> bool: return sim.blocked, 600), "left alone, the drill digs down until bedrock stops it")
	eq(sim.cell, Vector2i(10, 7), "it stands on the slab")
	eq(sim.grid.kind(10, 8), Tile.SOLID, "T04: which is still bedrock")
	var depth := sim.depth
	var score := sim.score
	await frames(300)
	eq(sim.depth, depth, "T05: five seconds of standing still add no depth")
	eq(sim.score, score, "T05: and no score")
	no(sim.dead, "and a practice dig is not lost by waiting")
	eq(App.state, "TUTORIAL", "still TUTORIAL")

	# real touch events: dragging a finger steers, a second finger boosts
	var view: ShaftView = App.current.get("view")
	var hud: GameHud = App.current.get("hud")
	var column_px := view.tile_px * view.unit / float(App.current.get("STEER_GAIN"))  # finger travel for one column
	var finger := Vector2(180, 520)
	_touch(0, finger, true)
	eq(sim.target_col, 10, "a finger resting on the screen does not move the target")
	_drag(0, finger + Vector2(column_px * 5.0, 0))
	ok(sim.steering, "dragging steers")
	eq(sim.target_col, 15, "five columns' worth of drag moves the target five columns")
	ok(await _wait(func() -> bool: return sim.cell.x == 15 and sim.cell.y >= 9, 400), "the drill digs across to it and then goes down past the slab")
	eq(sim.grid.kind(14, 8), Tile.SOLID, "without breaking the bedrock beside it")
	_drag(0, finger + Vector2(column_px * 2.0, 0))
	eq(sim.target_col, 12, "dragging back moves the target back")
	_drag(0, finger + Vector2(column_px * 60.0, 0))
	eq(sim.target_col, 19, "and it cannot be dragged out of the shaft")
	_drag(0, finger + Vector2(column_px * 57.0, 0))
	eq(sim.target_col, 16, "coming back from the wall takes effect at once")
	var boosts := sim.boosts
	_touch(1, hud.boost_button().get_center(), true)
	eq(sim.boosts, boosts + 1, "a second finger on BOOST boosts")
	ok(sim.steering, "without letting go of the steering")
	_touch(1, hud.boost_button().get_center(), false)
	_touch(0, finger, false)
	no(sim.steering, "lifting the steering finger lets the drill go straight down")
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 3600), "digging past the authored stretch hands over to PLAYING")
	ok(bool(Save.data["tutorial_complete"]), "tutorial completion is recorded")
	no(sim.practice, "fuel and heat count from here on")
	ok(sim.fossils.has("fern"), "the fern was found on the way")
	ok(await _wait(func() -> bool: return sim.depth >= 70, 3600), "the dig goes on, past the first seams")

	# pause freezes the dig; pausing twice shows one menu; resume continues
	App.pause()
	App.pause()
	eq(App.state, "PAUSED", "pause() enters PAUSED")
	eq(App.modal_count(), 1, "pausing twice opens only one pause menu")
	ok(tree.paused, "the scene tree is paused")
	var frozen := sim.tick
	var frozen_fuel := sim.fuel
	await frames(90)
	eq(sim.tick, frozen, "no simulation ticks while paused")
	eq(sim.fuel, frozen_fuel, "no fuel is used while the menu is open")
	App.resume()
	App.resume()
	ok(await _wait(func() -> bool: return App.state == "PLAYING" and not tree.paused), "resume() returns to PLAYING")
	ok(await _wait(func() -> bool: return sim.tick > frozen), "the dig carries on")

	# back button: pause, then resume
	App.handle_back()
	eq(App.state, "PAUSED", "back pauses during play")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.state == "PLAYING"), "back again resumes")

	# backgrounding the app pauses; the dig can be resumed from its last seam
	App.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	eq(App.state, "PAUSED", "app-pause notification pauses the dig")
	ok(Progress.has_resumable_session(Save.data), "and the dig is saved at its last seam, in case the app is closed now")
	ge(int(Save.data["session"]["row"]), 60, "the seam at row 60 or deeper")
	App.resume()
	await _wait(func() -> bool: return App.state == "PLAYING")

	# game over: exactly one trip to the result screen; T06: the finished dig is on disk, once
	App.current.set("autoplay", false)
	ok(await _wait(func() -> bool: return sim.dead, 7200), "with nobody steering or refuelling, the dig ends")
	ok(sim.death_reason in ["fuel", "heat"], "by fuel or heat (%s)" % sim.death_reason)
	var ore := sim.ore
	var final_depth := sim.depth
	var fossils := sim.fossils.size()
	ok(await _wait(func() -> bool: return App.screen_name == "results" and not App.transitioning, 600), "the result screen appears")
	eq(App.state, "RESULTS", "state is RESULTS")
	eq(App.state_log.count("PLAYING>RESULTS"), 1, "exactly one PLAYING>RESULTS transition")
	var disk := _disk()
	eq(int(disk["total_runs"]), 1, "T06: the finished dig is in the save file on disk")
	eq(int(disk["ore"]), ore, "T06: with its ore, exactly once")
	eq(int(disk["best_depth"]["casual"]), final_depth, "T06: and its depth as the best so far")
	eq(Progress.total_fossils(disk), fossils, "T06: and its fossils in the museum")
	no(bool(disk["session"]["active"]), "T06: no dig is left open in the file")

	# retry: a new dig from the surface, no tutorial the second time
	App.go("game", {})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "retry loads the game")
	var sim2: DrillSim = App.current.get("sim")
	ok(sim2 != sim, "retry creates a new simulation")
	eq(App.state, "PLAYING", "retry: straight into PLAYING")
	eq(sim2.depth + sim2.ore + sim2.fossils.size() + sim2.boosts, 0, "retry: counters at zero")
	near(sim2.heat, 0.0, 0.01, "retry: a cold drill")
	gt(sim2.fuel, sim2.fuel_max * 0.9, "retry: a full tank")
	no(sim2.practice, "retry: not practice")
	ok(await _wait(func() -> bool: return sim2.tick > 5), "retry: the dig is live")
	eq(int(Save.data["ore"]), ore, "the ore account is unchanged by the retry")

	# restarting from the pause menu banks the dig being left, once, and saves it
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return sim2.depth >= 40, 3600), "the new dig gets going")
	App.pause()
	App.current.call("restart")
	App.current.call("restart")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning and App.current.get("sim") != sim2), "restart loads a fresh dig")
	no(tree.paused, "and the game is not left paused")
	eq(int(_disk()["total_runs"]), 2, "T06: the dig that was restarted is on disk too, once")
	var sim3: DrillSim = App.current.get("sim")
	le(sim3.depth, 2, "the fresh dig starts at the surface")

	# leaving after a seam keeps the dig; CONTINUE resumes it
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return sim3.depth >= 70, 3600), "the fresh dig passes the seam at 60")
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "leaving from pause reaches home")
	eq(App.state, "HOME", "state is HOME")
	no(tree.paused, "the tree is unpaused after leaving")
	eq(App.modal_count(), 0, "no dialog is left open")
	eq(Engine.time_scale, 1.0, "time scale is normal")
	ok(Progress.has_resumable_session(Save.data), "the dig is waiting to be continued")
	var saved_row := int(Save.data["session"]["row"])
	var saved_ore := int(Save.data["session"]["ore"])
	eq(saved_row, 60, "from the last seam it passed")
	eq(int(Save.data["total_runs"]), 2, "and has not been banked")
	App.go("game", {"resume": true})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "CONTINUE loads the game")
	var sim4: DrillSim = App.current.get("sim")
	ok(sim4.deepest >= saved_row and sim4.deepest <= saved_row + 3, "resumed at that seam (row %d)" % sim4.deepest)
	eq(sim4.ore, saved_ore, "with its ore")
	eq(App.state, "PLAYING", "and playing")
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "home again")

	# the garage and the museum open and return
	App.go("garage")
	ok(await _wait(func() -> bool: return App.screen_name == "garage" and not App.transitioning), "the garage opens")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from the garage returns home")
	App.go("museum")
	ok(await _wait(func() -> bool: return App.screen_name == "museum" and not App.transitioning), "the museum opens")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from the museum returns home")

	App.reset_for_tests()
	Save.store.delete_files()

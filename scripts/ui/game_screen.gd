extends Screen
## The dig itself: owns the RunSession, turns touches (and keys) into steering
## and boosts, steps the simulation at a fixed 60 Hz and turns its events into
## sound, particles and HUD feedback. No game rules live here.
##
## Touch: drag anywhere to steer. The steering target starts on the drill's own
## column when a finger goes down and moves sideways by as much as the finger
## does, so it does not matter where on the screen the thumb rests or how the
## camera pans. Let go and the drill digs straight down. The BOOST button is a
## burst of speed that costs fuel. Keyboard: left / right (A / D) to steer,
## space to boost.

const REASON_TEXT := {"fuel": "OUT OF FUEL", "heat": "OVERHEATED"}
## Columns the target moves per tile-width of finger travel.
const STEER_GAIN := 1.25

var session: RunSession
var sim: DrillSim
var view: ShaftView
var hud: GameHud
var coach: Coach
var clock: SimClock = SimClock.new()
## When true the reference driller digs (demo / play-test bot).
var autoplay: bool = false

var _bot: DrillAutopilot
var _prev: Vector2 = Vector2.ZERO
## Where the steering finger has dragged the target to, in tile units across the shaft.
var steer_x: float = 0.0
var _steer_touch: int = -1
var _steer_at: Vector2 = Vector2.ZERO
var _boost_touches: Dictionary = {}
var _key_dir: int = 0
var _tutorial: bool = false
var _steered: bool = false
var _over: bool = false
var _over_left: float = 0.0
var _started: bool = false
var _intro: KitModal
var _hint_text: String = ""
var _hint_left: float = 0.0
var _results_sent: bool = false
var _flash: ColorRect
var _was_autoplay: bool = false
var _gem_run: int = 0
var _gem_clock: float = 0.0
var _blocked_told: int = 0


func _enter() -> void:
	GameData.ensure_loaded()
	var want_resume := bool(screen_args.get("resume", false)) and Progress.has_resumable_session(Save.data)
	_tutorial = not bool(Save.data["tutorial_complete"]) and not want_resume
	session = RunSession.resume(Save.data) if want_resume else RunSession.start_new(Save.data, _tutorial)
	sim = session.sim
	Save.commit()
	_bot = DrillAutopilot.new(sim)
	_prev = sim.pos()

	view = ShaftView.new()
	view.name = "ShaftView"
	add_child(view)

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Draw.alpha(Pal.CREAM, 0.0)
	add_child(_flash)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	hud.set_layout(bool(Save.setting("left_handed", false)))
	coach = Coach.new()
	coach.name = "Coach"
	add_child(coach)
	view.setup(sim)
	get_viewport().size_changed.connect(_on_resized)
	App.paused_changed.connect(_on_paused_changed)
	_on_resized()
	hud.refresh(sim)

	Audio.play_music("theme")
	App.set_state("TUTORIAL" if _tutorial else "PLAYING")
	if _tutorial and not bool(screen_args.get("skip_intro", false)):
		_show_intro()
	else:
		_started = true
		if session.resumed:
			hud.banner("DIG RESUMED", Pal.CREAM)
		elif session.mode == "challenge":
			hud.banner("CHALLENGE SHAFT", Pal.EMERALD)


func _on_resized() -> void:
	if view == null:
		return
	view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	view.update_view(0.0, 1.0, _prev)


func _on_paused_changed(paused: bool) -> void:
	if paused:
		_save_checkpoint()
	elif hud != null:
		hud.set_layout(bool(Save.setting("left_handed", false)))  # may have been changed in Settings
	_drop_touches()  # a finger lifted while the pause menu was open must not keep steering


## The short onboarding card shown before the very first dig.
func _show_intro() -> void:
	_intro = KitModal.new("Your first dig", true, 340.0)
	_intro.name = "IntroModal"
	for line in [["hand", "DRAG left and right to steer"], ["arrow_down", "The drill digs down by itself"], ["bulb", "Tap BOOST for a burst of speed"]]:
		var row := UI.hbox(14)
		var ic := KitIcon.new(str(line[0]), Pal.OCHER, 30)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var text := UI.label(str(line[1]), 18, Pal.CREAM, true, HORIZONTAL_ALIGNMENT_LEFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wrap inside the card on narrow phones
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_intro.add(row)
	_intro.add_button("Start digging", "primary", "go")
	App.push_modal(_intro)
	_intro.closed.connect(func(_r: String) -> void:
		_intro = null
		_started = true)
	var auto := create_tween()  # bound to this screen, so it cannot fire after the screen is gone
	auto.tween_interval(3.5)
	auto.tween_callback(func() -> void:
		if _intro != null and is_instance_valid(_intro):
			_intro.close("timeout"))


# ---- input -----------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _started or _over or autoplay or sim == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if hud.boost_button().grow(14.0).has_point(touch.position):
				_boost_touches[touch.index] = true
				sim.boost()
			elif _steer_touch < 0:
				_steer_touch = touch.index
				_steer_at = touch.position
				steer_x = float(sim.next_cell.x if sim.moving else sim.cell.x) + 0.5  # a resting finger changes nothing
		else:
			_boost_touches.erase(touch.index)
			if touch.index == _steer_touch:
				_steer_touch = -1
		_sync_input()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _steer_touch:
			steer_x = clampf(steer_x + (drag.position.x - _steer_at.x) * STEER_GAIN / (view.unit * view.tile_px), 0.0, float(sim.grid.width) - 0.01)
			_steer_at = drag.position
			_steered = true
			_sync_input()
	elif event is InputEventKey and not (event as InputEventKey).echo:
		var key := event as InputEventKey
		if key.pressed and key.physical_keycode in [KEY_SPACE, KEY_UP, KEY_W, KEY_ENTER, KEY_SHIFT]:
			sim.boost()
		_key_dir = 0
		if Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A):
			_key_dir -= 1
		if Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D):
			_key_dir += 1
		if _key_dir != 0:
			_steered = true
		_sync_input()


## The drill heads for the column the finger has dragged the target to (or the way a held key points).
func _sync_input() -> void:
	if _steer_touch >= 0:
		sim.steer_to(steer_x)
	elif _key_dir != 0:
		sim.steer_column(0 if _key_dir < 0 else sim.grid.width - 1)
	else:
		sim.release()
	hud.set_boost_down(not _boost_touches.is_empty())


func _drop_touches() -> void:
	_steer_touch = -1
	_boost_touches.clear()
	_key_dir = 0
	if sim != null and not autoplay:
		sim.release()
	if hud != null:
		hud.set_boost_down(false)


func on_back() -> bool:
	return false  # default handling: dialogs close first, otherwise App pauses the dig


# ---- frame loop -------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	_gem_clock += delta
	if _over:
		_over_left -= delta
		view.update_view(delta, 1.0, sim.pos())
		if _over_left <= 0.0:
			_after_end()
		return
	if _was_autoplay and not autoplay:
		_sync_input()  # the reference driller let go of the controls: only real touches count again
	_was_autoplay = autoplay
	if _started:
		var steps := clock.advance(delta)
		for i in steps:
			if autoplay:
				_bot.act()
			_prev = sim.pos()
			sim.step()
			_drain_events()
			if sim.dead:
				break
		if steps > 0 and not sim.dead and session.maybe_checkpoint(Save.data):
			Save.commit()
	view.update_view(delta, clock.alpha() if _started else 1.0, _prev)
	hud.refresh(sim)
	_update_coach(delta)


func _drain_events() -> void:
	if sim.events.is_empty():
		return
	var events := sim.events.duplicate()
	sim.events.clear()
	for e in events:
		_on_event(e)


func _tile_centre(c: Vector2i) -> Vector2:
	return Vector2(c) + Vector2(0.5, 0.5)


func _on_event(e: Dictionary) -> void:
	var at: Vector2i = e.get("cell", sim.cell)
	var reduced := App.reduced_motion()
	match str(e["type"]):
		"break":
			var kind := int(e["kind"])
			var pal := DigArt.band_colors(sim.grid.band_index(at.y))
			var col := Color("CDEBE3") if kind == Tile.BRITTLE else Color(str(pal.get(Tile.NAMES[kind], pal["soft"])))
			if bool(e["by_drill"]):
				Audio.play("dig_hard" if kind == Tile.HARD else "dig", -9.0 if kind != Tile.HARD else -5.0, 1.0, 0.08)
				view.fx.emit(view.fx_at(_tile_centre(at)), 5 if kind != Tile.HARD else 9, [col, Draw.darken(col, 0.2)], 110.0, 0.35, 420.0, Burst.Shape.SQUARE, 4.0)
				if kind == Tile.HOT:
					Audio.play("sizzle", -4.0)
					hud.pop(view.world_to_screen(_tile_centre(at)) + Vector2(0, -30), "HOT ROCK!", Pal.LAVA, 18.0)
			else:  # a tile of a fracturing seam
				Audio.play("crack", -8.0, 1.0, 0.15)
				view.fx.emit(view.fx_at(_tile_centre(at)), 6, [col, Color.WHITE], 170.0, 0.5, 380.0, Burst.Shape.SQUARE, 4.5)
		"cascade":
			# the signature moment: the whole seam shatters
			Audio.play("cascade")
			App.haptic(30)
			if not reduced:
				view.shake(5.0, 0.3)
			hud.pop(view.world_to_screen(_tile_centre(at)) + Vector2(0, -40), "BREAKTHROUGH!", Pal.ICE, 22.0)
		"gem":
			_gem_run = _gem_run + 1 if _gem_clock < 1.2 else 0
			_gem_clock = 0.0
			Audio.play("gem", -4.0, 1.0 + 0.06 * float(mini(_gem_run, 8)))
			var info := GameData.find("gems", str(e["id"]))
			view.fx.sparkle(view.fx_at(_tile_centre(at)), Pal.hex(info.get("color", "FFFFFF")), 6)
			hud.pop(view.world_to_screen(_tile_centre(at)) + Vector2(0, -26), "%s +%d" % [str(info.get("name", "Gem")), int(e["value"])], Pal.hex(info.get("color", "FFFFFF")), 17.0)
		"fuel":
			Audio.play("fuel")
			App.haptic(15)
			hud.pop(view.world_to_screen(_tile_centre(at)) + Vector2(0, -26), "FUEL +%d" % int(round(float(e["gain"]))), Pal.OCHER, 19.0)
		"fossil":
			Audio.play("fossil")
			App.haptic(40)
			var fossil := GameData.find("fossils", str(e["id"]))
			hud.banner("FOSSIL: %s" % str(fossil.get("name", "Fossil")).to_upper(), Pal.CREAM)
			view.fx.confetti(view.fx_at(_tile_centre(at)), [Pal.CREAM, Pal.OCHER, Pal.EMERALD], 22)
			if not reduced:
				_flash_screen(Pal.CREAM, 0.25, 0.4)
		"boost":
			Audio.play("boost")
			App.haptic(20)
		"boost_denied":
			Audio.play("deny", -8.0)
			hud.deny()
			if bool(e["fuel"]):
				_show_hint("Not enough fuel to boost.", 1.6)
		"hot":
			Audio.play("alarm")
			App.haptic(25)
			_show_hint("Too hot! Leave the hard rock to cool down.", 2.4)
		"blocked":
			Audio.play("clunk", -6.0)
			_blocked_told += 1
			if _blocked_told <= 3 or bool(e["lava"]):
				_show_hint("Lava below! Steer away, it burns." if bool(e["lava"]) else "Bedrock. Drag sideways to go round.", 2.2)
		"band":
			Audio.play("band")
			var band: Dictionary = GameData.bands()[int(e["index"])]
			hud.banner(str(band["name"]).to_upper(), Pal.OCHER)
		"seam":
			if _tutorial:
				pass
			elif session.maybe_checkpoint(Save.data):
				Save.commit()
		"die":
			_on_end(str(e["reason"]))


func _flash_screen(color: Color, alpha: float, secs: float) -> void:
	_flash.color = Draw.alpha(color, alpha)
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, secs)


func _save_checkpoint() -> void:
	# a dig can only be resumed from a seam it has passed; in between, the last seam's checkpoint stands
	if session != null and not session.is_finished() and not sim.dead and session.maybe_checkpoint(Save.data):
		Save.commit()


func _on_end(reason: String) -> void:
	_drop_touches()
	Engine.time_scale = 1.0
	Audio.play("fail_" + reason)
	App.haptic(60)
	coach.hide_hint()
	hud.banner(str(REASON_TEXT.get(reason, "DIG OVER")), Pal.LAVA)
	if reason == "heat":
		view.fx.emit(view.fx_at(sim.pos() + Vector2(0.5, 0.5)), 16, [Pal.LAVA, Pal.OCHER, Pal.CREAM], 220.0, 0.6, 300.0, Burst.Shape.STAR, 5.0)
		if not App.reduced_motion():
			view.shake(8.0, 0.35)
			_flash_screen(Pal.LAVA, 0.3, 0.4)
	_over = true
	_over_left = 1.2


func _after_end() -> void:
	if _results_sent:
		return
	_results_sent = true
	var summary := session.summary()
	var banked := session.finish(Save.data)
	Save.flush()  # every finished dig is on disk before the result screen shows
	App.set_state("RESULTS")
	App.go("results", {"summary": summary, "banked": banked})


## Pause-menu actions (see main.gd for the menu itself).
func restart() -> void:
	if _results_sent:
		return
	_results_sent = true
	session.finish(Save.data)
	Save.flush()
	App.go("game", {})


func leave_to_home() -> void:
	_save_checkpoint()
	Save.flush()
	App.go("home")


# ---- tutorial / hints ----------------------------------------------------------------
func _show_hint(text: String, secs: float) -> void:
	_hint_text = text
	_hint_left = secs


func _update_coach(delta: float) -> void:
	# hints sit at the bottom beside the BOOST button, well below the drill
	var boost := hud.boost_button()
	var x0 := boost.end.x + 12.0 if hud.left_handed else 16.0
	var x1 := size.x - 16.0 if hud.left_handed else boost.position.x - 12.0
	coach.max_width = maxf(120.0, x1 - x0 - 36.0)
	coach.font_size = 16.0
	coach.margin_bottom = float(App.safe_margins().get("bottom", 0.0)) + 14.0
	var anchor := Vector2((x0 + x1) * 0.5, boost.position.y - 96.0 + 6.0)  # the bubble hangs 96 px below its anchor
	_hint_left = maxf(0.0, _hint_left - delta)
	if _tutorial and _started and not sim.dead:
		if session.past_tutorial():
			_tutorial = false
			session.end_tutorial()
			Save.data["tutorial_complete"] = true
			Save.commit()
			App.set_state("PLAYING")
			Audio.play("tutorial_done")
			hud.banner("YOU CAN DIG!", Pal.EMERALD)
			_show_hint("Fuel and heat count from here. Refill at every dotted seam.", 3.6)
		else:
			var row := sim.cell.y
			var text := ""
			if row < 8:
				text = "DRAG left or right to steer round the bedrock." if not _steered or sim.blocked else "The drill digs down by itself."
			elif row < 15:
				text = "Steer to the fuel can to top up the tank." if sim.fuel_cans == 0 else "Hard rock ahead: it heats the drill."
			elif row < 21:
				text = "Tap BOOST to punch through hard rock." if sim.boosts == 0 else "Brittle rock shatters. Something is inside!"
			if not text.is_empty() and _hint_left <= 0.0:
				coach.show_hint(text, anchor, "none", "below")
				return
	if _hint_left > 0.0:
		coach.show_hint(_hint_text, anchor, "none", "below")
		return
	coach.hide_hint()

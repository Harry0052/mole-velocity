extends TestCase
## The museum save and the garage: every finished dig is saved exactly once
## (blueprint T06), upgrades, the two modes, museum decoration, resume, and
## repair of bad data.


func _fresh() -> Dictionary:
	GameData.ensure_loaded()
	var d: Dictionary = Progress.DEFAULTS.duplicate(true)
	d["settings"] = {"music": 0.7, "sfx": 1.0, "haptics": true, "reduced_motion": false, "large_text": false, "left_handed": false}
	d["tutorial_complete"] = false
	d["completed_level_ids"] = []
	return d


## Digs with the reference driller down to `depth`, then stops steering on purpose until the run ends.
func _dig_and_fail(session: RunSession, d: Dictionary, depth: int) -> void:
	var bot := DrillAutopilot.new(session.sim)
	for i in 120000:
		if session.sim.dead or session.sim.depth >= depth:
			break
		bot.act()
		session.sim.step()
		session.maybe_checkpoint(d)
	session.sim.release()
	session.sim.fuel = minf(session.sim.fuel, 6.0)  # nearly dry: the run ends within a couple of seconds
	for i in 3000:
		if session.sim.dead:
			break
		session.sim.step()


func test_t06_every_finished_run_is_saved_exactly_once() -> void:
	var path := temp_path("museum")
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	eq(store.load_data(), SaveStore.STATUS_NEW, "first launch starts from defaults")
	var d := store.data
	var totals := {"ore": 0, "fossils": 0, "runs": 0}
	var best := 0
	for run in 3:
		var session := RunSession.start_new(d)
		_dig_and_fail(session, d, 70 + run * 45)
		var sim := session.sim
		ok(sim.dead, "dig %d ends (%s at %d m)" % [run + 1, sim.death_reason, sim.depth])
		var before := int(d["ore"])
		var receipt := session.finish(d)
		ok(bool(receipt["banked"]), "dig %d is banked" % (run + 1))
		eq(int(receipt["ore"]), sim.ore, "dig %d: all its ore is paid out" % (run + 1))
		eq(int(d["ore"]), before + sim.ore, "dig %d: into the garage account" % (run + 1))
		eq(session.finish(d), receipt, "dig %d: finishing twice returns the same receipt" % (run + 1))
		no(bool(Progress.bank_run(d, session.summary())["banked"]), "dig %d: banking the summary again is refused" % (run + 1))
		no(bool(Progress.bank_interrupted(d)["banked"]), "dig %d: nor can it be banked as an interrupted dig" % (run + 1))
		eq(int(d["ore"]), before + sim.ore, "dig %d: so the ore is there exactly once" % (run + 1))
		totals["ore"] += sim.ore
		totals["fossils"] += sim.fossils.size()
		totals["runs"] += 1
		best = maxi(best, sim.depth)
		# the save on disk is up to date after every finished dig, not just at the end
		ok(store.save_data(), "dig %d: saved" % (run + 1))
		var disk := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
		disk.sanitize_fn = Progress.sanitize
		eq(disk.load_data(), SaveStore.STATUS_OK, "dig %d: the file reads back cleanly" % (run + 1))
		eq(int(disk.data["total_runs"]), int(totals["runs"]), "dig %d: the file holds %d finished digs" % [run + 1, int(totals["runs"])])
		eq(int(disk.data["ore"]), int(totals["ore"]), "dig %d: and all the ore so far" % (run + 1))
		eq(int(disk.data["best_depth"]["casual"]), best, "dig %d: and the best depth" % (run + 1))
		eq(Progress.total_fossils(disk.data), int(totals["fossils"]), "dig %d: and every fossil" % (run + 1))
		no(Progress.has_resumable_session(disk.data), "dig %d: with no dig left open" % (run + 1))
	gt(float(int(totals["ore"])), 50.0, "the three digs brought back ore (%d)" % int(totals["ore"]))
	var gems := 0
	for id in d["museum_gems"]:
		gems += int(d["museum_gems"][id])
	gt(float(gems), 0.0, "and gems for the museum (%d)" % gems)
	store.delete_files()


func test_a_dig_closed_part_way_resumes_and_still_pays_out_once() -> void:
	var path := temp_path("resume")
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	var d := store.data
	var session := RunSession.start_new(d)
	var bot := DrillAutopilot.new(session.sim)
	var saves := 0
	for i in 120000:
		if session.sim.depth >= 100:
			break
		bot.act()
		session.sim.step()
		if session.maybe_checkpoint(d):
			saves += 1
	eq(saves, 3, "a checkpoint at each seam passed (30, 60 and 90)")
	eq(int(d["session"]["row"]), 90, "the last one at the seam at row 90")
	var held := int(d["session"]["ore"])
	gt(float(held), 0.0, "with %d ore in hand" % held)
	ok(store.save_data(), "saved as the app goes to the background")
	var next := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	next.sanitize_fn = Progress.sanitize
	eq(next.load_data(), SaveStore.STATUS_OK, "loads")
	var d2 := next.data
	ok(Progress.has_resumable_session(d2), "the dig is offered for resuming")
	eq(int(d2["ore"]), 0, "its ore is not banked yet")
	var resumed := RunSession.resume(d2)
	ok(resumed.resumed, "resumed")
	eq(resumed.run_id, session.run_id, "the same dig")
	eq(resumed.sim.cell.y, 90, "at the seam it had reached")
	eq(resumed.sim.ore, held, "with its ore")
	eq(resumed.sim.depth, 88, "and its depth")
	eq(resumed.grid.kind(3, 95), session.grid.kind(3, 95) if session.grid.first_row() <= 95 else resumed.grid.kind(3, 95), "in the same shaft")
	_dig_and_fail(resumed, d2, 150)
	var receipt := resumed.finish(d2)
	ok(bool(receipt["banked"]), "the resumed dig is banked when it ends")
	eq(int(d2["ore"]), resumed.sim.ore, "once, with what was found before and after the break")
	ge(resumed.sim.ore, held, "nothing found before the break was lost")
	eq(int(d2["total_runs"]), 1, "and it counts as one dig")
	# starting a new dig instead banks the abandoned one first
	var d3 := _fresh()
	var lost := RunSession.start_new(d3)
	var bot3 := DrillAutopilot.new(lost.sim)
	for i in 120000:
		if lost.sim.depth >= 70:
			break
		bot3.act()
		lost.sim.step()
		lost.maybe_checkpoint(d3)
	var at_seam := int(d3["session"]["ore"])
	var fresh := RunSession.start_new(d3)
	eq(int(d3["ore"]), at_seam, "starting a new dig banks what the abandoned one had at its last seam")
	eq(int(d3["total_runs"]), 1, "as a dig")
	eq(int(d3["best_depth"]["casual"]), 58, "with the depth of that seam")
	ne(fresh.run_id, lost.run_id, "and the new dig is a different one")
	no(bool(lost.finish(d3)["banked"]), "the abandoned dig cannot pay out a second time")
	eq(int(d3["ore"]), at_seam, "so the ore is there exactly once")
	store.delete_files()


func test_the_first_dig_is_practice_and_is_not_checkpointed() -> void:
	var d := _fresh()
	var session := RunSession.start_new(d, true)
	ok(session.sim.practice, "the first dig cannot be lost")
	ok(bool(d["session"]["lead"]), "the save remembers that this shaft starts with the authored dig")
	no(session.past_tutorial(), "not past it yet")
	var bot := DrillAutopilot.new(session.sim)
	for i in 60000:
		if session.past_tutorial():
			break
		bot.act()
		session.sim.step()
		no(session.maybe_checkpoint(d), "no checkpoints during the first dig")
	ok(session.past_tutorial(), "the driller gets through it")
	eq(session.sim.fossils, ["fern"] as Array[String], "finding the fern on the way")
	ge(session.sim.fuel_cans, 1, "and the fuel can")
	session.end_tutorial()
	no(session.sim.practice, "after it, fuel and heat count")
	for i in 6000:
		bot.act()
		session.sim.step()
		if session.maybe_checkpoint(d):
			break
	eq(int(d["session"]["row"]), 30, "and checkpoints begin with the first seam")
	var resumed := RunSession.resume(d)
	eq(resumed.grid.kind(10, 8), Tile.SOLID if resumed.grid.first_row() <= 8 else Tile.AIR, "a resume rebuilds the same shaft, authored rows included")
	no(resumed.sim.practice, "but is not practice any more")


func test_garage_upgrades_cost_ore_and_only_help_in_casual_digs() -> void:
	var t := DrillFixtures.tuning()
	var d := _fresh()
	var stock := Progress.stats_for(d, "casual")
	eq(float(stock["speed"]), float(t["drill"]["speed"]), "a new save has the stock drill")
	eq(float(stock["heat_max"]), float(t["heat"]["max"]), "and the stock heat limit")
	eq(Progress.buy_upgrade(d, "speed"), "poor", "no ore, no upgrade")
	eq(Progress.level(d, "speed"), 0, "level unchanged")
	eq(Progress.buy_upgrade(d, "warp_drive"), "unknown", "unknown upgrades cannot be bought")
	var first_cost := Progress.upgrade_cost(d, "speed")
	eq(first_cost, int(t["upgrades"]["speed"]["costs"][0]), "the first level costs what the table says")
	d["ore"] = first_cost + 5
	eq(Progress.buy_upgrade(d, "speed"), "ok", "enough ore buys a level")
	eq(int(d["ore"]), 5, "and is spent")
	eq(Progress.level(d, "speed"), 1, "level 1")
	gt(Progress.upgrade_cost(d, "speed"), first_cost, "the next level costs more")
	eq(Progress.buy_upgrade(d, "speed"), "poor", "which 5 ore does not cover")
	d["ore"] = 100000
	var bought := 1
	while Progress.buy_upgrade(d, "speed") == "ok":
		bought += 1
	eq(bought, Progress.max_level("speed"), "it tops out at level %d" % Progress.max_level("speed"))
	eq(Progress.upgrade_cost(d, "speed"), -1, "a maxed upgrade has no price")
	eq(Progress.buy_upgrade(d, "speed"), "max", "and cannot be bought again")
	var spent := 0
	for c in t["upgrades"]["speed"]["costs"]:
		spent += int(c)
	eq(int(d["ore"]), 100000 + first_cost + 5 - 5 - spent + 0, "every level was charged exactly once")
	eq(Progress.buy_upgrade(d, "heat"), "ok", "the heat sink is bought separately")
	# casual digs use the upgrades...
	var tuned := Progress.stats_for(d, "casual")
	near(float(tuned["speed"]), float(t["drill"]["speed"]) * (1.0 + float(t["upgrades"]["speed"]["step"]) * float(Progress.max_level("speed"))), 0.001, "casual: the drill is faster")
	near(float(tuned["heat_max"]), float(t["heat"]["max"]) + float(t["upgrades"]["heat"]["step"]), 0.001, "casual: the heat limit is higher")
	d["mode"] = "casual"
	var casual := RunSession.start_new(d)
	near(casual.sim.speed, float(tuned["speed"]), 0.001, "and a casual dig really runs with them")
	near(casual.sim.heat_max, float(tuned["heat_max"]), 0.001, "both of them")
	# ...the challenge never does
	var fixed := Progress.stats_for(d, "challenge")
	eq(float(fixed["speed"]), float(t["drill"]["speed"]), "challenge: the stock drill, whatever is in the garage")
	eq(float(fixed["heat_max"]), float(t["heat"]["max"]), "challenge: the stock heat limit")
	d["mode"] = "challenge"
	var challenge := RunSession.start_new(d)
	eq(challenge.mode, "challenge", "a challenge dig")
	eq(challenge.sim.speed, float(t["drill"]["speed"]), "runs on fixed stats")
	eq(challenge.seed_value, int(t["challenge_seed"]), "in the same shaft every time")
	eq(RunSession.start_new(d).seed_value, int(t["challenge_seed"]), "every time")
	# bests are kept per mode
	Progress.bank_run(d, {"run_id": Progress.begin_run(d), "mode": "challenge", "depth": 140, "score": 300, "ore": 20, "gems": {}, "fossils": []})
	d["mode"] = "casual"
	Progress.bank_run(d, {"run_id": Progress.begin_run(d), "mode": "casual", "depth": 260, "score": 700, "ore": 30, "gems": {}, "fossils": []})
	eq(int(d["best_depth"]["challenge"]), 140, "the challenge best is its own")
	eq(int(d["best_depth"]["casual"]), 260, "next to the casual best")
	var seeds := {}
	for run_id in range(1, 200):
		var seed_value := Progress.seed_for_run(run_id, "casual")
		ok(seed_value >= 1 and seed_value <= int(t["seed_pool"]), "casual run %d uses a pooled seed" % run_id)
		seeds[seed_value] = true
	eq(seeds.size(), int(t["seed_pool"]), "and every pooled seed gets used")


func test_the_museum_fills_up_and_can_be_decorated() -> void:
	var d := _fresh()
	eq(Progress.total_fossils(d), 0, "an empty museum")
	no(Progress.set_centre(d, "fern"), "a fossil that has not been found cannot be put on show")
	no(Progress.set_backdrop(d, "back_emerald"), "a backdrop that has not been earned cannot be used")
	var first := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "mode": "casual", "depth": 80, "score": 200, "ore": 22, "gems": {"quartz": 2, "amber": 1}, "fossils": ["fern"]})
	eq(first["fossils"], ["fern"], "the dig's fossil goes to the museum")
	eq(Progress.fossil_count(d, "fern"), 1, "one fern")
	eq(Progress.gem_count(d, "quartz"), 2, "two quartz")
	eq(Progress.gem_count(d, "amber"), 1, "one amber")
	eq(str(d["display"]["centre"]), "fern", "the first fossil ever found goes on the centre plinth by itself")
	ok((first["unlocked"] as Array).is_empty(), "one fossil opens no backdrop yet")
	eq(int(Progress.next_unlock(d)["need"]), 2, "the next backdrop needs 2 fossils")
	var second := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "mode": "casual", "depth": 200, "score": 500, "ore": 60, "gems": {"emerald": 1, "moonstone": 9}, "fossils": ["trilobite", "dragon", 7]})
	eq(second["fossils"], ["trilobite"], "only real fossils are accepted")
	eq(Progress.total_fossils(d), 2, "two fossils in the museum")
	no((d["museum_gems"] as Dictionary).has("moonstone"), "and only real gems")
	eq(str(second["unlocked"][0]["id"]), "back_emerald", "two fossils open the Emerald Hall")
	ok(Progress.set_backdrop(d, "back_emerald"), "which can now be used")
	eq(str(d["display"]["backdrop"]), "back_emerald", "and is")
	ok(Progress.set_centre(d, "trilobite"), "the trilobite can take the centre plinth")
	eq(str(d["display"]["centre"]), "trilobite", "and does")
	no(Progress.set_backdrop(d, "back_night"), "the Night Gallery is still locked")
	var third := Progress.bank_run(d, {"run_id": Progress.begin_run(d), "mode": "casual", "depth": 90, "score": 100, "ore": 0, "gems": {}, "fossils": []})
	ok((third["unlocked"] as Array).is_empty(), "nothing is announced twice")
	eq((d["unlocked_content_ids"] as Array).count("back_emerald"), 1, "and nothing is listed twice")
	no(bool(third["new_best"]), "a shallower dig is not a new best")
	ok(bool(second["new_best"]), "the deeper one was")


func test_sanitize_repairs_bad_save_data() -> void:
	var d := _fresh()
	d["ore"] = -30
	d["lifetime_ore"] = 400
	d["mode"] = "speedrun"
	d["best_depth"] = {"casual": -5, "challenge": 120.0, "hard": 9}
	d["upgrades"] = {"speed": 99, "heat": -2, "lasers": 3}
	d["museum_gems"] = {"quartz": 4, "moonstone": 2, "ruby": "lots"}
	d["museum_fossils"] = {"fern": 3, "trilobite": 3, "dragon": 1}
	d["display"] = {"backdrop": "back_night", "centre": "dragon"}
	d["unlocked_content_ids"] = []
	d["session"]["active"] = true
	d["session"]["run_id"] = 0
	d["session"]["col"] = 500
	d["session"]["fuel"] = -9.0
	d["session"]["gems"] = {"quartz": 2, "glass": 4}
	d["session"]["fossils"] = ["fern", "yeti", 3]
	d["session"]["mode"] = "turbo"
	d["next_run_id"] = -7
	Progress.sanitize(d)
	eq(int(d["ore"]), 0, "negative ore is clamped")
	eq(int(d["lifetime_ore"]), 400, "valid counts are kept")
	eq(str(d["mode"]), "casual", "an unknown mode falls back to casual")
	eq(d["best_depth"], {"casual": 0, "challenge": 120}, "bests are clamped and unknown modes dropped")
	eq(Progress.level(d, "speed"), Progress.max_level("speed"), "an upgrade level above the top is clamped to the top")
	eq(Progress.level(d, "heat"), 0, "a negative level is clamped to zero")
	no((d["upgrades"] as Dictionary).has("lasers"), "unknown upgrades are dropped")
	eq(d["museum_gems"], {"quartz": 4}, "unknown gems and bad counts are dropped")
	eq(d["museum_fossils"], {"fern": 3, "trilobite": 3}, "unknown fossils are dropped")
	for id in ["back_earth", "back_emerald", "back_night"]:
		ok(Progress.owns(d, id), "%s is restored: six fossils have earned it" % id)
	eq(str(d["display"]["backdrop"]), "back_night", "so the chosen backdrop is kept")
	eq(str(d["display"]["centre"]), "", "a centre piece that does not exist is removed")
	no(bool(d["session"]["active"]), "a session with no valid run id is closed")
	eq(int(d["session"]["col"]), 19, "session column clamped into the shaft")
	eq(float(d["session"]["fuel"]), 0.0, "session fuel clamped")
	eq(d["session"]["gems"], {"quartz": 2}, "session gems cleaned")
	eq(d["session"]["fossils"], ["fern"], "session fossils cleaned")
	ge(int(d["next_run_id"]), 1, "run ids stay positive")
	var session := RunSession.start_new(d)
	ok(session.sim != null and not session.sim.dead, "and the game starts from the repaired save")
	# a garbage file on disk falls back to defaults without crashing
	var path := temp_path("garbage")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{\"ore\": \"heaps\", \"upgrades\": [1, 2], \"session\": \"yes\", \"display\": 4")
	f.close()
	var store := SaveStore.new(path, _fresh(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	store.load_data()
	eq(int(store.data["ore"]), 0, "a broken file gives an empty account")
	eq(Progress.level(store.data, "speed"), 0, "and the stock drill")
	store.delete_files()

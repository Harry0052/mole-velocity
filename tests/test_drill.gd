extends TestCase
## Rules of the dig: the drill motor, breaking tiles, heat and fuel, pickups and
## the brittle-seam cascade (blueprint T01, T02, T04 and T05 at the simulation level).


func test_t01_tile_destruction_never_double_awards() -> void:
	var t := DrillFixtures.tuning()
	# a gem tile, drilled: one gem, one event, and the tile is gone for good
	var s := DrillFixtures.sim_in(["..q..", "....."])
	DrillFixtures.step_until(s, func() -> bool: return s.cell.y >= 4, 200)
	eq(int(s.gems["quartz"]), 1, "drilling the quartz tile gives one quartz")
	eq(s.ore, 5, "worth its 5 ore")
	eq(DrillFixtures.count_events(s, "gem"), 1, "announced once")
	eq(s.grid.kind(2, 3), Tile.AIR, "the tile is open now")
	eq(s.grid.item(2, 3), Tile.ITEM_NONE, "and holds nothing")
	eq(s.grid.take(2, 3), Vector2i(Tile.AIR, Tile.ITEM_NONE), "taking it again hands back nothing")
	s._destroy(Vector2i(2, 3), true)
	s._destroy(Vector2i(2, 3), false)
	eq(int(s.gems["quartz"]), 1, "breaking an already broken tile awards nothing")
	eq(s.tiles_broken, 2, "and is not counted as a broken tile (two tiles were really drilled)")
	# the drill and a cascade reach the same tile: whichever is first, the fossil is awarded once
	for delay in range(1, 16):
		var slow: Dictionary = t.duplicate(true)
		slow["cascade_ticks"] = delay
		var c := DrillFixtures.sim_in(["bbbbb", "bbFbb", "bbbbb"], 2, slow)
		DrillFixtures.step_until(c, func() -> bool: return c.cell.y >= 6, 400)
		DrillFixtures.step(c, 80)
		eq(c.fossils.size(), 1, "cascade %d ticks per tile: exactly one fossil" % delay)
		eq(DrillFixtures.count_events(c, "fossil"), 1, "cascade %d ticks per tile: announced once" % delay)
		eq(DrillFixtures.broken(c, Tile.BRITTLE), 15, "cascade %d ticks per tile: each of the 15 brittle tiles broke once" % delay)
		eq(c.score, c.depth + int(t["score"]["fossil"]), "cascade %d ticks per tile: and it scores once" % delay)
	# two fronts of one cascade meet at the fossil
	var ring := DrillFixtures.sim_in(["bbbbb", "b###b", "bbFbb"])
	ring.steer_column(0)  # keep the drill out of the way: only the cascade reaches the far side
	DrillFixtures.step(ring, 240)
	eq(ring.fossils.size(), 1, "a ring-shaped seam delivers its fossil once, though the fracture arrives from both sides")
	eq(DrillFixtures.broken(ring, Tile.BRITTLE), 12, "every brittle tile of the ring broke exactly once")
	# on a real shaft: everything that vanished was paid for exactly once, and nothing else was paid
	for seed_value in [3, 11, 26]:
		var sim := DrillFixtures.sim_on(seed_value)
		sim.pruning = false
		sim.practice = true
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		for i in 9000:
			if i % 37 == 0:
				if rng.randf() < 0.75:
					sim.steer_column(rng.randi_range(0, 19))
				else:
					sim.release()
			if rng.randf() < 0.01:
				sim.boost()
			sim.step()
		var untouched := GameData.make_grid(seed_value)
		var gone := {"gem": 0, "fuel": 0, "fossil": 0}
		for y in range(0, sim.grid.last_row() + 1):
			for x in sim.grid.width:
				var item := untouched.item(x, y)
				if item != Tile.ITEM_NONE and sim.grid.kind(x, y) == Tile.AIR:
					gone["gem" if Tile.is_gem(item) else ("fuel" if item == Tile.ITEM_FUEL else "fossil")] += 1
				elif item != Tile.ITEM_NONE:
					eq(sim.grid.item(x, y), item, "seed %d: an unbroken tile still holds its item" % seed_value)
		var got := 0
		for id in sim.gems:
			got += int(sim.gems[id])
		gt(float(got), 5.0, "seed %d: the wandering drill found gems (%d)" % [seed_value, got])
		eq(got, int(gone["gem"]), "seed %d: gems awarded = gem tiles broken" % seed_value)
		eq(sim.fuel_cans, int(gone["fuel"]), "seed %d: fuel cans awarded = fuel tiles broken" % seed_value)
		eq(sim.fossils.size(), int(gone["fossil"]), "seed %d: fossils awarded = fossil tiles broken" % seed_value)


func test_t02_replenishment_clamps_within_range() -> void:
	var t := DrillFixtures.tuning()
	var can := float(t["fuel"]["can"])
	# a fuel can never overfills the tank
	for start in [100.0, 90.0, 61.0, 5.0]:
		var s := DrillFixtures.sim_in(["..f..", "....."])
		s.fuel = start
		DrillFixtures.step_until(s, func() -> bool: return s.fuel_cans > 0, 200)
		eq(s.fuel_cans, 1, "fuel %d: the can is picked up" % int(start))
		le(s.fuel, s.fuel_max, "fuel %d: the tank is not overfilled (%.1f)" % [int(start), s.fuel])
		var gain := float(DrillFixtures.last_event(s, "fuel")["gain"])
		ge(gain, 0.0, "fuel %d: a can never takes fuel away" % int(start))
		le(gain, can + 0.001, "fuel %d: and never gives more than a can holds (%.1f)" % [int(start), gain])
		if start <= s.fuel_max - can:
			near(gain, can, 0.001, "fuel %d: with room in the tank the whole can goes in" % int(start))
	# heat cools to zero and stops there
	var cool := DrillFixtures.sim_in(["....."])
	cool.heat = 3.0
	DrillFixtures.step(cool, 120)
	eq(cool.heat, 0.0, "heat cools to exactly zero, never below")
	# heat is clamped at the top: the run ends at the limit, it does not run past it
	var hot := DrillFixtures.sim_in(["hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh"])
	DrillFixtures.step_until(hot, func() -> bool: return hot.dead, 3000)
	ok(hot.dead, "grinding through hard rock without a break overheats the drill")
	eq(hot.death_reason, "heat", "reason: heat")
	eq(hot.heat, hot.heat_max, "the gauge stops exactly at the limit")
	# a bigger heat sink moves the limit, and the gauge still stops at it
	var big := DrillSim.new(t, DrillFixtures.catalog(), TileGrid.from_rows(["_____", "_____", "_____"], Tile.HARD), {"heat_max": 145.0})
	big.place_at(2, 2)
	big.fuel = 1.0e6
	big.fuel_max = 1.0e6
	DrillFixtures.step_until(big, func() -> bool: return big.dead, 6000)
	eq(big.heat, 145.0, "with a 145 heat sink the run ends at 145")
	gt(float(big.depth), float(hot.depth), "and that bought extra depth in hard rock (%d m against %d m)" % [big.depth, hot.depth])
	# a boost cannot be paid for with fuel that is not there
	var dry := DrillFixtures.sim_in(["....."])
	dry.fuel = float(t["drill"]["boost_cost"]) - 4.0
	no(dry.boost(), "a boost with too little fuel is refused")
	near(dry.fuel, float(t["drill"]["boost_cost"]) - 4.0, 0.001, "and costs nothing")
	ok(bool(DrillFixtures.last_event(dry, "boost_denied")["fuel"]), "the refusal says fuel was the reason")
	dry.fuel = float(t["drill"]["boost_cost"])
	ok(dry.boost(), "with exactly enough it goes")
	ge(dry.fuel, 0.0, "and the tank is never negative")
	# practice keeps both gauges inside the safe range
	var p := DrillSim.new(t, DrillFixtures.catalog(), TileGrid.from_rows(["_____", "_____", "_____"], Tile.HARD))
	p.place_at(2, 2)
	p.practice = true
	var low := 999.0
	var high := 0.0
	for i in 4000:
		if i % 60 == 0:
			p.boost()
		p.step()
		low = minf(low, p.fuel)
		high = maxf(high, p.heat)
	no(p.dead, "a practice dig cannot be lost to heat or fuel")
	ge(low, float(t["fuel"]["practice_floor"]) - 0.001, "practice: fuel never drops below %d" % int(float(t["fuel"]["practice_floor"])))
	le(high, p.heat_max * float(t["heat"]["practice_cap"]) + 0.001, "practice: heat never passes %d%%" % int(float(t["heat"]["practice_cap"]) * 100.0))
	# a restored dig starts with sane gauges whatever the save said
	var r := DrillFixtures.sim_on(4)
	r.apply_checkpoint({"row": 30, "col": 4, "fuel": -50.0, "heat": 9999.0})
	ge(r.fuel, r.fuel_max * 0.6 - 0.001, "resume: at least 60% fuel")
	le(r.fuel, r.fuel_max, "resume: not more than a full tank")
	le(r.heat, r.heat_max * 0.4 + 0.001, "resume: a cool drill")
	r.apply_checkpoint({"row": 30, "col": 4, "fuel": 1.0e9, "heat": -5.0})
	eq(r.fuel, r.fuel_max, "resume: a silly fuel value is clamped to a full tank")
	eq(r.heat, 0.0, "resume: negative heat is clamped to zero")


func test_t04_the_drill_cannot_clip_solid_blocks() -> void:
	var t := DrillFixtures.tuning()
	# bedrock straight below: the drill stops on top of it
	var s := DrillFixtures.sim_in(["..#..", "....."])
	DrillFixtures.step(s, 120)
	eq(s.cell, Vector2i(2, 2), "bedrock below: the drill has not moved")
	ok(s.blocked and not s.moving, "it is blocked, not drilling")
	eq(s.pos(), Vector2(2, 2), "and is drawn exactly where it stands")
	eq(DrillFixtures.count_events(s, "blocked"), 1, "being blocked is announced once, not every tick")
	eq(s.grid.kind(2, 3), Tile.SOLID, "the bedrock is untouched")
	# steering round it works; steering into more bedrock does not
	var walled := DrillFixtures.sim_in([".##..", "....."])
	walled.steer_column(0)
	DrillFixtures.step_until(walled, func() -> bool: return walled.cell.y >= 4, 400)
	eq(walled.cell.x, 0, "steered left past the bedrock and went down the open column")
	eq(walled.grid.kind(1, 3), Tile.SOLID, "without touching the bedrock on the way")
	var boxed := DrillFixtures.sim_in(["#####"])
	boxed.grid.set_tile(1, 2, Tile.SOLID)
	boxed.grid.set_tile(3, 2, Tile.SOLID)
	for col in [0, 4]:
		boxed.steer_column(col)
		DrillFixtures.step(boxed, 60)
		eq(boxed.cell, Vector2i(2, 2), "bedrock on every side: steering to column %d moves nothing" % col)
	# the shaft walls
	var edge := DrillFixtures.sim_in([".....", "....."], 0)
	edge.steer_column(-7)
	eq(edge.target_col, 0, "a steering target outside the shaft is clamped to the wall column")
	DrillFixtures.step(edge, 200)
	eq(edge.cell.x, 0, "the drill never leaves the shaft on the left")
	edge.steer_to(99.0)
	DrillFixtures.step(edge, 400)
	eq(edge.cell.x, 4, "nor on the right")
	eq(edge.grid.kind(-1, 5), Tile.SOLID, "beyond the walls is bedrock")
	# lava blocks too, and burns from beside
	var lava := DrillFixtures.sim_in(["..L..", "....."])
	DrillFixtures.step(lava, 90)
	eq(lava.cell, Vector2i(2, 2), "lava below: the drill stops above it")
	ok(bool(DrillFixtures.last_event(lava, "blocked")["lava"]), "and the warning says it is lava")
	gt(lava.heat, 10.0, "waiting next to lava heats the drill (%.0f after 1.5 s)" % lava.heat)
	ok(lava.next_to_lava(), "the sim knows it is beside lava")
	near(lava.heat, (float(t["heat"]["lava_per_second"]) - float(t["heat"]["cool_per_second"])) * 1.5, 1.0, "at the lava rate less the cooling rate")
	lava.steer_column(0)
	DrillFixtures.step(lava, 200)
	gt(float(lava.cell.y), 3.0, "steering away gets past it")
	eq(lava.grid.kind(2, 3), Tile.LAVA, "the lava is still there")
	# randomized: on deep shafts full of bedrock and lava, a wild thumb can never put the drill inside either
	var rng := RandomNumberGenerator.new()
	var ticks := 0
	var blocked_events := 0
	for seed_value in [2, 9, 17, 33]:
		rng.seed = 500 + seed_value
		var sim := DrillFixtures.sim_on(seed_value)
		sim.practice = true
		# start deep, where the hazards are
		sim.apply_checkpoint({"row": 180 + seed_value * 30, "col": 10})
		var last_y := sim.cell.y
		for i in 12000:
			if i % 23 == 0:
				if rng.randf() < 0.8:
					sim.steer_column(rng.randi_range(-3, 22))
				else:
					sim.release()
			if rng.randf() < 0.02:
				sim.boost()
			sim.step()
			ticks += 1
			var here := sim.grid.kind(sim.cell.x, sim.cell.y)
			var ahead := sim.grid.kind(sim.next_cell.x, sim.next_cell.y)
			var at := sim.pos()
			if here != Tile.AIR or (sim.moving and Tile.blocks(ahead)) or sim.cell.x < 0 or sim.cell.x >= sim.grid.width or sim.cell.y < last_y \
					or at.x < 0.0 or at.x > float(sim.grid.width - 1) or absi(sim.next_cell.x - sim.cell.x) + absi(sim.next_cell.y - sim.cell.y) > 1:
				fail("seed %d tick %d: drill at %s (tile %s) heading for %s (tile %s), drawn at %s" % [seed_value, i, str(sim.cell), Tile.NAMES[here], str(sim.next_cell), Tile.NAMES[ahead], str(at)])
				return
			last_y = sim.cell.y
			blocked_events += DrillFixtures.count_events(sim, "blocked")
			sim.events.clear()
		gt(float(sim.depth), 400.0, "seed %d: the wild dig went deep (%d m)" % [seed_value, sim.depth])
	gt(float(blocked_events), 20.0, "%d ticks of wild steering: the drill was stopped by bedrock or lava %d times and never entered either" % [ticks, blocked_events])


func test_t05_depth_score_cannot_rise_by_idling() -> void:
	var t := DrillFixtures.tuning()
	# stopped on bedrock: time passes, fuel drains, nothing is scored
	var s := DrillFixtures.sim_in([".....", ".....", "#####"])
	DrillFixtures.step_until(s, func() -> bool: return s.blocked, 300)
	eq(s.depth, 2, "two rows of earth were drilled before the bedrock")
	eq(s.score, 2 * int(t["score"]["per_meter"]), "worth two metres")
	var fuel_before := s.fuel
	DrillFixtures.step(s, 600)
	eq(s.depth, 2, "ten seconds of standing still: depth unchanged")
	eq(s.score, 2, "score unchanged")
	lt(s.fuel, fuel_before - 30.0, "but the fuel kept draining (%.0f -> %.0f)" % [fuel_before, s.fuel])
	# digging sideways is not depth either
	s.steer_column(0)
	DrillFixtures.step(s, 120)
	s.steer_column(4)
	DrillFixtures.step(s, 240)
	eq(s.depth, 2, "digging left and right along the row: depth unchanged")
	eq(s.score, 2, "score unchanged")
	gt(float(s.tiles_broken), 4.0, "although tiles were broken (%d)" % s.tiles_broken)
	# and idling long enough ends the run without adding a point
	DrillFixtures.step_until(s, func() -> bool: return s.dead, 3000)
	ok(s.dead, "left standing, the drill runs dry")
	eq(s.death_reason, "fuel", "reason: fuel")
	eq(s.depth, 2, "final depth is still two metres")
	eq(s.score, 2, "final score is still two")
	# depth is counted in rows actually reached, once each
	var d := DrillFixtures.sim_in(["....."])
	var seen := 0
	var last := 0
	for i in 400:
		d.step()
		if d.depth != last:
			eq(d.depth, last + 1, "depth goes up one metre at a time")
			eq(d.cell.y, d.depth + 2, "exactly when the drill arrives in a new row")
			last = d.depth
			seen += 1
	gt(float(seen), 20.0, "%d rows were counted on the way down" % seen)
	eq(d.score, d.depth, "and with nothing collected the score is the depth")
	# a zig-zag down scores the rows, not the tiles
	var z := DrillFixtures.sim_in(["....."], 0)
	for i in 10:
		var row := z.cell.y
		z.release()
		DrillFixtures.step_until(z, func() -> bool: return z.cell.y >= row + 2, 300)
		z.steer_column(4 if i % 2 == 0 else 0)
		DrillFixtures.step_until(z, func() -> bool: return z.cell.x == z.target_col, 300)
	ge(z.tiles_broken, z.depth * 2, "zig-zagging broke %d tiles for %d m" % [z.tiles_broken, z.depth])
	gt(float(z.depth), 15.0, "and still went down (%d m)" % z.depth)
	eq(z.score, z.depth, "the score counts the metres only")


func test_steering_goes_sideways_first_then_down() -> void:
	var s := DrillFixtures.sim_in([".....", ".....", ".....", "....."], 2)
	s.steer_column(4)
	var path: Array[Vector2i] = [s.cell]
	for i in 200:
		s.step()
		if s.cell != path[path.size() - 1]:
			path.append(s.cell)
	eq(path.slice(0, 4), [Vector2i(2, 2), Vector2i(3, 2), Vector2i(4, 2), Vector2i(4, 3)], "steering right: across to the target column, then down")
	for k in range(3, path.size()):
		eq(path[k].x, 4, "once in the target column it stays in it")
	# releasing goes straight down from wherever the drill is
	var r := DrillFixtures.sim_in([".....", ".....", ".....", "....."], 0)
	r.steer_column(4)
	DrillFixtures.step_until(r, func() -> bool: return r.cell.x == 2, 200)
	r.release()
	var col := r.next_cell.x if r.moving else r.cell.x
	DrillFixtures.step(r, 120)
	eq(r.cell.x, col, "after letting go the drill finishes its tile and goes straight down")
	gt(float(r.cell.y), 4.0, "and it does go down")
	eq(r.facing, Vector2i(0, 1), "facing down")
	# a blocked side tile does not stop the descent
	var w := DrillFixtures.sim_in(["..#..", "..#..", "....."], 1)
	DrillFixtures.step_until(w, func() -> bool: return w.cell.y >= 3, 100)
	w.steer_column(4)
	DrillFixtures.step_until(w, func() -> bool: return w.cell.y >= 4, 100)
	eq(w.cell, Vector2i(1, 4), "bedrock in the way: it cannot get across, so it keeps digging down beside it")
	DrillFixtures.step(w, 200)
	eq(w.cell.x, 4, "and it crosses as soon as the way is open")
	eq(w.grid.kind(2, 3), Tile.SOLID, "the bedrock it went round is untouched")


func test_rock_strength_sets_the_pace() -> void:
	var t := DrillFixtures.tuning()
	var took := {}
	for kind in [["soft", "."], ["medium", "m"], ["hard", "h"]]:
		var row := str(kind[1]).repeat(5)
		var s := DrillFixtures.sim_in([row, row, row, row, row, row])
		var ticks := DrillFixtures.step_until(s, func() -> bool: return s.depth >= 4, 2000)
		took[kind[0]] = float(ticks) / 4.0
		near(float(ticks) / 4.0, DrillFixtures.ticks_for(str(kind[0])), 1.0, "%s earth takes %.1f ticks a tile" % [kind[0], float(ticks) / 4.0])
	lt(float(took["soft"]) * 1.8, float(took["medium"]), "medium is about twice as slow as soft")
	lt(float(took["medium"]) * 1.8, float(took["hard"]), "and hard about twice as slow again: three rock strengths")
	# open air is quick
	var air := DrillFixtures.sim_in(["_____", "_____", "_____", "_____", "....."])
	var fall := DrillFixtures.step_until(air, func() -> bool: return air.depth >= 4, 200)
	lt(float(fall), float(took["soft"]) * 4.0 * 0.5, "a drilled-out cave is crossed much faster than soft earth (%d ticks for 4 tiles)" % fall)
	# a boost multiplies the pace and halves what hard rock asks
	var plain := DrillFixtures.sim_in(["hhhhh", "hhhhh", "hhhhh"])
	var boosted := DrillFixtures.sim_in(["hhhhh", "hhhhh", "hhhhh"])
	boosted.boost()
	var a := DrillFixtures.step_until(plain, func() -> bool: return plain.depth >= 1, 400)
	var b := DrillFixtures.step_until(boosted, func() -> bool: return boosted.depth >= 1, 400)
	near(float(b), float(a) / float(t["drill"]["boost_mult"]) * float(t["drill"]["boost_hard_factor"]), 1.5, "boosting through hard rock: %d ticks instead of %d" % [b, a])
	lt(boosted.heat, plain.heat * 0.6, "and it heats the drill about half as much (%.1f against %.1f)" % [boosted.heat, plain.heat])


func test_heat_rises_in_hard_and_hot_rock_and_cools_in_soft() -> void:
	var t := DrillFixtures.tuning()
	var s := DrillFixtures.sim_in(["hhhhh", ".....", ".....", ".....", ".....", ".....", ".....", ".....", "....."])
	DrillFixtures.step_until(s, func() -> bool: return s.depth >= 1, 400)
	var per_tile := float(t["heat"]["hard_per_work"]) * float(t["work"]["hard"])
	var cooled := float(t["heat"]["cool_per_second"]) * float(t["work"]["hard"]) / float(t["drill"]["speed"])
	near(s.heat, per_tile - cooled, 1.0, "one hard tile adds %.0f heat less %.1f cooled on the way" % [per_tile, cooled])
	var peak := s.heat
	DrillFixtures.step(s, 60)
	near(s.heat, maxf(0.0, peak - float(t["heat"]["cool_per_second"])), 0.5, "a second in soft earth cools it by %.0f" % float(t["heat"]["cool_per_second"]))
	DrillFixtures.step(s, 200)
	eq(s.heat, 0.0, "and soon it is cold again")
	# hot rock: a jolt of heat when it breaks
	var h := DrillFixtures.sim_in(["ooooo", "....."])
	DrillFixtures.step_until(h, func() -> bool: return h.depth >= 1, 400)
	gt(h.heat, float(t["heat"]["hot_tile"]) - 3.0, "breaking hot rock adds about %d heat at once (%.0f)" % [int(float(t["heat"]["hot_tile"])), h.heat])
	# the warning comes before the limit
	var w := DrillFixtures.sim_in(["hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh", "hhhhh"])
	DrillFixtures.step_until(w, func() -> bool: return DrillFixtures.count_events(w, "hot") > 0, 3000)
	no(w.dead, "the drill warns that it is hot while there is still time")
	near(w.heat_ratio(), float(t["heat"]["warn"]), 0.03, "at %d%% of the limit" % int(float(t["heat"]["warn"]) * 100.0))
	DrillFixtures.step_until(w, func() -> bool: return w.dead, 3000)
	eq(DrillFixtures.count_events(w, "hot"), 1, "one warning on the way up, not one per tick")
	eq(DrillFixtures.count_events(w, "die"), 1, "and one ending")
	var frozen := [w.cell, w.tick, w.score, w.fuel, w.events.size()]
	w.steer_column(0)
	w.boost()
	DrillFixtures.step(w, 120)
	eq([w.cell, w.tick, w.score, w.fuel, w.events.size()], frozen, "nothing moves, drains or scores after the run has ended")
	eq(w.game_overs, 1, "and it cannot end twice")


func test_fuel_drains_with_time_and_running_dry_ends_the_run() -> void:
	var t := DrillFixtures.tuning()
	var s := DrillFixtures.sim_in(["....."])
	DrillFixtures.step(s, 60)
	near(s.fuel, s.fuel_max - float(t["fuel"]["drain_per_second"]), 0.01, "one second of digging uses %.1f fuel" % float(t["fuel"]["drain_per_second"]))
	var tank_seconds := s.fuel_max / float(t["fuel"]["drain_per_second"])
	var ticks := DrillFixtures.step_until(s, func() -> bool: return s.dead, 6000)
	ok(s.dead, "with no refill the tank runs dry")
	eq(s.death_reason, "fuel", "reason: fuel")
	eq(s.fuel, 0.0, "the gauge reads exactly empty")
	near(float(ticks + 60) / 60.0, tank_seconds, 0.1, "a full tank lasts %.1f s" % tank_seconds)
	gt(float(s.depth), 100.0, "which is good for more than 100 m of soft earth (%d m)" % s.depth)


func test_boost_costs_fuel_lasts_briefly_and_has_a_cooldown() -> void:
	var t := DrillFixtures.tuning()
	var s := DrillFixtures.sim_in(["....."])
	var before := s.fuel
	ok(s.boost(), "a boost starts at once")
	near(s.fuel, before - float(t["drill"]["boost_cost"]), 0.001, "and costs %d fuel" % int(float(t["drill"]["boost_cost"])))
	ok(s.boosting(), "the drill is boosting")
	no(s.boost(), "a second press during the boost is refused")
	near(s.fuel, before - float(t["drill"]["boost_cost"]), 0.001, "and is not charged")
	var lasted := DrillFixtures.step_until(s, func() -> bool: return not s.boosting(), 200)
	near(float(lasted) / 60.0, float(t["drill"]["boost_seconds"]), 0.03, "the boost lasts %.1f s" % float(t["drill"]["boost_seconds"]))
	eq(DrillFixtures.count_events(s, "boost_end"), 1, "its end is announced")
	no(s.boost(), "straight after it there is a short cooldown")
	DrillFixtures.step(s, int(float(t["drill"]["boost_cooldown"]) * 60.0) + 2)
	ok(s.boost(), "after the cooldown it works again")
	eq(s.boosts, 2, "two boosts counted")
	# it really is faster
	var plain := DrillFixtures.sim_in(["....."])
	var fast := DrillFixtures.sim_in(["....."])
	fast.boost()
	DrillFixtures.step(plain, 40)
	DrillFixtures.step(fast, 40)
	gt(float(fast.depth), float(plain.depth) * 1.7, "40 ticks of boost: %d m against %d m" % [fast.depth, plain.depth])


func test_a_brittle_seam_cascades_and_reveals_its_fossil() -> void:
	var t := DrillFixtures.tuning()
	var s := DrillFixtures.sim_in(["hhhhhhhhh", ".bbbbbbb.", ".bbbFbbb.", "..bbbbb..", ".........", "bb.......", "........."], 4)
	DrillFixtures.step_until(s, func() -> bool: return s.cascades > 0, 600)
	eq(s.cell, Vector2i(4, 4), "the drill has just broken into the seam")
	eq(DrillFixtures.count_events(s, "cascade"), 1, "one cascade begins")
	var first_tick := s.tick
	DrillFixtures.step_until(s, func() -> bool: return s.fossils.size() > 0, 200)
	eq(s.fossils, ["fern"] as Array[String], "the fracture reaches the fossil and reveals it")
	eq(str(DrillFixtures.last_event(s, "fossil")["id"]), "fern", "the reveal is announced with what was found")
	le(s.tick - first_tick, int(t["cascade_ticks"]) * 2, "the fossil was next door: it came out within %d ticks" % (int(t["cascade_ticks"]) * 2))
	DrillFixtures.step(s, 60)
	var left := 0
	for y in range(4, 7):
		for x in 9:
			if s.grid.kind(x, y) == Tile.BRITTLE:
				left += 1
	eq(left, 0, "every tile of the seam has fractured")
	eq(s.grid.kind(0, 8), Tile.BRITTLE, "a separate patch of brittle rock further down is untouched")
	eq(s.grid.kind(0, 4), Tile.SOFT, "and so is the ordinary earth around the seam")
	eq(s.cascades, 1, "the whole seam was one cascade")
	eq(s.score, s.depth + int(t["score"]["fossil"]), "the fossil is worth its bonus, once")
	# the fracture travels outwards: far tiles break later than near ones
	var line := DrillFixtures.sim_in(["bbbbbbbbb", "........."], 0)
	line.steer_column(0)
	var broke_at := {}
	for i in 200:
		line.step()
		for e in line.events:
			if str(e["type"]) == "break":
				broke_at[(e["cell"] as Vector2i).x] = line.tick
		line.events.clear()
	eq(broke_at.size(), 9, "all nine tiles of the line broke")
	for x in range(2, 9):
		eq(int(broke_at[x]) - int(broke_at[x - 1]), int(t["cascade_ticks"]), "tile %d breaks %d ticks after tile %d" % [x, int(t["cascade_ticks"]), x - 1])


func test_same_seed_and_inputs_give_identical_digs() -> void:
	var sims: Array[DrillSim] = []
	for k in 2:
		var s := DrillFixtures.sim_on(9)
		s.practice = true
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for i in 4000:
			if i % 29 == 0:
				s.steer_column(rng.randi_range(0, 19))
			if rng.randf() < 0.01:
				s.boost()
			s.step()
		sims.append(s)
	eq(sims[0].cell, sims[1].cell, "same tile")
	eq(sims[0].score, sims[1].score, "same score")
	eq(sims[0].fuel, sims[1].fuel, "same fuel")
	eq(sims[0].heat, sims[1].heat, "same heat")
	eq(sims[0].tiles_broken, sims[1].tiles_broken, "same tiles broken")
	gt(float(sims[0].depth), 100.0, "and the dig really went somewhere (%d m)" % sims[0].depth)


func test_frame_rate_independence_30_vs_60_fps() -> void:
	var t := DrillFixtures.tuning()
	var results: Array[DrillSim] = []
	for fps in [60, 30, 144]:
		var s := DrillFixtures.sim_on(12)
		var bot := DrillAutopilot.new(s)
		var clock := SimClock.new()
		for i in int(15.0 * float(fps)):
			for k in clock.advance(1.0 / float(fps)):
				bot.act()
				s.step()
		results.append(s)
	for k in [1, 2]:
		near(float(results[k].tick), float(results[0].tick), 1.0, "the same number of simulation ticks at every frame rate")
		near(float(results[k].depth), float(results[0].depth), 1.0, "and the same depth (%d m)" % results[k].depth)
		near(results[k].fuel, results[0].fuel, float(t["fuel"]["drain_per_second"]) / 30.0 + 0.01, "and the same fuel")
	no(results[0].dead or results[1].dead or results[2].dead, "the dig is fine at 30, 60 and 144 fps")
	gt(float(results[0].depth), 40.0, "15 seconds of digging got %d m down" % results[0].depth)


func test_checkpoint_and_resume_restore_the_dig() -> void:
	var s := DrillFixtures.sim_on(6)
	var bot := DrillAutopilot.new(s)
	DrillFixtures.dig(bot, func() -> bool: return s.cell.y == 180 and not s.moving, 60000)
	eq(s.cell.y, 180, "the reference driller reaches the seam at row 180")
	var cp := s.checkpoint()
	eq(int(cp["row"]), 180, "the checkpoint records the seam")
	gt(float(s.score), float(s.depth), "and by now there are finds to remember (%d ore, %d fossils)" % [s.ore, s.fossils.size()])
	var r := DrillFixtures.sim_on(6)
	r.apply_checkpoint(cp)
	eq(r.cell, Vector2i(int(cp["col"]), 180), "the drill is back at that seam, in the same column")
	eq(r.depth, s.depth, "depth restored")
	eq(r.ore, s.ore, "ore restored")
	eq(r.gems, s.gems, "gems restored")
	eq(r.fossils, s.fossils, "fossils restored")
	eq(r.score, s.score, "and the score follows from them")
	ok(not r.moving and not r.steering and not r.boosting(), "nothing is in motion or held from before")
	eq(r.grid.kind(r.cell.x, r.cell.y), Tile.AIR, "it stands in a drilled-out tile")
	var bot2 := DrillAutopilot.new(r)
	DrillFixtures.dig(bot2, func() -> bool: return r.depth >= 300, 60000)
	no(r.dead, "and the dig carries on from there")
	ge(r.depth, 300, "down to 300 m")
	gt(float(r.score), float(s.score), "adding to what was already found")


func test_random_input_stress_keeps_every_invariant() -> void:
	var t := DrillFixtures.tuning()
	var rng := RandomNumberGenerator.new()
	var ticks := 0
	var deaths := {}
	var deepest := 0
	var seen := {}
	var chaos_levels := [0.0, 0.01, 0.05, 0.2]
	for seed_value in range(1, 13):
		rng.seed = 2000 + seed_value
		var chaos: float = chaos_levels[seed_value % chaos_levels.size()]
		var s := DrillFixtures.sim_on(seed_value, seed_value % 5 == 0)
		s.practice = seed_value % 5 == 0
		var bot := DrillAutopilot.new(s)
		var last_score := 0
		var last_depth := 0
		var wild := 0
		for i in 9000:
			if wild > 0:
				wild -= 1
			elif rng.randf() < chaos:
				wild = rng.randi_range(10, 90)
				if rng.randf() < 0.8:
					s.steer_column(rng.randi_range(-2, 21))
				else:
					s.release()
			else:
				bot.act()
			if rng.randf() < chaos * 0.5:
				s.boost()
			s.step()
			ticks += 1
			if is_nan(s.fuel) or is_nan(s.heat) or is_nan(s.progress):
				fail("NaN in the dig state (seed %d tick %d)" % [seed_value, i])
				return
			if s.fuel < 0.0 or s.fuel > s.fuel_max + 0.001 or s.heat < 0.0 or s.heat > s.heat_max + 0.001 or s.score < last_score or s.depth < last_depth \
					or s.progress < 0.0 or s.events.size() > DrillSim.MAX_EVENTS or s.grid.window_rows() > 120 or s.cell.x < 0 or s.cell.x >= s.grid.width \
					or s.grid.kind(s.cell.x, s.cell.y) != Tile.AIR or s.boost_left < 0.0 or s.boost_cooldown < 0.0:
				fail("invariant broken (seed %d tick %d): fuel %.1f heat %.1f score %d depth %d cell %s window %d" % [seed_value, i, s.fuel, s.heat, s.score, s.depth, str(s.cell), s.grid.window_rows()])
				return
			last_score = s.score
			last_depth = s.depth
			for e in s.events:
				seen[str(e["type"])] = true
			s.events.clear()
			deepest = maxi(deepest, s.depth)
			if s.dead:
				if s.practice:
					fail("a practice dig ended (seed %d tick %d, %s)" % [seed_value, i, s.death_reason])
					return
				deaths[s.death_reason] = int(deaths.get(s.death_reason, 0)) + 1
				s = DrillFixtures.sim_on(seed_value + i % 7)
				bot = DrillAutopilot.new(s)
				last_score = 0
				last_depth = 0
				wild = 0
	ok(true, "%d ticks of nervous digging: endings %s, deepest %d m, events seen %s" % [ticks, str(deaths), deepest, str(seen.keys())])
	gt(float(int(deaths.get("fuel", 0)) + int(deaths.get("heat", 0))), 3.0, "the stress run really did end digs")
	ge(deepest, 400, "and reached deep into the basalt (%d m)" % deepest)
	for type in ["break", "gem", "fuel", "fossil", "cascade", "blocked", "boost", "boost_denied", "seam", "band", "hot"]:
		ok(seen.has(type), "it saw the '%s' event" % type)
	near(float(t["width"]), 20.0, 0.1, "shaft width the checks above assume")

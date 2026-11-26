extends TestCase
## The generated shaft: fuel within reach (blueprint T03), no dead ends, the
## easy vein, geology bands, launch content, seeds and memory.

const CHUNKS := 12


func _seeds() -> Array:
	GameData.ensure_loaded()
	return range(1, int(GameData.tuning["seed_pool"]) + 1)


func _gen(seed_value: int, tutorial: bool = false) -> DepthGenerator:
	return DepthGenerator.new(seed_value, GameData.tuning, GameData.catalog, GameData.tutorial, tutorial)


## Plain drilling time (seconds, stock drill, no boost) to get from every tile of
## row 0 of chunk `c` to each tile of the row below the chunk - worked out here
## with its own row-by-row pass, independently of the reference driller.
func _time_to_next_seam(t: Dictionary, c: Dictionary, next: Dictionary, start_x: int, w: int, rows: int) -> PackedFloat32Array:
	var inf := 1.0e9
	var cost := PackedFloat32Array()
	cost.resize(w)
	cost.fill(inf)
	cost[start_x] = 0.0
	for j in range(0, rows + 1):
		var kinds: PackedByteArray = c["kinds"][j] if j < rows else next["kinds"][0]
		var step := PackedFloat32Array()
		step.resize(w)
		for x in w:
			step[x] = inf if Tile.blocks(kinds[x]) else float(t["work"][Tile.NAMES[kinds[x]]]) / float(t["drill"]["speed"])
		if j > 0:
			for x in w:
				cost[x] = cost[x] + step[x] if cost[x] < inf and step[x] < inf else inf
		for x in range(1, w):
			if cost[x - 1] < inf and step[x] < inf:
				cost[x] = minf(cost[x], cost[x - 1] + step[x])
		for x in range(w - 2, -1, -1):
			if cost[x + 1] < inf and step[x] < inf:
				cost[x] = minf(cost[x], cost[x + 1] + step[x])
	return cost


func test_t03_every_seam_has_fuel_within_reach() -> void:
	var t := DrillFixtures.tuning()
	var can := float(t["fuel"]["can"])
	var drain := float(t["fuel"]["drain_per_second"])
	var seams := 0
	var worst := 0.0
	var total := 0.0
	var samples := 0
	for seed_value in _seeds():
		var gen := _gen(seed_value)
		var w := gen.width
		var chunks: Array = []
		for k in CHUNKS + 2:
			chunks.append(gen.chunk(k))
		for k in range(1, CHUNKS + 1):
			var c: Dictionary = chunks[k]
			var label := "seed %d seam at %d m" % [seed_value, k * gen.rows - 2]
			seams += 1
			# the seam itself: soft earth right across, two cans, one in each half
			var cans: Array = []
			for x in w:
				eq(int(c["kinds"][0][x]), Tile.SOFT, "%s: the seam is soft earth all the way across" % label)
				if int(c["items"][0][x]) == Tile.ITEM_FUEL:
					cans.append(x)
			eq(cans.size(), 2, "%s: two fuel cans" % label)
			if cans.size() == 2:
				lt(float(int(cans[0])), float(w) * 0.5, "%s: one in the left half" % label)
				ge(int(cans[1]), w / 2, "%s: one in the right half" % label)
			eq(gen.fuel_columns(k), Vector2i(int(cans[0]), int(cans[1])) if cans.size() == 2 else Vector2i(-1, -1), "%s: where the generator says they are" % label)
			# from anywhere on this seam, a can on the next seam is within a can's worth of fuel
			var next: Dictionary = chunks[k + 1]
			var next_cans := gen.fuel_columns(k + 1)
			for x in w:
				var cost := _time_to_next_seam(t, c, next, x, w, gen.rows)
				var need := minf(cost[next_cans.x], cost[next_cans.y]) * drain
				worst = maxf(worst, need)
				total += need
				samples += 1
				if need > can * 0.85:
					fail("%s, starting in column %d: the nearest can on the next seam costs %.1f fuel, more than 85%% of a can" % [label, x, need])
	ok(true, "%d seams checked from every column: reaching the next can costs %.1f fuel on average and %.1f at worst; a can holds %d" % [seams, total / float(samples), worst, int(can)])
	lt(worst, can * 0.85, "the worst seam-to-can trip (%.1f fuel) leaves a margin on one can (%d)" % [worst, int(can)])
	gt(float(t["fuel"]["max"]), can * 2.0, "and a full tank is worth more than two cans")
	# the first seam can be reached from the surface on the starting tank with plenty to spare
	for seed_value in [1, 14, 27, 40]:
		var gen2 := _gen(seed_value)
		var cost0 := _time_to_next_seam(t, gen2.chunk(0), gen2.chunk(1), int(t["start_column"]), gen2.width, gen2.rows)
		var cans0 := gen2.fuel_columns(1)
		lt(minf(cost0[cans0.x], cost0[cans0.y]) * drain, float(t["fuel"]["max"]) * 0.5, "seed %d: the first can costs less than half the starting tank" % seed_value)


func test_t03_the_reference_driller_never_runs_dry() -> void:
	var t := DrillFixtures.tuning()
	var lowest := 999.0
	var hottest := 0.0
	var metres := 0
	for seed_value in [1, 6, 11, 17, 22, 28, 33, 39]:
		for collect in [false, true]:
			if collect and seed_value % 2 == 0:
				continue
			var s := DrillFixtures.sim_on(seed_value)
			var bot := DrillAutopilot.new(s)
			bot.collect = collect
			while not s.dead and s.depth < 360 and s.tick < 200000:
				bot.act()
				s.step()
				s.events.clear()
				lowest = minf(lowest, s.fuel)
				hottest = maxf(hottest, s.heat_ratio())
			no(s.dead, "seed %d%s: %s" % [seed_value, " (collecting)" if collect else "", "dug 360 m" if not s.dead else "ended by %s at %d m" % [s.death_reason, s.depth]])
			metres += s.depth
	ge(metres, 12 * 360, "%d m dug with the stock drill" % metres)
	gt(lowest, float(t["fuel"]["max"]) * 0.3, "the tank never dropped below %.0f" % lowest)
	lt(hottest, 0.85, "and the drill never got hotter than %d%%" % int(hottest * 100.0))


func test_no_dead_ends_and_the_easy_vein() -> void:
	var cells := 0
	for seed_value in _seeds():
		var gen := _gen(seed_value)
		var w := gen.width
		for k in CHUNKS:
			var c: Dictionary = gen.chunk(k)
			var label := "seed %d chunk %d" % [seed_value, k]
			# bottom-up: which tiles can get to the next seam without bedrock, lava or hot rock
			var can: Array = []
			for j in gen.rows + 1:
				var row := PackedByteArray()
				row.resize(w)
				row.fill(1 if j == gen.rows else 0)
				can.append(row)
			for j in range(gen.rows - 1, -1, -1):
				for x in w:
					if not DepthGenerator.risky(int(c["kinds"][j][x])) and int(can[j + 1][x]) == 1 and (j == gen.rows - 1 or not DepthGenerator.risky(int(c["kinds"][j + 1][x]))):
						can[j][x] = 1
				for x in range(1, w):
					if int(can[j][x - 1]) == 1 and not DepthGenerator.risky(int(c["kinds"][j][x])):
						can[j][x] = 1
				for x in range(w - 2, -1, -1):
					if int(can[j][x + 1]) == 1 and not DepthGenerator.risky(int(c["kinds"][j][x])):
						can[j][x] = 1
			for j in gen.rows:
				for x in w:
					if not DepthGenerator.risky(int(c["kinds"][j][x])):
						cells += 1
						if int(can[j][x]) != 1:
							fail("%s: tile (%d, %d) is a dead end - no way down without bedrock, lava or hot rock" % [label, x, j])
			# the vein: joined-up, and nothing on it but soft, medium or brittle earth
			var vein: Array = c["vein"]
			gt(float(vein.size()), float(gen.rows) * 0.8, "%s: the vein runs the length of the chunk" % label)
			for i in vein.size():
				var v: Vector2i = vein[i]
				var kind := int(c["kinds"][v.y][v.x])
				ok(kind in [Tile.SOFT, Tile.MEDIUM, Tile.BRITTLE, Tile.AIR], "%s: vein tile %s is easy earth (%s)" % [label, str(v), Tile.NAMES[kind]])
				if i > 0:
					eq(absi(v.x - (vein[i - 1] as Vector2i).x) + absi(v.y - (vein[i - 1] as Vector2i).y), 1, "%s: the vein is joined up at %s" % [label, str(v)])
				for dy in [-1, 0, 1]:
					for dx in [-1, 0, 1]:
						var nx: int = v.x + dx
						var ny: int = v.y + dy
						if nx >= 0 and nx < w and ny >= 0 and ny < gen.rows:
							ne(int(c["kinds"][ny][nx]), Tile.LAVA, "%s: no lava touches the vein at %s" % [label, str(v)])
			# no lava against a seam
			for x in w:
				ne(int(c["kinds"][gen.rows - 1][x]), Tile.LAVA, "%s: no lava right above the next seam" % label)
				if k >= 1:
					ne(int(c["kinds"][1][x]), Tile.LAVA, "%s: no lava right below the seam" % label)
	gt(float(cells), 200000.0, "%d diggable tiles checked: none is a dead end" % cells)


func test_geology_bands_change_what_is_underground() -> void:
	var t := DrillFixtures.tuning()
	var counts := [{}, {}, {}]
	var totals := [0, 0, 0]
	for seed_value in [2, 13, 24, 35]:
		var gen := _gen(seed_value)
		for k in 14:
			var c := gen.chunk(k)
			for j in gen.rows:
				var row := k * gen.rows + j
				if row < int(t["surface_rows"]) or (k >= 1 and j == 0):
					continue  # open air above ground, and the seams
				var b := gen.band_index(row)
				for x in gen.width:
					var kind: String = Tile.NAMES[int(c["kinds"][j][x])]
					counts[b][kind] = int(counts[b].get(kind, 0)) + 1
					totals[b] += 1
					var item := int(c["items"][j][x])
					if item != Tile.ITEM_NONE:
						counts[b]["item%d" % item] = int(counts[b].get("item%d" % item, 0)) + 1
	var bands := GameData.bands()
	eq(bands.size(), 3, "three geology bands")
	var hard_share: Array[float] = []
	for b in 3:
		var share := {}
		for kind in Tile.NAMES:
			share[kind] = float(int(counts[b].get(kind, 0))) / float(maxi(1, totals[b]))
		ok(true, "%s: %d%% soft, %d%% medium, %d%% hard, %d%% bedrock, %d%% hot rock, %.1f%% lava, %.1f%% brittle" % [bands[b]["name"], int(share["soft"] * 100.0),
			int(share["medium"] * 100.0), int(share["hard"] * 100.0), int(share["solid"] * 100.0), int(share["hot"] * 100.0), share["lava"] * 100.0, share["brittle"] * 100.0])
		hard_share.append(float(share["hard"]) + float(share["solid"]))
		gt(float(share["soft"]), 0.25, "%s: there is always plenty of soft earth" % bands[b]["name"])
	lt(hard_share[0], hard_share[1], "the clay beds are harder going than the topsoil")
	lt(hard_share[1], hard_share[2], "and the basalt harder again")
	# hazards arrive with depth
	eq(int(counts[0].get("solid", 0)) + int(counts[0].get("hot", 0)) + int(counts[0].get("lava", 0)), 0, "topsoil has no bedrock, hot rock or lava")
	gt(float(int(counts[1].get("hot", 0))), 0.0, "hot rock starts in the clay beds")
	eq(int(counts[1].get("lava", 0)), 0, "which have no lava yet")
	gt(float(int(counts[2].get("lava", 0))), 0.0, "lava is found in the deep basalt")
	# gems and fossils by band (item numbers: 1 quartz, 2 amber, 3 emerald, 4 ruby, 5 fuel, 6 fern, 7 trilobite)
	gt(float(int(counts[0].get("item1", 0))), float(int(counts[0].get("item2", 0))), "topsoil: more quartz than amber")
	eq(int(counts[0].get("item3", 0)) + int(counts[0].get("item4", 0)), 0, "topsoil: no emerald or ruby")
	gt(float(int(counts[1].get("item3", 0))), 0.0, "clay beds: emeralds appear")
	eq(int(counts[1].get("item4", 0)), 0, "clay beds: no ruby")
	gt(float(int(counts[2].get("item4", 0))), 0.0, "basalt: rubies")
	eq(int(counts[2].get("item6", 0)), 0, "basalt: no ferns")
	gt(float(int(counts[2].get("item7", 0))), 0.0, "basalt: trilobites")
	gt(float(int(counts[0].get("item6", 0)) + int(counts[1].get("item6", 0))), 0.0, "ferns come from the upper bands")
	eq(int(counts[0].get("item7", 0)) + int(counts[1].get("item7", 0)), 0, "which have no trilobites")
	for b in 3:
		gt(float(int(counts[b].get("item5", 0))), 0.0, "%s: bonus fuel cans turn up away from the seams" % bands[b]["name"])
	# every fossil sits inside brittle rock
	for seed_value in [5, 19]:
		var gen2 := _gen(seed_value)
		for k in 14:
			var c2 := gen2.chunk(k)
			for j in gen2.rows:
				for x in gen2.width:
					if Tile.is_fossil(int(c2["items"][j][x])):
						eq(int(c2["kinds"][j][x]), Tile.BRITTLE, "a fossil is always inside a brittle seam")
						eq(c2["pocket"], Vector2i(x, j), "at the spot the chunk reports as its pocket")


func test_launch_content_is_all_present() -> void:
	var t := DrillFixtures.tuning()
	eq(int(t["width"]), 20, "the shaft is 20 tiles wide")
	eq(GameData.bands().size(), 3, "three geology bands")
	eq(GameData.gems().size(), 4, "four gem types")
	eq(GameData.fossils().size(), 2, "two fossils")
	eq(GameData.gems().size(), Tile.GEM_COUNT, "the grid has an item number for each gem")
	lt(float(t["work"]["soft"]), float(t["work"]["medium"]), "three rock strengths: soft < medium")
	lt(float(t["work"]["medium"]), float(t["work"]["hard"]), "medium < hard")
	for hazard in ["hot", "lava"]:
		ok(Tile.NAMES.has(hazard), "hazard tile: %s" % hazard)
	var values: Array = []
	var shapes := {}
	for g in GameData.gems():
		for key in ["id", "name", "value", "color", "shape", "text"]:
			ok(g.has(key), "%s has %s" % [g["id"], key])
		values.append(int(g["value"]))
		shapes[str(g["shape"])] = true
	var sorted := values.duplicate()
	sorted.sort()
	eq(values, sorted, "gems are listed cheapest first")
	eq(shapes.size(), 4, "each gem has its own shape, so they can be told apart without colour")
	for f in GameData.fossils():
		gt(String(f["text"]).length(), 20, "%s is described for the museum" % f["id"])
	ge(GameData.backdrops().size(), 2, "the museum display can be decorated (%d backdrops)" % GameData.backdrops().size())
	eq(int(GameData.backdrops()[0]["need"]), 0, "the first backdrop is there from the start")
	for id in ["speed", "heat"]:
		var up: Dictionary = t["upgrades"][id]
		ge((up["costs"] as Array).size(), 3, "the %s upgrade has several levels" % id)
		gt(float(up["step"]), 0.0, "and each one does something")
	# the first dig is authored: bedrock to steer round, a fuel can, hard rock over a brittle seam with a fern in it
	var rows: Array = GameData.tutorial["rows"]
	eq(rows.size(), int(t["generator"]["chunk_rows"]) - int(GameData.tutorial["first_row"]), "the authored rows fill the first chunk exactly")
	var first_bedrock := -1
	var first_fuel := -1
	var first_hard := -1
	var first_fossil := -1
	for j in rows.size():
		eq(str(rows[j]).length(), 20, "authored row %d is 20 tiles wide" % j)
		if first_bedrock < 0 and str(rows[j]).contains("#"):
			first_bedrock = j
		if first_fuel < 0 and str(rows[j]).contains("f"):
			first_fuel = j
		if first_hard < 0 and str(rows[j]).contains("h"):
			first_hard = j
		if first_fossil < 0 and str(rows[j]).contains("F"):
			first_fossil = j
	ok(first_bedrock >= 0 and first_bedrock < first_fuel and first_fuel < first_hard and first_hard < first_fossil, "the first dig teaches in order: bedrock, fuel, hard rock, fossil (rows %d, %d, %d, %d)" % [first_bedrock, first_fuel, first_hard, first_fossil])
	eq(str(rows[first_bedrock])[int(t["start_column"])], "#", "the bedrock is right under the starting column, so steering is needed")
	lt(int(GameData.tutorial["first_row"]) + first_fossil, int(t["tutorial_end_row"]), "the fossil is found before the tutorial ends")
	var c := _gen(8, true).chunk(0)
	eq(int(c["kinds"][int(GameData.tutorial["first_row"]) + first_bedrock][10]), Tile.SOLID, "a first-dig shaft really contains the authored rows")
	eq(int(c["items"][int(GameData.tutorial["first_row"]) + first_fossil][10]), Tile.ITEM_FOSSIL, "including the fern")
	ne(int(_gen(8, false).chunk(0)["kinds"][int(GameData.tutorial["first_row"]) + first_bedrock][10]), Tile.SOLID, "later digs do not")


func test_same_seed_builds_the_same_shaft_and_odd_seeds_are_safe() -> void:
	var a := _gen(21)
	var b := _gen(21)
	var c := _gen(22)
	var same := true
	var differs := false
	for k in 6:
		var ca := a.chunk(k)
		var cb := b.chunk(k)
		var cc := c.chunk(k)
		for j in a.rows:
			same = same and ca["kinds"][j] == cb["kinds"][j] and ca["items"][j] == cb["items"][j]
			differs = differs or ca["kinds"][j] != cc["kinds"][j]
	ok(same, "seed 21 builds the same six chunks twice")
	ok(differs, "seed 22 builds a different shaft")
	# chunks can be built in any order (the game builds them as the drill arrives)
	var late := _gen(21).chunk(5)
	eq(late["kinds"][7], a.chunk(5)["kinds"][7], "chunk 5 is the same whether or not the chunks before it were built first")
	for odd in [0, -9, 2147483647, 99999999999]:
		var g := _gen(odd)
		var chunk := g.chunk(3)
		eq((chunk["kinds"] as Array).size(), g.rows, "seed %d builds full chunks" % odd)
		for i in 40:
			var r := g.h01(i, i * 3, 5)
			ok(r >= 0.0 and r < 1.0, "its random numbers stay in range")
			var n := g.noise(float(i) * 0.7, float(i) * 1.3, 3.0, 7)
			ok(n >= 0.0 and n <= 1.0, "and so does its noise")
	# the surface: open air above the ground, and the drill starts in it
	var top := a.chunk(0)
	for j in int(GameData.tuning["surface_rows"]):
		for x in a.width:
			eq(int(top["kinds"][j][x]), Tile.AIR, "the first rows are open air")
	ne(int(top["kinds"][int(GameData.tuning["surface_rows"])][5]), Tile.AIR, "the ground starts right below")


func test_memory_stays_bounded_on_very_long_digs() -> void:
	var s := DrillFixtures.sim_on(3)
	s.practice = true
	var bot := DrillAutopilot.new(s)
	var biggest := 0
	var ticks := 0
	while s.depth < 3000 and ticks < 400000:
		bot.act()
		s.step()
		s.events.clear()
		ticks += 1
		biggest = maxi(biggest, s.grid.window_rows())
	eq(s.depth, 3000, "dug 3 km")
	le(biggest, 100, "the grid never keeps more than %d rows in memory" % biggest)
	ge(s.grid.first_row(), 2900, "rows far above the drill are forgotten")
	le(s.grid._meta.size(), 4, "and so is what the generator knew about them")
	eq(s.grid.kind(5, 100), Tile.AIR, "asking about a forgotten row is harmless: it reads as open air")

extends SceneTree
## Shaft sweep: every pooled shaft is dug for `depth` metres by the reference
## driller with the stock drill, and every seam of every shaft is checked for
## fuel within reach from every column. A full sweep is written to
## docs/shaft_report.txt. Exit status is non-zero on any failure.
##   godot --headless --path . --script res://tools/shaft_report.gd -- --depth=600


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameData.load_all()
	var t := GameData.tuning
	var depth := 600
	var seeds := int(t["seed_pool"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--depth="):
			depth = int(a.trim_prefix("--depth="))
		elif a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
	var t0 := Time.get_ticks_msec()
	var problems: PackedStringArray = []
	var all_seeds: Array = range(1, seeds + 1)
	if not all_seeds.has(int(t["challenge_seed"])):
		all_seeds.append(int(t["challenge_seed"]))

	# 1. fuel reach: from every column of every seam, the cheapest plain dig to a can on the next seam
	var can := float(t["fuel"]["can"])
	var drain := float(t["fuel"]["drain_per_second"])
	var worst := 0.0
	var total := 0.0
	var samples := 0
	var seams := 0
	var chunks := depth / int(t["generator"]["chunk_rows"])
	for seed_value in all_seeds:
		var grid := GameData.make_grid(seed_value)
		var sim := DrillSim.new(t, GameData.catalog, grid)
		sim.pruning = false
		var bot := DrillAutopilot.new(sim)
		for k in range(1, chunks + 1):
			var row := k * grid.rows_per_chunk
			var cans: Array = grid.chunk_meta(k + 1)["fuel"]
			seams += 1
			for x in grid.width:
				var best := 1.0e9
				for c in cans:
					best = minf(best, _plain_time(t, grid, Vector2i(x, row), Vector2i((c as Vector2i).x, row + grid.rows_per_chunk)))
				var need := best * drain
				total += need
				samples += 1
				worst = maxf(worst, need)
				if need > can * 0.85:
					problems.append("seed %d: from column %d of the seam at row %d the nearest can on the next seam costs %.1f fuel" % [seed_value, x, row, need])

	# 2. the reference driller, stock drill, both with and without detours for fossils
	var lowest := 999.0
	var hottest := 0.0
	var metres := 0
	var seconds := 0.0
	var ore := 0
	var fossils := 0
	var cans_used := 0
	var digs := 0
	for seed_value in all_seeds:
		for collect in [false, true]:
			var sim2 := DrillSim.new(t, GameData.catalog, GameData.make_grid(seed_value))
			var bot2 := DrillAutopilot.new(sim2)
			bot2.collect = collect
			while not sim2.dead and sim2.depth < depth and sim2.tick < 900000:
				bot2.act()
				sim2.step()
				sim2.events.clear()
				lowest = minf(lowest, sim2.fuel)
				hottest = maxf(hottest, sim2.heat_ratio())
			digs += 1
			metres += sim2.depth
			seconds += sim2.time
			ore += sim2.ore
			fossils += sim2.fossils.size()
			cans_used += sim2.fuel_cans
			if sim2.dead or sim2.depth < depth:
				problems.append("reference driller, seed %d%s: %s at %d m" % [seed_value, " (collecting)" if collect else "", "ended by " + sim2.death_reason if sim2.dead else "stuck", sim2.depth])

	var lines: PackedStringArray = [
		"Mole Velocity - shaft sweep",
		"%s, %s" % [Engine.get_version_info()["string"], Time.get_datetime_string_from_system(true)],
		"Every pooled shaft (%d seeds, plus the challenge shaft) is checked seam by seam for fuel within reach, then dug" % seeds,
		"for %d m by the reference driller with the stock drill - once straight for the fuel, once with detours for fossils." % depth,
		"",
	]
	for p in problems:
		lines.append(p)
	lines.append("SHAFTS: %d dug by the reference driller for %d m each, %d failures, lowest fuel seen %d of %d, hottest %d%%, %.1f m a second, %d ore and %.1f fossils a dig, %.1f fuel cans a dig" % [
		digs, depth, problems.size(), int(lowest), int(float(t["fuel"]["max"])), int(hottest * 100.0), float(metres) / maxf(1.0, seconds), ore / maxi(1, digs), float(fossils) / float(maxi(1, digs)), float(cans_used) / float(maxi(1, digs))])
	lines.append("FUEL REACH: %d seams checked from every column; the nearest can on the next seam costs %.1f fuel on average and %.1f at worst (a can holds %d, a full tank %d)" % [
		seams, total / float(maxi(1, samples)), worst, int(can), int(float(t["fuel"]["max"]))])
	lines.append("sweep %d s" % ((Time.get_ticks_msec() - t0) / 1000))
	for l in lines:
		print(l)
	if depth >= 600 and seeds >= int(t["seed_pool"]):  # only a full sweep replaces the stored report
		var f := FileAccess.open("res://docs/shaft_report.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lines) + "\n")
			f.close()
	quit(1 if not problems.is_empty() else 0)


## Plain drilling time (stock drill, no boost) of the cheapest way from one tile to a lower one.
func _plain_time(t: Dictionary, grid: TileGrid, from: Vector2i, to: Vector2i) -> float:
	var inf := 1.0e9
	var w := grid.width
	var cost := PackedFloat32Array()
	cost.resize(w)
	cost.fill(inf)
	cost[from.x] = 0.0
	for y in range(from.y, to.y + 1):
		var step := PackedFloat32Array()
		step.resize(w)
		for x in w:
			var kind := grid.kind(x, y)
			step[x] = inf if Tile.blocks(kind) else float(t["work"][Tile.NAMES[kind]]) / float(t["drill"]["speed"])
		if y > from.y:
			for x in w:
				cost[x] = cost[x] + step[x] if cost[x] < inf and step[x] < inf else inf
		for x in range(1, w):
			if cost[x - 1] < inf and step[x] < inf:
				cost[x] = minf(cost[x], cost[x - 1] + step[x])
		for x in range(w - 2, -1, -1):
			if cost[x + 1] < inf and step[x] < inf:
				cost[x] = minf(cost[x], cost[x + 1] + step[x])
	return cost[to.x]

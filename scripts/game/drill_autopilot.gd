class_name DrillAutopilot
extends RefCounted
## Reference driller. For each chunk it plans the cheapest way down to a fuel
## can in the next seam (optionally by way of the chunk's brittle seam), then
## steers along that plan and boosts through hard rock. Used by the tests to
## prove every generated shaft can be dug, by the play-test bot (through real
## touches) and behind the menus.

const INF := 1.0e9

var sim: DrillSim
## Visit the chunk's brittle seam for whatever is inside it.
var collect: bool = true
var use_boost: bool = true
## Steer for the tile after next once the drill is well into the current one - what a
## player's thumb has to do, because a touch takes a frame or two to arrive.
var lookahead: bool = false
## What the driller decided this tick (the play-test bot turns these into touches).
var want_col: int = -1      ## column to steer to, -1 = straight down
var want_boost: bool = false

var _path: Array[Vector2i] = []
var _at: int = 0


func _init(p_sim: DrillSim) -> void:
	sim = p_sim


## Call once per tick before sim.step().
func act() -> void:
	decide()
	if want_col >= 0:
		sim.steer_column(want_col)
	else:
		sim.release()
	if want_boost:
		sim.boost()


func decide() -> void:
	want_col = -1
	want_boost = false
	if sim.dead:
		return
	# keep our place on the plan; make a new one when it runs out or the drill has left it
	while _at < _path.size() and _path[_at] == sim.cell:
		_at += 1
	if _at >= _path.size() or (_at > 0 and _path[_at - 1] != sim.cell) or (_at == 0 and not _path.is_empty() and not _adjacent(sim.cell, _path[0])):
		_plan()
	if _at >= _path.size():
		return
	var from := sim.cell
	var next := _path[_at]
	if lookahead and sim.moving and sim.next_cell == next and sim.progress >= 0.35 and _at + 1 < _path.size():
		from = next
		next = _path[_at + 1]
	if next.x != from.x:
		want_col = next.x
	if use_boost and sim.moving and sim.grid.kind(sim.next_cell.x, sim.next_cell.y) == Tile.HARD and sim.boost_left <= 0.0 and sim.boost_cooldown <= 0.0 \
			and sim.fuel > sim.fuel_max * 0.55 and sim.heat > sim.heat_max * 0.35:
		want_boost = true


static func _adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


## Time-like cost of drilling into a tile, with extra for what heats the drill.
func cost_of(kind: int) -> float:
	if Tile.blocks(kind):
		return INF
	var work := float(sim.t["work"].get(Tile.NAMES[kind], 1.0))
	var cost := work / sim.speed
	if kind == Tile.HARD:
		cost += 0.35
	elif kind == Tile.HOT:
		cost += 3.0
	return cost


func _plan() -> void:
	_path.clear()
	_at = 0
	var grid := sim.grid
	var from := sim.cell
	var k := grid.chunk_of(maxi(from.y, 0))
	var seam_row := (k + 1) * grid.rows_per_chunk
	var meta := grid.chunk_meta(k + 1)
	var legs: Array[Vector2i] = []
	var here := grid.chunk_meta(k)
	if collect and not here.is_empty():
		var pocket: Vector2i = here["pocket"]
		var global_pocket := Vector2i(pocket.x, pocket.y + k * grid.rows_per_chunk)
		if pocket.x >= 0 and global_pocket.y > from.y + 1 and grid.kind(global_pocket.x, global_pocket.y) == Tile.BRITTLE:
			legs.append(global_pocket)
	if meta.is_empty() or (meta["fuel"] as Array).is_empty():
		legs.append(Vector2i(from.x, seam_row))  # a hand-built grid: just keep going down
	else:
		# whichever can is cheaper to reach from the last waypoint
		var start := legs[legs.size() - 1] if not legs.is_empty() else from
		var best := Vector2i(-1, -1)
		var best_cost := INF
		for c in meta["fuel"]:
			var can := Vector2i((c as Vector2i).x, seam_row)
			var cost := route_cost(start, can)
			if cost < best_cost:
				best_cost = cost
				best = can
		legs.append(best if best.x >= 0 else Vector2i(from.x, seam_row))
	var at := from
	for goal in legs:
		var leg := route(at, goal)
		if leg.is_empty():
			continue
		_path.append_array(leg)
		at = goal


## Cheapest cost from one tile to another lower down (INF if there is no way).
func route_cost(from: Vector2i, to: Vector2i) -> float:
	var table := _flood(from, to.y)
	return float(table["cost"][to.y - from.y][to.x]) if to.y >= from.y else INF


## The tiles to dig, in order, to get from `from` to `to` (empty if there is no way).
func route(from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	if to.y < from.y:
		return []
	var table := _flood(from, to.y)
	if float(table["cost"][to.y - from.y][to.x]) >= INF:
		return []
	var out: Array[Vector2i] = []
	var c := to
	while c != from:
		out.append(c)
		var step: int = table["prev"][c.y - from.y][c.x]
		if step == 0:
			c = Vector2i(c.x, c.y - 1)
		else:
			c = Vector2i(c.x - step, c.y)
		if out.size() > 4000:
			return []
	out.reverse()
	return out


## Row-by-row shortest paths from `from` down to row `last_row` (the drill never goes up, so each
## row only depends on the one above it and on itself). prev: 0 = came from above, +1 / -1 = came from the left / right.
func _flood(from: Vector2i, last_row: int) -> Dictionary:
	var grid := sim.grid
	var w := grid.width
	var costs: Array[PackedFloat32Array] = []
	var prevs: Array[PackedInt32Array] = []
	for y in range(from.y, last_row + 1):
		var cost := PackedFloat32Array()
		cost.resize(w)
		cost.fill(INF)
		var prev := PackedInt32Array()
		prev.resize(w)
		var step_cost := PackedFloat32Array()
		step_cost.resize(w)
		for x in w:
			step_cost[x] = cost_of(grid.kind(x, y))
		if y == from.y:
			cost[from.x] = 0.0
		else:
			var above := costs[costs.size() - 1]
			for x in w:
				if above[x] < INF and step_cost[x] < INF:
					cost[x] = above[x] + step_cost[x]
		for x in range(1, w):
			if cost[x - 1] < INF and step_cost[x] < INF and cost[x - 1] + step_cost[x] < cost[x]:
				cost[x] = cost[x - 1] + step_cost[x]
				prev[x] = 1
		for x in range(w - 2, -1, -1):
			if cost[x + 1] < INF and step_cost[x] < INF and cost[x + 1] + step_cost[x] < cost[x]:
				cost[x] = cost[x + 1] + step_cost[x]
				prev[x] = -1
		costs.append(cost)
		prevs.append(prev)
	return {"cost": costs, "prev": prevs}

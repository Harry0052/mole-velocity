class_name DrillSim
extends RefCounted
## One Mole Velocity dig as a deterministic fixed-step simulation (no nodes).
##
## Blueprint subsystems as plain methods:
##   DrillMotor     -> _choose_move / _drill (automatic descent, lateral steering, boost)
##   BreakResolver  -> _destroy / _process_cascade (each tile pays out exactly once)
##   HeatFuel       -> the fuel and heat lines in step(), _award (refills clamp)
##   PickupManager  -> _award (gems, fuel cans, fossils)
## The drill moves from tile to tile. It can only ever be in a tile it has
## drilled out, so it cannot overlap bedrock or lava.

const DT := 1.0 / 60.0
const MAX_EVENTS := 160
const SIDES: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]

var t: Dictionary
var grid: TileGrid

var cell: Vector2i = Vector2i.ZERO        ## tile the drill is in
var next_cell: Vector2i = Vector2i.ZERO   ## tile it is drilling into
var progress: float = 0.0                 ## 0..1 of the way into next_cell
var moving: bool = false
var facing: Vector2i = Vector2i(0, 1)
var steering: bool = false
var target_col: int = 0
var blocked: bool = false
var fuel: float = 100.0
var heat: float = 0.0
var fuel_max: float = 100.0
var heat_max: float = 100.0
var speed: float = 7.0
var boost_left: float = 0.0
var boost_cooldown: float = 0.0
var boosts: int = 0
var practice: bool = false                ## first dig: fuel and heat cannot end the run
var dead: bool = false
var death_reason: String = ""             ## fuel | heat
var game_overs: int = 0
var time: float = 0.0
var tick: int = 0

var surface: int = 3
var deepest: int = 0
var depth: int = 0                        ## metres below the surface
var score: int = 0
var ore: int = 0                          ## value of the gems collected
var gems: Dictionary = {}                 ## gem id -> count
var fossils: Array[String] = []
var fuel_cans: int = 0
var tiles_broken: int = 0
var cascades: int = 0
var events: Array[Dictionary] = []
var pruning: bool = true

var _gem_ids: Array[String] = []
var _gem_values: Array[int] = []
var _fossil_ids: Array[String] = []
var _cascade: Array[Dictionary] = []
var _hot_warned: bool = false


func _init(tuning: Dictionary, catalog: Dictionary, p_grid: TileGrid, stats: Dictionary = {}) -> void:
	t = tuning
	grid = p_grid
	for g in catalog.get("gems", []):
		_gem_ids.append(str(g["id"]))
		_gem_values.append(int(g["value"]))
		gems[str(g["id"])] = 0
	for f in catalog.get("fossils", []):
		_fossil_ids.append(str(f["id"]))
	speed = float(stats.get("speed", t["drill"]["speed"]))
	heat_max = float(stats.get("heat_max", t["heat"]["max"]))
	fuel_max = float(stats.get("fuel_max", t["fuel"]["max"]))
	fuel = fuel_max
	surface = int(t["surface_rows"])
	place_at(mini(int(t["start_column"]), grid.width - 1), surface - 1)


## Puts the drill in a tile (drilling it out) with nothing in motion.
func place_at(col: int, row: int) -> void:
	grid.take(col, row)
	cell = Vector2i(col, row)
	next_cell = cell
	progress = 0.0
	moving = false
	blocked = false
	steering = false
	target_col = col
	facing = Vector2i(0, 1)
	boost_left = 0.0
	boost_cooldown = 0.0
	_cascade.clear()
	deepest = row
	_rescore()


## Where the drill is drawn, in tile units (the middle of a tile is at +0.5, +0.5).
func pos() -> Vector2:
	return Vector2(cell) + Vector2(next_cell - cell) * (progress if moving else 0.0)


func boosting() -> bool:
	return boost_left > 0.0


func fuel_ratio() -> float:
	return clampf(fuel / fuel_max, 0.0, 1.0)


func heat_ratio() -> float:
	return clampf(heat / heat_max, 0.0, 1.0)


func band_index() -> int:
	return grid.band_index(cell.y)


# ---- input ------------------------------------------------------------------------
## Steer towards a column. The drill digs sideways until it is in it, then carries on down.
func steer_column(col: int) -> void:
	steering = true
	target_col = clampi(col, 0, grid.width - 1)


## Steer towards a point given in tile units across the shaft.
func steer_to(x: float) -> void:
	steer_column(int(floor(x)))


## Stop steering: straight down from here.
func release() -> void:
	steering = false


## A burst of speed that costs fuel. Returns true if it started.
func boost() -> bool:
	if dead:
		return false
	var cost := float(t["drill"]["boost_cost"])
	if boost_left > 0.0 or boost_cooldown > 0.0 or (fuel < cost and not practice):
		_emit("boost_denied", {"fuel": fuel < cost})
		return false
	fuel = maxf(0.0, fuel - cost)
	boost_left = float(t["drill"]["boost_seconds"])
	boosts += 1
	_emit("boost")
	return true


# ---- stepping -----------------------------------------------------------------------
func step(dt: float = DT) -> void:
	if dead:
		return
	time += dt
	tick += 1
	if boost_left > 0.0:
		boost_left = maxf(0.0, boost_left - dt)
		if boost_left <= 0.0:
			boost_cooldown = float(t["drill"]["boost_cooldown"])
			_emit("boost_end")
	else:
		boost_cooldown = maxf(0.0, boost_cooldown - dt)
	# HeatFuel: fuel only ever drains with time; heat cools with time
	fuel -= float(t["fuel"]["drain_per_second"]) * dt
	if practice:
		fuel = maxf(fuel, float(t["fuel"]["practice_floor"]))
	if fuel <= 0.0:
		fuel = 0.0
		_die("fuel")
		return
	heat = maxf(0.0, heat - float(t["heat"]["cool_per_second"]) * dt)
	if next_to_lava():
		heat += float(t["heat"]["lava_per_second"]) * dt
	_process_cascade()
	if not moving:
		_choose_move()
	if moving:
		_drill(dt)
	_check_heat()


## True when lava is right beside the tile the drill is (mostly) in.
func next_to_lava() -> bool:
	var at := next_cell if moving and progress >= 0.5 else cell
	for d in SIDES:
		if grid.kind(at.x + d.x, at.y + d.y) == Tile.LAVA:
			return true
	return false


## DrillMotor: sideways towards the steering target if that tile can be drilled, otherwise down.
func _choose_move() -> void:
	var want := Vector2i.ZERO
	if steering and target_col != cell.x:
		var dx := signi(target_col - cell.x)
		if not Tile.blocks(grid.kind(cell.x + dx, cell.y)):
			want = Vector2i(dx, 0)
	if want == Vector2i.ZERO and not Tile.blocks(grid.kind(cell.x, cell.y + 1)):
		want = Vector2i(0, 1)
	if want == Vector2i.ZERO:
		if not blocked:
			blocked = true
			_emit("blocked", {"lava": grid.kind(cell.x, cell.y + 1) == Tile.LAVA})
		return
	blocked = false
	next_cell = cell + want
	facing = want
	progress = 0.0
	moving = true


## Drilling work a tile needs right now.
func work_of(kind: int) -> float:
	var work := float(t["work"].get(Tile.NAMES[kind], 1.0))
	if kind == Tile.HARD and boost_left > 0.0:
		work *= float(t["drill"]["boost_hard_factor"])
	return work


func _drill(dt: float) -> void:
	var kind := grid.kind(next_cell.x, next_cell.y)
	if Tile.blocks(kind):  # cannot happen in play; a guard so nothing can ever carry the drill into a blocked tile
		moving = false
		progress = 0.0
		next_cell = cell
		return
	var rate := speed * (float(t["drill"]["boost_mult"]) if boost_left > 0.0 else 1.0) / work_of(kind)
	var step_p := minf(rate * dt, 1.0 - progress)
	if kind == Tile.HARD:  # hard rock heats the drill for as long as it is being ground through
		heat += float(t["heat"]["hard_per_work"]) * float(t["work"]["hard"]) * step_p * (float(t["heat"]["boost_factor"]) if boost_left > 0.0 else 1.0)
	progress += rate * dt
	if progress >= 1.0:
		_arrive()


func _arrive() -> void:
	_destroy(next_cell, true)
	cell = next_cell
	moving = false
	progress = 0.0
	if cell.y > deepest:
		var old_band := grid.band_index(deepest)
		deepest = cell.y
		_rescore()
		if grid.band_index(deepest) != old_band:
			_emit("band", {"index": grid.band_index(deepest)})
		if deepest % grid.rows_per_chunk == 0:
			_emit("seam", {"row": deepest, "chunk": deepest / grid.rows_per_chunk})
		if pruning:
			grid.prune(deepest - 26)


## BreakResolver: removes one tile and pays out whatever it held - once. A tile
## that is already gone pays nothing, however many things try to break it.
func _destroy(c: Vector2i, by_drill: bool) -> void:
	var was := grid.take(c.x, c.y)
	if was.x == Tile.AIR:
		if was.y != Tile.ITEM_NONE:
			_award(was.y, c)  # something lying loose in an open tile
		return
	tiles_broken += 1
	if was.x == Tile.HOT:
		heat += float(t["heat"]["hot_tile"])
	_emit("break", {"cell": c, "kind": was.x, "by_drill": by_drill})
	_award(was.y, c)
	if was.x == Tile.BRITTLE:
		if by_drill:
			cascades += 1
			_emit("cascade", {"cell": c})
		for d in SIDES:
			var n := c + d
			if grid.kind(n.x, n.y) == Tile.BRITTLE:
				_cascade.append({"cell": n, "tick": tick + int(t["cascade_ticks"])})


## The fracture spreads through a brittle seam a few ticks at a time.
func _process_cascade() -> void:
	if _cascade.is_empty():
		return
	var later: Array[Dictionary] = []
	var due: Array[Vector2i] = []
	for e in _cascade:
		if int(e["tick"]) <= tick:
			due.append(e["cell"])
		else:
			later.append(e)
	_cascade = later
	for c in due:
		if grid.kind(c.x, c.y) == Tile.BRITTLE:
			_destroy(c, false)


## PickupManager.
func _award(item: int, c: Vector2i) -> void:
	if item == Tile.ITEM_NONE:
		return
	if Tile.is_gem(item):
		var id := _gem_ids[item - 1]
		gems[id] = int(gems.get(id, 0)) + 1
		ore += _gem_values[item - 1]
		_emit("gem", {"id": id, "value": _gem_values[item - 1], "cell": c})
	elif item == Tile.ITEM_FUEL:
		var before := fuel
		fuel = minf(fuel_max, fuel + float(t["fuel"]["can"]))  # a refill never overfills the tank
		fuel_cans += 1
		_emit("fuel", {"gain": fuel - before, "cell": c})
	elif item - Tile.ITEM_FOSSIL < _fossil_ids.size():
		var fid := _fossil_ids[item - Tile.ITEM_FOSSIL]
		fossils.append(fid)
		_emit("fossil", {"id": fid, "cell": c})
	_rescore()


func _check_heat() -> void:
	if practice:
		heat = minf(heat, heat_max * float(t["heat"]["practice_cap"]))
	elif heat >= heat_max:
		heat = heat_max
		_die("heat")
		return
	var warn := heat_max * float(t["heat"]["warn"])
	if heat >= warn and not _hot_warned:
		_hot_warned = true
		_emit("hot")
	elif heat < warn - heat_max * 0.12:
		_hot_warned = false


func _die(reason: String) -> void:
	dead = true
	game_overs += 1
	death_reason = reason
	moving = false
	_emit("die", {"reason": reason})


## HeightScore: depth is the deepest row reached, so standing still or digging sideways can never raise it.
func _rescore() -> void:
	depth = maxi(0, deepest - (surface - 1))
	score = depth * int(t["score"]["per_meter"]) + ore + fossils.size() * int(t["score"]["fossil"])


func _emit(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type, "cell": cell, "tick": tick}
	for k in extra:
		e[k] = extra[k]
	events.append(e)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)


# ---- checkpoints (resume after the app was closed) ---------------------------------------
func checkpoint() -> Dictionary:
	return {"row": cell.y, "col": cell.x, "ore": ore, "gems": gems.duplicate(), "fossils": fossils.duplicate(),
		"fuel": fuel, "heat": heat, "boosts": boosts, "fuel_cans": fuel_cans}


## Restores a dig at the seam it was saved at, with at least a fair amount of fuel and a cool drill.
func apply_checkpoint(cp: Dictionary) -> void:
	place_at(clampi(int(cp.get("col", cell.x)), 0, grid.width - 1), maxi(surface - 1, int(cp.get("row", cell.y))))
	ore = maxi(0, int(cp.get("ore", 0)))
	for id in gems.keys():
		gems[id] = maxi(0, int((cp.get("gems", {}) as Dictionary).get(id, 0)))
	fossils.clear()
	for f in cp.get("fossils", []):
		if _fossil_ids.has(str(f)):
			fossils.append(str(f))
	boosts = maxi(0, int(cp.get("boosts", 0)))
	fuel_cans = maxi(0, int(cp.get("fuel_cans", 0)))
	fuel = clampf(maxf(float(cp.get("fuel", fuel_max)), fuel_max * 0.6), 0.0, fuel_max)
	heat = clampf(minf(float(cp.get("heat", 0.0)), heat_max * 0.4), 0.0, heat_max)
	_rescore()

class_name DrillFixtures
extends RefCounted
## Shared builders for the Mole Velocity tests.

const AIR5 := "_____"


static func tuning() -> Dictionary:
	GameData.ensure_loaded()
	return GameData.tuning


static func catalog() -> Dictionary:
	GameData.ensure_loaded()
	return GameData.catalog


## A drill at the surface of a hand-built shaft. `ground` rows use the legend of
## data/tutorial.json; three rows of open air are put on top, like the real
## surface, and below the rows the shaft is plain soft earth. The drill starts
## in the air just above the ground, in column `col`.
static func sim_in(ground: Array, col: int = 2, p_tuning: Dictionary = {}) -> DrillSim:
	var w := 0
	for row in ground:
		w = maxi(w, str(row).length())
	var rows: Array = []
	for i in 3:
		rows.append("_".repeat(maxi(w, 1)))
	rows.append_array(ground)
	var s := DrillSim.new(p_tuning if not p_tuning.is_empty() else tuning(), catalog(), TileGrid.from_rows(rows))
	s.pruning = false
	s.place_at(col, 2)
	return s


## A drill in a generated shaft.
static func sim_on(seed_value: int, with_tutorial: bool = false) -> DrillSim:
	return DrillSim.new(tuning(), catalog(), GameData.make_grid(seed_value, with_tutorial))


static func step(s: DrillSim, ticks: int) -> void:
	for i in ticks:
		s.step()


static func step_until(s: DrillSim, cond: Callable, max_ticks: int = 3000) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		s.step()
	return max_ticks if cond.call() else -1


## Digs with the reference driller until `cond` is true, the run is over, or `max_ticks` pass.
static func dig(bot: DrillAutopilot, cond: Callable, max_ticks: int = 60000) -> int:
	for i in max_ticks:
		if bot.sim.dead or cond.call():
			return i
		bot.act()
		bot.sim.step()
	return max_ticks


static func count_events(s: DrillSim, type: String) -> int:
	var n := 0
	for e in s.events:
		if str(e["type"]) == type:
			n += 1
	return n


## How many tiles of one kind the "break" events report.
static func broken(s: DrillSim, kind: int) -> int:
	var n := 0
	for e in s.events:
		if str(e["type"]) == "break" and int(e["kind"]) == kind:
			n += 1
	return n


static func last_event(s: DrillSim, type: String) -> Dictionary:
	for k in range(s.events.size() - 1, -1, -1):
		if str(s.events[k]["type"]) == type:
			return s.events[k]
	return {}


## Ticks the stock drill needs for one tile of the given kind.
static func ticks_for(kind: String) -> float:
	var t := tuning()
	return float(t["work"][kind]) / float(t["drill"]["speed"]) * 60.0

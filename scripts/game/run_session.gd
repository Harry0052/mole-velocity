class_name RunSession
extends RefCounted
## One dig from the surface (or a resume) to the banked result.

var sim: DrillSim
var grid: TileGrid
var run_id: int = 0
var seed_value: int = 0
var mode: String = "casual"
var with_tutorial: bool = false
var resumed: bool = false
var banked: Dictionary = {}

var _finished: bool = false
var _saved_row: int = 0


static func start_new(save: Dictionary, tutorial: bool = false) -> RunSession:
	GameData.ensure_loaded()
	Progress.bank_interrupted(save)
	var s := RunSession.new()
	s.run_id = Progress.begin_run(save, tutorial)
	var session: Dictionary = save["session"]
	s.seed_value = int(session["seed"])
	s.mode = str(session["mode"])
	s.with_tutorial = tutorial
	s.grid = GameData.make_grid(s.seed_value, tutorial)
	s.sim = DrillSim.new(GameData.tuning, GameData.catalog, s.grid, Progress.stats_for(save, s.mode))
	s.sim.practice = tutorial
	return s


static func resume(save: Dictionary) -> RunSession:
	GameData.ensure_loaded()
	if not Progress.has_resumable_session(save):
		return start_new(save)
	var session: Dictionary = save["session"]
	var s := RunSession.new()
	s.resumed = true
	s.run_id = int(session["run_id"])
	s.seed_value = int(session["seed"])
	s.mode = str(session["mode"])
	s.grid = GameData.make_grid(s.seed_value, bool(session["lead"]))
	s.sim = DrillSim.new(GameData.tuning, GameData.catalog, s.grid, Progress.stats_for(save, s.mode))
	s.sim.apply_checkpoint(session)
	s._saved_row = int(session["row"])
	return s


## The first dig's coaching is over: fuel and heat count from here on.
func end_tutorial() -> void:
	with_tutorial = false
	sim.practice = false


## True once the drill is below the authored first dig.
func past_tutorial() -> bool:
	return sim.deepest >= int(GameData.tuning["tutorial_end_row"])


## Saves a checkpoint when the drill has reached a new seam. Returns true if it did.
func maybe_checkpoint(save: Dictionary) -> bool:
	if _finished or sim.dead or with_tutorial or sim.moving or sim.cell.y <= _saved_row or sim.cell.y % grid.rows_per_chunk != 0:
		return false
	_saved_row = sim.cell.y
	Progress.checkpoint(save, run_id, sim.checkpoint())
	return true


func summary() -> Dictionary:
	return {"run_id": run_id, "mode": mode, "depth": sim.depth, "score": sim.score, "ore": sim.ore, "gems": sim.gems.duplicate(),
		"fossils": sim.fossils.duplicate(), "reason": sim.death_reason, "boosts": sim.boosts, "time": int(sim.time), "band": sim.band_index()}


func finish(save: Dictionary) -> Dictionary:
	if _finished:
		return banked
	_finished = true
	banked = Progress.bank_run(save, summary())
	return banked


func is_finished() -> bool:
	return _finished

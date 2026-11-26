class_name Progress
extends RefCounted
## MuseumSave and the rest of the persistent rules: banked ore, garage
## upgrades, the two modes and their bests, the museum collection and its
## decoration, and the resumable session. Pure functions on the save
## Dictionary; a dig pays out exactly once (keyed by run id).

const SAVE_VERSION := 1
const MODES: PackedStringArray = ["casual", "challenge"]

const DEFAULTS := {
	"settings": {"left_handed": false},
	"mode": "casual",
	"ore": 0,
	"lifetime_ore": 0,
	"total_runs": 0,
	"best_depth": {"casual": 0, "challenge": 0},
	"best_score": {"casual": 0, "challenge": 0},
	"upgrades": {"speed": 0, "heat": 0},
	"museum_gems": {},
	"museum_fossils": {},
	"display": {"backdrop": "back_earth", "centre": ""},
	"unlocked_content_ids": ["back_earth"],
	"next_run_id": 1,
	"last_banked_run_id": 0,
	"session": {
		"active": false, "run_id": 0, "seed": 1, "mode": "casual", "lead": false,
		"row": 0, "col": 10, "ore": 0, "gems": {}, "fossils": [], "fuel": 100.0, "heat": 0.0, "boosts": 0, "fuel_cans": 0,
	},
}
const FREE_IDS: PackedStringArray = ["back_earth"]


static func sanitize(d: Dictionary) -> void:
	for key in ["ore", "lifetime_ore", "total_runs", "last_banked_run_id"]:
		d[key] = maxi(0, int(d[key]))
	d["lifetime_ore"] = maxi(int(d["lifetime_ore"]), int(d["ore"]))
	d["next_run_id"] = maxi(int(d["last_banked_run_id"]) + 1, int(d["next_run_id"]))
	if not MODES.has(str(d["mode"])):
		d["mode"] = "casual"
	for table in ["best_depth", "best_score"]:
		var bests: Dictionary = d[table]
		for key in bests.keys():
			if not MODES.has(str(key)) or typeof(bests[key]) not in [TYPE_INT, TYPE_FLOAT]:
				bests.erase(key)
		for mode in MODES:
			bests[mode] = maxi(0, int(bests.get(mode, 0)))
	var upgrades: Dictionary = d["upgrades"]
	for key in upgrades.keys():
		if not (GameData.tuning["upgrades"] as Dictionary).has(str(key)) or typeof(upgrades[key]) not in [TYPE_INT, TYPE_FLOAT]:
			upgrades.erase(key)
	for id in GameData.tuning["upgrades"]:
		upgrades[id] = clampi(int(upgrades.get(id, 0)), 0, max_level(str(id)))
	d["museum_gems"] = _clean_counts(d["museum_gems"], "gems")
	d["museum_fossils"] = _clean_counts(d["museum_fossils"], "fossils")
	var unlocked: Array = d["unlocked_content_ids"]
	for id in FREE_IDS:
		if not unlocked.has(id):
			unlocked.append(id)
	grant_due_unlocks(d)  # a save never holds fewer backdrops than its museum has earned
	var display: Dictionary = d["display"]
	if GameData.find("backdrops", str(display.get("backdrop", ""))).is_empty() or not unlocked.has(str(display.get("backdrop", ""))):
		display["backdrop"] = "back_earth"
	if fossil_count(d, str(display.get("centre", ""))) <= 0:
		display["centre"] = ""
	var session: Dictionary = d["session"]
	for key in ["run_id", "row", "col", "ore", "boosts", "fuel_cans"]:
		session[key] = maxi(0, int(session[key]))
	session["col"] = clampi(int(session["col"]), 0, int(GameData.tuning["width"]) - 1)
	session["fuel"] = clampf(float(session["fuel"]), 0.0, float(GameData.tuning["fuel"]["max"]))
	session["heat"] = maxf(0.0, float(session["heat"]))
	session["gems"] = _clean_counts(session["gems"], "gems")
	var found: Array = []
	if typeof(session["fossils"]) == TYPE_ARRAY:
		for id in session["fossils"]:
			if typeof(id) == TYPE_STRING and not GameData.find("fossils", id).is_empty():
				found.append(id)
	session["fossils"] = found
	if not MODES.has(str(session["mode"])):
		session["mode"] = "casual"
		session["active"] = false
	if bool(session["active"]) and int(session["run_id"]) <= int(d["last_banked_run_id"]):
		session["active"] = false


static func _clean_counts(value: Variant, list_name: String) -> Dictionary:
	var clean := {}
	if typeof(value) == TYPE_DICTIONARY:
		for key in value:
			if typeof(value[key]) in [TYPE_INT, TYPE_FLOAT] and not GameData.find(list_name, str(key)).is_empty():
				clean[str(key)] = maxi(0, int(value[key]))
	return clean


# ---- garage -------------------------------------------------------------------
static func max_level(id: String) -> int:
	return ((GameData.tuning["upgrades"][id] as Dictionary)["costs"] as Array).size()


static func level(d: Dictionary, id: String) -> int:
	return int((d["upgrades"] as Dictionary).get(id, 0))


## Price of the next level of an upgrade, or -1 when it is at its top level.
static func upgrade_cost(d: Dictionary, id: String) -> int:
	if not (GameData.tuning["upgrades"] as Dictionary).has(id) or level(d, id) >= max_level(id):
		return -1
	return int(GameData.tuning["upgrades"][id]["costs"][level(d, id)])


## Returns "ok", "max", "poor" or "unknown".
static func buy_upgrade(d: Dictionary, id: String) -> String:
	if not (GameData.tuning["upgrades"] as Dictionary).has(id):
		return "unknown"
	var cost := upgrade_cost(d, id)
	if cost < 0:
		return "max"
	if int(d["ore"]) < cost:
		return "poor"
	d["ore"] = int(d["ore"]) - cost
	(d["upgrades"] as Dictionary)[id] = level(d, id) + 1
	return "ok"


## The drill's numbers for a mode. Upgrades count in casual digs only; the challenge always uses the stock drill.
static func stats_for(d: Dictionary, mode: String) -> Dictionary:
	GameData.ensure_loaded()
	var t := GameData.tuning
	var speed := float(t["drill"]["speed"])
	var heat_max := float(t["heat"]["max"])
	if mode == "casual":
		speed *= 1.0 + float(t["upgrades"]["speed"]["step"]) * float(level(d, "speed"))
		heat_max += float(t["upgrades"]["heat"]["step"]) * float(level(d, "heat"))
	return {"speed": speed, "heat_max": heat_max, "fuel_max": float(t["fuel"]["max"])}


# ---- museum --------------------------------------------------------------------
static func gem_count(d: Dictionary, id: String) -> int:
	return int((d["museum_gems"] as Dictionary).get(id, 0))


static func fossil_count(d: Dictionary, id: String) -> int:
	return int((d["museum_fossils"] as Dictionary).get(id, 0))


static func total_fossils(d: Dictionary) -> int:
	var n := 0
	for id in d["museum_fossils"]:
		n += int(d["museum_fossils"][id])
	return n


static func owns(d: Dictionary, id: String) -> bool:
	return (d["unlocked_content_ids"] as Array).has(id)


## Opens every backdrop the museum's fossils have earned. Returns the new ones.
static func grant_due_unlocks(d: Dictionary) -> Array:
	var total := total_fossils(d)
	var unlocked: Array = d["unlocked_content_ids"]
	var fresh: Array = []
	for b in GameData.backdrops():
		if int(b["need"]) <= total and not unlocked.has(str(b["id"])):
			unlocked.append(str(b["id"]))
			fresh.append(b)
	return fresh


## The locked backdrop that needs the fewest further fossils ({} if all are open).
static func next_unlock(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for b in GameData.backdrops():
		if not owns(d, str(b["id"])) and (best.is_empty() or int(b["need"]) < int(best["need"])):
			best = b
	return best


static func set_backdrop(d: Dictionary, id: String) -> bool:
	if GameData.find("backdrops", id).is_empty() or not owns(d, id):
		return false
	(d["display"] as Dictionary)["backdrop"] = id
	return true


## Chooses which fossil stands on the centre plinth. Only one that has been found can be shown.
static func set_centre(d: Dictionary, fossil_id: String) -> bool:
	if fossil_count(d, fossil_id) <= 0:
		return false
	(d["display"] as Dictionary)["centre"] = fossil_id
	return true


# ---- digs ----------------------------------------------------------------------
static func seed_for_run(run_id: int, mode: String) -> int:
	GameData.ensure_loaded()
	if mode == "challenge":
		return int(GameData.tuning["challenge_seed"])  # the same shaft every time, so depths can be compared
	return 1 + ((run_id * 7 + 3) % int(GameData.tuning["seed_pool"]))


static func begin_run(d: Dictionary, with_tutorial: bool = false) -> int:
	var run_id := int(d["next_run_id"])
	var mode := str(d["mode"])
	d["next_run_id"] = run_id + 1
	d["session"] = {
		"active": true, "run_id": run_id, "seed": seed_for_run(run_id, mode), "mode": mode, "lead": with_tutorial,
		"row": 0, "col": int(GameData.tuning["start_column"]), "ore": 0, "gems": {}, "fossils": [],
		"fuel": float(GameData.tuning["fuel"]["max"]), "heat": 0.0, "boosts": 0, "fuel_cans": 0,
	}
	return run_id


static func checkpoint(d: Dictionary, run_id: int, cp: Dictionary) -> void:
	var session: Dictionary = d["session"]
	if not bool(session["active"]) or int(session["run_id"]) != run_id:
		return
	for key in ["row", "col", "ore", "boosts", "fuel_cans"]:
		session[key] = int(cp.get(key, session[key]))
	session["fuel"] = float(cp.get("fuel", session["fuel"]))
	session["heat"] = float(cp.get("heat", session["heat"]))
	session["gems"] = (cp.get("gems", {}) as Dictionary).duplicate()
	session["fossils"] = (cp.get("fossils", []) as Array).duplicate()


static func has_resumable_session(d: Dictionary) -> bool:
	var session: Dictionary = d["session"]
	return bool(session["active"]) and int(session["run_id"]) > int(d["last_banked_run_id"]) and int(session["row"]) >= int(GameData.tuning["generator"]["chunk_rows"])


static func score_of(depth: int, ore: int, fossils: int) -> int:
	GameData.ensure_loaded()
	return depth * int(GameData.tuning["score"]["per_meter"]) + ore + fossils * int(GameData.tuning["score"]["fossil"])


## Pays out a finished dig exactly once: ore to the garage, finds to the museum.
## summary = {run_id, mode, depth, score, ore, gems: {id: n}, fossils: [ids]}
static func bank_run(d: Dictionary, summary: Dictionary) -> Dictionary:
	var run_id := int(summary.get("run_id", 0))
	if run_id <= int(d["last_banked_run_id"]):
		return {"banked": false, "ore": 0, "fossils": [], "new_best": false, "unlocked": []}
	d["last_banked_run_id"] = run_id
	var ore := maxi(0, int(summary.get("ore", 0)))
	d["ore"] = int(d["ore"]) + ore
	d["lifetime_ore"] = int(d["lifetime_ore"]) + ore
	d["total_runs"] = int(d["total_runs"]) + 1
	var shelf: Dictionary = d["museum_gems"]
	var counts: Dictionary = summary.get("gems", {})
	for id in counts:
		if not GameData.find("gems", str(id)).is_empty():
			shelf[str(id)] = int(shelf.get(str(id), 0)) + maxi(0, int(counts[id]))
	var cases: Dictionary = d["museum_fossils"]
	var found: Array = []
	for id in summary.get("fossils", []):
		if typeof(id) == TYPE_STRING and not GameData.find("fossils", id).is_empty():
			cases[id] = int(cases.get(id, 0)) + 1
			found.append(id)
	if str((d["display"] as Dictionary)["centre"]).is_empty() and not found.is_empty():
		(d["display"] as Dictionary)["centre"] = str(found[0])  # the first fossil ever found goes on show
	var mode := str(summary.get("mode", "casual"))
	if not MODES.has(mode):
		mode = "casual"
	var depth := maxi(0, int(summary.get("depth", 0)))
	var new_best := depth > int(d["best_depth"][mode])
	d["best_depth"][mode] = maxi(int(d["best_depth"][mode]), depth)
	d["best_score"][mode] = maxi(int(d["best_score"][mode]), maxi(0, int(summary.get("score", 0))))
	var session: Dictionary = d["session"]
	if int(session["run_id"]) == run_id:
		session["active"] = false
	return {"banked": true, "ore": ore, "fossils": found, "new_best": new_best, "unlocked": grant_due_unlocks(d)}


## Banks a dig that never reached its result screen (app closed, or a new dig started).
static func bank_interrupted(d: Dictionary) -> Dictionary:
	var session: Dictionary = d["session"]
	if not bool(session["active"]):
		return {"banked": false, "ore": 0, "fossils": [], "new_best": false, "unlocked": []}
	var depth := maxi(0, int(session["row"]) - (int(GameData.tuning["surface_rows"]) - 1))
	return bank_run(d, {"run_id": int(session["run_id"]), "mode": str(session["mode"]), "depth": depth, "ore": int(session["ore"]),
		"gems": session["gems"], "fossils": session["fossils"],
		"score": score_of(depth, int(session["ore"]), (session["fossils"] as Array).size())})

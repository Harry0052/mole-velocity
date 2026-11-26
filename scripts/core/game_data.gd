class_name GameData
extends RefCounted
## Loads the authored JSON content (tuning, the first dig, the catalog of finds).

static var tuning: Dictionary = {}
static var catalog: Dictionary = {}
static var tutorial: Dictionary = {}


static func load_all() -> void:
	tuning = read_json("res://data/tuning.json")
	catalog = read_json("res://data/catalog.json")
	tutorial = read_json("res://data/tutorial.json")


static func ensure_loaded() -> void:
	if tuning.is_empty():
		load_all()


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: %s is missing or not a JSON object" % path)
		return {}
	return parsed


static func gems() -> Array:
	ensure_loaded()
	return catalog.get("gems", [])


static func fossils() -> Array:
	ensure_loaded()
	return catalog.get("fossils", [])


static func backdrops() -> Array:
	ensure_loaded()
	return catalog.get("backdrops", [])


static func find(list_name: String, id: String) -> Dictionary:
	ensure_loaded()
	for entry in catalog.get(list_name, []):
		if str(entry["id"]) == id:
			return entry
	return {}


static func bands() -> Array:
	ensure_loaded()
	return tuning["generator"]["bands"]


## A fresh shaft for one dig.
static func make_grid(seed_value: int, with_tutorial: bool = false) -> TileGrid:
	ensure_loaded()
	return TileGrid.new(DepthGenerator.new(seed_value, tuning, catalog, tutorial, with_tutorial))

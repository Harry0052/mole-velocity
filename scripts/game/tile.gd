class_name Tile
extends RefCounted
## Tile kinds and item numbers of the shaft grid.

const AIR := 0
const SOFT := 1
const MEDIUM := 2
const HARD := 3
const BRITTLE := 4
const HOT := 5
const LAVA := 6
const SOLID := 7
const NAMES: PackedStringArray = ["air", "soft", "medium", "hard", "brittle", "hot", "lava", "solid"]

## Items inside a tile: 0 none, 1-4 the four gems (cheapest first), 5 a fuel can, 6 and up the fossils.
const ITEM_NONE := 0
const ITEM_FUEL := 5
const ITEM_FOSSIL := 6
const GEM_COUNT := 4


## Bedrock and lava cannot be drilled.
static func blocks(kind: int) -> bool:
	return kind == SOLID or kind == LAVA


static func is_gem(item: int) -> bool:
	return item >= 1 and item <= GEM_COUNT


static func is_fossil(item: int) -> bool:
	return item >= ITEM_FOSSIL


## Kind and item for one character of an authored row (see data/tutorial.json).
static func from_char(c: String) -> Vector2i:
	match c:
		".":
			return Vector2i(SOFT, ITEM_NONE)
		"m":
			return Vector2i(MEDIUM, ITEM_NONE)
		"h":
			return Vector2i(HARD, ITEM_NONE)
		"#":
			return Vector2i(SOLID, ITEM_NONE)
		"b":
			return Vector2i(BRITTLE, ITEM_NONE)
		"o":
			return Vector2i(HOT, ITEM_NONE)
		"L":
			return Vector2i(LAVA, ITEM_NONE)
		"F":
			return Vector2i(BRITTLE, ITEM_FOSSIL)
		"T":
			return Vector2i(BRITTLE, ITEM_FOSSIL + 1)
		"q":
			return Vector2i(SOFT, 1)
		"a":
			return Vector2i(MEDIUM, 2)
		"e":
			return Vector2i(MEDIUM, 3)
		"r":
			return Vector2i(HARD, 4)
		"f":
			return Vector2i(SOFT, ITEM_FUEL)
	return Vector2i(AIR, ITEM_NONE)

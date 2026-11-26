class_name TileGrid
extends RefCounted
## TileGrid: the tiles the drill can see and reach, as a rolling window of rows
## over the generated shaft. Rows above the window have scrolled away for good
## (the drill never goes up); rows below it are generated on demand.

var width: int = 20
var rows_per_chunk: int = 30

var _gen: DepthGenerator
var _kinds: Array[PackedByteArray] = []
var _items: Array[PackedByteArray] = []
var _first: int = 0          ## row number of _kinds[0]
var _meta: Dictionary = {}   ## chunk index -> {vein, fuel, pocket} for the reference driller and the tests
var _fill: int = Tile.SOFT   ## what a hand-built grid is made of below its authored rows


func _init(generator: DepthGenerator, p_width: int = 20) -> void:
	_gen = generator
	if generator != null:
		width = generator.width
		rows_per_chunk = generator.rows
	else:
		width = p_width


## A hand-built grid for unit tests: `ascii` rows use the legend of data/tutorial.json and start at row 0.
## Below them the shaft is plain soft earth for ever.
static func from_rows(ascii: Array, fill: int = Tile.SOFT) -> TileGrid:
	var w := 0
	for row in ascii:
		w = maxi(w, str(row).length())
	var g := TileGrid.new(null, w)
	g._fill = fill
	for row in ascii:
		var kr := PackedByteArray()
		kr.resize(w)
		var ir := PackedByteArray()
		ir.resize(w)
		for x in w:
			var tile := Tile.from_char(str(row)[x]) if x < str(row).length() else Vector2i(Tile.AIR, 0)
			kr[x] = tile.x
			ir[x] = tile.y
		g._kinds.append(kr)
		g._items.append(ir)
	return g


func first_row() -> int:
	return _first


func last_row() -> int:
	return _first + _kinds.size() - 1


func window_rows() -> int:
	return _kinds.size()


## Makes sure row `row` exists.
func ensure(row: int) -> void:
	while last_row() < row:
		if _gen == null:
			var kr := PackedByteArray()
			kr.resize(width)
			kr.fill(_fill)
			var ir := PackedByteArray()
			ir.resize(width)
			_kinds.append(kr)
			_items.append(ir)
		else:
			var k := (last_row() + 1) / rows_per_chunk
			var c := _gen.chunk(k)
			_kinds.append_array(c["kinds"])
			_items.append_array(c["items"])
			_meta[k] = {"vein": c["vein"], "fuel": c["fuel"], "pocket": c["pocket"]}


## Kind of the tile at (x, y). Outside the shaft is bedrock; above the window is open air.
func kind(x: int, y: int) -> int:
	if x < 0 or x >= width:
		return Tile.SOLID
	if y < _first:
		return Tile.AIR
	ensure(y)
	return _kinds[y - _first][x]


func item(x: int, y: int) -> int:
	if x < 0 or x >= width or y < _first:
		return Tile.ITEM_NONE
	ensure(y)
	return _items[y - _first][x]


## Removes the tile at (x, y) and hands back what was there: Vector2i(kind, item).
## A second call on the same tile returns air and nothing, so nothing can be awarded twice.
func take(x: int, y: int) -> Vector2i:
	if x < 0 or x >= width or y < _first:
		return Vector2i(Tile.AIR, Tile.ITEM_NONE)
	ensure(y)
	var j := y - _first
	var was := Vector2i(_kinds[j][x], _items[j][x])
	_kinds[j][x] = Tile.AIR
	_items[j][x] = Tile.ITEM_NONE
	return was


func set_tile(x: int, y: int, p_kind: int, p_item: int = Tile.ITEM_NONE) -> void:
	ensure(y)
	_kinds[y - _first][x] = p_kind
	_items[y - _first][x] = p_item


## Chunk index of a row, and what the generator knows about that chunk ({} for a hand-built grid).
func chunk_of(row: int) -> int:
	return row / rows_per_chunk


func chunk_meta(k: int) -> Dictionary:
	if _gen == null:
		return {}
	ensure((k + 1) * rows_per_chunk - 1)
	return _meta.get(k, {})


## Geology band of a row (0 = the shallowest; always 0 for a hand-built grid).
func band_index(row: int) -> int:
	return _gen.band_index(row) if _gen != null else 0


func band(row: int) -> Dictionary:
	return _gen.band(row) if _gen != null else {}


## Forgets rows above `keep_from` (never more than the window holds).
func prune(keep_from: int) -> void:
	var drop := mini(keep_from - _first, _kinds.size() - 1)
	if drop <= 0:
		return
	_kinds = _kinds.slice(drop)
	_items = _items.slice(drop)
	_first += drop
	for k in _meta.keys():
		if (int(k) + 1) * rows_per_chunk <= _first:
			_meta.erase(k)

class_name DepthGenerator
extends RefCounted
## DepthGenerator: the endless shaft, built one chunk of rows at a time as a
## pure function of (seed, chunk index).
##
## What every chunk guarantees:
##  - its first row is a seam of soft earth across the whole shaft holding two
##    fuel cans, one in each half (so a refill is never more than half the
##    shaft away);
##  - an easy vein of soft and medium earth winds from seam to seam;
##  - no dead ends: from every tile the drill can stand in there is a way down
##    that needs no bedrock, lava or hot rock;
##  - lava never touches the vein or a seam.

var seed_value: int
var tutorial: bool = false
var width: int = 20
var rows: int = 30

var _t: Dictionary
var _g: Dictionary
var _bands: Array = []
var _gem_ids: Array = []
var _fossil_ids: Array = []
var _tut_rows: Array = []
var _tut_first: int = 3


func _init(p_seed: int, tuning: Dictionary, catalog: Dictionary, tutorial_data: Dictionary = {}, with_tutorial: bool = false) -> void:
	seed_value = p_seed
	_t = tuning
	_g = tuning["generator"]
	_bands = _g["bands"]
	width = int(tuning["width"])
	rows = int(_g["chunk_rows"])
	for gem in catalog.get("gems", []):
		_gem_ids.append(str(gem["id"]))
	for fossil in catalog.get("fossils", []):
		_fossil_ids.append(str(fossil["id"]))
	tutorial = with_tutorial and not tutorial_data.is_empty()
	if tutorial:
		_tut_rows = tutorial_data["rows"]
		_tut_first = int(tutorial_data["first_row"])


func h01(a: int, b: int, salt: int) -> float:
	var h: int = ((seed_value & 0x3FFFFFFF) * 374761393 + a * 668265263 + b * 2246822519 + salt * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


## Smooth value noise over the whole shaft (continuous across chunks).
func noise(x: float, y: float, cell: float, salt: int) -> float:
	var fx := x / cell
	var fy := y / cell
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var top := lerpf(h01(ix, iy, salt), h01(ix + 1, iy, salt), tx)
	var bottom := lerpf(h01(ix, iy + 1, salt), h01(ix + 1, iy + 1, salt), tx)
	return lerpf(top, bottom, ty)


## Which geology band a row belongs to (0 = the shallowest).
func band_index(row: int) -> int:
	var depth := row - int(_t["surface_rows"])
	var best := 0
	for i in _bands.size():
		if depth >= int(_bands[i]["from"]):
			best = i
	return best


func band(row: int) -> Dictionary:
	return _bands[band_index(row)]


## Column where the easy vein enters chunk k.
func vein_start(k: int) -> int:
	if k <= 0:
		return int(_t["start_column"])
	return 3 + int(h01(k, 0, 71) * float(width - 6))


## The two fuel-can columns of the seam at the top of chunk k (k >= 1), one in each half.
func fuel_columns(k: int) -> Vector2i:
	var half := width / 2
	return Vector2i(1 + int(h01(k, 1, 75) * float(half - 2)), half + 1 + int(h01(k, 2, 76) * float(half - 2)))


## The vein's cells in chunk k, in digging order (local coordinates).
func vein_cells(k: int) -> Array[Vector2i]:
	var first := int(_t["surface_rows"]) if k == 0 else 0
	var col := vein_start(k)
	var end_col := vein_start(k + 1)
	var cells: Array[Vector2i] = [Vector2i(col, first)]
	for j in range(first + 1, rows):
		var remaining := rows - j
		var need := end_col - col
		var step := 0
		if absi(need) >= remaining:
			step = signi(need)
		else:
			var roll := h01(k, j, 73)
			if roll < 0.28:
				step = -1
			elif roll < 0.56:
				step = 1
			if h01(k, j, 74) < float(absi(need)) / float(remaining):
				step = signi(need)
		var next := clampi(col + step, 1, width - 2)
		cells.append(Vector2i(col, j))
		if next != col:
			cells.append(Vector2i(next, j))
		col = next
	return cells


func _pick_gem(b: Dictionary, roll: float) -> int:
	var gems: Dictionary = b["gems"]
	var acc := 0.0
	var last := 1
	for id in gems:
		var index := _gem_ids.find(str(id)) + 1
		if index <= 0:
			continue
		last = index
		acc += float(gems[id])
		if roll < acc:
			return index
	return last


## Builds chunk k: {k, kinds, items, vein, fuel, pocket}. kinds / items are one PackedByteArray per row.
func chunk(k: int) -> Dictionary:
	var base := k * rows
	var n := rows * width
	var kinds: Array[PackedByteArray] = []
	var items: Array[PackedByteArray] = []
	for j in rows:
		var kr := PackedByteArray()
		kr.resize(width)
		var ir := PackedByteArray()
		ir.resize(width)
		kinds.append(kr)
		items.append(ir)
	# 1. blobs of rock: each tile gets a score, and the top slices of the chunk become hard / medium / bedrock / hot
	var rock := PackedFloat32Array()
	rock.resize(n)
	var slab := PackedFloat32Array()
	slab.resize(n)
	var glow := PackedFloat32Array()
	glow.resize(n)
	for j in rows:
		for x in width:
			var r := base + j
			rock[j * width + x] = 0.7 * noise(float(x), float(r), 3.4, 11) + 0.3 * h01(x, r, 12)
			slab[j * width + x] = 0.8 * noise(float(x), float(r), 2.7, 23) + 0.2 * h01(x, r, 24)
			glow[j * width + x] = 0.75 * noise(float(x), float(r), 2.2, 31) + 0.25 * h01(x, r, 32)
	var rock_sorted := rock.duplicate()
	rock_sorted.sort()
	var slab_sorted := slab.duplicate()
	slab_sorted.sort()
	var glow_sorted := glow.duplicate()
	glow_sorted.sort()
	for j in rows:
		var b := band(base + j)
		var hard_at := _quantile(rock_sorted, 1.0 - float(b["hard"]))
		var medium_at := _quantile(rock_sorted, 1.0 - float(b["hard"]) - float(b["medium"]))
		var solid_at := _quantile(slab_sorted, 1.0 - float(b["solid"]))
		var hot_at := _quantile(glow_sorted, 1.0 - float(b["hot"]))
		for x in width:
			var i := j * width + x
			var kind := Tile.SOFT
			if rock[i] >= hard_at:
				kind = Tile.HARD
			elif rock[i] >= medium_at:
				kind = Tile.MEDIUM
			if float(b["hot"]) > 0.0 and glow[i] >= hot_at:
				kind = Tile.HOT
			if float(b["solid"]) > 0.0 and slab[i] >= solid_at:
				kind = Tile.SOLID
			kinds[j][x] = kind
	# 2. the easy vein
	var vein := vein_cells(k)
	var on_vein := {}
	for c in vein:
		on_vein[c] = true
	# 3. lava pools (deep bands), never next to the vein or a seam
	var mid_band := band(base + rows / 2)
	for p in int(mid_band["lava_pools"]):
		var px := 2 + int(h01(k, p, 61) * float(width - 5))
		var pj := 5 + int(h01(k, p, 62) * float(rows - 11))
		var cells: Array[Vector2i] = [Vector2i(px, pj), Vector2i(px + 1, pj)]
		if h01(k, p, 63) < 0.5:
			cells.append(Vector2i(px, pj + 1))
			cells.append(Vector2i(px + 1, pj + 1))
		for c in cells:
			if int(band(base + c.y)["lava_pools"]) <= 0:
				continue  # lava belongs to the deep band only, even in a chunk that straddles two bands
			var near_vein := false
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if on_vein.has(Vector2i(c.x + dx, c.y + dy)):
						near_vein = true
			if not near_vein:
				kinds[c.y][c.x] = Tile.LAVA
	# 4. a brittle seam with something inside it
	var pocket := Vector2i(-1, -1)
	var with_authored := tutorial and k == 0
	if not with_authored and h01(k, 0, 81) < float(mid_band["pocket_chance"]):
		var cx := 3 + int(h01(k, 1, 82) * float(width - 6))
		var cj := 6 + int(h01(k, 2, 83) * float(rows - 12))
		var half_w := 2 + int(h01(k, 3, 84) * 2.0)
		for dj in [-1, 0, 1]:
			for dx in range(-half_w, half_w + 1):
				if dj != 0 and absi(dx) == half_w:
					continue
				var bx := cx + dx
				if bx >= 0 and bx < width:
					kinds[cj + dj][bx] = Tile.BRITTLE
		pocket = Vector2i(cx, cj)
		var pocket_band := band(base + cj)
		var fossil_index := _fossil_ids.find(str(pocket_band["fossil"]))
		if fossil_index >= 0 and h01(k, 4, 85) < float(pocket_band["fossil_chance"]):
			items[cj][cx] = Tile.ITEM_FOSSIL + fossil_index
		else:
			items[cj][cx] = _pick_gem(pocket_band, 0.999)  # otherwise the band's most valuable gem
	# 5. the vein itself: soft or medium earth, a few gems as breadcrumbs
	for c in vein:
		if kinds[c.y][c.x] == Tile.BRITTLE:
			continue
		kinds[c.y][c.x] = Tile.MEDIUM if h01(c.x, base + c.y, 77) < float(_g["vein_medium"]) else Tile.SOFT
		if h01(c.x, base + c.y, 78) < float(_g["vein_gem_chance"]):
			items[c.y][c.x] = 1
	# 6. gems in the harder rock, off the vein
	for j in rows:
		var b2 := band(base + j)
		for x in width:
			var kind2: int = kinds[j][x]
			if on_vein.has(Vector2i(x, j)) or items[j][x] != Tile.ITEM_NONE:
				continue
			if kind2 == Tile.MEDIUM or kind2 == Tile.HARD:
				var chance := float(b2["gem_chance"]) * (2.0 if kind2 == Tile.HARD else 1.0)
				if h01(x, base + j, 91) < chance:
					items[j][x] = _pick_gem(b2, h01(x, base + j, 92))
	# 7. a bonus fuel can well away from the vein
	if h01(k, 0, 95) < float(_g["bonus_fuel_chance"]):
		var fj := 10 + int(h01(k, 1, 96) * 10.0)
		var vein_x := -1
		for c in vein:
			if c.y == fj:
				vein_x = c.x
		var fx := int(h01(k, 2, 97) * float(width))
		if absi(fx - vein_x) < 5:
			fx = (vein_x + width / 2) % width
		if not Tile.blocks(kinds[fj][fx]) and kinds[fj][fx] != Tile.BRITTLE and kinds[fj][fx] != Tile.HOT:
			items[fj][fx] = Tile.ITEM_FUEL
	# 8. the seam: a full row of soft earth with two fuel cans
	var fuel: Array[Vector2i] = []
	if k >= 1:
		for x in width:
			kinds[0][x] = Tile.SOFT
			items[0][x] = Tile.ITEM_NONE
		var cols := fuel_columns(k)
		for fc in [cols.x, cols.y]:
			items[0][fc] = Tile.ITEM_FUEL
			fuel.append(Vector2i(fc, 0))
		# lava may not sit right under a seam either
		for x in width:
			if kinds[1][x] == Tile.LAVA:
				kinds[1][x] = Tile.MEDIUM
	if base + rows > 0 and k >= 0:
		for x in width:
			if kinds[rows - 1][x] == Tile.LAVA:  # ...or right above the next one
				kinds[rows - 1][x] = Tile.MEDIUM
	# 9. the surface, and the authored first dig
	if k == 0:
		for j in int(_t["surface_rows"]):
			for x in width:
				kinds[j][x] = Tile.AIR
				items[j][x] = Tile.ITEM_NONE
		if with_authored:
			for a in _tut_rows.size():
				var row := str(_tut_rows[a])
				var j2 := _tut_first + a
				if j2 >= rows:
					break
				for x in mini(width, row.length()):
					var tile := Tile.from_char(row[x])
					kinds[j2][x] = tile.x
					items[j2][x] = tile.y
					if tile.x == Tile.BRITTLE and Tile.is_fossil(tile.y):
						pocket = Vector2i(x, j2)
	_open_dead_ends(kinds, items)
	return {"k": k, "kinds": kinds, "items": items, "vein": vein, "fuel": fuel, "pocket": pocket}


static func _quantile(sorted: PackedFloat32Array, q: float) -> float:
	if q >= 1.0:
		return 2.0
	return sorted[clampi(int(float(sorted.size()) * q), 0, sorted.size() - 1)]


## True for tiles the guaranteed way down may not rely on.
static func risky(kind: int) -> bool:
	return kind == Tile.SOLID or kind == Tile.LAVA or kind == Tile.HOT


## Bottom-up pass: any stretch of a row with no safe way down gets a shaft of
## medium earth carved below it. The row below the chunk is the next seam, which is open everywhere.
func _open_dead_ends(kinds: Array[PackedByteArray], items: Array[PackedByteArray]) -> void:
	var can: Array[PackedByteArray] = []
	for j in rows + 1:
		var row := PackedByteArray()
		row.resize(width)
		row.fill(1 if j == rows else 0)
		can.append(row)
	for j in range(rows - 1, -1, -1):
		var x := 0
		while x < width:
			if risky(kinds[j][x]):
				x += 1
				continue
			var x0 := x
			var exits := false
			while x < width and not risky(kinds[j][x]):
				if can[j + 1][x] == 1 and (j == rows - 1 or not risky(kinds[j + 1][x])):
					exits = true
				x += 1
			if not exits:
				var c := (x0 + x - 1) / 2
				var jj := j + 1
				while jj < rows and can[jj][c] == 0:
					kinds[jj][c] = Tile.MEDIUM
					items[jj][c] = Tile.ITEM_NONE
					can[jj][c] = 1
					jj += 1
			for xx in range(x0, x):
				can[j][xx] = 1

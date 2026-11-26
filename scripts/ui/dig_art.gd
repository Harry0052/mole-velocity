class_name DigArt
extends RefCounted
## Drawing routines shared by the shaft view, the HUD and the menus: tiles,
## gems, the fuel can, fossils and the mole's drill. Everything is drawn in
## canvas coordinates. A tile is drawn exactly on its grid square.

const INK := Color("1C1412")
## Soft / medium / hard colours of the three geology bands.
const BANDS := [
	{"soft": "8A5A44", "medium": "74483A", "hard": "9A948C", "air": "2B1F1B"},
	{"soft": "C98A4B", "medium": "A86B3C", "hard": "8C96A0", "air": "33241A"},
	{"soft": "6A5670", "medium": "54445A", "hard": "3A3D52", "air": "211A26"},
]


static func hash01(a: int, b: int, salt: int) -> float:
	var h: int = (a * 374761393 + b * 668265263 + salt * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	return float((h ^ (h >> 16)) & 0xFFFF) / 65536.0


static func band_colors(band: int) -> Dictionary:
	return BANDS[clampi(band, 0, BANDS.size() - 1)]


## One tile on the square `r`. (x, y) is its grid position (for the speckles), clock animates lava and hot rock.
static func tile(ci: CanvasItem, r: Rect2, kind: int, band: int, x: int, y: int, clock: float, reduced: bool) -> void:
	var pal := band_colors(band)
	var s := r.size.x
	match kind:
		Tile.AIR:
			ci.draw_rect(r, Color(str(pal["air"])))
			if hash01(x, y, 3) < 0.18:
				ci.draw_rect(Rect2(r.position + Vector2(s * hash01(x, y, 4) * 0.8, s * hash01(x, y, 5) * 0.8), Vector2(s * 0.08, s * 0.08)), Draw.lighten(Color(str(pal["air"])), 0.08))
		Tile.SOFT, Tile.MEDIUM:
			var base := Color(str(pal["soft" if kind == Tile.SOFT else "medium"]))
			ci.draw_rect(r, base)
			_bevel(ci, r, base, 0.1)
			for k in 3:  # pebbles
				var px := r.position.x + s * (0.12 + 0.7 * hash01(x * 3 + k, y, 7))
				var py := r.position.y + s * (0.12 + 0.7 * hash01(x, y * 3 + k, 8))
				ci.draw_rect(Rect2(px, py, s * 0.1, s * 0.08), Draw.darken(base, 0.16) if k != 1 else Draw.lighten(base, 0.14))
			if kind == Tile.MEDIUM:  # packed strata
				ci.draw_rect(Rect2(r.position.x, r.position.y + s * 0.32, s, s * 0.07), Draw.darken(base, 0.2))
				ci.draw_rect(Rect2(r.position.x, r.position.y + s * 0.68, s, s * 0.07), Draw.darken(base, 0.2))
		Tile.HARD:
			var stone := Color(str(pal["hard"]))
			ci.draw_rect(r, Draw.darken(stone, 0.35))
			var block := r.grow(-s * 0.06)
			Draw.rounded_rect(ci, block, stone, s * 0.14)
			ci.draw_rect(Rect2(block.position.x + s * 0.08, block.position.y + s * 0.06, block.size.x - s * 0.16, s * 0.08), Draw.lighten(stone, 0.25))
			# a crack, so it reads as rock even without colour
			var c0 := block.position + Vector2(s * (0.25 + 0.2 * hash01(x, y, 9)), s * 0.2)
			ci.draw_polyline(PackedVector2Array([c0, c0 + Vector2(s * 0.12, s * 0.2), c0 + Vector2(s * 0.02, s * 0.36), c0 + Vector2(s * 0.16, s * 0.52)]), Draw.darken(stone, 0.45), maxf(1.5, s * 0.05))
		Tile.SOLID:
			ci.draw_rect(r, Color("120C0B"))
			var plate := r.grow(-s * 0.05)
			ci.draw_rect(plate, Color("2A211F"))
			for k in 4:  # hatching: the universal "cannot dig here"
				var o := s * (0.1 + 0.26 * float(k))
				ci.draw_line(Vector2(plate.position.x + o, plate.position.y), Vector2(plate.position.x, plate.position.y + o), Color("120C0B"), maxf(1.5, s * 0.06))
				ci.draw_line(Vector2(plate.end.x, plate.end.y - o), Vector2(plate.end.x - o, plate.end.y), Color("120C0B"), maxf(1.5, s * 0.06))
			for corner in [Vector2(0.16, 0.16), Vector2(0.84, 0.16), Vector2(0.16, 0.84), Vector2(0.84, 0.84)]:
				ci.draw_circle(r.position + corner * s, s * 0.05, Color("57463F"))
		Tile.BRITTLE:
			var ice := Color("CDEBE3")
			ci.draw_rect(r, ice)
			_bevel(ci, r, ice, 0.12)
			var m := r.get_center()
			for k in 3:  # fracture lines radiating from the middle
				var ang := TAU * (hash01(x, y, 11 + k) + float(k) / 3.0)
				ci.draw_line(m, m + Vector2(cos(ang), sin(ang)) * s * 0.42, Color("5FB7A2"), maxf(1.2, s * 0.045))
			ci.draw_rect(Rect2(r.position + Vector2(s * 0.14, s * 0.14), Vector2(s * 0.1, s * 0.1)), Color.WHITE)
		Tile.HOT:
			var dark := Color("4A211B")
			ci.draw_rect(r, dark)
			var glow := 0.75 if reduced else 0.6 + 0.4 * absf(sin(clock * 3.0 + float(x + y)))
			var crack := Color("F28B4B").lerp(Color("FFD27A"), glow * 0.5)
			var a := r.position + Vector2(s * 0.15, s * 0.3)
			ci.draw_polyline(PackedVector2Array([a, a + Vector2(s * 0.2, s * 0.14), a + Vector2(s * 0.34, -s * 0.06), a + Vector2(s * 0.5, s * 0.2), a + Vector2(s * 0.7, s * 0.08)]), crack, maxf(2.0, s * 0.08))
			ci.draw_polyline(PackedVector2Array([r.position + Vector2(s * 0.3, s * 0.62), r.position + Vector2(s * 0.5, s * 0.78), r.position + Vector2(s * 0.72, s * 0.6)]), crack, maxf(2.0, s * 0.08))
		Tile.LAVA:
			ci.draw_rect(r, Color("ED6555"))
			var t := 0.0 if reduced else clock
			for k in 3:
				var bx := r.position.x + s * (0.2 + 0.3 * float(k)) + sin(t * 2.0 + float(k + x)) * s * 0.06
				var by := r.position.y + s * (0.35 + 0.3 * hash01(x + k, y, 13)) + cos(t * 1.6 + float(k)) * s * 0.06
				ci.draw_circle(Vector2(bx, by), s * (0.1 + 0.05 * hash01(x, y + k, 14)), Color("F9B36A"))
			ci.draw_rect(Rect2(r.position.x, r.position.y, s, s * 0.1), Color("FFD27A"))


static func _bevel(ci: CanvasItem, r: Rect2, base: Color, amount: float) -> void:
	var w := maxf(1.0, r.size.x * 0.055)
	ci.draw_rect(Rect2(r.position.x, r.position.y, r.size.x, w), Draw.lighten(base, amount))
	ci.draw_rect(Rect2(r.position.x, r.position.y, w, r.size.y), Draw.lighten(base, amount * 0.6))
	ci.draw_rect(Rect2(r.position.x, r.end.y - w, r.size.x, w), Draw.darken(base, amount * 1.6))
	ci.draw_rect(Rect2(r.end.x - w, r.position.y, w, r.size.y), Draw.darken(base, amount))


## An item drawn in the middle of its tile: gems (each its own shape), the fuel can, fossils.
static func item(ci: CanvasItem, c: Vector2, size: float, item_id: int, clock: float = 0.0) -> void:
	if Tile.is_gem(item_id):
		var gems := GameData.gems()
		if item_id - 1 < gems.size():
			gem(ci, c, size * 0.3, gems[item_id - 1])
	elif item_id == Tile.ITEM_FUEL:
		fuel_can(ci, c, size * 0.34)
	elif Tile.is_fossil(item_id):
		var fossils := GameData.fossils()
		if item_id - Tile.ITEM_FOSSIL < fossils.size():
			fossil(ci, c, size * 0.36, str(fossils[item_id - Tile.ITEM_FOSSIL]["id"]), Color("7A6A58"))
	if not Tile.is_fossil(item_id) and clock > 0.0:
		var tw := 0.5 + 0.5 * sin(clock * 4.0 + c.x * 0.1)
		ci.draw_rect(Rect2(c + Vector2(size * 0.14, -size * 0.3), Vector2(size * 0.07, size * 0.07) * (0.6 + tw)), Draw.alpha(Color.WHITE, 0.5 + 0.5 * tw))


## A gem of radius r. Each kind has its own outline: diamond, drop, hexagon, square.
static func gem(ci: CanvasItem, c: Vector2, r: float, info: Dictionary) -> void:
	var col := Color(str(info.get("color", "FFFFFF")))
	var pts := PackedVector2Array()
	match str(info.get("shape", "diamond")):
		"diamond":
			pts = PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.8, 0), c + Vector2(0, r), c + Vector2(-r * 0.8, 0)])
		"drop":
			pts.append(c + Vector2(0, -r))
			for i in 9:
				var ang := -PI * 0.15 + (PI * 1.3) * float(i) / 8.0
				pts.append(c + Vector2(cos(ang) * r * 0.78, r * 0.25 + sin(ang) * r * 0.75))
		"hex":
			for i in 6:
				var ang2 := TAU * float(i) / 6.0
				pts.append(c + Vector2(cos(ang2), sin(ang2)) * r)
		_:
			pts = PackedVector2Array([c + Vector2(-r * 0.55, -r * 0.85), c + Vector2(r * 0.55, -r * 0.85), c + Vector2(r * 0.85, -r * 0.55), c + Vector2(r * 0.85, r * 0.55),
				c + Vector2(r * 0.55, r * 0.85), c + Vector2(-r * 0.55, r * 0.85), c + Vector2(-r * 0.85, r * 0.55), c + Vector2(-r * 0.85, -r * 0.55)])
	ci.draw_colored_polygon(pts, col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.35, -r * 0.45), c + Vector2(r * 0.05, -r * 0.55), c + Vector2(-r * 0.1, -r * 0.05)]), Draw.lighten(col, 0.5))
	pts.append(pts[0])
	ci.draw_polyline(pts, INK, maxf(1.5, r * 0.18), true)


## A jerrycan of fuel, r = half its height.
static func fuel_can(ci: CanvasItem, c: Vector2, r: float) -> void:
	var body := Rect2(c.x - r * 0.72, c.y - r * 0.7, r * 1.44, r * 1.7)
	Draw.rounded_rect(ci, body.grow(r * 0.14), INK, r * 0.3)
	Draw.rounded_rect(ci, body, Color("DFA552"), r * 0.22)
	ci.draw_rect(Rect2(c.x - r * 0.15, c.y - r * 1.05, r * 0.6, r * 0.35), INK)
	ci.draw_rect(Rect2(c.x - r * 0.05, c.y - r * 0.98, r * 0.4, r * 0.2), Color("F8EEDC"))
	# a drop, the usual sign for fuel
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r * 0.4), c + Vector2(r * 0.34, r * 0.3), c + Vector2(0, r * 0.62), c + Vector2(-r * 0.34, r * 0.3)]), INK)


## A fossil of radius r: the fern is a frond, the trilobite a ribbed oval.
static func fossil(ci: CanvasItem, c: Vector2, r: float, id: String, col: Color) -> void:
	var w := maxf(1.5, r * 0.16)
	if id == "trilobite":
		Draw.ellipse(ci, c, Vector2(r * 0.72, r), col)
		Draw.ellipse(ci, c + Vector2(0, -r * 0.55), Vector2(r * 0.6, r * 0.42), Draw.darken(col, 0.18))
		for k in 4:
			var y := c.y - r * 0.1 + r * 0.24 * float(k)
			ci.draw_line(Vector2(c.x - r * 0.6, y), Vector2(c.x + r * 0.6, y), Draw.darken(col, 0.4), w * 0.8)
		ci.draw_line(c + Vector2(0, -r * 0.2), c + Vector2(0, r * 0.9), Draw.darken(col, 0.4), w * 0.8)
	else:
		ci.draw_line(c + Vector2(-r * 0.7, r * 0.8), c + Vector2(r * 0.6, -r * 0.8), col, w, true)
		for k in 5:
			var p := (c + Vector2(-r * 0.7, r * 0.8)).lerp(c + Vector2(r * 0.6, -r * 0.8), 0.15 + 0.17 * float(k))
			var reach := r * (0.62 - 0.08 * float(k))
			ci.draw_line(p, p + Vector2(-reach * 0.75, -reach * 0.45), col, w, true)
			ci.draw_line(p, p + Vector2(reach * 0.55, reach * 0.6), col, w, true)


## The mole in its drill, centred on c, heading the way `facing` points. size = one tile.
static func drill(ci: CanvasItem, c: Vector2, size: float, facing: Vector2i, clock: float, boosting: bool, heat: float, reduced: bool) -> void:
	var angle := 0.0
	if facing.x < 0:
		angle = PI * 0.5
	elif facing.x > 0:
		angle = -PI * 0.5
	var s := size
	ci.draw_set_transform(c, angle, Vector2.ONE)
	if boosting:  # exhaust behind
		var flick := 1.0 if reduced else 0.8 + 0.4 * absf(sin(clock * 30.0))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.2, -s * 0.34), Vector2(s * 0.2, -s * 0.34), Vector2(0, -s * (0.55 + 0.25 * flick))]), Color("FFD27A"))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.1, -s * 0.34), Vector2(s * 0.1, -s * 0.34), Vector2(0, -s * (0.45 + 0.15 * flick))]), Color.WHITE)
	# the bit: a cone with turning grooves
	var hot := Color("B8B2AA").lerp(Color("ED6555"), clampf(heat, 0.0, 1.0) * 0.85)
	var tip := Vector2(0, s * 0.48)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.3, s * 0.08), Vector2(s * 0.3, s * 0.08), tip]), INK)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(-s * 0.24, s * 0.1), Vector2(s * 0.24, s * 0.1), tip + Vector2(0, -s * 0.05)]), hot)
	var turn := 0.0 if reduced else fposmod(clock * 6.0, 1.0)
	for k in 3:
		var f := fposmod(float(k) / 3.0 + turn, 1.0)
		var half := s * 0.24 * (1.0 - f)
		var y := s * 0.1 + (s * 0.33) * f
		ci.draw_line(Vector2(-half, y), Vector2(half, y + s * 0.05), Draw.darken(hot, 0.4), maxf(1.2, s * 0.045))
	# the cab and the mole in it
	ci.draw_circle(Vector2(0, -s * 0.06), s * 0.33, INK)
	ci.draw_circle(Vector2(0, -s * 0.06), s * 0.28, Color("DFA552"))
	ci.draw_circle(Vector2(0, -s * 0.04), s * 0.19, Color("6B4A3A"))
	ci.draw_set_transform(c, 0.0, Vector2.ONE)
	# face stays upright whichever way the drill points
	var face := Vector2(0, -s * 0.04).rotated(angle)
	ci.draw_circle(face + Vector2(-s * 0.07, -s * 0.03), s * 0.045, Color("F8EEDC"))
	ci.draw_circle(face + Vector2(s * 0.07, -s * 0.03), s * 0.045, Color("F8EEDC"))
	ci.draw_circle(face + Vector2(-s * 0.07, -s * 0.03), s * 0.02, INK)
	ci.draw_circle(face + Vector2(s * 0.07, -s * 0.03), s * 0.02, INK)
	ci.draw_circle(face + Vector2(0, s * 0.05), s * 0.04, Color("F2A0A0"))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Small symbols for the HUD: a flame (heat), a bolt (boost), a bone (fossils).
static func symbol(ci: CanvasItem, c: Vector2, r: float, kind: String, col: Color) -> void:
	match kind:
		"flame":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r * 0.7, r * 0.1), c + Vector2(r * 0.45, r * 0.8), c + Vector2(-r * 0.45, r * 0.8), c + Vector2(-r * 0.7, r * 0.1), c + Vector2(-r * 0.25, -r * 0.2)]), col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(0, r * 0.05), c + Vector2(r * 0.3, r * 0.55), c + Vector2(-r * 0.3, r * 0.55)]), Draw.alpha(INK, 0.45))
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.25, -r), c + Vector2(-r * 0.6, r * 0.15), c + Vector2(-r * 0.05, r * 0.15), c + Vector2(-r * 0.3, r), c + Vector2(r * 0.6, -r * 0.2), c + Vector2(r * 0.05, -r * 0.2)]), col)
		"bone":
			ci.draw_line(c + Vector2(-r * 0.55, r * 0.55), c + Vector2(r * 0.55, -r * 0.55), col, r * 0.42, true)
			for p in [Vector2(-0.75, 0.4), Vector2(-0.4, 0.75), Vector2(0.75, -0.4), Vector2(0.4, -0.75)]:
				ci.draw_circle(c + p * r, r * 0.3, col)
		"ore":
			gem(ci, c, r, {"color": "3FD0A4", "shape": "hex"})

class_name ShaftView
extends Node2D
## Renderer + camera for a DrillSim: the tiles of the shaft, what is inside
## them, the drill, and the steering target. Tiles are drawn on the same grid
## squares the rules use.
##
## The camera keeps the drill a third of the way down the screen and follows
## it sideways; on a phone about eleven of the shaft's twenty columns are in
## view, so tiles and gems stay big enough to read.

## The mole's machine is drawn a little larger than its tile so it reads at a glance.
const DRILL_SCALE := 1.3

var sim: DrillSim
var view_size: Vector2 = Vector2(390, 844)
var tile_px: float = 36.0
var unit: float = 1.0
var clock: float = 0.0
var fx: Burst
## Interpolated drill position in tile units (top-left of its tile).
var draw_at: Vector2 = Vector2.ZERO
## Where the drill sits on screen, as a fraction of the height.
var anchor: float = 0.34
var cam: Vector2 = Vector2.ZERO   ## world px shown at the top-left of the screen

var _world: Node2D
var _shake_left: float = 0.0
var _shake_time: float = 0.3
var _shake_strength: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _dead_clock: float = 0.0


func _init() -> void:
	_world = Node2D.new()
	_world.name = "World"
	_world.draw.connect(_draw_world)
	add_child(_world)
	fx = Burst.new()
	fx.name = "Fx"
	_world.add_child(fx)


func setup(p_sim: DrillSim) -> void:
	sim = p_sim
	tile_px = float(sim.t["tile_px"])
	draw_at = sim.pos()
	_dead_clock = 0.0
	fx.clear()
	set_view_size(view_size)
	cam = _target_cam()
	_apply_camera()
	_world.queue_redraw()


func set_view_size(sz: Vector2) -> void:
	view_size = sz
	var width := 20.0
	var min_cols := 10.8
	if sim != null:
		width = float(sim.grid.width)
		min_cols = float(sim.t["min_view_columns"])
	# big tiles on phones, but always at least 22 rows in view - or the whole shaft if that is bigger
	unit = maxf(sz.x / (width * tile_px), minf(sz.x / (min_cols * tile_px), sz.y / (22.0 * tile_px)))
	_apply_camera()


## Screen position of a point given in tile units.
func world_to_screen(p: Vector2) -> Vector2:
	return (p * tile_px - cam) * unit + _offset


## Tile-unit x under a screen x (what the finger is pointing at).
func screen_to_tile_x(x: float) -> float:
	return (x / unit + cam.x) / tile_px


## A tile-unit point in the coordinates particles are emitted in.
func fx_at(p: Vector2) -> Vector2:
	return p * tile_px


func shake(strength: float, secs: float = 0.3) -> void:
	_shake_strength = strength
	_shake_time = secs
	_shake_left = secs


func _target_cam() -> Vector2:
	var centre := (draw_at + Vector2(0.5, 0.5)) * tile_px
	var shaft_w := float(sim.grid.width) * tile_px
	var seen_w := view_size.x / unit
	var x := centre.x - seen_w * 0.5
	if seen_w >= shaft_w:
		x = (shaft_w - seen_w) * 0.5
	else:
		x = clampf(x, 0.0, shaft_w - seen_w)
	return Vector2(x, centre.y - view_size.y * anchor / unit)


func update_view(delta: float, alpha: float, prev: Vector2) -> void:
	if sim == null:
		return
	clock += delta
	draw_at = prev.lerp(sim.pos(), alpha)
	if sim.dead:
		_dead_clock += delta
	var want := _target_cam()
	cam.y = want.y
	cam.x = lerpf(cam.x, want.x, 1.0 - exp(-delta * 7.0))
	_shake_left = maxf(0.0, _shake_left - delta)
	_offset = Fx.shake_offset(_shake_left, _shake_time, _shake_strength)
	_apply_camera()
	_world.queue_redraw()


func _apply_camera() -> void:
	_world.scale = Vector2(unit, unit)
	_world.position = -cam * unit + _offset


func _draw_world() -> void:
	if sim == null:
		return
	var d := _world
	var reduced := App.reduced_motion()
	var grid := sim.grid
	var s := tile_px
	var x0 := maxi(0, int(floor(cam.x / s)))
	var x1 := mini(grid.width - 1, int(floor((cam.x + view_size.x / unit) / s)))
	var y0 := int(floor(cam.y / s))
	var y1 := int(floor((cam.y + view_size.y / unit) / s)) + 1
	# beyond the shaft walls: bedrock
	var seen_w := view_size.x / unit
	d.draw_rect(Rect2(cam.x - 20.0, cam.y - 20.0, seen_w + 40.0, view_size.y / unit + 40.0), Color("120C0B"))
	var surface := sim.surface
	for y in range(y0, y1 + 1):
		var band := grid.band_index(maxi(y, 0))
		if y < surface:
			# open sky above the ground
			d.draw_rect(Rect2(float(x0) * s, float(y) * s, float(x1 - x0 + 1) * s, s), Pal.SKY if y < surface - 1 else Color("A9DDEC"))
			continue
		for x in range(x0, x1 + 1):
			var r := Rect2(float(x) * s, float(y) * s, s, s)
			var kind := grid.kind(x, y)
			DigArt.tile(d, r, kind, band, x, y, clock, reduced)
			var item := grid.item(x, y)
			if item != Tile.ITEM_NONE:
				DigArt.item(d, r.get_center(), s, item, 0.0 if reduced else clock)
		# a seam: a dotted line and its depth on the wall, so refills can be seen coming
		if y > 0 and y % grid.rows_per_chunk == 0:
			Draw.dashed_line(d, Vector2(float(x0) * s, float(y) * s + 1.5), Vector2(float(x1 + 1) * s, float(y) * s + 1.5), Draw.alpha(Pal.OCHER, 0.7), 2.0, 7.0, 6.0)
	# grass on the surface
	if y0 <= surface:
		d.draw_rect(Rect2(float(x0) * s, float(surface) * s - 5.0, float(x1 - x0 + 1) * s, 7.0), Color("6FBF73"))
	# where the drill is being steered: a marker over the target column
	if sim.steering and not sim.dead and sim.target_col != sim.cell.x:
		var tx := (float(sim.target_col) + 0.5) * s
		var ty := (draw_at.y + 0.5) * s
		d.draw_rect(Rect2(float(sim.target_col) * s, ty - s * 0.5, s, s), Draw.alpha(Pal.CREAM, 0.14))
		d.draw_colored_polygon(PackedVector2Array([Vector2(tx - 8.0, ty - 6.0), Vector2(tx + 8.0, ty - 6.0), Vector2(tx, ty + 7.0)]), Draw.alpha(Pal.CREAM, 0.85))
	var centre := (draw_at + Vector2(0.5, 0.5)) * s
	if sim.dead:
		# out of fuel: the drill just stops, dimmed; overheated: it glows and smokes
		DigArt.drill(d, centre, s * DRILL_SCALE, sim.facing, 0.0, false, 1.0 if sim.death_reason == "heat" else 0.0, true)
		d.draw_circle(centre, s * 0.6, Draw.alpha(DigArt.INK, minf(0.45, _dead_clock)))
		return
	DigArt.drill(d, centre, s * DRILL_SCALE, sim.facing, clock, sim.boosting(), sim.heat_ratio(), reduced)

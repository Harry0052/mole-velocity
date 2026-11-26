class_name GameHud
extends Control
## In-dig HUD: depth, ore and pause on top; the HEAT and FUEL gauges under them
## (each with a symbol and a word, not just a colour); and the BOOST button at
## the bottom (it only shows where to press - the game screen reads the touches).

signal pause_pressed

const BOOST_SIZE := 92.0

var _depth: Label
var _ore: Control
var _heat: Control
var _fuel: Control
var _pause: KitButton
var _float_host: Control
var _controls: Control

var ore: int = 0
var fossils: int = 0
var heat_k: float = 0.0
var fuel_k: float = 1.0
var heat_warn: float = 0.75
var boost_k: float = 0.0       ## how much of the boost is left, 0..1
var cooldown_k: float = 0.0
var can_boost: bool = true
var boost_down: bool = false
var boost_cost: int = 10
var left_handed: bool = false
var _clock: float = 0.0
var _deny: float = 0.0
var _last_depth: int = -1
var _recent: Array[Dictionary] = []
var _banner_at: float = -100.0
var _banner_slot: int = 0


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_controls = Control.new()
	_controls.name = "TouchControls"
	_controls.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_controls.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_controls.draw.connect(_draw_controls)
	add_child(_controls)
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)

	var safe := UI.safe_area(12.0, 560.0)
	add_child(safe)
	var col := UI.vbox(6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	var top := UI.hbox(8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	var pill := UI.card(0.0, Draw.alpha(Pal.DEEP, 0.82), false)
	pill.name = "DepthPill"
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var psb := pill.get_theme_stylebox("panel") as StyleBoxFlat
	psb.set_corner_radius_all(24)
	psb.content_margin_left = 16
	psb.content_margin_right = 16
	psb.content_margin_top = 0
	psb.content_margin_bottom = 0
	_depth = UI.title("0 m", 30, Pal.CREAM)
	_depth.name = "DepthLabel"
	_depth.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	pill.add_child(_depth)
	top.add_child(pill)
	_ore = _chip("OreBadge", 64.0 + 26.0 * UI.text_scale, _draw_ore)
	_ore.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_ore)
	top.add_child(UI.spacer(true))
	_pause = UI.icon_button("pause", 52.0, "secondary")
	_pause.name = "PauseButton"
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	top.add_child(_pause)

	var row := UI.hbox(8)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_heat = _chip("HeatGauge", 100.0, _draw_heat)
	_heat.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_heat)
	_fuel = _chip("FuelGauge", 100.0, _draw_fuel)
	_fuel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_fuel)


func _chip(node_name: String, width: float, painter: Callable) -> Control:
	var c := Control.new()
	c.name = node_name
	c.custom_minimum_size = Vector2(width, 32)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(painter)
	return c


func _process(delta: float) -> void:
	_clock += delta
	_deny = maxf(0.0, _deny - delta * 4.0)
	if heat_k >= heat_warn or fuel_k < 0.25:
		_heat.queue_redraw()
		_fuel.queue_redraw()
	if boost_k > 0.0 or cooldown_k > 0.0 or _deny > 0.0:
		_controls.queue_redraw()


func refresh(sim: DrillSim) -> void:
	if sim.depth != _last_depth:
		_last_depth = sim.depth
		_depth.text = "%d m" % sim.depth
	if ore != sim.ore or fossils != sim.fossils.size():
		ore = sim.ore
		fossils = sim.fossils.size()
		Fx.punch(_ore, 0.18, 0.2)
		_ore.queue_redraw()
	heat_warn = float(sim.t["heat"]["warn"])
	boost_cost = int(float(sim.t["drill"]["boost_cost"]))
	if not is_equal_approx(heat_k, sim.heat_ratio()):
		heat_k = sim.heat_ratio()
		_heat.queue_redraw()
	if not is_equal_approx(fuel_k, sim.fuel_ratio()):
		fuel_k = sim.fuel_ratio()
		_fuel.queue_redraw()
	var bk := clampf(sim.boost_left / float(sim.t["drill"]["boost_seconds"]), 0.0, 1.0)
	var ck := clampf(sim.boost_cooldown / float(sim.t["drill"]["boost_cooldown"]), 0.0, 1.0)
	var able := sim.practice or sim.fuel >= float(sim.t["drill"]["boost_cost"])
	if not is_equal_approx(bk, boost_k) or not is_equal_approx(ck, cooldown_k) or able != can_boost:
		boost_k = bk
		cooldown_k = ck
		can_boost = able
		_controls.queue_redraw()


func set_boost_down(on: bool) -> void:
	if on != boost_down:
		boost_down = on
		_controls.queue_redraw()


## A press that could not boost: the button shakes its head.
func deny() -> void:
	_deny = 1.0
	_controls.queue_redraw()


func set_layout(p_left_handed: bool) -> void:
	left_handed = p_left_handed
	if _controls != null:
		_controls.queue_redraw()


## Where the BOOST button is drawn (the game screen reads presses inside it).
func boost_button() -> Rect2:
	var m := App.safe_margins()
	var y := size.y - BOOST_SIZE - 14.0 - float(m.get("bottom", 0.0))
	if left_handed:
		return Rect2(16.0 + float(m.get("left", 0.0)), y, BOOST_SIZE, BOOST_SIZE)
	return Rect2(size.x - 16.0 - BOOST_SIZE - float(m.get("right", 0.0)), y, BOOST_SIZE, BOOST_SIZE)


## Screen y below which the HUD's top rows end.
func top_reserved() -> float:
	return float(App.safe_margins().get("top", 0.0)) + 12.0 + 52.0 + 6.0 + 32.0 + 8.0


func pop(screen_pos: Vector2, text: String, color: Color, size_px: float = 20.0) -> void:
	var sz := App.viewport_size()
	var now := Time.get_ticks_msec()
	var p := Vector2(clampf(screen_pos.x, 96.0, sz.x - 96.0), clampf(screen_pos.y, top_reserved() + 30.0, sz.y - 150.0))
	_recent = _recent.filter(func(r: Dictionary) -> bool: return now - int(r["msec"]) < 700)
	var moved := true
	while moved:
		moved = false
		for r in _recent:
			var other: Vector2 = r["pos"]
			if absf(other.x - p.x) < 200.0 and absf(other.y - p.y) < 30.0:
				p.y = other.y - 30.0
				moved = true
	p.y = maxf(p.y, top_reserved() + 30.0)
	_recent.append({"pos": p, "msec": now})
	Fx.float_text(_float_host, p, text, color, size_px)


## A headline under the gauges. Headlines that come close together stack instead of overprinting.
func banner(text: String, color: Color) -> void:
	var sz := App.viewport_size()
	# banners that arrive together stack instead of covering each other (game time, so a slow frame cannot fold them)
	_banner_slot = (_banner_slot + 1) % 3 if _clock - _banner_at < 1.3 else 0
	_banner_at = _clock
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, top_reserved() + 46.0 + float(_banner_slot) * 40.0), text, color, 28.0, 26.0)


func _draw_ore() -> void:
	Draw.rounded_rect(_ore, Rect2(Vector2.ZERO, Vector2(_ore.size.x, 32)), Draw.alpha(Pal.DEEP, 0.82), 16.0)
	DigArt.symbol(_ore, Vector2(18, 16), 10.0, "ore", Pal.EMERALD)
	if UI.font_bold != null:
		_ore.draw_string(UI.font_bold, Vector2(34, 23), str(ore), HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(18), Pal.CREAM)
	if fossils > 0:
		DigArt.symbol(_ore, Vector2(_ore.size.x - 16.0, 16), 8.0, "bone", Pal.CREAM)


## HEAT fills towards its limit; the last quarter is marked and the gauge flashes when it gets there.
func _draw_heat() -> void:
	var danger := heat_k >= heat_warn
	var pulse := 1.0
	if danger and not App.reduced_motion():
		pulse = 0.65 + 0.35 * absf(sin(_clock * 9.0))
	_gauge(_heat, "flame", "HOT!" if danger else "HEAT", heat_k, Pal.LAVA if danger else Pal.OCHER, danger, pulse, heat_warn)


## FUEL empties; the gauge flashes when a refill is urgent.
func _draw_fuel() -> void:
	var low := fuel_k < 0.25
	var pulse := 1.0
	if low and not App.reduced_motion():
		pulse = 0.65 + 0.35 * absf(sin(_clock * 9.0))
	_gauge(_fuel, "can", "LOW!" if low else "FUEL", fuel_k, Pal.LAVA if low else Pal.EMERALD, low, pulse, -1.0)


func _gauge(c: Control, icon: String, word: String, k: float, color: Color, alarm: bool, pulse: float, mark: float) -> void:
	var w := c.size.x
	Draw.rounded_rect(c, Rect2(0, 0, w, 32), Draw.alpha(Pal.LAVA if alarm else Pal.DEEP, 0.9 * pulse if alarm else 0.82), 16.0)
	if icon == "can":
		DigArt.fuel_can(c, Vector2(17, 17), 8.5)
	else:
		DigArt.symbol(c, Vector2(17, 16), 10.0, icon, Pal.CREAM if alarm else Pal.LAVA)
	var text_w := 44.0 * UI.text_scale
	if UI.font_bold != null:
		c.draw_string(UI.font_bold, Vector2(31, 22), word, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(13), Pal.CREAM)
	var bar := Rect2(31.0 + text_w, 9.0, maxf(20.0, w - 31.0 - text_w - 12.0), 14.0)
	Draw.rounded_rect(c, bar, Draw.alpha(Pal.CREAM, 0.18), 7.0)
	if k > 0.01:
		Draw.rounded_rect(c, Rect2(bar.position, Vector2(maxf(bar.size.y, bar.size.x * clampf(k, 0.0, 1.0)), bar.size.y)), Pal.CREAM if alarm else color, 7.0)
	if mark > 0.0:
		var mx := bar.position.x + bar.size.x * mark
		c.draw_line(Vector2(mx, bar.position.y - 2.0), Vector2(mx, bar.end.y + 2.0), Pal.CREAM, 2.0)


func _draw_controls() -> void:
	var c := _controls
	var r := boost_button()
	var centre := r.get_center()
	if _deny > 0.0 and not App.reduced_motion():
		centre.x += sin(_deny * 22.0) * 5.0 * _deny
	var radius := BOOST_SIZE * 0.5
	var active := boost_k > 0.0
	var ready := can_boost and not active and cooldown_k <= 0.0
	c.draw_circle(centre, radius, Draw.alpha(Pal.DEEP, 0.78))
	c.draw_circle(centre, radius - 5.0, Pal.CREAM if boost_down or active else (Pal.OCHER if ready else Pal.SURFACE_ALT))
	if active:  # the burst running out
		c.draw_arc(centre, radius - 2.5, -PI * 0.5, -PI * 0.5 + TAU * boost_k, 40, Pal.LAVA, 5.0, true)
	elif cooldown_k > 0.0:
		c.draw_arc(centre, radius - 2.5, -PI * 0.5, -PI * 0.5 + TAU * cooldown_k, 40, Pal.CREAM, 5.0, true)
	var ink := Pal.DEEP if ready or active or boost_down else Pal.TEXT_DIM
	DigArt.symbol(c, centre + Vector2(0, -12.0), 15.0, "bolt", ink)
	if UI.font_bold != null:
		c.draw_string(UI.font_bold, Vector2(centre.x - radius, centre.y + 20.0), "BOOST", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, UI.fs(14), ink)
		c.draw_string(UI.font_bold, Vector2(centre.x - radius, centre.y + 34.0), "-%d fuel" % boost_cost if can_boost else "no fuel", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, UI.fs(10), ink)

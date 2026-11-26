class_name ShaftBackdrop
extends Control
## A live, non-interactive dig behind the menus: the reference driller working
## its way down a shaft. Dimmed so menu text stays readable; frozen when reduce
## motion is on.

var _dim: float = 0.5
var _seed: int = 5
var _sim: DrillSim
var _bot: DrillAutopilot
var _view: ShaftView
var _veil: Control
var _clock: SimClock = SimClock.new()
var _prev: Vector2 = Vector2.ZERO


func _init(dim: float = 0.5) -> void:
	_dim = dim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_view = ShaftView.new()
	_view.anchor = 0.42
	add_child(_view)
	_veil = Control.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.draw.connect(_draw_veil)
	add_child(_veil)
	resized.connect(_on_resized)
	_restart()
	_on_resized()


func _restart() -> void:
	GameData.ensure_loaded()
	_sim = DrillSim.new(GameData.tuning, GameData.catalog, GameData.make_grid(_seed))
	_sim.practice = true
	_bot = DrillAutopilot.new(_sim)
	# start a little way down, so there is something to see at once
	for i in 500:
		_bot.act()
		_sim.step()
	_sim.events.clear()
	_prev = _sim.pos()
	_clock.reset()
	if _view != null:
		_view.setup(_sim)
		_view.update_view(0.0, 1.0, _prev)


func _on_resized() -> void:
	if _view == null:
		return
	_view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	_view.update_view(0.0, 1.0, _prev)
	_veil.queue_redraw()


func _process(delta: float) -> void:
	if _sim == null or App.reduced_motion():
		return
	for i in _clock.advance(delta):
		_bot.act()
		_prev = _sim.pos()
		_sim.step()
		_sim.events.clear()
		if _sim.dead or _sim.depth > 900:
			_seed = 1 + (_seed % 40)
			_restart()
			return
	_view.update_view(delta, _clock.alpha(), _prev)


func _draw_veil() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Draw.v_gradient(_veil, r, [Draw.alpha(Pal.DEEP, minf(1.0, _dim + 0.4)), Draw.alpha(Pal.DEEP, minf(1.0, _dim + 0.3)),
		Draw.alpha(Pal.DEEP, _dim * 0.6), Draw.alpha(Pal.DEEP, _dim * 0.85), Draw.alpha(Pal.DEEP, minf(1.0, _dim + 0.4))])

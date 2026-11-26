class_name GalaxyBackdrop
extends Control
## A live, non-interactive galaxy behind the menus: the reference player
## hopping from planet to planet. Dimmed so menu text stays readable.

var _map_id: String = "map_spiral"
var _suit: Dictionary
var _trail: Dictionary
var _dim: float = 0.5
var _seed: int = 5
var _sim: OrbitSim
var _bot: HopAutopilot
var _view: GalaxyView
var _veil: Control
var _clock: SimClock = SimClock.new()
var _prev: Vector2 = Vector2.ZERO


func _init(map_id: String = "map_spiral", suit: Dictionary = {}, trail: Dictionary = {}, dim: float = 0.5) -> void:
	_map_id = map_id
	_suit = suit
	_trail = trail
	_dim = dim
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	_view = GalaxyView.new()
	_view.focus_y = 0.5
	add_child(_view)
	_veil = Control.new()
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.draw.connect(_draw_veil)
	add_child(_veil)
	resized.connect(_on_resized)
	_restart()
	_on_resized()


func set_look(map_id: String, suit: Dictionary, trail: Dictionary) -> void:
	_map_id = map_id
	_suit = suit
	_trail = trail
	_restart()


func _restart() -> void:
	GameData.ensure_loaded()
	_sim = OrbitSim.new(GameData.tuning, GameData.make_galaxy(_seed, _map_id, false), 0)
	_bot = HopAutopilot.new(_sim)
	_prev = _sim.pos
	_clock.reset()
	if _view != null:
		_view.setup(_sim, GameData.sector(_map_id), _suit, _trail)
		_view.update_view(0.0, 1.0, _prev)


func _on_resized() -> void:
	if _view == null:
		return
	_view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	_view.snap_camera()
	_view.update_view(0.0, 1.0, _prev)
	_veil.queue_redraw()


func _process(delta: float) -> void:
	if _sim == null or App.reduced_motion():
		return
	for i in _clock.advance(delta):
		# an unhurried pilot: lets the hopper circle for a while before each hop
		if _sim.laps > 0.8:
			_bot.act()
		_prev = _sim.pos
		_sim.step()
		_sim.events.clear()
		if _sim.dead or _sim.hops > 300:
			_seed = 1 + (_seed % 40)
			_restart()
			return
	_view.update_view(delta, _clock.alpha(), _prev)


func _draw_veil() -> void:
	var r := Rect2(Vector2.ZERO, size)
	Draw.v_gradient(_veil, r, [Draw.alpha(Pal.INK, minf(1.0, _dim + 0.45)), Draw.alpha(Pal.INK, minf(1.0, _dim + 0.4)),
		Draw.alpha(Pal.INK, _dim * 0.4), Draw.alpha(Pal.INK, _dim * 0.7), Draw.alpha(Pal.INK, minf(1.0, _dim + 0.4))])

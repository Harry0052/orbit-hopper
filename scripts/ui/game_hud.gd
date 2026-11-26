class_name GameHud
extends Control
## In-run HUD: score and pause on top; hops, fuel cells and the streak chip
## (with its "swift" ring) underneath.

signal pause_pressed

var _score: Label
var _hops: Label
var _fuel: Control
var _streak: Control
var _pause: KitButton
var _float_host: Control

var fuel: int = 0
var max_fuel: int = 3
var streak: int = 0
var mult: int = 1
var swift: float = 1.0
var orbiting: bool = true
var _last_score: int = -1
var _last_hops: int = -1
var _recent: Array[Dictionary] = []


func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	_float_host = Control.new()
	_float_host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_float_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_float_host)

	var safe := UI.safe_area(12.0, 560.0)
	add_child(safe)
	var col := UI.vbox(4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	safe.add_child(col)
	var top := UI.hbox(8)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(top)
	_score = UI.title("0", 38, Pal.TEXT)
	_score.name = "ScoreLabel"
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_outline(_score)
	top.add_child(_score)
	top.add_child(UI.spacer(true))
	_pause = UI.icon_button("pause", 52.0, "secondary")
	_pause.name = "PauseButton"
	_pause.pressed.connect(func() -> void: pause_pressed.emit())
	top.add_child(_pause)

	var row := UI.hbox(10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(row)
	_hops = UI.label("0 hops", 17, Pal.TEXT, true, HORIZONTAL_ALIGNMENT_LEFT)
	_hops.name = "HopsLabel"
	_hops.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_outline(_hops)
	row.add_child(_hops)
	_fuel = Control.new()
	_fuel.name = "FuelGauge"
	_fuel.custom_minimum_size = Vector2(86, 30)
	_fuel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fuel.draw.connect(_draw_fuel)
	row.add_child(_fuel)
	row.add_child(UI.spacer(true))
	_streak = Control.new()
	_streak.name = "StreakBadge"
	_streak.custom_minimum_size = Vector2(102.0 * UI.text_scale + 18.0, 30)  # room for the text at either text size, plus the ring
	_streak.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_streak.draw.connect(_draw_streak)
	row.add_child(_streak)


func _outline(l: Label) -> void:
	l.add_theme_color_override("font_outline_color", Draw.alpha(Pal.INK, 0.9))
	l.add_theme_constant_override("outline_size", 7)


func refresh(sim: OrbitSim) -> void:
	if sim.score != _last_score:
		if _last_score >= 0 and sim.score > _last_score:
			Fx.punch(_score, 0.1, 0.18)
		_last_score = sim.score
		_score.text = str(sim.score)
	if sim.hops != _last_hops:
		_last_hops = sim.hops
		_hops.text = "%d hop%s" % [sim.hops, "" if sim.hops == 1 else "s"]
	if fuel != sim.fuel:
		if sim.fuel > fuel:
			Fx.punch(_fuel, 0.2, 0.25)
		fuel = sim.fuel
		max_fuel = int(sim.t["max_fuel"])
		_fuel.queue_redraw()
	var now_orbiting := sim.mode == OrbitSim.Mode.ORBIT
	var now_swift := sim.swift_left() if now_orbiting else 1.0
	if streak != sim.streak or not is_equal_approx(swift, now_swift) or orbiting != now_orbiting:
		if sim.streak > streak:
			Fx.punch(_streak, 0.14, 0.2)
		streak = sim.streak
		mult = sim.multiplier()
		swift = now_swift
		orbiting = now_orbiting
		_streak.queue_redraw()


func pop(screen_pos: Vector2, text: String, color: Color, size: float = 22.0) -> void:
	var sz := App.viewport_size()
	var now := Time.get_ticks_msec()
	var p := Vector2(clampf(screen_pos.x, 96.0, sz.x - 96.0), clampf(screen_pos.y, 170.0, sz.y - 60.0))
	_recent = _recent.filter(func(r: Dictionary) -> bool: return now - int(r["msec"]) < 700)
	var moved := true
	while moved:
		moved = false
		for r in _recent:
			var other: Vector2 = r["pos"]
			if absf(other.x - p.x) < 200.0 and absf(other.y - p.y) < 32.0:
				p.y = other.y - 32.0
				moved = true
	p.y = maxf(p.y, 170.0)
	_recent.append({"pos": p, "msec": now})
	Fx.float_text(_float_host, p, text, color, size)


func banner(text: String, color: Color) -> void:
	var sz := App.viewport_size()
	Fx.float_text(_float_host, Vector2(sz.x * 0.5, sz.y * 0.3), text, color, 30.0, 30.0)


func _draw_fuel() -> void:
	var h := _fuel.size.y
	Draw.rounded_rect(_fuel, Rect2(0, 0, 14.0 + 24.0 * float(max_fuel), h), Draw.alpha(Pal.INK, 0.75), 15.0)
	for k in max_fuel:
		SpaceArt.fuel_icon(_fuel, Vector2(19.0 + 24.0 * float(k), h * 0.5 + 1.0), 9.0, k < fuel)


func _draw_streak() -> void:
	var w := _streak.size.x
	Draw.rounded_rect(_streak, Rect2(0, 0, w, _streak.size.y), Draw.alpha(Pal.INK, 0.75), 15.0)
	var font: Font = UI.font_bold
	if font != null:
		_streak.draw_string(font, Vector2(12, 21), "STREAK x%d" % mult, HORIZONTAL_ALIGNMENT_LEFT, -1, UI.fs(14), Pal.GOLD if streak > 0 else Pal.TEXT_DIM)
	# ring that empties over the first lap: launch before it is gone to keep the streak going
	var c := Vector2(w - 16.0, 15.0)
	_streak.draw_arc(c, 8.5, 0.0, TAU, 20, Draw.alpha(Pal.TEXT, 0.22), 3.0, true)
	if orbiting and swift > 0.0:
		_streak.draw_arc(c, 8.5, -PI * 0.5, -PI * 0.5 + TAU * swift, 20, Pal.BLUE if swift > 0.3 else Pal.DANGER, 3.0, true)

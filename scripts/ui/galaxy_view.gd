class_name GalaxyView
extends Node2D
## Renderer + camera for an OrbitSim: starfield, gravity fields, orbits,
## planets, asteroids, the hopper and the trajectory preview. The preview is
## drawn from OrbitSim.preview() / launch_arcs() - the same flight routine the
## rules use - so what is shown is exactly what will happen.

const WORLD_W := 390.0
const VISIBLE_H := 760.0
const HOPPER_SCALE := 1.45

var sim: OrbitSim
var sector: Dictionary = {}
var suit: Dictionary = {}
var trail_style: Dictionary = {}
var view_size: Vector2 = Vector2(390, 844)
var unit: float = 1.0
var cam: Vector2 = Vector2.ZERO
var clock: float = 0.0
var fx: Burst
var draw_pos: Vector2 = Vector2.ZERO
## Practice: show the trajectory without the player having to hold.
var always_preview: bool = false
## Where the camera's focus sits on screen, as a fraction of the height.
var focus_y: float = 0.5

var _stars: Node2D
var _world: Node2D
var _trail: PackedVector2Array = PackedVector2Array()
var _ripples: Array[Dictionary] = []
var _facing: float = -PI * 0.5
var _shake_left: float = 0.0
var _shake_time: float = 0.3
var _shake_strength: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _dead_clock: float = 0.0
var _bump: Dictionary = {}


func _init() -> void:
	_stars = Node2D.new()
	_stars.name = "Stars"
	_stars.draw.connect(_draw_stars)
	add_child(_stars)
	_world = Node2D.new()
	_world.name = "World"
	_world.draw.connect(_draw_world)
	add_child(_world)
	fx = Burst.new()
	fx.name = "Fx"
	_world.add_child(fx)


func setup(p_sim: OrbitSim, p_sector: Dictionary, p_suit: Dictionary, p_trail: Dictionary) -> void:
	sim = p_sim
	sector = p_sector
	suit = p_suit
	trail_style = p_trail
	draw_pos = sim.pos
	_trail.clear()
	_ripples.clear()
	_bump.clear()
	_dead_clock = 0.0
	fx.clear()
	cam = _focus()
	_apply_camera()
	_stars.queue_redraw()
	_world.queue_redraw()


func set_view_size(sz: Vector2) -> void:
	view_size = sz
	unit = minf(sz.x / WORLD_W, sz.y / VISIBLE_H)
	_apply_camera()
	_stars.queue_redraw()


func world_to_screen(p: Vector2) -> Vector2:
	return _world.position + p * unit


func shake(strength: float, secs: float = 0.3) -> void:
	_shake_strength = strength
	_shake_time = secs
	_shake_left = secs


## The elastic "snap" ring that pops out of a planet on capture.
func ripple(at: Vector2, from_r: float, color: Color) -> void:
	_ripples.append({"pos": at, "r": from_r, "age": 0.0, "color": color})


func bump(planet_index: int) -> void:
	_bump[planet_index] = 0.3


func snap_camera() -> void:
	cam = _focus()
	_apply_camera()


func update_view(delta: float, alpha: float, prev_pos: Vector2) -> void:
	if sim == null:
		return
	clock += delta
	if sim.dead:
		_dead_clock += delta
	draw_pos = prev_pos.lerp(sim.pos, alpha) if sim.mode != OrbitSim.Mode.ORBIT or prev_pos.distance_to(sim.pos) < 40.0 else sim.pos
	cam = cam.lerp(_focus(), 1.0 - exp(-delta * 3.4))
	if _trail.is_empty() or _trail[_trail.size() - 1].distance_to(draw_pos) > 3.0:
		_trail.append(draw_pos)
		var keep := 16 if sim.mode == OrbitSim.Mode.ORBIT else 30
		while _trail.size() > keep:
			_trail.remove_at(0)
	var want := _facing_target()
	_facing = lerp_angle(_facing, want, 1.0 - exp(-delta * 18.0))
	for r in _ripples:
		r["age"] = float(r["age"]) + delta
	while not _ripples.is_empty() and float(_ripples[0]["age"]) > 0.6:
		_ripples.remove_at(0)
	for key in _bump.keys():
		_bump[key] = float(_bump[key]) - delta
		if float(_bump[key]) <= 0.0:
			_bump.erase(key)
	_shake_left = maxf(0.0, _shake_left - delta)
	_offset = Fx.shake_offset(_shake_left, _shake_time, _shake_strength)
	_apply_camera()
	_stars.queue_redraw()
	_world.queue_redraw()


## Camera aims between the planet being orbited and the next one up.
func _focus() -> Vector2:
	var p := sim.current()
	var target: Vector2 = p["pos"]
	if sim.galaxy.has_planet(sim.planet_i + 1):
		var q := sim.galaxy.planet(sim.planet_i + 1)
		if not q.is_empty():
			target = target.lerp(q["pos"], 0.5)
	return Vector2(target.x * 0.7, target.y)


func _facing_target() -> float:
	match sim.mode:
		OrbitSim.Mode.FLIGHT:
			return sim.flight_dir.angle()
		OrbitSim.Mode.RESCUE:
			return ((sim.current()["pos"] as Vector2) - draw_pos).angle()
		_:
			var out := (draw_pos - (sim.current()["pos"] as Vector2)).normalized()
			return (Vector2(-out.y, out.x) * float(sim.dir)).angle()


func _apply_camera() -> void:
	_world.scale = Vector2(unit, unit)
	_world.position = Vector2(view_size.x * 0.5, view_size.y * focus_y) - cam * unit + _offset


# ---- starfield (screen space, two parallax layers) -------------------------------------
func _draw_stars() -> void:
	if sim == null:
		return
	var d := _stars
	var space := Pal.hex(sector.get("space", "101629"))
	var nebula := Pal.hex(sector.get("nebula", "24305C"))
	var star := Pal.hex(sector.get("star", "F4F7FF"))
	d.draw_rect(Rect2(Vector2.ZERO, view_size), space)
	var reduced := App.reduced_motion()
	# soft nebula clouds drifting slowly past
	for k in 4:
		var cell_h := 620.0
		var base_y := floorf((cam.y * 0.18) / cell_h)
		for row in [-1, 0, 1]:
			var seed_row: int = int(base_y) + int(row)
			var cx := view_size.x * (0.15 + 0.7 * SpaceArt._hash(seed_row * 7 + k, 11))
			var cy := (float(seed_row) + SpaceArt._hash(seed_row * 5 + k, 12)) * cell_h - cam.y * 0.18 + view_size.y * 0.5
			Draw.glow(d, Vector2(cx, cy), 150.0 + 110.0 * SpaceArt._hash(seed_row + k, 13), Draw.alpha(nebula, 0.34), 20)
	for layer in 2:
		var par: float = 0.3 if layer == 0 else 0.55
		var cell: float = 74.0 if layer == 0 else 118.0
		var off := Vector2(cam.x * par, cam.y * par)
		var c0 := Vector2i(int(floor(off.x / cell)) - 1, int(floor((off.y - view_size.y * 0.5) / cell)) - 1)
		var cols := int(view_size.x / cell) + 3
		var rows := int(view_size.y / cell) + 3
		for gy in rows:
			for gx in cols:
				var ix := c0.x + gx
				var iy := c0.y + gy
				var h := SpaceArt._hash(ix * 31 + layer * 977, iy * 17 + 5)
				if h > 0.62:
					continue
				var p := Vector2((float(ix) + SpaceArt._hash(ix, iy + layer * 50)) * cell - off.x, (float(iy) + SpaceArt._hash(ix + 91, iy)) * cell - off.y + view_size.y * 0.5)
				var tw := 1.0 if reduced else 0.7 + 0.3 * sin(clock * (1.0 + h * 3.0) + h * 40.0)
				d.draw_circle(p, (0.8 + 1.1 * h) * (1.0 if layer == 0 else 1.5), Draw.alpha(star, (0.35 + 0.5 * h) * tw))


# ---- world ----------------------------------------------------------------------------
func _draw_world() -> void:
	if sim == null:
		return
	var d := _world
	var reduced := App.reduced_motion()
	var planets := sim.galaxy.window(sim.planet_i - int(sim.t["window_back"]), sim.planet_i + int(sim.t["window_ahead"]))
	var here := sim.current()
	var show_preview := sim.mode == OrbitSim.Mode.ORBIT and not sim.dead and (sim.previewing() or always_preview)
	var seen: Dictionary = {}
	var target := -1
	if show_preview:
		seen = sim.preview()
		if bool(seen["fresh"]):
			target = int(seen["planet"])

	# gravity fields and orbits
	for p in planets:
		var c: Vector2 = p["pos"]
		var index := int(p["i"])
		var visited := sim.visited.has(index)
		var is_here := index == sim.planet_i and sim.mode != OrbitSim.Mode.FLIGHT
		d.draw_circle(c, float(p["capture_r"]), Draw.alpha(Pal.LAVENDER, 0.05 if visited else 0.09))
		if index == target:
			var pulse := 1.0 if reduced else 0.7 + 0.3 * sin(clock * 12.0)
			Draw.ring(d, c, float(p["capture_r"]), Draw.alpha(Pal.GOLD, pulse), 4.0, 56)
		else:
			_dashed_ring(d, c, float(p["capture_r"]), Draw.alpha(Pal.LAVENDER, 0.22 if visited else 0.6), 2.0, 0.0 if reduced or visited else clock * 0.25)
		Draw.ring(d, c, float(p["orbit_r"]), Draw.alpha(Pal.BLUE, 0.75 if is_here else 0.16), 4.0 if is_here else 2.0, 48)

	# safe launch arcs on the current orbit (part of the preview)
	if show_preview:
		for arc in sim.launch_arcs():
			var a0: float = arc[0]
			var a1: float = arc[1]
			var steps := maxi(3, int(absf(a1 - a0) * 12.0))
			var pts := PackedVector2Array()
			for i in steps + 1:
				var a := lerpf(a0, a1, float(i) / float(steps))
				pts.append((here["pos"] as Vector2) + Vector2(cos(a), sin(a)) * float(here["orbit_r"]))
			d.draw_polyline(pts, Pal.INK, 11.0, true)
			d.draw_polyline(pts, Pal.GOLD, 7.0, true)

	for p in planets:
		for rock in p["asteroids"]:
			var rp: Vector2 = rock["pos"]
			SpaceArt.asteroid(d, rp, float(rock["r"]), int(rp.x * 3.0 + rp.y), 0.0 if reduced else clock * 0.3)
	for p in planets:
		var index2 := int(p["i"])
		var squash := 1.0
		if _bump.has(index2) and not reduced:
			squash = 1.0 + 0.16 * sin(float(_bump[index2]) / 0.3 * PI)
		SpaceArt.planet(d, p["pos"], float(p["r"]) * squash, p["data"], (0.0 if reduced else clock * 0.22) * (1.0 if index2 % 2 == 0 else -1.0), index2)

	if show_preview:
		_draw_preview(d, seen, reduced)

	# rescue tether
	if sim.mode == OrbitSim.Mode.RESCUE:
		Draw.dashed_line(d, here["pos"], draw_pos, Pal.GOLD, 3.0, 9.0, 6.0, clock * 60.0)

	SpaceArt.trail(d, _trail, trail_style, 5.0)
	if sim.mode == OrbitSim.Mode.ORBIT and not sim.dead and not show_preview:
		# a short nose marker: "this is the way you would fly"
		var out := (draw_pos - (here["pos"] as Vector2)).normalized()
		var tangent := Vector2(-out.y, out.x) * float(sim.dir)
		var tip := draw_pos + tangent * 30.0
		var side := Vector2(-tangent.y, tangent.x)
		d.draw_polyline(PackedVector2Array([tip - tangent * 8.0 + side * 6.0, tip, tip - tangent * 8.0 - side * 6.0]), Draw.alpha(Pal.BLUE, 0.85), 3.0, true)
	if not sim.dead:
		SpaceArt.hopper(d, draw_pos, _facing, suit, clock, HOPPER_SCALE, sim.mode == OrbitSim.Mode.FLIGHT or sim.mode == OrbitSim.Mode.RESCUE)
	elif _dead_clock < 0.5:
		SpaceArt.hopper(d, draw_pos, _facing + _dead_clock * 14.0, suit, clock, HOPPER_SCALE * (1.0 - _dead_clock), false)

	for r in _ripples:
		var k := float(r["age"]) / 0.6
		var ease := 1.0 - pow(1.0 - k, 2.0)
		Draw.ring(d, r["pos"], float(r["r"]) + ease * 46.0, Draw.alpha(r["color"], (1.0 - k) * 0.9), 6.0 * (1.0 - k) + 1.0, 56)


func _dashed_ring(d: Node2D, c: Vector2, r: float, color: Color, width: float, phase: float) -> void:
	var dashes := maxi(12, int(r * 0.5))
	var step := TAU / float(dashes)
	for i in dashes:
		var a0 := phase + step * float(i)
		d.draw_arc(c, r, a0, a0 + step * 0.55, 4, color, width, true)


## The dotted trajectory and what waits at the end of it (shape as well as colour).
func _draw_preview(d: Node2D, seen: Dictionary, reduced: bool) -> void:
	var from: Vector2 = seen["from"]
	var at: Vector2 = seen["at"]
	var kind := str(seen["type"])
	var color := Pal.TEXT_DIM
	if kind == "capture":
		color = Pal.GOLD if bool(seen["fresh"]) else Pal.LAVENDER
	elif kind == "asteroid":
		color = Pal.DANGER
	var length := from.distance_to(at)
	var shown := length if kind != "lost" else minf(length, 300.0)
	var dir: Vector2 = seen["dir"]
	var gap := 15.0
	var s := fposmod(0.0 if reduced else clock * 60.0, gap)
	while s < shown:
		var fade := 1.0 if kind != "lost" else clampf(1.0 - s / shown, 0.0, 1.0)
		d.draw_circle(from + dir * s, 3.2, Draw.alpha(Pal.INK, 0.8 * fade))
		d.draw_circle(from + dir * s, 2.3, Draw.alpha(color, fade))
		s += gap
	var end := from + dir * shown
	match kind:
		"capture":
			d.draw_circle(end, 11.0, Pal.INK)
			d.draw_circle(end, 8.5, color)
			if bool(seen["fresh"]):
				d.draw_polyline(PackedVector2Array([end + Vector2(-4, 0), end + Vector2(-1, 3.4), end + Vector2(4.4, -3.4)]), Pal.INK, 2.6, true)
			else:
				d.draw_circle(end, 3.6, Pal.INK)
		"asteroid":
			d.draw_circle(end, 12.0, Pal.INK)
			d.draw_line(end + Vector2(-6, -6), end + Vector2(6, 6), color, 4.0, true)
			d.draw_line(end + Vector2(-6, 6), end + Vector2(6, -6), color, 4.0, true)
		_:
			d.draw_circle(end, 11.0, Draw.alpha(Pal.INK, 0.85))
			if UI.font_bold != null:
				d.draw_string(UI.font_bold, end + Vector2(-5, 6), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, color)

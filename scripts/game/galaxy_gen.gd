class_name GalaxyGen
extends RefCounted
## PlanetGenerator: a seeded, endless chain of planets heading up the galaxy.
##
## Every planet carries its orbit, its capture zone (the gravity field) and the
## asteroids on the way to it. Generation is a pure function of (seed, star
## map, index), and every hop is checked while it is generated: from either
## orbit direction there is a launch window of at least `min_window_ticks`
## that reaches the next planet. `cast()` is the one flight routine shared by
## the generator, the trajectory preview and the simulation.

const DT := 1.0 / 60.0

var seed_value: int
var sector: Dictionary = {}
var practice: bool = false
var practice_count: int = 0

var _t: Dictionary
var _data: Dictionary
var _kinds: Dictionary = {}
var _planets: Array[Dictionary] = []
var _first: int = 0
var _fixed: bool = false


func _init(p_seed: int, tuning: Dictionary, data: Dictionary, sector_id: String = "map_spiral", with_practice: bool = false) -> void:
	seed_value = p_seed
	_t = tuning
	_data = data
	practice = with_practice
	for k in data.get("kinds", []):
		_kinds[str(k["id"])] = k
	for s in data.get("sectors", []):
		if str(s["id"]) == sector_id:
			sector = s
	if sector.is_empty() and not (data.get("sectors", []) as Array).is_empty():
		sector = data["sectors"][0]
	if practice:
		practice_count = (data.get("practice", []) as Array).size()


## A hand-built chain for unit tests: specs = [{kind, pos: Vector2, asteroids: [Vector2]}].
static func synthetic(tuning: Dictionary, data: Dictionary, specs: Array) -> GalaxyGen:
	var g := GalaxyGen.new(1, tuning, data)
	g._fixed = true
	for i in specs.size():
		var spec: Dictionary = specs[i]
		var p := build_planet(tuning, g._kinds[str(spec["kind"])], i, spec["pos"], 1.0, 0.0)
		for a in spec.get("asteroids", []):
			(p["asteroids"] as Array).append({"pos": a, "r": float(tuning["asteroid_radius"])})
		g._planets.append(p)
	return g


func kind(id: String) -> Dictionary:
	return _kinds.get(id, {})


func rnd(index: int, salt: int) -> float:
	var s: int = (seed_value & 0x3FFFFFFF) + int(sector.get("seed_salt", 0))
	var h: int = (s * 374761393 + index * 668265263 + salt * 1013904223) & 0xFFFFFFFF
	h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0


func first_index() -> int:
	return _first


func window_size() -> int:
	return _planets.size()


## Planet `i` (generated on demand, in order).
func planet(i: int) -> Dictionary:
	assert(i >= _first, "planet %d was already pruned" % i)
	while _first + _planets.size() <= i:
		if _fixed:
			return {}
		_planets.append(_generate(_first + _planets.size()))
	return _planets[i - _first]


func has_planet(i: int) -> bool:
	return i >= _first and (not _fixed or i < _first + _planets.size())


func prune(keep_from: int) -> void:
	while _first < keep_from and _planets.size() > 2:
		_planets.pop_front()
		_first += 1


## Planets with index in [from_i, to_i] that exist (for flight checks and drawing).
func window(from_i: int, to_i: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for j in range(maxi(_first, from_i), to_i + 1):
		if not has_planet(j):
			break
		out.append(planet(j))
	return out


# ---- building -------------------------------------------------------------------
static func build_planet(t: Dictionary, kind_data: Dictionary, index: int, pos: Vector2, lap_scale: float, capture_bonus: float) -> Dictionary:
	var grav: Dictionary = t["gravity"][str(kind_data["gravity"])]
	var r := float(t["sizes"][str(kind_data["size"])])
	var ring := bool(kind_data.get("ring", false))
	var orbit_r := r + (float(t["ring_orbit_gap"]) if ring else float(t["orbit_gap"]))
	var lap := float(grav["lap_seconds"]) * lap_scale
	return {
		"i": index, "kind": str(kind_data["id"]), "data": kind_data, "pos": pos, "r": r, "ring": ring,
		"orbit_r": orbit_r, "capture_r": orbit_r + float(grav["capture_extra"]) + capture_bonus,
		"omega": TAU / lap, "lap": lap, "launch_speed": float(grav["launch_speed"]), "asteroids": [],
	}


func _lap_scale(depth: int) -> float:
	var k := clampf(float(depth) / float(_t["lap_speedup_hops"]), 0.0, 1.0)
	return (1.0 - float(_t["lap_speedup_max"]) * k) * float(sector.get("lap_scale", 1.0))


## Kind for planet `n`. Ring planets come round on a seeded schedule, so fuel
## is never down to luck alone; everything else is a weighted pick among the
## kinds that have appeared by this depth.
func _pick_kind(n: int, depth: int, salt: int) -> Dictionary:
	var from_scale := float(sector.get("from_scale", 1.0))
	var ring_every: Array = sector.get("ring_every", [8, 11])
	var period := int(ring_every[0]) + int(rnd(0, 77) * float(int(ring_every[1]) - int(ring_every[0]) + 1))
	if salt == 0 and depth > 0 and depth % period == period - 1:
		for id in _kinds:
			if bool(_kinds[id].get("ring", false)) and depth >= int(float(_kinds[id]["from"]) * from_scale):
				return _kinds[id]
	var total := 0.0
	var pool: Array = []
	for id in _kinds:
		var k: Dictionary = _kinds[id]
		if float(k["weight"]) > 0.0 and depth >= int(float(k["from"]) * from_scale):
			pool.append(k)
			total += float(k["weight"])
	var roll := rnd(n, 5 + salt * 13) * total
	for k in pool:
		roll -= float(k["weight"])
		if roll <= 0.0:
			return k
	return pool[pool.size() - 1]


func _generate(n: int) -> Dictionary:
	if practice and n < practice_count:
		var spec: Dictionary = _data["practice"][n]
		var pos_a: Array = spec["pos"]
		return build_planet(_t, _kinds[str(spec["kind"])], n, Vector2(float(pos_a[0]), float(pos_a[1])), float(_t["practice_lap_scale"]), float(_t["practice_capture_bonus"]))
	var depth := n - practice_count
	if n == 0:
		return build_planet(_t, _pick_start_kind(), 0, Vector2.ZERO, _lap_scale(0), 0.0)
	var prev := planet(n - 1)
	var before: Dictionary = planet(n - 2) if n >= 2 and has_planet(n - 2) else {}
	var min_ticks := int(_t["min_window_ticks"])
	var corridor := float(_t["corridor_half_width"])
	var margin := float(_t["zone_margin"])
	var d_hi := lerpf(float(_t["hop_distance_max_start"]), float(_t["hop_distance_max_end"]), clampf(float(depth) / float(_t["hop_distance_ramp_hops"]), 0.0, 1.0))
	var best: Dictionary = {}
	for attempt in 14:
		var kind_data := _pick_kind(n, depth, attempt / 5)
		var cand := build_planet(_t, kind_data, n, Vector2.ZERO, _lap_scale(depth), 0.0)
		var d_lo := maxf(float(_t["hop_distance_min"]), float(prev["capture_r"]) + float(cand["capture_r"]) + margin)
		var d := lerpf(d_lo, maxf(d_lo, d_hi), rnd(n, 30 + attempt))
		var heading := deg_to_rad(float(_t["max_heading_deg"])) * (rnd(n, 10 + attempt) * 2.0 - 1.0)
		var pos := (prev["pos"] as Vector2) + Vector2(sin(heading), -cos(heading)) * d
		if absf(pos.x) > corridor:  # swing back towards the middle of the corridor
			pos = (prev["pos"] as Vector2) + Vector2(-sin(heading), -cos(heading)) * d
			if absf(pos.x) > corridor:
				continue
		if not before.is_empty() and pos.distance_to(before["pos"]) < float(before["capture_r"]) + float(cand["capture_r"]) + margin:
			continue
		cand["pos"] = pos
		var known: Array[Dictionary] = [prev, cand]
		if not before.is_empty():
			known.push_front(before)
		if hop_window(prev, cand, 1, known) >= min_ticks and hop_window(prev, cand, -1, known) >= min_ticks:
			best = cand
			break
	if best.is_empty():
		# fallback: a big, gentle planet straight ahead (always a wide window)
		var easy: Dictionary = _kinds["sorbet"] if _kinds.has("sorbet") else _pick_start_kind()
		best = build_planet(_t, easy, n, Vector2.ZERO, _lap_scale(depth), 0.0)
		var to_mid := -signf((prev["pos"] as Vector2).x) * 0.3
		best["pos"] = (prev["pos"] as Vector2) + Vector2(sin(to_mid), -cos(to_mid)) * (float(prev["capture_r"]) + float(best["capture_r"]) + margin)
	_maybe_add_asteroid(prev, before, best, depth)
	return best


func _pick_start_kind() -> Dictionary:
	for id in _kinds:
		if int(_kinds[id]["from"]) == 0 and str(_kinds[id]["size"]) == "medium":
			return _kinds[id]
	return _kinds[_kinds.keys()[0]]


## Tries to put one asteroid beside the lane to `next`, keeping a fair window
## from both orbit directions. It narrows the safe launch arc; it never closes it.
func _maybe_add_asteroid(prev: Dictionary, before: Dictionary, next: Dictionary, depth: int) -> void:
	if depth < int(sector.get("asteroid_from", 5)):
		return
	var chance: Array = sector.get("asteroid_chance", [0.2, 0.5])
	var p := lerpf(float(chance[0]), float(chance[1]), clampf(float(depth) / 40.0, 0.0, 1.0))
	var n := int(next["i"])
	if rnd(n, 60) > p:
		return
	var a: Vector2 = prev["pos"]
	var b: Vector2 = next["pos"]
	var along := (b - a).normalized()
	var side := Vector2(-along.y, along.x)
	var free_from := float(prev["capture_r"]) + 18.0
	var free_to := a.distance_to(b) - float(next["capture_r"]) - 18.0
	if free_to - free_from < 10.0:
		return
	var min_ticks := int(_t["min_window_ticks"])
	var known: Array[Dictionary] = [prev, next]
	if not before.is_empty():
		known.push_front(before)
	for attempt in 6:
		var s := lerpf(free_from, free_to, rnd(n, 61 + attempt))
		var off := (float(prev["orbit_r"]) + 8.0 + rnd(n, 70 + attempt) * 34.0) * (1.0 if rnd(n, 80 + attempt) < 0.5 else -1.0)
		var pos := a + along * s + side * off
		var rock := {"pos": pos, "r": float(_t["asteroid_radius"])}
		(next["asteroids"] as Array).append(rock)
		var fair := hop_window(prev, next, 1, known) >= min_ticks and hop_window(prev, next, -1, known) >= min_ticks
		if fair and not before.is_empty():  # the rock may also sit beside the previous lane
			fair = hop_window(before, prev, 1, known) >= min_ticks and hop_window(before, prev, -1, known) >= min_ticks
		if fair:
			return
		(next["asteroids"] as Array).clear()


# ---- flight ---------------------------------------------------------------------
## Launch state for orbiting planet `p` at `angle` in direction `dir` (+1 / -1),
## at orbit radius `radius`: [position, unit tangent].
static func tangent_at(p: Dictionary, angle: float, dir: int, radius: float) -> Array[Vector2]:
	var out_dir := Vector2(cos(angle), sin(angle))
	return [(p["pos"] as Vector2) + out_dir * radius, Vector2(-out_dir.y, out_dir.x) * float(dir)]


## First thing a straight flight from `from` along unit vector `dir` meets:
##   {type: "capture" | "asteroid" | "lost", planet: index or -1, at: Vector2, dist: float}
## The source planet never re-captures. "lost" is the edge of the rescue radius
## or of the corridor (|x| = lost_x), whichever comes first.
static func cast(from: Vector2, dir: Vector2, source: Dictionary, planets: Array, hopper_r: float, rescue_r: float, lost_x: float = INF) -> Dictionary:
	var best := {"type": "lost", "planet": -1, "at": from, "dist": _exit_distance(from, dir, source["pos"], rescue_r)}
	# Nothing lives outside the corridor, so a flight that leaves it sideways is
	# already lost: say so at once instead of after a long drift off-screen.
	if absf(dir.x) > 0.000001 and lost_x < INF:
		var side := (lost_x - from.x) / dir.x if dir.x > 0.0 else (-lost_x - from.x) / dir.x
		if side >= 0.0 and side < float(best["dist"]):
			best["dist"] = side
	for p in planets:
		if int(p["i"]) != int(source["i"]):
			var d := _entry_distance(from, dir, p["pos"], float(p["capture_r"]))
			if d >= 0.0 and d < float(best["dist"]):
				best = {"type": "capture", "planet": int(p["i"]), "at": from, "dist": d}
		for rock in p["asteroids"]:
			var dr := _entry_distance(from, dir, rock["pos"], float(rock["r"]) + hopper_r)
			if dr >= 0.0 and dr < float(best["dist"]):
				best = {"type": "asteroid", "planet": -1, "at": from, "dist": dr}
	best["at"] = from + dir * float(best["dist"])
	return best


## Distance along the ray at which it enters the circle (0 if it starts inside, -1 if it never does).
static func _entry_distance(from: Vector2, dir: Vector2, centre: Vector2, radius: float) -> float:
	var m := from - centre
	var c := m.length_squared() - radius * radius
	if c <= 0.0:
		return 0.0
	var b := m.dot(dir)
	if b >= 0.0:
		return -1.0  # heading away
	var disc := b * b - c
	if disc < 0.0:
		return -1.0
	return -b - sqrt(disc)


## Distance along the ray at which it leaves the circle (the start is assumed inside).
static func _exit_distance(from: Vector2, dir: Vector2, centre: Vector2, radius: float) -> float:
	var m := from - centre
	var b := m.dot(dir)
	var c := m.length_squared() - radius * radius
	if c >= 0.0:
		return 0.0
	return -b + sqrt(b * b - c)


## Longest run of consecutive ticks in one lap of `a` (orbiting in `dir`) during
## which a launch reaches `b` (or a planet beyond it). This is the player's
## timing window, in ticks.
func hop_window(a: Dictionary, b: Dictionary, dir: int, planets: Array) -> int:
	var hopper_r := float(_t["hopper_radius"])
	var rescue_r := float(_t["rescue_radius"])
	var step := float(a["omega"]) * DT
	var count := int(ceil(TAU / step))
	var hits: Array[bool] = []
	hits.resize(count)
	var any_miss := false
	for k in count:
		var st := tangent_at(a, float(k) * step * float(dir), dir, float(a["orbit_r"]))
		var res := cast(st[0], st[1], a, planets, hopper_r, rescue_r, float(_t["lost_x"]))
		hits[k] = str(res["type"]) == "capture" and int(res["planet"]) >= int(b["i"])
		if not hits[k]:
			any_miss = true
	if not any_miss:
		return count
	var best := 0
	var run := 0
	for k in count * 2:  # twice round, so a window that straddles angle zero is counted whole
		if hits[k % count]:
			run += 1
			best = maxi(best, run)
		else:
			run = 0
	return mini(best, count)

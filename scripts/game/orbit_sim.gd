class_name OrbitSim
extends RefCounted
## One Orbit Hopper run as a deterministic fixed-step simulation (no nodes).
##
## Blueprint subsystems as plain methods:
##   PlanetOrbit        -> _step_orbit (angle + elastic radius spring)
##   TangentLaunch      -> launch (always perpendicular to the radius)
##   CaptureZone        -> _capture (once per arrival; scores once per planet)
##   TrajectoryPreview  -> preview / launch_arcs (the same cast the flight uses)
##   RunScore           -> _score_capture
##   DiscoveryBook      -> known_kinds / new_kinds (persisted by Progress)

const DT := 1.0 / 60.0
const MAX_EVENTS := 128
enum Mode { ORBIT, FLIGHT, RESCUE, DEAD }

var t: Dictionary
var galaxy: GalaxyGen

var mode: int = Mode.ORBIT
var planet_i: int = 0          ## planet being orbited, or the one just left
var angle: float = -PI * 0.5
var dir: int = 1               ## +1 or -1: which way round
var radius: float = 0.0        ## current distance from the planet's centre
var radius_vel: float = 0.0
var pos: Vector2 = Vector2.ZERO
var vel: Vector2 = Vector2.ZERO
var laps: float = 0.0          ## laps flown round the current planet since arriving

var fuel: int = 0
var free_rescues: bool = false ## practice: a miss never costs fuel or ends the run
var hops: int = 0
var score: int = 0
var streak: int = 0
var best_streak: int = 0
var distance: float = 0.0
var rescues: int = 0
var stardust: int = 0
var game_overs: int = 0
var dead: bool = false
var death_reason: String = ""
var time: float = 0.0
var tick: int = 0

var holding: bool = false
var hold_ticks: int = 0
var armed: bool = false        ## the current press began while orbiting

var visited: Dictionary = {}
var known_kinds: Dictionary = {}
var new_kinds: Array[String] = []
var kind_counts: Dictionary = {}   ## new planets reached this run, per kind
var events: Array[Dictionary] = []
var pruning: bool = true

var plan: Dictionary = {}      ## the flight in progress: {type, planet, at, dist}
var travelled: float = 0.0
var flight_from: Vector2 = Vector2.ZERO
var flight_dir: Vector2 = Vector2.ZERO
var launch_swift: bool = false
var launch_instinct: bool = false
var launches: int = 0
var captures: int = 0

var _hopper_r: float
var _rescue_from: Vector2 = Vector2.ZERO
var _rescue_angle: float = 0.0
var _rescue_time: float = 0.0
var _arc_key: String = ""
var _arcs: Array = []


func _init(tuning: Dictionary, p_galaxy: GalaxyGen, start_planet: int = 0, known: Array = []) -> void:
	t = tuning
	galaxy = p_galaxy
	_hopper_r = float(t["hopper_radius"])
	fuel = int(t["start_fuel"])
	for id in known:
		known_kinds[str(id)] = true
	place_on(start_planet)
	for j in range(galaxy.first_index(), start_planet + 1):
		visited[j] = true
	_note_kind(current(), false)


func current() -> Dictionary:
	return galaxy.planet(planet_i)


## Puts the hopper in a settled orbit round planet `index` (run start / resume).
func place_on(index: int) -> void:
	planet_i = index
	var p := current()
	mode = Mode.ORBIT
	angle = PI * 0.5  # below the planet, so the first lap sweeps round into view
	dir = 1
	radius = float(p["orbit_r"])
	radius_vel = 0.0
	laps = 0.0
	vel = Vector2.ZERO
	plan = {}
	travelled = 0.0
	holding = false
	armed = false
	hold_ticks = 0
	_sync_pos()


func multiplier() -> int:
	return 1 + mini(streak, int(t["streak_cap"]))


func preview_ticks() -> int:
	return int(round(float(t["preview_hold_seconds"]) / DT))


## True while a held touch has lasted long enough to show the trajectory.
func previewing() -> bool:
	return mode == Mode.ORBIT and holding and armed and hold_ticks >= preview_ticks()


func swift_left() -> float:
	return clampf(1.0 - laps / float(t["swift_laps"]), 0.0, 1.0)


func _near() -> Array[Dictionary]:
	return galaxy.window(planet_i - int(t["window_back"]), planet_i + int(t["window_ahead"]))


func _sync_pos() -> void:
	var p := current()
	pos = (p["pos"] as Vector2) + Vector2(cos(angle), sin(angle)) * radius


# ---- TrajectoryPreview ---------------------------------------------------------------
## What a launch at this instant would do: {type, planet, at, dist, from, dir, fresh}.
## `fresh` is true when it would arrive at a planet not visited before.
func preview() -> Dictionary:
	return outcome_at(angle, radius)


func outcome_at(at_angle: float, at_radius: float) -> Dictionary:
	var p := current()
	var st := GalaxyGen.tangent_at(p, at_angle, dir, at_radius)
	var res := GalaxyGen.cast(st[0], st[1], p, _near(), _hopper_r, float(t["rescue_radius"]), float(t["lost_x"]))
	res["from"] = st[0]
	res["dir"] = st[1]
	res["fresh"] = str(res["type"]) == "capture" and not visited.has(int(res["planet"]))
	return res


## Arcs of the settled orbit from which a launch reaches a new planet, as
## [[start_angle, end_angle], ...] in the direction of travel. Cached per stay.
func launch_arcs(samples: int = 120) -> Array:
	var key := "%d|%d|%d" % [planet_i, dir, visited.size()]
	if key == _arc_key:
		return _arcs
	_arc_key = key
	_arcs = []
	var p := current()
	var step := TAU / float(samples)
	var good: Array[bool] = []
	good.resize(samples)
	var all_good := true
	for k in samples:
		good[k] = bool(outcome_at(float(k) * step * float(dir), float(p["orbit_r"]))["fresh"])
		all_good = all_good and good[k]
	if all_good:
		_arcs.append([0.0, TAU * float(dir)])
		return _arcs
	var start := 0
	while good[start]:  # begin scanning on a miss so no arc is split at the seam
		start += 1
	var run_from := -1
	for q in range(1, samples + 1):
		var k := (start + q) % samples
		if good[k] and run_from < 0:
			run_from = start + q
		elif not good[k] and run_from >= 0:
			_arcs.append([float(run_from) * step * float(dir), float(start + q - 1) * step * float(dir)])
			run_from = -1
	return _arcs


# ---- input ------------------------------------------------------------------------
func press() -> void:
	holding = true
	hold_ticks = 0
	armed = mode == Mode.ORBIT


func release() -> void:
	var was_armed := armed and holding
	holding = false
	armed = false
	if was_armed and mode == Mode.ORBIT:
		launch(hold_ticks < preview_ticks())


## TangentLaunch: leave the orbit along its tangent, at the planet's launch speed.
func launch(instinct: bool = true) -> bool:
	if mode != Mode.ORBIT:
		return false
	var p := current()
	var st := GalaxyGen.tangent_at(p, angle, dir, radius)
	flight_from = st[0]
	flight_dir = st[1]
	plan = GalaxyGen.cast(flight_from, flight_dir, p, _near(), _hopper_r, float(t["rescue_radius"]), float(t["lost_x"]))
	travelled = 0.0
	pos = flight_from
	vel = flight_dir * float(p["launch_speed"])
	mode = Mode.FLIGHT
	launch_swift = laps <= float(t["swift_laps"])
	launch_instinct = instinct
	launches += 1
	holding = false
	armed = false
	_emit("launch", {"swift": launch_swift, "instinct": instinct, "planet": planet_i})
	return true


# ---- stepping -----------------------------------------------------------------------
func step(dt: float = DT) -> void:
	if dead:
		return
	time += dt
	tick += 1
	if holding:
		hold_ticks += 1
	match mode:
		Mode.ORBIT:
			_step_orbit(dt)
		Mode.FLIGHT:
			_step_flight(dt)
		Mode.RESCUE:
			_step_rescue(dt)


func _step_orbit(dt: float) -> void:
	var p := current()
	var omega := float(p["omega"])
	angle = wrapf(angle + omega * dt * float(dir), -PI, PI)
	laps += omega * dt / TAU
	# elastic snap: a damped spring pulls the radius onto the orbit
	var accel := -float(t["snap_stiffness"]) * (radius - float(p["orbit_r"])) - float(t["snap_damping"]) * radius_vel
	radius_vel += accel * dt
	radius += radius_vel * dt
	var floor_r := float(p["r"]) + _hopper_r + 3.0
	if radius < floor_r:
		radius = floor_r
		radius_vel = absf(radius_vel) * 0.4
	_sync_pos()


func _step_flight(dt: float) -> void:
	var move := vel.length() * dt
	var left := float(plan["dist"]) - travelled
	if move < left:
		travelled += move
		distance += move
		pos = flight_from + flight_dir * travelled
		return
	travelled = float(plan["dist"])
	distance += maxf(0.0, left)
	pos = plan["at"]
	match str(plan["type"]):
		"capture":
			_capture(int(plan["planet"]))
		"asteroid":
			_die("asteroid")
		_:
			_lost()


## CaptureZone: called exactly once per arrival.
func _capture(index: int) -> void:
	var from_planet := planet_i
	planet_i = index
	var p := current()
	var rel := pos - (p["pos"] as Vector2)
	var out_dir := rel.normalized() if rel.length_squared() > 0.0001 else Vector2.UP
	var cross := out_dir.x * vel.y - out_dir.y * vel.x
	dir = 1 if cross >= 0.0 else -1
	angle = out_dir.angle()
	radius = rel.length()
	radius_vel = clampf(vel.dot(out_dir), -float(t["snap_max_inward_speed"]), 0.0)
	laps = 0.0
	mode = Mode.ORBIT
	vel = Vector2.ZERO
	captures += 1
	var fresh := not visited.has(index)
	var gained := 0
	var discovered := false
	var fuel_gain := false
	if fresh:
		visited[index] = true
		kind_counts[str(p["kind"])] = int(kind_counts.get(str(p["kind"]), 0)) + 1
		gained = _score_capture()
		discovered = _note_kind(p, true)
		if discovered:
			gained += int(t["score"]["discovery"])
			score += int(t["score"]["discovery"])
		if bool(p["ring"]) and fuel < int(t["max_fuel"]):
			fuel += 1
			fuel_gain = true
	else:
		streak = 0  # T03: going back to a planet never scores again
	_emit("capture", {"planet": index, "from": from_planet, "fresh": fresh, "gained": gained, "kind": str(p["kind"]),
		"discovered": discovered, "fuel": fuel_gain, "swift": launch_swift, "instinct": launch_instinct and fresh, "at": pos})
	plan = {}
	if pruning:
		galaxy.prune(planet_i - int(t["window_back"]) - 1)
		for key in visited.keys():
			if int(key) < galaxy.first_index():
				visited.erase(key)


## RunScore: points for arriving at a new planet.
func _score_capture() -> int:
	hops += 1
	streak = streak + 1 if launch_swift else 0
	best_streak = maxi(best_streak, streak)
	var gained := int(t["score"]["hop"]) * multiplier()
	if launch_instinct:
		gained += int(t["score"]["instinct"])
	gained += int(travelled / 100.0 * float(t["score"]["per_100px"]))
	score += gained
	stardust += int(t["stardust_per_hop"])
	return gained


## DiscoveryBook: returns true the first time this kind is ever met.
func _note_kind(p: Dictionary, reward: bool) -> bool:
	var id := str(p["kind"])
	if known_kinds.has(id):
		return false
	known_kinds[id] = true
	new_kinds.append(id)
	if reward:
		stardust += int(t["stardust_per_discovery"])
	return true


func _lost() -> void:
	if not free_rescues and fuel <= 0:
		_die("lost")
		return
	if not free_rescues:
		fuel -= 1
	rescues += 1
	streak = 0
	mode = Mode.RESCUE
	_rescue_from = pos
	_rescue_time = 0.0
	var p := current()
	_rescue_angle = (pos - (p["pos"] as Vector2)).angle()
	vel = Vector2.ZERO
	plan = {}
	_emit("rescue", {"free": free_rescues, "fuel": fuel})


## The rescue jets reel the hopper back to the planet it left.
func _step_rescue(dt: float) -> void:
	_rescue_time += dt
	var p := current()
	var k := clampf(_rescue_time / float(t["rescue_seconds"]), 0.0, 1.0)
	var eased := 1.0 - pow(1.0 - k, 3.0)
	var arrive_r := float(p["capture_r"])
	var target := (p["pos"] as Vector2) + Vector2(cos(_rescue_angle), sin(_rescue_angle)) * arrive_r
	pos = _rescue_from.lerp(target, eased)
	if k >= 1.0:
		mode = Mode.ORBIT
		angle = _rescue_angle
		radius = arrive_r
		radius_vel = 0.0
		laps = 0.0
		_sync_pos()
		_emit("rescued", {"planet": planet_i})


func _die(reason: String) -> void:
	if dead:
		return
	dead = true
	mode = Mode.DEAD
	game_overs += 1
	death_reason = reason
	vel = Vector2.ZERO
	_emit("die", {"reason": reason})


func _emit(type: String, extra: Dictionary = {}) -> void:
	var e := {"type": type, "pos": pos, "tick": tick}
	for k in extra:
		e[k] = extra[k]
	events.append(e)
	if events.size() > MAX_EVENTS:
		events.remove_at(0)


# ---- checkpoints (resume after the app was closed) ---------------------------------------
func checkpoint() -> Dictionary:
	return {"planet": planet_i, "score": score, "hops": hops, "fuel": fuel, "best_streak": best_streak,
		"distance": int(distance), "stardust": stardust, "rescues": rescues, "new_kinds": new_kinds.duplicate(),
		"kind_counts": kind_counts.duplicate()}


func apply_checkpoint(cp: Dictionary) -> void:
	score = int(cp.get("score", 0))
	hops = int(cp.get("hops", 0))
	fuel = clampi(int(cp.get("fuel", 0)), 0, int(t["max_fuel"]))
	best_streak = int(cp.get("best_streak", 0))
	distance = float(cp.get("distance", 0))
	stardust = int(cp.get("stardust", 0))
	rescues = int(cp.get("rescues", 0))
	streak = 0
	new_kinds.clear()
	for id in cp.get("new_kinds", []):
		new_kinds.append(str(id))
		known_kinds[str(id)] = true
	kind_counts.clear()
	var counts: Dictionary = cp.get("kind_counts", {})
	for id in counts:
		kind_counts[str(id)] = maxi(0, int(counts[id]))

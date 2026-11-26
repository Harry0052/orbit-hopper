class_name OrbitFixtures
extends RefCounted
## Shared builders for the Orbit Hopper tests.


static func tuning() -> Dictionary:
	GameData.ensure_loaded()
	return GameData.tuning


## A hand-placed chain of planets: specs = [[kind, x, y], ...] (+ optional asteroid positions per planet).
static func chain(specs: Array, asteroids: Dictionary = {}) -> GalaxyGen:
	GameData.ensure_loaded()
	var list: Array = []
	for i in specs.size():
		var s: Array = specs[i]
		list.append({"kind": str(s[0]), "pos": Vector2(float(s[1]), float(s[2])), "asteroids": asteroids.get(i, [])})
	return GalaxyGen.synthetic(tuning(), GameData.planets, list)


## Three medium planets straight up the screen, 240 px apart.
static func ladder(count: int = 3, gap: float = 240.0, kind: String = "mossball") -> GalaxyGen:
	var specs: Array = []
	for i in count:
		specs.append([kind, 0.0, -gap * float(i)])
	return chain(specs)


static func sim_on(galaxy: GalaxyGen, start: int = 0) -> OrbitSim:
	var s := OrbitSim.new(tuning(), galaxy, start)
	s.pruning = false
	return s


static func step_until(sim: OrbitSim, cond: Callable, max_ticks: int = 3000) -> int:
	for i in max_ticks:
		if cond.call():
			return i
		sim.step()
	return -1 if not cond.call() else max_ticks


## Orbits until a launch would reach planet `target`, then launches. Returns false on timeout.
static func hop_to(sim: OrbitSim, target: int, max_ticks: int = 2000) -> bool:
	for i in max_ticks:
		if sim.mode == OrbitSim.Mode.ORBIT:
			var res := sim.preview()
			if str(res["type"]) == "capture" and int(res["planet"]) == target:
				# aim for the middle of the window rather than its first tick
				var p := sim.current()
				var ahead := sim.outcome_at(sim.angle + float(p["omega"]) * OrbitSim.DT * float(sim.dir) * 3.0, sim.radius)
				if str(ahead["type"]) == "capture" and int(ahead["planet"]) == target:
					sim.launch(true)
					break
		sim.step()
	return step_until(sim, func() -> bool: return sim.mode != OrbitSim.Mode.FLIGHT, 600) >= 0 and sim.planet_i == target


## Orbits until a launch would miss everything, then launches.
static func launch_into_the_void(sim: OrbitSim, max_ticks: int = 2000) -> bool:
	for i in max_ticks:
		if sim.mode == OrbitSim.Mode.ORBIT and str(sim.preview()["type"]) == "lost":
			return sim.launch(true)
		sim.step()
	return false


static func count_events(sim: OrbitSim, type: String) -> int:
	var n := 0
	for e in sim.events:
		if str(e["type"]) == type:
			n += 1
	return n


## Independent check of GalaxyGen.cast: march along the ray in small steps and
## report the first thing touched, using plain point-in-circle tests.
static func march(from: Vector2, dir: Vector2, source: Dictionary, planets: Array, hopper_r: float, rescue_r: float, lost_x: float, step: float = 0.25) -> Dictionary:
	var travelled := 0.0
	while travelled < rescue_r * 2.5:
		var p := from + dir * travelled
		for planet in planets:
			if int(planet["i"]) != int(source["i"]) and p.distance_to(planet["pos"]) <= float(planet["capture_r"]):
				return {"type": "capture", "planet": int(planet["i"]), "dist": travelled}
			for rock in planet["asteroids"]:
				if p.distance_to(rock["pos"]) <= float(rock["r"]) + hopper_r:
					return {"type": "asteroid", "planet": -1, "dist": travelled}
		if p.distance_to(source["pos"]) >= rescue_r or absf(p.x) >= lost_x:
			return {"type": "lost", "planet": -1, "dist": travelled}
		travelled += step
	return {"type": "lost", "planet": -1, "dist": travelled}

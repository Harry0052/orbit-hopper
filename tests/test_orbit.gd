extends TestCase
## Rules of the orbit, the tangent launch, capture and scoring (blueprint T01-T05).


func test_t01_launch_uses_the_tangent_of_the_current_orbit() -> void:
	var checked := 0
	for kind in ["pebble", "mossball", "sorbet", "tidepool", "ember", "halo"]:
		var g := OrbitFixtures.chain([[kind, 0, 0]])
		for dir in [1, -1]:
			for start_ticks in [0, 7, 31, 64, 113, 200]:
				var sim := OrbitFixtures.sim_on(g)
				sim.dir = dir
				for i in start_ticks:
					sim.step()
				var p := sim.current()
				var radial := (sim.pos - (p["pos"] as Vector2)).normalized()
				var before := sim.pos
				ok(sim.launch(), "%s: launches from orbit" % kind)
				near(sim.flight_dir.dot(radial), 0.0, 0.0001, "%s dir %d tick %d: launch is perpendicular to the radius" % [kind, dir, start_ticks])
				gt((radial.x * sim.flight_dir.y - radial.y * sim.flight_dir.x) * float(dir), 0.99, "%s: and points the way the orbit was turning" % kind)
				near(sim.vel.length(), float(p["launch_speed"]), 0.001, "%s: at the planet's launch speed" % kind)
				eq(sim.pos, before, "%s: starting exactly where the hopper was" % kind)
				for i in 20:
					sim.step()
				if sim.mode == OrbitSim.Mode.FLIGHT:
					near((sim.pos - before).normalized().dot(sim.flight_dir), 1.0, 0.0001, "%s: and keeps to that straight line" % kind)
				checked += 1
	eq(checked, 72, "every kind, direction and moment was checked")


func test_t01_tangent_also_holds_while_the_orbit_is_still_snapping() -> void:
	var g := OrbitFixtures.ladder(2)
	var sim := OrbitFixtures.sim_on(g)
	ok(OrbitFixtures.hop_to(sim, 1), "reaches the second planet")
	for i in 4:  # mid-snap: the radius is still far from the orbit
		sim.step()
	var p := sim.current()
	gt(absf(sim.radius - float(p["orbit_r"])), 2.0, "the orbit has not settled yet")
	var radial := (sim.pos - (p["pos"] as Vector2)).normalized()
	ok(sim.launch(), "a launch mid-snap is allowed")
	near(sim.flight_dir.dot(radial), 0.0, 0.0001, "and is still a pure tangent")


func test_t02_each_planet_capture_is_triggered_once() -> void:
	var g := OrbitFixtures.ladder(3)
	var sim := OrbitFixtures.sim_on(g)
	ok(OrbitFixtures.hop_to(sim, 1), "flies to the second planet")
	eq(sim.captures, 1, "one capture")
	eq(OrbitFixtures.count_events(sim, "capture"), 1, "one capture event")
	eq(sim.hops, 1, "one hop")
	var score := sim.score
	for i in 900:  # fifteen seconds of circling inside the gravity field
		sim.step()
	eq(sim.captures, 1, "circling inside the field never re-triggers the capture")
	eq(OrbitFixtures.count_events(sim, "capture"), 1, "still one capture event")
	eq(sim.hops, 1, "still one hop")
	eq(sim.score, score, "and the score has not moved")
	ok(OrbitFixtures.hop_to(sim, 2), "on to the third planet")
	eq(sim.captures, 2, "two captures for two arrivals")
	eq(sim.hops, 2, "two hops")


func test_t03_no_double_score_from_re_entry() -> void:
	var g := OrbitFixtures.ladder(2)
	var sim := OrbitFixtures.sim_on(g)
	ok(OrbitFixtures.hop_to(sim, 1), "out to the second planet")
	var score := sim.score
	var dust := sim.stardust
	eq(sim.hops, 1, "one hop scored")
	ok(OrbitFixtures.hop_to(sim, 0), "back to the first planet")
	eq(sim.hops, 1, "going back is not a hop")
	eq(sim.score, score, "and scores nothing")
	eq(sim.streak, 0, "and ends the streak")
	ok(OrbitFixtures.hop_to(sim, 1), "out again to the second planet")
	eq(sim.hops, 1, "re-entering a visited planet is still not a hop")
	eq(sim.score, score, "no double score")
	eq(sim.stardust, dust, "no double stardust")
	eq(sim.captures, 3, "(three arrivals were processed)")
	var fresh := 0
	for e in sim.events:
		if str(e["type"]) == "capture" and bool(e["fresh"]):
			fresh += 1
	eq(fresh, 1, "exactly one arrival was announced as new")


func test_t04_preview_aligns_with_the_flight() -> void:
	var t := OrbitFixtures.tuning()
	var compared := 0
	var outcomes := {}
	for seed_value in [2, 9, 17]:
		for map_id in ["map_spiral", "map_reach"]:
			var g := GameData.make_galaxy(seed_value, map_id, false)
			for start in [0, 7, 14, 23]:
				for k in 24:
					var sim := OrbitSim.new(t, g, start)
					sim.pruning = false
					sim.dir = 1 if k % 2 == 0 else -1
					for i in k * 7:
						sim.step()
					var seen := sim.preview()
					var speed := float(sim.current()["launch_speed"])
					var launch_tick := sim.tick
					sim.launch()
					var ticks := OrbitFixtures.step_until(sim, func() -> bool: return sim.mode != OrbitSim.Mode.FLIGHT, 2000)
					ge(ticks, 0, "flight ends")
					var what := "capture" if sim.mode == OrbitSim.Mode.ORBIT else ("asteroid" if sim.death_reason == "asteroid" else "lost")
					eq(what, str(seen["type"]), "seed %d start %d k %d: the flight ends the way the preview said" % [seed_value, start, k])
					if what == "capture":
						eq(sim.planet_i, int(seen["planet"]), "and at the planet the preview pointed to")
					var landed: Vector2 = (seen["at"] as Vector2)
					var actual: Vector2 = sim.events[sim.events.size() - 1]["pos"] if what != "capture" else _capture_pos(sim)
					lt(actual.distance_to(landed), 0.01, "the end point matches the preview line (%.3f px off)" % actual.distance_to(landed))
					near(float(sim.tick - launch_tick), ceil(float(seen["dist"]) / (speed * OrbitSim.DT)), 1.0, "and so does the flight time")
					outcomes[what] = int(outcomes.get(what, 0)) + 1
					compared += 1
	eq(compared, 576, "576 launches compared")
	gt(float(outcomes.get("capture", 0)), 60.0, "captures were covered (%s)" % str(outcomes))
	gt(float(outcomes.get("lost", 0)), 60.0, "and so were misses")


func _capture_pos(sim: OrbitSim) -> Vector2:
	for i in range(sim.events.size() - 1, -1, -1):
		if str(sim.events[i]["type"]) == "capture":
			return sim.events[i]["at"]
	return Vector2.INF


func test_t04_cast_agrees_with_brute_force_marching() -> void:
	var t := OrbitFixtures.tuning()
	var hopper_r := float(t["hopper_radius"])
	var rescue_r := float(t["rescue_radius"])
	var kinds := {}
	var g := GameData.make_galaxy(5, "map_reach", false)
	for n in [3, 8, 12, 19, 27]:
		var p := g.planet(n)
		var near_planets := g.window(n - 3, n + 6)
		for k in 36:
			for dir in [1, -1]:
				var st := GalaxyGen.tangent_at(p, TAU * float(k) / 36.0, dir, float(p["orbit_r"]))
				var fast := GalaxyGen.cast(st[0], st[1], p, near_planets, hopper_r, rescue_r, float(t["lost_x"]))
				var slow := OrbitFixtures.march(st[0], st[1], p, near_planets, hopper_r, rescue_r, float(t["lost_x"]))
				kinds[fast["type"]] = int(kinds.get(fast["type"], 0)) + 1
				# a ray that only grazes a circle by less than the marching step may be missed by the march
				if str(fast["type"]) != str(slow["type"]) or int(fast["planet"]) != int(slow["planet"]):
					var graze := _is_graze(st[0], st[1], p, near_planets, hopper_r)
					ok(graze, "planet %d angle %d dir %d: cast says %s, marching says %s" % [n, k, dir, fast["type"], slow["type"]])
				else:
					near(float(fast["dist"]), float(slow["dist"]), 0.6, "planet %d angle %d: same distance to the first contact" % [n, k])
	gt(float(kinds.get("asteroid", 0)), 2.0, "asteroid hits were covered (%s)" % str(kinds))


## True if the ray passes within 0.3 px of the edge of some circle (a tangent graze).
func _is_graze(from: Vector2, dir: Vector2, source: Dictionary, planets: Array, hopper_r: float) -> bool:
	for planet in planets:
		var circles: Array = []
		if int(planet["i"]) != int(source["i"]):
			circles.append([planet["pos"], float(planet["capture_r"])])
		for rock in planet["asteroids"]:
			circles.append([rock["pos"], float(rock["r"]) + hopper_r])
		for c in circles:
			var m: Vector2 = (c[0] as Vector2) - from
			var closest := absf(m.x * dir.y - m.y * dir.x)
			if m.dot(dir) > 0.0 and absf(closest - float(c[1])) < 0.3:
				return true
	return false


func test_t05_restarting_clears_gravity_state() -> void:
	var t := OrbitFixtures.tuning()
	var g := GameData.make_galaxy(3, "map_spiral", false)
	var sim := OrbitSim.new(t, g, 0)
	var bot := HopAutopilot.new(sim)
	for i in 1500:
		bot.act()
		sim.step()
	gt(float(sim.hops), 3.0, "the first run got somewhere")
	sim.press()
	ok(OrbitFixtures.launch_into_the_void(sim), "then flies off into nothing")
	OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE or sim.dead, 600)
	# a restart is a new session on a new galaxy object: nothing may leak across
	var g2 := GameData.make_galaxy(3, "map_spiral", false)
	var fresh := OrbitSim.new(t, g2, 0)
	eq(fresh.mode, OrbitSim.Mode.ORBIT, "restart: orbiting")
	eq(fresh.planet_i, 0, "restart: round the first planet")
	near(fresh.radius, float(fresh.current()["orbit_r"]), 0.0001, "restart: on the orbit (no leftover snap)")
	eq(fresh.radius_vel, 0.0, "restart: no radial speed")
	eq(fresh.vel, Vector2.ZERO, "restart: no flight velocity")
	eq(fresh.laps, 0.0, "restart: lap counter at zero")
	ok(fresh.plan.is_empty(), "restart: no flight plan")
	eq(fresh.fuel, int(t["start_fuel"]), "restart: starting fuel")
	eq(fresh.hops + fresh.score + fresh.streak + fresh.rescues + fresh.captures + fresh.launches, 0, "restart: all counters at zero")
	eq(fresh.visited.size(), 1, "restart: only the first planet is visited")
	no(fresh.holding or fresh.armed, "restart: no held touch")
	no(fresh.dead, "restart: alive")
	ok(fresh.events.is_empty(), "restart: no stale events")
	eq(g2.planet(4)["pos"], GameData.make_galaxy(3, "map_spiral", false).planet(4)["pos"], "restart: the same seed lays out the same galaxy")
	# place_on() (used for resume) resets the orbit as well
	sim.place_on(sim.planet_i)
	near(sim.radius, float(sim.current()["orbit_r"]), 0.0001, "place_on: settled orbit")
	eq(sim.mode, OrbitSim.Mode.ORBIT, "place_on: orbiting")
	ok(sim.plan.is_empty() and not sim.holding, "place_on: no flight plan, no held touch")


func test_capture_snaps_elastically_onto_the_orbit() -> void:
	var g := OrbitFixtures.ladder(2)
	var sim := OrbitFixtures.sim_on(g)
	ok(OrbitFixtures.hop_to(sim, 1), "arrives")
	var p := sim.current()
	near(sim.radius, float(p["capture_r"]), 0.01, "arrives at the edge of the gravity field")
	var lowest := sim.radius
	var floor_r := float(p["r"]) + float(sim.t["hopper_radius"])
	for i in 120:
		sim.step()
		lowest = minf(lowest, sim.radius)
		gt(sim.radius, floor_r, "never touches the surface (tick %d)" % i)
	lt(lowest, float(p["orbit_r"]) - 1.0, "the snap overshoots inside the orbit (elastic)")
	near(sim.radius, float(p["orbit_r"]), 0.5, "and has settled on the orbit within two seconds")


func test_capture_direction_follows_the_side_of_approach() -> void:
	# pass the target on its left, then on its right: the orbit turns opposite ways
	var dirs: Array[int] = []
	for x in [70.0, -70.0]:
		var g := OrbitFixtures.chain([["mossball", 0, 0], ["mossball", x, -240]])
		var sim := OrbitFixtures.sim_on(g)
		sim.angle = 0.0 if x > 0.0 else PI  # at the side of the planet, about to fly straight up
		sim.dir = -1 if x > 0.0 else 1
		sim._sync_pos()
		sim.launch()
		near(sim.flight_dir.x, 0.0, 0.001, "flying straight up")
		lt(sim.flight_dir.y, 0.0, "upwards")
		OrbitFixtures.step_until(sim, func() -> bool: return sim.mode != OrbitSim.Mode.FLIGHT, 600)
		eq(sim.planet_i, 1, "captured by the planet beside the flight path")
		dirs.append(sim.dir)
		var before := sim.angle
		sim.step()
		gt(wrapf(sim.angle - before, -PI, PI) * float(sim.dir), 0.0, "and the hopper keeps moving the way it was going")
	ne(dirs[0], dirs[1], "approaching on opposite sides gives opposite orbits")


func test_orbit_does_not_drift_over_a_long_time() -> void:
	var g := OrbitFixtures.chain([["ember", 0, 0]])
	var sim := OrbitFixtures.sim_on(g)
	var p := sim.current()
	for i in 60 * 60 * 10:  # ten minutes of circling
		sim.step()
	near(sim.radius, float(p["orbit_r"]), 0.0001, "radius is unchanged after ten minutes")
	near(sim.pos.distance_to(p["pos"]), float(p["orbit_r"]), 0.001, "position is still on the orbit")
	near(sim.laps, 600.0 / float(p["lap"]), 0.05, "lap count matches the planet's lap time")
	ok(sim.angle >= -PI and sim.angle <= PI, "the angle stays wrapped")


func test_missing_everything_uses_fuel_then_ends_the_run() -> void:
	var t := OrbitFixtures.tuning()
	var g := OrbitFixtures.ladder(2)
	var sim := OrbitFixtures.sim_on(g)
	sim.streak = 4
	eq(sim.fuel, int(t["start_fuel"]), "starts with the tuned fuel")
	ok(OrbitFixtures.launch_into_the_void(sim), "launch at nothing")
	ge(OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE, 600), 0, "drifting away triggers the rescue jets")
	var at_radius := absf(sim.pos.distance_to(sim.current()["pos"]) - float(t["rescue_radius"])) < 0.01
	var at_edge := absf(absf(sim.pos.x) - float(t["lost_x"])) < 0.01
	ok(at_radius or at_edge, "exactly at the rescue radius or the edge of the corridor (%s)" % sim.pos)
	eq(sim.fuel, int(t["start_fuel"]) - 1, "a rescue costs one fuel cell")
	eq(sim.streak, 0, "and the streak")
	no(sim.dead, "but not the run")
	ge(OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 600), 0, "the hopper is reeled back into orbit")
	eq(sim.planet_i, 0, "round the planet it left")
	eq(sim.rescues, 1, "one rescue")
	eq(sim.hops, 0, "no hop for that")
	while sim.fuel > 0:
		OrbitFixtures.launch_into_the_void(sim)
		OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT or sim.dead, 900)
	no(sim.dead, "still alive with an empty tank")
	ok(OrbitFixtures.launch_into_the_void(sim), "one more wild launch")
	ge(OrbitFixtures.step_until(sim, func() -> bool: return sim.dead, 600), 0, "with no fuel the run ends")
	eq(sim.death_reason, "lost", "reason: lost in space")
	eq(sim.game_overs, 1, "exactly one game over")
	eq(OrbitFixtures.count_events(sim, "die"), 1, "one die event")
	var tick := sim.tick
	sim.step()
	sim.launch()
	eq(sim.tick, tick, "a finished run no longer advances")
	eq(sim.game_overs, 1, "and cannot end twice")


func test_a_miss_is_called_at_the_corridor_edge_or_the_rescue_radius() -> void:
	var t := OrbitFixtures.tuning()
	var g := OrbitFixtures.chain([["mossball", 0, 0]])
	var sideways := 0
	var lengthways := 0
	for k in 72:
		var sim := OrbitFixtures.sim_on(g)
		sim.fuel = 1
		for i in k * 3:
			sim.step()
		var seen := sim.preview()
		eq(str(seen["type"]), "lost", "nothing to hit: every launch is a miss")
		sim.launch()
		var ticks := OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE, 600)
		ge(ticks, 0, "the miss is called")
		le(float(ticks) * OrbitSim.DT, float(t["rescue_radius"]) / float(sim.current()["launch_speed"]) + 0.05, "never later than the rescue radius allows")
		if absf(absf(sim.pos.x) - float(t["lost_x"])) < 0.01:
			sideways += 1
			lt(sim.pos.distance_to(sim.current()["pos"]), float(t["rescue_radius"]), "a sideways miss is called early, at the corridor edge")
		else:
			lengthways += 1
			near(sim.pos.distance_to(sim.current()["pos"]), float(t["rescue_radius"]), 0.01, "otherwise at the rescue radius")
	gt(float(sideways), 20.0, "sideways misses were covered (%d)" % sideways)
	gt(float(lengthways), 5.0, "and misses along the corridor (%d)" % lengthways)
	# no planet's gravity field reaches the corridor edge, so the early call never robs a capture
	gt(float(t["lost_x"]), float(t["corridor_half_width"]) + float(t["sizes"]["large"]) + float(t["ring_orbit_gap"]) + float(t["gravity"]["strong"]["capture_extra"]), "the corridor edge lies beyond every gravity field")


func test_practice_rescues_are_free() -> void:
	var g := OrbitFixtures.ladder(2)
	var sim := OrbitFixtures.sim_on(g)
	sim.free_rescues = true
	sim.fuel = 0
	for attempt in 3:
		ok(OrbitFixtures.launch_into_the_void(sim), "wild launch %d" % attempt)
		ge(OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT or sim.dead, 900), 0, "comes back")
		no(sim.dead, "practice never ends in a game over")
	eq(sim.fuel, 0, "and never charges fuel")
	eq(sim.rescues, 3, "three free rescues")


func test_asteroids_end_the_run_even_with_fuel() -> void:
	var g := OrbitFixtures.chain([["mossball", 0, 0], ["mossball", 0, -260]], {1: [Vector2(58, -120)]})
	var sim := OrbitFixtures.sim_on(g)
	sim.fuel = 3
	var launched := false
	for i in 2000:
		if str(sim.preview()["type"]) == "asteroid":
			launched = sim.launch()
			break
		sim.step()
	ok(launched, "found a launch that the preview marks as an asteroid hit")
	ge(OrbitFixtures.step_until(sim, func() -> bool: return sim.dead, 600), 0, "flying into the asteroid ends the run")
	eq(sim.death_reason, "asteroid", "reason: asteroid")
	eq(sim.fuel, 3, "fuel cannot save you from a collision")
	var rock: Vector2 = g.planet(1)["asteroids"][0]["pos"]
	near(sim.pos.distance_to(rock), float(sim.t["asteroid_radius"]) + float(sim.t["hopper_radius"]), 0.01, "contact happens exactly at the drawn sizes")


func test_tap_hold_and_stray_touches() -> void:
	var g := OrbitFixtures.ladder(3)
	var sim := OrbitFixtures.sim_on(g)
	# a quick tap launches at once, "on instinct"
	sim.press()
	sim.release()
	eq(sim.mode, OrbitSim.Mode.FLIGHT, "tap = launch")
	ok(sim.launch_instinct, "a quick tap counts as an instinct launch")
	eq(sim.launches, 1, "one launch")
	# rapid double tap: the second tap lands mid-flight and must do nothing
	sim.press()
	sim.release()
	sim.step()
	sim.press()
	eq(sim.launches, 1, "tapping in flight does not launch again")
	no(sim.armed, "a touch that began in flight is not armed")
	OrbitFixtures.step_until(sim, func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT or sim.dead, 900)
	sim.release()  # the finger lifts after the hopper is back in orbit
	eq(sim.launches, 1, "and its release does not launch either")
	# holding shows the preview; releasing commits
	var held := OrbitFixtures.sim_on(g)
	held.press()
	no(held.previewing(), "no preview on the first instant of a touch")
	for i in held.preview_ticks():
		held.step()
	ok(held.previewing(), "holding for %d ticks shows the preview" % held.preview_ticks())
	eq(held.mode, OrbitSim.Mode.ORBIT, "holding does not launch")
	held.release()
	eq(held.mode, OrbitSim.Mode.FLIGHT, "release commits the launch")
	no(held.launch_instinct, "a previewed launch is not an instinct launch")
	no(held.previewing(), "the preview is gone in flight")


func test_swift_launches_build_a_streak_and_slow_ones_end_it() -> void:
	var t := OrbitFixtures.tuning()
	var g := OrbitFixtures.ladder(12)
	var sim := OrbitFixtures.sim_on(g)
	for n in range(1, 5):
		ok(OrbitFixtures.hop_to(sim, n), "hop %d" % n)
	eq(sim.streak, 4, "four hops inside one lap each: streak 4")
	eq(sim.multiplier(), 5, "multiplier is streak + 1")
	var before := sim.score
	ok(OrbitFixtures.hop_to(sim, 5), "a fifth swift hop")
	ge(sim.score - before, int(t["score"]["hop"]) * 6, "is worth six times the base hop")
	for i in int(float(sim.current()["lap"]) * 60.0 * 1.3):  # dawdle for more than a lap
		sim.step()
	eq(sim.swift_left(), 0.0, "the swift window has run out")
	ok(OrbitFixtures.hop_to(sim, 6), "a slow hop still counts")
	eq(sim.hops, 6, "as a hop")
	eq(sim.streak, 0, "but ends the streak")
	eq(sim.best_streak, 5, "best streak is remembered")
	for n in range(7, 12):
		OrbitFixtures.hop_to(sim, n)
	sim.streak = 40
	eq(sim.multiplier(), 1 + int(t["streak_cap"]), "the multiplier is capped")


func test_ring_planet_tops_up_fuel_once() -> void:
	var t := OrbitFixtures.tuning()
	var g := OrbitFixtures.chain([["mossball", 0, 0], ["halo", 0, -260], ["mossball", 0, -520]])
	var sim := OrbitFixtures.sim_on(g)
	sim.fuel = 0
	ok(OrbitFixtures.hop_to(sim, 1), "reach the ring planet")
	eq(sim.fuel, 1, "it gives one fuel cell")
	near(sim.current()["orbit_r"], float(sim.current()["r"]) + float(t["ring_orbit_gap"]), 0.001, "and its orbit rides the ring, further out")
	ok(OrbitFixtures.hop_to(sim, 0), "go back")
	ok(OrbitFixtures.hop_to(sim, 1), "and return to the ring planet")
	eq(sim.fuel, 1, "no second fuel cell from the same planet")
	var full := OrbitFixtures.sim_on(g)
	full.fuel = int(t["max_fuel"])
	OrbitFixtures.hop_to(full, 1)
	eq(full.fuel, int(t["max_fuel"]), "the tank never overfills")


func test_discoveries_are_counted_once_per_kind() -> void:
	var t := OrbitFixtures.tuning()
	var g := OrbitFixtures.chain([["mossball", 0, 0], ["sorbet", 0, -260], ["sorbet", 0, -540], ["pebble", 0, -800]])
	var sim := OrbitSim.new(t, g, 0, ["pebble"])
	sim.pruning = false
	eq(sim.new_kinds, ["mossball"] as Array[String], "the home planet goes in the book (without a bonus)")
	eq(sim.stardust, 0, "no stardust for standing still")
	var s0 := sim.score
	ok(OrbitFixtures.hop_to(sim, 1), "first sorbet giant")
	ge(sim.score - s0, int(t["score"]["discovery"]), "a first-ever kind pays the discovery bonus")
	eq(sim.stardust, int(t["stardust_per_hop"]) + int(t["stardust_per_discovery"]), "and discovery stardust")
	var s1 := sim.score
	ok(OrbitFixtures.hop_to(sim, 2), "second sorbet giant")
	lt(sim.score - s1, int(t["score"]["discovery"]), "the same kind again is not a discovery")
	ok(OrbitFixtures.hop_to(sim, 3), "a pebble moon")
	eq(sim.new_kinds, ["mossball", "sorbet"] as Array[String], "a kind already in the book is not new")
	eq(int(sim.kind_counts["sorbet"]), 2, "visits are counted per kind")
	eq(sim.stardust, 3 * int(t["stardust_per_hop"]) + int(t["stardust_per_discovery"]), "stardust adds up exactly")


func test_same_seed_and_inputs_give_identical_runs() -> void:
	var results: Array[String] = []
	for attempt in 2:
		var sim := OrbitSim.new(OrbitFixtures.tuning(), GameData.make_galaxy(11, "map_reach", false), 0)
		var bot := HopAutopilot.new(sim)
		for i in 6000:
			if sim.dead:
				break
			bot.act()
			sim.step()
		results.append("%s|%d|%d|%d|%d|%.3f" % [sim.pos, sim.score, sim.hops, sim.fuel, sim.planet_i, sim.distance])
	eq(results[0], results[1], "replaying a seed reproduces the run exactly")


func test_frame_rate_independence_30_vs_60_fps() -> void:
	var outcomes: Array[String] = []
	for fps in [30, 60, 120, 47]:
		var sim := OrbitSim.new(OrbitFixtures.tuning(), GameData.make_galaxy(4, "map_spiral", false), 0)
		var bot := HopAutopilot.new(sim)
		var clock := SimClock.new()
		var ticks := 0
		for frame in int(14.0 * fps):
			for step_i in clock.advance(1.0 / float(fps)):
				if ticks < 800:
					bot.act()
					sim.step()
					ticks += 1
		eq(ticks, 800, "%d fps reaches 800 simulation ticks within 14 s" % fps)
		outcomes.append("%s|%d|%d" % [sim.pos, sim.score, sim.hops])
	for i in range(1, outcomes.size()):
		eq(outcomes[i], outcomes[0], "the run is identical whatever the frame rate")


func test_random_input_stress_keeps_every_invariant() -> void:
	var t := OrbitFixtures.tuning()
	var rng := RandomNumberGenerator.new()
	var total_ticks := 0
	var runs := 0
	var deaths := {}
	var deepest := 0
	var seed_value := 0
	while total_ticks < 40000 and runs < 300:
		seed_value += 1
		runs += 1
		rng.seed = seed_value * 104729
		var g := GameData.make_galaxy(1 + seed_value % 40, "map_spiral" if seed_value % 2 == 0 else "map_reach", seed_value % 6 == 0)
		var sim := OrbitSim.new(t, g, 0)
		sim.free_rescues = seed_value % 6 == 0
		var bot := HopAutopilot.new(sim, rng.randi_range(0, 3))
		var chaos_levels: Array[float] = [0.002, 0.01, 0.05, 0.3]
		var chaos: float = chaos_levels[seed_value % 4]
		var last_score := 0
		for i in 3600:
			if sim.dead:
				break
			var roll := rng.randf()
			if roll >= chaos:
				bot.act()
			elif roll < chaos * 0.5:
				sim.press()
			else:
				sim.release()
			sim.step()
			total_ticks += 1
			if not (is_finite(sim.pos.x) and is_finite(sim.pos.y) and is_finite(sim.radius) and is_finite(sim.angle)):
				fail("seed %d tick %d: non-finite state" % [seed_value, i])
				break
			if sim.score < last_score:
				fail("seed %d tick %d: score went down" % [seed_value, i])
				break
			last_score = sim.score
			var p := sim.current()
			if sim.mode == OrbitSim.Mode.ORBIT and (sim.radius < float(p["r"]) + float(t["hopper_radius"]) or sim.radius > float(p["capture_r"]) + 0.01):
				fail("seed %d tick %d: orbit radius %.2f is outside the gravity field" % [seed_value, i, sim.radius])
				break
			if sim.pos.distance_to(p["pos"]) > float(t["rescue_radius"]) + 0.5:
				fail("seed %d tick %d: beyond the rescue radius without being rescued" % [seed_value, i])
				break
			if sim.fuel < 0 or sim.fuel > int(t["max_fuel"]) or sim.hops > sim.captures or sim.streak < 0:
				fail("seed %d tick %d: counters out of range" % [seed_value, i])
				break
		deepest = maxi(deepest, sim.hops)
		if sim.dead:
			deaths[sim.death_reason] = int(deaths.get(sim.death_reason, 0)) + 1
			if sim.game_overs != 1 or sim.death_reason.is_empty():
				fail("seed %d: bad death state" % seed_value)
		if sim.events.size() > OrbitSim.MAX_EVENTS:
			fail("seed %d: event queue grew past its cap" % seed_value)
		if g.window_size() > 16:
			fail("seed %d: galaxy window grew to %d planets" % [seed_value, g.window_size()])
		if sim.visited.size() > 16:
			fail("seed %d: visited set grew to %d" % [seed_value, sim.visited.size()])
	ge(float(total_ticks), 40000.0, "stress simulated %d ticks over %d runs" % [total_ticks, runs])
	gt(float(deaths.get("lost", 0)), 3.0, "random play gets lost often enough to exercise that path (%s)" % str(deaths))
	gt(float(deepest), 25.0, "and some runs get deep into the galaxy (most hops %d)" % deepest)

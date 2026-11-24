extends TestCase
## The generated galaxy: reachability (blueprint T06), launch content, seeds.


func test_t06_every_generated_hop_is_reachable() -> void:
	var t := OrbitFixtures.tuning()
	var min_ticks := int(t["min_window_ticks"])
	var hops := 0
	var tightest := 9999
	for map_id in ["map_spiral", "map_reach"]:
		for seed_value in [1, 6, 13, 22, 31, 40]:
			var g := GameData.make_galaxy(seed_value, map_id, false)
			for n in range(1, 71):
				var a := g.planet(n - 1)
				var b := g.planet(n)
				var near_planets := g.window(n - 4, n + 4)  # everything that could get in the way
				for dir in [1, -1]:
					var w := g.hop_window(a, b, dir, near_planets)
					tightest = mini(tightest, w)
					if w < min_ticks:
						fail("%s seed %d hop %d->%d dir %d: launch window is only %d ticks" % [map_id, seed_value, n - 1, n, dir, w])
				hops += 1
	eq(hops, 840, "840 hops checked from both orbit directions")
	ge(tightest, min_ticks, "the tightest launch window is %d ticks (%d ms)" % [tightest, int(tightest * 1000.0 / 60.0)])


func test_t06_practice_route_is_reachable_and_generous() -> void:
	var t := OrbitFixtures.tuning()
	var g := GameData.make_galaxy(3, "map_spiral", true)
	eq(g.practice_count, 6, "the practice route is the fixed 6-planet challenge")
	var tightest := 9999
	for n in range(1, 6):
		for dir in [1, -1]:
			tightest = mini(tightest, g.hop_window(g.planet(n - 1), g.planet(n), dir, g.window(0, 7)))
		ok((g.planet(n)["asteroids"] as Array).is_empty(), "no asteroids on the practice route (planet %d)" % n)
	ge(tightest, 18, "practice windows are at least 0.3 s (tightest %d ticks)" % tightest)
	for seed_value in [1, 2, 3]:
		var other := GameData.make_galaxy(seed_value, "map_reach", true)
		for n in 6:
			eq(other.planet(n)["pos"], g.planet(n)["pos"], "the practice route is the same for every seed (planet %d)" % n)
	# and it joins on to a normal galaxy
	for n in range(6, 20):
		for dir in [1, -1]:
			ge(g.hop_window(g.planet(n - 1), g.planet(n), dir, g.window(n - 4, n + 4)), int(t["min_window_ticks"]), "hop %d after practice is reachable" % n)


func test_the_reference_player_crosses_every_sampled_galaxy() -> void:
	var t := OrbitFixtures.tuning()
	var flown := 0
	for map_id in ["map_spiral", "map_reach"]:
		for seed_value in [2, 11, 19, 28, 37]:
			var sim := OrbitSim.new(t, GameData.make_galaxy(seed_value, map_id, false), 0)
			var bot := HopAutopilot.new(sim)
			for i in 200000:
				if sim.dead or sim.hops >= 150:
					break
				bot.act()
				sim.step()
			no(sim.dead, "%s seed %d: never hits an asteroid or gets lost" % [map_id, seed_value])
			eq(sim.rescues, 0, "%s seed %d: never needs a rescue" % [map_id, seed_value])
			eq(sim.hops, 150, "%s seed %d: 150 hops" % [map_id, seed_value])
			flown += sim.hops
	eq(flown, 1500, "1,500 hops flown")


func test_layout_rules_hold() -> void:
	var t := OrbitFixtures.tuning()
	var corridor := float(t["corridor_half_width"])
	for map_id in ["map_spiral", "map_reach"]:
		for seed_value in [3, 14, 25]:
			var g := GameData.make_galaxy(seed_value, map_id, false)
			for n in range(0, 90):
				var p := g.planet(n)
				le(absf((p["pos"] as Vector2).x), corridor + 0.01, "planet %d stays inside the corridor" % n)
				if n > 0:
					var prev := g.planet(n - 1)
					lt((p["pos"] as Vector2).y, (prev["pos"] as Vector2).y, "planet %d is further up than the one before" % n)
					ge((p["pos"] as Vector2).distance_to(prev["pos"]), float(p["capture_r"]) + float(prev["capture_r"]) + float(t["zone_margin"]) - 0.01, "gravity fields %d and %d do not touch" % [n - 1, n])
					for rock in p["asteroids"]:
						gt((rock["pos"] as Vector2).distance_to(p["pos"]), float(p["capture_r"]) + float(rock["r"]), "an asteroid is never inside the gravity field it guards (planet %d)" % n)
						gt((rock["pos"] as Vector2).distance_to(prev["pos"]), float(prev["capture_r"]) + float(rock["r"]), "nor inside the field you launch from (planet %d)" % n)
				if n > 1:
					var before := g.planet(n - 2)
					ge((p["pos"] as Vector2).distance_to(before["pos"]), float(p["capture_r"]) + float(before["capture_r"]) + float(t["zone_margin"]) - 0.01, "gravity fields %d and %d do not touch" % [n - 2, n])
				gt(float(p["capture_r"]), float(p["orbit_r"]), "the gravity field reaches beyond the orbit")
				gt(float(p["orbit_r"]), float(p["r"]) + float(t["hopper_radius"]), "the orbit clears the surface")


func test_launch_content_is_all_present() -> void:
	var kinds := GameData.kinds()
	eq(kinds.size(), 10, "10 discovery labels")
	var sizes := {}
	var gravities := {}
	var rings := 0
	var names := {}
	var chimes := {}
	for k in kinds:
		sizes[k["size"]] = true
		gravities[k["gravity"]] = true
		names[k["name"]] = true
		chimes[int(k["chime"])] = true
		if bool(k.get("ring", false)):
			rings += 1
		gt(float(str(k["text"]).length()), 10.0, "%s has an encyclopedia entry" % k["id"])
	eq(sizes.size(), 3, "3 planet sizes")
	eq(gravities.size(), 2, "2 gravity strengths")
	eq(rings, 1, "1 special ring planet")
	eq(names.size(), 10, "every kind has its own name")
	eq(chimes.size(), 10, "every kind has its own chime")
	# all ten kinds, and asteroids, really turn up in play on both star maps
	for map_id in ["map_spiral", "map_reach"]:
		var seen := {}
		var rocks := 0
		for seed_value in [1, 2, 3, 4]:
			var g := GameData.make_galaxy(seed_value, map_id, false)
			for n in 120:
				seen[g.planet(n)["kind"]] = true
				rocks += (g.planet(n)["asteroids"] as Array).size()
		eq(seen.size(), 10, "%s: all ten kinds appear within 120 hops" % map_id)
		gt(float(rocks), 20.0, "%s: asteroids appear (%d)" % [map_id, rocks])
	eq((GameData.planets["sectors"] as Array).size(), 2, "2 star maps")
	eq((GameData.catalog["suits"] as Array).size(), 3, "3 astronaut suits")
	eq((GameData.catalog["trails"] as Array).size(), 3, "3 ship trails")


func test_ring_planets_come_round_on_schedule() -> void:
	for seed_value in [1, 5, 9, 16]:
		var g := GameData.make_galaxy(seed_value, "map_spiral", false)
		var last := 0
		var rings := 0
		for n in range(1, 100):
			if bool(g.planet(n)["ring"]):
				le(n - last, 24, "seed %d: never more than two ring periods without fuel (gap %d)" % [seed_value, n - last])
				last = n
				rings += 1
		ge(rings, 6, "seed %d: at least 6 ring planets in 100 hops (%d)" % [seed_value, rings])


func test_same_seed_builds_the_same_galaxy_and_odd_seeds_are_safe() -> void:
	var a := GameData.make_galaxy(7, "map_reach", false)
	var b := GameData.make_galaxy(7, "map_reach", false)
	b.planet(60)  # ask in a different order
	for n in [60, 3, 41, 0, 17]:
		eq(a.planet(n)["pos"], b.planet(n)["pos"], "planet %d: same place" % n)
		eq(a.planet(n)["kind"], b.planet(n)["kind"], "planet %d: same kind" % n)
		eq((a.planet(n)["asteroids"] as Array).size(), (b.planet(n)["asteroids"] as Array).size(), "planet %d: same asteroids" % n)
	var other := GameData.make_galaxy(8, "map_reach", false)
	var differs := false
	for n in range(1, 20):
		differs = differs or other.planet(n)["pos"] != a.planet(n)["pos"]
	ok(differs, "a different seed gives a different galaxy")
	# highest-risk edge case: invalid procedural seeds must still build a valid, fair galaxy
	var t := OrbitFixtures.tuning()
	for bad_seed in [0, -1, -987654321, 2147483647, 9007199254740993, -9223372036854775807]:
		var g := GameData.make_galaxy(bad_seed, "map_spiral", false)
		for n in range(1, 30):
			var p := g.planet(n)
			ok(is_finite((p["pos"] as Vector2).x) and is_finite((p["pos"] as Vector2).y), "seed %d planet %d: finite position" % [bad_seed, n])
			for dir in [1, -1]:
				ge(g.hop_window(g.planet(n - 1), p, dir, g.window(n - 4, n + 4)), int(t["min_window_ticks"]), "seed %d hop %d: reachable" % [bad_seed, n])
	var unknown_map := GameData.make_galaxy(4, "map_does_not_exist", false)
	eq(str(unknown_map.sector["id"]), "map_spiral", "an unknown star map falls back to the first one")


func test_memory_stays_bounded_on_very_long_runs() -> void:
	var sim := OrbitSim.new(OrbitFixtures.tuning(), GameData.make_galaxy(12, "map_spiral", false), 0)
	var bot := HopAutopilot.new(sim)
	for i in 400000:
		if sim.dead or sim.hops >= 400:
			break
		bot.act()
		sim.step()
	eq(sim.hops, 400, "400 hops flown")
	le(sim.galaxy.window_size(), 14, "only a window of planets is kept (%d)" % sim.galaxy.window_size())
	le(sim.visited.size(), 14, "the visited set is pruned with it (%d)" % sim.visited.size())
	le(sim.events.size(), OrbitSim.MAX_EVENTS, "the event queue is capped")

extends SceneTree
## Fairness sweep: checks every hop of every pooled galaxy on both star maps,
## from both orbit directions, and plays each galaxy with the reference
## auto-player. A full sweep is written to docs/galaxy_report.txt. Exit status
## is non-zero if any hop has too small a launch window or the auto-player
## fails anywhere.
##   godot --headless --path . --script res://tools/galaxy_report.gd -- --hops=120


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	GameData.load_all()
	var t := GameData.tuning
	var hops := 120
	var seeds := int(t["seed_pool"])
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hops="):
			hops = int(a.trim_prefix("--hops="))
		elif a.begins_with("--seeds="):
			seeds = int(a.trim_prefix("--seeds="))
	var min_ticks := int(t["min_window_ticks"])
	var t0 := Time.get_ticks_msec()
	var problems: PackedStringArray = []
	var lines: PackedStringArray = [
		"Orbit Hopper - galaxy fairness sweep",
		"%s, %s" % [Engine.get_version_info()["string"], Time.get_datetime_string_from_system(true)],
		"Minimum accepted launch window: %d ticks (%d ms). Each hop is checked from both orbit directions." % [min_ticks, int(min_ticks * 1000.0 / 60.0)],
		"",
	]
	var total_hops := 0
	var tightest := 9999
	var widest := 0
	var sum_window := 0
	var rocks := 0
	var kinds := {}
	var gen_ms := 0
	var pilot_hops := 0
	var pilot_fail := 0
	for sector in GameData.planets["sectors"]:
		for seed_value in range(1, seeds + 1):
			var g := GameData.make_galaxy(seed_value, str(sector["id"]), false)
			var g0 := Time.get_ticks_msec()
			g.planet(hops + 4)
			gen_ms += Time.get_ticks_msec() - g0
			var worst := 9999
			for n in range(1, hops + 1):
				var a := g.planet(n - 1)
				var b := g.planet(n)
				var near := g.window(n - 4, n + 4)
				for dir in [1, -1]:
					var w := g.hop_window(a, b, dir, near)
					worst = mini(worst, w)
					widest = maxi(widest, w)
					sum_window += w
					if w < min_ticks:
						problems.append("%s seed %d hop %d->%d (%s to %s) dir %d: window %d ticks" % [sector["id"], seed_value, n - 1, n, a["kind"], b["kind"], dir, w])
				total_hops += 1
				rocks += (b["asteroids"] as Array).size()
				kinds[b["kind"]] = int(kinds.get(b["kind"], 0)) + 1
				if absf((b["pos"] as Vector2).x) > float(t["corridor_half_width"]) + 0.01:
					problems.append("%s seed %d planet %d is outside the corridor" % [sector["id"], seed_value, n])
			tightest = mini(tightest, worst)
			# reference player: must never be lost or hit a rock
			var g2 := GameData.make_galaxy(seed_value, str(sector["id"]), false)
			var sim := OrbitSim.new(t, g2, 0)
			var bot := HopAutopilot.new(sim)
			for i in 400000:
				if sim.dead or sim.hops >= hops:
					break
				bot.act()
				sim.step()
			pilot_hops += sim.hops
			if sim.dead or sim.rescues > 0 or sim.hops < hops:
				pilot_fail += 1
				problems.append("%s seed %d: auto-player stopped at %d hops (dead %s, rescues %d)" % [sector["id"], seed_value, sim.hops, sim.death_reason, sim.rescues])
	for p in problems:
		lines.append(p)
	var kind_text: PackedStringArray = []
	for k in kinds:
		kind_text.append("%s %d" % [k, kinds[k]])
	lines.append("GALAXIES: %d hops checked across %d galaxies, %d problems, launch window %d to %d ticks (mean %.1f), %d asteroids" % [total_hops, seeds * (GameData.planets["sectors"] as Array).size(), problems.size(), tightest, widest, float(sum_window) / float(maxi(1, total_hops * 2)), rocks])
	lines.append("AUTO-PLAYER: %d hops flown, %d galaxies failed" % [pilot_hops, pilot_fail])
	lines.append("KINDS: %s" % ", ".join(kind_text))
	lines.append("generation %.2f ms per planet, sweep %d s" % [float(gen_ms) / float(maxi(1, total_hops)), (Time.get_ticks_msec() - t0) / 1000])
	for l in lines:
		print(l)
	if hops >= 120 and seeds >= int(t["seed_pool"]):  # only a full sweep replaces the stored report
		var f := FileAccess.open("res://docs/galaxy_report.txt", FileAccess.WRITE)
		if f != null:
			f.store_string("\n".join(lines) + "\n")
			f.close()
	quit(1 if not problems.is_empty() else 0)

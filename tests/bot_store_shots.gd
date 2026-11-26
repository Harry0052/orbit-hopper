extends Bot
## Captures the store-listing screenshots at full device resolution.
##   tools/run_bot.sh bot_store_shots.gd store/screenshots 430x932
## (430x932 has the same aspect ratio as the 1290x2796 output.)

const SIZE := Vector2i(1290, 2796)


func _fresh_window(sim: OrbitSim, ticks: int) -> bool:
	var p := sim.current()
	var step := float(p["omega"]) * OrbitSim.DT * float(sim.dir)
	for k in ticks + 1:
		var res := sim.outcome_at(sim.angle + step * float(k), sim.radius)
		if not (bool(res["fresh"]) and int(res["planet"]) == sim.planet_i + 1):
			return false
	return true


func run() -> void:
	var vp := App.viewport_size()
	var thumb := Vector2(vp.x * 0.5, vp.y * 0.88)
	await wait_state("HOME")
	await wait(2.4)
	await shot_hires("01_home", SIZE)

	await tap_node("PlayButton")
	await wait_screen("game")
	await tap_node("GoButton")
	var sim: OrbitSim = App.current.get("sim")
	await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT and _fresh_window(sim, 8), 20.0)
	await shot_hires("02_practice", SIZE)

	# finish practice with the auto-player, then keep playing
	App.current.set("autoplay", true)
	await wait_until(func() -> bool: return App.state == "PLAYING" or sim.dead, 60.0)
	await wait_until(func() -> bool: return (sim.hops >= 9 and sim.mode == OrbitSim.Mode.FLIGHT and sim.travelled > 40.0) or sim.dead, 90.0)
	await shot_hires("03_flight", SIZE)
	App.current.set("autoplay", false)
	await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 6.0)
	await wait(0.4)
	touch_down(thumb)  # hold: the trajectory preview
	await wait_until(func() -> bool: return sim.previewing() and _fresh_window(sim, 6), 20.0)
	await shot_hires("04_preview", SIZE)
	touch_up(thumb)
	App.current.set("autoplay", true)
	var found := sim.new_kinds.size()
	await wait_until(func() -> bool: return (sim.new_kinds.size() > found and sim.mode == OrbitSim.Mode.ORBIT) or sim.hops >= 40 or sim.dead, 120.0)
	await wait(0.2)
	await shot_hires("05_discovery", SIZE)
	expect(not sim.dead, "auto-player alive for the screenshots")

	# end the run: miss until the tank is empty
	App.current.set("autoplay", false)
	for attempt in 6:
		if sim.dead:
			break
		await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT and str(sim.preview()["type"]) == "lost" or sim.dead, 30.0)
		await tap(thumb, 0.03)
		await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE or sim.dead, 6.0)
		await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT or sim.dead, 6.0)
	await wait_screen("results", 12.0)
	await wait(1.0)
	await shot_hires("06_results", SIZE)

	await tap_node("HomeButton")
	await wait_screen("home")
	Save.data["stardust"] = maxi(int(Save.data["stardust"]), 75)
	await tap_node("BookButton")
	await wait_screen("book")
	await wait(0.8)
	await shot_hires("07_discoveries", SIZE)
	App.handle_back()
	await wait_screen("home")
	await tap_node("HangarButton")
	await wait_screen("hangar")
	await wait(0.8)
	await shot_hires("08_hangar", SIZE)

extends TestCase
## Boots the real main scene headless and walks the whole screen flow:
## BOOT -> HOME -> TUTORIAL -> PLAYING -> PAUSED -> PLAYING -> RESULTS -> PLAYING -> HOME.
## Checks that transitions are idempotent, pause really freezes the run,
## practice never ends in a game over, and a real game over reaches the result
## screen (and the bank) exactly once.


func _wait(cond: Callable, max_frames: int = 1800) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await tree.process_frame
	return bool(cond.call())


## Launches at the first moment the preview says the flight will miss everything.
func _launch_into_the_void(sim: OrbitSim) -> bool:
	return await _wait(func() -> bool:
		if sim.mode == OrbitSim.Mode.ORBIT and str(sim.preview()["type"]) == "lost":
			return sim.launch()
		return false, 1200)


func test_full_screen_flow_and_state_machine() -> void:
	Save.path_override = temp_path("flow")
	App.reset_for_tests()
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	add(main)
	ok(await _wait(func() -> bool: return App.state == "HOME" and not App.transitioning), "boots to HOME")
	eq(App.screen_name, "home", "home screen is showing")
	ok(App.state_log.has("BOOT>HOME"), "BOOT>HOME transition recorded")

	# settings persist
	Save.set_setting("reduced_motion", true)
	Save.set_setting("sfx", 0.25)
	ok(Save.flush(), "settings flushed to disk")
	var reread := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	reread.load_data()
	eq(bool(reread.data["settings"]["reduced_motion"]), true, "reduced-motion setting survives a reload")
	near(float(reread.data["settings"]["sfx"]), 0.25, 0.001, "volume setting survives a reload")
	Save.set_setting("reduced_motion", false)

	# first run: practice, where a miss is never a game over
	var navs := App.nav_count
	App.go("game", {})
	App.go("game", {})
	App.go("home")
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "game screen loaded")
	eq(App.nav_count, navs + 1, "repeated go() calls during a transition are ignored")
	eq(App.state, "TUTORIAL", "a first run starts in TUTORIAL")
	var sim: OrbitSim = App.current.get("sim")
	ok(sim != null and sim.mode == OrbitSim.Mode.ORBIT, "a live simulation is waiting in orbit")
	var before := sim.tick
	await frames(30)
	eq(sim.tick, before, "the run does not start under the onboarding card")
	ok(App.top_modal() != null, "the onboarding card is showing")
	App.top_modal().close("go")
	ok(await _wait(func() -> bool: return sim.tick > 20), "closing the card starts the run")
	ok(sim.free_rescues, "practice rescues are free")
	var fuel := sim.fuel
	ok(await _launch_into_the_void(sim), "a launch into empty space during practice...")
	ok(await _wait(func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE, 600), "...is caught by the rescue jets")
	ok(await _wait(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 300), "...and ends back in orbit")
	eq(sim.fuel, fuel, "without using fuel")
	eq(App.state, "TUTORIAL", "still TUTORIAL: no game over while learning")
	eq(int(Save.data["total_runs"]), 0, "nothing was banked")
	App.current.set("autoplay", true)
	ok(await _wait(func() -> bool: return App.state == "PLAYING", 3600), "finishing the practice route hands over to PLAYING")
	ok(bool(Save.data["tutorial_complete"]), "tutorial completion is recorded")
	no(sim.free_rescues, "rescues now cost fuel")
	ok(await _wait(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 600), "in orbit after the last practice hop")
	App.current.set("autoplay", false)

	# pause freezes the run; pausing twice shows one menu; resume continues
	App.pause()
	App.pause()
	eq(App.state, "PAUSED", "pause() enters PAUSED")
	eq(App.modal_count(), 1, "pausing twice opens only one pause menu")
	ok(tree.paused, "the scene tree is paused")
	var frozen := sim.tick
	var frozen_angle := sim.angle
	await frames(40)
	eq(sim.tick, frozen, "no simulation ticks while paused")
	eq(sim.angle, frozen_angle, "the orbit does not turn while paused")
	App.resume()
	App.resume()
	ok(await _wait(func() -> bool: return App.state == "PLAYING" and not tree.paused), "resume() returns to PLAYING")
	ok(await _wait(func() -> bool: return sim.tick > frozen), "the simulation runs again")

	# back button: pause, then resume
	App.handle_back()
	eq(App.state, "PAUSED", "back pauses during play")
	App.handle_back()
	ok(await _wait(func() -> bool: return App.state == "PLAYING"), "back again resumes")

	# backgrounding the app pauses and saves
	App.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	eq(App.state, "PAUSED", "app-pause notification pauses the run")
	App.resume()
	await _wait(func() -> bool: return App.state == "PLAYING")

	# game over: exactly one trip to the result screen, reward banked once
	sim.fuel = 0
	var dust := sim.stardust
	var found := sim.new_kinds.size()
	ok(await _launch_into_the_void(sim), "a miss with an empty tank...")
	ok(await _wait(func() -> bool: return sim.dead, 600), "...ends the run")
	eq(sim.death_reason, "lost", "reason: lost in space")
	ok(await _wait(func() -> bool: return App.screen_name == "results" and not App.transitioning, 600), "the result screen appears")
	eq(App.state, "RESULTS", "state is RESULTS")
	eq(App.state_log.count("PLAYING>RESULTS"), 1, "exactly one PLAYING>RESULTS transition")
	eq(sim.game_overs, 1, "exactly one game over")
	eq(int(Save.data["total_runs"]), 1, "the run was banked once")
	var on_disk := SaveStore.new(Save.path_override, Save.store.defaults, Progress.SAVE_VERSION)
	on_disk.load_data()
	eq(int(on_disk.data["total_runs"]), 1, "and the finished run is already in the save file on disk: closing the app on the result screen loses nothing")
	eq(int(Save.data["stardust"]), dust, "stardust was banked exactly once")
	eq((Save.data["discovered"] as Array).size(), found, "discoveries went into the book")
	no(bool(Save.data["session"]["active"]), "no session is left open after a finished run")

	# retry: a clean new run, no practice this time (T05 in the real scene)
	App.go("game", {})
	ok(await _wait(func() -> bool: return App.screen_name == "game" and not App.transitioning), "retry loads the game")
	var sim2: OrbitSim = App.current.get("sim")
	ok(sim2 != sim, "retry creates a new simulation")
	eq(sim2.mode, OrbitSim.Mode.ORBIT, "retry: orbiting")
	near(sim2.radius, float(sim2.current()["orbit_r"]), 0.0001, "retry: on a settled orbit")
	ok(sim2.plan.is_empty(), "retry: no leftover flight plan")
	eq(sim2.hops + sim2.score + sim2.streak, 0, "retry: counters at zero")
	eq(sim2.fuel, int(sim2.t["start_fuel"]), "retry: starting fuel")
	eq(App.state, "PLAYING", "retry: straight into PLAYING")
	ok(await _wait(func() -> bool: return sim2.tick > 5), "retry: the run is live")

	# leaving from pause
	App.pause()
	App.current.call("leave_to_home")
	ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "leaving from pause reaches home")
	eq(App.state, "HOME", "state is HOME")
	no(tree.paused, "the tree is unpaused after leaving")
	eq(App.modal_count(), 0, "no dialog is left open")
	eq(Engine.time_scale, 1.0, "time scale is normal")

	# the other screens open and return
	for screen in ["hangar", "book"]:
		App.go(screen)
		ok(await _wait(func() -> bool: return App.screen_name == screen and not App.transitioning), "%s screen opens" % screen)
		App.handle_back()
		ok(await _wait(func() -> bool: return App.screen_name == "home" and not App.transitioning), "back from %s returns home" % screen)

	App.reset_for_tests()
	Save.store.delete_files()

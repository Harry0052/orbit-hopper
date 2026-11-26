extends Bot
## End-to-end play-test: drives the real game with real touch events through
## every screen and captures screenshots as evidence.
##   tools/run_bot.sh bot_smoke.gd /tmp/shots 390x844

var _thumb: Vector2 = Vector2.ZERO


func _game() -> Node:
	return App.current


func _sim() -> OrbitSim:
	return App.current.get("sim")


func _view() -> GalaxyView:
	return App.current.get("view")


## True if a launch on each of the next ticks [from, to] would do `want`:
## "fresh" = reach a new planet further on, "next" = reach the very next
## planet, "lost" = miss everything.
func _window(sim: OrbitSim, want: String, from: int, to: int) -> bool:
	var p := sim.current()
	var step := float(p["omega"]) * OrbitSim.DT * float(sim.dir)
	for k in range(from, to + 1):
		var res := sim.outcome_at(sim.angle + step * float(k), sim.radius)
		if want == "fresh" and not (bool(res["fresh"]) and int(res["planet"]) > sim.planet_i):
			return false
		if want == "next" and not (bool(res["fresh"]) and int(res["planet"]) == sim.planet_i + 1):
			return false
		if want == "lost" and str(res["type"]) != "lost":
			return false
	return true


func _settled(sim: OrbitSim) -> bool:
	return sim.mode == OrbitSim.Mode.ORBIT and absf(sim.radius - float(sim.current()["orbit_r"])) < 1.0


## Waits for a launch window and taps the screen (a real touch). The touch
## takes a few frames to arrive, so the window is checked a little ahead.
func _tap_when(want: String, timeout: float = 30.0) -> bool:
	var sim := _sim()
	for i in int(timeout * 60.0):
		if sim.dead:
			return false
		if _settled(sim) and _window(sim, want, 0, 9):
			await tap(_thumb, 0.03)
			return true
		await wait_frames(1)
	return false


## One whole hop by tapping: returns true when the hopper is orbiting a new planet.
func _hop() -> bool:
	var sim := _sim()
	var before := sim.hops
	if not await _tap_when("next"):
		return false
	return await wait_until(func() -> bool: return sim.hops > before and sim.mode == OrbitSim.Mode.ORBIT, 6.0)


## G1 evidence: the hopper is drawn where the rules say it is.
func _check_hopper_is_drawn_at_its_position(label: String) -> void:
	var game := _game()
	var view := _view()
	game.set_process(false)
	await wait_frames(3)
	var img := get_viewport().get_texture().get_image()
	var px := get_viewport().get_final_transform() * view.world_to_screen(view.draw_pos)
	var suit := Pal.hex(view.suit.get("suit", "F4F7FF"))
	var best := 9.0
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var x := clampi(int(px.x) + dx, 0, img.get_width() - 1)
			var y := clampi(int(px.y) + dy, 0, img.get_height() - 1)
			var c := img.get_pixel(x, y)
			best = minf(best, Vector3(c.r - suit.r, c.g - suit.g, c.b - suit.b).length())
	game.set_process(true)
	expect(best < 0.12, "%s: the hopper is drawn at its simulated position (colour distance %.3f)" % [label, best])


func run() -> void:
	var vp := App.viewport_size()
	_thumb = Vector2(vp.x * 0.5, vp.y * 0.86)

	await wait_state("HOME")
	if App.args.has("large-text"):  # accessibility pass: run the whole scenario with larger text
		Save.set_setting("large_text", true)
		UI.text_scale = 1.15
		App.go("home")
		await wait(0.5)
	step("home screen")
	await wait_state("HOME")
	await wait(0.6)
	audit_layout()
	expect(find("PlayButton") != null, "home shows a PLAY button")
	expect(find("NewRunButton") == null, "no 'New run' on a fresh save")
	await shot("home")

	step("settings from home")
	await tap_node("SettingsButton")
	await wait_for("SettingsModal")
	await wait(0.4)
	audit_layout()
	await shot("settings")
	await tap_node("ReducedMotionToggle")
	expect(bool(Save.setting("reduced_motion")), "reduce-motion toggle switches on")
	await tap_node("ReducedMotionToggle")
	expect(not bool(Save.setting("reduced_motion")), "and off again")
	var slider := await wait_for("SfxSlider")
	if slider != null:
		var r := slider.get_global_rect()
		await drag(Vector2(r.position.x + r.size.x * 0.9, r.get_center().y), Vector2(r.position.x + r.size.x * 0.3, r.get_center().y), 0.2)
		expect(float(Save.setting("sfx")) < 0.6, "dragging the SFX slider lowers the volume (now %.2f)" % float(Save.setting("sfx")))
	await tap_node("DoneButton")
	await wait(0.3)
	expect(App.modal_count() == 0, "settings closed")

	step("first run: onboarding card")
	await tap_node("PlayButton")
	await wait_screen("game")
	expect(App.state == "TUTORIAL", "first run starts in TUTORIAL state")
	await wait_for("IntroModal")
	await wait(0.3)
	audit_layout()
	await shot("onboarding")
	var sim := _sim()
	var frozen := sim.tick
	await wait(0.3)
	expect(sim.tick == frozen, "the run waits while the onboarding card is open")
	await tap_node("GoButton")
	await wait(0.4)

	step("practice: tap to launch along the tangent (real touches)")
	expect(sim.mode == OrbitSim.Mode.ORBIT and sim.planet_i == 0, "the run starts in orbit round the first planet")
	expect(_view().always_preview, "practice shows the trajectory without holding")
	await wait_until(func() -> bool: return _settled(sim) and _window(sim, "next", 0, 9), 20.0)
	await shot("practice_window")
	var radial := (sim.pos - (sim.current()["pos"] as Vector2)).normalized()
	await tap(_thumb, 0.03)
	expect(sim.launches == 1 and sim.mode == OrbitSim.Mode.FLIGHT, "a tap launches")
	expect(sim.launch_instinct, "a quick tap is an instinct launch")
	radial = (sim.flight_from - (sim.current()["pos"] as Vector2)).normalized()
	expect(absf(sim.flight_dir.dot(radial)) < 0.001, "T01 in the real game: the launch is a pure tangent (dot %.5f)" % sim.flight_dir.dot(radial))
	await wait_frames(6)
	await shot("practice_flight")
	await _check_hopper_is_drawn_at_its_position("in flight")
	expect(await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT and sim.planet_i == 1, 6.0), "the gravity ring of the next planet captures the hopper")
	expect(sim.hops == 1 and sim.captures == 1, "one hop, one capture (T02)")
	await wait(0.25)
	await shot("practice_captured")
	await wait_until(func() -> bool: return _settled(sim), 3.0)
	await _check_hopper_is_drawn_at_its_position("in orbit")

	step("practice: rapid double tap cannot launch twice")
	var before_launches := sim.launches
	expect(await _tap_when("next"), "second launch")
	await tap(_thumb, 0.02)  # a second tap lands mid-flight
	await tap(_thumb, 0.02)
	expect(sim.launches == before_launches + 1, "taps during the flight are ignored")
	expect(await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT and sim.planet_i == 2, 6.0), "arrives at the third planet")
	await wait(0.3)
	expect(sim.mode == OrbitSim.Mode.ORBIT and sim.launches == before_launches + 1, "and stays in orbit: the stray taps did not carry over")

	step("practice: hold to preview, release to commit")
	expect(not _view().always_preview, "from the third planet the preview has to be asked for")
	await wait_until(func() -> bool: return _settled(sim), 3.0)
	touch_down(_thumb)
	expect(await wait_until(func() -> bool: return sim.previewing(), 2.0), "holding shows the trajectory preview")
	expect(sim.mode == OrbitSim.Mode.ORBIT, "holding does not launch")
	await wait_until(func() -> bool: return _window(sim, "next", 0, 6), 20.0)
	await shot("practice_hold_preview")
	var seen := sim.preview()
	touch_up(_thumb)
	await wait_frames(2)
	expect(sim.mode == OrbitSim.Mode.FLIGHT and not sim.launch_instinct, "releasing commits the launch (not an instinct launch)")
	expect(await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 6.0), "arrives")
	expect(bool(seen["fresh"]) and sim.planet_i == int(seen["planet"]) and sim.planet_i == 3, "T04 in the real game: the flight ended at the planet the preview pointed to")

	step("practice: a miss is rescued for free")
	var fuel := sim.fuel
	expect(await _tap_when("lost"), "launch into empty space on purpose")
	expect(await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE, 6.0), "the rescue jets fire at the rescue radius")
	await wait_frames(10)
	await shot("practice_rescue")
	expect(await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 4.0), "and bring the hopper back into orbit")
	expect(sim.fuel == fuel and sim.rescues == 1 and not sim.dead, "free in practice: no fuel used, no game over")
	expect(App.state == "TUTORIAL", "still in practice")

	step("practice: finish the 6-planet route")
	for i in 6:
		if App.state == "PLAYING":
			break
		expect(await _hop(), "practice hop %d" % (i + 1))
	expect(App.state == "PLAYING", "practice hands over to PLAYING")
	expect(bool(Save.data["tutorial_complete"]), "tutorial completion is saved")
	expect(not sim.free_rescues, "rescues cost fuel from now on")
	await wait(0.3)
	await shot("practice_done")

	step("auto-player takes over for a longer run")
	_game().set("autoplay", true)
	expect(await wait_until(func() -> bool: return sim.hops >= 12 or sim.dead, 90.0), "auto-player passes 12 hops")
	await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.FLIGHT or sim.dead, 10.0)
	await shot("gameplay_1")
	expect(await wait_until(func() -> bool: return sim.hops >= 20 or sim.dead, 90.0), "auto-player passes 20 hops")
	await wait_until(func() -> bool: return _settled(sim) or sim.dead, 10.0)
	await shot("gameplay_2")
	expect(not sim.dead and sim.rescues == 1, "auto-player is still alive and never needed a rescue")
	expect(sim.score > 200 and sim.streak >= 5, "score and streak are adding up (score %d, streak %d)" % [sim.score, sim.streak])

	step("pause freezes the run; resume continues")
	await tap_node("PauseButton")
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "pause button pauses")
	var frozen_tick := sim.tick
	var frozen_pos := sim.pos
	await wait(1.0)
	expect(sim.tick == frozen_tick and sim.pos == frozen_pos, "orbit and flight are frozen while paused")
	audit_layout()
	await shot("paused")
	await tap_node("ResumeButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "resume returns to PLAYING")
	await wait(0.3)
	expect(sim.tick > frozen_tick, "simulation runs again after resume")

	step("back button pauses and resumes")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "back pauses during play")
	App.handle_back()
	expect(await wait_until(func() -> bool: return App.state == "PLAYING", 2.0), "back again resumes")

	step("app sent to background auto-pauses")
	await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 6.0)
	App.notification(NOTIFICATION_APPLICATION_PAUSED)
	expect(await wait_until(func() -> bool: return App.state == "PAUSED", 2.0), "backgrounding the app pauses the run")
	expect(Save.flush(), "save is flushed on background")

	step("save & go home keeps the run resumable")
	var hops_left := sim.hops
	var score_left := sim.score
	var planet_left := sim.planet_i
	await tap_node("PauseHomeButton")
	await wait_screen("home")
	await wait(0.4)
	expect(find("NewRunButton") != null, "home offers CONTINUE RUN + New run")
	await shot("home_continue")
	await tap_node("PlayButton")
	await wait_screen("game")
	sim = _sim()
	expect(sim.planet_i == planet_left and sim.hops == hops_left and sim.score == score_left, "run resumed on the same planet with the same score (%d hops, score %d)" % [sim.hops, sim.score])
	expect(App.state == "PLAYING" and sim.mode == OrbitSim.Mode.ORBIT, "resumed straight into PLAYING, in orbit")
	await wait(0.5)
	await shot("resumed")

	step("running out of fuel -> game over -> results")
	var misses := 0
	while not sim.dead and misses < 6:
		var had := sim.fuel
		expect(await _tap_when("lost"), "launch into empty space (fuel %d)" % had)
		misses += 1
		await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.RESCUE or sim.dead, 6.0)
		if not sim.dead:
			expect(sim.fuel == had - 1, "a rescue costs exactly one fuel cell (%d -> %d)" % [had, sim.fuel])
			if misses == 1:
				await wait_frames(8)
				await shot("rescue_costs_fuel")
			await wait_until(func() -> bool: return sim.mode == OrbitSim.Mode.ORBIT, 4.0)
	expect(sim.dead and sim.death_reason == "lost", "with an empty tank the next miss ends the run: lost in space")
	expect(sim.game_overs == 1, "exactly one game over")
	var dust := sim.stardust
	var score_before := sim.score
	var kinds_found := sim.new_kinds.size()
	await wait_frames(20)
	await shot("lost_in_space")
	await wait_screen("results", 8.0)
	await wait(0.6)
	expect(App.state == "RESULTS", "state is RESULTS")
	audit_layout()
	expect(find("ReasonLabel") != null, "results explain why the run ended")
	expect(int(Save.data["best_score"]) >= score_before, "best score was banked (%d)" % int(Save.data["best_score"]))
	expect(int(Save.data["stardust"]) == dust, "stardust banked exactly once (%d)" % dust)
	expect((find("RewardRow") != null) == (dust > 0), "the reward row appears only when stardust was earned")
	expect((Save.data["discovered"] as Array).size() == kinds_found, "this run's discoveries are in the book (%d)" % kinds_found)
	expect((find("FoundRow") != null) == (kinds_found > 0), "discoveries are shown on the results")
	await shot("results")

	step("retry is instant")
	await tap_node("RetryButton")
	await wait_screen("game")
	sim = _sim()
	expect(sim.score == 0 and sim.hops == 0 and sim.planet_i == 0 and sim.mode == OrbitSim.Mode.ORBIT, "retry starts a clean run in orbit (T05)")
	expect(App.state == "PLAYING", "no practice the second time")

	step("pause menu: starting a new run asks first, then really restarts")
	_game().set("autoplay", true)
	await wait_until(func() -> bool: return sim.hops >= 3 or sim.dead, 40.0)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await shot("confirm_new_run")
	await tap_node("NoButton")
	await wait(0.3)
	expect(App.state == "PAUSED" and _sim() == sim, "'Keep playing' leaves the run untouched")
	await tap_node("PauseNewRunButton")
	await wait_for("ConfirmModal")
	await tap_node("YesButton")
	expect(await wait_until(func() -> bool: return App.state == "PLAYING" and _sim() != sim and not App.transitioning, 4.0), "confirming starts a fresh run")
	sim = _sim()
	expect(sim.hops == 0 and sim.score == 0, "the new run starts from the beginning")
	await wait(0.4)
	await tap_node("PauseButton")
	await wait_until(func() -> bool: return App.state == "PAUSED", 2.0)
	await tap_node("PauseHomeButton")
	await wait_screen("home")

	step("hangar: unlock, select, locked items explain themselves")
	Save.data["stardust"] = maxi(int(Save.data["stardust"]), 75)  # enough for two unlocks, to exercise the purchase path
	var wallet := int(Save.data["stardust"])
	await tap_node("HangarButton")
	await wait_screen("hangar")
	await wait(0.4)
	audit_layout()
	await shot("hangar")
	await _scroll_to("Action_suit_sunrise")
	await tap_node("Action_suit_sunrise")
	await wait_for("ConfirmModal")
	await wait(0.3)
	await shot("hangar_confirm")
	await tap_node("YesButton")
	await wait(0.6)
	expect(Progress.owns(Save.data, "suit_sunrise"), "purchase unlocked the suit")
	expect(int(Save.data["stardust"]) == wallet - 30, "and cost exactly 30 stardust")
	expect(str(Save.data["equipped"]["suit"]) == "suit_sunrise", "the new suit is selected")
	await shot("hangar_bought")
	if wallet - 30 < 120:
		await _scroll_to("Action_map_reach")
		await tap_node("Action_map_reach")  # still locked: explains what is missing
		await wait(0.4)
		expect(not Progress.owns(Save.data, "map_reach"), "a locked star map cannot be taken for free")
	await tap_node("BackButton")
	await wait_screen("home")

	step("discovery book shows real finds")
	await tap_node("BookButton")
	await wait_screen("book")
	await wait(0.4)
	audit_layout()
	var count := find("BookCount") as Label
	expect(count != null and not count.text.begins_with("0/"), "the book counts discovered kinds (%s)" % (count.text if count != null else "?"))
	await shot("book")
	App.handle_back()
	await wait_screen("home")
	await wait(0.3)
	await shot("home_end")


func _scroll_to(node_name: String) -> void:
	var target := await wait_for(node_name)
	if target == null:
		return
	var p := target.get_parent()
	while p != null and not (p is ScrollContainer):
		p = p.get_parent()
	if p != null:
		(p as ScrollContainer).ensure_control_visible(target)
		await wait(0.3)

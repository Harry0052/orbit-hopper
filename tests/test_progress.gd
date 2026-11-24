extends TestCase
## Save data, exactly-once rewards, unlocks and the discovery book.


func _fresh() -> Dictionary:
	GameData.ensure_loaded()
	return _defaults()


func _defaults() -> Dictionary:
	var d: Dictionary = Progress.DEFAULTS.duplicate(true)
	d["settings"] = {"music": 0.7, "sfx": 1.0, "haptics": true, "reduced_motion": false, "large_text": false}
	d["tutorial_complete"] = false
	return d


func test_progress_survives_restart() -> void:
	var path := temp_path("restart")
	var store := SaveStore.new(path, _defaults(), Progress.SAVE_VERSION)
	store.sanitize_fn = Progress.sanitize
	eq(store.load_data(), SaveStore.STATUS_NEW, "first launch starts from defaults")
	var d := store.data
	d["tutorial_complete"] = true
	d["settings"]["reduced_motion"] = true
	Progress.bank_run(d, {"run_id": Progress.begin_run(d), "score": 480, "hops": 22, "best_streak": 6, "stardust": 150, "map": "map_spiral",
		"new_kinds": ["mossball", "sorbet", "halo"], "kind_counts": {"mossball": 9, "sorbet": 7, "halo": 2}})
	eq(Progress.purchase(d, "suit_sunrise"), "ok", "buy a suit")
	ok(Progress.equip(d, "suit_sunrise"), "wear it")
	eq(Progress.purchase(d, "map_reach"), "ok", "open the second star map")
	ok(store.save_data(), "saved")
	var again := SaveStore.new(path, _defaults(), Progress.SAVE_VERSION)
	again.sanitize_fn = Progress.sanitize
	eq(again.load_data(), SaveStore.STATUS_OK, "clean load after restart")
	var r := again.data
	eq(int(r["stardust"]), 0, "stardust balance survives (150 - 30 - 120)")
	eq(int(r["best_score"]), 480, "best score survives")
	eq(int(r["best_hops"]), 22, "best hops survive")
	ok(Progress.owns(r, "suit_sunrise") and Progress.owns(r, "map_reach"), "unlocks survive")
	eq(str(r["equipped"]["suit"]), "suit_sunrise", "the equipped suit survives")
	ok(Progress.is_discovered(r, "halo") and Progress.is_discovered(r, "sorbet"), "the discovery book survives")
	eq(Progress.visits(r, "mossball"), 9, "visit counts survive")
	ok(bool(r["tutorial_complete"]), "tutorial completion survives")
	ok(bool(r["settings"]["reduced_motion"]), "settings survive")
	store.delete_files()


func test_a_run_is_banked_exactly_once() -> void:
	var d := _fresh()
	var run_id := Progress.begin_run(d)
	var summary := {"run_id": run_id, "score": 300, "hops": 12, "best_streak": 4, "stardust": 17, "map": "map_spiral",
		"new_kinds": ["mossball", "pebble"], "kind_counts": {"mossball": 5, "pebble": 7}}
	var first := Progress.bank_run(d, summary)
	ok(bool(first["banked"]), "first banking pays")
	eq(int(first["stardust"]), 17, "17 stardust")
	eq((first["discovered"] as Array).size(), 2, "two discoveries announced")
	var second := Progress.bank_run(d, summary)
	no(bool(second["banked"]), "banking the same run again pays nothing")
	eq(int(d["stardust"]), 17, "the balance did not double")
	eq(int(d["total_runs"]), 1, "one run counted")
	eq(int(d["total_hops"]), 12, "hops counted once")
	eq(Progress.visits(d, "pebble"), 7, "visits counted once")
	eq((d["discovered"] as Array).size(), 2, "no duplicate book entries")
	no(bool(Progress.bank_interrupted(d)["banked"]), "nor can the closed session be banked as an interrupted run")
	# completion twice in one frame, via the session object
	var session := RunSession.start_new(d)
	session.sim.stardust = 5
	session.sim.hops = 5
	var a := session.finish(d)
	var b := session.finish(d)
	ok(bool(a["banked"]), "finish banks")
	eq(a, b, "finishing twice returns the same receipt")
	eq(int(d["stardust"]), 22, "and pays once")
	# an older run id can never be replayed
	no(bool(Progress.bank_run(d, summary)["banked"]), "an old run id is rejected")


func test_shop_rules() -> void:
	var d := _fresh()
	eq(Progress.purchase(d, "suit_sunrise"), "poor", "cannot buy without stardust")
	no(Progress.owns(d, "suit_sunrise"), "nothing was unlocked")
	no(Progress.equip(d, "suit_sunrise"), "cannot wear what is not owned")
	d["stardust"] = 35
	eq(Progress.purchase(d, "suit_sunrise"), "ok", "buys with enough stardust")
	eq(int(d["stardust"]), 5, "pays exactly the price")
	eq(Progress.purchase(d, "suit_sunrise"), "owned", "a second purchase is refused")
	eq(int(d["stardust"]), 5, "and costs nothing")
	eq(Progress.purchase(d, "nope"), "unknown", "unknown items are refused")
	ok(Progress.equip(d, "suit_sunrise"), "owned items can be equipped")
	eq(str(d["equipped"]["suit"]), "suit_sunrise", "into their own slot")
	eq(str(d["equipped"]["trail"]), "trail_spark", "without touching other slots")
	for id in Progress.FREE_IDS:
		ok(Progress.owns(d, id), "%s is free from the start" % id)
	eq(str(Progress.affordable_item(d).get("id", "")), "", "nothing affordable with 5 stardust")
	d["stardust"] = 45
	eq(str(Progress.affordable_item(d)["id"]), "trail_beads", "the cheapest affordable locked item is offered")
	for slot in Progress.SLOT_LISTS:
		ge(Progress.items_in(slot).size(), 2, "the %s shelf has something to unlock" % slot)


func test_star_map_choice_shapes_the_run() -> void:
	var d := _fresh()
	d["stardust"] = 120
	eq(Progress.purchase(d, "map_reach"), "ok", "open Lavender Reach")
	ok(Progress.equip(d, "map_reach"), "select it")
	var session := RunSession.start_new(d)
	eq(session.map_id, "map_reach", "the run is generated on the selected star map")
	eq(str(session.galaxy.sector["id"]), "map_reach", "by the matching sector rules")
	session.sim.hops = 9
	session.finish(d)
	eq(int(d["best_by_map"]["map_reach"]), 9, "bests are kept per star map")
	eq(int(d["best_by_map"].get("map_spiral", 0)), 0, "without touching the other map")


func test_interrupted_run_resumes_from_its_checkpoint() -> void:
	var d := _fresh()
	d["discovered"] = ["mossball"]
	var session := RunSession.start_new(d)
	var bot := HopAutopilot.new(session.sim)
	no(Progress.has_resumable_session(d), "nothing to resume before the first hop")
	for i in 100000:
		if session.sim.hops >= 9 and session.sim.mode == OrbitSim.Mode.ORBIT:
			break
		bot.act()
		session.sim.step()
		session.maybe_checkpoint(d)
	var sim := session.sim
	ok(Progress.has_resumable_session(d), "after a hop the run can be resumed")
	var back := RunSession.resume(d)
	ok(back.resumed, "resumed")
	eq(back.run_id, session.run_id, "same run id")
	eq(back.sim.planet_i, sim.planet_i, "orbiting the same planet")
	eq(back.sim.current()["pos"], sim.current()["pos"], "in the same galaxy")
	eq(back.sim.score, sim.score, "score carried over")
	eq(back.sim.hops, sim.hops, "hops carried over")
	eq(back.sim.fuel, sim.fuel, "fuel carried over")
	eq(back.sim.stardust, sim.stardust, "stardust carried over")
	eq(back.sim.new_kinds, sim.new_kinds, "this run's discoveries carried over")
	eq(back.sim.streak, 0, "the streak restarts")
	eq(back.sim.mode, OrbitSim.Mode.ORBIT, "in a settled orbit")
	# the resumed run does not pay a second discovery bonus for kinds it already found
	var dust := back.sim.stardust
	var kinds_before := back.sim.new_kinds.size()
	var bot2 := HopAutopilot.new(back.sim)
	for i in 100000:
		if back.sim.hops >= sim.hops + 3:
			break
		bot2.act()
		back.sim.step()
	le(back.sim.stardust - dust, 3 * int(GameData.tuning["stardust_per_hop"]) + (back.sim.new_kinds.size() - kinds_before) * int(GameData.tuning["stardust_per_discovery"]), "no repeated discovery bonus after resuming")
	# abandoning: starting a new run banks the interrupted one exactly once
	var total := int(d["stardust"])
	var next := RunSession.start_new(d)
	gt(float(int(d["stardust"])), float(total), "the interrupted run's stardust was banked")
	eq(int(d["total_runs"]), 1, "as one run")
	ne(next.run_id, session.run_id, "and the new run has a new id")
	no(bool(Progress.bank_run(d, back.summary())["banked"]), "the old run cannot be banked again")


func test_sanitize_repairs_bad_save_data() -> void:
	var d := _fresh()
	d["stardust"] = -50
	d["best_score"] = -3
	d["equipped"]["suit"] = "suit_orchid"   # not owned
	d["equipped"]["trail"] = "map_reach"    # wrong slot
	d["unlocked_content_ids"] = ["suit_orchid_typo"]
	d["discovered"] = ["mossball", "mossball", "not_a_planet", 7]
	d["kind_visits"] = {"mossball": -4, "ghost": 3, "sorbet": "many"}
	d["best_by_map"] = {"map_spiral": -2, "bogus": 9}
	d["session"]["active"] = true
	d["session"]["run_id"] = 0
	d["session"]["map"] = "map_nowhere"
	d["session"]["new_kinds"] = ["sorbet", 12, "sorbet"]
	d["next_run_id"] = -7
	Progress.sanitize(d)
	eq(int(d["stardust"]), 0, "negative balance is clamped")
	eq(int(d["best_score"]), 0, "negative best is clamped")
	eq(str(d["equipped"]["suit"]), "suit_classic", "an unowned item is unequipped")
	eq(str(d["equipped"]["trail"]), "trail_spark", "an item in the wrong slot is unequipped")
	for id in Progress.FREE_IDS:
		ok(Progress.owns(d, id), "%s is restored" % id)
	eq(d["discovered"], ["mossball"], "the discovery book is de-duplicated and cleaned")
	eq(d["kind_visits"], {"mossball": 0}, "visit counts are cleaned")
	eq(d["best_by_map"], {"map_spiral": 0}, "per-map bests are cleaned")
	no(bool(d["session"]["active"]), "a session on an unknown map is closed")
	eq(d["session"]["new_kinds"], ["sorbet"], "session discoveries are cleaned")
	ge(int(d["next_run_id"]), 1, "run ids stay positive")
	# a cleaned save can start a run straight away
	var session := RunSession.start_new(d)
	ok(session.sim != null and session.sim.mode == OrbitSim.Mode.ORBIT, "and the game starts from it")

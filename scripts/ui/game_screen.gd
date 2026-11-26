extends Screen
## The run itself: owns the RunSession, turns touches into press / release,
## steps the simulation at a fixed 60 Hz and turns its events into sound,
## particles and HUD feedback. No game rules live here.

const REASON_TEXT := {"lost": "LOST IN SPACE", "asteroid": "ASTEROID STRIKE"}

var session: RunSession
var sim: OrbitSim
var view: GalaxyView
var hud: GameHud
var coach: Coach
var clock: SimClock = SimClock.new()
## When true the reference auto-player launches (demo / play-test bot).
var autoplay: bool = false

var _bot: HopAutopilot
var _prev_pos: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _tutorial: bool = false
var _over: bool = false
var _over_left: float = 0.0
var _started: bool = false
var _intro: KitModal
var _hint_text: String = ""
var _hint_left: float = 0.0
var _results_sent: bool = false
var _flash: ColorRect
var _held_once: bool = false
var _rescued_once: bool = false


func _enter() -> void:
	GameData.ensure_loaded()
	var want_resume := bool(screen_args.get("resume", false)) and Progress.has_resumable_session(Save.data)
	_tutorial = not bool(Save.data["tutorial_complete"]) and not want_resume
	session = RunSession.resume(Save.data) if want_resume else RunSession.start_new(Save.data, _tutorial)
	sim = session.sim
	Save.commit()
	_bot = HopAutopilot.new(sim)
	_prev_pos = sim.pos

	view = GalaxyView.new()
	view.name = "GalaxyView"
	add_child(view)
	view.setup(sim, GameData.sector(session.map_id), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"))
	view.always_preview = _tutorial

	_flash = ColorRect.new()
	_flash.name = "Flash"
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Draw.alpha(Pal.DANGER, 0.0)
	add_child(_flash)

	hud = GameHud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.pause_pressed.connect(func() -> void: App.pause())
	coach = Coach.new()
	coach.name = "Coach"
	add_child(coach)
	get_viewport().size_changed.connect(_on_resized)
	App.paused_changed.connect(_on_paused_changed)
	_on_resized()
	hud.refresh(sim)

	Audio.play_music("theme")
	App.set_state("TUTORIAL" if _tutorial else "PLAYING")
	if _tutorial and not bool(screen_args.get("skip_intro", false)):
		_show_intro()
	else:
		_started = true
		if session.resumed:
			hud.banner("RUN RESUMED", Pal.BLUE)


func _on_resized() -> void:
	if view == null:
		return
	view.set_view_size(size if size.x > 0.0 else App.viewport_size())
	view.update_view(0.0, 1.0, sim.pos)


func _on_paused_changed(paused: bool) -> void:
	if paused:
		_save_checkpoint()
	_cancel_touch()  # a finger lifted while the pause menu was open must not launch on resume


## The short onboarding card shown before the very first run.
func _show_intro() -> void:
	_intro = KitModal.new("Practice orbit", true, 340.0)
	_intro.name = "IntroModal"
	for line in [["hand", "TAP to launch along your orbit"], ["eye", "HOLD to preview the flight"], ["pin", "Land in the next planet's ring"]]:
		var row := UI.hbox(14)
		var ic := KitIcon.new(str(line[0]), Pal.BLUE, 30)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(ic)
		var text := UI.label(str(line[1]), 18, Pal.TEXT, true, HORIZONTAL_ALIGNMENT_LEFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # wrap inside the card on narrow phones
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		_intro.add(row)
	_intro.add_button("Let's go", "primary", "go")
	App.push_modal(_intro)
	_intro.closed.connect(func(_r: String) -> void:
		_intro = null
		_started = true)
	var auto := create_tween()  # bound to this screen, so it cannot fire after the screen is gone
	auto.tween_interval(3.5)
	auto.tween_callback(func() -> void:
		if _intro != null and is_instance_valid(_intro):
			_intro.close("timeout"))


# ---- input -----------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if not _started or _over or autoplay or sim == null:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index < 0:
			_touch_index = touch.index
			sim.press()
		elif not touch.pressed and touch.index == _touch_index:
			_touch_index = -1
			if sim.previewing():
				_held_once = true
			sim.release()
			_drain_events()


## Drops a touch without launching (pause, death).
func _cancel_touch() -> void:
	_touch_index = -1
	if sim != null:
		sim.holding = false
		sim.armed = false


func on_back() -> bool:
	return false  # default handling: dialogs close first, otherwise App pauses the run


# ---- frame loop -------------------------------------------------------------------
func _process(delta: float) -> void:
	if sim == null:
		return
	if _over:
		_over_left -= delta
		view.update_view(delta, 1.0, sim.pos)
		if _over_left <= 0.0:
			_after_death()
		return
	if _started:
		var steps := clock.advance(delta)
		for i in steps:
			if autoplay:
				_bot.act()
			_prev_pos = sim.pos
			sim.step()
			_drain_events()
			if sim.dead:
				break
		if steps > 0 and not sim.dead and session.maybe_checkpoint(Save.data):
			Save.commit()
	view.update_view(delta, clock.alpha() if _started else 1.0, _prev_pos)
	hud.refresh(sim)
	_update_coach(delta)


func _drain_events() -> void:
	if sim.events.is_empty():
		return
	var events := sim.events.duplicate()
	sim.events.clear()
	for e in events:
		_on_event(e)


func _on_event(e: Dictionary) -> void:
	var at: Vector2 = e["pos"]
	var screen := view.world_to_screen(at)
	var reduced := App.reduced_motion()
	match str(e["type"]):
		"launch":
			Audio.play("launch", -4.0, 1.0, 0.04)
			App.haptic(10)
			view.fx.emit(at, 8, [Pal.GOLD, Pal.TEXT], 120.0, 0.35, 0.0, Burst.Shape.CIRCLE, 3.5)
		"capture":
			_on_capture(e, screen, reduced)
		"rescue":
			Audio.play("rescue")
			App.haptic(30)
			hud.banner("RESCUE JETS" if bool(e["free"]) else "RESCUE JETS  -1 FUEL", Pal.GOLD)
			if not _rescued_once and _tutorial:
				_rescued_once = true
				_show_hint("Missed! Rescue jets bring you back. In a real run each rescue costs a fuel cell.", 4.5)
		"die":
			_on_death(str(e["reason"]))


func _on_capture(e: Dictionary, screen: Vector2, reduced: bool) -> void:
	var p := sim.current()
	var kind: Dictionary = p["data"]
	var fresh := bool(e["fresh"])
	view.bump(int(e["planet"]))
	view.ripple(p["pos"], float(p["orbit_r"]), Pal.hex(kind["base"]) if fresh else Pal.LAVENDER)
	App.haptic(22 if fresh else 10)
	if not fresh:
		Audio.play("revisit", -6.0)
		hud.pop(screen + Vector2(0, -40), "Already visited", Pal.TEXT_DIM, 16.0)
		return
	# the signature moment: the elastic snap and this planet type's own chime
	Audio.play("chime_%d" % int(kind["chime"]))
	Audio.play("snap", -8.0)
	view.fx.sparkle(e["at"], Pal.hex(kind["base"]), 10)
	hud.pop(screen + Vector2(0, -42), "+%d" % int(e["gained"]), Pal.GOLD, 22.0)
	if bool(e["instinct"]):
		hud.pop(screen + Vector2(0, -42), "INSTINCT", Pal.BLUE, 15.0)
	if bool(e["discovered"]):
		Audio.play("discover")
		hud.banner("NEW: %s" % str(kind["name"]).to_upper(), Pal.LAVENDER)
		if not reduced:
			view.fx.confetti(p["pos"], [Pal.GOLD, Pal.LAVENDER, Pal.BLUE], 22)
	elif sim.streak == 3 or sim.streak == 6:
		Audio.play("streak")
		hud.banner("STREAK x%d" % sim.multiplier(), Pal.GOLD)
	if bool(e["fuel"]):
		Audio.play("fuel")
		hud.pop(screen + Vector2(0, -42), "FUEL +1", Pal.BLUE, 18.0)
	if _tutorial and sim.planet_i >= session.galaxy.practice_count - 1:
		_tutorial = false
		session.end_practice()
		view.always_preview = false
		Save.data["tutorial_complete"] = true
		Save.commit()
		App.set_state("PLAYING")
		coach.hide_hint()
		hud.banner("PRACTICE COMPLETE", Pal.MINT)
	elif _tutorial and sim.planet_i >= 2:
		view.always_preview = false  # from here the preview has to be asked for


func _flash_screen(color: Color, alpha: float, secs: float) -> void:
	_flash.color = Draw.alpha(color, alpha)
	var tw := _flash.create_tween()
	tw.tween_property(_flash, "color:a", 0.0, secs)


func _save_checkpoint() -> void:
	if session != null and not session.is_finished() and not sim.dead and not session.with_practice and sim.mode == OrbitSim.Mode.ORBIT:
		Progress.checkpoint(Save.data, session.run_id, sim.checkpoint())
		Save.commit()


func _on_death(reason: String) -> void:
	_cancel_touch()
	Engine.time_scale = 1.0
	Audio.play("die")
	App.haptic(60)
	coach.hide_hint()
	hud.banner(str(REASON_TEXT.get(reason, "RUN OVER")), Pal.DANGER)
	if reason == "asteroid":
		view.fx.emit(sim.pos, 20, [Pal.DANGER, Pal.GOLD, Pal.TEXT], 260.0, 0.7, 0.0, Burst.Shape.CIRCLE, 5.0)
		if not App.reduced_motion():
			view.shake(10.0, 0.4)
			_flash_screen(Pal.DANGER, 0.3, 0.5)
	_over = true
	_over_left = 1.2


func _after_death() -> void:
	if _results_sent:
		return
	_results_sent = true
	var summary := session.summary()
	var banked := session.finish(Save.data)
	Save.flush()
	App.set_state("RESULTS")
	App.go("results", {"summary": summary, "banked": banked})


## Pause-menu actions (see main.gd for the menu itself).
func restart() -> void:
	if _results_sent:
		return
	_results_sent = true
	session.finish(Save.data)
	Save.flush()
	App.go("game", {})


func leave_to_home() -> void:
	_save_checkpoint()
	Save.flush()
	App.go("home")


# ---- tutorial / hints ----------------------------------------------------------------
func _show_hint(text: String, secs: float) -> void:
	_hint_text = text
	_hint_left = secs


func _update_coach(delta: float) -> void:
	var anchor := Vector2(size.x * 0.5, size.y * 0.95)
	_hint_left = maxf(0.0, _hint_left - delta)
	if _hint_left > 0.0:
		coach.show_hint(_hint_text, anchor, "none")
		return
	if _tutorial and _started and not sim.dead and sim.mode == OrbitSim.Mode.ORBIT:
		if sim.planet_i == 0:
			coach.show_hint("TAP when the dotted line reaches the next planet", anchor, "tap")
			return
		if sim.planet_i == 1:
			coach.show_hint("The gold arc is your launch window. TAP inside it", anchor, "tap")
			return
		if sim.planet_i >= 2 and not _held_once:
			coach.show_hint("Now HOLD to see the flight path, let go to launch", anchor, "hold")
			return
		if sim.planet_i >= 3:
			coach.show_hint("Launch within one lap to build your streak", anchor, "none")
			return
	coach.hide_hint()

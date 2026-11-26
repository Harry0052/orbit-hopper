extends Screen
## Run summary: says what happened and why, shows only rewards that were
## actually granted, and offers an instant retry.

const HEADINGS := {"lost": "LOST IN SPACE", "asteroid": "ASTEROID STRIKE"}
const REASONS := {
	"lost": "You drifted away with no fuel for a rescue. Ring planets refill a fuel cell.",
	"asteroid": "You hit an asteroid. Hold to preview: a cross on the path means a rock is in the way.",
}


func _enter() -> void:
	App.set_state("RESULTS")
	var summary: Dictionary = screen_args.get("summary", {})
	var banked: Dictionary = screen_args.get("banked", {})
	var dust := int(banked.get("stardust", 0)) if bool(banked.get("banked", false)) else 0
	var found: Array = banked.get("discovered", [])
	var new_best := bool(banked.get("new_best", false))
	var reason_id := str(summary.get("reason", ""))

	add_child(GalaxyBackdrop.new(str(summary.get("map", "map_spiral")), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"), 0.7))
	var burst := Burst.new()
	add_child(burst)

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	# the summary scrolls if a small screen (or larger text) cannot show all of it; the buttons stay pinned below
	var page := UI.scroll_page(safe, 10.0)
	var col: VBoxContainer = page["body"]
	var actions: VBoxContainer = page["actions"]

	var heading := UI.title(str(HEADINGS.get(reason_id, "RUN ENDED")), 38, Pal.DANGER if not reason_id.is_empty() else Pal.TEXT)
	UI.fit(heading)  # never wider than the screen, whatever the text size
	heading.name = "Heading"
	heading.add_theme_color_override("font_outline_color", Pal.INK)
	heading.add_theme_constant_override("outline_size", 10)
	col.add_child(heading)
	var reason := UI.label(str(REASONS.get(reason_id, "This run was ended early.")), 15, Pal.TEXT, true)
	reason.name = "ReasonLabel"
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.add_theme_color_override("font_outline_color", Pal.INK)
	reason.add_theme_constant_override("outline_size", 6)
	col.add_child(reason)

	var card := UI.card(18.0, Draw.alpha(Pal.SURFACE, 0.96))
	card.name = "SummaryCard"
	col.add_child(card)
	var body := UI.vbox(7)
	card.add_child(body)
	body.add_child(UI.label("SCORE", 14, Pal.TEXT_DIM, true))
	var score := UI.title(str(int(summary.get("score", 0))), 54, Pal.TEXT)
	UI.fit(score)  # never wider than the screen, whatever the text size
	score.name = "ScoreValue"
	body.add_child(score)
	if new_best:
		var nb := UI.center(UI.badge("NEW BEST", Pal.GOLD, Color("2B1D02"), 15))
		nb.name = "NewBestBadge"
		body.add_child(nb)
	else:
		body.add_child(UI.label("Best %d" % int(Save.data["best_score"]), 15, Pal.TEXT_DIM, true))
	body.add_child(_rule())
	body.add_child(_stat("Planet hops", str(int(summary.get("hops", 0)))))
	body.add_child(_stat("Best streak", str(int(summary.get("best_streak", 0)))))
	body.add_child(_stat("Distance flown", "%d km" % (int(summary.get("distance", 0)) / 10)))
	body.add_child(_stat("Rescues used", str(int(summary.get("rescues", 0)))))
	body.add_child(_rule())
	if dust > 0:
		var reward := UI.hbox(8)
		reward.alignment = BoxContainer.ALIGNMENT_CENTER
		reward.name = "RewardRow"
		reward.add_child(Glyph.new("stardust", 26.0))
		reward.add_child(UI.label("+%d stardust   (total %d)" % [dust, int(Save.data["stardust"])], 18, Pal.GOLD, true))
		body.add_child(reward)
	else:
		var tip := UI.body("No stardust this run. Every new planet you reach earns some.", 15)
		tip.name = "NoRewardTip"
		body.add_child(tip)
	if not found.is_empty():
		# one compact row, however many kinds were found (a first run can find six)
		var frow := UI.hbox(4)
		frow.alignment = BoxContainer.ALIGNMENT_CENTER
		frow.name = "FoundRow"
		var shown := 0
		for id in found:
			var kind := GameData.kind(str(id))
			if kind.is_empty() or shown >= 5:
				continue
			frow.add_child(Glyph.new("planet", 30.0, kind))
			shown += 1
		var text := "%d new world%s in your book" % [found.size(), "" if found.size() == 1 else "s"]
		var flabel := UI.label(text, 15, Pal.LAVENDER, true)
		flabel.name = "FoundLabel"
		var fcol := UI.vbox(2)
		fcol.add_child(frow)
		fcol.add_child(flabel)
		body.add_child(fcol)

	var offer := Progress.affordable_item(Save.data)
	if not offer.is_empty():
		var unlock := UI.button("Unlock %s" % str(offer["name"]), "accent", "shirt")
		unlock.name = "UnlockButton"
		unlock.pressed.connect(func() -> void: App.go("hangar"))
		actions.add_child(unlock)

	var retry := UI.button("RETRY", "primary", "retry")
	retry.name = "RetryButton"
	retry.custom_minimum_size.y = 66
	retry.pressed.connect(func() -> void: App.go("game", {}))
	actions.add_child(retry)
	var home := UI.button("Home", "secondary", "home")
	home.name = "HomeButton"
	home.pressed.connect(func() -> void: App.go("home"))
	actions.add_child(home)

	Fx.rise_in(card, 0.05)
	Fx.rise_in(retry, 0.15)
	if new_best:
		Audio.play("new_best")
		burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.GOLD, Pal.BLUE, Pal.LAVENDER], 46)
	elif not found.is_empty():
		Audio.play("discover")


func _stat(label_text: String, value: String) -> HBoxContainer:
	var row := UI.hbox(8)
	var l := UI.label(label_text, 16, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	row.add_child(UI.label(value, 17, Pal.TEXT, true, HORIZONTAL_ALIGNMENT_RIGHT))
	return row


func _rule() -> ColorRect:
	var r := ColorRect.new()
	r.color = Draw.alpha(Pal.TEXT, 0.12)
	r.custom_minimum_size = Vector2(0, 2)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func on_back() -> bool:
	App.go("home")
	return true

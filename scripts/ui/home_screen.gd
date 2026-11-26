extends Screen
## Title screen: one prominent PLAY / CONTINUE button, a compact progress
## badge, and secondary entries for the hangar, the discovery book and settings.


func _enter() -> void:
	App.set_state("HOME")
	Audio.play_music("theme")
	add_child(GalaxyBackdrop.new(str(Save.data["equipped"]["map"]), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"), 0.45))

	var safe := UI.safe_area(20.0, 520.0)
	add_child(safe)
	var col := UI.vbox(10)
	safe.add_child(col)

	# top row: wallet + settings
	var top := UI.hbox(8)
	col.add_child(top)
	var wallet := UI.card(0.0, Draw.alpha(Pal.INK, 0.78), false)
	wallet.name = "Wallet"
	var wsb := wallet.get_theme_stylebox("panel") as StyleBoxFlat
	wsb.set_corner_radius_all(26)
	wsb.content_margin_left = 12
	wsb.content_margin_right = 16
	wsb.content_margin_top = 8
	wsb.content_margin_bottom = 8
	var wrow := UI.hbox(6)
	wrow.add_child(Glyph.new("stardust", 24.0))
	wrow.add_child(UI.label("%d stardust" % int(Save.data["stardust"]), 18, Pal.TEXT, true))
	wallet.add_child(wrow)
	wallet.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(wallet)
	top.add_child(UI.spacer(true))
	var settings := UI.icon_button("gear", 52.0, "secondary")
	settings.name = "SettingsButton"
	settings.pressed.connect(func() -> void: Panels.open_settings())
	top.add_child(settings)

	col.add_child(UI.spacer(false, Vector2(0, 14)))
	# the logo keeps its size with "Larger text" (it is big already) and shrinks to fit a narrow screen
	var t1 := UI.fit(UI.title("ORBIT", 66.0 / UI.text_scale, Pal.BLUE))
	_outlined(t1)
	col.add_child(t1)
	var t2 := UI.fit(UI.title("HOPPER", 52.0 / UI.text_scale, Pal.GOLD))
	_outlined(t2)
	col.add_child(t2)
	var tag := UI.label("Launch. Glide. Snap into orbit.", 17, Pal.TEXT, true)
	_outlined(tag, 6)
	col.add_child(tag)
	col.add_child(UI.spacer(true))

	# progress badge
	var best := int(Save.data["best_score"])
	if best > 0 or int(Save.data["best_hops"]) > 0:
		var badge := UI.card(12.0, Draw.alpha(Pal.INK, 0.78), false)
		badge.name = "BestBadge"
		var brow := UI.hbox(10)
		brow.alignment = BoxContainer.ALIGNMENT_CENTER
		brow.add_child(KitIcon.new("trophy", Pal.GOLD, 24))
		brow.add_child(UI.label("Best %d   |   %d hops   |   %d/10 found" % [best, int(Save.data["best_hops"]), (Save.data["discovered"] as Array).size()], 16, Pal.TEXT, true))
		badge.add_child(brow)
		col.add_child(badge)

	# the one prominent call to action
	var resumable := Progress.has_resumable_session(Save.data)
	var play := UI.button("CONTINUE RUN" if resumable else "PLAY", "primary", "play")
	play.name = "PlayButton"
	play.custom_minimum_size.y = 68
	play.pressed.connect(func() -> void: App.go("game", {"resume": resumable}))
	col.add_child(play)
	if resumable:
		var session: Dictionary = Save.data["session"]
		var note := UI.label("Saved at %d hops, score %d" % [int(session["hops"]), int(session["score"])], 14, Pal.TEXT, true)
		_outlined(note, 5)
		col.add_child(note)
		var fresh := UI.button("New run", "secondary", "retry")
		fresh.name = "NewRunButton"
		fresh.pressed.connect(func() -> void: App.go("game", {"resume": false}))
		col.add_child(fresh)

	var row := UI.hbox(10)
	col.add_child(row)
	var hangar := UI.button("Hangar", "secondary", "shirt")
	hangar.name = "HangarButton"
	hangar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hangar.pressed.connect(func() -> void: App.go("hangar"))
	row.add_child(hangar)
	var book := UI.button("Discoveries", "secondary", "book")
	book.name = "BookButton"
	book.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	book.pressed.connect(func() -> void: App.go("book"))
	row.add_child(book)
	var offer := Progress.affordable_item(Save.data)
	if not offer.is_empty():
		var tip := UI.label("New: %s is ready to unlock" % str(offer["name"]), 14, Pal.GOLD, true)
		tip.name = "UnlockTip"
		_outlined(tip, 5)
		col.add_child(tip)
	col.add_child(UI.spacer(false, Vector2(0, 4)))

	Fx.rise_in(play, 0.05)
	Fx.rise_in(row, 0.12)


func _outlined(l: Label, width: int = 12) -> void:
	l.add_theme_color_override("font_outline_color", Pal.INK)
	l.add_theme_constant_override("outline_size", width)


func on_back() -> bool:
	return false

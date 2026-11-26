extends Screen
## Discovery book: every planet kind met so far, with real visit counts from
## the save file. Undiscovered kinds stay a mystery until they are reached.


func _enter() -> void:
	App.set_state("HOME")
	add_child(GalaxyBackdrop.new(str(Save.data["equipped"]["map"]), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"), 0.78))

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var kinds := GameData.kinds()
	var found := 0
	for k in kinds:
		if Progress.is_discovered(Save.data, str(k["id"])):
			found += 1

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Discoveries", 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var count := UI.label("%d/%d" % [found, kinds.size()], 20, Pal.LAVENDER, true, HORIZONTAL_ALIGNMENT_RIGHT)
	count.name = "BookCount"
	count.custom_minimum_size.x = 52
	header.add_child(count)

	var list := UI.vbox(10)
	list.name = "BookList"
	col.add_child(UI.scroll(list))
	for k in kinds:
		list.add_child(_card(k))
	var foot := UI.label("New kinds appear deeper into the galaxy. Each first visit pays bonus stardust.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	list.add_child(foot)


func _card(kind: Dictionary) -> Control:
	var id := str(kind["id"])
	var known := Progress.is_discovered(Save.data, id)
	var card := UI.card(12.0, Pal.SURFACE_ALT if known else Pal.SURFACE, false)
	card.name = "Entry_" + id
	var row := UI.hbox(12)
	card.add_child(row)
	row.add_child(Glyph.new("planet", 64.0, kind, known))
	var info := UI.vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(info)
	var name_label := UI.label(str(kind["name"]) if known else "Unknown world", 18, Pal.TEXT if known else Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.name = "Name"
	info.add_child(name_label)
	if known:
		var traits := "%s  |  %s gravity%s" % [str(kind["size"]).capitalize(), str(kind["gravity"]).capitalize(), "  |  Fuel" if bool(kind.get("ring", false)) else ""]
		info.add_child(UI.label(traits, 13, Pal.BLUE, true, HORIZONTAL_ALIGNMENT_LEFT))
		var text := UI.label(str(kind["text"]), 14, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(text)
		var visits := Progress.visits(Save.data, id)
		var seen := UI.label("Visited %d time%s" % [visits, "" if visits == 1 else "s"], 13, Pal.GOLD, true, HORIZONTAL_ALIGNMENT_LEFT)
		seen.name = "Visits"
		info.add_child(seen)
	else:
		var hint := UI.label("Not found yet. Keep hopping further out.", 14, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(hint)
	return card


func on_back() -> bool:
	App.go("home")
	return true

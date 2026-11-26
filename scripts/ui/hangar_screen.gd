extends Screen
## Hangar: spend banked stardust on star maps, suits and trails, and choose
## what to fly with. Every card is functional - nothing is a decorative lock.

const SECTIONS := [["map", "STAR MAPS"], ["suit", "ASTRONAUT SUITS"], ["trail", "SHIP TRAILS"]]

var _list: VBoxContainer
var _wallet: Label
var _burst: Burst
var _backdrop: GalaxyBackdrop


func _enter() -> void:
	App.set_state("HOME")
	_backdrop = GalaxyBackdrop.new(str(Save.data["equipped"]["map"]), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"), 0.78)
	add_child(_backdrop)

	var safe := UI.safe_area(16.0, 560.0)
	add_child(safe)
	var col := UI.vbox(12)
	safe.add_child(col)

	var header := UI.hbox(10)
	col.add_child(header)
	var back := UI.icon_button("back", 52.0, "secondary")
	back.name = "BackButton"
	back.sound = "back"
	back.pressed.connect(func() -> void: App.go("home"))
	header.add_child(back)
	var title := UI.title("Hangar", 30)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var wallet_row := UI.hbox(4)
	wallet_row.custom_minimum_size.x = 52
	wallet_row.alignment = BoxContainer.ALIGNMENT_END
	wallet_row.add_child(Glyph.new("stardust", 24.0))
	_wallet = UI.label("0", 20, Pal.GOLD, true)
	_wallet.name = "WalletLabel"
	wallet_row.add_child(_wallet)
	header.add_child(wallet_row)

	_list = UI.vbox(10)
	_list.name = "ItemList"
	col.add_child(UI.scroll(_list))
	_burst = Burst.new()
	add_child(_burst)
	_rebuild()


func _rebuild() -> void:
	for c in _list.get_children():
		c.queue_free()
	_wallet.text = str(int(Save.data["stardust"]))
	for section in SECTIONS:
		var slot: String = section[0]
		_list.add_child(UI.label(str(section[1]), 14, Pal.TEXT_DIM, true, HORIZONTAL_ALIGNMENT_LEFT))
		for item in Progress.items_in(slot):
			_list.add_child(_card(slot, item))
	var foot := UI.label("Stardust comes only from reaching new planets on your runs.", 13, Pal.TEXT_DIM)
	foot.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(foot)


func _card(slot: String, item: Dictionary) -> Control:
	var id := str(item["id"])
	var owned := Progress.owns(Save.data, id)
	var equipped := str(Save.data["equipped"][slot]) == id
	var cost := int(item["cost"])
	var dust := int(Save.data["stardust"])
	var short := cost - dust

	var card := UI.card(12.0, Pal.SURFACE if not equipped else Pal.SURFACE_ALT, false)
	card.name = "Card_" + id
	if equipped:
		var sb := card.get_theme_stylebox("panel") as StyleBoxFlat
		sb.border_color = Pal.BLUE
		sb.set_border_width_all(2)
	var row := UI.hbox(12)
	card.add_child(row)

	var preview := Control.new()
	preview.custom_minimum_size = Vector2(72, 72)
	preview.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview.draw.connect(func() -> void: _draw_preview(preview, slot, item, owned))
	row.add_child(preview)

	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	var name_label := UI.label(str(item["name"]), 18, Pal.TEXT, true, HORIZONTAL_ALIGNMENT_LEFT)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(name_label)
	var status := "Selected" if equipped else ("Unlocked" if owned else ("%d stardust" % cost if short <= 0 else "Need %d more stardust" % short))
	var status_label := UI.label(status, 14, Pal.BLUE if equipped else (Pal.TEXT_DIM if owned or short > 0 else Pal.GOLD), true, HORIZONTAL_ALIGNMENT_LEFT)
	status_label.name = "Status"
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_child(status_label)
	var note := ""
	if slot == "map":
		note = str(item.get("text", ""))
		if owned:
			note += "  Best here: %d hops." % int((Save.data["best_by_map"] as Dictionary).get(id, 0))
	if not note.is_empty():
		var note_label := UI.label(note, 13, Pal.TEXT_DIM, false, HORIZONTAL_ALIGNMENT_LEFT)
		note_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_child(note_label)
	row.add_child(info)

	var action: KitButton
	if equipped:
		action = UI.icon_button("check", 52.0, "secondary")
		action.disabled = true
	elif owned:
		action = UI.button("Select", "secondary")
		action.pressed.connect(func() -> void: _equip(id))
	elif short <= 0:
		action = UI.button("Open %d" % cost, "accent")
		action.pressed.connect(func() -> void: _buy(item))
	else:
		action = UI.icon_button("lock", 52.0, "ghost")
		action.sound = "locked"
		action.pressed.connect(func() -> void: App.toast("Reach more new planets: %d more stardust opens %s" % [short, str(item["name"])]))
	action.name = "Action_" + id
	action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(action)
	return card


func _refresh_backdrop() -> void:
	_backdrop.set_look(str(Save.data["equipped"]["map"]), Progress.equipped_item(Save.data, "suit"), Progress.equipped_item(Save.data, "trail"))


func _equip(id: String) -> void:
	if Progress.equip(Save.data, id):
		Save.commit()
		Audio.play("equip")
		_refresh_backdrop()
		_rebuild()


func _buy(item: Dictionary) -> void:
	var id := str(item["id"])
	var sure: bool = await App.confirm("Open %s?" % str(item["name"]), "This costs %d of your %d stardust." % [int(item["cost"]), int(Save.data["stardust"])], "Open", "Not now")
	if not sure:
		return
	if Progress.purchase(Save.data, id) != "ok":  # e.g. a double tap: the first purchase already went through
		_rebuild()
		return
	Progress.equip(Save.data, id)
	Save.flush()
	Audio.play("buy")
	App.haptic(30)
	_burst.confetti(Vector2(App.viewport_size().x * 0.5, App.viewport_size().y * 0.4), [Pal.GOLD, Pal.BLUE, Pal.LAVENDER], 44)
	App.toast("%s unlocked and selected" % str(item["name"]))
	_refresh_backdrop()
	_rebuild()


func _draw_preview(c: Control, slot: String, item: Dictionary, owned: bool) -> void:
	var r := Rect2(Vector2.ZERO, c.size)
	Draw.rounded_rect(c, r, Pal.INK, 14.0)
	var inner := r.grow(-5.0)
	match slot:
		"map":
			var sector := GameData.sector(str(item["id"]))
			Draw.rounded_rect(c, inner, Pal.hex(sector.get("space", "101629")), 10.0)
			Draw.glow(c, inner.position + Vector2(20, 22), 30.0, Draw.alpha(Pal.hex(sector.get("nebula", "24305C")), 0.9), 14)
			Draw.glow(c, inner.position + Vector2(46, 44), 26.0, Draw.alpha(Pal.hex(sector.get("nebula", "24305C")), 0.7), 14)
			for k in 7:
				c.draw_circle(inner.position + Vector2(6.0 + 50.0 * SpaceArt._hash(k, 3), 6.0 + 50.0 * SpaceArt._hash(k, 8)), 1.2, Pal.hex(sector.get("star", "F4F7FF")))
			var kinds := GameData.kinds()
			var first: Dictionary = kinds[0] if str(item["id"]) == "map_spiral" else kinds[5]
			var second: Dictionary = kinds[1] if str(item["id"]) == "map_spiral" else kinds[8]
			SpaceArt.planet(c, inner.position + Vector2(20, 42), 9.0, first, 0.3, 1)
			SpaceArt.planet(c, inner.position + Vector2(43, 20), 12.0, second, 0.9, 2)
		"suit":
			Draw.rounded_rect(c, inner, Pal.SURFACE_ALT, 10.0)
			SpaceArt.hopper(c, inner.get_center() + Vector2(2, 0), -0.5, item, 0.3, 1.9, false)
		"trail":
			Draw.rounded_rect(c, inner, Pal.SURFACE_ALT, 10.0)
			var pts := PackedVector2Array()
			for i in 16:
				var k2 := float(i) / 15.0
				pts.append(inner.position + Vector2(8.0 + 38.0 * k2, 50.0 - 30.0 * k2 - sin(k2 * PI) * 10.0))
			SpaceArt.trail(c, pts, item, 5.0)
			SpaceArt.hopper(c, pts[15] + Vector2(4, -3), -0.75, Progress.equipped_item(Save.data, "suit"), 0.3, 0.9, false)
	if not owned:
		Draw.rounded_rect(c, inner, Draw.alpha(Pal.INK, 0.5), 10.0)
		c.draw_circle(Vector2(r.end.x - 15, r.position.y + 15), 12.0, Pal.INK)
		c.draw_set_transform(Vector2(r.end.x - 23.5, r.position.y + 6.5), 0.0, Vector2(0.7, 0.7))
		KitIcon.paint(c, "lock", Pal.TEXT)
		c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func on_back() -> bool:
	App.go("home")
	return true

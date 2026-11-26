class_name Glyph
extends Control
## Small drawn glyphs used in menus: stardust, fuel cell, a planet of a given kind.

var kind: String = "stardust"
var data: Dictionary = {}
var known: bool = true


func _init(p_kind: String = "stardust", p_size: float = 26.0, p_data: Dictionary = {}, p_known: bool = true) -> void:
	kind = p_kind
	data = p_data
	known = p_known
	custom_minimum_size = Vector2(p_size, p_size)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5
	match kind:
		"stardust":
			SpaceArt.stardust_icon(self, c, r * 0.95)
		"fuel":
			SpaceArt.fuel_icon(self, c, r * 0.62, true)
		"planet":
			var scale := 0.62 if bool(data.get("ring", false)) else 0.78
			SpaceArt.planet(self, c, r * scale, data, 0.6, 3, known)

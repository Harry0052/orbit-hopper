class_name GameData
extends RefCounted
## Loads the authored JSON content (tuning, planet kinds and star maps, unlock catalog).

static var tuning: Dictionary = {}
static var planets: Dictionary = {}
static var catalog: Dictionary = {}


static func load_all() -> void:
	tuning = read_json("res://data/tuning.json")
	planets = read_json("res://data/planets.json")
	catalog = read_json("res://data/catalog.json")


static func ensure_loaded() -> void:
	if tuning.is_empty():
		load_all()


static func read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: %s is missing or not a JSON object" % path)
		return {}
	return parsed


static func kinds() -> Array:
	ensure_loaded()
	return planets.get("kinds", [])


static func kind(id: String) -> Dictionary:
	for k in kinds():
		if str(k["id"]) == id:
			return k
	return {}


static func sector(id: String) -> Dictionary:
	ensure_loaded()
	for s in planets.get("sectors", []):
		if str(s["id"]) == id:
			return s
	return planets["sectors"][0]


## A fresh galaxy for one run.
static func make_galaxy(seed_value: int, map_id: String = "map_spiral", with_practice: bool = false) -> GalaxyGen:
	ensure_loaded()
	return GalaxyGen.new(seed_value, tuning, planets, map_id, with_practice)

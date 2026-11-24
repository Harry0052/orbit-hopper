class_name Progress
extends RefCounted
## Persistent progression rules: banked stardust, unlocks, bests and the
## discovery book. Pure functions on the save Dictionary; rewards are granted
## exactly once per run (keyed by run id).

const SAVE_VERSION := 1

const DEFAULTS := {
	"stardust": 0,
	"lifetime_stardust": 0,
	"total_runs": 0,
	"total_hops": 0,
	"best_score": 0,
	"best_hops": 0,
	"best_streak": 0,
	"best_by_map": {},
	"discovered": [],
	"kind_visits": {},
	"equipped": {"map": "map_spiral", "suit": "suit_classic", "trail": "trail_spark"},
	"unlocked_content_ids": ["map_spiral", "suit_classic", "trail_spark"],
	"next_run_id": 1,
	"last_banked_run_id": 0,
	"session": {
		"active": false, "run_id": 0, "seed": 1, "map": "map_spiral", "planet": 0,
		"score": 0, "hops": 0, "fuel": 0, "best_streak": 0, "distance": 0, "stardust": 0, "rescues": 0,
		"new_kinds": [], "kind_counts": {},
	},
}
const FREE_IDS: PackedStringArray = ["map_spiral", "suit_classic", "trail_spark"]
const SLOT_LISTS := {"map": "maps", "suit": "suits", "trail": "trails"}
const SESSION_COUNTERS: PackedStringArray = ["planet", "score", "hops", "fuel", "best_streak", "distance", "stardust", "rescues"]


static func sanitize(d: Dictionary) -> void:
	for key in ["stardust", "lifetime_stardust", "total_runs", "total_hops", "best_score", "best_hops", "best_streak", "last_banked_run_id"]:
		d[key] = maxi(0, int(d[key]))
	d["next_run_id"] = maxi(int(d["last_banked_run_id"]) + 1, int(d["next_run_id"]))
	var unlocked: Array = d["unlocked_content_ids"]
	for id in FREE_IDS:
		if not unlocked.has(id):
			unlocked.append(id)
	var equipped: Dictionary = d["equipped"]
	for slot in SLOT_LISTS:
		var id := str(equipped.get(slot, ""))
		if find_item(id).is_empty() or not unlocked.has(id) or slot_of(id) != slot:
			equipped[slot] = str((DEFAULTS["equipped"] as Dictionary)[slot])
	d["discovered"] = _clean_kind_list(d["discovered"])
	d["kind_visits"] = _clean_kind_counts(d["kind_visits"])
	var bests: Dictionary = d["best_by_map"]
	for key in bests.keys():
		if typeof(bests[key]) not in [TYPE_INT, TYPE_FLOAT] or find_item(str(key)).is_empty():
			bests.erase(key)
		else:
			bests[key] = maxi(0, int(bests[key]))
	var session: Dictionary = d["session"]
	for key in SESSION_COUNTERS + PackedStringArray(["run_id"]):
		session[key] = maxi(0, int(session[key]))
	session["new_kinds"] = _clean_kind_list(session["new_kinds"])
	session["kind_counts"] = _clean_kind_counts(session["kind_counts"])
	if find_item(str(session["map"])).is_empty():
		session["map"] = "map_spiral"
		session["active"] = false
	if bool(session["active"]) and int(session["run_id"]) <= int(d["last_banked_run_id"]):
		session["active"] = false


static func _clean_kind_list(value: Variant) -> Array:
	var clean: Array = []
	if typeof(value) == TYPE_ARRAY:
		for id in value:
			if typeof(id) == TYPE_STRING and not clean.has(id) and not GameData.kind(id).is_empty():
				clean.append(id)
	return clean


static func _clean_kind_counts(value: Variant) -> Dictionary:
	var clean := {}
	if typeof(value) == TYPE_DICTIONARY:
		for key in value:
			if typeof(value[key]) in [TYPE_INT, TYPE_FLOAT] and not GameData.kind(str(key)).is_empty():
				clean[str(key)] = maxi(0, int(value[key]))
	return clean


# ---- catalog ---------------------------------------------------------------
static func find_item(id: String) -> Dictionary:
	GameData.ensure_loaded()
	for list_name in SLOT_LISTS.values():
		for item in GameData.catalog.get(list_name, []):
			if str(item["id"]) == id:
				return item
	return {}


static func slot_of(id: String) -> String:
	GameData.ensure_loaded()
	for slot in SLOT_LISTS:
		for item in GameData.catalog.get(SLOT_LISTS[slot], []):
			if str(item["id"]) == id:
				return slot
	return ""


static func items_in(slot: String) -> Array:
	GameData.ensure_loaded()
	return GameData.catalog.get(str(SLOT_LISTS.get(slot, "")), [])


static func owns(d: Dictionary, id: String) -> bool:
	return (d["unlocked_content_ids"] as Array).has(id)


static func equipped_item(d: Dictionary, slot: String) -> Dictionary:
	return find_item(str((d["equipped"] as Dictionary)[slot]))


static func affordable_item(d: Dictionary) -> Dictionary:
	var best: Dictionary = {}
	for slot in SLOT_LISTS:
		for item in items_in(slot):
			if not owns(d, str(item["id"])) and int(item["cost"]) <= int(d["stardust"]):
				if best.is_empty() or int(item["cost"]) < int(best["cost"]):
					best = item
	return best


## Returns "ok", "owned", "poor" or "unknown".
static func purchase(d: Dictionary, id: String) -> String:
	var item := find_item(id)
	if item.is_empty():
		return "unknown"
	if owns(d, id):
		return "owned"
	var cost := int(item["cost"])
	if int(d["stardust"]) < cost:
		return "poor"
	d["stardust"] = int(d["stardust"]) - cost
	(d["unlocked_content_ids"] as Array).append(id)
	return "ok"


static func equip(d: Dictionary, id: String) -> bool:
	var slot := slot_of(id)
	if slot.is_empty() or not owns(d, id):
		return false
	(d["equipped"] as Dictionary)[slot] = id
	return true


# ---- discovery book ------------------------------------------------------------
static func is_discovered(d: Dictionary, kind_id: String) -> bool:
	return (d["discovered"] as Array).has(kind_id)


static func visits(d: Dictionary, kind_id: String) -> int:
	return int((d["kind_visits"] as Dictionary).get(kind_id, 0))


## Kinds the player knows when a run starts or resumes (banked + this session's finds).
static func known_kinds(d: Dictionary, include_session: bool) -> Array:
	var out: Array = (d["discovered"] as Array).duplicate()
	if include_session:
		for id in d["session"]["new_kinds"]:
			if not out.has(id):
				out.append(id)
	return out


# ---- runs --------------------------------------------------------------------
static func seed_for_run(run_id: int) -> int:
	GameData.ensure_loaded()
	return 1 + ((run_id * 7 + 3) % int(GameData.tuning["seed_pool"]))


static func begin_run(d: Dictionary) -> int:
	var run_id := int(d["next_run_id"])
	d["next_run_id"] = run_id + 1
	d["session"] = {
		"active": true, "run_id": run_id, "seed": seed_for_run(run_id), "map": str((d["equipped"] as Dictionary)["map"]), "planet": 0,
		"score": 0, "hops": 0, "fuel": 0, "best_streak": 0, "distance": 0, "stardust": 0, "rescues": 0, "new_kinds": [], "kind_counts": {},
	}
	return run_id


static func checkpoint(d: Dictionary, run_id: int, cp: Dictionary) -> void:
	var session: Dictionary = d["session"]
	if not bool(session["active"]) or int(session["run_id"]) != run_id:
		return
	for key in SESSION_COUNTERS:
		session[key] = int(cp.get(key, session[key]))
	session["new_kinds"] = (cp.get("new_kinds", []) as Array).duplicate()
	session["kind_counts"] = (cp.get("kind_counts", {}) as Dictionary).duplicate()


static func has_resumable_session(d: Dictionary) -> bool:
	var session: Dictionary = d["session"]
	return bool(session["active"]) and int(session["run_id"]) > int(d["last_banked_run_id"]) and int(session["hops"]) > 0


## Pays out a finished run exactly once.
## summary = {run_id, score, hops, best_streak, stardust, map, new_kinds, kind_counts}
static func bank_run(d: Dictionary, summary: Dictionary) -> Dictionary:
	var run_id := int(summary.get("run_id", 0))
	if run_id <= int(d["last_banked_run_id"]):
		return {"banked": false, "stardust": 0, "new_best": false, "discovered": []}
	var dust := maxi(0, int(summary.get("stardust", 0)))
	var score := maxi(0, int(summary.get("score", 0)))
	var hops := maxi(0, int(summary.get("hops", 0)))
	d["last_banked_run_id"] = run_id
	d["stardust"] = int(d["stardust"]) + dust
	d["lifetime_stardust"] = int(d["lifetime_stardust"]) + dust
	d["total_runs"] = int(d["total_runs"]) + 1
	d["total_hops"] = int(d["total_hops"]) + hops
	var new_best := score > int(d["best_score"])
	d["best_score"] = maxi(int(d["best_score"]), score)
	d["best_hops"] = maxi(int(d["best_hops"]), hops)
	d["best_streak"] = maxi(int(d["best_streak"]), int(summary.get("best_streak", 0)))
	var map_id := str(summary.get("map", "map_spiral"))
	var bests: Dictionary = d["best_by_map"]
	bests[map_id] = maxi(int(bests.get(map_id, 0)), hops)
	var found: Array = []
	var book: Array = d["discovered"]
	for id in summary.get("new_kinds", []):
		if typeof(id) == TYPE_STRING and not book.has(id) and not GameData.kind(id).is_empty():
			book.append(id)
			found.append(id)
	var visits_book: Dictionary = d["kind_visits"]
	var counts: Dictionary = summary.get("kind_counts", {})
	for id in counts:
		if not GameData.kind(str(id)).is_empty():
			visits_book[str(id)] = int(visits_book.get(str(id), 0)) + maxi(0, int(counts[id]))
	var session: Dictionary = d["session"]
	if int(session["run_id"]) == run_id:
		session["active"] = false
	return {"banked": true, "stardust": dust, "new_best": new_best, "discovered": found}


static func bank_interrupted(d: Dictionary) -> Dictionary:
	var session: Dictionary = d["session"]
	if not bool(session["active"]):
		return {"banked": false, "stardust": 0, "new_best": false, "discovered": []}
	return bank_run(d, {"run_id": int(session["run_id"]), "score": int(session["score"]), "hops": int(session["hops"]),
		"best_streak": int(session["best_streak"]), "stardust": int(session["stardust"]), "map": str(session["map"]),
		"new_kinds": session["new_kinds"], "kind_counts": session["kind_counts"]})

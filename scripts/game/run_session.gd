class_name RunSession
extends RefCounted
## One run from start (or resume) to the banked result.

var sim: OrbitSim
var galaxy: GalaxyGen
var run_id: int = 0
var seed_value: int = 0
var map_id: String = "map_spiral"
var with_practice: bool = false
var resumed: bool = false
var banked: Dictionary = {}

var _finished: bool = false
var _saved_planet: int = 0


static func start_new(save: Dictionary, practice: bool = false) -> RunSession:
	GameData.ensure_loaded()
	Progress.bank_interrupted(save)
	var s := RunSession.new()
	s.run_id = Progress.begin_run(save)
	var session: Dictionary = save["session"]
	s.seed_value = int(session["seed"])
	s.map_id = str(session["map"])
	s.with_practice = practice
	s.galaxy = GameData.make_galaxy(s.seed_value, s.map_id, practice)
	s.sim = OrbitSim.new(GameData.tuning, s.galaxy, 0, Progress.known_kinds(save, false))
	s.sim.free_rescues = practice
	return s


static func resume(save: Dictionary) -> RunSession:
	GameData.ensure_loaded()
	if not Progress.has_resumable_session(save):
		return start_new(save)
	var session: Dictionary = save["session"]
	var s := RunSession.new()
	s.resumed = true
	s.run_id = int(session["run_id"])
	s.seed_value = int(session["seed"])
	s.map_id = str(session["map"])
	s.galaxy = GameData.make_galaxy(s.seed_value, s.map_id, false)
	s.sim = OrbitSim.new(GameData.tuning, s.galaxy, int(session["planet"]), Progress.known_kinds(save, true))
	s.sim.apply_checkpoint(session)
	s._saved_planet = int(session["planet"])
	return s


## Practice is over: misses cost fuel from here on.
func end_practice() -> void:
	with_practice = false
	sim.free_rescues = false


## Saves a checkpoint when the hopper has reached a new planet. Returns true if it did.
func maybe_checkpoint(save: Dictionary) -> bool:
	if _finished or sim.dead or sim.mode != OrbitSim.Mode.ORBIT or sim.planet_i == _saved_planet or with_practice:
		return false
	_saved_planet = sim.planet_i
	Progress.checkpoint(save, run_id, sim.checkpoint())
	return true


func summary() -> Dictionary:
	return {"run_id": run_id, "score": sim.score, "hops": sim.hops, "best_streak": sim.best_streak, "stardust": sim.stardust,
		"distance": int(sim.distance), "rescues": sim.rescues, "reason": sim.death_reason, "map": map_id,
		"new_kinds": sim.new_kinds.duplicate(), "kind_counts": sim.kind_counts.duplicate()}


func finish(save: Dictionary) -> Dictionary:
	if _finished:
		return banked
	_finished = true
	banked = Progress.bank_run(save, summary())
	return banked


func is_finished() -> bool:
	return _finished

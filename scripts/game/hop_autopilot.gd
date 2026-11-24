class_name HopAutopilot
extends RefCounted
## Reference player: launches when the tangent leads to a new planet further
## on, and only from the middle of the window (so it is not relying on a
## one-tick opening). Used by tests to prove hops are reachable, and by the
## play-test bot.

var sim: OrbitSim
## Ticks either side of "now" that must also succeed before it launches.
var margin_ticks: int = 2
## Only take hops to planets ahead (never back to older ones).
var forward_only: bool = true
var launched: int = 0


func _init(p_sim: OrbitSim, p_margin: int = 2) -> void:
	sim = p_sim
	margin_ticks = p_margin


## Call once per tick before sim.step(). Returns true if it launched.
func act() -> bool:
	if sim.dead or sim.mode != OrbitSim.Mode.ORBIT:
		return false
	if not _good(0.0):
		return false
	var p := sim.current()
	var step := float(p["omega"]) * OrbitSim.DT * float(sim.dir)
	for k in range(1, margin_ticks + 1):
		if not _good(step * float(k)) or not _good(-step * float(k)):
			return false
	launched += 1
	return sim.launch(true)


func _good(angle_offset: float) -> bool:
	var res := sim.outcome_at(sim.angle + angle_offset, sim.radius)
	return bool(res["fresh"]) and (not forward_only or int(res["planet"]) > sim.planet_i)

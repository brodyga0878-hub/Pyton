extends RefCounted
## Analytic departure from a moving orbital port. The same epoch must yield
## the same position, including after a jump, time acceleration or a reload.

const Calendar := preload("res://scripts/mission_calendar.gd")
const Career := preload("res://scripts/pilot_career.gd")
const EXIT := 6.0
const TRANSFER := 27.0
const SPEED := 18.0
const RADIUS := 145.0
const RATE := 0.032


static func minimum_rank(issued: float) -> int:
	# Rotation is pinned to campaign time, independent of the displayed clock.
	return floori(issued / Calendar.SECONDS_PER_DAY) % 3


static func terms(sim: RefCounted, issued: float, port: int, opens: float) -> Dictionary:
	var rank := minimum_rank(issued)
	var qualified: bool = int(sim.career.status().combat_rank) >= rank
	var gate := "без ограничений" if rank == 0 else "от «%s»" % Career.COMBAT_TITLES[rank]
	return {"port": port, "registration": "РК-408", "departure": issued + opens, "min_rank": rank,
		"qualified": qualified, "text": "РК-408 · %s · вылет %s · %s" % [
			sim.target_name(port), sim.calendar_stamp(issued + opens), gate]}


static func sample(sim: RefCounted, port: int, target: int, elapsed: float) -> Dictionary:
	var axis: Vector3 = sim.station_axis(port)
	var drift: Vector3 = sim.target_velocity(port)
	var exit: Vector3 = sim.dock_hatch_position(port) + axis * SPEED * minf(elapsed, EXIT)
	if elapsed < EXIT:
		return {"position": exit, "velocity": drift + axis * SPEED, "phase": "launch"}
	var phase := (elapsed - EXIT - TRANSFER) * RATE
	var offset := Vector3(cos(phase) * RADIUS, sin(phase) * 21.0, sin(phase) * RADIUS)
	var tangent := Vector3(-sin(phase) * RADIUS, cos(phase) * 21.0, cos(phase) * RADIUS) * RATE
	var end: Vector3 = sim.target_position(target) + offset
	var velocity: Vector3 = sim.target_velocity(target) + tangent
	if elapsed >= EXIT + TRANSFER:
		return {"position": end, "velocity": velocity, "phase": "orbit"}
	# Carry both moving endpoints through the derivative. The lateral bend
	# clears the station ring when turning back towards the asteroid.
	var t := (elapsed - EXIT) / TRANSFER
	var u := 1.0 - t
	var weight := t * t * (3.0 - 2.0 * t)
	var bend := Vector3.UP * 180.0
	var lead := axis * SPEED * TRANSFER
	return {"position": exit.lerp(end, weight) + lead * t * u * u + bend * (16.0 * t * t * u * u),
		"velocity": drift.lerp(velocity, weight) + ((end - exit) * (6.0 * t * u) +
			lead * u * (1.0 - 3.0 * t) + bend * (32.0 * t * u * (1.0 - 2.0*t))) / TRANSFER,
		"phase": "transfer"}

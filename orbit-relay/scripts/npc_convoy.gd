extends RefCounted
## Local-frame encounter between a merchant, an escort and a raider.
## A 20 s encounter takes at most 40 guidance updates, even when the
## player arrives after years of fast travel. Read-only samples interpolate
## that trajectory; drawing more often never deals a second hit.
const Fit := preload("res://scripts/npc_loadout.gd")
const START := 40.0
const STEP := 0.5
const ROLES := ["trader", "patrol", "raider"]
const MAX_RANGE := 260.0
const BREAK_OFF := 42.0
const REENGAGE := 75.0
const CRITICAL := 32.0
const SHIELD_UNIT := 24.0

var system: int
var cycle: int
var leave: float
var reason := "fuel"
var volleys: Array[Dictionary] = []
var _frames: Array[Dictionary] = []
var _ships := {}
var _side: float
var _hold := 0
var _shield := 0.0


func _init(region: int, shift: int, lanes: Dictionary, profile: Dictionary, distractions: Array = []) -> void:
	system = region
	cycle = shift
	leave = float(profile.leave)
	reason = "fuel" if leave < 60.0 else "return"
	_side = 1.0 if (region ^ shift) & 1 else -1.0
	for role: String in ROLES:
		var fit := Fit.plan(system, cycle, role)
		var hull := Fit.Fit.ship(fit.model)
		var lane: Dictionary = lanes[role]
		var power := Fit.LASERS.find(fit.laser)
		var patrol := role == "patrol"
		var shield := SHIELD_UNIT * int(fit.generators)
		var acceleration := 7.0 + 8.0 * float(fit.mobility)
		if role == "raider":
			_shield = shield
			_hold = maxi(0, int(hull.mass + hull.capacity - fit.mass))
		_ships[role] = {
			"position":lane.position, "velocity":lane.velocity, "forward":lane.forward,
			"mode":"escort" if patrol else "approach", "victim":"", "shield":shield,
			"hull":100.0, "cargo":fit.cargo, "mobility":fit.mobility, "accel":acceleration,
			"cadence":clampf(4.0 / float(fit.mobility), 2.8, 5.0) if patrol else profile.cadence,
			"fire":5.0 + power if patrol else float(profile.transport_damage),
			"ready":START + (4.0 if patrol else 1.5),
		}
	for i in range(41):
		var time := START + i * STEP
		if time > leave + STEP:
			break
		_update(time, distractions)
		_remember()
		if time >= leave:
			break
		_move()


func _update(time: float, distractions: Array) -> void:
	if time >= leave:
		return
	var raider: Dictionary = _ships.raider
	var trader: Dictionary = _ships.trader
	var patrol: Dictionary = _ships.patrol
	var distance := Vector3(raider.position).distance_to(trader.position)
	var guard := Vector3(raider.position).distance_to(patrol.position)
	# F750, F751. Leave formation to intercept, then fly independently.
	patrol.victim = "raider"
	trader.victim = "raider"
	trader.mode = "flee" if distance > 100.0 else "dodge"
	# A nearby escort becomes a higher priority once it opens fire.
	raider.victim = "patrol" if guard < 100.0 and patrol.ready > START + 4.0 and guard < distance * 0.82 else "trader"
	for role: String in ["patrol", "raider"]:
		var ship: Dictionary = _ships[role]
		var target: Dictionary = _ships[ship.victim]
		var delta: Vector3 = target.position - ship.position
		var gap := delta.length()
		# F753, F756. Do not flip modes on alternate sides of one threshold.
		if gap < BREAK_OFF or (ship.mode == "dodge" and gap < REENGAGE):
			ship.mode = "dodge"
		elif gap > 155.0:
			ship.mode = "intercept"
		else:
			ship.mode = "attack"
		if role == "raider" and _distracted(time, distractions):
			ship.mode = "divert"
		if ship.mode in ["dodge", "divert"] or time < float(ship.ready) or gap > MAX_RANGE:
			continue
		# F754 uses a 0x20000000 fix15 dot threshold. Do not shoot a
		# friendly ship crossing the line between the escort and the pirate.
		if Vector3(ship.forward).dot(delta.normalized()) <= 0.5:
			continue
		if role == "patrol" and Geometry3D.get_closest_point_to_segment(trader.position, ship.position, target.position).distance_to(trader.position) < 14.0:
			continue
		ship.ready = time + float(ship.cadence)
		var energy := float(ship.fire)
		if ship.victim == "trader" and gap < 150.0:
			energy *= 4.0 if target.hull < 60.0 else 2.0
		var absorbed := minf(energy, target.shield)
		target.shield -= absorbed
		target.hull = maxf(0.0, target.hull - (energy - absorbed))
		volleys.append({"time":time, "from":role, "to":ship.victim, "damage":energy})
		if ship.victim == "raider" and target.hull <= CRITICAL:
			leave = time
			reason = "damaged"
			return
		if target.hull <= 0.0:
			target.cargo = 0
			leave = time
			reason = "lost"
			return
	# A transport under sustained fire may surrender part of its cargo.
	# This is a transfer between these two holds, not a market delivery.
	var covered: bool = guard < 130.0 and patrol.hull > 65.0 and patrol.mode != "dodge"
	if not covered and trader.hull <= 65.0 and distance <= 90.0 and _hold > 0 and trader.cargo > 0 and raider.mode != "divert":
		var taken := mini(_hold, mini(4, int(trader.cargo)))
		trader.cargo -= taken
		raider.cargo += taken
		leave = time
		reason = "loot"


func _distracted(time: float, distractions: Array) -> bool:
	for stamp: float in distractions:
		if stamp <= time and time < stamp + float(_ships.raider.cadence):
			return true
	return false


func _move() -> void:
	# Solve all three controls from the same world instant. Lead time,
	# acceleration and turn radius depend on the actual fitted ship.
	var controls := {}
	for role: String in ROLES:
		var ship: Dictionary = _ships[role]
		var target: Dictionary = _ships[ship.victim]
		var delta: Vector3 = target.position - ship.position
		var distance := delta.length()
		var direction := delta.normalized()
		var side := direction.cross(Vector3.UP).normalized() * _side
		var speed := 17.0 + float(ship.mobility) * 14.0
		var desired: Vector3
		if role == "trader":
			var safe := Vector3(-1, 0.12, -0.25).normalized()
			desired = (safe - direction * 0.60 + side * (0.85 if ship.mode == "dodge" else 0.25)).normalized() * speed
		elif ship.mode == "dodge":
			desired = (-direction + side * 0.85 + Vector3.UP * 0.3).normalized() * speed
		else:
			var ahead: Vector3 = target.velocity * minf(1.75, distance / speed)
			var pursuit := delta + ahead
			var flank := 0.32 if role == "patrol" else -0.18
			desired = (pursuit.normalized() + side * flank).normalized() * speed
		# Collision avoidance applies even to the third, non-targeted ship.
		for other: String in ROLES:
			if other == role:
				continue
			var near: Vector3 = _ships[other].position - ship.position
			var closing: Vector3 = ship.velocity - _ships[other].velocity
			if near.length() < 65.0 and near.dot(closing) > 0.0:
				var avoid := (closing * 1.2 - near).normalized()
				desired += avoid * speed * (1.0 - smoothstep(25.0, 65.0, near.length()))
		desired = desired.limit_length(speed)
		var aim := desired.normalized() if role == "trader" or ship.mode == "dodge" else direction
		var forward: Vector3 = ship.forward
		var axis := forward.cross(aim)
		if axis.length_squared() > 0.000001:
			var turn := minf(forward.angle_to(aim), STEP * (0.8 + float(ship.mobility)))
			forward = forward.rotated(axis.normalized(), turn).normalized()
		else:
			forward = aim
		controls[role] = {"forward":forward, "velocity":Vector3(ship.velocity).move_toward(desired, float(ship.accel) * STEP)}
	for role: String in ROLES:
		var ship: Dictionary = _ships[role]
		var control: Dictionary = controls[role]
		ship.position += (ship.velocity + control.velocity) * (0.5 * STEP)
		ship.velocity = control.velocity
		ship.forward = control.forward


func _remember() -> void:
	var frame := {}
	for role: String in ROLES:
		frame[role] = _ships[role].duplicate()
	_frames.append(frame)


func sample(role: String, phase: float) -> Dictionary:
	var step := clampf((phase - START) / STEP, 0.0, _frames.size() - 1.0)
	var i := floori(step)
	var here: Dictionary = _frames[i][role].duplicate()
	if i + 1 < _frames.size():
		var then: Dictionary = _frames[i+1][role]
		var part := step - i
		var velocity := Vector3(here.velocity).lerp(then.velocity, part)
		here.position += (here.velocity + velocity) * (part * STEP * 0.5)
		here.velocity = velocity
		here.forward = Vector3(here.forward).lerp(then.forward, part).normalized()
	return here


func damage_to_raider(until: float) -> float:
	var total := 0.0
	for shot: Dictionary in volleys:
		if shot.time > until:
			break
		if shot.to == "raider":
			total += float(shot.damage)
	return total


# External fire cannot retroactively credit earlier volleys. Reconsider
# withdrawal when an escort hit crosses the threshold after the last impact.
func critical_at(external: float, after: float) -> float:
	var remaining := 100.0 + _shield - external
	for shot: Dictionary in volleys:
		if shot.to == "raider":
			remaining -= float(shot.damage)
			if shot.time >= after and remaining <= CRITICAL:
				return float(shot.time)
	return leave

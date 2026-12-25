extends RefCounted
## A convoy is regenerated from the port schedule. Fuel and the withdrawal
## threshold use its local clock, including while the pilot is elsewhere.
const Fit := preload("res://scripts/dos_outfitting.gd")
# F773/F774. D6262 fuel floor, D6264 laser shares (trader, police,
# raider), D6265 mass thresholds and D6260 missile class by wealth.
const FUEL := [0, 1, 1, 5, 10, 20, 40, 60, 80, 80, 8, 0, 0, 0]
const LASER_SHARE := {"trader": 12, "patrol": 178, "raider": 153}
const LASERS := [21, 28, 33, 38, 43, 45, 52]
const MISSILES := [0, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 3, 3, 3, 4]
const MODELS := {"trader": [38, 57, 59, 62], "patrol": [30, 34, 24, 25], "raider": [23, 27, 36, 43]}


static func plan(system: int, cycle: int, role: String) -> Dictionary:
	var seed_value := posmod(system + 3 * cycle, 4)
	var model: int = MODELS[role][seed_value]
	var ship := Fit.ship(model)
	var free := Fit.available_mass(model, ship.drive)
	var drive_mass := int(ship.capacity) - free
	var roll := hash([system, cycle, role]) & 0x7fffffff
	var wealth := (roll >> 6) & 0xffff
	var fuel := mini(free, maxi(int(FUEL[ship.drive]), 3 + seed_value))
	free -= fuel
	var equipment: Array[int] = []
	var laser := 21
	var allocation := ((int(LASER_SHARE[role]) + roll % 51) * free) >> 8
	for item: int in LASERS:
		if int(Fit.equipment(item).mass) > allocation:
			break
		laser = item
	if ship.guns > 0 and free >= Fit.equipment(laser).mass:
		equipment.append(laser)
		free -= int(Fit.equipment(laser).mass)
	# F773 uses double random reduction for screen strength. Keep discrete
	# generators here as they are also available to the player by weight.
	var screen := mini(300, free) >> (4 if role == "trader" else 2)
	screen = (screen * wealth) >> 16
	screen = (screen * (roll & 255) * ((roll >> 17) & 255)) >> 16
	var generators := mini(3, screen >> 1)
	for i in range(generators):
		equipment.append(27)
		free -= int(Fit.equipment(27).mass)
	var ecm := (wealth * ((roll >> 10) & 0xffff)) >> 16
	if free >= 2 and ecm >= 0x4000:
		equipment.append(39 if ecm >= 0xc000 else 23)
		free -= 2
	var missile := int(MISSILES[wealth >> 12])
	var rails := mini(free, (roll >> 9) % (int(ship.missiles) + 1)) if missile >= 2 else 0
	for i in range(rails):
		equipment.append(missile)
		free -= 1
	var cargo := floori(0.85 * free) if role == "trader" else 0
	var loaded := int(ship.mass) + int(ship.capacity) - free + cargo
	var mobility := clampf(float(ship.thrust) / loaded / 160.0, 0.45, 1.65)
	var burn := 0.045 + 0.005 * clampf(float(loaded) / ship.mass, 1.0, 2.0)
	var leave := clampf((fuel - 0.5) / burn, 42.0, 60.0)
	return {"model": model, "name": ship.name, "drive": ship.drive, "drive_mass": drive_mass, "equipment": equipment,
		"mass": loaded, "cargo": cargo, "fuel_initial": fuel, "burn": burn, "leave": leave,
		"mobility": mobility, "crew": ship.crew, "laser": laser, "missile_type": missile if rails else 0, "missiles": rails, "generators": generators}


static func current(system: int, cycle: int, role: String, phase: float) -> Dictionary:
	var state := plan(system, cycle, role)
	state.fuel = maxf(0.0, float(state.fuel_initial) - float(state.burn) * minf(phase, state.leave))
	state.mass = float(state.mass) - state.fuel_initial + state.fuel
	return state


static func combat(system: int, cycle: int, presets: Dictionary) -> Dictionary:
	var plan_data := plan(system, cycle, "raider")
	var shielded: bool = 27 in plan_data.equipment
	var result: Dictionary = presets["screened" if shielded else "flanker"].duplicate()
	result.name = plan_data.name
	result.weapon = Fit.equipment(plan_data.laser).name
	result.cadence = clampf(result.cadence / plan_data.mobility, 1.4, 4.2)
	result.damage = 4.0 + 2.0 * LASERS.find(plan_data.laser)
	result.shield = 24.0 * plan_data.generators
	result.hardened = 39 in plan_data.equipment
	result.transport_damage = result.damage + 1.0
	result.reaction_range = (210.0 if result.hardened else 140.0 if 23 in plan_data.equipment else 0.0) * plan_data.mobility
	result.leave = plan_data.leave
	return result


# Intercept with the projectile model used by CombatSystems. Choose the first
# positive crossing of the expanding sphere, including equal-speed targets.
static func intercept(source: Vector3, target: Vector3, velocity: Vector3, speed: float, lifetime: float) -> Vector3:
	var d := target - source
	var a := velocity.length_squared() - speed * speed
	var b := d.dot(velocity)
	var c := d.length_squared()
	var disc := b * b - a * c
	if disc < 0.0 or c < 0.000001:
		return Vector3.INF
	var divisor := sqrt(disc) - b
	if divisor <= 0.0:
		return Vector3.INF
	var t := c / divisor
	return target + t * velocity if t <= lifetime else Vector3.INF

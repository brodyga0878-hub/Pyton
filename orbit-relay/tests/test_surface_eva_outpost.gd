extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Session := preload("res://scripts/session_io.gd")
const BODY := Catalog.GROUND_BODY

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_surface_visit()
	for message: String in _failures:
		printerr(message)
	print("Surface walk and outpost: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_surface_visit() -> void:
	var pilot := Flight.new()
	_expect(not pilot.eva_action("exit") and not pilot.surface_outpost_action("beacon"),
		"Orbital docking does not offer a ground walk or surface building")
	pilot.system_id = Catalog.VELAR_SYSTEM
	pilot.docked = 10
	pilot.target = 10
	pilot._port_account.anchor(10, pilot.orbit_time)
	if not _expect(pilot.mining.insert_cargo("ore", 15) and pilot.mining.insert_cargo("circuits", 6)
		and Fixture.launch(pilot) and _land(pilot), "Touchdown succeeds on rotating Lazur with enough materials in the hold"):
		return
	var old := pilot.snapshot()
	old.schema = 80
	old.erase("surface_eva")
	old.erase("surface_outpost")
	var cold := Flight.new()
	_expect(cold.restore(old) and cold.landed_site == BODY and not cold.eva_status().active,
		"An older landed voyage restores normally without a player outside")
	if not _expect(pilot.eva_action("exit") and pilot.eva_status().active and pilot.eva_status().can_board
		and not pilot.dock_action() and pilot.landed, "Walking begins near the hatch and blocks a normal lift-off command"):
		return
	_expect(not pilot.surface_outpost_action("beacon"), "The beacon cannot be placed inside the landing and approach clearance")
	for _stride in range(90):
		pilot.eva_move(0.10, Vector2(0.0, -1.0), 0.0)
		if pilot.surface_outpost_status().can_build_beacon:
			break
	if not _expect(pilot.eva_status().distance >= 11.0 and not pilot.eva_action("board")
		and pilot.surface_outpost_action("beacon") and pilot.surface_outpost_action("warehouse"),
		"Use the walking controls to reach a clear site and build both stages without boarding remotely"):
		return
	_expect(pilot.mining.cargo_amount("ore") == 3 and pilot.mining.cargo_amount("circuits") == 0
		and not pilot.surface_outpost_action("warehouse"), "Each construction bill is paid once")
	_expect(pilot.surface_outpost_action("store", "ore", 3) and not pilot.surface_outpost_action("store", "ore", 1)
		and pilot.mining.cargo_amount("ore") == 0 and pilot.surface_outpost_status().stock.ore == 3,
		"Personal cargo moves into the persistent stock exactly once")
	var before := pilot.surface_outpost_status()
	pilot.update(10.0, Vector2.ZERO, 0.0, false, false)
	var after := pilot.surface_outpost_status()
	var local: Transform3D = after.local_transform
	var world := pilot.target_position(BODY) + Terrain.spin_basis(BODY, pilot.orbit_time) * local.origin
	_expect(after.position.distance_to(before.position) > 0.5 and after.position.distance_to(world) < 0.002
		and after.near, "The pilot and the warehouse remain together on moving, rotating terrain")
	var state := pilot.snapshot()
	if not _expect(Session.save_state(state) == OK and cold.restore(Session.load_state())
		and cold.eva_status().active and cold.surface_outpost_status().stage == 2
		and cold.surface_outpost_status().stock.ore == 3 and cold.surface_outpost_status().position.distance_to(world) < 0.002,
		"A disk reload keeps the pilot on foot, the local footprint and stored cargo"):
		return
	var invalid := state.duplicate(true)
	invalid.surface_eva.direction = [0.0, 0.0, -1.0]
	var stable := cold.snapshot()
	_expect(not cold.restore(invalid) and cold.snapshot() == stable, "A forged walk beyond the tether is rejected atomically")
	_expect(cold.surface_outpost_action("withdraw", "ore", 2) and cold.mining.cargo_amount("ore") == 2
		and cold.surface_outpost_status().stock.ore == 1, "Stored ore can be collected later")
	for _stride in range(135):
		cold.eva_move(0.10, Vector2(0.0, 1.0), 0.0)
		if cold.eva_status().can_board:
			break
	_expect(cold.eva_action("board") and cold.dock_action() and not cold.landed
		and cold.surface_outpost_status().active and not cold.surface_outpost_action("withdraw", "ore", 1),
		"Return to the hatch, take off, and leave the remote stock at the base")
	if not _expect(cold.surface_outpost_action("route") and cold.autopilot and cold.target == BODY
		and cold._outpost_approach != Vector3.ZERO, "The base can be selected again from flight and guides the pilot to a neighboring clear patch"):
		return
	for _frame in range(9600):
		cold.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if cold.landed:
			break
	_expect(cold.landed and cold.landed_site == BODY and cold.surface_outpost_status().stock.ore == 1,
		"A genuine autopilot return lands within walking distance of the same stocked base")


func _land(pilot: Flight) -> bool:
	var spot := Vector3(0.44, 0.12, 0.89).normalized()
	var spin := Terrain.spin_basis(BODY, pilot.orbit_time)
	var patch := Terrain.point(BODY, spot)
	var vertical := spin * Terrain.normal(BODY, spot)
	if not pilot.select_target(BODY):
		return false
	pilot.position = pilot.target_position(BODY) + spin * patch + vertical * 6.0
	pilot.velocity = pilot.surface_velocity(BODY, pilot.position)
	var aim := -vertical
	pilot.yaw = atan2(-aim.x, -aim.z)
	pilot.pitch = asin(aim.y)
	pilot.gear_deployed = true
	pilot.gear_extension = 1.0
	return pilot.dock_action()


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

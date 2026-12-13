extends SceneTree
## The capture decision, dashboard and swept collision share the same envelope.

const Flight := preload("res://scripts/flight_sim.gd")
const Hull := preload("res://scripts/station_hull.gd")
const Access := preload("res://scripts/dock_access.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const PORT := 1
const STEP := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_geometry()
	_test_capture()
	_test_rim()
	_test_autopilot()
	print("Hatch clearance: %d checks, %d failures" % [_checks, _failures.size()])
	for message in _failures:
		printerr(message)
	quit(0 if _failures.is_empty() else 1)


func _test_geometry() -> void:
	var size := Hull.half_extents("courier", 0.0)
	var offset := Vector2(2.42, 0.0)
	var straight := Hull.hatch_clearance(offset, Basis.IDENTITY, size)
	var tilted := Hull.hatch_clearance(offset, Basis(Vector3.UP, 0.14), size)
	_expect(straight > 0.0 and tilted < 0.0, "A long nose and tail affect passage even at a legal yaw")
	var broadside := Vector2(2.70, 0.0)
	var rolled := Hull.hatch_clearance(broadside, Basis(Vector3.BACK, PI * 0.5), size)
	_expect(rolled > 0.0 and Hull.hatch_clearance(broadside, Basis.IDENTITY, size) < 0.0,
		"The projected width follows roll instead of using a hull-independent sphere")
	_expect(Hull.hatch_clearance(Vector2(0, 3.0), Basis.IDENTITY, size) > 0.0
		and Hull.hatch_clearance(Vector2(0, 3.0), Basis.IDENTITY, Hull.half_extents("courier", 1.0)) < 0.0,
		"Deployed gear enlarges the silhouette at a surface hangar")
	var edge := Vector3(2.9, 0.0, 4.0)
	var across := edge + Vector3.FORWARD * 8.0
	_expect(Hull.hatch_blocked(edge, across, Basis.IDENTITY, size, true),
		"A single step across the whole aperture still contacts the open rim")
	_expect(not Hull.hatch_blocked(across, edge, Basis.IDENTITY, size, false),
		"A shutter cannot trap an outbound ship")
	_expect(not Hull.hatch_blocked(Vector3(9, 0, 4), Vector3(9, 0, -4), Basis.IDENTITY, size, false),
		"A pass outside the ring does not count as an unauthorized entry")
	_expect(Hull.hatch_blocked(Vector3(0, 0, 0.5), Vector3(3.0, 0, 0.5), Basis.IDENTITY, size, true),
		"Drifting sideways while straddling a hatch contacts its rim")
	_expect(Hull.hatch_blocked(Vector3(9, 0, 0.5), Vector3(0, 0, 0.5), Basis.IDENTITY, size, true),
		"A sideways approach from outside the ring cannot bypass the rim")
	_expect(not Hull.hatch_blocked(Vector3(2.9, 0, 0.5), Vector3(2.4, 0, 0.5), Basis.IDENTITY, size, true),
		"A grazed hull already in the aperture may translate back towards the axis")


func _approach(id: String) -> Flight:
	var pilot := Flight.new()
	if id != Ships.STARTER_HULL:
		_expect(pilot._activate_yard_hull(id), "Select " + id)
	Fixture.launch(pilot)
	pilot.select_target(PORT)
	pilot.position = pilot.target_gate(PORT)
	pilot.velocity = pilot.target_velocity(PORT)
	pilot.yaw = 0.0
	pilot.roll = pilot.station_angle(PORT)
	return pilot


func _cleared(id: String) -> Flight:
	var pilot := _approach(id)
	_expect(pilot.dock_clearance_action(), "Reserve a traffic slot for " + id)
	pilot.update(float(pilot.dock_access_status(PORT).wait) + STEP, Vector2.ZERO, 0.0, false, false)
	_expect(pilot.dock_access_status(PORT).ready, "Wait until the leaves fully open for " + id)
	pilot.roll = pilot.station_angle(PORT)
	pilot.velocity = pilot.target_velocity(PORT)
	return pilot


func _test_capture() -> void:
	var small := _cleared("lumen")
	var large := _cleared("breakwater")
	for pilot: Flight in [small, large]:
		pilot.position = pilot.docking_position(PORT) + pilot.attitude() * Vector3(2.1, 0.0, 5.0)
	var wide := large.docking_guidance()
	_expect(small.docking_guidance().ok and small.dock_action() and small.docked == PORT,
		"A narrow scout can secure capture at a two-metre offset")
	_expect(wide.position_ok and wide.aim_ok and wide.roll_ok and not wide.hull_clear and wide.hatch_margin < 0.0
		and not wide.ok and "край" in wide.reason and not large.dock_action() and large.docked < 0,
		"A carrier with the same centre and permit cannot clip the ring by requesting capture")
	var pilot := _cleared("courier")
	var frame := pilot.attitude()
	pilot.position = pilot.docking_position(PORT) + frame * Vector3(2.45, 0.0, 5.0)
	pilot._set_orientation((frame * Basis(Vector3.UP, 0.14)).get_rotation_quaternion())
	var turn := pilot.docking_guidance()
	_expect(turn.aim_ok and turn.roll_ok and not turn.hull_clear and not pilot.dock_action(),
		"An otherwise legal tilt fails on the moving dock when a corner would touch")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true))
	var restored := Flight.new()
	_expect(restored.restore(saved) and not restored.docking_guidance().hull_clear and not restored.dock_action(),
		"Loading an off-axis approach keeps the permit but cannot bypass its physical limits")
	restored._set_orientation(frame.get_rotation_quaternion())
	_expect(restored.docking_guidance().ok and restored.dock_action(), "Correcting the yaw restores capture")


func _test_rim() -> void:
	var pilot := _cleared("breakwater")
	pilot.position = pilot.dock_hatch_position(PORT) + pilot.attitude() * Vector3(2.1, 0, 0.04)
	pilot.velocity = pilot.target_velocity(PORT) + Vector3.FORWARD * 4.0
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_expect(pilot.docking_guidance().axis_distance > Access.HATCH_AXIS_OFFSET and pilot.speed_relative_to(PORT) < 0.1
		and "обода" in pilot.status_message and pilot.ship.hull == 100.0,
		"A slow edge contact stops the whole ship in front of an authorized open hatch")
	pilot.velocity = pilot.target_velocity(PORT) + Vector3.BACK * 4.0
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_expect(pilot.docking_guidance().axis_distance > Access.HATCH_AXIS_OFFSET + 0.07,
		"The ship can immediately back out to realign")


func _test_autopilot() -> void:
	_expect(Ships.HULLS.size() == 45, "All shipyard hulls are under test")
	for id: String in Ships.HULLS:
		var extended := Hull.half_extents(id, 1.0)
		_expect(extended.length() <= Hull.MAX_HULL_REACH and
			Hull.hatch_clearance(Vector2.ZERO, Basis.IDENTITY, extended) > 0.0,
			"Fully deployed landing gear fits centred and stays inside the sweep limit on " + id)
		var pilot := _approach(id)
		pilot.roll = wrapf(pilot.roll + 0.9, -PI, PI)
		pilot.position += Vector3(1.0, 0.3, 0.0)
		pilot.set_autopilot(true)
		var authorized := false
		var inside := false
		for i in range(1200):
			if not pilot.autopilot:
				break
			if pilot.position.distance_squared_to(pilot.dock_hatch_position(PORT)) < 1.0:
				var guide := pilot.docking_guidance()
				authorized = authorized or (guide.cleared and guide.hull_clear)
				inside = inside or guide.crossed_hatch
			pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		_expect(authorized and inside and pilot.docked == PORT and pilot.ship.hull == 100.0,
			"Autopilot traverses the moving hatch without a collision on %s (%s)" % [id, pilot.status_message])


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

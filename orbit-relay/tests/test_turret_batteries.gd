extends SceneTree

const Combat := preload("res://scripts/combat_systems.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const Patrol := preload("res://scripts/patrol_encounter.gd")
const UpperFocus := "combat_turret_upper_focus"
const UpperPulse := "combat_turret_upper_pulse"
const LowerPulse := "combat_turret_lower_pulse"
const LowerRemove := "combat_turret_lower_remove"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_services_and_migration()
	_test_live_guns()
	for failure in _failures:
		printerr(failure)
	print("Independent turret batteries: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_services_and_migration() -> void:
	var flight := Flight.new()
	flight.credits = 12000
	var balance := flight.credits
	_expect(flight.service_action(UpperFocus) and flight.credits == balance - Combat.FOCUS_COST
		and flight.combat.weapon == Combat.PULSE and not flight.combat.focus_owned,
		"Buying an upper laser does not purchase or activate a nose upgrade")
	_expect(flight.service_offer(UpperPulse).stored and flight.service_offer(UpperPulse).cost == 0
		and not flight.service_offer(UpperFocus).allowed,
		"Replacement stores the previous laser and refuses repeat purchases for the fitted type")
	var quote := flight.shipyard_catalog_offer("outline")
	_expect(quote.purchase_ok and quote.stores_turrets.size() == 2 and flight.shipyard_action("catalog_purchase", "outline"),
		"The normal shipyard previews stowing both guns when purchasing a turretless hull")
	_expect(not flight.service_offer(UpperFocus).compatible and not flight.service_action(UpperFocus)
		and not flight.service_action(LowerPulse), "A turretless hull cannot install reserved guns")
	var saved := JSON.parse_string(JSON.stringify(flight.snapshot(), "", true, true)) as Dictionary
	var reopened := Flight.new()
	_expect(reopened.restore(saved) and reopened.snapshot().turret_batteries == flight.snapshot().turret_batteries,
		"A cold schema 79 reload preserves separately owned lasers in reserve")
	var hangar := reopened.shipyard_storage()
	if _expect(not hangar.is_empty() and reopened.shipyard_action("switch", str(hangar[0].id)),
		"Retrieve the actual starting hull through the hangar"):
		balance = reopened.credits
		_expect(reopened.combat_equipment_status().turrets.upper.weapon.is_empty()
			and reopened.service_offer(UpperFocus).allowed and reopened.service_offer(UpperFocus).cost == 0
			and reopened.service_action(UpperFocus) and reopened.service_action(LowerPulse) and reopened.credits == balance,
			"Refitting each recovered gun is explicit and free, with no new nose acquisition")
	var stable := reopened.snapshot()
	var malformed := saved.duplicate(true)
	malformed.turret_batteries.fitted.upper = {"weapon": Combat.PULSE, "heat": 0.0, "ready_at": 0.0}
	_expect(not reopened.restore(malformed) and reopened.snapshot() == stable,
		"An impossible mounted gun on a bare hull is rejected atomically")
	malformed = stable.duplicate(true)
	malformed.turret_batteries.reserve[Combat.PULSE] = 3
	_expect(not reopened.restore(malformed) and reopened.snapshot() == stable,
		"An impossible reserve count does not duplicate laser ownership")
	malformed = stable.duplicate(true)
	malformed.turret_batteries.fitted.upper.ready_at = reopened.orbit_time + 2.0
	_expect(not reopened.restore(malformed) and reopened.snapshot() == stable,
		"A malformed future battery timer is rejected without changing the prior voyage")
	malformed = stable.duplicate(true)
	malformed.erase("turret_batteries")
	_expect(not reopened.restore(malformed), "The current schema requires a complete battery record")
	_expect(reopened.service_action("combat_focus"), "Buy the previously supported nose laser separately")
	var old := reopened.snapshot()
	old.schema = 78
	old.erase("turret_batteries")
	_expect(flight.restore(old) and flight.combat.weapon == Combat.FOCUS and flight.combat.focus_owned
		and flight.combat_equipment_status().turrets.upper.weapon == Combat.PULSE
		and flight.combat_equipment_status().turrets.lower.weapon == Combat.PULSE,
		"Schema 78 retains nose ownership while initializing serviceable lasers on its supported turrets")


func _test_live_guns() -> void:
	var pilot := Flight.new()
	pilot.credits = 2000
	if not _expect(pilot.service_action(UpperFocus) and pilot.service_action(LowerRemove)
		and pilot.patrol_action() and Fixture.launch(pilot), "Fit the long-range upper gun and depart on a normal patrol"):
		return
	pilot.position = pilot.patrol.signal_position(pilot) + Vector3.BACK * 108.0
	pilot.velocity = Vector3.ZERO
	for _frame in range(35):
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.patrol.phase == Patrol.ENGAGED, "The live patrol supplies a target"):
		return
	var contact: Dictionary = pilot.patrol.contacts(pilot)[0]
	pilot.position = Vector3(contact.position) + Vector3.BACK * 330.0
	pilot.yaw = 0.0
	pilot.pitch = 0.0
	pilot.roll = 0.0
	var lower := _pose(pilot, contact.position, -1.5)
	var upper := _pose(pilot, contact.position, 1.5)
	var health := pilot.patrol.enemy_hull
	_expect(not pilot.combat_status(lower).installed and pilot.fire_status(lower).reason == FlightText.text("COMBAT_TURRET_EMPTY_HINT")
		and not pilot.fire_action(lower) and pilot.patrol.enemy_hull == health and not pilot.service_action(LowerPulse),
		"An empty mount cannot fire or receive a gun away from port")
	_expect(not pilot.fire_status().ok and pilot.fire_status(upper).ok
		and pilot.fire_status(upper).range_bonus == float(Combat.PROFILES[Combat.FOCUS].range_bonus),
		"The fitted upper weapon applies its own range to a real contact")
	_expect(pilot.fire_action(upper) and not pilot.fire_action(upper) and pilot.combat.heat == 0.0
		and pilot.combat_status(upper).heat == float(Combat.PROFILES[Combat.FOCUS].heat),
		"The upper shot consumes its own heat and cooldown and does not heat the nose")
	pilot.position = Vector3(contact.position) + Vector3.BACK * 108.0
	_expect(not pilot.patrol.fire_status(pilot).ok and pilot.fire_action()
		and pilot.combat.heat == float(Combat.PROFILES[Combat.PULSE].heat),
		"A ready nose gun fires even during the last turret shot's legacy patrol delay")
	upper = _pose(pilot, contact.position, 1.5)
	var cold := Flight.new()
	var snapshot := JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true)) as Dictionary
	_expect(cold.restore(snapshot) and cold.combat_status(upper).heat == pilot.combat_status(upper).heat
		and not cold.fire_status(upper).ok and not cold.fire_status().ok,
		"Reloading does not clear a turret's heat or permit an instant second shot")
	pilot._advance_background_clock(Combat.PROFILES[Combat.PULSE].cooldown + 0.01)
	_expect(pilot.fire_status().ok and not pilot.fire_status(upper).ok,
		"The faster nose recharge finishes before the independently fitted upper laser")


func _pose(flight: Flight, target: Vector3, height: float) -> Transform3D:
	var origin := flight.position + flight.attitude().y * height
	return Transform3D(Basis.looking_at(origin.direction_to(target)), origin)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

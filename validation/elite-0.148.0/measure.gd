extends SceneTree
## Observations of the released project. External to the export, no mocks.

const Flight := preload("res://scripts/flight_sim.gd")
const Hull := preload("res://scripts/station_hull.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const EARTH := Catalog.SOLAR_EARTH
const MOON := EARTH + 1
const GIANT := Catalog.GAS_GIANT_ID
const DAY := 86400
var failed := false


func _initialize() -> void:
	var result := {"version": ProjectSettings.get_setting("application/config/version"),
		"economy": _economy(), "hulls": _hulls(), "heat": [_skim(false), _skim(true)], "moon": _flyby()}
	print(JSON.stringify(result, "", true, true))
	quit(int(failed))


func _economy() -> Array:
	var sim := Flight.new()
	var result := []
	var checkpoints := [0, 300, 600, 1200, 1800, 3599, 3600, 3650, 3830, 4920, 7050, 7200, 21600]
	for day in range(1, 31):
		checkpoints.append(day * DAY)
	for end in checkpoints:
		sim._advance_world_calendar(end - sim.orbit_time)
		var status := sim.industrial_development_status()
		var factory := sim.interstate_industry_status()
		var finance := sim.state_finance_status()
		var trade := sim.industrial_ledger_status()
		var power := sim.industrial_power_status()
		var export := sim.industrial_export_status()
		var construction := []
		for row in sim.faction_strategy_status():
			construction.append({"owner": row.id, "stage": row.stage, "ports": row.completed_ports,
				"reserve_trips": row.reserve_trips, "reserve_spent": row.reserve_spent, "budget": row.credits})
		var bytes := Session._state_bytes(sim.snapshot())
		var cold := Flight.new()
		var ok := not bytes.is_empty() and cold.restore(Session._parse_save(bytes)) \
			and cold.industrial_development_status() == status and cold.state_finance_status() == finance \
			and cold.industrial_ledger_status() == trade and cold.market.snapshot() == sim.market.snapshot() \
			and cold.interstate_industry_status() == factory and cold.faction_strategy_status() == sim.faction_strategy_status()
		result.append({"seconds": end, "restored": ok, "bytes": bytes.size(), "produced": factory.produced,
			"haulage": factory.npc.completed, "energy": power.completed, "exports": export.completed,
			"sales": status.local_sales, "consumption": status.consumed, "mined": status.mined, "upgrades": status.upgrades,
			"receipts": trade.recorded_count, "growth": construction, "treasuries": finance.treasuries,
			"player": sim.credits, "works": factory.factory_phase, "mine_action": status.mine_action,
			"factory_action": status.factory_action})
		if not ok:
			printerr("Restore mismatch at ", end)
			failed = true
			return result
		sim = cold
	return result


func _hulls() -> Array:
	var rows := []
	for id: String in Ships.HULLS:
		var stowed := Hull.half_extents(id, 0.0)
		var down := Hull.half_extents(id, 1.0)
		var pilot := Flight.new()
		if id != Ships.STARTER_HULL and not pilot._activate_yard_hull(id):
			failed = true
			return rows
		Fixture.launch(pilot)
		pilot.select_target(1)
		pilot.position = pilot.target_gate(1) + Vector3(1.0, 0.3, 0.0)
		pilot.velocity = pilot.target_velocity(1)
		pilot.yaw = 0.0
		pilot.roll = wrapf(pilot.station_angle(1) + 0.9, -PI, PI)
		pilot.set_autopilot(true)
		var nearest := INF
		var permit := false
		for i in range(1200):
			if not pilot.autopilot:
				break
			if pilot.position.distance_squared_to(pilot.dock_hatch_position(1)) < 1.0:
				var guide := pilot.docking_guidance()
				permit = permit or (guide.cleared and guide.hull_clear)
				nearest = minf(nearest, guide.hatch_margin)
			pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		var ok := permit and is_finite(nearest) and nearest >= 0.0 and pilot.docked == 1 and pilot.ship.hull == 100.0
		failed = failed or not ok
		rows.append({"id": id, "name": Ships.HULLS[id].name, "autopilot_ok": ok, "time": pilot.orbit_time,
			"beam": 2.0 * stowed.x, "height": 2.0 * stowed.y, "length": 2.0 * stowed.z,
			"minimum_in_motion": nearest,
			"centred": Hull.hatch_clearance(Vector2.ZERO, Basis.IDENTITY, stowed),
			"gear": Hull.hatch_clearance(Vector2.ZERO, Basis.IDENTITY, down),
			"offset": Hull.hatch_clearance(Vector2(2.1, 0), Basis.IDENTITY, stowed)})
	return rows


func _skim(shield: bool) -> Dictionary:
	var pilot := Flight.new()
	Fixture.launch(pilot)
	pilot.select_target(GIANT)
	var height := float(Catalog.site(GIANT).radius) + Flight.GAS_SCOOP_MIN_ALTITUDE + 0.25
	pilot.position = pilot.target_position(GIANT) + Vector3.BACK * height + Vector3.RIGHT * 42.0
	pilot.yaw = PI * 0.5
	pilot.pitch = 0.0
	pilot.velocity = pilot.target_velocity(GIANT) + pilot.forward() * 33.4
	pilot.speed_hold.set_speed(33.4)
	pilot.speed_hold.set_enabled(true)
	pilot.ship.heat_shield = shield
	var speed := float(pilot.scoop_status().relative_speed)
	if not pilot.scoop_action():
		failed = true
		return {}
	var samples := []
	var peak := 0.0
	for tick in range(1, 301):
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		peak = maxf(peak, pilot.entry_heat)
		if tick % 6 == 0 or not pilot.scooping:
			samples.append([tick / 60.0, pilot.entry_heat, pilot.mining.cargo_amount("hydrogen")])
		if not pilot.scooping:
			break
	failed = failed or shield != pilot.scooping
	return {"shield": shield, "initial_speed": speed, "samples": samples,
		"peak": peak, "collecting": pilot.scooping, "canisters": pilot.mining.cargo_amount("hydrogen")}


func _flyby() -> Dictionary:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.set_flight_assist(false)
	pilot.set_local_gravity(true)
	var moon := pilot.target_position(MOON)
	var toward_earth := moon.direction_to(pilot.target_position(EARTH))
	var tangent := toward_earth.cross(Vector3.UP).normalized()
	pilot.position = moon + toward_earth * 60.0 + tangent * 38.0
	pilot.velocity = pilot.target_velocity(MOON) - toward_earth * 4.0
	var forecast := pilot.orbit_forecast(EARTH, 30.0)
	var changes := []
	var previous := EARTH
	for i in range(300):
		pilot.update(0.1, Vector2.ZERO, 0.0, false, false)
		var body := int(Dynamics.local_field(Catalog.SOLAR_SYSTEM, pilot.position, pilot.orbit_time).body)
		if body != previous:
			changes.append({"body": body, "second": pilot.orbit_time})
			previous = body
	var error := pilot.position.distance_to(forecast.points[-1])
	failed = failed or changes.size() != 2 or changes[0].body != MOON or previous != EARTH or error >= 0.1
	return {"predicted": forecast.next_gravity_seconds, "observed": changes, "error": error}

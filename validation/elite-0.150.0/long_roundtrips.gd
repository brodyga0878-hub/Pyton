extends SceneTree
## Start on each side in turn. Only initial placement bypasses flight.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const STEP := 1.0 / 60.0


func _initialize() -> void:
	var links: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	var results: Array[Dictionary] = []
	for link: Dictionary in links.over_48_ly:
		for reverse in [false, true]:
			var data := _cross(_anchor(link.b if reverse else link.a), _anchor(link.a if reverse else link.b))
			if not data.get("returned", false):
				printerr("Failure ", link, " reverse=", reverse, " ", data)
				quit(1)
				return
			results.append(data)
			print("Completed ", results.size(), " / 10")
	print(JSON.stringify({"round_trips": results, "scope": "One fresh start at each endpoint. In-transit ZIP, stellar scoop and return without editing fuel or time."}))
	quit(int(results.size() != 10))


func _anchor(cell: Array) -> int:
	return Catalog.SYSTEM_COUNT + Catalog.StreamedGalaxy.sector_ordinals(Vector2i(int(cell[0]), int(cell[1])))[0]


func _cross(home: int, endpoint: int) -> Dictionary:
	var pilot := Flight.new()
	pilot._port_account.leave()
	pilot.system_id = home
	pilot.docked = -1
	pilot.cartography.mark_discovered(home, pilot.orbit_time)
	pilot.target = Catalog.star_for(home)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	pilot.velocity = pilot.target_velocity(pilot.target)
	if not pilot.scan_deep_space() or not pilot.plan_route(endpoint) or not pilot.start_jump():
		return {"stage": "route"}
	if not _advance(pilot, func() -> bool: return pilot.jump_progress_status().is_transit, 5.0):
		return {"stage": "charge"}
	var receipt := pilot.snapshot()
	var path := "user://crossing-%d.zip" % home
	var cold := Flight.new()
	if not Session.new().export_report(receipt, path).ok or Import.load_report(path, cold.restore) != OK or cold.snapshot() != receipt:
		return {"stage": "archive"}
	if not cold.jump_uses_bridge() or not _advance(cold, func() -> bool: return cold.system_id == endpoint, 5.0):
		return {"stage": "transit"}
	var tank := cold.ship.jump_fuel
	if tank != 6.0 or not cold.plan_route(home) or cold.jump_status(home).ok or cold.start_jump():
		return {"stage": "fuel constraint"}
	var fare := cold.jump_tariff(endpoint, home)
	var required := ceili((fare - tank) / Ship.HYDROGEN_UNITS_PER_CANISTER)
	var star := Catalog.star_for(endpoint)
	if not cold.select_target(star):
		return {"stage": "target"}
	cold.set_autopilot(true)
	if not _advance(cold, func() -> bool: return not cold.autopilot, 160.0) or not cold.scoop_action():
		return {"stage": "approach", "state": cold.scoop_status()}
	if not _advance(cold, func() -> bool: return cold.mining.cargo_amount("hydrogen") >= required, 55.0):
		return {"stage": "collect", "state": cold.scoop_status(), "collected": cold.mining.cargo_amount("hydrogen")}
	if cold.scooping:
		cold.scoop_action()
	if not cold.fuel_transfer("jump") or cold.ship.jump_fuel < fare:
		return {"stage": "transfer"}
	var outward := (cold.position - cold.target_position(star)).normalized()
	cold.yaw = atan2(-outward.x, -outward.z)
	cold.pitch = asin(clampf(outward.y, -1.0, 1.0))
	cold.change_throttle(0.18)
	if not _advance(cold, func() -> bool: return cold.jump_status(home).ok, 28.0) or not cold.start_jump():
		return {"stage": "leave star"}
	if not _advance(cold, func() -> bool: return cold.system_id == home, 6.0) or not Flight.new().restore(cold.snapshot()):
		return {"stage": "return"}
	return {"origin": home, "endpoint": endpoint, "distance": Catalog.jump_distance(home, endpoint),
		"fare": fare, "canisters": required, "hull": cold.ship.hull, "fuel_after": cold.ship.jump_fuel,
		"returned": cold.ship.hull == Ship.MAX_HULL and cold.ship.jump_fuel > 0.0, "elapsed": cold.orbit_time - pilot.orbit_time}


func _advance(pilot: Flight, condition: Callable, maximum: float) -> bool:
	for frame in range(ceili(maximum / STEP)):
		if condition.call():
			return true
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return condition.call()

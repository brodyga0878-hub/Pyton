extends SceneTree
# Optional extended run for all 213 DOS surface stations.
# Default or -- STRIDE OFFSET begins ten metres before the selected approach gate.
# -- solar starts all ten Solar routes at the actual Earth voyage position.
# The descent, save, resumption, refuelling and departure use normal gameplay.
# Output is one JSON record per port after the Godot startup banner.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const STEP := 1.0 / 60.0

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var solar := args.size() == 1 and args[0] == "solar"
	if not solar and not args.is_empty() and (args.size() != 2 or not args[0].is_valid_int() or not args[1].is_valid_int()):
		quit(2)
		return
	var stride := int(args[0]) if args.size() == 2 else 1
	var offset := int(args[1]) if args.size() == 2 else 0
	if stride < 1 or offset < 0 or offset >= stride:
		quit(2)
		return
	var ok := true
	var total := 0
	for id in range(Catalog.FIRST_DOS_SITE, Catalog.SITE_ID_LIMIT):
		if not Ground.is_port(id) or (solar and Catalog.system_of_site(id) != Catalog.SOLAR_SYSTEM):
			continue
		total += 1
		if (id - Catalog.FIRST_DOS_SITE) % stride != offset:
			continue
		var record := _test(id, solar)
		record["start"] = "earth" if solar else "near_gate"
		record["port"] = id
		record["name"] = Catalog.site(id).dos_name
		record["host"] = Ground.body(id)
		record["system"] = Catalog.system_of_site(id)
		record["hangar"] = Ground.is_hangar(id)
		ok = ok and bool(record.get("success", false))
		print(JSON.stringify(record))
	quit(int(not ok or total != (10 if solar else 213)))


func _test(id: int, solar: bool) -> Dictionary:
	var pilot := Flight.new()
	if solar:
		pilot.start_solar_voyage()
	else:
		pilot.system_id = Catalog.system_of_site(id)
		pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
		pilot.docked = -1
		pilot._port_account.leave()
		pilot.credits = 1000
		pilot.ship.jump_fuel = 30.0
	if not pilot.select_target(id):
		return {"stage": "select", "reason": pilot.system_id}
	if not solar:
		pilot.position = pilot.target_gate(id) + pilot.station_axis(id) * 10
		pilot.velocity = pilot.surface_velocity(id, pilot.position)
	var obstruction := pilot._obstacle_at(pilot.position)
	if obstruction >= 0:
		return {"stage": "entry", "obstacle": obstruction}
	pilot.set_autopilot(true)
	var ticks := 0
	while pilot.autopilot and ticks < (5400 if solar else 1500):
		ticks += 1
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if pilot.docked != id or not pilot.station_services_available() or not pilot.gear_status().locked:
		return {"stage": "approach", "ticks": ticks, "phase": pilot.autopilot_phase, "hull": pilot.ship.hull, "docked": pilot.docked}
	var fuel_price := 0
	if not solar:
		var quote := pilot.service_offer("jump_refuel")
		if not quote.allowed or not pilot.service_action("jump_refuel") or pilot.ship.jump_fuel <= 30.0:
			return {"stage": "fuel"}
		fuel_price = int(quote.cost)
		if fuel_price <= 0 or pilot.credits != 1000 - fuel_price:
			return {"stage": "price"}
	var cold := Flight.new()
	if not cold.restore(pilot.snapshot()) or cold.docked != id or not cold.station_services_available() \
			or cold.credits != pilot.credits or cold.ship.jump_fuel != pilot.ship.jump_fuel:
		return {"stage": "restore"}
	if not cold.dock_action():
		return {"stage": "launch"}
	var departure := 0
	while cold.docked >= 0 and departure < 900:
		departure += 1
		cold.update(STEP, Vector2.ZERO, 0.0, false, false)
	if cold.docked >= 0 or cold.ship.hull < 100.0 or not Flight.new().restore(cold.snapshot()):
		return {"stage": "released", "hull": cold.ship.hull, "docked": cold.docked}
	return {"success": true, "approach_ticks": ticks, "departure_ticks": departure, "fuel_price": fuel_price}

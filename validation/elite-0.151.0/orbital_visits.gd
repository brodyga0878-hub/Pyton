extends SceneTree
## Start with 100 credits at each orbital approach or use the Earth voyage and take a job.
## From the starting point all movement,
## docking, trade, saving, reloading and departures use the game's flight APIs.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const STEP := 1.0 / 60.0
const ALL_PORTS := 117
const SOLAR_PORTS := 8

var _solar := false
var _visits: Array[Dictionary] = []
var _failures: Array[Dictionary] = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_solar = args.size() > 1 and args[1] == "solar"
	var expected := SOLAR_PORTS if _solar else ALL_PORTS
	for site in range(C.FIRST_DOS_SITE, C.SITE_ID_LIMIT):
		if not C.is_port(site) or C.is_procedural_surface_port(site):
			continue
		var system := C.system_of_site(site)
		if _solar and system != C.SOLAR_SYSTEM:
			continue
		var data := {"id": site, "system": system, "name": C.site(site).dos_name, "row": C.site(site).dos_index}
		var failed := _visit(data)
		if not failed.is_empty():
			data["failure"] = failed
			_failures.append(data)
			printerr("Failure ", data)
		_visits.append(data)
		if _visits.size() % 10 == 0:
			print("Visits ", _visits.size(), " / ", expected)
	var summary := {"scope": "Each fresh pilot starts at the approach gate with 100 credits. Autopilot docking, ore purchase, save, restore and exit through the launch slot.",
		"visits": _visits.size(), "expected": expected, "failures": _failures.size(), "version": ProjectSettings.get_setting("application/config/version")}
	if _solar:
		summary["scope"] = "Default Earth voyage to each orbital station, insufficient funds check, courier job, save, restore and exit."
	if not args.is_empty():
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		if not file:
			printerr("Unable to create report")
			quit(1)
			return
		file.store_string(JSON.stringify({"summary": summary, "ports": _visits}, "  ") + "\n")
		file.close()
	print(JSON.stringify(summary))
	quit(int(_visits.size() != expected or not _failures.is_empty()))


func _visit(data: Dictionary) -> String:
	var station := int(data.id)
	var pilot := Flight.new()
	if _solar:
		pilot.start_solar_voyage()
	else:
		pilot.system_id = int(data.system)
		pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
		pilot.freight.activate_planetary(pilot.system_id, pilot.orbit_time)
		pilot.docked = -1
		pilot._port_account.leave()
		pilot.target = C.star_for(pilot.system_id)
		pilot.credits = 100
		pilot.position = pilot.target_gate(station)
		pilot.velocity = pilot.target_velocity(station)
	var credits := pilot.credits
	if not pilot.station_operational(station) or not pilot.select_target(station):
		return "unavailable"
	pilot.set_autopilot(true)
	for tick in range(ceili((600.0 if _solar else 60.0) / STEP)):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if pilot.docked != station or not pilot.station_services_available() or pilot.ship.hull != 100.0:
		return "docking: " + pilot.status_message
	data["docked_at"] = pilot.orbit_time
	if _solar:
		data["fuel_on_arrival"] = pilot.ship.fuel
	var quote := pilot.market_quote("ore", "buy", 1)
	var stock := pilot.market.stock(station, "ore")
	if _solar:
		if credits != 0 or quote.ok or pilot.market_trade("ore", "buy", 1) or pilot.credits != credits or pilot.market.stock(station, "ore") != stock:
			return "unfunded purchase"
		var offer := pilot.courier_offer()
		if offer.is_empty() or not offer.allowed or not pilot.accept_courier(offer.id):
			return "courier"
		data["courier_destination"] = pilot.contract_destination
		data["courier_reward"] = offer.reward
	else:
		if not quote.ok or not pilot.market_trade("ore", "buy", 1) or pilot.credits != credits - int(quote.cost):
			return "purchase: " + str(quote.get("reason", ""))
		data["ore_cost"] = int(quote.cost)
	var cold := Flight.new()
	var state: Variant = JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true))
	if not state is Dictionary or not cold.restore(state) or cold.docked != station or cold.credits != pilot.credits:
		return "restoration"
	if _solar:
		if cold.contract_destination != data.courier_destination or cold.market.stock(station, "ore") != stock:
			return "contract restoration"
	elif cold.market.stock(station, "ore") != stock - 1 or cold.mining.cargo_amount("ore") != 1:
		return "trade restoration"
	if not cold.dock_action() or not cold.departure_status().active:
		return "clearance"
	for tick in range(ceili(16.0 / STEP)):
		if cold.docked < 0:
			break
		cold.update(STEP, Vector2.ZERO, 0.0, false, false)
	if cold.docked >= 0 or cold.ship.hull != 100.0 or cold.station_services_available():
		return "departure"
	data["released_at"] = cold.orbit_time
	if not Flight.new().restore(cold.snapshot()):
		return "post-launch save"
	return ""

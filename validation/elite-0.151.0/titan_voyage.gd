extends SceneTree
## Fly a default ship on the standard Earth start. Earn the fuel budget in
## London and orbit, then fund the refuelling stops from the two rewards.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const STEP := 1.0 / 60.0

var pilot := Flight.new()
var logbook: Array[Dictionary] = []
var reserve_ticks := 0


func _initialize() -> void:
	pilot.start_solar_voyage()
	if not _route():
		printerr("Failure ", pilot.status_message, " ", pilot.orbit_time, " ", pilot.ship.fuel, " ", pilot.ship.hull)
		quit(1)
		return
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		var file := FileAccess.open(args[0], FileAccess.WRITE)
		if not file:
			quit(1)
			return
		file.store_string(JSON.stringify({"version": ProjectSettings.get_setting("application/config/version"),
			"reserve_ticks": reserve_ticks, "route": logbook}, "  ") + "\n")
		file.close()
	quit()


func _tick() -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if pilot.ship.fuel <= 0.0:
		reserve_ticks += 1


func _route() -> bool:
	if pilot.credits != 0 or not _visit(6, false):
		return false
	var job := pilot.courier_offer()
	if job.is_empty() or not job.allowed or not pilot.accept_courier(job.id):
		return false
	var dest := int(C.site(int(job.stops[0])).dos_index)
	var old := pilot
	pilot = Flight.new()
	if not pilot.restore(old.snapshot()) or not _visit(dest, false, true):
		return false
	var second := pilot.courier_offer()
	if second.is_empty() or not second.allowed or not pilot.accept_courier(second.id):
		return false
	if not _visit(int(C.site(int(second.stops[0])).dos_index), true, true):
		return false
	if not _visit(29, true) or not _visit(40, false):
		return false
	return reserve_ticks == 0 and Flight.new().restore(pilot.snapshot())


func _visit(row: int, fill: bool, deliver := false) -> bool:
	var id := C.dos_target(C.SOLAR_SYSTEM, row)
	if pilot.docked >= 0:
		if not pilot.dock_action():
			return false
		for i in range(1200):
			if pilot.docked < 0:
				break
			_tick()
	if pilot.docked >= 0 or not pilot.select_target(id):
		return false
	pilot.set_autopilot(true)
	for i in range(18000):
		if not pilot.autopilot:
			break
		_tick()
	if pilot.docked != id or pilot.ship.hull != 100.0 or not pilot.station_services_available():
		return false
	var leg := {"row": row, "name": C.site(id).dos_name, "elapsed": pilot.elapsed, "credits": pilot.credits,
		"fuel_on_arrival": pilot.ship.fuel, "hull": pilot.ship.hull}
	if deliver:
		var count := pilot.deliveries
		if not pilot.contract_action() or pilot.deliveries != count + 1:
			return false
		leg["reward"] = pilot.credits - int(leg.credits)
	if fill:
		var before := pilot.credits
		print("Refuel ", pilot.credits, " ", pilot.service_offer("refuel"))
		if not pilot.service_action("refuel") or pilot.credits >= before:
			return false
		leg["refuel_cost"] = before - pilot.credits
	leg["balance"] = pilot.credits
	leg["fuel_on_departure"] = pilot.ship.fuel
	logbook.append(leg)
	print(leg)
	return true

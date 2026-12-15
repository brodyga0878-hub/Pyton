extends SceneTree
## Fully flown route from the menu start, with no repositioning, refueling or credit injection.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Start := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const STEP := 1.0 / 60.0
const CHECKPOINT := "user://trade-diso.json"
var result := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not _run():
		printerr("Trading run failed ", result)
		quit(1)
		return
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		quit(1)
		return
	file.store_string(JSON.stringify(result, "  ", true, true) + "\n")
	file.close()
	print(JSON.stringify(result))
	quit()


func _run() -> bool:
	var pilot := Start.create()
	if pilot == null or not pilot.scan_galaxy():
		return false
	var diso := -1
	for id: int in pilot.known_systems():
		if C.sector_reference(id).get("name") == "Diso":
			diso = id
			break
	result = {"version": ProjectSettings.get_setting("application/config/version"), "start": _status(pilot),
		"quantity": 2, "good": "rations", "refueling": false, "tick_hz": 60}
	if diso < 0 or not pilot.market_trade("rations", "buy", 2):
		return false
	result["purchase_total"] = int(result.start.credits) - pilot.credits
	result["after_purchase"] = _status(pilot)
	for destination: int in [diso, C.LAVE_SYSTEM]:
		var station := C.dos_target(destination, 3)
		var label := "outbound" if destination == diso else "return"
		var jump_fuel := pilot.ship.jump_fuel
		var distance := C.jump_distance(pilot.system_id, destination)
		if not pilot.plan_jump(destination) or not pilot.dock_action() or not _advance(pilot, func() -> bool: return pilot.docked < 0, 15.0):
			return false
		pilot.change_throttle(0.18)
		if not _advance(pilot, func() -> bool: return pilot.jump_status(destination).ok, 25.0) or not pilot.start_jump() \
				or not _advance(pilot, func() -> bool: return pilot.system_id == destination, 7.0) or not pilot.select_target(station):
			return false
		pilot.set_autopilot(true)
		if not _advance(pilot, func() -> bool: return not pilot.autopilot, 180.0) or pilot.docked != station or pilot.ship.hull != 100.0:
			return false
		result[label] = {"distance_ly": distance, "fare": jump_fuel - pilot.ship.jump_fuel, "docked": _status(pilot)}
		if destination == diso:
			var before := pilot.credits
			if not pilot.market_trade("rations", "sell", 2) or Session.save_state(pilot.snapshot(), CHECKPOINT) != OK:
				return false
			result["sale_total"] = pilot.credits - before
			result["after_sale"] = _status(pilot)
			var cold := Flight.new()
			if not cold.restore(Session.load_single_state(CHECKPOINT)) or _status(cold) != _status(pilot):
				return false
			pilot = cold
			result["restored_in_diso"] = true
	result["gross_margin"] = int(result.sale_total) - int(result.purchase_total)
	return pilot.ship.fuel > 0 and pilot.credits == int(result.start.credits) + int(result.gross_margin) and pilot.station_services_available()


func _status(pilot: Flight) -> Dictionary:
	return {"station": C.site(pilot.docked).dos_name, "credits": pilot.credits, "fuel": pilot.ship.fuel,
		"jump_fuel": pilot.ship.jump_fuel, "hull": pilot.ship.hull, "cargo": pilot.mining.cargo_amount("rations")}


func _advance(pilot: Flight, done: Callable, seconds: float) -> bool:
	for frame in range(ceili(seconds / STEP)):
		if done.call():
			return true
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return done.call()

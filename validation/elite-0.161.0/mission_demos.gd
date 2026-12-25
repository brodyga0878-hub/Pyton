extends SceneTree
## Controlled positioning for the starting snapshots only. No raw log edits.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Turner := preload("res://scripts/ffe_investigation.gd")
const Race := preload("res://scripts/wiccan_ware.gd")
const Jobs := preload("res://scripts/dos_assignments.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const FUNDS := 50000
var folder := ""


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	var ok := _ready_at(Race.OLD_CURIE, "Wiccan", "race", "enter", "race")
	ok = _ready_at(Jobs.ORDERS.junior.from, "Junior", "junior", "accept", "pickup") and ok
	ok = _agent() and ok
	quit(0 if ok else 1)


func _dock(sim: Flight, site: int) -> void:
	sim.cancel_route()
	sim.system_id = Catalog.system_of_site(site)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = site
	sim.planned_target = -1
	sim._dock()


func _save(sim: Flight, name: String, key: String, command: String, next: String) -> bool:
	var path := folder.path_join("Elite-0.161.0-" + name + ".zip")
	var result := Session.new().export_report(sim.snapshot(), path)
	var pilot := Flight.new()
	if not result.ok or result.flight_state_source != "live" or Import.load_report(path, pilot.restore) != OK:
		printerr("Export/import failed ", name)
		return false
	if pilot.docked != sim.docked or pilot.credits != sim.credits or pilot.ship.dos_model != sim.ship.dos_model:
		return false
	var summary := pilot.operation_status(key)
	print(name, " · ", pilot.target_name(pilot.docked), " · ", pilot.ship.active_name(), " · ", pilot.credits, " · ", summary.stage)
	if not pilot.operation_action(key, command) or pilot.operation_status(key).stage != next:
		return false
	if key == "turner":
		return pilot.operation_action(key, "contact") and pilot.operation_action(key, "agent") and pilot._turner.occupied_seats() == 1
	if key == "junior" and not pilot.operation_action(key, "board"):
		return false
	return pilot.operation_action(key, "follow") and pilot.jump_target == Catalog.system_of_site(pilot.operation_status(key).site) and pilot.dock_action()


func _ready_at(site: int, name: String, key: String, command: String, next: String) -> bool:
	var pilot := Flight.new()
	pilot.credits = FUNDS
	_dock(pilot, site)
	return pilot.apply_dos_ship(38) and _save(pilot, name, key, command, next)


func _agent() -> bool:
	var sim := Flight.new()
	sim.credits = FUNDS
	sim._advance_world_calendar(600.0)
	for step: Array in [[-1,"accept"], [Turner.AAAI,"deliver"], [Turner.CULLODEN,"buy"], [Turner.AAAI,"quest"]]:
		if step[0] >= 0:
			_dock(sim, step[0])
		if not sim.operation_action("turner", step[1]):
			return false
	sim._launch()
	sim.system_id = Catalog.system_of_site(Turner.WRECK)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = Turner.WRECK
	sim.position = sim.target_position(sim.target) + Vector3.BACK * (float(Catalog.site(sim.target).radius) + 60.0)
	sim.velocity = sim.target_velocity(sim.target)
	if not sim.operation_action("turner", "photo") or not sim.operation_action("turner", "abandon"):
		return false
	_dock(sim, Turner.AAAI)
	if not sim.operation_action("turner", "report") or not sim.operation_action("turner", "accept"):
		return false
	_dock(sim, Turner.WERNER)
	return _save(sim, "Werner", "turner", "flowers", "roses")

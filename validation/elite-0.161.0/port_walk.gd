extends SceneTree
# Position a fresh pilot at each new port, save, reload, depart and reload again.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Ephemeris := preload("res://scripts/orbit_ephemeris.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PILOT := "user://probe.zip"
var errors: Array[String] = []
var checks := 0
var ports: Array[Dictionary] = []


func _initialize() -> void:
	for system: int in Catalog.DosFlight.Index.STORY_SYSTEMS:
		var records: Array = Catalog.DosFlight.Profile.read(Catalog.sector_reference(system).id).rows
		for row: Dictionary in records:
			if row.kind == "barycenter":
				continue
			var id := Catalog.dos_target(system, row.index)
			if id == Catalog.star_for(system):
				continue
			var parent := Catalog.dos_target(system, row.parent)
			var host := Ephemeris.orbit_parent(id)
			if parent >= 0:
				_check(host == parent or (host == -1 and parent == Catalog.star_for(system)), "parent", id)
			for seconds in [0.0, 29834.5, 86400.0 * 20.0]:
				var state := Ephemeris.sample(id, seconds)
				_check(Ephemeris.period(id) > 0.0 and state.position.is_finite() and state.velocity.is_finite(), "orbit", id)
			if row.kind in ["surface_port", "orbital_port"]:
				_check(Ground.is_port(id) == (row.kind == "surface_port") and Economy.repair_price(id) > 0 and Catalog.refuel_price(id) > 0, "station", id)
				_port(system, id)
		print("Checked ", Catalog.system(system).name, " · ", ports.size())
	_check(ports.size() == 51, "port count", -1)
	print("PORT_WALK ", JSON.stringify({"version":ProjectSettings.get_setting("application/config/version"), "checks":checks, "errors":errors, "stations":ports}))
	quit(int(not errors.is_empty()))


func _check(condition: bool, label: String, id: int) -> bool:
	checks += 1
	if not condition:
		errors.append("%d %s" % [id, label])
	return condition


func _port(system: int, id: int) -> void:
	var sim := Flight.new()
	sim.credits = 50000
	sim.system_id = system
	sim.cartography.mark_discovered(system, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = id
	sim._dock()
	var pilot := Flight.new()
	if not _check(sim.apply_dos_ship(38) and sim.station_services_available() and Session.new().export_report(sim.snapshot(), PILOT).ok
			and Import.load_report(PILOT, pilot.restore) == OK and pilot.docked == id and pilot.station_services_available(), "report", id):
		return
	if not _check(pilot.dock_action(), "request", id):
		return
	for frame in range(900):
		if pilot.docked < 0:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	var restored := Flight.new()
	_check(pilot.docked < 0 and not pilot.landed and pilot.ship.hull == 100.0, "launch", id)
	_check(restored.restore(JSON.parse_string(JSON.stringify(pilot.snapshot(), "", false, true)))
		and restored.system_id == system and restored.ship.dos_model == 38 and restored.docked < 0, "reopen", id)
	ports.append({"system":Catalog.system(system).name,"site":id,"name":Catalog.site(id).dos_name,"surface":Ground.is_port(id),"departure_s":snappedf(pilot.orbit_time, 0.01)})

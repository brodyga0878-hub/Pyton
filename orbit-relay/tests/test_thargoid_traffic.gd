extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/sector_traffic.gd")
const View := preload("res://scripts/traffic_view.gd")
const NAMES := ["Thargoid Transporter", "Thargoid Warship", "Thargon"]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot := Flight.new()
	var home := Traffic.contacts(pilot)
	var view := View.new()
	root.add_child(view)
	view.sync(home, [])
	_check(home.size() >= 2 and not home.any(func(c): return c.has("thargoid")), "Home traffic unchanged")
	var colonies := Catalog.thargoid_colonies()
	_enter(pilot, colonies[0].system)
	_check(pilot.traffic_contacts().is_empty(), "No premature traffic")
	var levels := []
	for i in range(60):
		pilot._advance_world_calendar(600.0)
		var level := pilot.thargoid_level(colonies[0].port)
		if level in levels:
			continue
		levels.append(level)
		var ships := _residents(pilot.traffic_contacts())
		_check(ships.size() == level, "Local count follows build level")
		view.sync(ships, [])
		for index in range(ships.size()):
			var c := ships[index]
			_check(c.name == NAMES[index] and c.thargoid and c.role == ("trader" if index == 0 else "patrol"), "Identity")
			var model: Node3D = view._ships[c.id]
			_check(model.get_meta("hull_key") == "hive-%d" % index and model.visible
				and model.get_child(0).mesh.get_surface_count() == 1 and model.position == c.position
				and (-model.basis.z).dot(c.forward) > 0.999, "Distinct oriented hull")
		pilot.position = pilot.target_gate(colonies[0].port) + Vector3.UP * 128
		var scanner := pilot.scanner_status(ships)
		_check(scanner.contacts.size() == level and scanner.contacts.all(func(c):
			return c.name in NAMES and not c.attackable), "Scanner lists friendly traffic")
		var cold := Flight.new()
		_check(cold.restore(JSON.parse_string(JSON.stringify(pilot.snapshot())))
			and cold.traffic_contacts() == pilot.traffic_contacts(), "JSON restores exact contacts at level %d" % level)
	_check(levels == [1, 2, 3], "All phases observed")
	var fleet := 3
	var first := pilot.traffic_contacts()
	for colony: Dictionary in colonies:
		_enter(pilot, colony.system)
		var ships := _residents(pilot.traffic_contacts())
		fleet += ships.size()
		_check(ships.size() == 3 and ships[0].home_port == colony.port, "Local assignment")
		_check_motion(pilot, colony.port)
	_check(fleet == pilot.thargoids.fleet, "Fleet includes the three expedition ships once")
	view.sync(home, [])
	_check(view._ships.size() == home.size() and view._pool["hive-0"].size() == 1, "Separate pool after departure")
	view.set_visual_profile(0)
	view.sync(first, [])
	_check(view._pool["hive-0"].is_empty() and not view._ships[first[0].id].get_child(2).visible, "Low profile and reuse")
	view.queue_free()
	await process_frame
	print("Thargoid traffic: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _residents(contacts: Array[Dictionary]) -> Array[Dictionary]:
	return contacts.filter(func(c): return c.get("thargoid", false))


func _enter(pilot: Flight, system: int) -> void:
	pilot.system_id = system
	pilot.cartography.mark_discovered(system, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(system)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * 650.0


func _check_motion(pilot: Flight, port: int) -> void:
	var start := pilot.orbit_time
	for phase in [0.0, 27.5, 150.0, 289.0]:
		pilot.orbit_time = start + phase
		var now := _residents(Traffic.contacts(pilot))
		if phase == 0.0:
			_check(now[0].position.distance_to(pilot.target_position(port)) < 110, "Transport reaches home")
		if phase == 150.0:
			var site: int = now[0].mine
			_check(site in Catalog.mines_for(pilot.system_id)
				and now[0].position.distance_to(pilot.target_position(site)) < float(Catalog.site(site).radius) * 1.5 + 65, "Mine pass")
		pilot.orbit_time -= 0.05
		var before := _residents(Traffic.contacts(pilot))
		pilot.orbit_time += 0.10
		var after := _residents(Traffic.contacts(pilot))
		for index in range(now.size()):
			var actual: Vector3 = (after[index].position - before[index].position) / 0.10
			_check(actual.distance_to(now[index].velocity) < 0.20 and now[index].forward.is_normalized(),
				"Measured orbital velocity %d, %.1f, %d" % [port, phase, index])
	pilot.orbit_time = start


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)

extends SceneTree
## The 0.150.0 pilot may already occupy a place taken by a new DOS site.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Outpost := preload("res://scripts/surface_outpost.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const SOL := Catalog.SOLAR_SYSTEM
const PREVIOUS := 88

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_limits()
	_cruise()
	_paid_transfer()
	_landed()
	print("DOS site save migration: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _pilot() -> Flight:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	return pilot


func _legacy(pilot: Flight) -> Dictionary:
	var raw := pilot.snapshot()
	raw.schema = PREVIOUS
	return raw


func _limits() -> void:
	var pilot := _pilot()
	var reader := Flight.new()
	var old := _legacy(pilot)
	var copy := old.duplicate(true)
	var station := Catalog.dos_target(SOL, 13)
	var moon := Catalog.dos_target(SOL, 27)
	_expect(Flight.SAVE_SCHEMA > PREVIOUS and station >= Catalog.FIRST_DOS_SITE and Catalog.is_mine_site(moon),
		"New orbital and lunar sites belong to a newer schema")
	_expect(reader.restore(old) and reader.snapshot() == pilot.snapshot() and old == copy,
		"Preserve an unoccupied position, trajectory, and all old data without editing the input")
	for field: String in ["target", "docked"]:
		var forged := old.duplicate(true)
		forged[field] = station
		_expect(not reader.restore(forged) and reader.snapshot() == pilot.snapshot(), "Reject old %s referencing a future port" % field)
	var bad_frame := old.duplicate(true)
	bad_frame.frame.choice = moon
	_expect(not reader.restore(bad_frame), "A previous frame cannot point to a new moon")
	var bad_mine := old.duplicate(true)
	bad_mine.mining.site_id = moon
	_expect(not reader.restore(bad_mine), "Old mining records cannot reference new deposits")
	pilot.market.change_stock(station, "ore", -1)
	_expect(not reader.restore(_legacy(pilot)) and reader.snapshot() == _copy_with_current_schema(copy),
		"Reject an old save containing inventory at an unbuilt station atomically")
	_expect(reader.restore(pilot.snapshot()) and reader.market.stock(station, "ore") == pilot.market.stock(station, "ore"),
		"Accept a new save with the same purchased inventory")
	var corrupt := old.duplicate(true)
	var center: Vector3 = Orbit.sample(Catalog.SOLAR_EARTH, pilot.orbit_time).position
	corrupt.position = [center.x, center.y, center.z]
	_expect(not reader.restore(corrupt), "A previously invalid coordinate inside Earth is still invalid")


func _copy_with_current_schema(raw: Dictionary) -> Dictionary:
	var result := raw.duplicate(true)
	result.schema = Flight.SAVE_SCHEMA
	return result


func _cruise() -> void:
	var visited := 0
	for site: int in Catalog.targets_for(SOL):
		if not Catalog.is_dos_site(site):
			continue
		var pilot := _pilot()
		var old := _legacy(pilot)
		var point: Vector3 = Orbit.sample(site, pilot.orbit_time).position
		if Ground.is_port(site):
			# The old ship hovered just over the surface at this location.
			point -= Ground.basis(site, pilot.orbit_time).z * 1.8
		old.position = [point.x, point.y, point.z]
		var reader := Flight.new()
		if not _expect(pilot._obstacle_at(point) == site, "New site %d covers the old flight" % site):
			continue
		var collision := _copy_with_current_schema(old)
		_expect(not reader.restore(collision), "Only prior saves get an overlap migration at %d" % site)
		if not _expect(reader.restore(old) and reader.position != point and not reader._blocked(reader.position)
				and reader.ship.hull == old.ship.hull and reader.target == old.target, "Move to open space at %d" % site):
			continue
		var current := reader.snapshot()
		var cold := Flight.new()
		_expect(cold.restore(current) and cold.snapshot() == current, "Migration runs once at %d" % site)
		visited += 1
	_expect(visited == 20, "Every new Solar port and both new moons were migrated")


func _paid_transfer() -> void:
	var pilot := _pilot()
	var destination := -1
	for id: int in Catalog.generated_systems_near(SOL, 6.0, true):
		if id != SOL and Catalog.is_astronomical_system(id):
			destination = id
			break
	pilot.position += Vector3.BACK * 1300.0
	if not _expect(destination >= 0 and pilot.scan_galaxy() and pilot.plan_jump(destination) and pilot.start_jump(),
			"Begin an ordinary paid jump in Sol"):
		return
	for tick in range(360):
		if pilot.jump_progress_status().is_transit:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.jump_progress_status().is_transit, "Cross the payment point"):
		return
	var old := _legacy(pilot)
	# Put the frozen ship at a coordinate newly occupied by a moving station.
	var point: Vector3 = Orbit.sample(Catalog.dos_target(SOL, 13), pilot.orbit_time).position
	old.position = [point.x, point.y, point.z]
	var reader := Flight.new()
	if not _expect(reader.restore(old) and reader.position != point and reader.velocity.is_zero_approx()
			and reader.snapshot().jump_transit == old.jump_transit, "Keep the paid ship at rest and preserve the transit receipt"):
		return
	var cold := Flight.new()
	if not _expect(cold.restore(reader.snapshot()), "A migrated paid flight loads a second time"):
		return
	for tick in range(240):
		if cold.system_id == destination:
			break
		cold.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	_expect(cold.system_id == destination and cold.ship.jump_fuel == pilot.ship.jump_fuel, "Do not charge twice after relocation")


# A warehouse had to stand at least eleven metres from the ship in 0.150.0.
# Select a level plot in the annulus now affected by the new port's foundation.
func _warehouse_patch(body: int, patch: Vector3) -> Vector3:
	var origin := Terrain.point(body, patch)
	var axes := Terrain.basis(body, patch)
	for step in range(24):
		var angle := TAU * step / 24.0
		var point := (origin + 13.5 * (axes.x * cos(angle) + axes.y * sin(angle))).normalized()
		if Terrain.point(body, point).distance_to(origin) >= 11.0 \
				and Outpost._placement_status(body, point, Catalog.FIRST_DOS_SITE).allowed \
				and not Outpost.placement_status(body, point).allowed:
			return point
	return Vector3.ZERO


func _landed() -> void:
	var total := 0
	for port: int in Catalog.ports_for(SOL):
		if not Ground.is_port(port):
			continue
		var site := Ground.body(port)
		var patch := (Ground.anchor_offset(port, 0.0) - Ground.basis(port, 0.0).z * Ground.BERTH_CLEARANCE).normalized()
		var pilot := _pilot()
		pilot.select_target(site)
		pilot.gear_extension = 1.0
		pilot.gear_deployed = true
		pilot._arrive(patch)
		pilot._processor.installed = true
		pilot.mining.insert_cargo("ice", 2)
		pilot.mining.insert_cargo("grain", 1)
		if not _expect(pilot.remote_rig.deploy(pilot.mining, site, patch, pilot.orbit_time)
				and pilot._processor.deploy(pilot.mining, site, patch, pilot.orbit_time) and pilot.eva_action("exit"),
				"Prepare the landed pilot, drill and processor at %d" % port):
			continue
		var old := _legacy(pilot)
		var base_patch := _warehouse_patch(site, patch)
		var base := {"version": 1, "site": site, "direction": [base_patch.x, base_patch.y, base_patch.z],
			"stage": Outpost.WAREHOUSE, "cargo": {"medical": 7, "ore": 43}}
		if not _expect(base_patch != Vector3.ZERO, "Formerly legal warehouse now under port %d" % port):
			continue
		old.surface_outpost = base
		var reader := Flight.new()
		if not _expect(reader.restore(old), "Recover a surface expedition at %d" % port):
			continue
		var moved := reader.landing_direction
		_expect(reader.landed_site == site and moved != patch and not reader.eva_status().active
			and Ground.clear_legacy_location(site, moved) == moved and Terrain.landable(site, moved),
			"The pilot returns aboard a ship on open ground at %d" % port)
		_expect(reader.remote_rig.direction == moved and reader._processor.direction == moved
			and reader.remote_rig.next_epoch == pilot.remote_rig.next_epoch and reader._processor.due == pilot._processor.due,
			"Move equipment without restarting its work at %d" % port)
		var rehab := reader._outpost
		_expect(rehab.site == site and rehab.stage == Outpost.WAREHOUSE and rehab.snapshot().cargo == base.cargo
			and Outpost.placement_status(site, rehab.direction).allowed
			and Terrain.point(site, moved).distance_to(Terrain.point(site, rehab.direction)) >= 11.0,
			"Find a level warehouse plot and preserve all stored cargo at %d" % port)
		var current := reader.snapshot()
		var cold := Flight.new()
		_expect(cold.restore(current) and cold.snapshot() == current, "Rotating landing and stored assets load again at %d" % port)
		_expect(cold.dock_action() and not cold.landed and not cold._blocked(cold.position),
			"The relocated ship can take off at %d" % port)
		var forged := old.duplicate(true)
		forged.surface_outpost.direction = [0, 0, 0]
		_expect(not reader.restore(forged) and reader.snapshot() == current, "An invalid old base is not repaired")
		if total == 0:
			var path := "user://previous-surface.zip"
			var reopened := Flight.new()
			_expect(Session.new().export_report(old, path).ok and Import.load_report(path, reopened.restore) == OK
				and reopened._outpost.stock("medical") == 7 and reopened.landed_site == site and reopened.dock_action(),
				"The same surface voyage survives ZIP import and can lift off")
		total += 1
	_expect(total == 10, "Exercise every new surface facility on the old Solar bodies")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(message)
	return condition

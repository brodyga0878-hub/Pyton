extends SceneTree
const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Ground := preload("res://scripts/ground_port.gd")
const CYGNI := 921230
const CASTOR := 837286
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_catalogue()
	_migration()
	_trajectory()
	print("DOS orbital frames · %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		if failures < 20:
			printerr("Failure ", label)


func _catalogue() -> void:
	var frames := 0
	var nested := 0
	var systems := 0
	var physical := 0
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		var record := Catalog.system(system)
		var data := Catalog.DosFlight.Profile.read(record.dos_system)
		_check(data.barycenters == record.get("dos_frames", {}).size(), "All frames %d" % system)
		if data.barycenters == 0:
			continue
		systems += 1
		for row: Dictionary in data.rows:
			if row.kind == "barycenter":
				var frame: Dictionary = record.dos_frames[row.index]
				frames += 1
				_check(Catalog.dos_target(system, row.index) == -1, "Non-selectable")
				if not frame.outer.is_empty():
					nested += 1
					_check(row.parent == 1 and not Orbit.frame_sample(frame, 0).velocity.is_zero_approx(), "Outer motion")
				_pair(frame, data.rows)
				continue
			var key := Catalog.dos_target(system, row.index)
			var site := Catalog.site(key)
			var parent_is_frame: bool = record.dos_frames.has(row.parent)
			_check(site.has("dos_frame") == parent_is_frame, "Physical vs virtual %d" % key)
			if not Ground.is_port(key):
				_check(Orbit.sample(key, 0).position.distance_to(site.center) < 0.02, "Current epoch %d" % key)
				_check(Orbit.legacy_sample(key, 0).position.distance_to(site.legacy_center) < 0.02, "Old epoch %d" % key)
			if not parent_is_frame:
				continue
			physical += 1
			_check(site.dos_frame.id == row.parent and Orbit.orbit_parent(key) == -1,
				"Frame index %d" % key)
			var epoch := 12754.75
			var state := Orbit.sample(key, epoch)
			var frame := Orbit.frame_sample(site.dos_frame, epoch)
			var path := Orbit.orbit_points(key, epoch)
			var radius: float = state.position.distance_to(frame.position)
			_check(path.size() == Orbit.ORBIT_SEGMENTS + 1 and path[0] == path[-1]
				and absf(path[9].distance_to(frame.position) - radius) < 0.02, "Moving chart %d" % key)
			var acceleration: Vector3 = (Orbit.sample(key, epoch + 0.25).velocity - Orbit.sample(key, epoch - 0.25).velocity) / 0.5
			var field := Dynamics.local_field(system, state.position, epoch)
			_check(field.body == key and field.acceleration.distance_to(acceleration) < 0.000002,
				"Moving frame acceleration %d body %d error %.7f" % [key, field.body, field.acceleration.distance_to(acceleration)])
		_check(Dynamics.local_field(system, Vector3(300000, 0, 0), 0).acceleration == Vector3.ZERO,
			"No frame force at infinity")
	_check([systems, frames, nested, physical] == [27, 31, 4, 95], "All DOS frame counts")
	print("Named systems 119, binaries %d, frames %d, nested %d, physical %d" % [systems, frames, nested, physical])


func _pair(frame: Dictionary, rows: Array) -> void:
	var a := int(frame.pair[0])
	var b := int(frame.pair[1])
	var ma := float(rows[Catalog.site(a).dos_index - 1].mass_solar)
	var mb := float(rows[Catalog.site(b).dos_index - 1].mass_solar)
	_check(Orbit.period(a) == Orbit.period(b) and Orbit.period(a) > 0.0, "One angular speed")
	for t: float in [0.0, 1253.5, 38167000.75, -750000.0]:
		var origin := Orbit.frame_sample(frame, t)
		var left := Orbit.sample(a, t)
		var right := Orbit.sample(b, t)
		var centroid: Vector3 = (left.position * ma + right.position * mb) / (ma + mb)
		var drift: Vector3 = (left.velocity * ma + right.velocity * mb) / (ma + mb)
		_check(centroid.distance_to(origin.position) < 0.01 and drift.distance_to(origin.velocity) < 0.000002
			and absf(left.position.distance_to(right.position) - frame.separation) < 0.01,
			"Centre, momentum and separation %s @ %.2f" % [frame.name, t])


func _pilot(system: int, id: int) -> Flight:
	var pilot := Flight.new()
	pilot._launch()
	pilot.system_id = system
	pilot.update(0.125, Vector2.ZERO, 0.0, false, false)
	pilot.cartography.mark_discovered(system, pilot.orbit_time)
	pilot.target = id
	pilot.velocity = pilot.target_velocity(id)
	pilot.position = pilot.target_position(id) + Vector3.UP * 350.0
	pilot.set_flight_assist(false)
	return pilot


func _migration() -> void:
	var record := Catalog.system(CYGNI)
	var ids := [record.ports[0], record.mines[0], Catalog.dos_target(CYGNI, 4)]
	for id: int in ids:
		var pilot := _pilot(CYGNI, id)
		if not Catalog.is_port(id):
			pilot.gear_deployed = true
			pilot.gear_extension = 1.0
		pilot._arrive()
		var current := pilot.snapshot()
		_check(Flight.new().restore(current), "Current save %d" % id)
		var old := current.duplicate(true)
		old.erase("dos_frames")
		var sample := Orbit.legacy_sample(id, pilot.orbit_time)
		var offset := Vector3.BACK * float(Catalog.site(id).pad_offset)
		var speed: Vector3 = sample.velocity
		if pilot.landed:
			offset = Terrain.spin_basis(id, pilot.orbit_time) * Terrain.contact(id, pilot.landing_direction)
			speed = speed + Terrain.spin_velocity(id, offset) if Terrain.spin_rate(id) > 0.0 else Vector3.ZERO
		var point: Vector3 = sample.position + offset
		old.position = [point.x, point.y, point.z]
		old.velocity = [speed.x, speed.y, speed.z]
		var cold := Flight.new()
		_check(cold.restore(old) and cold.position.distance_to(pilot.position) < 0.01
			and cold.velocity.distance_to(pilot.velocity) < 0.001 and cold.snapshot().dos_frames == 1
			and Flight.new().restore(cold.snapshot()), "Legacy contact %d" % id)
		var file := "user://world159-%d.json" % id
		var zip := "user://world159-%d.zip" % id
		var migrated := cold.snapshot()
		var restored := Flight.new()
		_check(Session.save_state(migrated, file) == OK and restored.restore(Session.load_single_state(file))
			and restored.snapshot() == migrated, "Disk save and restore %d" % id)
		var report := Session.new().export_report(migrated, zip)
		var recovered := Flight.new()
		_check(report.ok and report.includes_flight_state and report.flight_state_source == "live"
			and Import.load_report(zip, recovered.restore) == OK and recovered.snapshot() == migrated,
			"ZIP export and import %d" % id)
		old.position[0] += 10.0
		_check(not Flight.new().restore(old), "Reject stale contact %d" % id)
	var f := _pilot(CASTOR, Catalog.star_for(CASTOR))
	var free := f.snapshot()
	free.erase("dos_frames")
	var cold := Flight.new()
	_check(cold.restore(free) and cold.position == f.position and cold.velocity == f.velocity, "Inertial continuity")
	free.dos_frames = 1.5
	_check(not cold.restore(free), "Malformed frame marker")


func _trajectory() -> void:
	var destination := Catalog.dos_target(CASTOR, 5)
	var f := _pilot(CASTOR, destination)
	f.set_local_gravity(true)
	var forecast := f.orbit_forecast(destination, 2.0)
	for step in range(32):
		f.update(0.0625, Vector2.ZERO, 0.0, false, false)
	_check(forecast.gravity_body == destination and forecast.points.size() > 1 and f.position.distance_to(forecast.points[-1]) < 0.05, "Moving inner star forecast")

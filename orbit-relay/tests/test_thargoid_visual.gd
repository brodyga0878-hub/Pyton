extends SceneTree
## The biological film matures without moving the docking envelope. Verify
## visible geometry against actual rotating port solids and fly through the bay.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const View := preload("res://scripts/flight_view.gd")
const Hull := preload("res://scripts/station_hull.gd")
const Access := preload("res://scripts/dock_access.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot := Flight.new()
	var view := View.new()
	root.add_child(view)
	var colonies := Catalog.thargoid_colonies()
	var first: int = colonies[0].port
	_enter(pilot, colonies[0])
	view.sync(pilot, 0.0)
	_expect(not view._stations[first].visible and not view._approaches[first].visible
		and not pilot._blocked(pilot.target_position(first)),
		"No station, collision or guidance appears before commissioning")
	var shared := view._thargoid_shells[first].mesh
	_check_geometry(shared, first)
	var seen := {}
	for tick in range(120):
		pilot._advance_world_calendar(300.0)
		var stage := pilot.thargoid_level(first)
		if tick == 0:
			view.sync(pilot, 0.0)
			_expect(stage == 0 and not view._stations[first].visible,
				"Surveying the first site leaves the orbit empty")
		if stage > 0 and not seen.has(stage):
			seen[stage] = true
			view.sync(pilot, 0.0)
			var shell := view._thargoid_shells[first]
			_expect(shell.is_visible_in_tree() and shell.mesh == shared and shell.stage == stage
				and pilot._blocked(pilot.target_position(first))
				and shell.paint.get_shader_parameter("growth") == stage, "Colony stage %d reaches the existing shader" % stage)
	_expect(seen.size() == 3, "All three living stages follow simulation growth")
	for colony: Dictionary in colonies:
		_enter(pilot, colony)
		var port: int = colony.port
		var point := pilot.target_position(port)
		view.sync(pilot, 0.0)
		var station := view._stations[port]
		var shell := view._thargoid_shells[port]
		_expect(station.visible and station.position.is_equal_approx(point)
			and Hull.form_for(port) == Hull.Form.THARGOID and view._thargoid_shells.size() == 1
			and shell.mesh == shared, "One cached carapace at " + str(colony.name))
		for profile: int in [0, 2, 1]:
			view.set_visual_profile(profile)
			_expect(shell.paint.get_shader_parameter("finish_quality") == profile and shell.mesh == shared,
				"Profile %d keeps the same visible and physical model" % profile)
		var elapsed := pilot.orbit_time
		var before := station.basis
		var phase: float = shell.paint.get_shader_parameter("pulse")
		view.sync(pilot, 0.1)
		_expect(shell.paint.get_shader_parameter("pulse") == phase and pilot.orbit_time == elapsed,
			"Render time cannot advance a paused pulse")
		pilot._advance_world_calendar(0.5)
		view.sync(pilot, 0.0)
		_expect(shell.paint.get_shader_parameter("pulse") != phase and station.basis != before
			and station.position.is_equal_approx(pilot.target_position(port)), "Orbital clock controls the rotating living shell")
		await process_frame
	for colony: Dictionary in colonies:
		_enter(pilot, colony)
		_dock_from_gate(view, pilot, colony.port)
	view.queue_free()
	await process_frame
	print("Thargoid station geometry and access: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _enter(pilot: Flight, colony: Dictionary) -> void:
	pilot.system_id = colony.system
	pilot.cartography.mark_discovered(colony.system, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(colony.system)
	pilot.position = pilot.target_gate(colony.port)
	pilot.velocity = pilot.target_velocity(colony.port)


func _check_geometry(mesh: Mesh, port: int) -> void:
	var data := mesh.surface_get_arrays(0)
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	_expect(mesh.get_surface_count() == 1 and not indices.is_empty() and indices.size() <= 24000 * 3,
		"One opaque indexed shell under 24,000 triangles")
	var outside := 0
	var invalid := 0
	for i in vertices.size():
		if not Hull.contains(port, vertices[i]):
			outside += 1
		if not vertices[i].is_finite() or not normals[i].is_normalized():
			invalid += 1
	_expect(outside == 0 and invalid == 0, "All %d shell vertices and normals match physical cover" % vertices.size())
	var blocked := 0
	for spoke in range(32):
		var direction := Vector2.from_angle(spoke * TAU / 32.0) * (Access.HATCH_RADIUS - 0.01)
		for step in range(54):
			if Hull.contains(port, Vector3(direction.x, direction.y, 2.75 + step * 0.25)):
				blocked += 1
	_expect(blocked == 0, "Neck supports leave the entire circular aperture clear")
	_expect(not Hull.contains(port, Vector3(22.0, 0, -4).rotated(Vector3.BACK, PI / 8.0)),
		"Empty space between the outer tips remains flyable")


func _dock_from_gate(view: View, pilot: Flight, port: int) -> void:
	if not _expect(pilot.select_target(port), "Choose a developed colony"):
		return
	pilot.set_autopilot(true)
	var opened := false
	for frame in range(2700):
		if not pilot.autopilot:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if not opened and pilot.dock_access_status(port).ready:
			view.sync(pilot, 0.0)
			var hatch := view._dock_hatches[port]
			opened = hatch.global_position.distance_to(pilot.dock_hatch_position(port)) < 0.01 \
				and hatch.leaves[0].rotation.y < -1.5 and hatch.signal_paint.albedo_color == Color("#75eac0")
	_expect(opened and pilot.docked == port and pilot.ship.hull == 100.0,
		"Fly through the real illuminated hatch without hull damage: " + pilot.status_message)
	_expect(Fixture.depart(pilot) and pilot.ship.hull == 100.0, "Normal departure clears all eight struts")


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(label)
	return condition

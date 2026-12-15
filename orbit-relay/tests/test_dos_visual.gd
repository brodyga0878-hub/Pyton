extends SceneTree

const Atmosphere := preload("res://scripts/atmosphere.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Hull := preload("res://scripts/station_hull.gd")
const Stars := preload("res://scripts/star_view.gd")
const View := preload("res://scripts/flight_view.gd")
const SOL := Catalog.SOLAR_SYSTEM
const GATEWAY := Catalog.GATEWAY_SYSTEM
const STEP := 1.0 / 60.0

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_check_ports()
	var view := View.new()
	root.add_child(view)
	_check_solar(view)
	await process_frame
	_check_system(view, GATEWAY)
	await process_frame
	_check_system(view, Catalog.GALAXY_CENTER_SYSTEM)
	await process_frame
	_check_system(view, 837286) # Castor, multiple luminous companions.
	await process_frame
	_check_system(view, 965246) # Alkaid, 54 records.
	await process_frame
	_check_system(view, Catalog.LAVE_SYSTEM)
	await process_frame
	for entry: Array in [[Catalog.LAVE_SYSTEM, 3], [SOL, 18], [SOL, 13]]:
		_dock_from_gate(view, entry[0], entry[1])
		await process_frame
	view.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("DOS flight visuals: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _check_ports() -> void:
	var classes := [0, 0, 0]
	for id in range(Catalog.FIRST_DOS_SITE, Catalog.FIRST_THARGOID_SITE):
		if not Catalog.is_port(id) or Ground.is_port(id):
			continue
		var form := Hull.form_for(id)
		classes[form] += 1
		var examples := [Vector3(17, 0, -4).rotated(Vector3.BACK, PI * 0.16),
			Vector3(17, 4, -4.3), Vector3(0, 18, -4.8)]
		_expect(form == Catalog.site(id).dos_type - 32 and Hull.contains(id, examples[form])
			and not Hull.contains(id, Vector3(0, 0, 2)), "Hull and open axial approach %d" % id)
	_expect(classes == [52, 49, 16], "All 117 original orbital stations have a collision silhouette")


func _pilot(id: int) -> Flight:
	var pilot := Flight.new()
	if id == SOL:
		pilot.start_solar_voyage()
	else:
		pilot.system_id = id
		pilot.cartography.mark_discovered(id, 0.0)
		pilot.docked = -1
		pilot._port_account.leave()
		pilot.target = Catalog.star_for(id)
		pilot.position = pilot.target_gate(pilot.target)
		pilot.velocity = pilot.target_velocity(pilot.target)
	return pilot


func _check_solar(view: View) -> void:
	var sim := _pilot(SOL)
	view.sync(sim, 0.0)
	_expect(view._stations.size() == 18 and view._gate_materials.size() == 18,
		"All eight stations and ten surface ports get their own approach")
	var first := Catalog.dos_target(SOL, 13)
	var second := Catalog.dos_target(SOL, 14)
	var a: MeshInstance3D = view._stations[first].get_child(0)
	var b: MeshInstance3D = view._stations[second].get_child(0)
	_expect(a.mesh == b.mesh and view._dock_hatches[first] != view._dock_hatches[second],
		"Stations share the casing geometry without sharing their hatches")
	var moon_id := Catalog.dos_target(SOL, 27)
	var moon: Node3D = view._surface_views[moon_id]
	_expect(view._surface_views.has(Catalog.dos_target(SOL, 41)) and moon._distance_mesh != null
		and moon._planet_mesh.mesh == moon._distance_mesh and moon._debris == null,
		"Distant Amalthea and Hyperion are visible without generating landing terrain")
	sim.target = moon_id
	sim.position = sim.target_gate(moon_id)
	view.sync(sim, 0.0)
	var detail: Mesh = moon._planet_mesh.mesh
	_expect(detail != moon._distance_mesh and moon._debris != null and moon._gate.visible
		and moon.position == sim.target_position(moon_id), "Approach streams the surveyed mesh with its landing gate")
	for quality: int in [0, 2, 1]:
		view.set_visual_profile(quality)
		_expect(moon._planet_mesh.mesh == detail and moon._debris.visible == (quality > 0),
			"The profile controls debris while retaining precise landing geometry")
	sim.position = sim.target_gate(Catalog.SOLAR_EARTH)
	view.sync(sim, 0.0)
	var earth: Node3D = view._surface_views[Catalog.SOLAR_EARTH]
	_expect(is_equal_approx(float(earth._surface_paint.get_shader_parameter("temperate_radius")), earth._radius),
		"Earth uses the temperate world shader at its configured radius")
	var weather: Texture2D = earth._surface_paint.get_shader_parameter("weather_detail")
	_expect(weather == preload("res://assets/materials/cloud_bands.png")
		and weather != earth._surface_paint.get_shader_parameter("surface_detail")
		and earth._surface_paint.shader != moon._surface_paint.shader,
		"Temperate clouds have their own triplanar texture without burdening the rocky moon material")
	var air := Atmosphere.profile(Catalog.SOLAR_EARTH)
	var shell: SphereMesh = view._atmosphere._shell_meshes[Catalog.SOLAR_EARTH]
	var optical: ShaderMaterial = view._atmosphere._shell_paints[Catalog.SOLAR_EARTH]
	var height := float(optical.get_shader_parameter("air_height"))
	_expect(height > 0.0 and height < air.height and is_equal_approx(shell.radius, earth._radius + height)
		and float(optical.get_shader_parameter("air_density")) < air.density,
		"The optical layer covers its mesh without extending the dense blue limb to the whole entry corridor")
	var target_mesh: Mesh = earth._planet_mesh.mesh
	var saved := sim.snapshot()
	for quality: int in [0, 2, 1]:
		view.set_visual_profile(quality)
		_expect(earth._planet_mesh.mesh == target_mesh and earth._surface_paint.get_shader_parameter("profile") == quality
			and earth._surface_paint.get_shader_parameter("weather_detail") == weather,
			"Switching planetary quality retains the surveyed Earth terrain and weather texture")
	_expect(saved == sim.snapshot() and air == Atmosphere.profile(Catalog.SOLAR_EARTH),
		"Planetary quality changes leave flight and heat profiles intact")
	_expect(moon._planet_mesh.mesh == moon._distance_mesh and moon._debris == null, "Leaving releases the remote moon detail")
	_check_geometry(view, sim)


func _check_system(view: View, system: int) -> void:
	var pilot := _pilot(system)
	var state := pilot.snapshot()
	view.sync(pilot, 0.0)
	_expect(pilot.snapshot() == state, "Visual loading does not change the voyage in %d" % system)
	_check_geometry(view, pilot)
	if system == GATEWAY:
		_expect(view._gas_giant_views.size() >= 5 and view._stations.size() >= 12,
			"Gateway has a full set of physical gas giants and ports")
		var first: ShaderMaterial = view._gas_giant_views[Catalog.dos_target(GATEWAY, 2)].material
		var second: ShaderMaterial = view._gas_giant_views[Catalog.dos_target(GATEWAY, 3)].material
		_expect(first != second and first.shader == second.shader and first.get_shader_parameter("pattern_phase")
			!= second.get_shader_parameter("pattern_phase"), "One weather shader, independent banding per giant")
	if system == Catalog.GALAXY_CENTER_SYSTEM:
		_expect(view._stellar_views.size() == 2, "Both stars of Quena are visible")
	if view._stellar_views.size() > 2:
		var companion: int = view._stellar_views.keys().back()
		pilot.position = pilot.target_position(companion) + Vector3.BACK * 300.0
		view.sync(pilot, 0.0)
		_expect(view._companion_id == companion and (-view._fill.basis.z).dot(Vector3.BACK) > 0.999,
			"The dominant companion follows the ship without adding a directional light per star")


func _check_geometry(view: View, sim: Flight) -> void:
	for seconds: float in [0.0, 91.25]:
		sim.orbit_time = seconds
		sim.elapsed = seconds
		view.sync(sim, 0.0)
		var total := 0
		for group: Dictionary in [view._stations, view._surface_views, view._stellar_views, view._gas_giant_views]:
			total += group.size()
			for id: int in group:
				var body: Node3D = group[id].planet if Catalog.is_gas_giant(id) else group[id]
				var expected := sim.docking_position(id) if Ground.is_port(id) else sim.target_position(id)
				_expect(body.visible and body.position.distance_to(expected) < 0.01 and body.basis.is_finite()
					and body.position.distance_to(view.camera.position) < view.camera.far,
					"Visible and at orbital position %d at %.2f" % [id, seconds])
				if Catalog.is_gas_giant(id):
					var source := Stars.dominant_source(view._stellar_views, expected)
					var direction := expected.direction_to(sim.target_position(source))
					_expect(group[id].material.get_shader_parameter("light_direction").is_equal_approx(direction),
						"Physical gas giant %d follows its strongest star" % id)
		_expect(total == sim.local_targets().size(), "All targets, no left-over objects from another system")


func _dock_from_gate(view: View, system: int, station: int) -> void:
	var sim := _pilot(system)
	var port := Catalog.dos_target(system, station)
	sim.position = sim.target_gate(port)
	sim.velocity = sim.target_velocity(port)
	sim.select_target(port)
	sim.set_autopilot(true)
	var opened := false
	for frame in range(60 * 45):
		if not sim.autopilot:
			break
		sim.update(STEP, Vector2.ZERO, 0.0, false, false)
		if not opened and sim.dock_access_status(port).ready:
			view.sync(sim, 0.0)
			var hatch := view._dock_hatches[port]
			opened = hatch.global_position.distance_to(sim.dock_hatch_position(port)) < 0.01 \
				and hatch.leaves[0].rotation.y < -1.5
	_expect(opened and sim.docked == port and sim.ship.hull == 100.0,
		"Fly through the rendered hatch of %s, %s" % [sim.target_name(port), sim.status_message])


func _expect(value: bool, message: String) -> void:
	_checks += 1
	if not value:
		_failures.append(message)

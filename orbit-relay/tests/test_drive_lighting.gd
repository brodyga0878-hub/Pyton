extends SceneTree

const View := preload("res://scripts/flight_view.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr(label)


func _run() -> void:
	var view := View.new()
	var flight := Flight.new()
	root.add_child(view)
	view.sync(flight, 0.0)
	var drive := view._drive
	var band: MeshInstance3D = view._stars.get_node("GalacticBand")
	var density: Texture2D = band.material_override.get_shader_parameter("density")
	_check(density.get_size() == Vector2(4096, 512) and band.cast_shadow == 0,
		"The packaged scalar star map is bound to the shadowless sky")
	_check(band.basis.y.is_equal_approx(view._ship_finishes[0].get_shader_parameter("galactic_north"))
			and band.material_override.render_priority < view._stars.material_override.render_priority,
		"Metal reflections use the same sky plane, behind the star points")
	_check(flight.docked >= 0 and not view._jets[0].visible and drive.face.get_shader_parameter("power") == 0.0,
		"A stopped ship at its berth has dark engine faces")
	flight.docked = -1
	flight.throttle = 0.0
	view.sync(flight, 0.1)
	var idle: float = drive.face.get_shader_parameter("power")
	_check(idle > 0.0 and not view._jets[0].visible and drive.plume.get_shader_parameter("power") == 0.0,
		"A coasting ship keeps its chamber light but no thrust trail")
	flight.throttle = 0.7
	view.sync(flight, 0.25)
	var normal: float = drive.face.get_shader_parameter("power")
	var length: float = view._jets[0].scale.y
	var phase: float = drive.plume.get_shader_parameter("phase")
	_check(normal > idle and view._jets[0].visible and drive.halo.get_shader_parameter("power") == normal,
		"Throttle heats the main drive, rim and boosters together")
	flight.boost = true
	view.sync(flight, 0.0)
	_check(drive.face.get_shader_parameter("power") > normal and view._jets[0].scale.y > length
			and drive.plume.get_shader_parameter("phase") == phase,
		"Boost adds light and length without advancing a paused plume")
	var original := flight.snapshot()
	for quality: int in [0, 1, 2, 0]:
		view.set_visual_profile(quality)
		view.sync(flight, 0.0)
		_check(band.visible == (quality > 0) and drive.plume.get_shader_parameter("detail") == (quality > 0)
				and view._stars.global_position.is_equal_approx(view.camera.global_position)
				and band == view._stars.get_node("GalacticBand") and original == flight.snapshot(),
			"Graphics changes retain a camera-centred sky and the flight state")
	_check(drive.sync(0.0, false, true, 0.0, false) and drive.plume.get_shader_parameter("power") > normal,
		"Transit keeps exhaust active independently of throttle")
	_check(not drive.sync(0.0, false, false, 1.0, true) and drive.face.get_shader_parameter("power") == 0.0,
		"An offline drive cannot ignite even if a throttle input remains")
	view.set_visual_profile(2)
	for id: String in Ships.HULLS:
		flight.ship.swap_hull(id)
		view.sync(flight, 0.0)
		var halos := 0
		for layer: Node3D in view._ship_fittings:
			if layer is MeshInstance3D and layer.material_override == drive.halo:
				halos += 1
				_check(layer.get_parent().material_override == drive.face and layer.visible
						and layer.get_parent().mesh is CylinderMesh, id + " has an attached aft glow")
		_check(halos == (3 if view._jets.size() == 1 else 2) and view._ship_hull_id == id, id + " drive layout")
		for jet: MeshInstance3D in view._jets:
			var scale_at_rest: Vector3 = jet.get_meta("rest_scale")
			_check(jet.material_override == drive.plume and jet.visible and jet.mesh.rings > 8
					and jet.scale.is_equal_approx(scale_at_rest * Vector3(1.0, length * 1.45, 1.0)),
				id + " keeps its own nozzle proportions under boost")
		await process_frame
	view._load_sector(Catalog.VELAR_SYSTEM)
	_check(view._stars.has_node("GalacticBand") and view._stars.get_node("GalacticBand").visible,
		"Sky follows a sector change without losing the graphics preference")
	view.queue_free()
	await process_frame
	print("Drive and sky: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

extends SceneTree
## Post-growth approach in the active FlightView, with cinematic camera placement.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const View := preload("res://scripts/flight_view.gd")


func _initialize() -> void:
	_render.call_deferred()


func _render() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var view := View.new()
	root.add_child(view)
	view.set_visual_profile(2)
	var colony: Dictionary = Catalog.thargoid_colonies()[0]
	var pilot := Flight.new()
	pilot._advance_world_calendar(35996.0)
	pilot.system_id = colony.system
	pilot.cartography.mark_discovered(colony.system, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = colony.port
	pilot.position = pilot.target_gate(colony.port)
	pilot.velocity = pilot.target_velocity(colony.port)
	if not pilot.dock_clearance_action():
		push_error("Unable to request clearance")
		quit(1)
		return
	pilot._advance_world_calendar(4.0)
	pilot.target = Catalog.star_for(colony.system)
	var level: int = pilot.thargoid_level(colony.port)
	if level != 3 or not pilot.dock_access_status(colony.port).ready:
		push_error("Colony or hatch not yet active")
		quit(1)
		return
	var port := pilot.target_position(colony.port)
	var sun := pilot.target_position(pilot.target)
	var radial := sun.direction_to(port)
	var side := radial.cross(Vector3.UP).normalized()
	var angle := -0.80
	var eye := port + 62.0 * (radial * cos(angle) + side * sin(angle))
	var forward := eye.direction_to(port).slerp(eye.direction_to(sun), 0.36)
	var frame := Basis.looking_at(forward, Vector3.UP).rotated(forward, -0.06)
	frame = frame.rotated(frame.x, -0.10)
	pilot.position = eye + frame * Vector3(4.0, -4.5, -15.0)
	var attitude := frame.rotated(frame.x, 0.25).rotated(frame.y, 0.24).rotated(forward, 0.25).get_euler()
	pilot.yaw = attitude.y
	pilot.pitch = attitude.x
	pilot.roll = attitude.z
	pilot.throttle = 0.36
	view.sync(pilot, 0.0)
	view.camera.transform = Transform3D(frame, eye)
	view.camera.fov = 54.0
	view._stars.position = eye
	for star: Node3D in view._stellar_views.values():
		star.update_approach(eye, pilot.position, false, false)
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := OS.get_cmdline_user_args()[0].path_join("Elite-0.154.0-thargoid.png")
	var code := root.get_texture().get_image().save_png(filename)
	print("%s • %s • stage %d • %s" % [filename, colony.name, level, error_string(code)])
	view.queue_free()
	await process_frame
	quit(0 if code == OK else 1)

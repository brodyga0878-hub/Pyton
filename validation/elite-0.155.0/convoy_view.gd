extends SceneTree
## Staged camera above an actual inbound merchant, with unmodified ship,
## star and station transforms at the indicated mission time.
const Import := preload("res://scripts/voyage_import.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const View := preload("res://scripts/flight_view.gd")
const C := preload("res://scripts/sector_catalog.gd")

func _initialize() -> void:
	_render.call_deferred()

func _render() -> void:
	var output := OS.get_cmdline_user_args()[0]
	var pilot := Flight.new()
	if Import.load_file(output.path_join("Elite-0.155.0-Phiandze.zip"), pilot.restore).error != OK:
		quit(1)
		return
	root.msaa_3d = Viewport.MSAA_4X
	var view := View.new()
	root.add_child(view)
	view.set_visual_profile(2)
	pilot._port_account.leave()
	pilot.docked = -1
	pilot.target = C.star_for(pilot.system_id)
	for sec in [3470, 3495, 3535, 3575]:
		pilot._advance_world_calendar(sec - pilot.orbit_time)
		var contacts := pilot.traffic_contacts().filter(func(c): return c.get("motion", "") == "arrival")
		if contacts.size() != 1:
			quit(2)
			return
		var point: Vector3 = contacts[0].position
		var port := pilot.target_position(C.FIRST_THARGOID_SITE)
		var sun := pilot.target_position(pilot.target)
		var near := port.direction_to(point)
		var outer := sun.direction_to(point)
		var center := near.slerp(outer, 0.5)
		for angle: float in [0.14, 0.22]:
			var eye := point + (center + Vector3.UP * angle) * 46
			var axis := eye.direction_to(port).slerp(eye.direction_to(sun), 0.5).slerp(eye.direction_to(point), 0.36)
			var frame := Basis.looking_at(axis, Vector3.UP).rotated(axis, 0.32 if angle < 0.2 else -0.45)
			pilot.position = eye - axis * 45.0
			pilot.velocity = contacts[0].velocity
			view.sync(pilot, 0.0)
			view.camera.transform = Transform3D(frame, eye)
			view.camera.fov = 25.0
			view._stars.position = eye
			for star: Node3D in view._stellar_views.values():
				star.update_approach(eye, pilot.position, false, false)
			await process_frame
			await RenderingServer.frame_post_draw
			var name := output.path_join("convoy-%d-%d.png" % [sec, roundi(angle * 100)])
			if root.get_texture().get_image().save_png(name) != OK:
				quit(3)
				return
	view.queue_free()
	await process_frame
	quit(0)

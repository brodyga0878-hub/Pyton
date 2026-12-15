extends SceneTree
const View := preload("res://scripts/traffic_view.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

func _initialize():
	_run.call_deferred()

func _run():
	var view := View.new()
	root.add_child(view)
	view.set_visual_profile(2)
	var pilot := Flight.new()
	pilot._advance_world_calendar(36000.0)
	pilot.system_id = Catalog.THARGOID_SYSTEMS[0]
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.target = Catalog.star_for(pilot.system_id)
	var ships := pilot.traffic_contacts()
	for i in range(ships.size()):
		ships[i].position = [Vector3(-16,0,0), Vector3(1,0,0),Vector3(15,0,0)][i]
		ships[i].forward = Vector3.FORWARD.rotated(Vector3.UP,(i - 1)*0.4)
	view.sync(ships,[])
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.fov = 34
	cam.position = Vector3(-1.5,31,29)
	cam.look_at(Vector3(-1.5,0,0))
	cam.current=true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("071829")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("85a7b6")
	env.ambient_light_energy = 0.4
	cam.environment=env
	var sun := DirectionalLight3D.new()
	root.add_child(sun)
	sun.rotation_degrees = Vector3(-54,-43,0)
	sun.light_energy = 1.24
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	var filename := OS.get_cmdline_user_args()[0].path_join("Elite-0.154.0-fleet.png")
	root.get_texture().get_image().save_png(filename)
	quit()

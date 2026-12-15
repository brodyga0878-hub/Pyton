extends SceneTree
## Cinematic camera placements. Production models, materials, lights and
## orbital ephemerides. No HUD, overlays, postprocessing or scene replacements.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const View := preload("res://scripts/flight_view.gd")
const SOL := Catalog.SOLAR_SYSTEM
const LAVE := Catalog.LAVE_SYSTEM
const QUENA := Catalog.GALAXY_CENTER_SYSTEM
var _view := View.new()


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	root.add_child(_view)
	_view.set_visual_profile(2)
	await _station(LAVE, 5600.0, 2, 3, 64.0, 0.78, 55.0, "lave")
	await _station(SOL, 2500.0, 5, 13, 84.0, 0.53, 38.0, "earth")
	await _binary()
	_view.queue_free()
	await process_frame
	quit(0)


func _start(id: int, epoch: float) -> Flight:
	var pilot := Flight.new()
	pilot.system_id = id
	pilot.cartography.mark_discovered(id, 0.0)
	pilot.docked = -1
	pilot._port_account.leave()
	pilot.orbit_time = epoch
	pilot.elapsed = epoch
	return pilot


func _station(id: int, epoch: float, world: int, berth: int, distance: float, angle: float, fov: float, label: String) -> void:
	var pilot := _start(id, epoch)
	var host := pilot.target_position(Catalog.dos_target(id, world))
	var port := pilot.target_position(Catalog.dos_target(id, berth))
	var radial := host.direction_to(port)
	var eye := port + distance * (radial * cos(angle) + Vector3.BACK * sin(angle))
	var forward := eye.direction_to(port).slerp(eye.direction_to(host), 0.47)
	var frame := Basis.looking_at(forward, radial.cross(Vector3.BACK)).rotated(forward, 0.18)
	_fly(pilot, eye, frame, fov, 19.0, Vector2(-0.15, -0.63))
	await _save(label)


func _binary() -> void:
	var pilot := _start(QUENA, 1220.0)
	var a := pilot.target_position(Catalog.dos_target(QUENA, 2))
	var b := pilot.target_position(Catalog.dos_target(QUENA, 3))
	var axis := a.direction_to(b)
	var eye := b + axis * 2900.0 + axis.cross(Vector3.UP).normalized() * 525.0
	var forward := eye.direction_to(a).slerp(eye.direction_to(b), 0.39)
	var frame := Basis.looking_at(forward, Vector3.UP).rotated(forward, 0.22)
	_fly(pilot, eye, frame, 12.0, 65.0, Vector2(-0.35, -0.55))
	await _save("quena")


func _fly(pilot: Flight, eye: Vector3, frame: Basis, fov: float, reach: float, offset: Vector2) -> void:
	var aperture := tan(deg_to_rad(fov * 0.5))
	pilot.position = eye + frame * Vector3(offset.x * aperture, offset.y * aperture, -1.0) * reach
	pilot.target = Catalog.star_for(pilot.system_id)
	var angles := frame.rotated(frame.x, 0.29).rotated(frame.y, -0.48).get_euler()
	pilot.yaw = angles.y
	pilot.pitch = angles.x
	pilot.roll = angles.z
	pilot.throttle = 0.30
	_view.sync(pilot, 0.0)
	_view.camera.transform = Transform3D(frame, eye)
	_view.camera.fov = fov
	_view._stars.position = eye
	for star: Node3D in _view._stellar_views.values():
		star.update_approach(eye, pilot.position, false, false)


func _save(suffix: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := "Elite-0.151.0-%s.png" % suffix
	var code := root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(filename))
	if code != OK:
		push_error(error_string(code))
		quit(1)
	print(filename)

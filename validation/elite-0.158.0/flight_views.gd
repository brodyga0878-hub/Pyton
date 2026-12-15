extends SceneTree
## Launch a fresh data directory with a graphical Godot instance and
## -- /output/directory /absolute/path/Elite-0.156.0-Earth.zip
## The world clock is held during the camera and quality tour. The two
## independent flight sequences run the ordinary flight model at 60 Hz.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const STEP := 1.0 / 60.0
const SOLAR_SHA := "5007391dc637db15cd36e1d61476507ba443e9e2b5e6f0786800bb8e907aa79d"
const HD := 1
const FINGER := 4
const QUARTER := Vector2(58, 2)

var game: Node
var console: Control
var prefix: String
var checks := 0
var images := {}


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		printerr("Failed: ", label)
		quit(1)
	return condition


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless":
		printerr("Needs a display and -- /output/directory /path/Earth.zip")
		quit(2)
		return
	if not _check(DirAccess.make_dir_recursive_absolute(args[0]) == OK and FileAccess.get_sha256(args[1]) == SOLAR_SHA,
			"Create output directory and verify the published voyage archive"):
		return
	var release := "Elite-%s" % ProjectSettings.get_setting("application/config/version")
	prefix = args[0].path_join("%s-%d-" % [release, root.size.x])
	var station := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	var pilot := Flight.new()
	if not _check(Import.load_file(args[1], pilot.restore).error == OK and pilot.target == Catalog.SOLAR_EARTH
			and pilot.reference_site() == station and pilot.frame_status().relative_speed < 0.01
			and pilot.ship.hull == 100.0 and pilot.docked < 0 and not pilot.landed and not pilot.autopilot,
			"Restore the published solar flight at Abraham Lincoln"):
		return
	print("Pilot ", args[1].get_file(), " · SHA256 ", SOLAR_SHA, " · time ", pilot.orbit_time, " · hull ", pilot.ship.hull_id,
		" · fuel ", pilot.ship.fuel, " · station ", pilot.target_name(station), " · distance ",
		pilot.position.distance_to(pilot.target_position(station)), " · relative speed ", pilot.frame_status().relative_speed)
	var saved := Settings.new()
	if not _check(not FileAccess.file_exists(Settings.PATH) and saved.change("hud_mode", HD)
			and saved.change("quality", 2) and saved.save_preferences() == OK,
			"Use a fresh isolated settings directory with HD and high detail"):
		return
	game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = pilot
	console = game._hud._console
	var before := _pilot_state(pilot)
	if not await _capture("earth", Camera.Mode.EXTERIOR) or not await _profiles():
		return
	if not await _orbit():
		return
	if not _check(_pilot_state(pilot) == before, "Camera and quality changes did not change the voyage"):
		return
	var powered := Flight.new()
	if not _check(Import.load_file(args[1], powered.restore).error == OK and _pilot_state(powered) == before,
			"Separate engine demonstration starts from identical flight data"):
		return
	game.flight = powered
	if not await _thrust(powered):
		return
	game.flight = pilot
	if not _check(_pilot_state(pilot) == before, "Return to the intact docking voyage"):
		return
	if not _tap("camera_exterior"):
		return
	game._update_display(0.5)
	if not _check(pilot.select_target(station), "Select nearby orbital station"):
		return
	if not await _autodock(pilot, station):
		return
	if not _check(FileAccess.get_sha256(args[1]) == SOLAR_SHA, "Source archive unchanged"):
		return
	print("Images · ", images.size(), " complete frames · published ZIP unchanged.")
	print("Flight at ", root.size, " · ", checks, " checks, 0 failures.")
	game.queue_free()
	await process_frame
	quit(0)


func _pilot_state(pilot: Flight) -> Array:
	return [pilot.orbit_time, pilot.system_id, pilot.position, pilot.velocity, pilot.attitude(), pilot.throttle,
		pilot.reference_site(), pilot.target, pilot.docked, pilot.landed_site, pilot.ship.hull, pilot.ship.fuel,
		pilot.credits, pilot.autopilot]


func _tap(action: String) -> bool:
	var area: Rect2 = console.key_rect(action)
	if not _check(console.is_visible_in_tree() and not console.disabled(action) and area.has_area()
			and console.key_at(area.get_center()) == action, "Console key " + action):
		return false
	for down in [true, false]:
		var tap := InputEventScreenTouch.new()
		tap.index = FINGER
		tap.pressed = down
		tap.position = area.get_center()
		root.push_input(tap, true)
	return true


func _profiles() -> bool:
	var pose: Transform3D = game._view.camera.transform
	for profile in [0, 1, 2]:
		if not _check(game.presentation.change("quality", profile), "Switch quality"):
			return false
		game._apply_presentation()
		var label := "quality%d" % profile
		if not await _capture(label, Camera.Mode.EXTERIOR, 0.0):
			return false
		print("Quality ", profile, " · ", Settings.OPTIONS.quality[profile], " · MSAA level ", root.msaa_3d)
		if not _check(game._view._visual_profile == profile and root.msaa_3d == game.ANTIALIASING[profile]
				and game._view.camera.transform.is_equal_approx(pose), "Same viewpoint at " + label):
			return false
	return _check(images.quality0 != images.quality1 and images.quality1 != images.quality2
		and images.quality0 != images.quality2, "All three rendered views differ")


func _orbit() -> bool:
	if not _tap("camera_cockpit") or not await _capture("cockpit", Camera.Mode.COCKPIT):
		return false
	if not _enter_orbit() or not await _capture("orbit", Camera.Mode.ORBIT):
		return false
	if not await _closeup("stern", Vector2(0, 0), 60):
		return false
	if not await _closeup("quarter", QUARTER, 58):
		return false
	if not await _closeup("night", Vector2(-71, 3), 56):
		return false
	return await _closeup("sunrise", Vector2(-120, 6), 54)


func _enter_orbit() -> bool:
	if not _tap("camera_exterior"):
		return false
	game._update_display(0.5)
	if not _tap("camera_orbit"):
		return false
	game._update_display(0.5)
	return true


func _closeup(label: String, bearing: Vector2, half_arc: float) -> bool:
	# Two ordinary orbit drags, briefly switching to chase between them.
	# Capture the midpoint of the in-game camera interpolation. No camera
	# transform, FOV, visibility flag or world coordinate is assigned here.
	if not _enter_orbit():
		return false
	var arc := Vector2(half_arc, 0)
	_rotate(bearing - arc)
	game._update_display(0.5)
	if not _tap("camera_exterior"):
		return false
	game._update_display(0.05)
	if not _tap("camera_orbit"):
		return false
	game._update_display(0.0)
	_rotate(bearing + arc)
	if not await _capture(label, Camera.Mode.ORBIT, Camera.TRANSITION_SECONDS * 0.5):
		return false
	var view: Node3D = game._view
	var radius: float = view.camera.position.distance_to(game.flight.position)
	return _check(view._camera_director.transitioning() and view._ship.visible
		and radius >= Camera.HULL_CLEARANCE and radius < 8.0, "Hull visible in camera transition " + label)


func _rotate(direction: Vector2) -> void:
	var deviation := Vector2(-deg_to_rad(direction.x), deg_to_rad(direction.y) - Camera.ORBIT_INITIAL_ELEVATION)
	game._view.drag_orbit_camera(deviation / Camera.ORBIT_RADIANS_PER_PIXEL)


func _thrust(pilot: Flight) -> bool:
	for i in 30:
		if pilot.throttle >= 0.7:
			break
		if not _tap("throttle_up"):
			return false
	var start := pilot.orbit_time
	var fuel := pilot.ship.fuel
	var origin := pilot.position
	for tick in 15:
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	print("Thrust · ", pilot.throttle, " · ", pilot.orbit_time - start, " s · speed ", pilot.speed(),
		" · hull ", pilot.ship.hull, " · fuel ", pilot.ship.fuel)
	if not _check(is_equal_approx(pilot.throttle, 0.7) and not pilot.boost and pilot.ship.hull == 100.0
			and pilot.ship.fuel < fuel and origin.distance_to(pilot.position) > 0.0,
			"Ordinary thrust consumes fuel and advances the ship with no boost or damage"):
		return false
	return await _closeup("thrust", QUARTER, 58)


func _autodock(pilot: Flight, target: int) -> bool:
	game._update_display(0.0)
	await process_frame
	if not _tap("autopilot") or not _check(pilot.autopilot, "Automatic approach"):
		return false
	var start := pilot.orbit_time
	for tick in range(60 * 90):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		if pilot.autopilot_phase != "Стыковка" or images.has("ring"):
			continue
		var distance := pilot.position.distance_to(pilot.target_position(target))
		if distance <= 49 and not images.has("docking"):
			if not await _capture("docking", Camera.Mode.EXTERIOR):
				return false
		elif distance <= 12 and not await _capture("ring", Camera.Mode.EXTERIOR):
			return false
	print("docking · ", pilot.orbit_time - start, " s · hull ", pilot.ship.hull, " · ", pilot.status_message)
	return _check(images.has("docking") and images.has("ring") and pilot.docked == target
		and pilot.ship.hull == 100.0 and pilot.station_services_available(), "Dock with services and intact hull")


func _capture(label: String, mode: int, duration := 0.5) -> bool:
	game._update_display(duration)
	await process_frame
	game._update_display(0.0)
	await RenderingServer.frame_post_draw
	var camera: Camera3D = game._view.camera
	if not _check(game._camera_mode == mode and game._hud._compact_flight and console.hd
			and not game._overlay_open() and camera.transform.is_finite()
			and is_equal_approx(camera.basis.determinant(), 1.0),
			"HD console and requested camera " + label):
		return false
	var path := prefix + label + ".png"
	var frame := root.get_texture().get_image()
	if not _check(frame.get_size() == root.size and frame.save_png(path) == OK, "Write " + label):
		return false
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var crop := Rect2i(0, 0, root.size.x, floori(root.size.y * 0.6))
	digest.update(frame.get_region(crop).get_data())
	images[label] = digest.finish().hex_encode()
	print("Capture ", path.get_file(), " · ", Camera.translated_name(mode), " · tick ", game.flight.orbit_time,
		" · pose ", camera.transform, " · fov ", camera.fov, " · upper 60% SHA256 ", images[label])
	return true

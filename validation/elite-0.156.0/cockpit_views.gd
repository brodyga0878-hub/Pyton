extends SceneTree
## Capture the production cockpit using pilot commands, the real camera, and
## touch events. Run with an isolated XDG_DATA_HOME and a graphical display.
## -- /output/dir /path/Elite-0.154.0-Thargoids.zip [existing-Earth.zip]
## Without an existing save a new solar pilot flies to Abraham Lincoln.
## An existing ZIP skips the manual approach so each resolution starts at the
## exact same pilot state. No coordinate edits or camera staging.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const STEP := 1.0 / 60.0
const HIVE := Catalog.FIRST_THARGOID_SITE
var game: Node
var prefix: String
var station: int
var checks := 0
var console: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() not in [2, 3] or DisplayServer.get_name() == "headless":
		printerr("Needs a display and -- /output/directory /path/Thargoids.zip [existing-Earth.zip]")
		quit(2)
		return
	var destination := args[0]
	if not _check(DirAccess.make_dir_recursive_absolute(destination) == OK, "Create output directory"):
		return
	var release := "Elite-%s" % ProjectSettings.get_setting("application/config/version")
	prefix = destination.path_join("%s-%d-" % [release, root.size.x])
	station = Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	var demo := args[2] if args.size() == 3 else destination.path_join(release + "-Earth.zip")
	if args.size() == 2 and not _solar_flight(demo):
		return
	var pilot := Flight.new()
	if not _check(Import.load_file(demo, pilot.restore).error == OK and _near_station(pilot), "Resume solar ZIP"):
		return
	print("Pilot ", demo, " · SHA256 ", FileAccess.get_sha256(demo), " · time ", pilot.orbit_time,
		" · fuel ", pilot.ship.fuel, " · station ", pilot.target_name(station), " · distance ",
		pilot.position.distance_to(pilot.target_position(station)), " · relative speed ", pilot.frame_status().relative_speed)
	game = Game.instantiate()
	root.add_child(game)
	# Freeze the physics thread while capturing. All simulated steps below are
	# fixed 60 Hz updates using the same Flight.update as the production scene.
	game.set_process(false)
	game.set_physics_process(false)
	game.presentation.change("hud_mode", 1) # Compact on 0.155.0, DOS on 0.156.0
	game.presentation.change("quality", 2)
	game.presentation.change("language", 0)
	game.presentation.change("layout", 0)
	game._apply_presentation()
	game.flight = pilot
	if "_console" in game._hud:
		console = game._hud._console
	if not await _capture("earth", Camera.Mode.EXTERIOR):
		return
	if not _tap("camera_cockpit" if console else "camera") or not await _capture("cockpit", Camera.Mode.COCKPIT):
		return
	if not _tap("flight_menu") or not await _capture("menu", Camera.Mode.COCKPIT):
		return
	if not _check(game._hud._actions["report"].is_visible_in_tree(), "Report control accessible in menu"):
		return
	if not _tap("flight_menu"):
		return
	if console:
		for bank: int in [1, 2, 3]:
			if not _tap("tab%d" % bank) or not await _capture("f%d" % (bank + 1), Camera.Mode.COCKPIT):
				return
		if not _tap("tab0"):
			return
		game._update_display(1.5)
		await process_frame
	if not _tap("camera_exterior" if console else "camera"):
		return
	if not _check(pilot.select_target(station), "Select nearby orbital station"):
		return
	if not await _capture("clearance", Camera.Mode.EXTERIOR):
		return
	if not await _autodock(pilot, station, "docking", 49.0):
		return
	var guest := Flight.new()
	if not _check(Import.load_file(args[1], guest.restore).error == OK and guest.target == HIVE and not guest.autopilot,
			"Continue the previous approach to Miackce"):
		return
	game.flight = guest
	if not await _autodock(guest, HIVE, "hive", 38.0):
		return
	print("Cockpit at ", root.size, " · ", checks, " checks, 0 failures.")
	game.queue_free()
	await process_frame
	quit(0)


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		printerr("Failed: ", label)
		quit(1)
	return condition


func _solar_flight(path: String) -> bool:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	if not _check(pilot.set_reference_frame(station), "Follow station drift, keeping Earth as navigation target"):
		return false
	# Sidestep the Earth, then translate forward. Brake relative to the port
	# after each manoeuvre. Finally roll, yaw and pitch via the actual helm.
	_hold(pilot, 265, Vector3(-1.0, 0.092, 0.0).normalized())
	_hold(pilot, 190, Vector3.ZERO, true)
	_hold(pilot, 213, Vector3.BACK) # Positive Z input requests forward translation.
	_hold(pilot, 120, Vector3.ZERO, true)
	_hold(pilot, 3, Vector3.ZERO, false, Vector2.ZERO, -1.0)
	_hold(pilot, 37, Vector3.ZERO, false, Vector2.RIGHT)
	_hold(pilot, 4, Vector3.ZERO, false, Vector2.UP)
	if not _check(_near_station(pilot), "Manual approach with intact hull and matched velocity"):
		return false
	var archive := Session.new().export_report(pilot.snapshot(), path)
	return _check(archive.ok and archive.flight_state_source == "live", "Export active pilot, reject autosave fallback")


func _hold(pilot: Flight, frames: int, translation: Vector3, brake := false, steer := Vector2.ZERO, roll := 0.0) -> void:
	for tick in range(frames):
		pilot.update(STEP, steer, roll, false, brake, translation)


func _near_station(pilot: Flight) -> bool:
	var distance := pilot.position.distance_to(pilot.target_position(station))
	return pilot.target == Catalog.SOLAR_EARTH and pilot.reference_site() == station and distance > 45 and distance < 55 \
		and pilot.frame_status().relative_speed < 0.01 and pilot.ship.hull == 100.0 and pilot.ship.fuel > 90.0 \
		and pilot.docked < 0 and not pilot.landed and not pilot.autopilot


func _tap(action: String) -> bool:
	var area: Rect2
	if console:
		area = console.key_rect(action)
		if not _check(console.is_visible_in_tree() and not console.disabled(action) and area.has_area()
				and console.key_at(area.get_center()) == action, "Console key " + action):
			return false
	else:
		var button: Button = game._hud._actions[action]
		if not _check(button.is_visible_in_tree() and not button.disabled, "Visible touch action " + action):
			return false
		area = button.get_global_rect()
	for pressed: bool in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.pressed = pressed
		touch.position = area.get_center()
		root.push_input(touch, true)
	return true


func _autodock(pilot: Flight, target: int, label: String, distance: float) -> bool:
	game._update_display(0.0)
	await process_frame
	await process_frame
	if not _tap("autopilot") or not _check(pilot.autopilot, "Touch starts approach to " + label):
		return false
	var start := pilot.orbit_time
	var taken := false
	for tick in range(60 * 90):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		if not taken and pilot.autopilot_phase == "Стыковка" and pilot.position.distance_to(pilot.target_position(target)) <= distance:
			if not await _capture(label, Camera.Mode.EXTERIOR):
				return false
			taken = true
	print(label, " · ", pilot.orbit_time - start, " s · hull ", pilot.ship.hull, " · ", pilot.status_message)
	return _check(taken and pilot.docked == target and pilot.ship.hull == 100.0 and pilot.station_services_available(),
		"Reach dock with an intact ship and station services " + label)


func _capture(label: String, mode: int) -> bool:
	# Settle the camera transition and UI layout without advancing ship time.
	for delta: float in [0.0, 0.5, 0.0]:
		game._update_display(delta)
		await process_frame
	await RenderingServer.frame_post_draw
	if not _check(game._camera_mode == mode and game._hud._compact_flight, "HUD and camera " + label):
		return false
	var path := prefix + label + ".png"
	var frame := root.get_texture().get_image()
	print("Capture ", path)
	return _check(frame.get_size() == root.size and frame.save_png(path) == OK, "Write " + label)

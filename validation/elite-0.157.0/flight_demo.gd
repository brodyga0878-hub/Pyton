extends SceneTree
## Record a menu walkthrough followed by a live, fixed-step approach.
## -- /new/frames/directory /absolute/Elite-0.156.0-Earth.zip
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const FPS := 20
const INPUT_SHA := "5007391dc637db15cd36e1d61476507ba443e9e2b5e6f0786800bb8e907aa79d"
var game: Node
var frames := 0
var out := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or DisplayServer.get_name() == "headless" or FileAccess.file_exists(Settings.PATH):
		return _abort("Use an isolated home, a graphical session, an output directory and the solar ZIP")
	out = args[0]
	if not DirAccess.dir_exists_absolute(out) or not DirAccess.get_files_at(out).is_empty():
		return _abort("Expected an empty output directory")
	var pilot := Flight.new()
	if FileAccess.get_sha256(args[1]) != INPUT_SHA or Import.load_file(args[1], pilot.restore).error != OK:
		return _abort("Expected the original Earth.zip")
	var prefs := Settings.new()
	prefs.change("quality", 2)
	prefs.change("hud_mode", Settings.HD_HUD)
	if prefs.save_preferences() != OK:
		return _abort("Preferences unavailable")
	game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = pilot
	game._update_display(0.5)
	await process_frame
	game._update_display(0)
	await RenderingServer.frame_post_draw
	# Hold the trajectory steady for a direct camera and button comparison.
	# Display and camera interpolation continue using the video clock.
	if not await _show(18):
		return
	for cue in [["camera_cockpit", 17], ["tab1", 15], ["tab2", 15], ["tab3", 15],
			["tab0", 10], ["camera_exterior", 14], ["flight_menu", 21], ["flight_menu", 6]]:
		if not await _press(cue[0], cue[1]):
			return
	var station := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	if not pilot.select_target(station) or not await _show(16):
		return _abort("Selection failed")
	if not await _press("autopilot", 0) or not pilot.autopilot:
		return _abort("Approach was not engaged")
	var start := pilot.orbit_time
	for tick in 60 * 25:
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if (tick + 1) % (60 / FPS) == 0 and not await _show(1):
			return
		if not pilot.autopilot:
			break
	if not pilot.station_services_available() or pilot.docked != station or pilot.ship.hull != 100.0:
		return _abort("Ship did not dock intact")
	if not await _show(20):
		return
	print("Recorded ", frames, " frames at ", FPS, " fps. Docked in ", pilot.orbit_time - start,
		" s, hull ", pilot.ship.hull, " at ", pilot.target_name(station))
	game.queue_free()
	await process_frame
	quit(0)


func _press(action: String, wait: int) -> bool:
	var panel: Control = game._hud._console
	var cell: Rect2 = panel.key_rect(action)
	if not panel.visible or not cell.has_area() or panel.disabled(action):
		_abort("Missing action " + action)
		return false
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.position = cell.get_center()
		touch.pressed = down
		root.push_input(touch, true)
		if not await _show(3 if down else wait):
			return false
	return true


func _show(count: int) -> bool:
	for i in count:
		game._update_display(1.0 / FPS)
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame.save_png(out.path_join("%04d.png" % frames)) != OK:
			_abort("Frame write failed")
			return false
		frames += 1
		if frames % 50 == 0:
			print("Rendered ", frames)
	return true


func _abort(reason: String) -> void:
	printerr(reason)
	quit(1)

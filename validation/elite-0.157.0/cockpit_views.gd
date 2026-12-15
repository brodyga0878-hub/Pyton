extends SceneTree
## Supply an isolated XDG_DATA_HOME and a graphical display, then
## -- /output/dir /absolute/Elite-0.154.0-Thargoids.zip /absolute/Elite-0.156.0-Earth.zip
## The two published pilots are read-only inputs. Save and menu writes only
## occur inside the isolated user directory. All views use the game's camera.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const STEP := 1.0 / 60.0
const HIVE := Catalog.FIRST_THARGOID_SITE
const SOLAR_SHA := "5007391dc637db15cd36e1d61476507ba443e9e2b5e6f0786800bb8e907aa79d"
const HIVE_SHA := "2c3a7fd54c076e833383b21aa15755e5d2a632aa1f646714499fced4bde3e3bf"
const HD := 1
const CLASSIC := 3
const FINGER := 4

var game: Node
var console: Control
var prefix: String
var checks := 0
var panels := {}
var autopilot_keys := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 3 or DisplayServer.get_name() == "headless":
		printerr("Needs a display and -- /output/directory /path/Thargoids.zip /path/Earth.zip")
		quit(2)
		return
	if not _check(DirAccess.make_dir_recursive_absolute(args[0]) == OK and _originals(args),
			"Create output directory and verify both published flight archives"):
		return
	var release := "Elite-%s" % ProjectSettings.get_setting("application/config/version")
	prefix = args[0].path_join("%s-%d-" % [release, root.size.x])
	var station := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	var pilot := Flight.new()
	if not _check(Import.load_file(args[2], pilot.restore).error == OK and pilot.target == Catalog.SOLAR_EARTH
			and pilot.reference_site() == station and pilot.frame_status().relative_speed < 0.01
			and pilot.ship.hull == 100.0 and pilot.docked < 0 and not pilot.landed and not pilot.autopilot,
			"Restore the published solar flight at Abraham Lincoln"):
		return
	print("Pilot ", args[2].get_file(), " · SHA256 ", SOLAR_SHA, " · time ", pilot.orbit_time,
		" · fuel ", pilot.ship.fuel, " · station ", pilot.target_name(station), " · distance ",
		pilot.position.distance_to(pilot.target_position(station)), " · relative speed ", pilot.frame_status().relative_speed)

	# Recreate the saved slot value from the preceding Android version. The
	# production scene must read that slot at startup without a second change.
	var saved := Settings.new()
	if not _check(not FileAccess.file_exists(Settings.PATH) and saved.change("hud_mode", HD)
			and saved.change("quality", 2) and saved.save_preferences() == OK,
			"Use a fresh isolated settings directory with slot 1 and high detail"):
		return
	game = Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = pilot
	console = game._hud._console
	var before := _pilot_state(pilot)
	if not await _capture("earth", Camera.Mode.EXTERIOR) or not _mode(HD, 0):
		return
	if not await _helm() or not await _preferences():
		return
	if not _check(game.flight == pilot and _pilot_state(pilot) == before,
			"Camera, shortcuts and settings kept the same pilot and trajectory"):
		return
	print("Controls · all four banks, press, long touch, menu, settings and left-hand controls passed.")
	if not _check(pilot.select_target(station), "Select nearby orbital station"):
		return
	if not await _capture("clearance", Camera.Mode.EXTERIOR) or not await _autodock(pilot, station, "docking", 49.0):
		return
	var guest := Flight.new()
	if not _check(Import.load_file(args[1], guest.restore).error == OK and guest.target == HIVE and not guest.autopilot,
			"Continue the earlier approach to Miackce"):
		return
	print("Pilot ", args[1].get_file(), " · SHA256 ", HIVE_SHA, " · target ", guest.target_name(HIVE))
	game.flight = guest
	if not await _autodock(guest, HIVE, "hive", 38.0):
		return
	if not _check(_originals(args), "The two published archives remain byte-identical"):
		return
	print("Images · ", panels.size(), " complete frames · both input ZIPs unchanged.")
	print("Cockpit at ", root.size, " · ", checks, " checks, 0 failures.")
	game.queue_free()
	await process_frame
	quit(0)


func _originals(args: PackedStringArray) -> bool:
	return FileAccess.get_sha256(args[1]) == HIVE_SHA and FileAccess.get_sha256(args[2]) == SOLAR_SHA


func _pilot_state(pilot: Flight) -> Array:
	return [pilot.orbit_time, pilot.system_id, pilot.position, pilot.velocity, pilot.attitude(), pilot.throttle,
		pilot.reference_site(), pilot.target, pilot.docked, pilot.landed_site, pilot.ship.hull, pilot.ship.fuel,
		pilot.credits, pilot.autopilot]


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		printerr("Failed: ", label)
		quit(1)
	return condition


func _helm() -> bool:
	var area: Rect2 = console.key_rect("autopilot")
	if not _check(area.has_area() and not console.disabled("autopilot"), "Autopilot available"):
		return false
	_touch(area.get_center(), true)
	if not await _capture("press", Camera.Mode.EXTERIOR, 0.08):
		return false
	if not _check(console.pressed.get(FINGER) == "autopilot" and not console.describe(FINGER)
			and autopilot_keys.press != autopilot_keys.earth, "Short press lights the requested key"):
		return false
	if not await _capture("hold", Camera.Mode.EXTERIOR, 0.68):
		return false
	if not _check(console.describe(FINGER), "The held key shows help"):
		return false
	_touch(area.get_center(), false)
	if not _check(console.pressed.is_empty() and not game.flight.autopilot, "Long touch does not start the autopilot"):
		return false
	if not _tap("camera_cockpit") or not await _capture("cockpit", Camera.Mode.COCKPIT):
		return false
	var seen := {}
	for bank: int in 4:
		if not _tap("tab%d" % bank):
			return false
		var label := "f%d" % (bank + 1)
		if not await _capture(label, Camera.Mode.COCKPIT):
			return false
		if not _check(console.page == bank and not seen.has(panels[label]), "Different button row for " + label):
			return false
		seen[panels[label]] = true
	if not _tap("tab0") or not _tap("camera_exterior"):
		return false
	game._update_display(1.5)
	await process_frame
	if not _tap("flight_menu") or not await _capture("menu", Camera.Mode.EXTERIOR):
		return false
	return _check(game._hud._actions["report"].is_visible_in_tree(), "Report control accessible from menu")


func _preferences() -> bool:
	if not await _settings(2) or not await _capture("settings", Camera.Mode.EXTERIOR):
		return false
	if not _check(game._settings._choice_buttons.hud_mode.size() == 4
			and game._settings._choice_buttons.hud_mode[HD].button_pressed, "Slot 1 selected among four choices"):
		return false
	if not await _choose("hud_mode", CLASSIC) or not await _capture("dos", Camera.Mode.EXTERIOR):
		return false
	if not _mode(CLASSIC, 0) or not _check(panels.dos != panels.earth, "Classic and HD panels differ on screen"):
		return false
	if not await _settings(2) or not await _choose("hud_mode", HD) or not _mode(HD, 0):
		return false
	var right: Rect2 = console.key_rect("boost")
	if not await _settings(0) or not await _choose("layout", 1) or not _mode(HD, 1):
		return false
	if not await _capture("left", Camera.Mode.EXTERIOR):
		return false
	var left: Rect2 = console.key_rect("boost")
	var center: float = console.get_global_rect().get_center().x
	if not _check(right.get_center().x > center and left.get_center().x < center
			and game._hud._steer.get_global_rect().get_center().x > center and panels.left != panels.earth,
			"Helm and throttle move to opposite edges"):
		return false
	_touch(left.get_center(), true)
	if not _check(game._hud.boost_held(), "Boost responds on the left"):
		return false
	_touch(left.get_center(), false)
	if not _check(not game._hud.boost_held(), "Boost released without advancing the simulation"):
		return false
	return await _settings(0) and await _choose("layout", 0) and _mode(HD, 0)


func _mode(mode: int, layout: int) -> bool:
	var disk := Settings.new()
	if not _check(disk.load_preferences() and disk.hud_mode == mode and game.presentation.hud_mode == mode
			and disk.layout == layout and game.presentation.layout == layout
			and console.is_visible_in_tree() and console.hd == (mode == HD),
			"Persist and display slot %d, layout %d" % [mode, layout]):
		return false
	print("Mode ", mode, " · ", Settings.OPTIONS.hud_mode[mode], " · ", Settings.OPTIONS.layout[layout],
		" · HD ", console.hd, " · preference file verified.")
	return true


func _settings(tab: int) -> bool:
	if not game._hud._actions.settings.is_visible_in_tree():
		if not _tap("flight_menu"):
			return false
		await process_frame
	if not _button(game._hud._actions.settings):
		return false
	await process_frame
	if not _check(game._settings.is_open(), "Settings open") or not _button(game._settings._tabs[tab]):
		return false
	await process_frame
	return true


func _choose(field: String, value: int) -> bool:
	if not _button(game._settings._choice_buttons[field][value]) or not _button(game._settings._close_button):
		return false
	game._update_display(0.0)
	await process_frame
	return _check(not game._settings.is_open() and game._hud._input_enabled, "Resume flying after changing " + field)


func _button(button: Button) -> bool:
	if not _check(button.is_visible_in_tree() and not button.disabled
			and root.get_visible_rect().grow(0.5).encloses(button.get_global_rect()), "Visible button " + button.text):
		return false
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)
	return true


func _tap(action: String) -> bool:
	var area: Rect2 = console.key_rect(action)
	if not _check(console.is_visible_in_tree() and not console.disabled(action) and area.has_area()
			and console.key_at(area.get_center()) == action, "Console key " + action):
		return false
	_touch(area.get_center(), true)
	_touch(area.get_center(), false)
	return true


func _touch(point: Vector2, down: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = FINGER
	touch.pressed = down
	touch.position = point
	root.push_input(touch, true)


func _autodock(pilot: Flight, target: int, label: String, distance: float) -> bool:
	game._update_display(0.0)
	await process_frame
	if not _tap("autopilot") or not _check(pilot.autopilot, "Tap starts automatic approach to " + label):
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
		"Reach dock with intact ship and station services " + label)


func _capture(label: String, mode: int, duration := 0.5) -> bool:
	# Settle camera and layout without advancing the world clock.
	game._update_display(duration)
	await process_frame
	game._update_display(0.0)
	await RenderingServer.frame_post_draw
	if not _check(game._camera_mode == mode and game._hud._compact_flight, "HUD and camera " + label):
		return false
	var path := prefix + label + ".png"
	var frame := root.get_texture().get_image()
	if not _check(frame.get_size() == root.size and frame.save_png(path) == OK, "Write " + label):
		return false
	var height := floori(frame.get_height() * 0.18)
	panels[label] = _hash_region(frame, Rect2i(0, frame.get_height() - height, frame.get_width(), height))
	var scale := Vector2(frame.get_size()) / root.get_visible_rect().size
	if label in ["earth", "left", "cockpit"]:
		if not _inspect_hd(frame, label, scale):
			return false
	if label in ["earth", "press"]:
		var key: Rect2 = console.key_rect("autopilot")
		var area := Rect2i(Rect2(key.position * scale, key.size * scale))
		if not _check(area.has_area() and Rect2i(Vector2i.ZERO, frame.get_size()).encloses(area),
				"Autopilot key maps to captured pixels"):
			return false
		autopilot_keys[label] = _hash_region(frame, area)
	print("Capture ", path.get_file(), " · lower 18% SHA256 ", panels[label])
	return true


func _inspect_hd(frame: Image, label: String, scale: Vector2) -> bool:
	# The range marks and yellow contacts remain visible even if the mirrored
	# deck disappears. Require red glass on both sides of the bearing line.
	var key: Rect2 = console.key_rect("scope")
	var area := Rect2i(Rect2(key.position * scale, key.size * scale))
	if not _check(area.has_area() and Rect2i(Vector2i.ZERO, frame.get_size()).encloses(area),
			"Scanner is inside the captured frame " + label):
		return false
	var red := [0, 0]
	for x in range(area.position.x, area.end.x):
		var side := int(x >= area.get_center().x)
		for y in range(area.position.y, area.end.y):
			var c := frame.get_pixel(x, y)
			if c.a8 > 220 and c.r8 >= 40 and c.r8 > 2 * maxi(c.g8, c.b8):
				red[side] += 1
	print("Scanner ", label, " · red glass ", red, " pixels / ", area.get_area())
	if not _check(mini(red[0], red[1]) > area.get_area() * 0.075, "Red scanner plate " + label):
		return false
	var camera := "camera_cockpit" if label == "cockpit" else "camera_exterior"
	return _lamp(frame, scale, "tab0", true) and _lamp(frame, scale, camera, false)


func _lamp(frame: Image, scale: Vector2, action: String, amber: bool) -> bool:
	# The light guide is 62 reference units below the hit area's top.
	# Sample the centre strip below the pictogram, excluding the lit rim.
	var key: Rect2 = console.key_rect(action)
	var unit := console.size.y / 168.0
	var offset := Vector2(key.size.x * 0.34, 59 * unit)
	var extent := Vector2(key.size.x * 0.32, 5 * unit)
	var area := Rect2i(Rect2((key.position + offset) * scale, extent * scale))
	if not _check(area.has_area() and Rect2i(Vector2i.ZERO, frame.get_size()).encloses(area),
			"Light guide is visible " + action):
		return false
	var lit := 0
	for x in range(area.position.x, area.end.x):
		for y in range(area.position.y, area.end.y):
			var c := frame.get_pixel(x, y)
			var warm := c.r8 > 135 and c.r8 > c.g8 + 22 and c.g8 > c.b8 + 35
			var cool := c.b8 > 145 and c.g8 > c.r8 + 55 and c.b8 >= c.g8
			if c.a8 > 220 and (warm if amber else cool):
				lit += 1
	var tint := "amber" if amber else "cyan"
	print("Lamp ", action, " · ", tint, " pixels ", lit, " / ", area.get_area())
	return _check(lit > area.get_area() * 0.15, "Lit " + tint + " indicator " + action)


func _hash_region(frame: Image, area: Rect2i) -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(frame.get_region(area).get_data())
	return digest.finish().hex_encode()

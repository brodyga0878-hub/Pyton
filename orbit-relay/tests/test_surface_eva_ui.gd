extends SceneTree

const Game := preload("res://scripts/main.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const FlightView := preload("res://scripts/flight_view.gd")
const Outpost := preload("res://scripts/surface_outpost.gd")
const STEP := 1.0 / 60.0
const EPOCH := 135.0
const ASTEROID := 2
const PLANET := 15

var _viewport: SubViewport
var _checks := 0
var _failures: Array[String] = []
var _case := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _play_surface(Vector2i(854, 480), false, ASTEROID)
	await _play_surface(Vector2i(1280, 720), true, PLANET)
	if _checks < 45:
		_failures.append("Both landing, walking and takeoff scenarios must run to completion")
	for failure: String in _failures:
		printerr(failure)
	print("Surface walk touch and camera: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _play_surface(dimensions: Vector2i, mirrored: bool, site: int) -> void:
	_case = "%s / %s" % [dimensions, Catalog.site(site).name]
	_viewport = SubViewport.new()
	_viewport.size = dimensions
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	var game := Game.new()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._hud.set_touch_preferences(1, mirrored)
	game._view.select_camera_mode(Camera.Mode.COCKPIT)
	game._regular_camera_mode = Camera.Mode.COCKPIT
	await _test_walk(game, site, mirrored)
	game._audio.set_level(0)
	game._audio.set_effect_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	_viewport.queue_free()
	await process_frame


func _test_walk(game: Game, site: int, mirrored: bool) -> void:
	var flight := _surface_approach(site)
	game.flight = flight
	game._update_display(0.0)
	await process_frame
	var exit: Button = game._hud._actions["eva_exit"]
	_expect(not exit.is_visible_in_tree(), "The EVA shortcut is absent while airborne")
	if not _expect(flight.dock_action() and flight.landed_offpad(), "Land on actual solid terrain outside the pad"):
		return
	game._update_display(0.0)
	await process_frame
	if not _expect(exit.is_visible_in_tree() and not exit.disabled and _in_view(exit),
		"A normal surfaced ship offers a reachable airlock action"):
		return
	_tap(exit)
	await process_frame
	var outside := flight.eva_status()
	var board: Button = game._hud._actions["eva_board"]
	var outpost: Button = game._hud._actions["eva_outpost"]
	var camera: Camera3D = game._view.camera
	var basis: Basis = outside.basis
	if not _expect(outside.active and board.is_visible_in_tree() and not board.disabled and _in_view(board)
		and not game._hud._actions["dock"].is_visible_in_tree() and not game._hud._actions["fire"].is_visible_in_tree(),
		"Exit displays walking and boarding while hiding flight actions"):
		return
	_expect(game._view._ship.visible and camera.global_position.is_equal_approx(
		Vector3(outside.position) + basis.y * FlightView.EVA_EYE_HEIGHT)
		and (-camera.basis.z).dot(Vector3(outside.forward)) > 0.99
		and game._view.preferred_camera_mode() == Camera.Mode.COCKPIT,
		"The ground camera looks outward from eye height and preserves the preferred flight camera")
	_expect(game._hud._eva_site.text == flight.target_name(site) and game._hud._eva_direction.text.contains("Корабль"),
		"The compass shows the actual body and the current distance to the ship")
	var walk: Control = game._hud._steer
	var look: Control = game._hud._bank
	var center := _viewport.get_visible_rect().get_center().x
	_expect(_in_view(walk) and _in_view(look)
		and (walk.get_global_rect().get_center().x > center) == mirrored
		and (look.get_global_rect().get_center().x < center) == mirrored
		and not board.get_global_rect().intersects(walk.get_global_rect())
		and not board.get_global_rect().intersects(look.get_global_rect()),
		"The walking pads are separate from boarding and respect handedness")
	_key(KEY_F9)
	await process_frame
	var resume: Button = game._hud._actions["eva_resume"]
	_expect(flight.time_paused and resume.is_visible_in_tree() and _in_view(resume), "A paused walk visibly offers resuming")
	_tap(resume)
	_expect(not flight.time_paused and not resume.is_visible_in_tree(), "Touch resumes a paused walk")

	var walk_back := _pad_point(walk, Vector2.DOWN)
	_touch(walk_back, true, 6)
	for _frame in range(135):
		game._physics_process(STEP)
	var walk_input: Vector2 = game._hud.eva_walk_input()
	_touch(walk_back, false, 6)
	game._update_display(0.0)
	await process_frame
	outside = flight.eva_status()
	_expect(walk_input.y < -0.75 and outside.distance > 10.0 and not outside.can_board and board.disabled
		and game._hud.eva_walk_input() == Vector2.ZERO, "Physical walking increases ship distance and disables distant boarding")
	_key(KEY_ENTER)
	_key(KEY_ESCAPE)
	_expect(flight.eva_status().active and flight.landed_site == site, "Flight takeoff and distant boarding shortcuts cannot abandon the walk")

	_expect(outpost.is_visible_in_tree() and _in_view(outpost), "The ground HUD offers the site building panel")
	_tap(outpost)
	_expect(game._surface_outpost.is_open() and game._hud.eva_walk_input() == Vector2.ZERO,
		"Touch opens the surface panel and freezes walking")
	game._close_surface_outpost()

	var facing_before: Vector3 = outside.forward
	var distance_before := float(outside.distance)
	var look_right := _pad_point(look, Vector2.RIGHT)
	_touch(look_right, true, 7)
	for _frame in range(26):
		game._physics_process(STEP)
	_touch(look_right, false, 7)
	game._update_display(0.0)
	outside = flight.eva_status()
	_expect(Vector3(outside.forward).dot(facing_before) < 0.85 and game._hud.eva_look_input() == 0.0,
		"Touch turns the pilot and releases the look direction")
	_expect(is_equal_approx(outside.distance, distance_before), "Turning in place keeps the same footing")

	var report: Button = game._hud._actions["eva_report"]
	_touch(_pad_point(walk, Vector2.UP), true, 6)
	_tap(report)
	_expect(game._report.visible and game._hud.eva_walk_input() == Vector2.ZERO and flight.eva_status().active,
		"The report opens from the surface and cancels held movement")
	game._close_report()
	var restored := Flight.new()
	if not _expect(restored.restore(flight.snapshot()) and restored.eva_status().active
		and not restored.eva_status().can_board, "A fresh simulation restores the walk and the distant airlock"):
		return
	game.flight = restored
	flight = restored
	game._update_display(0.0)
	await process_frame
	outside = flight.eva_status()
	var toward_ship: Vector3 = Basis(outside.basis).transposed() * (flight.position - Vector3(outside.position))
	var return_dir := Vector2(toward_ship.x, -toward_ship.z).normalized()
	var return_touch := _pad_point(walk, Vector2(return_dir.x, -return_dir.y))
	_touch(return_touch, true, 6)
	for _frame in range(155):
		game._physics_process(STEP)
		if flight.eva_status().can_board:
			break
	_touch(return_touch, false, 6)
	game._update_display(0.0)
	await process_frame
	if not _expect(flight.eva_status().can_board and not board.disabled, "Walking back into range enables the airlock"):
		return
	_tap(board)
	await process_frame
	var launch: Button = game._hud._actions["dock"]
	_expect(not flight.eva_status().active and launch.is_visible_in_tree()
		and not game._hud._eva_screen.visible and game._view.preferred_camera_mode() == Camera.Mode.COCKPIT,
		"Boarding restores the landed controls and leaves the camera preference intact")
	_tap(launch)
	_expect(not flight.landed and game._view.preferred_camera_mode() == Camera.Mode.COCKPIT,
		"The ship takes off normally after boarding")
	if not mirrored and not flight.landed:
		await _test_base_route(game, site)


func _test_base_route(game: Game, site: int) -> void:
	var flight := game.flight
	_key(KEY_F3)
	await process_frame
	var base: Button = game._journal._outpost_button
	_expect(game._journal.is_open() and not base.is_visible_in_tree(), "The journal hides the shortcut before an owned base exists")
	var patch := Vector3.ZERO
	for candidate: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN]:
		if Outpost.placement_status(site, candidate).allowed:
			patch = candidate
			break
	if not _expect(patch != Vector3.ZERO and flight.mining.insert_cargo("ore", 4)
		and flight.mining.insert_cargo("circuits", 2) and flight._outpost.build_beacon(flight.mining, site, patch),
		"The route fixture has an actual constructed beacon on valid ground"):
		return
	flight.select_target(Catalog.STAR_ID)
	game._journal.refresh()
	await process_frame
	_expect(base.is_visible_in_tree() and _in_view(base), "The narrow journal fits the owned base shortcut")
	_tap(base)
	await process_frame
	var route: Button = game._surface_outpost._route_button
	if not _expect(not game._journal.is_open() and game._surface_outpost.is_open() and route.is_visible_in_tree() and _in_view(route),
		"Tapping the journal shortcut opens the existing panel with the route action"):
		return
	_tap(route)
	_expect(flight.target == site and flight.autopilot and not game._surface_outpost.is_open(),
		"Selecting the route targets the base and returns to flight")


func _surface_approach(site: int) -> Flight:
	var flight := Flight.new()
	flight.system_id = Catalog.system_of_site(site)
	flight.elapsed = EPOCH
	flight.orbit_time = EPOCH
	flight.freight.reset(EPOCH)
	flight.docked = -1
	flight.target = site
	var direction := Vector3.RIGHT if Terrain.landable(site, Vector3.RIGHT) else Vector3.LEFT
	var spin := Terrain.spin_basis(site, EPOCH)
	var center := flight.target_position(site)
	flight.position = center + spin * (Terrain.contact(site, direction) + direction * 3.0)
	flight.velocity = flight.surface_velocity(site, center + spin * Terrain.point(site, direction))
	var aim := -(spin * Terrain.normal(site, direction))
	flight.yaw = atan2(-aim.x, -aim.z)
	flight.pitch = asin(clampf(aim.y, -1.0, 1.0))
	flight.gear_extension = 1.0
	flight.gear_deployed = true
	return flight


func _in_view(control: Control) -> bool:
	return _viewport.get_visible_rect().encloses(control.get_global_rect())


func _pad_point(pad: Control, direction: Vector2) -> Vector2:
	var rect := pad.get_global_rect()
	return rect.get_center() - Vector2(0, 9) + direction * Vector2(rect.size.x * 0.32, rect.size.y * 0.34)


func _tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(point, true, 9)
	_touch(point, false, 9)


func _touch(point: Vector2, pressed: bool, finger: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = pressed
	_viewport.push_input(event, true)


func _key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	_viewport.push_input(event)
	event.pressed = false
	_viewport.push_input(event)


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append("%s — %s" % [_case, label])
	return condition

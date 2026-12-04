extends SceneTree

const Camera := preload("res://scripts/flight_camera.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const Game := preload("res://scripts/main.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const TRANSITION := Camera.TRANSITION_SECONDS

var _viewport: SubViewport
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_expect(Ships.turret_mounts_for("outline") == 0 and Ships.turret_mounts_for("chisel") == 1
		and Ships.turret_mounts_for("reverse") == 2 and Ships.turret_mounts_for("whale") == 3,
		"The catalogue supplies each of the four possible hardpoint arrangements")
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(1100, 620)
	root.add_child(_viewport)
	var game := Game.new()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = Flight.new()
	game.flight.credits = 12000
	var crew_id := int(game.flight.crew_candidates()[0].id)
	if _expect(game.flight._activate_yard_hull("reverse") and game.flight.crew_hire(crew_id)
		and Fixture.depart(game.flight), "A hull with a lower mount and its required crew launches normally"):
		await _test_single_lower_mount(game)
		await _test_remaining_hulls(game)
	game._audio.set_level(0)
	game._audio.set_effect_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	_viewport.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Hull turret hardpoints: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_single_lower_mount(game: Game) -> void:
	var flight := game.flight
	var phase := fposmod(flight.orbit_time, Traffic.PERIOD)
	flight._advance_background_clock(fposmod(Traffic.RAID + 0.5 - phase, Traffic.PERIOD))
	var raid := flight.ambient_status()
	if not _expect(raid.hostile, "A scheduled raider is a live target"):
		return
	flight.position = Vector3(raid.position) + Vector3.FORWARD * 108.0
	flight.velocity = Vector3.ZERO
	flight.yaw = 0.0
	flight.pitch = 0.0
	flight.roll = 0.28
	game._update_display(TRANSITION)
	_press_key(KEY_F1)
	game._update_display(TRANSITION)
	game._hud.toggle_navigation()
	await process_frame

	var upper: Button = game._hud._actions["camera_turret_top"]
	var lower: Button = game._hud._actions["camera_turret_bottom"]
	_expect(not upper.is_visible_in_tree() and upper.disabled and lower.is_visible_in_tree() and not lower.disabled,
		"The narrow flight drawer exposes only the installed lower mount")
	_press_key(KEY_1)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and game._hud._notice.text == FlightText.text("CAMERA_TURRET_UNAVAILABLE")
		and not game._view.select_camera_mode(Camera.Mode.TURRET_TOP),
		"The physical upper turret key and camera selector cannot access an absent mount")
	_tap(lower)
	_expect(game._camera_mode == Camera.Mode.TURRET_BOTTOM and game._turret_weapon_pose() == null,
		"The HUD lower button selects its camera and waits for the transition before firing")
	game._update_display(TRANSITION)
	await process_frame
	var attitude := flight.attitude()
	var muzzle: Variant = game._turret_weapon_pose()
	_expect(muzzle is Transform3D and _has_fitting(game, "Ventral") and not _has_fitting(game, "Dorsal")
		and game._view.camera.transform.is_equal_approx(muzzle)
		and attitude.y.dot(muzzle.origin - flight.position) < -float(Ships.profile("reverse").body.y),
		"The lower camera and muzzle share a hull-specific mount in the ship's rolled frame")

	var absent_origin := flight.position + attitude.y * 1.5
	var absent_pose := Transform3D(Basis.looking_at(absent_origin.direction_to(raid.position)), absent_origin)
	var before := flight.combat.snapshot()
	var health: float = raid.hull
	_expect(flight.fire_status(absent_pose).reason == FlightText.text("CAMERA_TURRET_UNAVAILABLE")
		and not flight.fire_action(absent_pose) and flight.combat.snapshot() == before and flight.ambient_status().hull == health,
		"The simulation rejects an absent upper muzzle without consuming heat or damaging a contact")
	_tap(game._hud._actions["aim_lock"])
	var fire: Button = game._hud._actions["fire"]
	var fire_point := fire.get_global_rect().get_center()
	_touch(fire_point, true)
	_expect(game._hud.fire_held() and flight.combat_lock_id() == raid.id and flight.ambient_status().hull < health
		and flight.attitude().is_equal_approx(attitude),
		"Touch locks and fires the installed lower turret without steering the ship")

	# Force a hull replacement between physics and display to exercise an already-held trigger and a stale pose.
	health = flight.ambient_status().hull
	before = flight.combat.snapshot()
	_expect(flight._activate_yard_hull("outline") and game._turret_weapon_pose() == null
		and not flight.fire_action(muzzle) and flight.combat.snapshot() == before and flight.ambient_status().hull == health,
		"Replacing the hull immediately invalidates a previous turret pose before the next render")
	game._physics_process(Fixture.STEP)
	_expect(not game._hud.fire_held() and flight.ambient_status().hull == health,
		"Physics releases stale held fire without emitting a shot from another weapon")
	game._update_display(TRANSITION)
	_touch(fire_point, false)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and not _has_fitting(game, "Dorsal") and not _has_fitting(game, "Ventral")
		and upper.disabled and lower.disabled and not upper.visible and not lower.visible and game._held_fire_lock.is_empty(),
		"A turretless hull restores the previous pilot camera, cancels the fire lock and hides both controls")


func _test_remaining_hulls(game: Game) -> void:
	_viewport.size = Vector2i(1544, 720)
	await process_frame
	_expect(game.flight._activate_yard_hull("chisel"), "Fit a hull with an upper mount")
	game._update_display(TRANSITION)
	await process_frame
	var upper: Button = game._hud._actions["camera_turret_top"]
	var lower: Button = game._hud._actions["camera_turret_bottom"]
	_expect(game._hud._bottom_controls.is_visible_in_tree() and upper.get_parent() == game._hud._bottom_controls
		and upper.is_visible_in_tree() and not upper.disabled and lower.disabled and not lower.visible,
		"The wide bottom cockpit bar exposes the installed upper station only")
	_press_key(KEY_5)
	_expect(not Camera.is_turret(game._camera_mode), "The physical lower turret key cannot bypass an upper-only hull")
	_press_key(KEY_1)
	game._update_display(TRANSITION)
	var upper_muzzle: Variant = game._turret_weapon_pose()
	var height := float(Ships.profile("chisel").body.y)
	_expect(upper_muzzle is Transform3D and _has_fitting(game, "Dorsal") and not _has_fitting(game, "Ventral")
		and game._view.camera.transform.is_equal_approx(upper_muzzle)
		and game.flight.attitude().y.dot(upper_muzzle.origin - game.flight.position) > height,
		"The keyboard opens the fitted upper station with the muzzle outside its hull")
	_expect(game.flight._activate_yard_hull("whale") and game._turret_weapon_pose() == null,
		"A two-mount hull also invalidates the previous hull's rendered gun while switching")
	game._update_display(TRANSITION)
	_expect(not upper.disabled and not lower.disabled and upper.visible and lower.visible
		and _has_fitting(game, "Dorsal") and _has_fitting(game, "Ventral") and game._turret_weapon_pose() != null,
		"The two-mount hull renders both mounts and restores access after updating the pose")
	_press_key(KEY_5)
	game._update_display(TRANSITION)
	var lower_muzzle: Variant = game._turret_weapon_pose()
	_expect(game._camera_mode == Camera.Mode.TURRET_BOTTOM and lower_muzzle is Transform3D
		and game._view.camera.transform.is_equal_approx(lower_muzzle),
		"The second mount on a two-mount hull is independently selectable")


func _has_fitting(game: Game, name: String) -> bool:
	return game._view._ship.has_node("TurretHardpoints/" + name)


func _press_key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


func _tap(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = pressed
	_viewport.push_input(event, true)


func _expect(value: bool, message: String) -> bool:
	_checks += 1
	if not value:
		_failures.append(message)
	return value

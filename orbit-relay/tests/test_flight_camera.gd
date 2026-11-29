extends SceneTree

const Camera := preload("res://scripts/flight_camera.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const OrbitRelay := preload("res://main.tscn")
const Session := preload("res://scripts/session_io.gd")

const TEST_SIZE := Vector2i(1280, 720)
const TRANSITION := Camera.TRANSITION_SECONDS
const POSITION_PRECISION := 0.001
const MANUAL_SAVE := "user://view-without-computer.json"

var _viewport: SubViewport
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_camera_geometry()
	_test_telemetry_equipment()
	_viewport = SubViewport.new()
	_viewport.size = TEST_SIZE
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	await _test_real_views()
	print("Flight camera integration: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	# Let the mixer retire stopped playback before the SceneTree shuts down.
	await create_timer(0.15).timeout
	quit(0 if _failures.is_empty() else 1)


func _test_camera_geometry() -> void:
	var camera := Camera.new()
	var ship := Transform3D(Basis.from_euler(Vector3(0.18, 0.27, -0.48)), Vector3(660.0, -20.0, 410.0))
	var exterior := ship * Transform3D(Basis.IDENTITY, Vector3(0.4, 4.0, 21.0))
	_expect(camera.sample(ship, exterior, 0.0).is_equal_approx(exterior) and camera.shows_hull()
		and camera.shows_forward_aim() and camera.cockpit_mix == 0.0 and camera.field_of_view == 67.0,
		"Existing outside framing remains the default camera")
	_expect(not camera.select(-1) and not camera.select(Camera.MODE_KEYS.size()) and not camera.select(Camera.Mode.EXTERIOR),
		"An invalid or already selected camera leaves the current mode untouched")
	if not _expect(camera.select(Camera.Mode.COCKPIT) and camera.transitioning()
		and camera.sample(ship, exterior, 0.0).is_equal_approx(exterior),
		"Selecting the cockpit begins at the current rendered shot without a position jump"):
		return
	var transition := camera.sample(ship, exterior, TRANSITION * 0.5)
	_expect(not transition.is_equal_approx(exterior) and is_equal_approx(camera.cockpit_mix, 0.5)
		and camera.field_of_view > 67.0 and camera.field_of_view < 73.0,
		"Mid-transition eases the actual viewpoint, view angle and canopy alpha")
	if not _expect(camera.select(Camera.Mode.REAR) and camera.sample(ship, exterior, 0.0).is_equal_approx(transition),
		"A rapid change rebases from the current interpolated pose"):
		return
	var turned := camera.sample(ship, exterior, TRANSITION)
	var local := ship.affine_inverse() * turned
	_expect(not camera.transitioning() and local.origin.distance_to(Camera.STARTER_SEAT) < POSITION_PRECISION
		and local.basis.z.dot(Vector3.FORWARD) > 0.9999 and not camera.shows_forward_aim()
		and not camera.shows_hull() and camera.cockpit_mix == 0.0 and camera.field_of_view == 69.0,
		"The rear camera sits in the cabin, looks aft and hides the forward aiming cue")
	camera.select(Camera.Mode.COCKPIT)
	var moved := Transform3D(Basis.from_euler(Vector3(-0.15, 2.87, 0.72)), Vector3(687.0, 32.0, 407.0))
	var cockpit := camera.sample(moved, exterior, TRANSITION, true)
	local = moved.affine_inverse() * cockpit
	_expect(local.origin.distance_to(Camera.FREIGHTER_SEAT) < POSITION_PRECISION and local.basis.is_equal_approx(Basis.IDENTITY)
		and camera.shows_forward_aim() and not camera.shows_hull() and camera.cockpit_mix == 1.0
		and camera.field_of_view == 73.0, "The freighter cockpit follows all ship axes from its own seat")
	camera.cycle()
	_expect(camera.mode == Camera.Mode.EXTERIOR and camera.sample(moved, exterior, 0.0, true, true).is_equal_approx(exterior)
		and camera.shows_hull() and not camera.transitioning(), "A safe release or return snap uses the original exterior instead of a stale cabin pose")
	var initial := camera.orbit_offset(11.0)
	camera.drag_orbit(Vector2(TAU / Camera.ORBIT_RADIANS_PER_PIXEL, 0))
	_expect(camera.orbit_offset(11.0).is_equal_approx(initial), "Horizontal drag can complete a full turn at constant distance")
	camera.drag_orbit(Vector2(0.0, 2000.0))
	var upper := camera.orbit_offset(11.0)
	camera.drag_orbit(Vector2(0.0, 2000.0))
	_expect(camera.orbit_offset(11.0).is_equal_approx(upper) and upper.y < 11.0,
		"Looking down from above keeps the camera away from the vertical pole")
	camera.drag_orbit(Vector2(0.0, -4000.0))
	_expect(is_equal_approx(camera.orbit_offset(11.0).y, -upper.y), "The orbit also reaches a clamped underside view")


func _test_real_views() -> void:
	var game := OrbitRelay.instantiate()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = Flight.new()
	var flight: Flight = game.flight
	if not _expect(flight.select_target(1) and Fixture.depart(flight), "Physically undock through the default game's flight model"):
		game.queue_free()
		return
	_aim(flight, flight.target_gate(1))
	game._update_display(TRANSITION)
	await process_frame
	var before := flight.snapshot()
	var camera_button: Button = game._hud._actions.get("camera")
	var fitted: Button = game._hud._actions.get("autopilot")
	if not _expect(is_instance_valid(camera_button) and camera_button.is_visible_in_tree() and not camera_button.disabled
		and game._view._camera_director.mode == Camera.Mode.EXTERIOR and game._view._ship.visible
		and is_instance_valid(fitted) and not fitted.disabled, "The real airborne HUD exposes camera and fitted navigation controls"):
		game.queue_free()
		return
	var camera_controls: Control = game._hud._camera_controls
	var normal_center := camera_controls.get_global_rect().get_center()
	_tap(camera_button)
	game._update_display(TRANSITION)
	await process_frame
	var cockpit := _relative_camera(game)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and cockpit.origin.distance_to(Camera.STARTER_SEAT) < POSITION_PRECISION
		and game._view._cockpit_canopy.is_visible_in_tree() and not game._view._ship.visible
		and game._view.shows_forward_aim() and game._hud._marks.target_visible
		and game._hud._camera_instrument.is_visible_in_tree() and game._hud._camera_instrument.text.begins_with("Пеленг")
		and not fitted.disabled and flight.snapshot() == before, "Touch opens the live forward cockpit, retains instruments, and changes no flight state")
	_press_camera_shortcut()
	game._update_display(TRANSITION)
	await process_frame
	_expect(game._camera_mode == Camera.Mode.EXTERIOR and game._view._ship.visible and flight.snapshot() == before,
		"F1 switches from cockpit straight to the normal view behind the ship")
	game._hud.toggle_navigation()
	await process_frame
	_tap(game._hud._actions["camera_rear"])
	game._update_display(TRANSITION)
	await process_frame
	var rear := _relative_camera(game)
	_expect(game._camera_mode == Camera.Mode.REAR and rear.origin.distance_to(Camera.STARTER_SEAT) < POSITION_PRECISION
		and rear.basis.z.dot(Vector3.FORWARD) > 0.9999 and not game._view.shows_forward_aim()
		and not game._view._cockpit_canopy.is_visible_in_tree() and not game._hud._marks.target_visible
		and not game._hud._marks.forward_aim and not game._hud._camera_instrument.is_visible_in_tree()
		and flight.snapshot() == before, "Navigation opens the optional aft cabin view and excludes the front target without steering")
	var marker := flight.target_gate(1)
	_aim(flight, flight.position - flight.position.direction_to(marker))
	game._update_display(0.0)
	_expect(game._hud._marks.target_visible and not game._view.shows_forward_aim(),
		"A contact actually behind the hull is shown by the rear camera without enabling the forward sight")
	game.presentation.change("layout", 1)
	game._apply_presentation()
	await process_frame
	var mirrored := camera_controls.get_global_rect().get_center()
	_expect(absf(mirrored.x + normal_center.x - float(TEST_SIZE.x)) < 3.0 and absf(mirrored.y - normal_center.y) < 5.0
		and not camera_button.disabled, "Camera touch control mirrors with the rest of the flight instruments")
	_tap(camera_button)
	game._update_display(TRANSITION)
	await process_frame
	_expect(game._camera_mode == Camera.Mode.EXTERIOR and game._view._ship.visible and game._view.shows_forward_aim(),
		"The mirrored touch command wraps from rear back to the native exterior view")
	_tap(game._hud._actions["navigation_toggle"])
	await process_frame
	_expect(game._hud._actions["camera_missile"].disabled, "The missile picture requires a live projectile")
	_tap(game._hud._actions["camera_observer"])
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.OBSERVER and game._view._ship.visible
		and _relative_camera(game).origin.x < -10.0 and not game._view.shows_forward_aim(),
		"The actual touch camera option opens a distinct side-observer shot")
	_press_camera_shortcut()
	game._update_display(TRANSITION)
	await _test_live_orbit(game, flight)
	_test_unfitted_camera(game)
	await _test_telemetry_camera(game)
	game._audio.set_level(0)
	game._audio.set_effect_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	game.queue_free()
	await process_frame


func _test_live_orbit(game: Node, flight: Flight) -> void:
	var hud: CanvasLayer = game._hud
	var orbit: Button = hud._actions.get("camera_orbit")
	if not _expect(is_instance_valid(orbit) and orbit.is_visible_in_tree() and not orbit.disabled,
		"Orbit has a distinct visible touch button"):
		return
	_tap(hud._actions["camera"])
	game._update_display(TRANSITION)
	await process_frame
	var before := flight.snapshot()
	var pad: Rect2 = hud._steer.get_global_rect()
	var steering_point := pad.get_center() + Vector2(pad.size.x * 0.25, 0.0)
	_touch(24, steering_point, true)
	_expect(hud.move_input().length_squared() > 0.1, "The cockpit keeps normal touch steering")
	_tap(orbit)
	game._update_display(TRANSITION)
	await process_frame
	var initial := _relative_camera(game)
	_expect(game._camera_mode == Camera.Mode.ORBIT and hud.move_input().is_zero_approx() and not hud._steer.visible
		and not hud._bank.visible and game._view._ship.visible and not game._view.shows_forward_aim()
		and initial.origin.z > 0.0, "Orbit releases held steering, hides steering pads and starts behind the ship")
	var center := Vector2(TEST_SIZE) * 0.5
	_drag(24, steering_point, Vector2(96.0, 42.0))
	_touch(24, steering_point, false)
	_touch(25, center, true)
	_touch(27, center + Vector2(25.0, 0.0), true)
	_drag(27, center + Vector2(65.0, 0.0), Vector2(40.0, 0.0))
	_touch(27, center, false)
	game._update_display(0.0)
	_expect(_relative_camera(game).is_equal_approx(initial), "A second finger cannot compete with the captured orbit gesture")
	var crossing := orbit.get_global_rect().get_center()
	_drag(25, crossing, Vector2(PI / Camera.ORBIT_RADIANS_PER_PIXEL, 0.0))
	game._update_display(0.0)
	var front := _relative_camera(game)
	_expect(front.origin.z < 0.0 and front.basis.z.dot(front.origin.normalized()) > 0.9999
		and is_equal_approx(front.origin.length(), initial.origin.length()) and flight.snapshot() == before
		and hud.move_input().is_zero_approx(), "Dragging across the HUD orbits from the rear to the nose without steering or activating controls")
	_touch(25, crossing, false, true)
	_drag(25, center, Vector2(120.0, 0.0))
	game._update_display(0.0)
	_expect(_relative_camera(game).is_equal_approx(front), "A cancelled touch cannot continue to rotate the camera")
	_mouse_press(center, true)
	_mouse_drag(center + Vector2(60.0, 30.0), Vector2(60.0, 30.0))
	_mouse_press(center + Vector2(60.0, 30.0), false)
	game._update_display(0.0)
	_expect(not _relative_camera(game).is_equal_approx(front) and flight.snapshot() == before,
		"Desktop mouse dragging rotates the same camera without changing the voyage")
	_touch(26, center, true)
	game._handle_action("map")
	game._close_map()
	game._update_display(0.0)
	var restored := _relative_camera(game)
	_drag(26, center + Vector2(90.0, 0.0), Vector2(90.0, 0.0))
	game._update_display(0.0)
	_expect(_relative_camera(game).is_equal_approx(restored), "Opening an overlay cancels a held orbit pointer")
	_tap(orbit)
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and hud._steer.visible and not game._view._ship.visible,
		"Orbit Exit restores the previous cockpit and its manual controls")
	_tap(orbit)
	game.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and not hud._orbit_control,
		"Android Back exits orbit into the same previous view")
	_press_camera_shortcut()
	game._update_display(TRANSITION)


func _test_unfitted_camera(game: Node) -> void:
	var old := Flight.new()
	if not _expect(old.service_action("navigation_computer") and not old.navigation_computer_fitted and old.ship.autopilot_fitted
		and old.autopilot_equipment_action() and not old.ship.autopilot_fitted
		and Session.save_state(old.snapshot(), MANUAL_SAVE) == OK, "Save a pilot with the navigation computer removed at its actual port"):
		return
	var pilot := Flight.new()
	if not _expect(pilot.restore(Session.load_state(MANUAL_SAVE)) and not pilot.navigation_computer_fitted
		and not pilot.ship.autopilot_fitted and Fixture.depart(pilot),
		"An unfitted cold ship still releases normally into manual flight"):
		return
	game.flight = pilot
	game._update_display(TRANSITION)
	var baseline := pilot.snapshot()
	_tap(game._hud._actions["camera"])
	game._update_display(TRANSITION)
	var navigation: Button = game._hud._actions["autopilot"]
	var velocity_hold: Button = game._hud._actions["speed_hold"]
	_expect(game._camera_mode == Camera.Mode.COCKPIT and game._view._cockpit_canopy.is_visible_in_tree()
		and not game._hud._camera_instrument.is_visible_in_tree() and game._hud._camera_instrument.text.is_empty()
		and navigation.disabled and not velocity_hold.disabled and pilot.snapshot() == baseline,
		"The same real cockpit works with manual speed instrumentation while the missing course computer stays disabled")
	game._hud.toggle_navigation()
	var before_target: int = pilot.target
	game._select_cockpit_target(2, false)
	_expect(not game._hud._navigation_list.visible and game._hud._navigation_hint.visible
		and pilot.target == before_target, "The onboard list is gated at the interface and command handler")
	game._hud.close_navigation()


func _test_telemetry_equipment() -> void:
	var pilot := Flight.new()
	var credits := pilot.credits
	var initial := pilot.service_offer("missile_telemetry")
	_expect(initial.allowed and initial.installed and initial.cost == 0 and pilot.missile_telemetry_fitted,
		"A new pilot can stow the fitted telemetry module without a payment")
	_expect(pilot.service_action("missile_telemetry") and not pilot.missile_telemetry_fitted
		and pilot.navigation_computer_fitted and pilot.credits == credits,
		"Removing telemetry leaves navigation and the account intact")
	_expect(pilot.service_action("navigation_computer") and pilot.service_action("missile_telemetry")
		and pilot.missile_telemetry_fitted and not pilot.navigation_computer_fitted and pilot.credits == credits,
		"The two modules can also be configured as active telemetry and stowed navigation")
	var baseline := pilot.snapshot()
	var restored := Flight.new()
	_expect(restored.restore(baseline) and restored.missile_telemetry_fitted and not restored.navigation_computer_fitted,
		"A new simulator restores the independent equipment settings")
	var stable := restored.snapshot()
	var invalid := baseline.duplicate(true)
	invalid.missile_telemetry = 1
	_expect(not restored.restore(invalid) and restored.snapshot() == stable,
		"The current save schema rejects a non-boolean telemetry flag without changing the flight")
	invalid.erase("missile_telemetry")
	_expect(not restored.restore(invalid) and restored.snapshot() == stable,
		"The current save schema requires a telemetry flag")
	for legacy_schema: int in [51, 52]:
		var legacy := baseline.duplicate(true)
		legacy.schema = legacy_schema
		legacy.erase("missile_telemetry")
		if legacy_schema == 51:
			legacy.erase("ship_hangar")
		for installed: bool in [false, true]:
			legacy.navigation_computer = installed
			_expect(restored.restore(legacy) and restored.missile_telemetry_fitted == installed
				and restored.navigation_computer_fitted == installed,
				"Schema %d migrates telemetry from the previous camera gate (%s)" % [legacy_schema, str(installed)])


func _test_telemetry_camera(game: Node) -> void:
	var enabled := Flight.new()
	if not _expect(enabled.service_action("navigation_computer") and _launch_test_missile(enabled),
		"Undock and launch a live projectile with telemetry fitted and navigation stowed"):
		return
	_expect(not enabled.service_offer("missile_telemetry").allowed and not enabled.service_action("missile_telemetry")
		and enabled.missile_telemetry_fitted, "The module can only be configured at a port")
	game.flight = enabled
	game._update_display(TRANSITION)
	game._hud.toggle_navigation()
	await process_frame
	var missile_button: Button = game._hud._actions["camera_missile"]
	if not _expect(not enabled.missile_camera_record().is_empty() and missile_button.is_visible_in_tree()
		and not missile_button.disabled and not game._hud._navigation_list.visible,
		"The live telemetry view remains usable with the onboard target list unavailable"):
		return
	_tap(missile_button)
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.MISSILE and not game._view.shows_forward_aim(),
		"The touch control follows the live projectile without a navigation module")
	var disabled := Flight.new()
	if not _expect(disabled.service_action("missile_telemetry") and _launch_test_missile(disabled),
		"Undock and launch a live projectile with navigation fitted and telemetry stowed"):
		return
	game.flight = disabled
	game._update_display(TRANSITION)
	_expect(not disabled.missile_status().projectile.is_empty() and disabled.missile_camera_record().is_empty()
		and missile_button.disabled and game._camera_mode == Camera.Mode.EXTERIOR,
		"Stowed telemetry blocks the feed and resets the view while the projectile remains active")
	game._hud.close_navigation()


func _launch_test_missile(pilot: Flight) -> bool:
	pilot.credits = 1000
	if not (pilot.service_action("combat_launcher") and pilot.service_action("combat_missile_dart")
		and pilot.patrol_action() and Fixture.depart(pilot) and pilot.patrol_action()):
		return false
	for _step in range(ceili(50.0 / Fixture.STEP)):
		if pilot.patrol.phase == Flight.Patrol.ENGAGED:
			var contact := pilot.patrol.contacts(pilot)[0]
			_aim(pilot, contact.position)
			return pilot.select_combat_contact(contact.id) and pilot.launch_missile(contact.id)
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _relative_camera(game: Node) -> Transform3D:
	return game._view._ship.transform.affine_inverse() * game._view.camera.transform


func _aim(flight: Flight, toward: Vector3) -> void:
	var forward := flight.position.direction_to(toward)
	flight.yaw = atan2(-forward.x, -forward.z)
	flight.pitch = clampf(asin(forward.y), -Flight.MAX_PITCH, Flight.MAX_PITCH)


func _tap(button: Button) -> void:
	for pressed in [true, false]:
		_touch(8, button.get_global_rect().get_center(), pressed)


func _touch(index: int, position: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = pressed
	event.canceled = canceled
	_viewport.push_input(event, true)


func _drag(index: int, position: Vector2, relative: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = position
	event.relative = relative
	_viewport.push_input(event, true)


func _mouse_press(position: Vector2, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = position
	event.button_index = MOUSE_BUTTON_LEFT
	event.pressed = pressed
	_viewport.push_input(event, true)


func _mouse_drag(position: Vector2, relative: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = position
	event.relative = relative
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	_viewport.push_input(event, true)


func _press_camera_shortcut() -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = KEY_F1
		event.pressed = pressed
		_viewport.push_input(event)


func _expect(value: bool, description: String) -> bool:
	_checks += 1
	if not value:
		_failures.append("FAIL: " + description)
	return value

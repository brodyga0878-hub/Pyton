extends "res://tests/test_docking.gd"
## Exercise the cockpit through the viewport, including the release half of
## each tap. A signal emitted directly from a widget would bypass hit testing.

const Settings := preload("res://scripts/display_settings.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Art := preload("res://scripts/console_art.gd")

var _view := SubViewport.new()
var _game: Node
var _hud: CanvasLayer
var _console: Control


func _run() -> void:
	_test_art()
	_view.size = Vector2i(1024, 600)
	_view.own_world_3d = true
	root.add_child(_view)
	await _test_preferences()
	_expect(not _console.visible and _hud._actions.dock.is_visible_in_tree() and _hud._actions.services.is_visible_in_tree(),
		"At the dock, flight artwork leaves all service and departure controls reachable")
	_expect(Fixture.launch(_game.flight), "Launch from the initial port")
	_game.flight.position = Vector3(0, 3000, 320)
	_game.flight.throttle = 0.0
	for width in [1024, 1280, 1544]:
		for mirrored in [false, true]:
			_view.size = Vector2i(width, 600 if width == 1024 else 720)
			_game.presentation.layout = int(mirrored)
			_game._apply_presentation()
			await _refresh()
			await _check_banks(mirrored)
			_test_helm()
	await _test_insets()
	await _test_camera()
	await _test_systems()
	await _test_context_input()
	await _test_docking()
	await _test_landing()
	await _test_modes()
	_view.queue_free()
	await process_frame
	await create_timer(AudioServer.get_time_to_next_mix() + 0.04).timeout
	print("DOS flight console: %d checks, %d failures" % [_checks, _failures.size()])
	for failure in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _open_scene() -> void:
	_game = OrbitRelay.instantiate()
	_view.add_child(_game)
	_game.set_process(false)
	_game.set_physics_process(false)
	_game._audio.set_level(0)
	_game.flight = Flight.new()
	_hud = _game._hud
	_console = _hud._console
	await _refresh()


func _test_preferences() -> void:
	await _open_scene()
	_tap(_view, _hud._actions.settings, "Open settings from the dock")
	await process_frame
	_tap(_view, _game._settings._tabs[2], "Open interface settings")
	await process_frame
	var choices: Array = _game._settings._choice_buttons.hud_mode
	_expect(choices.size() == 3 and Settings.DOS_HUD == 1, "Saved Android slot 1 selects DOS alongside both existing layouts")
	var saved := Settings.new()
	for mode in [Settings.COMPACT_HUD, Settings.DETAILED_HUD, Settings.DOS_HUD]:
		var button: Button = choices[mode]
		_expect(_view.get_visible_rect().encloses(button.get_global_rect()) and button.size.y >= 40,
			"Mode %d remains accessible at 1024 by 600" % mode)
		_tap(_view, button, "Select a flight layout by touch")
		_expect(button.button_pressed and _game.presentation.hud_mode == mode and saved.load_preferences()
			and saved.hud_mode == mode, "Each selected layout persists independently of the flight save")
	_tap(_view, _game._settings._close_button, "Close interface settings")
	_game.queue_free()
	await process_frame
	await _open_scene()
	_expect(_game.presentation.hud_mode == Settings.DOS_HUD, "A new scene restores DOS through the normal startup path")


func _test_art() -> void:
	var art := Art.new()
	if not _expect(art.size() == 171 and is_instance_valid(art.texture(43)), "Load the indexed cockpit atlas"):
		return
	_expect(art.texture(43).get_size() == Vector2(320, 43)
		and art.position(14) == Vector2(60, 14) and art.position(15) == Vector2(296, 20)
		and art.sprite(14, false) == 130 and art.sprite(14, true) == 167,
		"Source coordinates and the original F1 key states survive packing")
	for index in Art.BUTTON_COUNT:
		_expect(is_instance_valid(art.texture(art.sprite(index, false))) and is_instance_valid(art.texture(art.sprite(index, true))),
			"Both states of button %d resolve to live atlas regions" % index)


func _refresh() -> void:
	_game._update_display(0.0)
	await process_frame
	_game._update_display(0.0)
	await process_frame


func _check_banks(mirrored: bool) -> void:
	var half := _view.size.x * 0.5
	var panel := _console.get_global_rect()
	if not _expect(_console.is_visible_in_tree() and panel.size.x >= _view.size.x - 1
			and panel.size.y <= _view.size.y * 0.25 and absf(panel.end.y - _view.size.y) < 1,
			"The console spans the lower quarter of the viewport"):
		return
	_expect(not _hud._bottom_controls.is_visible_in_tree() and not _hud._actions.throttle_up.is_visible_in_tree(),
		"The old button strip does not compete with the same flight actions")
	_expect((_hud._steer.get_global_rect().get_center().x > half) == mirrored
		and (_hud._bank.get_global_rect().get_center().x > half) == mirrored
		and (_console.key_rect("throttle_up").get_center().x < half) == mirrored,
		"The helm, bank and engine keys honor the pilot's handedness")
	for page in [1, 2, 3, 0]:
		_press("tab%d" % page)
		await _refresh()
		_expect(_console.page == page, "The touched tab selects bank %d" % page)
		var areas := {"helm": _hud._steer.get_global_rect(), "roll": _hud._bank.get_global_rect()}
		for action: String in _console.keys:
			var rect: Rect2 = _console.key_rect(action)
			_expect(_view.get_visible_rect().grow(0.5).encloses(rect) and rect.size.x >= 40 and rect.size.y >= 40
				and _console.key_at(rect.get_center()) == action,
				"%s has a full touch area at width %d in bank %d" % [action, _view.size.x, page])
			for previous: String in areas:
				if rect.grow(-0.5).intersects(areas[previous]):
					_expect(false, "%s and %s overlap in bank %d at width %d" % [action, previous, page, _view.size.x])
			areas[action] = rect
		if page == 2:
			_expect(_console.key_rect("map").has_area() and _console.key_rect("galaxy").has_area(),
				"The map bank contains both charts")


func _test_helm() -> void:
	var axis: Vector2 = _hud._steer.get_global_rect().get_center() + Vector2(26, -9)
	var roll: Vector2 = _hud._bank.get_global_rect().get_center() + Vector2(20, -9)
	var boost := _point("boost")
	_touch(1, axis, true)
	_touch(2, roll, true)
	_touch(3, boost, true)
	_game._update_display(0.65)
	_expect(_hud.move_input().x > 0.1 and _hud.roll_input() > 0.1 and _hud.boost_held(),
		"Three independent touches steer, roll and boost simultaneously")
	_touch(3, boost, false, true)
	_expect(not _hud.boost_held() and _hud.move_input().x > 0.1, "A canceled boost leaves the steering touch active")
	_touch(1, axis, false)
	_touch(2, roll, false)
	var brake := _point("brake")
	_touch(4, brake, true)
	_expect(_hud.brake_held() and _hud.move_input().is_zero_approx() and _hud.roll_input() == 0.0,
		"Released fingers recenter both axes while another holds the brake")
	_touch(4, brake, false)
	var up := _point("throttle_up")
	var down := _point("throttle_down")
	_touch(5, up, true)
	_touch(5, up, false, true)
	_expect(is_zero_approx(_game.flight.throttle), "Canceled press never adds thrust")
	_touch(5, up, true)
	_drag(5, up, down)
	_touch(5, down, false)
	_expect(is_zero_approx(_game.flight.throttle), "Releasing over a neighboring key triggers neither command")
	_press("throttle_up")
	_expect(is_equal_approx(_game.flight.throttle, 0.1), "One tap adds exactly one step of thrust")
	_press("throttle_down")
	_expect(is_zero_approx(_game.flight.throttle) and not _hud.brake_held() and _hud._touch_owner.is_empty(),
		"Reducing thrust restores neutral controls and releases all fingers")


func _test_insets() -> void:
	var safe: Control = _hud._safe
	safe.offset_left = 48
	safe.offset_right = -28
	safe.offset_bottom = -18
	await _refresh()
	var bounds := safe.get_global_rect()
	_expect(bounds.encloses(_console.get_global_rect()) and is_equal_approx(bounds.end.y, _console.get_global_rect().end.y),
		"The console remains within the safe area after a cutout and a bottom gesture inset")
	var fits := true
	for action in _console.keys:
		var rect: Rect2 = _console.key_rect(action)
		fits = fits and bounds.encloses(rect) and _console.key_at(rect.get_center()) == action
	_expect(fits, "Global hit testing follows the new safe origin and width")
	_test_helm()
	safe.offset_left = 0
	safe.offset_right = 0
	safe.offset_bottom = 0
	await _refresh()


func _test_camera() -> void:
	var views := {"camera_cockpit": Camera.Mode.COCKPIT, "camera_rear": Camera.Mode.REAR,
			"camera_exterior": Camera.Mode.EXTERIOR, "camera_orbit": Camera.Mode.ORBIT}
	for mode: String in views:
		_press(mode)
		_game._update_display(Camera.TRANSITION_SECONDS)
		await process_frame
		_expect(_game._camera_mode == views[mode],
			"The %s icon changes the actual camera" % mode)
	var director: Camera = _game._view._camera_director
	var before := director.orbit_offset(11.0)
	var panel := _console.get_global_rect()
	var start := panel.position + Vector2(20, panel.size.y * 0.65)
	var sky := _view.get_visible_rect().get_center()
	_touch(6, start, true)
	_drag(6, start, sky)
	_touch(6, sky, false)
	_expect(before.is_equal_approx(director.orbit_offset(11.0)),
		"Dragging off the lower panel cannot rotate the orbit camera")
	_touch(6, sky, true)
	_drag(6, sky, sky + Vector2(45, 0))
	_touch(6, sky + Vector2(45, 0), false)
	_expect(not before.is_equal_approx(director.orbit_offset(11.0)), "Dragging in space still rotates the camera")
	_press("camera_exterior")
	await _refresh()
	_expect(_hud._steer.visible and _game._camera_mode == Camera.Mode.EXTERIOR, "External view returns control to the helm")


func _test_systems() -> void:
	var flight: Flight = _game.flight
	var target := flight.target
	var at := _point("target")
	_touch(1, at, true)
	_game._update_display(0.35)
	_game._update_display(0.30)
	_touch(1, at, false)
	_expect(flight.target == target and not _console.caption("target").is_empty(), "Reading a shortcut hint cannot change target")
	_press("target")
	_expect(flight.target != target, "Target shortcut advances through the actual system")
	_press("autopilot")
	_expect(flight.autopilot, "The pilot can engage automatic flight from the panel")
	_press("autopilot")
	_expect(not flight.autopilot, "The same control disengages automatic flight")
	_press("time")
	_expect(flight.time_scale == 4, "Time control advances to the first allowed rate")
	var boost := _point("boost")
	_touch(1, boost, true)
	_press("time_pause")
	_expect(flight.time_paused and not _hud.boost_held(), "Pause clears held thrust")
	_touch(1, boost, false)
	_press("throttle_up")
	_expect(is_zero_approx(flight.throttle), "A paused flight cannot gain thrust through a console shortcut")
	_press("time_pause")
	_expect(not flight.time_paused, "Time resumes via the same switch")
	_press("scanner")
	await _refresh()
	_expect(_hud.scanner_is_open(), "The red scope opens the contact scanner")
	_back()
	_press("navigation_toggle")
	await _refresh()
	_expect(_hud._navigation_drawer.visible and not _hud.scanner_is_open(), "Navigation reopens the list of destinations")
	_back()
	var held := _point("camera_cockpit")
	_touch(1, held, true)
	_press("tab2")
	await _refresh()
	_touch(1, held, false)
	_expect(_console.page == 2 and _game._camera_mode == Camera.Mode.EXTERIOR and not _game._overlay_open(),
		"Switching banks cancels a held shortcut before keys are reassigned")
	_press("map")
	_expect(_game._map.is_open() and not _hud._input_enabled, "System chart receives exclusive input")
	_back()
	await _refresh()
	if _console.page != 2:
		_press("tab2")
		await _refresh()
	_press("galaxy")
	_expect(_game._galaxy.is_open() and not _hud._input_enabled, "Galaxy chart receives exclusive input")
	_back()
	await _refresh()
	_press("tab0")
	await _refresh()
	_press("flight_menu")
	await _refresh()
	_tap(_view, _hud._actions.report, "Reach the existing diagnostic command through the menu")
	_expect(_game._report.visible and not _hud._input_enabled, "A report remains accessible from the new console")
	_back()
	await _refresh()
	_expect(_console.is_visible_in_tree() and _hud._input_enabled, "Closing the report restores the pilot's controls")


func _test_context_input() -> void:
	var flight := _engaged_patrol(PORT)
	if flight == null:
		return
	flight.select_target(PORT)
	_set_offset(flight, PORT, Vector3.BACK * 140.0)
	flight.yaw = 0.0
	_game.flight = flight
	_game._update_display(Camera.TRANSITION_SECONDS)
	await _refresh()
	var start := _point("fire")
	var end := _point("dock_clearance")
	_touch(1, start, true)
	_expect(_hud.fire_held(), "A context key can sustain a press while the old command bar is hidden")
	_drag(1, start, end)
	_expect(not _hud.fire_held(), "Dragging off the trigger stops the hold immediately")
	_touch(1, end, false)
	_expect(flight.dock_access_status(PORT).phase == "closed", "The drag cannot queue a neighboring clearance command")
	_touch(2, start, true)
	_hud.release_fire()
	_touch(3, start, true)
	_touch(2, start, false)
	_expect(_hud.fire_held(), "An interrupted hold cannot block or release a new finger on the same key")
	_touch(3, start, false)
	_expect(not _hud.fire_held() and _console.pressed.is_empty(), "A full release removes the pressed graphic")


func _test_docking() -> void:
	var flight := _at_approach(PORT, Vector3.BACK * 210.0, Vector3.ZERO)
	_game.flight = flight
	_game._update_display(1.0)
	await _refresh()
	var contacts: Array = flight.scanner_status(flight.traffic_contacts()).contacts
	_expect(not contacts.is_empty() and _console.contacts == contacts and not _hud.scanner_is_open(),
		"Approaching the station populates the scope from the ship's scanner without opening the drawer")
	_press("scope")
	await _refresh()
	_expect(_hud.scanner_is_open(), "The scanner display itself is a live touch target")
	_back()
	var held := _point("target")
	_touch(7, held, true)
	_set_offset(flight, PORT, Vector3.BACK * 70.0)
	await _refresh()
	_touch(7, held, false)
	_expect(_hud._approach_context and flight.target == PORT, "Approach cancels a target tap begun in open space")
	_touch(7, held, true)
	_touch(7, held, false)
	_expect(flight.target == PORT, "Close approach blocks accidental target cycling even with a fresh press")
	if flight.target != PORT:
		flight.select_target(PORT)
		await _refresh()
	_press("dock")
	_expect(flight.docked < 0 and flight.dock_access_status(PORT).phase == "closed", "Closed hatch blocks premature attachment")
	_press("dock_clearance")
	_press("dock_sync")
	_expect(flight.dock_access_status(PORT).phase == "queued" and flight.dock_roll_sync == PORT,
		"Clearance request and station roll synchronization work together")
	if _expect(_await_open(flight, PORT), "The hatch opens after clearance"):
		flight.velocity = flight.target_velocity(PORT)
		flight.roll = flight.station_angle(PORT)
		_set_offset(flight, PORT, Vector3.BACK * minf(5.0, DockAccess.HATCH_AXIS_OFFSET - 1.0))
		await _refresh()
		_press("dock")
		await _refresh()
		_expect(flight.docked == PORT and not _console.visible and _hud._actions.services.is_visible_in_tree(),
			"Touch docking restores station controls and removes the flight console")


func _test_landing() -> void:
	var flight := _station_departure(VELAR_PORT)
	flight.select_target(Catalog.GROUND_PAD)
	_place_ground_approach(flight)
	_game.flight = flight
	await _refresh()
	_press("gear")
	_expect(flight.gear_deployed and not flight.gear_status().locked, "The surface approach exposes the gear switch")
	_press("dock")
	_expect(flight.docked < 0, "Early touchdown is blocked until the gear locks")
	for step in ceili(Flight.GEAR_TRAVEL_SECONDS / STEP) + 1:
		_tick(flight)
	_place_ground_approach(flight)
	await _refresh()
	_press("dock")
	await _refresh()
	_expect(flight.docked == Catalog.GROUND_PAD and not _console.visible and _hud._actions.dock.is_visible_in_tree(),
		"Landing exposes the takeoff control in place of the cockpit")


func _test_modes() -> void:
	_game.flight = Flight.new()
	Fixture.launch(_game.flight)
	_game.flight.position = Vector3(0, 80, 320)
	await _refresh()
	_view.size = Vector2i(854, 480)
	await _refresh()
	_expect(not _console.visible and _hud._actions.flight_menu.is_visible_in_tree() and _hud._actions.throttle_up.is_visible_in_tree(),
		"A narrow viewport falls back to compact controls without changing the saved mode")
	_view.size = Vector2i(1280, 720)
	await _refresh()
	_expect(_console.visible and _game.presentation.hud_mode == Settings.DOS_HUD, "Rotating back restores the console")
	var boost := _point("boost")
	_touch(6, boost, true)
	_game.presentation.hud_mode = Settings.COMPACT_HUD
	_game._apply_presentation()
	await _refresh()
	_expect(not _console.visible and not _hud.boost_held() and _hud._actions.throttle_up.is_visible_in_tree()
		and _hud._actions.flight_menu.is_visible_in_tree(), "Returning to compact mode restores the old keys and clears held input")
	_touch(6, boost, false)
	_game.presentation.hud_mode = Settings.DETAILED_HUD
	_game._apply_presentation()
	await _refresh()
	_expect(not _console.visible and _hud._course_card.visible and _hud._actions.map.is_visible_in_tree(),
		"Detailed mode restores the full instrument layout")


func _point(action: String) -> Vector2:
	var rect: Rect2 = _console.key_rect(action)
	_expect(rect.has_area(), "Missing console touch target %s on page %d" % [action, _console.page])
	return rect.get_center()


func _press(action: String) -> void:
	var at := _point(action)
	_touch(8, at, true)
	_touch(8, at, false)


func _touch(finger: int, point: Vector2, pressed: bool, cancel := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = finger
	event.position = point
	event.pressed = pressed
	event.canceled = cancel
	_view.push_input(event, true)


func _drag(finger: int, start: Vector2, stop: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = stop
	event.relative = stop - start
	_view.push_input(event, true)


func _back() -> void:
	var event := InputEventKey.new()
	event.physical_keycode = KEY_ESCAPE
	event.pressed = true
	_view.push_input(event, true)

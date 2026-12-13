extends "res://tests/test_docking.gd"

const DisplaySettings := preload("res://scripts/display_settings.gd")


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := OrbitRelay.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.set_level(0)
	await _test_orbital_context(viewport, game)
	await _test_ground_context(viewport, game)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	viewport.queue_free()
	await process_frame
	print("Approach HUD touch: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_orbital_context(viewport: SubViewport, game: Node) -> void:
	var flight := _at_approach(PORT, Vector3.BACK * 210.0, Vector3.ZERO)
	var hud: CanvasLayer = game._hud
	game.flight = flight
	game._update_display(0.0)
	await process_frame
	var cycle: Button = hud._actions["target"]
	var held_at := cycle.get_global_rect().get_center()
	_touch_approach(viewport, held_at, 18, true)
	_set_offset(flight, PORT, Vector3.BACK * 70.0)
	game._update_display(0.0)
	await process_frame
	_touch_approach(viewport, held_at, 18, false)
	var dock: Button = hud._actions["dock"]
	var clearance: Button = hud._actions["dock_clearance"]
	var sync_roll: Button = hud._actions["dock_sync"]
	_expect(hud._approach_context and not cycle.is_visible_in_tree() and flight.target == PORT
		and dock.disabled and not clearance.disabled and not sync_roll.disabled
		and clearance.get_parent() == dock.get_parent(),
		"Approach cancels the old target touch and offers the actual clearance and roll inputs together")
	_expect(_approach_controls_fit(viewport, hud),
		"Standard 1280×720 approach controls are separated from camera and helm")
	_tap_point(viewport, dock.get_global_rect().get_center())
	_expect(flight.dock_access_status(PORT).phase == "closed" and flight.docked < 0,
		"The blocked docking touch cannot implicitly request clearance or attach the ship")
	var point := Vector2(640, 330)
	hud._marks.navigation.assign([{"id": Catalog.STAR_ID, "screen": point, "active": true, "name": "Солнце"}])
	_tap_point(viewport, point)
	_expect(flight.target == PORT, "Tapping a projected world destination cannot divert a close approach")
	_tap(viewport, hud._actions["navigation_toggle"], "Open the deliberate target list during the approach")
	await process_frame
	var list: ItemList = hud._navigation_list
	var index: int = hud._navigation_sites.find(0)
	_expect(hud._navigation_drawer.visible and index >= 0,
		"Manual navigation remains reachable through the target list")
	if index >= 0:
		_tap_point(viewport, list.get_global_rect().position + list.get_item_rect(index).get_center())
		_expect(flight.target == 0 and not hud._approach_context and cycle.is_visible_in_tree(),
			"Choosing a target through the drawer returns to normal flight controls")
	flight.select_target(PORT)
	_set_offset(flight, PORT, Vector3.BACK * 70.0)
	game._update_display(0.0)
	await process_frame
	_tap(viewport, clearance, "Queue clearance with the dedicated touch action")
	await process_frame
	_tap(viewport, sync_roll, "Enable the real rotating-dock roll assist")
	_expect(flight.dock_access_status(PORT).phase == "queued" and flight.dock_roll_sync == PORT
		and dock.disabled and not clearance.is_visible_in_tree(),
		"Approach retains roll control while the simulator queues clearance")
	if _expect(_await_open(flight, PORT), "Wait for the actual hatch to open"):
		flight.velocity = flight.target_velocity(PORT)
		flight.roll = flight.station_angle(PORT)
		_set_offset(flight, PORT, Vector3(2.85, 0.0, 5.0))
		game._update_display(0.0)
		await process_frame
		_expect(dock.disabled and "обод" in hud._docking_status.text and "зазор -" in hud._docking_position.text
			and "Створ —" in hud._docking_ready.text, "Negative clearance warns about a wing strike and disables capture")
		_set_offset(flight, PORT, Vector3.BACK * minf(5.0, DockAccess.HATCH_AXIS_OFFSET - 1.0))
		game._update_display(0.0)
		await process_frame
		_expect(not dock.disabled and "зазор +" in hud._docking_position.text,
			"A centred ship shows the recovered positive margin before tapping capture")
		_tap(viewport, dock, "Capture the ready dock using touch")
		_expect(flight.docked == PORT and flight.station_services_available() and not hud._approach_context,
			"Completed approach restores ordinary port service controls")


func _test_ground_context(viewport: SubViewport, game: Node) -> void:
	viewport.size = Vector2i(1544, 720)
	game.presentation.hud_mode = DisplaySettings.COMPACT_HUD
	game.presentation.layout = 1
	game._apply_presentation()
	var flight := _station_departure(VELAR_PORT)
	flight.select_target(Catalog.GROUND_PAD)
	_place_ground_approach(flight)
	game.flight = flight
	flight.set_autopilot(true)
	game._update_display(0.0)
	await process_frame
	var hud: CanvasLayer = game._hud
	var auto: Button = hud._actions["autopilot"]
	var gear: Button = hud._actions["gear"]
	var dock: Button = hud._actions["dock"]
	_expect(flight.autopilot and auto.text == "Остановить авто" and auto.is_visible_in_tree()
		and not gear.is_visible_in_tree() and not dock.is_visible_in_tree(),
		"The automatic surface approach gives one clear stop action while the pilot has no duplicate gear command")
	_tap(viewport, auto, "Abort the active automated approach with the normal action")
	await process_frame
	_expect(not flight.autopilot and flight.docked < 0 and dock.disabled
		and gear.text == "Выпустить шасси" and _approach_controls_fit(viewport, hud),
		"Mirrored compact flight restores manual gear and keeps premature landing disabled")
	flight.ship.set_autopilot_fitted(false)
	game._update_display(0.0)
	await process_frame
	_tap_point(viewport, auto.get_global_rect().get_center())
	_expect(auto.is_visible_in_tree() and auto.disabled and auto.text == "Без авто" and not flight.autopilot,
		"A ship without the equipment retains manual landing while a touch cannot enable missing autopilot")
	_tap(viewport, gear, "Extend landing gear from the compact controls")
	await process_frame
	_expect(flight.gear_deployed and gear.disabled and gear.text.begins_with("Выпуск")
		and dock.disabled, "Actuator progress prevents double-tap retraction and landing before lock")
	_tap_point(viewport, gear.get_global_rect().get_center())
	_expect(flight.gear_deployed, "A denied second touch cannot retract the moving gear")
	for _step in range(ceili((Flight.GEAR_TRAVEL_SECONDS + STEP) / STEP)):
		_tick(flight)
	_place_ground_approach(flight)
	game._update_display(0.0)
	await process_frame
	_expect(flight.gear_status().locked and not gear.is_visible_in_tree() and not dock.disabled,
		"Only the ready landing action remains after real gear lock")
	_tap(viewport, hud._actions["camera"], "Change camera with the mirrored approach controls live")
	await process_frame
	_expect(hud._approach_context and flight.target == Catalog.GROUND_PAD, "The camera remains independent of approach state")
	_tap(viewport, hud._actions["flight_menu"], "Open the compact menu without leaving the approach")
	await process_frame
	_tap(viewport, hud._actions["report"], "Open the real diagnostic report during ground approach")
	_expect(game._report.visible and not hud._input_enabled and flight.docked < 0,
		"Report keeps its input isolation and leaves the aircraft poised above the pad")
	game._close_report()
	game._update_display(0.0)
	await process_frame
	_tap(viewport, dock, "Land on the open pad after closing the report")
	_expect(flight.docked == Catalog.GROUND_PAD and flight.gear_status().locked and not hud._approach_context,
		"Focused ground controls complete the normal landing and exit their approach state")


func _approach_controls_fit(viewport: SubViewport, hud: CanvasLayer) -> bool:
	var bounds := viewport.get_visible_rect().grow(0.5)
	var live: Array[Rect2] = []
	for action: String in ["dock_clearance", "dock_sync", "gear", "dock", "autopilot", "camera"]:
		var button: Button = hud._actions[action]
		if not button.is_visible_in_tree():
			continue
		var rect := button.get_global_rect()
		if not bounds.encloses(rect) or rect.size.y < 40.0:
			return false
		for previous: Rect2 in live:
			if rect.intersects(previous):
				return false
		if rect.intersects(hud._steer.get_global_rect()) or rect.intersects(hud._bank.get_global_rect()):
			return false
		live.append(rect)
	return true


func _tap_point(viewport: SubViewport, point: Vector2) -> void:
	_touch_approach(viewport, point, 17, true)
	_touch_approach(viewport, point, 17, false)


func _touch_approach(viewport: SubViewport, point: Vector2, finger: int, pressed: bool) -> void:
	var input := InputEventScreenTouch.new()
	input.index = finger
	input.position = point
	input.pressed = pressed
	viewport.push_input(input, true)

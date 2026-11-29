extends SceneTree

const Game := preload("res://scripts/main.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game := Game.new()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	var flight := game.flight
	game._handle_action("combat_computer")
	game._handle_action("camera_turret_bottom")
	_expect(not game._combat_computer.visible and game._camera_mode == Camera.Mode.EXTERIOR,
		"Docked pilots cannot enter a combat screen or a turret")
	flight.credits = 1600
	_expect(flight.service_action("combat_launcher") and flight.service_action("combat_missile_dart")
		and flight.service_action("combat_missile_dart") and flight.service_action("combat_ecm"),
		"Fit two missiles and countermeasures through ordinary port services")
	if _expect(Fixture.depart(flight), "The pilot leaves the berth using ordinary departure"):
		_test_gunnery(game)
		_test_computer(game)
	root.remove_child(game)
	game.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Flight gunnery and tactical computer: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_gunnery(game: Game) -> void:
	var flight := game.flight
	var phase := fposmod(flight.orbit_time, Traffic.PERIOD)
	flight._advance_background_clock(fposmod(Traffic.RAID + 0.5 - phase, Traffic.PERIOD))
	var raid := flight.ambient_status()
	if not _expect(raid.hostile, "A scheduled raid provides a real target"):
		return
	flight.position = Vector3(raid.position) + Vector3.FORWARD * 108.0
	flight.velocity = Vector3.ZERO
	flight.yaw = 0.0
	flight.pitch = 0.0
	flight.roll = 0.0
	game._update_display(0.5)
	game._handle_action("camera")
	game._update_display(0.5)
	game._handle_action("camera_turret_bottom")
	var hull := float(raid.hull)
	game._handle_action("fire")
	_expect(flight.ambient_status().hull == hull, "A selected turret cannot fire during camera transition")
	game._update_display(0.5)
	_expect(game._camera_mode == Camera.Mode.TURRET_BOTTOM and game._view.turret_ready(),
		"The rear-facing turret becomes a real weapon view")
	var attitude := flight.attitude()
	game._handle_action("aim_lock")
	_expect(flight.combat_lock_id() == raid.id, "The reticle can lock a target behind the ship")
	game._handle_action("fire")
	_expect(flight.ambient_status().hull < hull and flight.attitude().is_equal_approx(attitude),
		"A turret shot damages the contact while leaving the ship's attitude unchanged")
	game._handle_action("camera")
	_expect(game._camera_mode == Camera.Mode.COCKPIT, "Leaving the turret restores the previous pilot view")


func _test_computer(game: Game) -> void:
	var flight := game.flight
	flight.navigation_computer_fitted = false
	game._handle_action("combat_computer")
	_expect(not game._combat_computer.visible, "A removed nav computer gates the tactical display")
	flight.navigation_computer_fitted = true
	game._handle_action("combat_computer")
	var computer := game._combat_computer
	_expect(computer.is_open() and not game._hud._input_enabled, "The fitted computer opens and takes over input")
	var previous_time := flight.orbit_time
	var direction := flight.attitude()
	var previous_throttle := flight.throttle
	game._handle_action("throttle_up")
	game._physics_process(Fixture.STEP)
	_expect(flight.orbit_time > previous_time and flight.throttle == previous_throttle
		and flight.attitude().is_equal_approx(direction), "Live combat continues with no manual helm bleed-through")
	var target := flight.ambient_status()
	computer.contact_requested.emit("")
	_expect(flight.combat_lock_id().is_empty(), "Clearing the lock updates the actual flight")
	computer.contact_requested.emit(target.id)
	_expect(flight.combat_lock_id() == target.id and computer._locked_id == target.id,
		"Choosing the raider updates the simulation and the tactical screen")
	var source := flight.position + Vector3.BACK * 45.0
	flight.combat.incoming_shot(source, flight.position, flight.system_id, flight.orbit_time)
	flight.combat.incoming_shot(source, flight.position, flight.system_id, flight.orbit_time)
	game._update_display(0.0)
	_expect(not computer._buttons.ecm.disabled and not computer._buttons.missile_next.disabled,
		"The live computer can select its next missile rail and jam an incoming missile")
	flight.toggle_time_pause()
	game._update_display(0.0)
	_expect(computer._buttons.ecm.disabled and computer._buttons.missile_next.disabled,
		"Countermeasures and missile selection show their blocked state while time is paused")
	flight.toggle_time_pause()
	_expect(computer.handle_back() and not computer.visible and game._hud._input_enabled,
		"Closing the display returns control to the pilot")


func _expect(valid: bool, message: String) -> bool:
	_checks += 1
	if not valid:
		_failures.append(message)
	return valid

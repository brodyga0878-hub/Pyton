extends SceneTree

const Game := preload("res://scripts/main.gd")
const Audio := preload("res://scripts/flight_audio.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const TRANSITION := Camera.TRANSITION_SECONDS

var _viewport: SubViewport
var _checks := 0
var _failures: Array[String] = []
var _shots: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = Vector2i(1280, 720)
	root.add_child(_viewport)
	var game := Game.new()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.effect_played.connect(func(cue: String) -> void:
		if cue in ["laser", "laser_focus"]:
			_shots.append(cue))
	var flight := game.flight
	flight.credits = 1000
	if _expect(flight.service_action("combat_turret_upper_remove")
		and flight.service_action("combat_turret_lower_focus") and Fixture.depart(flight),
		"Store the upper gun and fit the lower focused gun at a real port before departure"):
		game._update_display(TRANSITION)
		_key(KEY_F1)
		game._update_display(TRANSITION)
		await _test_empty_mount(game)
		await _test_fitted_mount(game)
	game._audio.set_level(0)
	game._audio.set_effect_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	_viewport.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Active gun feedback: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_empty_mount(game: Game) -> void:
	_key(KEY_1)
	_expect(game._camera_mode == Camera.Mode.TURRET_TOP and game._turret_weapon_pose() == null
		and game._hud._combat_weapon.text == FlightText.text("CAMERA_TURRET_WAIT"),
		"A real selected mount reports transition instead of the nose gun")
	game._update_display(TRANSITION)
	await process_frame
	var pose: Variant = game._turret_weapon_pose()
	var fire: Button = game._hud._actions["fire"]
	_expect(pose is Transform3D and not game.flight.combat_status(pose).installed and not fire.is_visible_in_tree()
		and game._hud._combat_weapon.is_visible_in_tree()
		and game._hud._combat_weapon.text == FlightText.text("COMBAT_TURRET_EMPTY"),
		"The empty turret remains a useful camera, with no misleading heat or fire button")
	_key(KEY_X)
	_expect(_shots.is_empty() and not game._hud.fire_held(),
		"Pressing fire on an empty mounted camera plays no gun effect")
	game._handle_action("combat_computer")
	_expect(game._combat_computer.visible and game._combat_computer._weapon.text == FlightText.text("COMBAT_TURRET_EMPTY")
		and game._combat_computer._buttons.fire.disabled,
		"The tactical panel also identifies the empty gun and blocks fire")
	game._combat_computer.handle_back()


func _test_fitted_mount(game: Game) -> void:
	var flight := game.flight
	var phase := fposmod(flight.orbit_time, Traffic.PERIOD)
	flight._advance_background_clock(fposmod(Traffic.RAID + 0.5 - phase, Traffic.PERIOD))
	var raid := flight.ambient_status()
	if not _expect(raid.hostile, "A scheduled real raider is available"):
		return
	flight.position = Vector3(raid.position) + Vector3.FORWARD * 108.0
	flight.velocity = Vector3.ZERO
	flight.yaw = 0.0
	flight.pitch = 0.0
	flight.roll = 0.0
	flight.combat.heat = 100.0
	game._update_display(TRANSITION)
	_key(KEY_5)
	game._update_display(TRANSITION)
	await process_frame
	var pose: Variant = game._turret_weapon_pose()
	_expect(pose is Transform3D and game._hud._combat_weapon.text == "Нить · нагрев 0%"
		and not flight.combat.fire_denial(flight.orbit_time).is_empty()
		and flight.combat_status(pose).shot_heat == 40.0,
		"The lower focused gun is cool while the independent nose gun could not fire")
	_tap(game._hud._actions["aim_lock"])
	var fire: Button = game._hud._actions["fire"]
	if not _expect(fire.is_visible_in_tree() and flight.combat_lock_id() == raid.id, "The lower view exposes the real held trigger and acquires the contact"):
		return
	var point := fire.get_global_rect().get_center()
	_touch(point, true)
	_expect(_shots == ["laser_focus"] and game._hud.fire_held()
		and flight.ambient_status().hull < raid.hull and game._hud._combat_weapon.text == "Нить · нагрев 40%",
		"One accepted turret shot plays one focused effect and reports the active barrel heat")
	game._physics_process(Fixture.STEP)
	_expect(_shots.size() == 1, "The mounted gun's cooldown does not play another shot")
	await create_timer(0.10).timeout
	for frame in range(45):
		game._physics_process(Fixture.STEP)
		if _shots.size() >= 2:
			break
	_expect(_shots == ["laser_focus", "laser_focus"] and not flight.combat.fire_denial(flight.orbit_time).is_empty(),
		"Held fire cycles the active gun again while the nose remains overheated")
	_key(KEY_1)
	game._update_display(TRANSITION)
	_touch(point, false)
	_expect(game._hud._combat_weapon.text == FlightText.text("COMBAT_TURRET_EMPTY")
		and not game._hud.fire_held() and game._held_fire_lock.is_empty() and _shots.size() == 2,
		"Changing to the empty mount cancels the hold without changing the prior gun's sound")
	flight.position = Vector3(10000.0, 12000.0, 15000.0)
	flight.velocity = Vector3.ZERO
	flight.combat.heat = 0.0
	game._update_display(TRANSITION)
	var empty_pose: Variant = game._turret_weapon_pose()
	_key(KEY_5)
	game._update_display(TRANSITION)
	var lower_pose: Variant = game._turret_weapon_pose()
	var alarm := Audio.new()
	_viewport.add_child(alarm)
	alarm.set_level(0)
	_expect(alarm.poll(flight, 1000).is_empty() and alarm.poll(flight, 1100, empty_pose, true).is_empty()
		and alarm.poll(flight, 1200, lower_pose, true).contains("Лазер перегрет"),
		"The thermal audio warning follows the selected hot turret, not the cool nose or unarmed turret")
	alarm.queue_free()


func _key(key: Key) -> void:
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


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

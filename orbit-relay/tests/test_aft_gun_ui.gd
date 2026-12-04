extends SceneTree

const Game := preload("res://scripts/main.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const FlightText := preload("res://scripts/flight_text.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const TRANSITION := Camera.TRANSITION_SECONDS

var _viewport: SubViewport
var _checks := 0
var _failures: Array[String] = []
var _shot_sounds: Array[String] = []
var _layout := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_layout(Vector2i(854, 480), false)
	await _test_layout(Vector2i(854, 480), true)
	await _test_layout(Vector2i(1280, 720), false)
	for failure: String in _failures:
		printerr(failure)
	print("Aft fixed gun touch and camera: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_layout(dimensions: Vector2i, mirrored: bool) -> void:
	_layout = "%s, %s" % [dimensions, "mirrored" if mirrored else "standard"]
	_shot_sounds.clear()
	_viewport = SubViewport.new()
	_viewport.own_world_3d = true
	_viewport.size = dimensions
	root.add_child(_viewport)
	var game := Game.new()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._hud.set_touch_preferences(1, mirrored)
	game._audio.effect_played.connect(func(cue: String) -> void:
		if cue in ["laser", "laser_focus"]:
			_shot_sounds.append(cue))
	await _test_absent_mount(game)
	if _start_freighter(game, false):
		await _test_empty_mount(game)
	if _start_freighter(game, true):
		await _test_fixed_fire(game)
	game._audio.set_level(0)
	game._audio.set_effect_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	_viewport.queue_free()
	await process_frame


func _test_absent_mount(game: Game) -> void:
	var flight := Flight.new()
	game.flight = flight
	_expect(Fixture.depart(flight), "Depart in a courier with no aft mount")
	game._update_display(TRANSITION)
	_key(KEY_F1)
	game._update_display(TRANSITION)
	game._hud.toggle_navigation()
	await process_frame
	var aft: Button = game._hud._actions["camera_aft_gun"]
	var rear: Button = game._hud._actions["camera_rear"]
	_expect(not aft.is_visible_in_tree() and aft.disabled and rear.is_visible_in_tree()
		and not game._view.select_camera_mode(Camera.Mode.AFT_GUN),
		"A hull without the mount still provides its regular rear view")
	_key(KEY_7)
	_expect(game._camera_mode == Camera.Mode.COCKPIT and game._hud._notice.text == FlightText.text("CAMERA_AFT_UNAVAILABLE"),
		"The aft key reports that this hull lacks a fixed mount")
	_tap(rear)
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.REAR and game._active_weapon_pose() == null
		and not game._hud._marks.forward_aim and not game._view._ship.has_node("TurretHardpoints/AftFixed"),
		"Ordinary rear observation does not select a gun or show a gun reticle")


func _start_freighter(game: Game, armed: bool) -> bool:
	var flight := Flight.new()
	flight.credits = 12000
	var crew_id := int(flight.crew_candidates()[0].id)
	var equipped := flight._activate_yard_hull("freighter") and flight.crew_hire(crew_id)
	if equipped and armed:
		equipped = flight.service_action("combat_turret_aft_focus")
	if equipped and not armed and flight.service_offer("combat_turret_aft_remove").allowed:
		equipped = flight.service_action("combat_turret_aft_remove")
	if not _expect(equipped and Fixture.depart(flight), "Use real port services and hire the freighter crew before departure"):
		return false
	game.flight = flight
	game._handle_action("camera")
	game._update_display(TRANSITION)
	return true


func _test_empty_mount(game: Game) -> void:
	game._hud.toggle_navigation()
	await process_frame
	var aft: Button = game._hud._actions["camera_aft_gun"]
	var screen := _viewport.get_visible_rect()
	if not _expect(aft.is_visible_in_tree() and not aft.disabled and screen.encloses(aft.get_global_rect()),
		"The compact target drawer exposes the compatible aft sight in frame"):
		return
	_tap(aft)
	_expect(game._camera_mode == Camera.Mode.AFT_GUN and game._active_weapon_pose() == null
		and game._hud._combat_weapon.text == FlightText.text("CAMERA_AFT_WAIT")
		and not game._hud._marks.forward_aim, "The aft sight has a real camera transition with the trigger gated")
	_key(KEY_X)
	game._update_display(TRANSITION)
	await process_frame
	var pose: Variant = game._active_weapon_pose()
	_expect(pose is Transform3D and game._view._ship.has_node("TurretHardpoints/AftFixed")
		and game._hud._combat_weapon.text == FlightText.text("COMBAT_AFT_EMPTY")
		and not game._hud._actions["fire"].is_visible_in_tree() and _shot_sounds.is_empty(),
		"The empty fixed mount retains observation and displays its status without an available trigger")
	_key(KEY_ESCAPE)
	game._update_display(TRANSITION)
	_expect(not Camera.is_gun_view(game._camera_mode), "Back returns from the fixed sight to the previous flight camera")
	game._handle_action("camera_orbit")
	game._update_display(TRANSITION)
	_expect(game._camera_mode == Camera.Mode.ORBIT and game._active_weapon_pose() == null,
		"Orbit camera remains independent from the fixed sight")
	game._handle_action("camera_orbit")


func _test_fixed_fire(game: Game) -> void:
	var flight := game.flight
	var phase := fposmod(flight.orbit_time, Traffic.PERIOD)
	flight._advance_background_clock(fposmod(Traffic.RAID + 0.5 - phase, Traffic.PERIOD))
	var raid := flight.ambient_status()
	if not _expect(raid.hostile, "A scheduled raider is a real test contact"):
		return
	_pose_for_rear_contact(flight, raid.position)
	game._update_display(TRANSITION)
	_key(KEY_7)
	game._update_display(TRANSITION)
	await process_frame
	var pose: Variant = game._active_weapon_pose()
	if not _expect(pose is Transform3D and game._weapon_slot_hint() == "aft"
		and game._view.camera.transform.is_equal_approx(pose) and game._hud._marks.forward_aim
		and _matches_fixed_muzzle(flight, pose) and not game._hud._turret_control,
		"The rendered reticle and selected weapon use the exact signed aft hull ray"):
		return
	var right := _viewport.get_visible_rect().get_center() + Vector2(40, 4)
	_touch(right, true, 10)
	_drag(right + Vector2(53, 17), Vector2(53, 17), 10)
	_touch(right + Vector2(53, 17), false, 10)
	_expect(game._active_weapon_pose().is_equal_approx(pose) and game._hud.move_input() == Vector2.ZERO,
		"Dragging the central view cannot traverse a fixed gun")
	var stick_rect: Rect2 = game._hud._steer.get_global_rect()
	var stick := stick_rect.get_center() + Vector2(stick_rect.size.x * 0.32, 0)
	var before := flight.attitude()
	_touch(stick, true, 10)
	var steering := game._hud.move_input()
	game._physics_process(0.10)
	_touch(stick, false, 10)
	_expect(steering.x > 0.1 and not flight.attitude().is_equal_approx(before)
		and _matches_fixed_muzzle(flight, game._active_weapon_pose()),
		"Touch steering turns the entire ship and the fixed muzzle follows its hull")
	raid = flight.ambient_status()
	_pose_for_rear_contact(flight, raid.position)
	game._update_display(0.0)
	await process_frame

	if _viewport.size.x < 1280:
		_expect(not game._hud._actions["dock"].is_visible_in_tree()
			and game._hud._actions["throttle_up"].is_visible_in_tree(),
			"Compact gunnery keeps manual thrust accessible while conflicting landing commands are hidden")
	_tap(game._hud._actions["aim_lock"])
	var trigger: Button = game._hud._actions["fire"]
	if not _expect(trigger.is_visible_in_tree() and _viewport.get_visible_rect().encloses(trigger.get_global_rect())
		and flight.combat_lock_id() == raid.id, "The compact fitted sight locks the real aft contact and exposes its trigger"):
		return
	var point := trigger.get_global_rect().get_center()
	_touch(point, true, 9)
	_expect(game._hud.fire_held() and flight.ambient_status().hull < raid.hull
		and _shot_sounds == ["laser_focus"] and flight.combat.heat == 0.0
		and game._hud._combat_weapon.text == "Нить · нагрев 40%",
		"An actual held press fires the aft gun, reporting its heat and sound")
	var hull_after: float = flight.ambient_status().hull
	_key(KEY_7)
	game._physics_process(Fixture.STEP)
	_touch(point, false, 9)
	_expect(not game._hud.fire_held() and game._held_fire_lock.is_empty()
		and not Camera.is_gun_view(game._camera_mode) and flight.ambient_status().hull == hull_after
		and _shot_sounds.size() == 1, "Exiting the aft view cancels a held trigger instead of transferring it to the nose gun")
	_expect(game._hud._actions["dock"].is_visible_in_tree(), "Leaving the fixed sight restores the selected port's docking action")


func _pose_for_rear_contact(flight: Flight, target: Vector3) -> void:
	flight.position = target + Vector3.FORWARD * 120.0
	flight.velocity = Vector3.ZERO
	flight.yaw = 0.0
	flight.pitch = 0.0
	flight.roll = 0.32


func _matches_fixed_muzzle(flight: Flight, pose: Transform3D) -> bool:
	var axes := flight.attitude()
	return (-pose.basis.z).is_equal_approx(axes.z) \
		and pose.origin.is_equal_approx(flight.position + axes * Ships.aft_muzzle_for(flight.ship.hull_id))


func _key(key: Key) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = key
		event.pressed = pressed
		_viewport.push_input(event)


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


func _drag(point: Vector2, relative: Vector2, finger: int) -> void:
	var event := InputEventScreenDrag.new()
	event.index = finger
	event.position = point
	event.relative = relative
	_viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append("%s — %s" % [_layout, message])
	return condition

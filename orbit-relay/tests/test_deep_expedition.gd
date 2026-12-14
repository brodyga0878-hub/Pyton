extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Expedition := preload("res://scripts/deep_expedition.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Startup := preload("res://voyage_start.tscn")

var _checks := 0
var _failures: Array[String] = []
var _viewport: SubViewport


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if _expect(not FileAccess.file_exists(Session.SAVE_PATH) and not FileAccess.file_exists(Session.BACKUP_PATH),
			"Use an isolated, empty user data directory"):
		await _test_start()
		_test_bridges()
	for failure: String in _failures:
		printerr(failure)
	print("Deep expedition: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_start() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(854, 480)
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	var game := Startup.instantiate()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var menu: CanvasLayer = game._voyages
	await process_frame
	await process_frame
	var screen := _viewport.get_visible_rect()
	for action: String in ["continue", "new", "new_solar", "new_deep", "recover", "import", "delete"]:
		var button: Button = menu._actions[action]
		_expect(screen.encloses(button.get_global_rect()) and button.size.y >= 44, "Visible touch target on compact phone: " + action)
	await _tap(menu._actions["new_deep"])
	_expect(menu._pending_action == "new_deep" and "Дальний поиск" in menu._prompt.text
		and not game._flight_active and not FileAccess.file_exists(Session.SAVE_PATH),
		"First run explains the two bridges without silently starting a flight")
	await _tap(menu._cancel)
	await _tap(menu._actions["new"])
	_expect(game._flight_active and game.flight.system_id == Catalog.HOME_SYSTEM and game.flight.docked >= 0,
		"The normal campaign still begins at home")
	game.flight.credits = 762
	game._handle_action("voyages")
	await _tap(menu._actions["new_deep"])
	_expect("автосохранение" in menu._prompt.text and menu._actions["new_solar"].disabled
		and screen.encloses(menu._accept.get_global_rect()), "Replacement warning and confirmation remain accessible")
	var previous := FileAccess.get_file_as_bytes(Session.SAVE_PATH)
	await _tap(menu._cancel)
	_expect(game.flight.credits == 762 and FileAccess.get_file_as_bytes(Session.SAVE_PATH) == previous
		and not FileAccess.file_exists(Session.BACKUP_PATH), "Cancellation preserves both the live pilot and disk state")
	await _tap(menu._actions["new_deep"])
	await _tap(menu._accept)
	var prior := Flight.new()
	_expect(prior.restore(Session.load_single_state(Session.BACKUP_PATH)) and prior.credits == 762
		and prior.system_id == Catalog.HOME_SYSTEM, "Starting the expedition backs up unsaved progress")
	var pilot: Flight = game.flight
	var cold := Flight.new()
	_expect(game._flight_active and not menu.is_open() and game._hud._input_enabled and pilot.docked < 0
		and cold.restore(Session.load_single_state(Session.SAVE_PATH)) and cold.system_id == pilot.system_id
		and Catalog.sector_coordinates(cold.system_id) == Expedition.START_SECTOR and cold.target == Catalog.star_for(cold.system_id)
		and cold.position.is_equal_approx(pilot.position) and cold.known_systems() == pilot.known_systems(),
		"Confirmation switches to the actual cockpit and writes a playable, restorable flight")
	_expect(not cold.legacy_galaxy() and cold.system_known(cold.system_id) and cold.ship.hull_id == Ship.STARTER_HULL
		and cold.ship.hydrogen_scoop and cold.ship.jump_fuel == cold.ship.jump_capacity() and cold.ship.fuel == cold.ship.capacity()
		and cold.position.distance_to(cold.target_position(cold.target)) > Catalog.SCOOP_OUTER,
		"Fresh pilot starts outside the stellar exclusion zone with starter hardware and both tanks full")
	game._handle_action("voyages")
	await _tap(menu._actions["recover"])
	await _tap(menu._accept)
	_expect(game.flight.system_id == Catalog.HOME_SYSTEM and game.flight.credits == 762,
		"The outgoing commander can be recovered after testing the new start")
	_viewport.queue_free()
	await process_frame


func _test_bridges() -> void:
	var start := Expedition.create()
	var search := start.deep_scan_status()
	if not _expect(search.allowed and search.anchor == start.system_id and search.exits.size() == 2,
			"The expedition offers two verified bridge exits"):
		return
	var sectors := [Vector2i(33, 716), Vector2i(33, 719)]
	for destination: int in search.exits:
		var pilot := Expedition.create()
		var origin := pilot.system_id
		var cell := Catalog.sector_coordinates(destination)
		if not _expect(sectors.has(cell) and not pilot.system_known(destination)
				and not pilot.route_preview(destination).available, "No prior knowledge of bridge exit %s" % cell):
			continue
		sectors.erase(cell)
		if not _expect(pilot.scan_deep_space() and pilot.system_known(destination) and pilot.plan_route(destination)
				and pilot.jump_target == destination and pilot.jump_status(destination).ok, "Scan and plot %s" % cell):
			continue
		if not _expect(pilot.start_jump() and _advance(pilot, func() -> bool: return pilot.system_id == destination, 6.0),
				"Ordinary jump controls reach %s" % cell):
			continue
		var cold := Flight.new()
		if not _expect(cold.restore(pilot.snapshot()) and cold.plan_route(origin)
				and cold.jump_target == origin and not cold.jump_status(origin).ok
				and cold.ship.jump_fuel < cold.jump_tariff(destination, origin), "Resume at %s with a real fuel deficit" % cell):
			continue
		var star := Catalog.star_for(destination)
		if not _expect(cold.select_target(star), "Select the local star at %s" % cell):
			continue
		cold.set_autopilot(true)
		if not _expect(_advance(cold, func() -> bool: return not cold.autopilot, 160.0) and cold.scoop_action(),
				"Autopilot puts the ship into a safe scoop pass at %s" % cell):
			continue
		if not _expect(_advance(cold, func() -> bool: return cold.mining.cargo_amount("hydrogen") >= 8, 45.0),
				"Collect eight canisters for the return jump at %s" % cell):
			continue
		if cold.scooping:
			cold.scoop_action()
		_expect(cold.fuel_transfer("jump") and cold.ship.jump_fuel >= cold.jump_tariff(destination, origin),
			"Transfer the recovered hydrogen to the jump tank")
		var outward := (cold.position - cold.target_position(star)).normalized()
		cold.yaw = atan2(-outward.x, -outward.z)
		cold.pitch = asin(clampf(outward.y, -1.0, 1.0))
		cold.change_throttle(0.18)
		_expect(_advance(cold, func() -> bool: return cold.jump_status(origin).ok, 25.0)
			and cold.start_jump() and _advance(cold, func() -> bool: return cold.system_id == origin, 6.0)
			and cold.ship.hull == Ship.MAX_HULL and cold.ship.jump_fuel > 0.0,
			"Return from %s with fuel remaining and an intact hull" % cell)
	_expect(sectors.is_empty(), "Each advertised crossing is distinct")


func _advance(pilot: Flight, reached: Callable, seconds: float) -> bool:
	for frame in range(ceili(seconds / Fixture.STEP)):
		if reached.call():
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return reached.call()


func _tap(button: Button) -> void:
	await process_frame
	if not _expect(button.is_visible_in_tree() and not button.disabled, "Touchable control: " + button.text):
		return
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.position = point
		touch.pressed = pressed
		_viewport.push_input(touch, true)
	await process_frame


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

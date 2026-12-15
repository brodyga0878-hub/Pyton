extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Startup := preload("res://voyage_start.tscn")

var _checks := 0
var _failures: Array[String] = []
var _view: SubViewport


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if _expect(not FileAccess.file_exists(Session.SAVE_PATH) and not FileAccess.file_exists(Session.BACKUP_PATH),
			"Only use a clean, isolated data directory"):
		await _test_start()
		await _test_trade_and_launch()
		_test_diso_round_trip()
	for failure: String in _failures:
		printerr(failure)
	print("Lave voyage: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _open_start(size: Vector2i) -> Node:
	_view = SubViewport.new()
	_view.size = size
	_view.own_world_3d = true
	root.add_child(_view)
	var game := Startup.instantiate()
	_view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	await process_frame
	return game


func _test_start() -> void:
	var game := await _open_start(Vector2i(854, 480))
	var menu: CanvasLayer = game._voyages
	var screen := _view.get_visible_rect()
	for key in ["new_solar", "new_lave", "new_deep", "new", "recover", "import", "delete"]:
		var button: Button = menu._actions[key]
		_expect(screen.encloses(button.get_global_rect()) and button.size.y >= 44, "Compact touch area: " + key)
	_expect(not menu._actions.new_lave.get_global_rect().intersects(menu._actions.new_solar.get_global_rect()),
		"The Lave and Earth buttons are separate")
	await _tap(menu._actions.new_lave)
	_expect("Lave Station" in menu._prompt.text and not game._flight_active
		and not FileAccess.file_exists(Session.SAVE_PATH), "First visit explains the station before committing")
	await _tap(menu._cancel)
	await _tap(menu._actions.new)
	game.flight.credits = 802
	game._handle_action("voyages")
	var before := FileAccess.get_file_as_bytes(Session.SAVE_PATH)
	await _tap(menu._actions.new_lave)
	_expect("автосохранение" in menu._prompt.text and menu._actions.new_deep.disabled,
		"The previous flight is protected by confirmation")
	await _tap(menu._cancel)
	_expect(game.flight.credits == 802 and FileAccess.get_file_as_bytes(Session.SAVE_PATH) == before,
		"Cancellation leaves the previous pilot unchanged")
	await _tap(menu._actions.new_lave)
	await _tap(menu._accept)
	var station := Catalog.dos_target(Catalog.LAVE_SYSTEM, Lave.STATION_ROW)
	var pilot: Flight = game.flight
	_expect(game._flight_active and not menu.is_open() and pilot.system_id == Catalog.LAVE_SYSTEM
		and pilot.docked == station and pilot.station_services_available() and not pilot.legacy_galaxy()
		and pilot.target == station and pilot.system_known(pilot.system_id), "Start docked in the playable system")
	_expect(pilot.position.is_equal_approx(pilot.docking_position(station))
		and pilot.velocity.is_equal_approx(pilot.target_velocity(station))
		and is_equal_approx(pilot.roll, pilot.station_angle(station)), "The pilot shares the rotating station's pose")
	var previous := Flight.new()
	_expect(previous.restore(Session.load_single_state(Session.BACKUP_PATH)) and previous.credits == 802
		and previous.system_id == Catalog.HOME_SYSTEM, "Starting from Lave checkpoints the outgoing live pilot")
	game._handle_action("voyages")
	await _tap(menu._actions.recover)
	await _tap(menu._accept)
	_expect(game.flight.system_id == Catalog.HOME_SYSTEM and game.flight.credits == 802,
		"Recover restores the previous pilot")
	game._handle_action("voyages")
	await _tap(menu._actions.new_lave)
	await _tap(menu._accept)
	_view.queue_free()
	await process_frame


func _test_trade_and_launch() -> void:
	var game := await _open_start(Vector2i(1280, 720))
	await _tap(game._voyages._actions["continue"])
	var pilot: Flight = game.flight
	var station := Catalog.dos_target(Catalog.LAVE_SYSTEM, Lave.STATION_ROW)
	if not _expect(game._flight_active and pilot.docked == station and pilot.credits == Lave.STARTING_CREDITS
			and pilot.ship.fuel == 0.9 * pilot.ship.capacity() and pilot.ship.jump_fuel == 0.9 * pilot.ship.jump_capacity(),
			"Continue opens a fresh Lave pilot with the advertised credit and fuel balances"):
		_view.queue_free()
		await process_frame
		return
	await _tap(game._hud._actions.market)
	var quote := pilot.market_quote("ore", "buy", 1)
	if _expect(game._market.is_open() and quote.ok, "One unit of ore is affordable at the local exchange"):
		var stock := pilot.market.stock(station, "ore")
		var balance := pilot.credits
		await _tap(game._market._buy_button)
		_expect(pilot.mining.cargo_amount("ore") == 1 and pilot.market.stock(station, "ore") == stock - 1
			and pilot.credits == balance - int(quote.cost), "Buying updates this station's stock, credits and hold")
		var saved := Flight.new()
		_expect(saved.restore(Session.load_single_state(Session.SAVE_PATH)) and saved.docked == station
			and saved.mining.cargo_amount("ore") == 1 and saved.market.stock(station, "ore") == stock - 1,
			"The trade immediately survives a cold save and restore")
		await _tap(game._market._sell_button)
		_expect(pilot.mining.cargo_amount("ore") == 0 and pilot.market.stock(station, "ore") == stock,
			"Selling the same unit restores inventory")
	await _tap(game._market._close_button)
	await _tap(game._hud._actions.services)
	_expect(game._services.is_open() and game._services._station.text == pilot.target_name(station),
		"The service desk identifies the station")
	for action in ["refuel", "jump_refuel"]:
		var offer := pilot.service_offer(action)
		var before := pilot.credits
		await _tap(game._services._action_buttons[action])
		_expect(offer.allowed and offer.cost > 0 and pilot.credits == before - int(offer.cost),
			"Buying fuel charges exactly one displayed price for " + action)
	_expect(pilot.ship.fuel == pilot.ship.capacity() and pilot.ship.jump_fuel == pilot.ship.jump_capacity(),
		"Both circuits have been filled")
	await _tap(game._services._close_button)
	_expect(pilot.scan_galaxy() and pilot.known_systems().size() > 2, "A fresh pilot can locate nearby destinations")
	await _tap(game._hud._actions.dock)
	_expect(pilot.departure_status().active and not pilot.station_services_available(),
		"Clearance closes the desk while the hatch opens")
	var resumed := Flight.new()
	if _expect(resumed.restore(pilot.snapshot()) and resumed.departure_status().active and Fixture.await_departure(resumed),
			"A restored departure launches through the station gate"):
		_expect(resumed.select_target(station), "Select the same station for a return approach")
		resumed.set_autopilot(true)
		_expect(_fly_until_docked(resumed, station) and resumed.ship.hull == 100.0
			and resumed.station_services_available() and Flight.new().restore(resumed.snapshot()),
			"Autopilot returns to the moving station, services and intact hull included")
	_view.queue_free()
	await process_frame


func _test_diso_round_trip() -> void:
	var pilot := Lave.create()
	if not _expect(pilot != null and pilot.scan_galaxy(), "The pilot can discover systems from inside the dock"):
		return
	var diso := -1
	for id: int in pilot.known_systems():
		if Catalog.sector_reference(id).get("name") == "Diso":
			diso = id
			break
	if not _expect(diso >= 0 and pilot.market_trade("rations", "buy", 2),
			"The pilot can afford a small food shipment to Diso on the advertised budget"):
		return
	var start := pilot.credits
	for destination: int in [diso, Catalog.LAVE_SYSTEM]:
		var station := Catalog.dos_target(destination, 3)
		var historical := "Shifnalport" if destination == diso else "Lave Station"
		if not _expect(Catalog.site(station).get("dos_name") == historical and pilot.plan_jump(destination)
				and Fixture.depart(pilot), "Depart through the regular clearance queue for " + historical):
			return
		var fare := pilot.jump_tariff(pilot.system_id, destination)
		var fuel := pilot.ship.jump_fuel
		pilot.change_throttle(0.18)
		if not _expect(_advance(pilot, func() -> bool: return pilot.jump_status(destination).ok, 25.0)
				and pilot.start_jump() and _advance(pilot, func() -> bool: return pilot.system_id == destination, 7.0)
				and pilot.ship.jump_fuel == fuel - fare, "Clear the station and pay for a jump to " + historical):
			return
		if not _expect(pilot.select_target(station), "Select " + historical):
			return
		pilot.set_autopilot(true)
		if not _expect(_fly_until_docked(pilot, station) and pilot.ship.hull == 100.0,
				"Fly from the actual jump arrival point into " + historical):
			return
		if destination == diso:
			_expect(pilot.market_trade("rations", "sell", 2) and pilot.mining.cargo_amount("rations") == 0
				and pilot.credits > Lave.STARTING_CREDITS and start < Lave.STARTING_CREDITS,
				"The ship sells its two rations at the destination for a positive gross margin before fuel")
		var cold := Flight.new()
		if not _expect(cold.restore(pilot.snapshot()) and cold.credits == pilot.credits and cold.docked == station,
				"Reopen the trading flight at " + historical):
			return
		pilot = cold
	_expect(pilot.system_id == Catalog.LAVE_SYSTEM and pilot.ship.fuel > 0.0 and pilot.station_services_available(),
		"Ordinary controls can complete the round trip and reopen refueling at home")


func _fly_until_docked(pilot: Flight, station: int) -> bool:
	return _advance(pilot, func() -> bool: return not pilot.autopilot, 180.0) and pilot.docked == station


func _advance(pilot: Flight, done: Callable, seconds: float) -> bool:
	for frame in range(ceili(seconds / Fixture.STEP)):
		if done.call():
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return done.call()


func _tap(button: Button) -> void:
	await process_frame
	if not _expect(button.is_visible_in_tree() and not button.disabled
			and _view.get_visible_rect().has_point(button.get_global_rect().get_center()), "Accessible button: " + button.text):
		return
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 2
		touch.position = point
		touch.pressed = pressed
		_view.push_input(touch, true)
	await process_frame


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

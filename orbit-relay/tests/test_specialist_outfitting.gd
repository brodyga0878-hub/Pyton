extends SceneTree

const Atmosphere := preload("res://scripts/atmosphere.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Main := preload("res://scripts/main.gd")
const Services := preload("res://scripts/port_services.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const STVOR := 10
const TERRACE := Catalog.TERRACE_ID
const INSTRUMENT := "cloud_analyzer"

var _checks := 0
var _failures := 0


class OutfittingGame extends Main:
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_instrument()
	await _check_cabin_port_button()
	print("Specialist outfitting: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _check_instrument() -> void:
	var pilot := Flight.new()
	pilot.credits = Ship.CLOUD_ANALYZER_COST + 200
	if not _expect(not pilot.service_offer(INSTRUMENT).stock and not pilot.service_offer("passenger_cabin").stock
		and not pilot.service_action(INSTRUMENT) and not pilot.service_action("passenger_cabin")
		and not pilot.body_dossier(Catalog.GAS_GIANT_ID).has("cloud_scan"),
		"Generic services cannot sell either specialist module or substitute an unequipped cloud scan"):
		return
	if not _expect(_jump_to_stvor(pilot), "Reach the actual stocked port through a paid jump and autopilot docking"):
		return
	var game := _open_services(pilot)
	var viewport := game.get_viewport() as SubViewport
	await process_frame
	var station := game._services
	_tap(viewport, station._mining_toggle)
	await process_frame
	_tap(viewport, station._equipment_tabs[Services.EquipmentPage.NAVIGATION])
	await process_frame
	var button: Button = station._action_buttons[INSTRUMENT]
	var balance := pilot.credits
	var mass := pilot.ship.flight_mass(pilot.mining.ore_hold)
	if not _expect(button.is_visible_in_tree() and viewport.get_visible_rect().encloses(button.get_global_rect())
		and not button.disabled and button.text.contains(str(Ship.CLOUD_ANALYZER_COST)),
		"The normal service menu presents the stocked fitting at its actual price"):
		viewport.queue_free()
		return
	_tap(viewport, button)
	await process_frame
	_expect(pilot.ship.cloud_analyzer and pilot.credits == balance - Ship.CLOUD_ANALYZER_COST and button.disabled
		and button.text == "Установлено" and not pilot.service_action(INSTRUMENT)
		and is_equal_approx(pilot.ship.flight_mass(pilot.mining.ore_hold) - mass, Ship.CLOUD_ANALYZER_MASS),
		"Raw mobile touch installs the instrument once, adds its mass and debits the flight account")
	_hangar_transfer(pilot.snapshot())
	game._close_services()
	if not _expect(Fixture.depart(pilot) and pilot.select_target(TERRACE), "Take the installed instrument to a real atmosphere"):
		viewport.queue_free()
		return
	pilot.set_autopilot(true)
	if not _expect(_until(pilot, func() -> bool: return pilot.body_dossier(TERRACE).has("cloud_scan"), 160.0),
		"The spectrometer returns its three altitude samples within local instrument range"):
		viewport.queue_free()
		return
	pilot.set_autopilot(false)
	var spectrum: Dictionary = pilot.body_dossier(TERRACE).cloud_scan
	var layer := Atmosphere.profile(TERRACE)
	var height := float(layer.height)
	_expect(spectrum.density == [
			Atmosphere.density_at_altitude(TERRACE, height * 0.75), Atmosphere.density_at_altitude(TERRACE, height * 0.5),
			Atmosphere.density_at_altitude(TERRACE, height * 0.25)]
		and spectrum.density[0] < spectrum.density[1] and spectrum.density[1] < spectrum.density[2]
		and spectrum.boundary_low >= 0.0 and spectrum.boundary_high == height and not spectrum.hydrogen
		and not pilot.body_dossier(STVOR).has("cloud_scan"), "Use the atmosphere's own density and thermal references, and show nothing for vacuum")
	game._map.open_atlas(pilot, TERRACE)
	await process_frame
	_expect(game._map._survey_note.is_visible_in_tree() and game._map._survey_note.text.contains("Спектрометр")
		and game._map._survey_note.text.contains("Тепловой коридор"),
		"The ordinary dossier displays the instrument's actual measurements")
	var saved := pilot.snapshot()
	var cold := Flight.new()
	var stable: Variant = JSON.parse_string(JSON.stringify(saved, "", true, true))
	_expect(cold.restore(stable) and cold.ship.cloud_analyzer
		and cold.body_dossier(TERRACE).get("cloud_scan", {}) == spectrum, "Cold reload keeps the purchased instrument and reproduces its live readings")
	var previous := saved.duplicate(true)
	previous.schema = 72
	_expect(not cold.restore(previous), "A schema-72 state cannot claim the new installed instrument")
	previous.ship.erase("specialist_modules")
	_expect(cold.restore(previous) and not cold.ship.cloud_analyzer
		and not cold.body_dossier(TERRACE).has("cloud_scan"), "A real legacy-format ship still loads with no copied equipment")
	viewport.queue_free()
	await process_frame


func _hangar_transfer(state: Dictionary) -> void:
	var pilot := Flight.new()
	if not _expect(pilot.restore(state), "Prepare a separate yard visit from the real purchased module"):
		return
	pilot.credits = 10000
	var former := pilot.ship.hull_id
	var offers := pilot.shipyard_offers()
	var hull := ""
	for offer: Dictionary in offers:
		if offer.purchase_ok:
			hull = offer.id
			break
	if not _expect(not hull.is_empty() and pilot.shipyard_action("purchase", hull)
		and pilot.ship.hull_id == hull and pilot.ship.cloud_analyzer and pilot.shipyard_storage()[0].hull == former,
		"The existing yard keeps portable equipment on the active ship when parking its former hull"):
		return
	var cold := Flight.new()
	_expect(cold.restore(pilot.snapshot()) and cold.ship.cloud_analyzer
		and cold.shipyard_action("switch", str(cold.shipyard_storage()[0].id))
		and cold.ship.hull_id == former and cold.ship.cloud_analyzer,
		"Restoring a stored hull keeps the installed device exactly once through reload and reactivation")


func _check_cabin_port_button() -> void:
	var pilot := Flight.new()
	pilot.credits = Ship.PASSENGER_CABIN_COST + 50
	if not _expect(pilot.select_target(1) and Fixture.depart(pilot), "Travel to the passenger fitting station"):
		return
	pilot.set_autopilot(true)
	if not _expect(_until(pilot, func() -> bool: return pilot.docked == 1, 130.0), "Dock at the actual cabin outfitter"):
		return
	var game := _open_services(pilot, Vector2i(854, 480))
	var viewport := game.get_viewport() as SubViewport
	await process_frame
	_tap(viewport, game._services._mining_toggle)
	await process_frame
	_tap(viewport, game._services._equipment_tabs[Services.EquipmentPage.RIGS])
	await process_frame
	var button: Button = game._services._action_buttons["passenger_cabin"]
	var safe := viewport.get_visible_rect().grow_individual(-24.0, -20.0, -24.0, -20.0)
	_expect(button.is_visible_in_tree() and not button.disabled and safe.encloses(button.get_global_rect()),
		"The cabin service retains a visible, accessible button in landscape")
	_tap(viewport, button)
	await process_frame
	_expect(pilot.passenger_status().capacity == 4 and button.disabled, "A single touch installs the full-capacity cabin")
	viewport.queue_free()
	await process_frame


func _open_services(pilot: Flight, dimensions := Vector2i(1280, 720)) -> OutfittingGame:
	var viewport := SubViewport.new()
	viewport.size = dimensions
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := OutfittingGame.new()
	game.show_voyage_menu_on_launch = true
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.set_level(0)
	game._voyages.close()
	game._flight_active = true
	game.flight = pilot
	game._handle_action("services")
	return game


func _jump_to_stvor(pilot: Flight) -> bool:
	var reserve := pilot.ship.active_jump_fuel()
	if not (pilot.plan_jump(Catalog.VELAR_SYSTEM) and Fixture.depart(pilot)):
		return false
	pilot.change_throttle(0.18)
	if not (_until(pilot, func() -> bool: return pilot.jump_status(Catalog.VELAR_SYSTEM).ok, 35.0)
		and pilot.start_jump() and _until(pilot, func() -> bool: return pilot.system_id == Catalog.VELAR_SYSTEM, 6.0)
		and pilot.ship.active_jump_fuel() < reserve and pilot.select_target(STVOR)):
		return false
	pilot.set_autopilot(true)
	return _until(pilot, func() -> bool: return pilot.docked == STVOR, 115.0)


func _until(pilot: Flight, condition: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / Fixture.STEP)):
		if condition.call():
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return condition.call()


func _tap(viewport: SubViewport, button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 13
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(message)
	return condition

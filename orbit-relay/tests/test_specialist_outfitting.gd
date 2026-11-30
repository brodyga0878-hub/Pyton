extends SceneTree

const Atmosphere := preload("res://scripts/atmosphere.gd")
const Atlas := preload("res://scripts/cartography.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Main := preload("res://scripts/main.gd")
const Services := preload("res://scripts/port_services.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const STVOR := 10
const TERRACE := Catalog.TERRACE_ID
const INSTRUMENT := "cloud_analyzer"
const SCANNER := "survey_scanner"

var _checks := 0
var _failures := 0


class OutfittingGame extends Main:
	func _save(_keep_backup: bool = false) -> void:
		pass


class OccludedFlight extends Flight:
	func combat_line_clear(_start: Vector3, _finish: Vector3) -> bool:
		return false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_instrument()
	await _check_cabin_port_button()
	print("Specialist outfitting: %d checks, %d failures" % [_checks, _failures])
	quit(int(_failures > 0))


func _check_instrument() -> void:
	var pilot := Flight.new()
	pilot.credits = Ship.CLOUD_ANALYZER_COST + Ship.SURVEY_SCANNER_COST + 200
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
	var upgrade: Button = station._action_buttons[SCANNER]
	_expect(not upgrade.is_visible_in_tree() and not pilot.service_action(SCANNER),
		"The higher-tier scanner requires the base spectrometer at the stocked port")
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
	var base := pilot.snapshot()
	base.schema = 73
	_expect(Flight.new().restore(base), "The original spectrometer remains valid as schema 73")
	var scanner_balance := pilot.credits
	_expect(upgrade.is_visible_in_tree() and not upgrade.disabled and not button.is_visible_in_tree()
		and viewport.get_visible_rect().encloses(upgrade.get_global_rect()),
		"The scanner upgrade replaces the installed base offer within the same visible service row")
	_tap(viewport, upgrade)
	await process_frame
	_expect(pilot.ship.survey_scanner and pilot.credits == scanner_balance - Ship.SURVEY_SCANNER_COST
		and not pilot.service_action(SCANNER), "The same shop installs the real scanner upgrade once")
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
	game._map.close()
	_check_long_survey(pilot)
	viewport.queue_free()
	await process_frame


func _check_long_survey(pilot: Flight) -> void:
	var limit := float(pilot.body_dossier(TERRACE).scan_limit)
	pilot.set_autopilot(true)
	if not _expect(_until(pilot, func() -> bool: return float(pilot.body_dossier(TERRACE).range) <= limit + 30.0, 150.0),
		"Fly from the spectrometer range toward the edge of the scanner's shorter survey envelope"):
		return
	pilot.set_autopilot(false)
	for _frame in range(8 * 60):
		if pilot.body_dossier(TERRACE).can_scan:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, true)
	var scan := pilot.body_dossier(TERRACE)
	var prior := pilot.snapshot()
	prior.ship.specialist_modules.erase(SCANNER)
	prior.schema = 73
	var ordinary := Flight.new()
	if not _expect(scan.can_scan and float(scan.range) > limit - Atlas.SCANNER_EXTENSION
		and ordinary.restore(prior) and not ordinary.body_dossier(TERRACE).can_scan
		and not ordinary.survey_action(TERRACE),
		"The upgraded ship can measure the same real body and velocity beyond the standard scanner limit (%s, %.1f m, %.1f m/s)" % [
			scan.reason, scan.range, scan.relative_speed]):
		return
	var occluded := OccludedFlight.new()
	_expect(occluded.restore(pilot.snapshot()) and not occluded.survey_action(TERRACE)
		and occluded.body_dossier(TERRACE).reason.contains("заслонён"),
		"The additional range does not bypass an obstructed instrument path")
	var steady := pilot.velocity
	pilot.velocity = pilot.target_velocity(TERRACE) + Vector3.RIGHT * (Atlas.SCAN_SPEED_LIMIT + 3.0)
	_expect(not pilot.survey_action(TERRACE) and pilot.body_dossier(TERRACE).reason.contains("скорость"),
		"The additional range keeps the existing relative speed requirement")
	pilot.velocity = steady
	_expect(pilot.survey_action(TERRACE) and pilot.body_dossier(TERRACE).known and not pilot.survey_action(TERRACE),
		"A legitimate longer-range reading enters the real atlas once")
	var latest := pilot.snapshot()
	var cold := Flight.new()
	_expect(cold.restore(latest) and cold.ship.survey_scanner and cold.body_dossier(TERRACE).known,
		"Both the upgrade and its atlas entry survive a cold load")
	var older := latest.duplicate(true)
	older.schema = 73
	_expect(not cold.restore(older), "Schema 73 may restore the base spectrometer but cannot claim its upgrade")
	var forged := latest.duplicate(true)
	forged.ship.specialist_modules.erase(INSTRUMENT)
	_expect(not cold.restore(forged), "The advanced scan module cannot be restored without its base hardware")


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
	pilot.credits = Ship.PASSENGER_CABIN_COST + Ship.PREMIUM_CABIN_COST + 150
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
	var upgrade: Button = game._services._action_buttons["premium_cabin"]
	var safe := viewport.get_visible_rect().grow_individual(-24.0, -20.0, -24.0, -20.0)
	_expect(button.is_visible_in_tree() and not button.disabled and safe.encloses(button.get_global_rect()),
		"The cabin service retains a visible, accessible button in landscape")
	_expect(not pilot.service_action("premium_cabin") and pilot.passenger_board(true).is_empty(),
		"The ordinary cabin cannot accept a premium contract or skip to its upgrade")
	_tap(viewport, button)
	await process_frame
	_expect(pilot.passenger_status().capacity == 4 and button.disabled, "A single touch installs the full-capacity cabin")
	_expect(upgrade.is_visible_in_tree() and not upgrade.disabled and safe.encloses(upgrade.get_global_rect())
		and not button.is_visible_in_tree(), "The higher cabin tier stays in the compact 854×480 outfitting area")
	var balance := pilot.credits
	_tap(viewport, upgrade)
	await process_frame
	_expect(pilot.ship.premium_cabin and pilot.credits == balance - Ship.PREMIUM_CABIN_COST
		and pilot.passenger_status().capacity == 4, "The higher tier adds a voyage class through a single purchase")
	game._close_services()
	await _check_premium_voyage(game, safe)
	viewport.queue_free()
	await process_frame


func _check_premium_voyage(game: OutfittingGame, safe: Rect2) -> void:
	var pilot := game.flight
	var viewport := game.get_viewport() as SubViewport
	game._handle_action("market")
	await process_frame
	var market := game._market
	_tap(viewport, market._passenger_tab)
	await process_frame
	_expect(market._passenger_class.is_visible_in_tree() and safe.encloses(market._passenger_class.get_global_rect()),
		"The new class selector stays reachable on the actual narrow passenger board")
	_tap(viewport, market._passenger_class)
	await process_frame
	var options := pilot.passenger_board(true)
	if not _expect(options.size() == 1 and options[0].available and safe.encloses(market._passenger_offer_rows[0].accept.get_global_rect()),
		"The premium filter presents a real interstellar offer at its on-screen accept button"):
		return
	var quote := options[0]
	var destination := int(quote.destination)
	var regular := Flight.Passengers.offer(pilot.docked, destination)
	var balance := pilot.credits
	_tap(viewport, market._passenger_offer_rows[0].accept)
	await process_frame
	var booking := pilot.passenger_status()
	if not _expect(booking.premium and booking.seats == 3 and booking.fare == regular.fare + Flight.Passengers.PREMIUM_FARE
		and quote.duration < regular.duration and pilot.credits == balance + int(quote.advance)
		and not pilot.passenger_accept(destination, true), "The mobile offer reserves three places, a tighter deadline and an actual advance"):
		return
	var before := pilot.snapshot()
	var canceled := Flight.new()
	_expect(canceled.restore(before) and canceled.passenger_discharge() and canceled.credits == balance
		and not canceled.passenger_status().premium and not canceled.passenger_discharge(),
		"Canceling from the origin returns exactly the saved higher-class advance")
	var cold := Flight.new()
	if not _expect(cold.restore(before) and cold.passenger_status().premium
		and cold.passenger_status().deadline == booking.deadline and cold.passenger_status().fare == booking.fare,
		"Cold restart preserves the premium fare and same deadline"):
		return
	var forged := before.duplicate(true)
	forged.ship.specialist_modules.erase("premium_cabin")
	_expect(not Flight.new().restore(forged), "A premium manifest requires the installed premium cabin on reload")
	var legacy := before.duplicate(true)
	legacy.schema = 73
	_expect(not Flight.new().restore(legacy), "A legacy voyage cannot claim a premium booking")
	game._close_market()
	game.flight = cold
	var system := Catalog.system_of_site(destination)
	if not _expect(cold.passenger_follow() and _jump_and_dock(cold, system, destination)
		and not cold.passenger_status().overdue, "The better-paying class reaches the proper berth on time after a normal paid jump"):
		return
	game._handle_action("market")
	await process_frame
	_tap(viewport, market._passenger_tab)
	await process_frame
	_expect(safe.encloses(market._passenger_discharge_button.get_global_rect()), "The arriving premium manifest fits the narrow screen")
	_tap(viewport, market._passenger_discharge_button)
	_expect(cold.credits == balance + int(quote.fare) and cold.passenger_status().completed == 1
		and not cold.passenger_discharge(), "Actual port settlement pays exactly one full premium fare")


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
	return pilot.plan_jump(Catalog.VELAR_SYSTEM) and _jump_and_dock(pilot, Catalog.VELAR_SYSTEM, STVOR)


func _jump_and_dock(pilot: Flight, system: int, port: int) -> bool:
	var reserve := pilot.ship.active_jump_fuel()
	if not Fixture.depart(pilot):
		return false
	pilot.change_throttle(0.18)
	if not (_until(pilot, func() -> bool: return pilot.jump_status(system).ok, 35.0)
		and pilot.start_jump() and _until(pilot, func() -> bool: return pilot.system_id == system, 6.0)
		and pilot.ship.active_jump_fuel() < reserve and pilot.select_target(port)):
		return false
	pilot.set_autopilot(true)
	return _until(pilot, func() -> bool: return pilot.docked == port, 115.0)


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

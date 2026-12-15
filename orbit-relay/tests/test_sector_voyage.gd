extends SceneTree

const Atmosphere := preload("res://scripts/atmosphere.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Session := preload("res://scripts/session_io.gd")
const ShipSystems := preload("res://scripts/ship_systems.gd")
const StreamedGalaxy := preload("res://scripts/streamed_galaxy.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")

const SAVE_PATH := "user://streamed-sector-voyage.json"
const HOME := Catalog.HOME_SYSTEM
const STEP := Fixture.STEP

var _checks := 0
var _failures: Array[String] = []


class VoyageGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	await _test_voyage()
	await _test_binary_voyage()
	await _test_inhabited_voyage()
	await _test_flyby_voyage()
	await _test_streamed_giant_voyage()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH + ".previous"))
	for failure: String in _failures:
		printerr(failure)
	print("Streamed sector voyage: %d checks, %d failures" % [_checks, _failures.size()])
	await create_timer(0.15).timeout
	quit(0 if _failures.is_empty() else 1)


func _test_voyage() -> void:
	var flight := Flight.new()
	var candidates := Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true)
	var stop := -1
	var next := -1
	for candidate: int in candidates:
		if not Catalog.is_extended_system(candidate) or StreamedGalaxy.moon_index(candidate - Catalog.SYSTEM_COUNT) < 0 or not Catalog.ports_for(candidate).is_empty():
			continue
		var fare := flight.jump_tariff(HOME, candidate)
		if 2 * fare <= flight.ship.active_jump_fuel() + 5.0 or fare > flight.ship.active_jump_fuel():
			continue
		for successor: int in Catalog.generated_systems_near(candidate, Catalog.GENERATED_SCAN_RANGE, true):
			if Catalog.is_extended_system(successor) and successor not in candidates:
				stop = candidate
				next = successor
				break
		if stop >= 0:
			break
	if not _expect(stop >= 0 and next >= 0 and not flight.plan_jump(stop) and not flight.system_dossier(stop).known,
		"An uncharted streamed stop is hidden until the pilot scans its neighborhood"):
		return
	if not _expect(flight.scan_galaxy() and flight.system_known(stop) and not flight.system_known(next)
		and not flight.scan_galaxy() and flight.route_preview(stop).available and flight.plan_jump(stop),
		"Ordinary radio discovery reveals a streamed stop and allows a standard in-range route"):
		return
	if not _expect(Fixture.depart(flight) and _charge_jump(flight, stop, 0),
		"Depart from the starting station and pay for a real jump to the next sector"):
		return
	var spent := flight.ship.jump_fuel
	var transit := _save_and_restart(flight)
	if not _expect(transit != null and transit.jump_progress_status().is_transit and transit.jump_target == stop,
		"Cold restart keeps the paid phase and the streamed destination in a planned route"):
		return
	if not _expect(_advance(transit, func() -> bool: return transit.system_id == stop, 4.0)
		and transit.ship.jump_fuel == spent and transit.local_ports().is_empty() and transit.system_dossier(stop).known,
		"Arrival enters the generated system with the same fuel balance and no synthetic berth"):
		return
	if not _expect(transit.scan_galaxy() and transit.system_known(next) and transit.route_preview(next).available,
		"Radio discovery from this sector opens an adjacent unknown system without a global search"):
		return
	var before := transit.snapshot()
	var cold := _save_and_restart(transit)
	if not _expect(cold != null and cold.system_id == stop and cold.system_known(next)
		and cold.snapshot().cartography == before.cartography,
		"Cold restart preserves both scan epochs and every recorded neighboring address"):
		return
	var forged := before.duplicate(true)
	forged.schema = 55
	_expect(not Flight.new().restore(forged), "A legacy schema cannot forge a discovery in a streamed sector")
	forged = before.duplicate(true)
	var group: Array = forged.cartography.sector_systems[0][1]
	group.insert(1, group[0])
	_expect(not Flight.new().restore(forged), "A duplicate streamed address is rejected during restore")

	cold = await _visit_streamed_moon(cold)
	if cold == null:
		return
	var star := Catalog.star_for(stop)
	var return_fare := cold.ship.jump_tariff(Catalog.jump_cost(stop, HOME), cold.mining.ore_hold, cold.ship.jump_capacity())
	var needed := ceili((return_fare - cold.ship.jump_fuel) / 10.0)
	if not _expect(needed > 0 and _approach(cold, star) and cold.scoop_action()
		and _advance(cold, func() -> bool: return cold.mining.cargo_amount("hydrogen") >= needed, 38.0),
		"Collect enough hydrogen for a return leg in the uninhabited sector"):
		return
	if cold.scooping:
		cold.scoop_action()
	_expect(cold.fuel_transfer("jump") and cold.plan_jump(HOME) and _charge_jump(cold, HOME, star)
		and _advance(cold, func() -> bool: return cold.system_id == HOME, 4.0)
		and cold.system_known(next),
		"Return to the original galaxy with the refueled drive and streamed discoveries")


func _test_binary_voyage() -> void:
	var flight := Flight.new()
	var destination := -1
	for candidate: int in Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true):
		var reachable := flight.jump_tariff(HOME, candidate) <= flight.ship.active_jump_fuel()
		if reachable and Catalog.is_extended_system(candidate) and StreamedGalaxy.companion_index(candidate - Catalog.SYSTEM_COUNT) >= 0 and Catalog.stars_for(candidate).size() == 2 and Catalog.ports_for(candidate).is_empty():
			destination = candidate
			break
	if not _expect(destination >= 0 and not flight.system_known(destination) and not flight.plan_jump(destination),
		"A streamed binary is initially hidden but within radio and fuel range"):
		return
	if not _expect(flight.scan_galaxy() and flight.plan_jump(destination) and Fixture.depart(flight)
		and _charge_jump(flight, destination, 0)
		and _advance(flight, func() -> bool: return flight.system_id == destination, 4.0),
		"Scan and reach the streamed binary through the normal jump drive"):
		return

	var ordinal := destination - Catalog.SYSTEM_COUNT
	var first_site := Catalog.DESTINATION_COUNT + ordinal * StreamedGalaxy.SITES_PER_SYSTEM
	var stars := Catalog.stars_for(destination)
	var primary: int = stars[0]
	var secondary: int = stars[1]
	if not _expect(flight.local_targets() == [first_site, first_site + 1, first_site + 2, secondary]
		and primary == first_site and flight.target == primary and flight.local_ports().is_empty()
		and Catalog.is_streamed_companion(secondary)
		and secondary == Catalog.FIRST_STREAMED_COMPANION_SITE + StreamedGalaxy.companion_index(ordinal)
		and Catalog.system_of_site(secondary) == destination and Catalog.is_star(secondary),
		"The star, planet and asteroid retain their route IDs and the companion appends a new destination"):
		return
	var period := Orbit.period(secondary)
	var epoch := flight.orbit_time
	var anchor := flight.target_position(primary)
	var relative := flight.target_position(secondary) - anchor
	var quarter: Vector3 = Orbit.sample(secondary, epoch + period * 0.25).position
	var later: Vector3 = Orbit.sample(secondary, epoch + period).position
	_expect(period > 0.0 and Orbit.orbit_parent(secondary) == primary and Orbit.period(primary) == 0.0
		and anchor == Catalog.site(primary).center and quarter.distance_to(anchor + relative) > 100.0
		and later.distance_to(anchor + relative) < 0.01,
		"The companion completes a true moving orbit around the unchanged primary gate")

	var game := _game_for_flight(flight)
	var refueled := _scoop_at_companion(game, primary, secondary)
	game.get_viewport().queue_free()
	await process_frame
	if not refueled:
		return
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.system_id == destination and cold.target == secondary
		and cold.mining.cargo_amount("hydrogen") > 0 and cold.scoop_status().body == secondary,
		"Restore the companion route and collected fuel using the new stable stellar address"):
		return
	_expect(_approach(cold, primary) and cold.scoop_status().ok and cold.scoop_status().body == primary,
		"The original primary is still an independent reachable collection target (%s)" % cold.status_message)


func _scoop_at_companion(game: VoyageGame, primary: int, secondary: int) -> bool:
	var flight: Flight = game.flight
	var view := game._view
	if not _expect(view._stellar_views.has(primary) and view._stellar_views.has(secondary),
		"Normal flight loads both physical stars in the rendered system"):
		return false
	var primary_mesh: Node3D = view._stellar_views[primary]
	var secondary_mesh: Node3D = view._stellar_views[secondary]
	_expect(primary_mesh.position == flight.target_position(primary)
		and secondary_mesh.position == flight.target_position(secondary),
		"Both rendered stars align with their simulated positions at arrival")
	var secondary_arrival := secondary_mesh.position

	game._handle_action("map")
	var map := game._map
	if not _expect(map.is_open() and map._site_buttons.has(primary) and map._site_buttons.has(secondary)
		and map._chart.centers[primary] == primary_mesh.position and map._chart.centers[secondary] == secondary_arrival
		and map._chart.stellar_orbits.get(secondary, PackedVector3Array()).size() > 2,
		"The system map exposes both stars and the companion's analytic path"):
		return false
	map._site_buttons[secondary].pressed.emit()
	map._select_button.pressed.emit()
	if not _expect(flight.target == secondary, "Selecting the real map entry routes to the companion"):
		return false
	game._handle_action("autopilot")
	if not _expect(flight.autopilot and _advance(flight, func() -> bool: return not flight.autopilot, 170.0)
		and flight.scoop_status().ok and flight.scoop_status().body == secondary
		and flight.thermal_status().body == secondary and flight.ship.hull == 100.0,
		"Autopilot reaches the moving companion's safe collection shell (%s)" % flight.status_message):
		return false
	game._update_display(0.0)
	_expect(secondary_mesh.position.distance_to(secondary_arrival) > 1.0
		and secondary_mesh.position == flight.target_position(secondary)
		and primary_mesh.position == flight.target_position(primary),
		"The rendered companion follows orbital motion throughout the approach")
	_expect(flight.body_dossier(secondary).can_scan and flight.survey_action(secondary),
		"The companion can be surveyed from its autopilot arrival envelope")
	var recorded := flight.body_dossier(secondary)
	_expect(recorded.known and recorded.data.orbit_parent == primary and recorded.data.temperature_k == 3300.0,
		"The observation records the parent star and the generated red dwarf's temperature")
	game._handle_action("scoop")
	return _expect(flight.scoop_active_at(secondary)
		and _advance(flight, func() -> bool: return flight.mining.cargo_amount("hydrogen") > 0, 10.0)
		and flight.scoop_action(),
		"The actual flight command collects hydrogen from the companion via the standard scoop")


func _test_streamed_giant_voyage() -> void:
	var flight := Flight.new()
	var destination := -1
	for candidate: int in Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true):
		if Catalog.is_extended_system(candidate) and (candidate - Catalog.SYSTEM_COUNT) % 384 == 37 \
			and Catalog.gas_giant_for(candidate) >= 0 \
			and flight.jump_tariff(HOME, candidate) <= flight.ship.active_jump_fuel() \
			and Catalog.ports_for(candidate).all(func(id: int) -> bool: return id == Catalog.LUNAR_OUTPOST_PORT):
			destination = candidate
			break
	if not _expect(destination >= 0 and flight.ship.hydrogen_scoop and not flight.system_known(destination)
		and not flight.plan_jump(destination), "An uncharted streamed gas giant is within reach of the scoop-equipped starter ship"):
		return
	var fuel := flight.ship.active_jump_fuel()
	var fare := flight.jump_tariff(HOME, destination)
	if not _expect(fare > 0 and flight.scan_galaxy() and flight.plan_jump(destination) and Fixture.depart(flight)
		and _charge_jump(flight, destination, 0)
		and _advance(flight, func() -> bool: return flight.system_id == destination, 4.0)
		and flight.ship.active_jump_fuel() == fuel - fare,
		"Scan the neighborhood and pay the real jump fare to reach the streamed gas giant"):
		return
	var ordinal := destination - Catalog.SYSTEM_COUNT
	var primary := Catalog.star_for(destination)
	var primary_slot := Catalog.DESTINATION_COUNT + ordinal * StreamedGalaxy.SITES_PER_SYSTEM
	var moon := Catalog.FIRST_STREAMED_MOON_SITE + StreamedGalaxy.moon_index(ordinal)
	var giant := Catalog.gas_giant_for(destination)
	@warning_ignore("integer_division")
	var expected_giant := Catalog.FIRST_STREAMED_GAS_GIANT_SITE + (ordinal - 37) / 96
	@warning_ignore("integer_division")
	var ice_moon := Catalog.FIRST_STREAMED_GAS_MOON_SITE + (ordinal - 37) / 384
	var expected_targets := [primary, primary + 1, primary + 2, moon, giant, ice_moon]
	var rocky := int(Catalog.system(destination).get("rocky_gas_moon", -1))
	if rocky >= 0:
		if not _expect(Catalog.is_streamed_rocky_moon(rocky) and Catalog.system_of_site(rocky) == destination
			and Orbit.orbit_parent(rocky) == giant and Catalog.site(rocky).resource == "ore",
			"The additional rocky satellite has its own stable address and the same actual giant parent"):
			return
		expected_targets.append(rocky)
	if not _expect(ordinal % 96 == 37 and giant == expected_giant and Catalog.is_streamed_gas_giant(giant)
		and Catalog.is_gas_giant(giant) and not Catalog.is_mine_site(giant) and Catalog.system_of_site(giant) == destination
		and Catalog.is_streamed_gas_moon(ice_moon) and Catalog.system_of_site(ice_moon) == destination
		and flight.target == primary and primary == primary_slot and Catalog.gas_giants_for(destination) == [giant]
		and flight.local_ports().is_empty()
		and flight.local_targets() == expected_targets,
		"The ice satellite appends a new address without moving the existing moon, giant or jump gate"):
		return
	_test_added_body_migration(flight, primary, giant, 64)
	_test_added_body_migration(flight, primary, ice_moon, 65)
	# Both real approaches begin from the same paid arrival. The moon trip does
	# not change the fuel, cargo or timing under the independent giant check.
	var moon_flight := _save_and_restart(flight)
	if _expect(moon_flight != null and moon_flight.system_id == destination,
		"The paid arrival can be restored before choosing between the two approaches"):
		await _visit_gas_moon(moon_flight, giant, ice_moon)
	var game := _game_for_flight(flight)
	await _collect_and_leave_giant(game, primary, giant)
	game.get_viewport().queue_free()
	await process_frame


func _test_added_body_migration(flight: Flight, primary: int, body: int, previous_schema: int) -> void:
	var previous := flight.snapshot()
	previous.schema = previous_schema
	var old_reference := primary + 1
	previous.frame.choice = old_reference
	previous.frame.auto_site = -1
	var safe := Flight.new()
	if not _expect(safe.restore(previous) and safe.target == primary and safe.frame.choice == old_reference
		and safe.orbit_time == flight.orbit_time and safe.position.is_equal_approx(flight.position)
		and safe.velocity.is_equal_approx(flight.velocity),
		"Schema %d preserves a clear old flight position, target and manual reference" % previous_schema):
		return
	var baseline := safe.snapshot()
	var forged_target := previous.duplicate(true)
	forged_target.target = body
	_expect(not safe.restore(forged_target) and safe.snapshot() == baseline,
		"Schema %d cannot claim a target that did not exist in that version" % previous_schema)
	var moving := Orbit.sample(body, flight.orbit_time)
	var center: Vector3 = moving.position
	previous.position = [center.x, center.y, center.z]
	previous.velocity = [17.0, -8.0, 2.0]
	var forbidden := previous.duplicate(true)
	forbidden.schema = Flight.SAVE_SCHEMA
	_expect(not safe.restore(forbidden) and safe.snapshot() == baseline,
		"A current save inside «%s» is rejected without replacing the valid flight" % Catalog.site(body).name)
	var gate_offset := Terrain.spin_basis(body, flight.orbit_time).z * float(Catalog.site(body).gate_offset)
	var gate := center + gate_offset
	var drift: Vector3 = moving.velocity + Terrain.spin_velocity(body, gate_offset)
	_expect(safe.restore(previous) and safe.position.is_equal_approx(gate)
		and safe.velocity.is_equal_approx(drift) and not safe.atmosphere_status().inside and not safe._blocked(safe.position)
		and safe.target == primary and safe.frame.choice == old_reference and safe.orbit_time == flight.orbit_time,
		"Only an old flight overlapping «%s» moves to its clear gate and inherits that gate's velocity" % Catalog.site(body).name)


func _visit_gas_moon(flight: Flight, giant: int, moon: int) -> void:
	var site := Catalog.site(moon)
	var epoch := flight.orbit_time
	var period := Orbit.period(moon)
	var near := flight.target_position(moon) - flight.target_position(giant)
	var later: Vector3 = Orbit.sample(moon, epoch + period).position - Orbit.sample(giant, epoch + period).position
	var quarter: Vector3 = Orbit.sample(moon, epoch + period * 0.25).position - Orbit.sample(giant, epoch + period * 0.25).position
	if not _expect(site.name == "Вэрирас E0A26 II-а" and site.kind == "moon" and site.resource == "ice"
		and Catalog.is_mine_site(moon) and Catalog.mines_for(flight.system_id).has(moon)
		and flight.mining.reserve_at(moon) >= Rig.BATCH and Orbit.orbit_parent(moon) == giant
		and period > 0.0 and near.distance_to(later) < 0.01 and quarter.distance_to(near) > 100.0,
		"A landable ice moon follows a closed orbit relative to its moving gas giant"):
		return
	var game := _game_for_flight(flight)
	_expect(game._view._gas_giant_id == giant and game._view._surface_views.has(moon)
		and game._view._surface_views[moon].position == flight.target_position(moon),
		"The regular flight view displays the ice moon in the same scene as its gas parent")
	var departed := await _land_mine_and_depart(game, moon, giant)
	if departed != null:
		var outward := departed.target_position(moon).direction_to(departed.position)
		var surface_drift := departed.surface_velocity(moon, departed.position)
		_expect((departed.velocity - surface_drift).dot(outward) > 5.0 and departed.ship.hull == 100.0
			and departed.mining.cargo_amount("ice") == Rig.BATCH and departed.body_dossier(moon).data.orbit_parent == giant,
			"The real lift separates from the moving moon with the mined ice and saved observation aboard")
	game.get_viewport().queue_free()
	await process_frame


func _collect_and_leave_giant(game: VoyageGame, primary: int, giant: int) -> void:
	var flight: Flight = game.flight
	var layer := Atmosphere.profile(giant)
	var at_arrival := flight.target_position(giant)
	var period := Orbit.period(giant)
	var planet: Node3D = game._view._backdrop_planet
	if not _expect(is_instance_valid(planet) and game._view._gas_giant_id == giant and planet.position == at_arrival
		and period > 0.0 and Orbit.orbit_parent(giant) == primary and float(layer.get("height", 0.0)) > Flight.GAS_SCOOP_MAX_ALTITUDE
		and flight.target_position(giant).distance_to(Orbit.sample(giant, flight.orbit_time + period * 0.25).position) > 100.0,
		"The normal renderer uses the physical planet, orbit and atmospheric shell from the streamed catalog"):
		return
	game._handle_action("map")
	var map := game._map
	if not _expect(map.is_open() and map._site_buttons.has(giant) and map._chart.centers.get(giant) == at_arrival,
		"The system chart lists the giant at its current orbital location"):
		return
	map._site_buttons[giant].pressed.emit()
	_expect(map._chart.orbit.size() > 2 and Catalog.site(primary).name in map._chart.orbit_caption,
		"Selecting the gas giant draws its analytic orbital path around the primary")
	map._select_button.pressed.emit()
	if not _expect(flight.target == giant and not map.is_open() and not flight.scoop_status().ok,
		"Apply the map course and keep intake closed while still outside the collection band"):
		return
	game._handle_action("autopilot")
	var observed_entry := false
	var peak_heat := 0.0
	for _frame in range(ceili(190.0 / STEP)):
		if not flight.autopilot:
			break
		flight.update(STEP, Vector2.ZERO, 0.0, false, false)
		observed_entry = observed_entry or flight.status_event == "atmosphere_enter"
		peak_heat = maxf(peak_heat, flight.entry_heat)
	var scoop := flight.scoop_status()
	var entry := flight.atmosphere_status()
	if not _expect(not flight.autopilot and flight.status_event == "gas_arrival" and observed_entry
		and scoop.ok and scoop.kind == "gas" and scoop.body == giant
		and entry.inside and entry.site == giant and float(entry.density) > 0.0
		and scoop.altitude >= Flight.GAS_SCOOP_MIN_ALTITUDE and scoop.altitude <= Flight.GAS_SCOOP_MAX_ALTITUDE
		and scoop.relative_speed <= Flight.GAS_SCOOP_SPEED and flight.star_heat == 0.0
		and peak_heat < Flight.HEAT_SCOOP_LIMIT and flight.ship.hull == 100.0,
		"Autopilot follows the moving world into its safe upper atmospheric band (%s, %.1f m, %.1f m/s)" % [
			flight.status_message, float(scoop.altitude), float(scoop.relative_speed)]):
		return
	_expect(not flight.dock_action() and not flight.landed and flight.docked < 0,
		"The gas giant permits atmospheric flight and offers no surface landing")
	game._update_display(0.0)
	_expect(planet.position.distance_to(at_arrival) > 1.0 and planet.position == flight.target_position(giant)
		and game._hud._entry_readout.is_visible_in_tree() and Catalog.site(giant).name in game._hud._entry_readout.text,
		"The moving rendered giant and atmospheric readout both follow the real target")
	game._handle_action("map")
	map._survey_button.pressed.emit()
	map._scan_button.pressed.emit()
	var body := flight.body_dossier(giant)
	_expect(body.known and body.data.orbit_parent == primary and body.data.scoop_kind == "gas"
		and body.data.atmosphere_height == layer.height and body.data.atmosphere_density == layer.density,
		"The normal chart scan records the gas giant's parent and measured atmosphere")
	game._close_map()
	var jump_reserve := flight.ship.active_jump_fuel()
	var needed := ceili((flight.ship.jump_tariff(Catalog.jump_cost(flight.system_id, HOME), 0,
		flight.ship.active_jump_capacity()) - jump_reserve) / ShipSystems.HYDROGEN_UNITS_PER_CANISTER)
	game._update_display(0.0)
	await process_frame
	var intake: Button = game._hud._actions["scoop"]
	if not _expect(intake.is_visible_in_tree() and not intake.disabled,
		"The touch scoop control is available inside the generated shell"):
		return
	_tap_flight_button(game, intake)
	if not _expect(needed > 0 and flight.scoop_active_at(giant)
		and _advance(flight, func() -> bool: return flight.mining.cargo_amount(Economy.HYDROGEN) >= needed, 16.0)
		and flight.scoop_active_at(giant) and flight.ship.active_jump_fuel() == jump_reserve,
		"Collect enough canisters for the return jump while the reserve remains unchanged"):
		return
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.target == giant and not cold.scooping and cold.body_dossier(giant).known
		and cold.scoop_status().ok and cold.scoop_status().body == giant and is_equal_approx(cold.entry_heat, flight.entry_heat)
		and cold.mining.cargo_amount(Economy.HYDROGEN) == needed and cold.ship.active_jump_fuel() == jump_reserve,
		"Cold reload keeps the moving target, atmospheric data and stored canisters while it closes the scoop"):
		return
	await _transfer_and_depart_giant(game, cold, giant)


func _transfer_and_depart_giant(game: VoyageGame, flight: Flight, giant: int) -> void:
	game.flight = flight
	game._update_display(0.0)
	var before := flight.ship.active_jump_fuel()
	var cargo := flight.mining.cargo_amount(Economy.HYDROGEN)
	var outlet := flight.fuel_transfer_offer("jump")
	game._handle_action("fuel")
	var services := game._services
	await process_frame
	var transfer: Button = services._transfer_buttons["jump"]
	if not _expect(services.is_open() and outlet.ok and transfer.is_visible_in_tree() and not transfer.disabled,
		"The standard fuel panel allows transfer from stored giant hydrogen"):
		return
	_tap_flight_button(game, transfer)
	if not _expect(flight.ship.active_jump_fuel() == before + float(outlet.added)
		and flight.mining.cargo_amount(Economy.HYDROGEN) == cargo - int(outlet.canisters),
		"Touch transfer fills the jump tank from the collected cargo exactly once"):
		return
	game._close_services()
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.target == giant and cold.ship.active_jump_fuel() == flight.ship.active_jump_fuel()
		and cold.mining.cargo_amount(Economy.HYDROGEN) == flight.mining.cargo_amount(Economy.HYDROGEN),
		"The refilled reserve and remaining cargo survive a second disk restart"):
		return
	var fare := cold.jump_tariff(cold.system_id, HOME)
	var fuel := cold.ship.active_jump_fuel()
	if not _expect(fare > 0 and fuel >= fare and cold.plan_jump(HOME) and not cold.jump_status(HOME).ok
		and cold.atmosphere_status().inside, "A funded jump remains unavailable while the ship is in the giant's atmosphere"):
		return
	_expect(_charge_jump(cold, HOME, giant) and not cold.atmosphere_status().inside
		and _advance(cold, func() -> bool: return cold.system_id == HOME, 4.0)
		and cold.ship.active_jump_fuel() == fuel - fare and cold.ship.hull == 100.0 and cold.body_dossier(giant).known,
		"Leave the real atmospheric shell, pay for the safe return jump and retain the gas giant observation (%s)" % cold.status_message)


func _test_inhabited_voyage() -> void:
	var flight := Flight.new()
	var destination := -1
	for candidate: int in Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true):
		var reachable := flight.jump_tariff(HOME, candidate) <= flight.ship.active_jump_fuel()
		if reachable and Catalog.is_extended_system(candidate) and Catalog.ports_for(candidate).any(Catalog.is_streamed_port):
			destination = candidate
			break
	if not _expect(destination >= 0 and not flight.system_known(destination) and not flight.plan_jump(destination),
		"An inhabited streamed system still requires a radio discovery before a jump"):
		return
	flight.credits = 1000
	var free_fuel := flight.ship.active_jump_fuel()
	var fare := flight.jump_tariff(HOME, destination)
	if not _expect(flight.scan_galaxy() and flight.plan_jump(destination) and Fixture.depart(flight)
		and _charge_jump(flight, destination, 0)
		and _advance(flight, func() -> bool: return flight.system_id == destination, 4.0)
		and flight.ship.active_jump_fuel() == free_fuel - fare,
		"Ordinary route, launch and paid jump reach the inhabited system"):
		return
	var ports := flight.local_ports()
	if not _expect(ports.size() >= 2 and ports.slice(0, 2) == Catalog.freight_pair(destination) and flight.target == Catalog.star_for(destination) and flight.docked == -1,
		"Arrival preserves the existing stellar gate and finds both original terminals plus any additional ports"):
		return
	var port: int = ports[0]
	var surface_port: int = ports[1]
	var previous_slot := Catalog.DESTINATION_COUNT + (destination - Catalog.SYSTEM_COUNT) * StreamedGalaxy.SITES_PER_SYSTEM
	if not _expect(Catalog.is_streamed_port(port) and Catalog.system_of_site(port) == destination
		and port >= Catalog.FIRST_STREAMED_PORT_SITE
		and Catalog.site(port).spin != 0.0 and flight.station_operational(port)
		and Catalog.is_streamed_surface_port(surface_port)
		and flight.local_targets().slice(0, 5) == [previous_slot, previous_slot + 1, previous_slot + 2, port, surface_port]
		and flight.system_dossier(destination).ports == ports,
		"The orbital port retains its address and both ports appear in the dossier"):
		return
	var game := _game_for_flight(flight)
	if _dock_at_streamed_port(game, port):
		var commodity := _trade_at_streamed_port(game, port)
		if not commodity.is_empty():
			_board_streamed_passengers(game, port)
			await _reload_and_leave_streamed_port(game, port, commodity)
	game.get_viewport().queue_free()
	await process_frame


func _dock_at_streamed_port(game: VoyageGame, port: int) -> bool:
	var flight: Flight = game.flight
	var view := game._view
	if not _expect(view._stations.has(port) and view._stations[port].visible and view._dock_hatches.has(port),
		"The normal flight scene renders the station and its working hatch"):
		return false
	game._handle_action("map")
	var map := game._map
	if not _expect(map.is_open() and map._site_buttons.has(port)
		and map._chart.centers.get(port, Vector3.INF) == flight.target_position(port),
		"The map lists a physical station at its orbital coordinates"):
		return false
	map._site_buttons[port].pressed.emit()
	map._select_button.pressed.emit()
	if not _expect(flight.target == port and not map.is_open(), "Apply the selected port from the actual chart"):
		return false
	game._handle_action("autopilot")
	var queued := false
	var opened := false
	for _frame in range(ceili(180.0 / STEP)):
		if not flight.autopilot:
			break
		var access := flight.dock_access_status(port)
		queued = queued or access.phase == "queued"
		opened = opened or access.ready
		flight.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(queued and opened and flight.docked == port and flight.ship.hull == 100.0,
		"Autopilot queues for passage and docks intact through the open rotating hatch (%s)" % flight.status_message):
		return false
	var angle := flight.station_angle(port)
	flight.update(0.25, Vector2.ZERO, 0.0, false, false)
	game._update_display(0.0)
	return _expect(absf(angle_difference(angle, flight.station_angle(port))) > 0.005
		and absf(flight.roll_error(port)) < 0.02 and flight.station_services_available()
		and flight.position.is_equal_approx(flight.docking_position(port))
		and flight.velocity.is_equal_approx(flight.target_velocity(port)),
		"The docked ship shares the moving berth's position and velocity and follows the ring's rotation")


func _trade_at_streamed_port(game: VoyageGame, port: int) -> String:
	var flight: Flight = game.flight
	var commodity := ""
	var buy := {}
	for good: String in Economy.GOODS:
		var quote := flight.market_quote(good, "buy", 2)
		if quote.ok and quote.cost > 0:
			commodity = good
			buy = quote
			break
	game._handle_action("market")
	var market := game._market
	if not _expect(not commodity.is_empty() and market.is_open() and market._goods_buttons.has(commodity),
		"The streamed port opens its own stock-backed market"):
		return ""
	var stock := flight.market.stock(port, commodity)
	var home_stock := flight.market.stock(0, commodity)
	var credits := flight.credits
	@warning_ignore("integer_division")
	var group := Economy.GOODS.find(commodity) / Economy.GROUP_SIZE
	for _index in range(group):
		market._next_group.pressed.emit()
	market._goods_buttons[commodity].pressed.emit()
	market._plus_button.pressed.emit()
	market._buy_button.pressed.emit()
	if not _expect(flight.credits == credits - buy.cost and flight.mining.cargo_amount(commodity) == 2
		and flight.market.stock(port, commodity) == stock - 2,
		"Buy two units through the exchange at the quoted price and debit local stock"):
		return ""
	var sale := flight.market_quote(commodity, "sell", 1)
	market._minus_button.pressed.emit()
	market._sell_button.pressed.emit()
	if not _expect(sale.ok and flight.credits == credits - buy.cost + sale.cost
		and flight.mining.cargo_amount(commodity) == 1 and flight.market.stock(port, commodity) == stock - 1
		and flight.market.stock(0, commodity) == home_stock,
		"Sell one unit back to the remote stock while the home-market inventory remains separate"):
		return ""
	game._close_market()
	var before := flight.ship.active_jump_fuel()
	var refuel := flight.service_offer("jump_refuel")
	var payment := flight.credits
	game._handle_action("services")
	if not _expect(refuel.allowed and refuel.cost > 0 and game._services.is_open(),
		"The streamed berth quotes normal paid jump refueling"):
		return ""
	game._services._action_buttons["jump_refuel"].pressed.emit()
	game._close_services()
	return commodity if _expect(flight.ship.active_jump_fuel() > before and flight.credits == payment - refuel.cost,
		"Pay for jump fuel through the actual port service") else ""


func _board_streamed_passengers(game: VoyageGame, port: int) -> void:
	var flight: Flight = game.flight
	game._handle_action("market")
	game._market._passenger_tab.pressed.emit()
	for row: Dictionary in game._market._passenger_offer_rows:
		if not row.card.visible or row.accept.disabled:
			continue
		var destination: int = row.destination
		if Catalog.system_of_site(destination) == flight.system_id:
			continue
		row.accept.pressed.emit()
		var booked := flight.passenger_status()
		_expect(booked.active and booked.origin == port and booked.destination == destination
			and Catalog.system_of_site(destination) != flight.system_id,
			"The staffed streamed port accepts a real interstellar passenger ticket")
		game._close_market()
		return
	_expect(false, "The streamed port lists an enabled interstellar passenger offer")
	game._close_market()


func _reload_and_leave_streamed_port(game: VoyageGame, port: int, commodity: String) -> void:
	var flight: Flight = game.flight
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.docked == port and cold.system_id == flight.system_id
		and cold.station_services_available() and cold.credits == flight.credits
		and cold.mining.cargo_amount(commodity) == 1 and cold.market.stock(port, commodity) == flight.market.stock(port, commodity)
		and is_equal_approx(cold.ship.active_jump_fuel(), flight.ship.active_jump_fuel()),
		"Cold load retains streamed berth, inventory, credits and refueled drive"):
		return
	var ticket := flight.passenger_status()
	if ticket.active:
		var reloaded_ticket := cold.passenger_status()
		_expect(reloaded_ticket.active and reloaded_ticket.origin == port
			and reloaded_ticket.destination == ticket.destination and reloaded_ticket.seats == ticket.seats,
			"Cold load preserves the passenger booking originating from the streamed address")
	game.flight = cold
	game._update_display(0.0)
	await process_frame
	var launch: Button = game._hud._actions["dock"]
	if not _expect(launch.is_visible_in_tree() and not launch.disabled,
		"The reloaded orbital berth exposes the standard touch departure button"):
		return
	_tap_flight_button(game, launch)
	var opening := func() -> bool:
		var state := cold.departure_status()
		return state.phase == "opening" and state.progress >= 0.35
	if not _expect(cold.departure_status().active and _advance(cold, opening, 12.0),
		"The normal touch request waits for clearance and opens the hatch"):
		return
	var resumed := _save_and_restart(cold)
	if not _expect(resumed != null and resumed.docked == port and resumed.departure_status().phase == "opening"
		and is_equal_approx(resumed.departure_status().progress, cold.departure_status().progress),
		"A second cold load keeps the opening hatch and its live departure slot"):
		return
	_expect(Fixture.await_departure(resumed) and resumed.system_id == flight.system_id
		and resumed.ship.hull == 100.0 and resumed.mining.cargo_amount(commodity) == 1,
		"The restored opening hatch releases the same ship, cargo and intact hull")


func _test_flyby_voyage() -> void:
	var system := -1
	for candidate: int in Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true):
		if Catalog.is_extended_system(candidate) and Catalog.flyby_for(candidate, 0.0) >= 0:
			system = candidate
			break
	if not _expect(system >= 0, "A nearby inhabited system schedules an asteroid passage"):
		return
	var body := Catalog.flyby_for(system, 10800.0)
	var opening := Catalog.flyby_open_time(body)
	var closing := Catalog.flyby_close_time(body)
	if not _expect(body >= Catalog.FIRST_FLYBY_SITE and Catalog.is_flyby(body)
		and not Catalog.flyby_open(body, opening - STEP) and Catalog.flyby_open(body, opening)
		and not Catalog.flyby_open(body, closing),
		"A new passage has its own stable address, opening and closing boundary"):
		return
	var flight := _flyby_approach_checkpoint(system, body, opening - 2.0 * STEP)
	if not _expect(flight != null and flight.local_flyby() == -1 and not flight.local_targets().has(body)
		and not flight.select_target(body),
		"A cold checkpoint during the blind portion cannot select the approaching asteroid"):
		return
	var game := _game_for_flight(flight)
	if _land_at_flyby(game, body):
		await _mine_and_leave_flyby(game, body, closing)
	game.get_viewport().queue_free()
	await process_frame


func _flyby_approach_checkpoint(system: int, body: int, epoch: float) -> Flight:
	var pilot := Flight.new()
	pilot.credits = 1800
	var supplied := pilot.service_action("surface_processor") and pilot.mining.insert_cargo("ice", 2) and pilot.mining.insert_cargo("grain", 1)
	if not supplied or not Fixture.launch(pilot):
		return null
	pilot.cartography.mark_discovered(system, 0.0)
	pilot.system_id = system
	pilot.target = Catalog.star_for(system)
	pilot.orbit_time = epoch
	pilot.elapsed = epoch
	pilot.freight.reset(epoch)
	var state := Orbit.sample(body, epoch)
	var outward := Terrain.spin_basis(body, epoch).z
	pilot.position = state.position + outward * (float(Catalog.site(body).radius) + 115.0)
	pilot.velocity = state.velocity
	pilot.yaw = atan2(outward.x, outward.z)
	pilot.pitch = -asin(outward.y)
	pilot.roll = 0.0
	var before := pilot.snapshot()
	before.schema = 60
	before.erase("flyby_site")
	var flight := Flight.new()
	return flight if flight.restore(before) else null


func _land_at_flyby(game: VoyageGame, body: int) -> bool:
	var flight: Flight = game.flight
	var view := game._view
	_expect(not view._surface_views.has(body) and not flight._blocked(flight.target_position(body)),
		"The blind passage contributes neither a render node nor an obstacle")
	if not _expect(_advance(flight, func() -> bool: return flight.local_flyby() == body, 0.3)
		and flight.local_targets().has(body), "The actual flight clock opens the local asteroid contact"):
		return false
	game._update_display(0.0)
	_expect(view._surface_views.has(body) and view._surface_views[body].position == flight.target_position(body),
		"The new physical asteroid is rendered without swapping systems")
	_expect(flight._obstacle_at(flight.target_position(body)) == body,
		"The tracked asteroid participates in the ordinary terrain collision query")
	game._handle_action("map")
	var map := game._map
	if not _expect(map.is_open() and map._site_buttons.has(body) and map._chart.centers.has(body),
		"The asteroid appears on the live map with a normal selectable route"):
		return false
	map._site_buttons[body].pressed.emit()
	map._select_button.pressed.emit()
	game._handle_action("autopilot")
	return _expect(flight.target == body and flight.autopilot
		and _advance(flight, func() -> bool: return flight.landed_site == body, 100.0)
		and flight.ship.hull == 100.0,
		"The autopilot actually lands on the moving asteroid without hull damage (%s)" % flight.status_message)


func _mine_and_leave_flyby(game: VoyageGame, body: int, closing: float) -> void:
	var flight: Flight = game.flight
	var resource := str(Catalog.site(body).resource)
	var reserve := flight.mining.reserve_at(body)
	var initial_cargo := flight.mining.cargo_amount(resource)
	_expect(not flight.leave_remote_rig() and flight.processor_status().installed
		and not flight.processor_action("processor_deploy"),
		"The timed asteroid accepts the onboard drill but not unattended tools")
	var before_close := closing - 1.0
	if not _expect(flight.wait_on_calendar(before_close), "Wait on the asteroid before the passage closes"):
		return
	var wait := (before_close - flight.orbit_time) / float(flight.time_scale) + 1.0
	flight.update(wait, Vector2.ZERO, 0.0, false, false)
	if not _expect(is_equal_approx(flight.orbit_time, before_close) and flight.landed_site == body,
		"Fast calendar wait reaches the closing boundary without displacing the grounded ship"):
		return
	game._update_display(0.0)
	game._handle_action("mine")
	flight.update(Rig.DEPLOY_SECONDS + 0.2, Vector2.ZERO, 0.0, false, false)
	if not _expect(flight.orbit_time >= closing and flight.mining.phase == Rig.DRILLING
		and flight.local_flyby() == body and flight.flyby_status(body).receding,
		"The same object remains physical past the nominal close while its drill is attached"):
		return
	var loaded := _save_and_restart(flight)
	if not _expect(loaded != null and loaded.local_flyby() == body and loaded.landed_site == body
		and loaded.mining.phase == Rig.DRILLING and loaded.mining.reserve_at(body) == reserve
		and loaded.position.is_equal_approx(flight.position) and loaded.velocity.is_equal_approx(flight.velocity),
		"Cold restore keeps the late pose, receding asteroid identity and active onboard drilling"):
		return
	game.flight = loaded
	loaded.update(float(Catalog.site(body).drill_seconds), Vector2.ZERO, 0.0, false, false)
	game._update_display(0.0)
	if not _expect(loaded.mining.phase == Rig.READY, "The recovered flight finishes drilling once"):
		return
	game._handle_action("mine")
	loaded.update(Rig.RETURN_SECONDS + 0.1, Vector2.ZERO, 0.0, false, false)
	if not _expect(loaded.mining.phase == Rig.STOWED and loaded.mining.cargo_amount(resource) == initial_cargo + Rig.BATCH
		and loaded.mining.reserve_at(body) == reserve - Rig.BATCH,
		"The onboard module loads real minerals and depletes the same asteroid once"):
		return
	game._update_display(0.0)
	await process_frame
	_depart_flyby(game, body)


func _depart_flyby(game: VoyageGame, body: int) -> void:
	var flight: Flight = game.flight
	var lift: Button = game._hud._actions["dock"]
	if not _expect(lift.is_visible_in_tree() and not lift.disabled, "Lifting remains enabled past the end of the window"):
		return
	_tap_flight_button(game, lift)
	if not _expect(not flight.landed and flight.local_flyby() == body
		and flight.select_target(body) and flight.set_reference_frame(body),
		"Touch lifts into normal flight with the receding near-body still tracked"):
		return
	flight.change_throttle(1.0)
	if not _expect(_advance(flight, func() -> bool: return flight.local_flyby() < 0, 100.0)
		and flight.target != body and not flight.local_targets().has(body)
		and flight.frame.choice != body and flight.ship.hull == 100.0
		and flight.position.distance_to(flight.target_position(body)) > 950.0
		and not flight._blocked(flight.target_position(body)),
		"Powered flight out of range retires the obstacle and the selected target and reference frame"):
		return
	game._update_display(0.0)
	var next := Catalog.flyby_for(flight.system_id, flight.orbit_time + 10800.0)
	_expect(next != body and Catalog.is_flyby(next) and not game._view._surface_views.has(body),
		"The old render node is removed and the next passage has a different identifier")
	var cold := _save_and_restart(flight)
	_expect(cold != null and cold.local_flyby() == -1 and cold.position.is_equal_approx(flight.position)
		and cold.velocity.is_equal_approx(flight.velocity) and cold.mining.snapshot() == flight.mining.snapshot(),
		"Cold flight after retirement preserves the ship and ore without resurrecting the asteroid")


func _visit_streamed_moon(flight: Flight) -> Flight:
	var system := flight.system_id
	var ordinal := system - Catalog.SYSTEM_COUNT
	var first_site := Catalog.DESTINATION_COUNT + ordinal * StreamedGalaxy.SITES_PER_SYSTEM
	var parent := first_site + 1
	var moon := Catalog.FIRST_STREAMED_MOON_SITE + StreamedGalaxy.moon_index(ordinal)
	if not _expect(flight.local_targets() == [first_site, parent, first_site + 2, moon]
		and Catalog.is_streamed_moon(moon) and Catalog.system_of_site(moon) == system
		and Catalog.mines_for(system).has(moon) and Catalog.site(moon).kind == "moon",
		"The new lunar address appears after the unchanged star, planet and asteroid addresses"):
		return null
	var epoch := flight.orbit_time
	var period := Orbit.period(moon)
	var center := flight.target_position(moon) - flight.target_position(parent)
	var later: Vector3 = Orbit.sample(moon, epoch + period).position - Orbit.sample(parent, epoch + period).position
	var quarter: Vector3 = Orbit.sample(moon, epoch + period * 0.25).position - Orbit.sample(parent, epoch + period * 0.25).position
	_expect(Orbit.orbit_parent(moon) == parent and period > 0.0 and center.distance_to(later) < 0.01
		and quarter.distance_to(center) > 1.0,
		"The moon travels around its moving parent and returns to the same relative position after one orbit")

	var game := _game_for_flight(flight)
	_expect(game._view._surface_views.has(moon) and game._view._backdrop_planet == null,
		"The streamed system renders the actual moon without an uncatalogued planet")
	var departed := await _land_mine_and_depart(game, moon, parent)
	game.get_viewport().queue_free()
	await process_frame
	return departed


func _land_mine_and_depart(game: VoyageGame, moon: int, parent: int) -> Flight:
	var flight: Flight = game.flight
	game._handle_action("map")
	var map := game._map
	if not _expect(map.is_open() and map._site_buttons.has(moon) and map._chart.centers.has(moon),
		"The actual system map lists the new moon as a reachable destination"):
		return null
	map._site_buttons[moon].pressed.emit()
	_expect(map._chart.orbit.size() > 2 and Catalog.site(parent).name in map._chart.orbit_caption,
		"The selected trajectory on the system map is labeled relative to the parent planet")
	map._select_button.pressed.emit()
	if not _expect(flight.target == moon and not map.is_open(), "The map selects the moon for autopilot"):
		return null
	game._handle_action("autopilot")
	if not _expect(flight.autopilot and _advance(flight, func() -> bool: return not flight.autopilot, 170.0)
		and flight.landed_site == moon and flight.ship.hull == 100.0,
		"Autopilot safely descends to the new moon after a real arrival from another system (%s)" % flight.status_message):
		return null
	game._update_display(0.0)
	game._handle_action("map")
	map._survey_button.pressed.emit()
	map._scan_button.pressed.emit()
	var body := flight.body_dossier(moon)
	_expect(body.known and body.data.orbit_parent == parent and not map._survey_values.orbit_reference.text.is_empty(),
		"A lunar observation records its parent in the personal dossier and the map displays it")
	game._close_map()

	var reserve := flight.mining.reserve_at(moon)
	var resource := str(Catalog.site(moon).resource)
	var rig: Button = game._hud._actions["mine"]
	game._update_display(0.0)
	await process_frame
	if not _expect(rig.is_visible_in_tree() and not rig.disabled, "A mineable landing exposes the standard rig button"):
		return null
	_tap_flight_button(game, rig)
	if not _expect(flight.mining.phase == Rig.DEPLOYING, "Touch deploys the on-board mining rig"):
		return null
	flight.update(Rig.DEPLOY_SECONDS + float(Catalog.site(moon).drill_seconds) + 0.2, Vector2.ZERO, 0.0, false, false)
	if not _expect(flight.mining.phase == Rig.READY, "The rig produces a batch from the lunar deposit"):
		return null
	game._update_display(0.0)
	await process_frame
	if not _expect(rig.is_visible_in_tree() and not rig.disabled, "A ready batch enables recovery of the same rig"):
		return null
	_tap_flight_button(game, rig)
	flight.update(Rig.RETURN_SECONDS + 0.1, Vector2.ZERO, 0.0, false, false)
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.landed_site == moon and cold.body_dossier(moon).known
		and cold.mining.phase == Rig.STOWED and cold.mining.snapshot() == flight.mining.snapshot()
		and cold.mining.cargo_amount(resource) == Rig.BATCH and cold.mining.reserve_at(moon) == reserve - Rig.BATCH
		and cold.position.is_equal_approx(flight.position) and cold.velocity.is_equal_approx(flight.velocity)
		and cold.landing_direction.is_equal_approx(flight.landing_direction)
		and cold.landed_basis().is_equal_approx(flight.landed_basis()),
		"Cold restart retains the landed position, survey, recovered minerals and sparse lunar depletion"):
		return null
	var settled := cold.position
	cold.update(0.5, Vector2.ZERO, 0.0, false, false)
	var local_contact := Terrain.contact(moon, cold.landing_direction)
	var expected_contact := cold.target_position(moon) + Terrain.spin_basis(moon, cold.orbit_time) * local_contact
	_expect(cold.landed_site == moon and cold.position.distance_to(settled) > 0.001
		and cold.position.is_equal_approx(expected_contact) and cold.velocity.is_equal_approx(cold.surface_velocity(moon, cold.position)),
		"The restored ship stays attached to the same patch as the moon orbits and rotates")
	game.flight = cold
	game._update_display(0.0)
	await process_frame
	var lift: Button = game._hud._actions["dock"]
	if not _expect(lift.is_visible_in_tree() and not lift.disabled and lift.text == "Взлёт",
		"Restoring on a streamed moon exposes the regular touch takeoff control"):
		return null
	_tap_flight_button(game, lift)
	return cold if _expect(not cold.landed and cold.system_id == flight.system_id,
		"The visible touch takeoff button launches into the same system") else null


func _tap_flight_button(game: VoyageGame, button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		game.get_viewport().push_input(event, true)


func _game_for_flight(flight: Flight) -> VoyageGame:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1544, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := VoyageGame.new()
	game.show_voyage_menu_on_launch = true
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game._hud.set_input_enabled(true)
	game.flight = flight
	game._update_display(0.0)
	return game


func _save_and_restart(flight: Flight) -> Flight:
	if Session.save_state(flight.snapshot(), SAVE_PATH) != OK:
		return null
	var cold := Flight.new()
	return cold if cold.restore(Session.load_state(SAVE_PATH)) else null


func _charge_jump(flight: Flight, destination: int, nearest_site: int) -> bool:
	var outward := (flight.position - flight.target_position(nearest_site)).normalized()
	flight.yaw = atan2(-outward.x, -outward.z)
	flight.pitch = asin(clampf(outward.y, -1.0, 1.0))
	flight.change_throttle(0.18)
	return _advance(flight, func() -> bool: return flight.jump_status(destination).ok, 25.0) \
		and flight.start_jump() \
		and _advance(flight, func() -> bool: return flight.jump_progress_status().is_transit, 4.0)


func _approach(flight: Flight, site: int) -> bool:
	if not flight.select_target(site):
		return false
	flight.set_autopilot(true)
	return _advance(flight, func() -> bool: return not flight.autopilot, 170.0)


func _advance(flight: Flight, reached: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / STEP)):
		if reached.call():
			return true
		flight.update(STEP, Vector2.ZERO, 0.0, false, false)
	return reached.call()


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

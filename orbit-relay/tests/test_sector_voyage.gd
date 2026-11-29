extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Session := preload("res://scripts/session_io.gd")
const StreamedGalaxy := preload("res://scripts/streamed_galaxy.gd")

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
		if not Catalog.is_extended_system(candidate) or StreamedGalaxy.moon_index(candidate - Catalog.SYSTEM_COUNT) < 0:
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
	_expect(game._view._surface_views.has(moon) and game._view._backdrop_planet == null,
		"The streamed system renders the actual moon without an uncatalogued planet")
	var departed := await _land_mine_and_depart(game, moon, parent)
	viewport.queue_free()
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
	game._handle_action("mine")
	if not _expect(flight.mining.phase == Rig.DEPLOYING, "The normal surface command deploys a mining rig"):
		return null
	flight.update(Rig.DEPLOY_SECONDS + float(Catalog.site(moon).drill_seconds) + 0.2, Vector2.ZERO, 0.0, false, false)
	if not _expect(flight.mining.phase == Rig.READY, "The rig produces a batch from the lunar deposit"):
		return null
	game._handle_action("mine")
	flight.update(Rig.RETURN_SECONDS + 0.1, Vector2.ZERO, 0.0, false, false)
	var cold := _save_and_restart(flight)
	if not _expect(cold != null and cold.landed_site == moon and cold.body_dossier(moon).known
		and cold.mining.phase == Rig.STOWED and cold.mining.cargo_amount(resource) == Rig.BATCH
		and cold.mining.reserve_at(moon) == reserve - Rig.BATCH,
		"Cold restart retains the landed position, survey, recovered minerals and sparse lunar depletion"):
		return null
	game.flight = cold
	game._update_display(0.0)
	await process_frame
	var lift: Button = game._hud._actions["dock"]
	if not _expect(lift.is_visible_in_tree() and not lift.disabled and lift.text == "Взлёт",
		"Restoring on a streamed moon exposes the regular touch takeoff control"):
		return null
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = lift.get_global_rect().get_center()
		event.pressed = pressed
		game.get_viewport().push_input(event, true)
	return cold if _expect(not cold.landed and cold.system_id == flight.system_id,
		"The visible touch takeoff button launches into the same system") else null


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

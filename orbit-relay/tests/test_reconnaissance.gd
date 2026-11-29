extends SceneTree

const Economy := preload("res://scripts/port_economy.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const SessionIO := preload("res://scripts/session_io.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Game := preload("res://main.tscn")
const HOME := 0
const STVOR := 10
const LUNAR_ISSUER := 1
const LUNAR_SYSTEM := 921125
const LUNAR_SITE := 1763553945
const LUNAR_SAVE := "user://reconnaissance-lunar-test.json"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_contract()
	_test_deadline()
	_test_lunar_contract()
	await _test_touch()
	for path: String in [LUNAR_SAVE, LUNAR_SAVE + ".previous"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Reconnaissance: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	await create_timer(0.15).timeout
	quit(0 if _failures.is_empty() else 1)


func _test_contract() -> void:
	var flight := Flight.new()
	flight.credits = 1000
	_check(not flight.recon_action("accept") and not flight.recon_action("photo"), "Equipment is required")
	_check(flight.recon_action("buy") and flight.recon_action("accept") and flight.recon_action("follow")
		and flight.credits == 915 and flight.jump_target == Catalog.VELAR_SYSTEM,
		"Camera purchase and accepting the port offer plan an actual interstellar route")
	_check(not flight.recon_action("report") and not flight.recon_action("buy"), "Premature reports and repeat purchase are rejected")
	if not _check(Fixture.launch(flight) and _make_jump(flight, Catalog.VELAR_SYSTEM), "Ordinary departure and flight to Velar"):
		return

	var center := flight.target_position(STVOR)
	var offset := Vector3.BACK * 132.0
	flight.position = center + offset
	flight.velocity = flight.target_velocity(STVOR)
	flight.yaw = PI
	flight.pitch = 0.0
	_check(not flight.recon_action("photo") and int(flight.recon_status().score) == 0, "A target behind the ship cannot be photographed")
	flight.yaw = 0.0
	flight.velocity += Vector3.RIGHT * 42.0
	_check(not flight.recon_action("photo"), "Excessive relative speed prevents a photo")
	flight.velocity = flight.target_velocity(STVOR)
	flight.position = center + offset * 4.0
	_check(not flight.recon_action("photo"), "Out-of-range photos cannot be used")
	flight.position = center + offset
	_check(flight.recon_action("photo") and int(flight.recon_status().score) == 93, "Valid geometry yields a measured quality score")
	flight.velocity += Vector3.RIGHT * 12.0
	_check(flight.recon_action("photo") and int(flight.recon_status().score) == 93, "A worse image does not replace the accepted best image")
	flight.velocity = flight.target_velocity(STVOR)
	var with_photo := flight.snapshot()
	var good := Flight.new()
	_check(SessionIO.save_state(with_photo, "user://recon-photo.json") == OK
		and good.restore(SessionIO.load_state("user://recon-photo.json"))
		and int(good.recon_status().score) == 93 and int(good.recon_status().reward) == 306,
		"The measured proof and payment survive a serialized reload")
	var forged := with_photo.duplicate(true)
	forged.reconnaissance.photo.score = 100
	var loaded := good.snapshot()
	_check(not good.restore(forged) and good.snapshot() == loaded, "Forged score is rejected transactionally")
	if not _check(_dock_at(flight, STVOR) and not flight.recon_action("report")
			and flight.recon_action("follow") and int(flight.jump_target) == Catalog.HOME_SYSTEM,
		"A wrong berth cannot credit the mission. Completed proofs route back to the issuer"):
		return
	if not _check(Fixture.launch(flight) and _make_jump(flight, Catalog.HOME_SYSTEM) and _dock_at(flight, HOME),
		"The evidence can be returned within the allotted mission time"):
		return
	var before := flight.credits
	_check(flight.recon_action("report") and flight.credits == before + 306 and not flight.recon_action("report")
		and not flight.recon_action("accept"), "Return pays out once and completes the issuing port's assignment")
	_check(good.restore(flight.snapshot()) and bool(good.recon_status().completed), "Completed contract ledger survives a fresh load")


func _test_deadline() -> void:
	var flight := Flight.new()
	flight.credits = 100
	flight.recon_action("buy")
	flight.recon_action("accept")
	var older := flight.snapshot()
	older.schema = 49
	Fixture.remove_schema_51_from_legacy(older)
	older.erase("reconnaissance")
	Fixture.remove_extended_career_from_legacy(older)
	Fixture.remove_ordnance_from_legacy(older)
	var migrated := Flight.new()
	_check(migrated.restore(older) and not migrated.recon_status().fitted and migrated.credits == 15,
		"Schema 49 loads with an empty camera record and preserves the balance")
	_check(is_equal_approx(flight._fast_wait_stop_epoch(), 705.0), "The camera order participates in safe time compression")
	flight.orbit_time = 720.0
	flight._advance_mission_deadlines()
	_check(flight.status_event == "recon_expired" and not flight.recon_status().active and flight.recon_status().can_accept,
		"An expired order does not pay and its offer can be accepted again")


func _test_lunar_contract() -> void:
	var flight := Flight.new()
	flight.credits = 1000
	if not _check(Fixture.depart(flight) and _dock_at(flight, LUNAR_ISSUER)
		and flight.ship.hull == 100.0, "Fly to Тихий порт through its real rotating dock"):
		return
	var offer := flight.recon_status()
	if not _check(offer.available and offer.lunar and offer.target == LUNAR_SITE
		and not offer.target_known and float(offer.window) > 720.0 and not flight.system_known(LUNAR_SYSTEM),
		"Тихий порт lists the longer lunar assignment and shows the target as uncharted"):
		return
	var funds := flight.credits
	var jump_reserve := flight.ship.active_jump_fuel()
	var fare := flight.jump_tariff(Catalog.HOME_SYSTEM, LUNAR_SYSTEM)
	if not _check(flight.scan_galaxy() and flight.recon_status().target_known
		and flight.recon_action("buy") and flight.credits == funds - int(offer.cost)
		and flight.recon_action("accept") and flight.recon_status().issuer == LUNAR_ISSUER
		and not flight.recon_action("report") and not flight.recon_action("survey")
		and flight.recon_action("follow") and flight.jump_target == LUNAR_SYSTEM,
		"Normal radio discovery and a camera purchase unlock the accepted interstellar survey course"):
		return
	if not _check(Fixture.depart(flight) and _make_jump(flight, LUNAR_SYSTEM)
		and flight.ship.active_jump_fuel() == jump_reserve - fare and flight.recon_action("follow")
		and flight.target == LUNAR_SITE and Catalog.is_streamed_gas_moon(flight.target),
		"Pay the actual outbound jump fare and apply the mission course to the ice moon"):
		return
	if not _check(_photograph_and_land(flight) and not flight.recon_action("report")
		and flight.recon_status().can_survey and not flight.recon_status().surface_done
		and flight.ship.hull == 100.0,
		"The live autopilot approach earns a qualifying photo before safe landing, with surface evidence still due (%s)" % flight.status_message):
		return
	if not _check(flight.survey_action(LUNAR_SITE) and flight.body_dossier(LUNAR_SITE).known,
		"The pilot can first record the legitimate landed observation directly in the atlas"):
		return
	var observed_at := flight.cartography.observation_time(LUNAR_SITE)
	flight.update(0.25, Vector2.ZERO, 0.0, false, false)
	if not _check(flight.recon_action("survey") and flight.recon_status().surface_done
		and not flight.recon_status().can_survey and not flight.recon_action("survey")
		and not flight.recon_action("report")
		and flight.cartography.observation_time(LUNAR_SITE) == observed_at
		and float(flight.snapshot().reconnaissance.surface_at) > observed_at,
		"The landed mission survey credits fresh fieldwork without rewriting an earlier atlas observation or paying away from the issuer"):
		return
	var cold := _test_lunar_reload(flight)
	if cold == null:
		return
	var scoring := cold.recon_status()
	var reward := 620 + 2 * (int(scoring.score) - int(scoring.minimum_score))
	if not _check(int(scoring.reward) == reward and _return_lunar_evidence(cold),
		"Hydrogen from the moving gas giant funds an actual return to the issuing port with both proofs intact"):
		return
	var balance := cold.credits
	if _check(cold.recon_status().can_report and cold.recon_action("report")
		and cold.credits == balance + reward and cold.recon_status().completed
		and not cold.recon_action("report") and not cold.recon_action("accept"),
		"The issuer pays 620 credits plus the measured photo bonus exactly once"):
		var settled := Flight.new()
		_check(SessionIO.save_state(cold.snapshot(), LUNAR_SAVE) == OK
			and settled.restore(SessionIO.load_state(LUNAR_SAVE))
			and settled.recon_status().completed and settled.credits == balance + reward
			and not settled.recon_action("report"), "The completed lunar mission cannot pay again after a cold start")


func _photograph_and_land(flight: Flight) -> bool:
	flight.set_autopilot(true)
	for frame in range(170 * 60):
		if not flight.autopilot:
			break
		_tick(flight)
		if frame % 6 != 0 or flight.landed:
			continue
		var status := flight.recon_status()
		if status.can_photo and int(status.score) < int(status.minimum_score):
			flight.recon_action("photo")
	var evidence := flight.recon_status()
	return flight.landed_site == LUNAR_SITE and int(evidence.score) >= int(evidence.minimum_score)


func _test_lunar_reload(flight: Flight) -> Flight:
	var cold := Flight.new()
	if not _check(SessionIO.save_state(flight.snapshot(), LUNAR_SAVE) == OK
		and cold.restore(SessionIO.load_state(LUNAR_SAVE))
		and cold.recon_status().surface_done and cold.recon_status().score == flight.recon_status().score
		and cold.recon_status().remaining == flight.recon_status().remaining and cold.landed_site == LUNAR_SITE
		and cold.position.is_equal_approx(flight.position) and cold.body_dossier(LUNAR_SITE).known,
		"Cold restart preserves the lunar photo, landed evidence, location and original deadline"):
		return null
	var baseline := cold.snapshot()
	var forged := baseline.duplicate(true)
	forged.cartography.scans.clear()
	_check(not cold.restore(forged) and cold.snapshot() == baseline,
		"Without the stored atlas observation, the lunar survey proof is rejected atomically")
	forged = baseline.duplicate(true)
	forged.reconnaissance.surface_at = cold.orbit_time + 1.0
	_check(not cold.restore(forged) and cold.snapshot() == baseline,
		"A future ground-work timestamp cannot stand in for a real landed survey")
	var legacy := baseline.duplicate(true)
	legacy.schema = 66
	legacy.reconnaissance.erase("surface_at")
	_check(not cold.restore(legacy) and cold.snapshot() == baseline,
		"Schema 66 cannot claim a lunar order before it existed")
	var expired := Flight.new()
	if _check(expired.restore(baseline), "Prepare a separate checkpoint for the deadline boundary"):
		expired.update(float(expired.recon_status().remaining), Vector2.ZERO, 0.0, false, false)
		_check(expired.status_event == "recon_expired" and not expired.recon_status().active
			and not expired.recon_status().surface_done and expired.credits == cold.credits,
			"At the exact deadline the unreported moon survey expires without a payout")
	return cold


func _return_lunar_evidence(flight: Flight) -> bool:
	var giant := Catalog.gas_giant_for(LUNAR_SYSTEM)
	if not _check(flight.dock_action() and not flight.landed and flight.select_target(giant),
		"Leave the moving moon and select the nearby hydrogen layer without changing the mission"):
		return false
	flight.set_autopilot(true)
	if not _check(_advance_until(flight, func() -> bool: return not flight.autopilot, 170.0)
		and flight.scoop_status().ok and flight.scoop_status().body == giant and flight.atmosphere_status().inside
		and flight.ship.hull == 100.0, "Autopilot safely reaches the physical gas layer from the moon"):
		return false
	var fuel := flight.ship.active_jump_fuel()
	var capacity := flight.ship.active_jump_capacity()
	var return_fare := flight.ship.jump_tariff(Catalog.jump_cost(LUNAR_SYSTEM, Catalog.HOME_SYSTEM), 0, capacity)
	var needed := ceili((return_fare - fuel) / Ships.HYDROGEN_UNITS_PER_CANISTER)
	if not _check(needed > 0 and flight.scoop_action() and flight.scoop_active_at(giant)
		and _advance_until(flight, func() -> bool: return flight.mining.cargo_amount(Economy.HYDROGEN) >= needed, 16.0)
		and flight.scoop_action() and flight.fuel_transfer("jump") and flight.ship.active_jump_fuel() >= return_fare,
		"Recover and transfer the canisters required for the actual return fare"):
		return false
	var outward := flight.target_position(giant).direction_to(flight.position)
	flight.yaw = atan2(-outward.x, -outward.z)
	flight.pitch = asin(outward.y)
	return flight.recon_action("follow") and flight.jump_target == Catalog.HOME_SYSTEM \
		and _make_jump(flight, Catalog.HOME_SYSTEM, 25.0) and _dock_at(flight, LUNAR_ISSUER) \
		and flight.recon_status().surface_done and flight.recon_status().active and flight.ship.hull == 100.0


func _test_touch() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Game.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = Flight.new()
	game.flight.credits = 1000
	game._update_display(0.0)
	await process_frame
	_check(_tap(viewport, game._hud._actions["recon"]) and game._recon.is_open(), "The cockpit shortcut opens the camera by touch")
	await process_frame
	_check(_tap(viewport, game._recon._buttons.buy) and game.flight.recon_status().fitted, "Camera can be bought by touch")
	await process_frame
	_check(_tap(viewport, game._recon._buttons.accept) and game.flight.recon_status().active, "A touch accepts the offer")
	await process_frame
	_check(_tap(viewport, game._recon._buttons.follow) and not game._recon.is_open() and game.flight.jump_target == Catalog.VELAR_SYSTEM,
		"The route button returns to flight")
	_check(SessionIO.load_state().get("reconnaissance", {}).get("issuer", -1) == HOME, "Main persists the offer on interaction")

	_check(_tap(viewport, game._hud._actions["services"]) and game._services.is_open(), "Open port services")
	await process_frame
	var services: Node = game._services
	_check(_tap(viewport, services._mining_toggle), "Open outfitting by touch")
	await process_frame
	_check(_tap(viewport, services._equipment_tabs[3]), "Open weapon stores by touch")
	await process_frame
	_check(_tap(viewport, services._action_buttons.combat_launcher), "Fit a launcher in port")
	await process_frame
	_check(_tap(viewport, services._action_buttons.combat_missile_dart)
		and _tap(viewport, services._action_buttons.combat_missile_lance), "Load both types from the weapon stores")
	await process_frame
	_check(_tap(viewport, services._missile_buttons[1]) and game.flight.combat_equipment_status().missile_slot == 1,
		"Change the armed ordnance in the stock display")

	game._audio.set_level(0)
	await create_timer(AudioServer.get_time_to_next_mix() + 0.025).timeout
	viewport.queue_free()
	await process_frame


func _tap(viewport: SubViewport, button: Button) -> bool:
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 13
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		viewport.push_input(event, true)
	return true


func _make_jump(flight: Flight, system: int, clearance_seconds := 12.0) -> bool:
	flight.change_throttle(0.18)
	return _advance_until(flight, func() -> bool: return flight.jump_status(system).ok, clearance_seconds) \
		and flight.start_jump() and _advance_until(flight, func() -> bool: return flight.system_id == system, 4.0)


func _dock_at(flight: Flight, port: int) -> bool:
	if not flight.select_target(port):
		return false
	flight.set_autopilot(true)
	for _frame in range(85 * 60):
		if flight.docked == port:
			return true
		if not flight.autopilot:
			return false
		_tick(flight)
	return false


func _advance_until(flight: Flight, reached: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / Fixture.STEP)):
		if reached.call():
			return true
		_tick(flight)
	return reached.call()


func _tick(flight: Flight) -> void:
	flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

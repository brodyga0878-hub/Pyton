extends SceneTree

const Economy := preload("res://scripts/port_economy.gd")
const Operations := preload("res://scripts/operation_programs.gd")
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
const LUNAR_FREIGHT_ID := "freighter-frontier-921125"
const LUNAR_FIRST_DEPARTURE := 28.0
const LUNAR_FIRST_ARRIVAL := 78.0
const LUNAR_RETURN_DEPARTURE := 94.0
const LUNAR_RETURN_ARRIVAL := 144.0
const EVENT_MARGIN := 0.01
const INSTRUMENT_DEADLINE := 720.0
const INSTRUMENT_REWARD := 1100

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
	if not _check(flight.contract_action() and Fixture.depart(flight) and _dock_at(flight, LUNAR_ISSUER)
		and flight.contract_action() and flight.credits == 240 and flight.ship.hull == 100.0,
		"Fly the first courier shipment to Тихий порт and earn the camera money through its real rotating dock"):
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
	_check(cold.lunar_status().phase == "locked" and not cold.lunar_action("accept"),
		"Arriving with evidence still leaves construction locked until the issuer accepts the survey report")
	var balance := cold.credits
	if _check(cold.recon_status().can_report and cold.recon_action("report")
		and cold.credits == balance + reward and cold.recon_status().completed
		and not cold.recon_action("report") and not cold.recon_action("accept"),
		"The issuer pays 620 credits plus the measured photo bonus exactly once"):
		var settled := Flight.new()
		if _check(SessionIO.save_state(cold.snapshot(), LUNAR_SAVE) == OK
			and settled.restore(SessionIO.load_state(LUNAR_SAVE))
			and settled.recon_status().completed and settled.credits == balance + reward
			and not settled.recon_action("report"), "The completed lunar mission cannot pay again after a cold start"):
			_test_lunar_commission(settled)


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


func _test_lunar_commission(flight: Flight) -> void:
	var port := Catalog.LUNAR_OUTPOST_PORT
	var first := {"ore": 4, "circuits": 2}
	var second := {"ice": 6, "crystal": 2}
	var offer := flight.lunar_status()
	_check(not flight.freight.frontier_active(LUNAR_SYSTEM) and _lunar_freight(flight, LUNAR_ISSUER).is_empty()
		and _lunar_freight(flight, port).is_empty(),
		"Neither market lists Снегирь while Иней exists only as a construction offer")
	if not _check(offer.phase == "offer" and offer.can_accept and offer.total == 2 and offer.reward == 950
		and offer.site == port and offer.station == "Иней" and offer.system == LUNAR_SYSTEM
		and offer.batches == [first, second] and flight.factions.owner(LUNAR_SYSTEM) == -1,
		"The paid survey unlocks the documented two-lot commission for Иней in its still-neutral system"):
		return
	if not _check(flight.lunar_action("accept") and flight.lunar_status().phase == "build"
		and flight.lunar_status().lot == 0 and not flight.lunar_action("accept")
		and not flight.lunar_action("deliver"), "The sponsor issues the new project once with supplies still outstanding"):
		return
	var cargo := first.merged(second)
	for good: String in cargo:
		if not _check(flight.market_trade(good, "buy", int(cargo[good])), "Purchase the real construction cargo from Тихий порт: %s" % good):
			return
	var starting_fare := flight.jump_tariff(Catalog.HOME_SYSTEM, LUNAR_SYSTEM)
	if not _check(flight.service_action("jump_refuel") and flight.ship.active_jump_fuel() >= starting_fare
		and flight.lunar_action("follow") and flight.jump_target == LUNAR_SYSTEM and Fixture.depart(flight)
		and _make_jump(flight, LUNAR_SYSTEM, 25.0) and flight.mining.ore_hold == 14,
		"Refuel through the source port and carry both purchased lots on an actual jump to the construction system"):
		return
	if not _check(not flight.station_operational(port) and port not in flight.local_ports()
		and not flight.select_target(port) and not flight.lunar_action("deliver")
		and flight.lunar_action("follow")
		and _advance_until(flight, func() -> bool: return bool(flight.lunar_status().can_deliver), 180.0),
		"The unbuilt site has no services and requires a physical approach and settled delivery speed"):
		return
	var credits := flight.credits
	if not _check(flight.lunar_action("deliver") and flight.lunar_status().lot == 1 and flight.lunar_status().needs == second
		and flight.mining.cargo_amount("ore") == 0 and flight.mining.cargo_amount("circuits") == 0
		and flight.mining.cargo_amount("ice") == 6 and flight.mining.cargo_amount("crystal") == 2
		and flight.credits == credits and not flight.station_operational(port),
		"The first lot consumes exactly its own materials and leaves construction and payout pending"):
		return
	var cold := _lunar_checkpoint(flight)
	if not _check(cold != null and cold.lunar_status().lot == 1 and cold.lunar_status().phase == "build"
		and cold.lunar_status().can_deliver and cold.mining.snapshot() == flight.mining.snapshot()
		and not cold.freight.frontier_active(LUNAR_SYSTEM),
		"Checkpoint reload keeps the first shipment and remaining cargo without scheduling a premature civilian route"):
		return
	var supplier := Flight.new()
	var checkpoint := cold.snapshot()
	if _check(supplier.restore(checkpoint) and supplier.mining.remove_cargo("crystal", 1),
		"Prepare an isolated supply-shortage branch using the real first shipment"):
		var short := supplier.snapshot()
		_check(not supplier.lunar_action("deliver") and supplier.snapshot() == short
			and supplier.lunar_status().can_sponsor and supplier.lunar_action("sponsor")
			and supplier.planned_route().goal == Catalog.HOME_SYSTEM,
			"An incomplete second batch consumes nothing and can plot a return to its supplier")
	var commissioned_at := cold.orbit_time
	if not _check(cold.lunar_action("deliver") and cold.lunar_status().phase == "active" and cold.lunar_status().lot == 2
		and cold.mining.ore_hold == 0 and cold.station_operational(port) and port in cold.local_ports()
		and port in cold.system_dossier(LUNAR_SYSTEM).ports
		and cold.factions.owner(LUNAR_SYSTEM) == cold.factions.owner(Catalog.HOME_SYSTEM)
		and cold.credits == credits + int(offer.reward) and not cold.lunar_action("deliver"),
		"The second lot opens Иней, gives jurisdiction to the original sponsor and pays commissioning once"):
		return
	var service := _lunar_freight(cold, port)
	_check(cold.freight.frontier_active(LUNAR_SYSTEM) and not cold.freight.frontier_active(Catalog.HEATHER_SYSTEM)
		and not cold.freight.frontier_active(Catalog.LIMIT_SYSTEM)
		and cold.freight.snapshot().frontier_epochs[2] == commissioned_at and not service.is_empty()
		and service.origin == LUNAR_ISSUER and service.destination == port and service.good == "circuits"
		and service.amount == 0 and service.visual_phase == "waiting"
		and is_equal_approx(float(service.departure_eta), LUNAR_FIRST_DEPARTURE)
		and _lunar_freight(cold, LUNAR_ISSUER) == service,
		"Commissioning starts the new shuttle immediately at both markets without opening either legacy frontier route")
	_test_lunar_customs(cold, commissioned_at)
	if not _check(cold.lunar_action("dock") and _advance_until(cold, func() -> bool: return cold.docked == port, 170.0)
		and cold.station_services_available() and cold.ship.hull == 100.0,
		"The commission's berth action uses the normal approach, clearance and docking at the completed outpost"):
		return
	var ore := cold.market_quote("ore", "buy", 1)
	var before_purchase := cold.credits
	if not _check(ore.ok and cold.market_trade("ore", "buy", 1) and cold.credits == before_purchase - int(ore.cost)
		and cold.market_quote("ore", "buy", 1).stock == int(ore.stock) - 1 and cold.mining.cargo_amount("ore") == 1,
		"Trade through the commissioned port's real market and debit its own ore stock"):
		return
	_test_lunar_civilian_freight(cold, commissioned_at)
	_test_lunar_calendar(cold, port)
	_test_instruments_courier(cold, port)
	_test_meridian(cold)


func _test_lunar_customs(flight: Flight, commissioned_at: float) -> void:
	var pilot := _lunar_checkpoint(flight)
	if not _check(pilot != null and pilot.mining.insert_cargo("biosamples", 1)
		and pilot.lunar_action("dock") and _advance_until(pilot, func() -> bool: return pilot.docked == Catalog.LUNAR_OUTPOST_PORT, 170.0)
		and pilot.mining.cargo_amount("biosamples") == 0 and pilot.customs_status().debt == 145,
		"Iney inspects the inbound hold after the construction supplies are delivered"):
		return
	var restored := _lunar_checkpoint(pilot)
	_check(restored != null and restored.customs_status().notice.port == Catalog.LUNAR_OUTPOST_PORT
		and restored.customs_status().debt == 145 and restored.customs_pay() and not restored.customs_pay(),
		"The outpost's large address survives disk loading and the single fine can be settled once")
	var early := pilot.snapshot()
	early.customs.notice.epoch = commissioned_at - 1.0
	_check(not Flight.new().restore(early), "Iney cannot issue a fine before its final construction delivery")


func _test_lunar_civilian_freight(flight: Flight, commissioned_at: float) -> void:
	var port := Catalog.LUNAR_OUTPOST_PORT
	var legacy := flight.snapshot()
	legacy.schema = 68
	legacy.news.reports = legacy.news.reports.filter(
		func(report: Dictionary) -> bool: return report.kind not in [Flight.SectorNews.SURVEY_KIND, Flight.SectorNews.FREIGHT_KIND])
	legacy.freight.ships.resize(8)
	legacy.freight.frontier_epochs.resize(2)
	var migrated := Flight.new()
	if _check(migrated.restore(legacy) and migrated.docked == port and migrated.station_operational(port)
		and migrated.freight.frontier_active(LUNAR_SYSTEM)
		and migrated.freight.snapshot().frontier_epochs[2] == flight.orbit_time
		and is_equal_approx(float(_lunar_freight(migrated, port).get("departure_eta", -1.0)), LUNAR_FIRST_DEPARTURE)
		and migrated.market.snapshot() == flight.market.snapshot(),
		"A schema 68 commissioned station starts Снегирь at the saved epoch with unchanged market stocks"):
		var before := migrated.market.stock(LUNAR_ISSUER, "circuits")
		_advance_lunar_to(migrated, migrated.orbit_time + LUNAR_FIRST_DEPARTURE - EVENT_MARGIN)
		_check(migrated.market.stock(LUNAR_ISSUER, "circuits") == before
			and _lunar_freight(migrated, LUNAR_ISSUER).amount == 0,
			"The migrated service makes no advance withdrawal before its new departure")
	var civilian := _lunar_checkpoint(flight)
	if not _check(civilian != null and civilian.orbit_time < commissioned_at + LUNAR_FIRST_DEPARTURE,
		"Begin the first real scheduled departure from the newly docked construction voyage"):
		return
	civilian = _lunar_freight_leg(civilian, LUNAR_ISSUER, port, "circuits",
		commissioned_at + LUNAR_FIRST_DEPARTURE, commissioned_at + LUNAR_FIRST_ARRIVAL)
	if civilian != null:
		_lunar_freight_leg(civilian, port, LUNAR_ISSUER, "optics",
			commissioned_at + LUNAR_RETURN_DEPARTURE, commissioned_at + LUNAR_RETURN_ARRIVAL)


func _lunar_freight_leg(flight: Flight, origin: int, destination: int, good: String, departure: float, arrival: float) -> Flight:
	_advance_lunar_to(flight, departure - EVENT_MARGIN)
	var waiting := _lunar_freight(flight, origin)
	var source := flight.market.stock(origin, good)
	var receiver := flight.market.stock(destination, good)
	if not _check(not waiting.is_empty() and "Снегирь" in str(waiting.name)
		and waiting.origin == origin and waiting.destination == destination and waiting.good == good
		and not waiting.in_transit and waiting.amount == 0,
		"At %.2f the %s shipment still waits unloaded at its own port" % [departure, good]):
		return null
	_advance_lunar_to(flight, departure + EVENT_MARGIN)
	var launched := _lunar_freight(flight, origin)
	var loaded := int(launched.get("amount", 0))
	if not _check(loaded > 0 and loaded <= 8 and launched.in_transit and launched.visual_phase == "departure"
		and launched.good == good and flight.market.stock(origin, good) == source - loaded
		and flight.market.stock(destination, good) == receiver,
		"Departure takes the bounded %s cargo from its source without changing the receiving warehouse" % good):
		return null
	_advance_lunar_to(flight, (departure + arrival) * 0.5)
	var in_transit := _lunar_freight(flight, destination)
	var cold := _lunar_checkpoint(flight)
	if not _check(cold != null and in_transit.visual_phase == "hyperspace" and in_transit.amount == loaded
		and cold.freight.snapshot() == flight.freight.snapshot() and cold.market.snapshot() == flight.market.snapshot()
		and _lunar_freight(cold, origin) == in_transit and _lunar_freight(cold, destination) == in_transit,
		"A cold restart in transit preserves %s, both warehouses and the exact cargo schedule" % good):
		return null
	if destination == Catalog.LUNAR_OUTPOST_PORT:
		_advance_lunar_to(cold, arrival - 6.0)
		var approaching := _lunar_freight(cold, destination)
		var visible := false
		for contact: Dictionary in cold.traffic_contacts():
			if contact.id == LUNAR_FREIGHT_ID:
				visible = contact.role == "trader" and contact.position.is_finite() and contact.velocity.is_finite()
		_check(approaching.visual_phase == "arrival" and approaching.local_port == destination
			and approaching.amount == loaded and visible, "The loaded shuttle becomes a physical arrival contact at Иней")
	_advance_lunar_to(cold, arrival - EVENT_MARGIN)
	var before_unload := cold.market.stock(destination, good)
	var before_arrival := _lunar_freight(cold, destination)
	_advance_lunar_to(cold, arrival + EVENT_MARGIN)
	var delivered := _lunar_freight(cold, destination)
	if not _check(before_arrival.in_transit and before_arrival.amount == loaded and not delivered.in_transit
		and delivered.amount == 0 and delivered.last_port == destination and delivered.last_good == good
		and delivered.last_delivered == loaded and cold.market.stock(destination, good) == before_unload + loaded,
		"At the scheduled instant %s enters the target warehouse once" % good):
		return null
	_advance_lunar_to(cold, arrival + EVENT_MARGIN * 2.0)
	_check(cold.market.stock(destination, good) == before_unload + loaded
		and _lunar_freight(cold, origin).last_delivered == loaded,
		"The next simulation update cannot unload the same %s shipment twice" % good)
	return cold


func _lunar_freight(flight: Flight, port: int) -> Dictionary:
	for service: Dictionary in flight.freight_status(port):
		if service.id == LUNAR_FREIGHT_ID:
			return service
	return {}


func _advance_lunar_to(flight: Flight, epoch: float) -> void:
	if epoch > flight.orbit_time:
		flight.update(epoch - flight.orbit_time, Vector2.ZERO, 0.0, false, false)


func _test_lunar_calendar(flight: Flight, port: int) -> void:
	var cold := _lunar_checkpoint(flight)
	var peace := flight.factions.system_state(LUNAR_SYSTEM)
	if not _check(cold != null and cold.docked == port and cold.station_services_available()
		and cold.lunar_status().phase == "active" and cold.factions.system_state(LUNAR_SYSTEM) == peace
		and peace.stage == "peace" and int(peace.owner) == 0 and float(peace.next_at) > cold.orbit_time
		and cold.market_quote("ore", "buy", 1).stock == flight.market_quote("ore", "buy", 1).stock,
		"Cold restart retains the paid build, local market and faction grace period"):
		return
	cold.update(float(peace.next_at) - cold.orbit_time - 1.0, Vector2.ZERO, 0.0, false, false)
	_check(cold.factions.system_state(LUNAR_SYSTEM).stage == "peace" and cold.factions.active_convoys(LUNAR_SYSTEM).is_empty(),
		"The autonomous front stays peaceful on the final second of the founding grace")
	cold.update(1.0, Vector2.ZERO, 0.0, false, false)
	var war := cold.factions.system_state(LUNAR_SYSTEM)
	var convoys := cold.factions.active_convoys(LUNAR_SYSTEM)
	if not _check(war.stage == "war" and int(war.challenger) == 1 and convoys.size() == 2
		and int(convoys[0].faction) != int(convoys[1].faction) and cold.station_operational(port),
		"The ordinary calendar independently opens the dispute and launches a convoy for each faction"):
		return
	var resumed := _lunar_checkpoint(cold)
	if not _check(resumed != null and resumed.factions.system_state(LUNAR_SYSTEM) == war
		and resumed.factions.active_convoys(LUNAR_SYSTEM) == convoys and resumed.docked == port,
		"Cold reload preserves both convoy clocks and the contested dock"):
		return
	var first_due := minf(float(convoys[0].due_at), float(convoys[1].due_at))
	resumed.update(first_due - resumed.orbit_time, Vector2.ZERO, 0.0, false, false)
	_check(resumed.factions.active_convoys(LUNAR_SYSTEM).size() == 1 and resumed.station_operational(port),
		"The earliest autonomous convoy resolves at its original epoch after a cold restart")


func _lunar_checkpoint(flight: Flight) -> Flight:
	var cold := Flight.new()
	return cold if SessionIO.save_state(flight.snapshot(), LUNAR_SAVE) == OK \
		and cold.restore(SessionIO.load_state(LUNAR_SAVE)) else null


func _test_instruments_courier(flight: Flight, outpost: int) -> void:
	var courier := _lunar_checkpoint(flight)
	if not _check(courier != null and courier.docked == outpost and courier.station_operational(outpost),
		"Resume the real commissioned Иней voyage before accepting a new player delivery"):
		return
	var id := Economy.LUNAR_COURIER_ID
	var offer := courier.courier_offer()
	if not _check(offer.allowed and offer.id == id and offer.title == "Сверка приборов"
		and offer.origin == outpost and offer.stops == [LUNAR_ISSUER, outpost]
		and float(offer.duration) == INSTRUMENT_DEADLINE and int(offer.reward) == INSTRUMENT_REWARD,
		"The outpost publishes the timed calibration run to Тихий порт and back"):
		return
	var started := courier.orbit_time
	var deadline := started + INSTRUMENT_DEADLINE
	var deliveries := courier.deliveries
	if not _check(courier.service_action("jump_refuel") and courier.service_action("refuel") and courier.accept_courier(id)
		and courier.contract_destination == LUNAR_ISSUER and courier.contract_itinerary().deadline == deadline
		and courier.planned_route().goal == Catalog.HOME_SYSTEM
		and not courier.accept_courier(id) and not courier.contract_action(),
		"Acceptance starts one deadline, plots the outbound route and rejects a premature settlement at Иней"):
		return
	if not _check(_fly_courier_leg(courier, Catalog.HOME_SYSTEM, LUNAR_ISSUER)
		and courier.contract_itinerary().leg == 0 and courier.deliveries == deliveries
		and courier.service_action("jump_refuel") and courier.service_action("refuel"),
		"Pay for the outbound jump, emerge already targeting Тихий порт, dock and refuel normally"):
		return
	var balance := courier.credits
	if not _check(courier.contract_action() and courier.contract_itinerary().leg == 1
		and courier.contract_itinerary().deadline == deadline and courier.contract_destination == outpost
		and courier.planned_route().goal == LUNAR_SYSTEM and courier.credits == balance and courier.deliveries == deliveries
		and not courier.contract_action(),
		"Intermediate verification changes the destination without paying or resetting the original deadline"):
		return
	var cold := _lunar_checkpoint(courier)
	if not _check(cold != null and cold.docked == LUNAR_ISSUER and cold.contract_itinerary().leg == 1
		and cold.contract_itinerary().id == id and cold.contract_itinerary().deadline == deadline
		and cold.contract_destination == outpost and cold.jump_target == LUNAR_SYSTEM
		and cold.ship.active_jump_fuel() == courier.ship.active_jump_fuel() and cold.credits == balance
		and cold.snapshot().contract_issuer == 0,
		"Cold restart at the intermediate berth preserves verification, paid fuel, return route and deadline"):
		return
	var snapshot := cold.snapshot()
	var old := snapshot.duplicate(true)
	old.schema = 69
	_check(not cold.restore(old) and cold.snapshot() == snapshot,
		"Schema 69 cannot claim the newly published courier before the route existed")
	if not _check(_fly_courier_leg(cold, LUNAR_SYSTEM, outpost) and cold.ship.hull == 100.0
		and cold.contract_itinerary().deadline == deadline and cold.deliveries == deliveries
		and cold.orbit_time < deadline - 1.0,
		"Pay the return fare and emerge targeting the live Иней dock with the same outstanding delivery"):
		return
	_advance_lunar_to(cold, deadline - 1.0)
	var late := _lunar_checkpoint(cold)
	if _check(late != null and is_equal_approx(float(late.contract_itinerary().remaining), 1.0),
		"Save the final timely second at the real delivery berth"):
		_advance_lunar_to(late, deadline)
		var expired := _lunar_checkpoint(late)
		# JSON can shift a fractional game clock by one double-precision step.
		# Require exact expiration in memory and allow only the clock to round on disk.
		if _check(late.orbit_time == deadline and late.contract_stage == Flight.CONTRACT_EXPIRED
			and expired != null and absf(expired.orbit_time - deadline) < 0.000000001
			and expired.contract_stage == Flight.CONTRACT_EXPIRED
			and expired.contract_itinerary().expired and expired.contract_itinerary().remaining == 0.0,
			"Exactly at the deadline, the unclaimed calibration shipment expires and stays expired after reload"):
			var expired_balance := expired.credits
			expired.contract_action()
			_check(expired.credits == expired_balance and expired.deliveries == deliveries,
				"The expired courier cannot earn a final payment even at the correct dock")
	balance = cold.credits
	if not _check(cold.contract_action() and cold.contract_itinerary().completed
		and cold.credits == balance + INSTRUMENT_REWARD and cold.deliveries == deliveries + 1,
		"Submitting at the origin on the final timely second pays the 1100-credit reward"):
		return
	var finished := _lunar_checkpoint(cold)
	if not _check(finished != null and finished.contract_itinerary().completed and finished.credits == cold.credits
		and finished.deliveries == deliveries + 1, "The paid trip and payout survive a cold restart"):
		return
	var repeat := Flight.new()
	if _check(repeat.restore(finished.snapshot()), "Prepare the paid checkpoint for a repeated settlement attempt"):
		repeat.contract_action()
		_check(repeat.credits == finished.credits and repeat.deliveries == deliveries + 1,
			"An extra delivery command cannot pay the same acceptance twice")
	_check(finished.accept_courier(id) and finished.contract_itinerary().leg == 0
		and finished.contract_itinerary().deadline == finished.orbit_time + INSTRUMENT_DEADLINE
		and finished.credits == cold.credits and finished.deliveries == deliveries + 1,
		"A new acceptance opens a fresh window without duplicating the earlier payout")


func _fly_courier_leg(flight: Flight, destination: int, port: int) -> bool:
	var reserve := flight.ship.active_jump_fuel()
	var fare := flight.jump_tariff(flight.system_id, destination)
	return fare > 0 and reserve >= fare and flight.jump_target == destination and Fixture.depart(flight) \
		and _make_jump(flight, destination, 25.0) and flight.target == port \
		and flight.ship.active_jump_fuel() == reserve - fare and _dock_at(flight, port)


func _test_meridian(commissioned: Flight) -> void:
	var id := Operations.MERIDIAN
	var giant := Catalog.gas_giant_for(LUNAR_SYSTEM)
	var active := _lunar_checkpoint(commissioned)
	if not _check(active != null and not Flight.new().operation_action(id, "accept")
		and active.operation_action(id, "accept") and active.operation_status(id).site == giant
		and not active.operation_action(id, "proof") and not active.operation_action(id, "report"),
		"The commissioned port issues the two-reading job, while an ordinary port and premature proof are denied"):
		return
	if not _check(active.service_action("refuel") and active.service_action("jump_refuel")
		and active.operation_action(id, "follow") and Fixture.depart(active),
		"Equip the actual commissioned voyage and depart on the new giant's course"):
		return
	active.set_autopilot(true)
	var ready := func() -> bool:
		return bool(active.operation_status(id).actions[0].enabled)
	if not _check(_advance_until(active, ready, 170.0) and active.operation_action(id, "survey")
		and active.body_dossier(giant).known and active.operation_status(id).stage == "surface"
		and active.operation_status(id).site == LUNAR_SITE and not active.operation_action(id, "proof"),
		"The first proof requires a real slow orbital approach and does not accept airborne ground proof (%s)" % active.status_message):
		return
	active.set_autopilot(false)
	var orbit_snapshot := active.snapshot()
	var forged := orbit_snapshot.duplicate(true)
	forged.cartography.scans = forged.cartography.scans.filter(func(row: Dictionary) -> bool: return int(row.site) != giant)
	var cold := _lunar_checkpoint(active)
	if not _check(cold != null and cold.operation_status(id).stage == "surface"
		and not cold.restore(forged) and cold.snapshot() == orbit_snapshot
		and cold.operation_action(id, "follow") and cold.target == LUNAR_SITE,
		"Reload preserves the first proof but rejects saved mission data without its giant observation"):
		return
	cold.set_autopilot(true)
	if not _check(_advance_until(cold, func() -> bool: return cold.landed_site == LUNAR_SITE, 170.0)
		and cold.operation_action(id, "proof") and cold.operation_status(id).stage == "choice"
		and not cold.operation_action(id, "proof"), "The second proof requires a real landing and can be collected once"):
		return
	var expired := _lunar_checkpoint(cold)
	if _check(expired != null, "Save both proofs before the endpoint decision"):
		var balance := expired.credits
		_advance_lunar_to(expired, expired.orbit_time + float(expired.operation_status(id).time))
		_check(expired.operation_status(id).stage == "expired" and expired.credits == balance
			and not expired.operation_action(id, "licensed"), "The same original calendar expires an undelivered investigation")
	var old := cold.snapshot()
	old.schema = 71
	old.news.reports = old.news.reports.filter(func(report: Dictionary) -> bool: return report.kind != Flight.SectorNews.FREIGHT_KIND)
	_check(not Flight.new().restore(old), "A file from before schema 72 cannot claim the two-point mission")
	_test_meridian_settlement(cold, "public", LUNAR_ISSUER)
	_test_meridian_settlement(cold, "licensed", Operations.VELAR_PORT)


func _test_meridian_settlement(checkpoint: Flight, branch: String, port: int) -> void:
	var flight := _lunar_checkpoint(checkpoint)
	var id := Operations.MERIDIAN
	var other := "licensed" if branch == "public" else "public"
	var destination := Catalog.system_of_site(port)
	if not _check(flight != null and flight.operation_action(id, branch) and not flight.operation_action(id, other)
		and not flight.operation_action(id, "report") and flight.operation_status(id).site == port,
		"The selected %s branch has its own dock and cannot switch recipients or pay early" % branch):
		return
	var preflight := _lunar_checkpoint(flight)
	if not _check(preflight != null and preflight.operation_status(id).stage == branch
		and preflight.dock_action(), "The irreversible choice survives a cold restart before takeoff"):
		return
	flight = preflight
	if not _check(flight.lunar_action("dock") and _advance_until(flight, func() -> bool: return flight.docked == Operations.OUTPOST, 310.0),
		"Leave the icy moon and reach the operational port on reserve thrust for refuelling"):
		return
	for _leg in range(3):
		if flight.service_offer("refuel").allowed:
			flight.service_action("refuel")
		if flight.service_offer("jump_refuel").allowed:
			flight.service_action("jump_refuel")
		if not _check(flight.operation_action(id, "follow") and flight.jump_target >= 0 and Fixture.depart(flight),
			"The operation's course starts a real departure toward the %s desk" % branch):
			return
		var next := flight.jump_target
		var stop := port if next == destination else int(Catalog.system(next).arrival_port)
		if not _check(_make_jump(flight, next, 25.0) and _dock_at(flight, stop), "Jump and dock normally for the %s delivery" % branch):
			return
		if flight.docked == port:
			break
	var balance := flight.credits
	var standing: Array = flight.career.status().factions
	var payout := int(Operations.MERIDIAN_PAY[branch])
	var trust: Dictionary = Operations.MERIDIAN_TRUST[branch]
	var settled := _check(flight.docked == port and flight.operation_action(id, "report")
		and flight.credits == balance + payout and flight.operation_status(id).stage == "done_" + branch
		and not flight.operation_action(id, "report"), "Only the %s endpoint pays its %d-credit award once" % [branch, payout])
	var reloaded := _lunar_checkpoint(flight)
	if settled:
		_check(reloaded != null and not reloaded.operation_action(id, "report") and reloaded.credits == balance + payout
			and reloaded.career.status().factions[0].trust == standing[0].trust + trust[0]
			and reloaded.career.status().factions[1].trust == standing[1].trust + trust[1],
			"The %s payout and two faction consequences persist without repetition" % branch)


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

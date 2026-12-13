extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_growth_and_docking()
	_test_third_colony()
	_test_legacy()
	for failure in _failures:
		printerr(failure)
	print("Faction strategy world: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_growth_and_docking() -> void:
	var flight := Flight.new()
	var candidates := Catalog.strategy_colonies()
	_expect(candidates.size() == 3 and flight.faction_strategy_status().size() == 2,
		"The two existing factions have three independent regional projects")
	for colony: Dictionary in candidates:
		_expect(not flight.station_operational(colony.port) and flight.factions.owner(colony.system) == -1,
			"An unbuilt station has no operational berth or jurisdiction")
	var in_transit := {}
	for _interval in range(250):
		flight._advance_world_calendar(10.0)
		for status in flight.faction_strategy_status():
			if not status.shipment.is_empty():
				in_transit = status
				break
		if not in_transit.is_empty():
			break
	if not _expect(not in_transit.is_empty(), "Faction launches a paid shipment while the pilot stays in the original port"):
		return
	_expect(flight.system_id == Catalog.HOME_SYSTEM and flight.docked == 0
		and flight.system_known(in_transit.goal_system) and not flight.station_operational(in_transit.goal_port),
		"A distant survey makes the system public before the new dock opens")
	var checkpoint := flight.snapshot()
	var cold := Flight.new()
	if not _expect(cold.restore(checkpoint) and cold.faction_strategy_status() == flight.faction_strategy_status(),
		"Cold loading restores the exact active faction shipment and budget"):
		return
	var corrupted := checkpoint.duplicate(true)
	corrupted.erase("faction_strategy")
	var retained := cold.snapshot()
	_expect(not cold.restore(corrupted) and cold.snapshot() == retained,
		"The new schema rejects a missing faction ledger atomically")
	for _interval in range(36):
		flight._advance_world_calendar(120.0)
		cold._advance_world_calendar(120.0)
		if flight.faction_strategy_status().all(func(row: Dictionary) -> bool: return not row.completed_ports.is_empty()):
			break
	var statuses := flight.faction_strategy_status()
	if not _expect(statuses.all(func(row: Dictionary) -> bool: return not row.completed_ports.is_empty())
		and statuses == cold.faction_strategy_status(), "Both factions finish distinct stations without player action, including after reload"):
		return
	for status in statuses:
		for port: int in status.completed_ports:
			var system := Catalog.system_of_site(port)
			_expect(flight.station_operational(port) and flight.factions.owner(system) == status.id
				and flight.market.stock(port, "ore") > 0 and cold.station_operational(port),
				"A completed site is an operational port with its sponsor's authority and a market")
	var reports: Array = flight.news.snapshot().reports
	_expect(reports.any(func(report: Dictionary) -> bool: return report.kind == "faction_scouted")
		and reports.any(func(report: Dictionary) -> bool: return report.kind == "faction_supply_arrival")
		and reports.any(func(report: Dictionary) -> bool: return report.kind == "faction_commissioned"),
		"The sector journal publishes the survey, actual delivery and opening milestones")
	_expect(not flight.expedition.commissioned(Catalog.HEATHER_SYSTEM) and not flight.expedition.lunar.commissioned(),
		"Autonomous construction does not consume the pilot's expedition or Iney milestones")
	var destination := int(statuses[0].route_port)
	var destination_system := Catalog.system_of_site(destination)
	if not _expect(flight.faction_strategy_follow(0) and flight.jump_target == destination_system
		and _jump(flight, destination_system) and flight.target == destination,
		"The faction route jumps normally and targets the active orbital station on arrival"):
		return
	if not _expect(flight.mining.insert_cargo("biosamples", 1) and _dock(flight, destination) and destination in flight.local_ports()
		and flight.station_services_available(), "A pilot can dock and open the commissioned port's services"):
		return
	var fined := flight.snapshot()
	if not _expect(flight.mining.cargo_amount("biosamples") == 0 and flight.customs_status().debt == 145
		and flight.customs_status().notice.port == destination and cold.restore(fined) and cold.docked == destination
		and cold.station_services_available() and cold.factions.owner(destination_system) == 0
		and cold.customs_status().debt == 145 and cold.customs_status().violations == 1,
		"Customs at a commissioned station removes the excess once and the original fine survives cold loading"):
		return
	var early := fined.duplicate(true)
	early.customs.notice.epoch = 0.0
	_expect(not Flight.new().restore(early), "A colony cannot issue a notice before commissioning")
	var foreign := fined.duplicate(true)
	foreign.customs.notice.authority = 1
	foreign.customs.debts = [0, 145]
	_expect(not Flight.new().restore(foreign), "A fixed-owner colony cannot issue fines for the opposing faction")
	var unfinished := checkpoint.duplicate(true)
	unfinished.customs = early.customs
	unfinished.customs.notice.port = in_transit.goal_port
	unfinished.customs.notice.authority = in_transit.id
	_expect(not Flight.new().restore(unfinished), "A surveyed station under construction cannot yet issue a notice")


func _test_legacy() -> void:
	var old := Flight.new().snapshot()
	old.schema = 79
	old.erase("faction_strategy")
	var pilot := Flight.new()
	_expect(pilot.restore(old) and pilot.credits == old.credits and pilot.system_id == old.system_id
		and pilot.faction_strategy_status().size() == 2 and pilot.snapshot().schema == Flight.SAVE_SCHEMA,
		"Schema 79 boots the new factions from the saved calendar without charging the pilot")


func _test_third_colony() -> void:
	var flight := Flight.new()
	flight._advance_world_calendar(5000.0)
	var progress := flight.faction_strategy_status()
	var stalled: Dictionary = progress[0]
	if not _expect(stalled.stage == "supply" and stalled.delivered.ore == stalled.requirements.ore
			and stalled.delivered.circuits < stalled.requirements.circuits and flight.market.stock(0, "circuits") == 0,
			"Normal freight leaves the third project short of circuits at its home depot"):
		return
	var missing := int(stalled.requirements.circuits) - int(stalled.delivered.circuits)
	var site := int(stalled.goal_port)
	# All earlier orders used their original depots. Test migration from the
	# old faction ledger in precisely the state where those orders once stalled.
	var old := flight.snapshot()
	old.faction_strategy.version = 1
	var resumed := Flight.new()
	if not _expect(resumed.restore(JSON.parse_string(JSON.stringify(old, "", true, true))),
			"The old half-built settlement remains eligible to purchase after upgrade"):
		return
	for _tick in range(50):
		var due := float(resumed.faction_strategy_status()[0].next_at)
		if due < 0.0 or due > 14400.0:
			break
		resumed._advance_world_calendar(due - resumed.orbit_time)
		var row: Dictionary = resumed.faction_strategy_status()[0]
		if row.shipment.is_empty():
			continue
		if not _expect(row.shipment.reserve and row.source_port != 0 and row.shipment.goods == {"circuits": missing}
				and row.shipment.cost == row.reserve_spent and not resumed.station_operational(site),
				"The sponsor pays for the actual missing circuits and waits for the alternative supplier"):
			return
		var loaded := Flight.new()
		if not _expect(loaded.restore(JSON.parse_string(JSON.stringify(resumed.snapshot(), "", true, true)))
				and loaded.faction_strategy_status() == resumed.faction_strategy_status(),
				"JSON restore preserves supplier, departure, freight fee and the faction's current priorities"):
			return
		resumed = loaded
		break
	flight._advance_world_calendar(14400.0 - flight.orbit_time)
	resumed._advance_world_calendar(14400.0 - resumed.orbit_time)
	var direct := flight.snapshot()
	var split := resumed.snapshot()
	_expect(direct.faction_strategy == split.faction_strategy and resumed.market.snapshot() == flight.market.snapshot()
		and resumed.credits == 0, "One calendar skip and two restarts yield the same budgets, shipments and markets without charging the pilot")
	for candidate in Catalog.strategy_colonies():
		_expect(resumed.station_operational(candidate.port) and resumed.factions.owner(candidate.system) in [0, 1],
			"All three stations commission autonomously with their original sponsor authority")
	_expect(resumed.faction_strategy_status()[0].reserve_trips == 1 and resumed.faction_strategy_status()[0].reserve_spent > 0
		and resumed.factions.owner(stalled.goal_system) == 0, "Buying elsewhere did not transfer ownership or pay twice")


func _jump(flight: Flight, destination: int) -> bool:
	if not Fixture.depart(flight):
		return false
	flight.change_throttle(0.18)
	for _frame in range(1800):
		if flight.jump_status(destination).ok:
			break
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not flight.start_jump():
		return false
	for _frame in range(360):
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if flight.jump_seconds_left <= 0.0:
			return flight.system_id == destination
	return false


func _dock(flight: Flight, port: int) -> bool:
	if not flight.select_target(port):
		return false
	flight.set_autopilot(true)
	for _frame in range(9600):
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if not flight.autopilot:
			return flight.docked == port
	return false


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

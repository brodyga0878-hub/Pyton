extends SceneTree
## Real mining, outbound and return jumps, construction while in the system,
## docking, trade and departure. Exercise the archive importer at each boundary.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Start := preload("res://scripts/thargoid_voyage.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const QUWAACK := 419885690
const MIACKCE := 419885686
const OPENING := 600.0
const ARCHIVE := "user://thargoid-voyage-test.zip"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	var port := -1
	for colony: Dictionary in Catalog.thargoid_colonies():
		if colony.system == MIACKCE:
			port = colony.port
			break
	if _expect(port >= 0, "Miackce has a station in the colony catalogue"):
		_test_voyage(port)
		_test_other_approaches()
	if FileAccess.file_exists(ARCHIVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVE))
	for failure: String in _failures:
		printerr(failure)
	print("Thargoid voyage: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_voyage(port: int) -> void:
	var pilot := Start.create()
	if not _expect(pilot != null and pilot.system_id == QUWAACK and pilot.scan_galaxy()
			and pilot.system_known(MIACKCE), "A fresh survey at Quwaack reveals Miackce"):
		return
	var moon := -1
	for site: int in Catalog.mines_for(QUWAACK):
		if Catalog.site(site).kind == "moon":
			moon = site
	if not _expect(moon >= 0 and _fly(pilot, moon) and pilot.landed_site == moon
			and pilot.mine_action(), "Land on the rotating moon and deploy the mining rig"):
		return
	var reserve := pilot.mining.reserve
	pilot.update(25.0, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.mine_action(), "The detached mining rig can be recalled"):
		return
	pilot.update(5.0, Vector2.ZERO, 0.0, false, false)
	var load := pilot.mining.cargo_amount("crystal")
	if not _expect(load > 1 and reserve - pilot.mining.reserve == load and pilot.dock_action()
			and _jump(pilot, MIACKCE) and pilot.mining.cargo_amount("crystal") == load,
			"Lift off with the extracted crystals and make a paid hyperspace jump"):
		return
	if not _expect(pilot.orbit_time < OPENING and pilot.target == Catalog.star_for(MIACKCE)
			and pilot.thargoid_level(port) == 0 and not pilot.station_operational(port)
			and port not in pilot.local_ports() and port not in pilot.local_targets()
			and not pilot.select_target(port), "Before completion the station cannot be selected or visited"):
		return
	pilot._advance_world_calendar(OPENING - 1.0 - pilot.orbit_time)
	pilot = _reload(pilot, "one second before opening")
	if pilot == null:
		return
	_check_opening_safety(pilot, port)
	pilot.update(1.1, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.thargoid_level(port) == 1 and pilot.station_operational(port)
			and port in pilot.local_ports() and port in pilot.local_targets() and not pilot.station_services_available(),
			"The new station appears while the pilot is in space without unlocking remote services"):
		return
	var hull := pilot.ship.hull
	if not _expect(_fly(pilot, port) and pilot.docked == port and pilot.ship.hull == hull
			and pilot.station_services_available() and pilot.position.is_equal_approx(pilot.docking_position(port))
			and pilot.velocity.is_equal_approx(pilot.target_velocity(port)),
			"Autopilot enters the moving dock without an impact and takes on the station velocity"):
		return
	pilot = _reload(pilot, "moored at the new station")
	if pilot == null or not _services(pilot, port):
		return
	if not _expect(pilot.dock_action() and pilot.departure_status().active and not pilot.station_services_available()
			and not pilot.market_trade("crystal", "sell", 1), "Departure clearance closes the station counters"):
		return
	pilot = _reload(pilot, "awaiting departure")
	if pilot == null:
		return
	if not _expect(pilot.departure_status().active and Fixture.await_departure(pilot)
			and pilot.docked < 0 and not pilot.landed, "Restored clearance actually launches the ship"):
		return
	_expect(_jump(pilot, QUWAACK) and pilot.system_id == QUWAACK and pilot.ship.hull == hull
			and Flight.new().restore(pilot.snapshot()), "The same ship can return to Quwaack and save there")


func _check_opening_safety(pilot: Flight, port: int) -> void:
	# A second pilot is coasting where the station will materialize. The game
	# must not turn a legal position into damage or an unrecoverable save.
	var probe := Flight.new()
	if not _expect(probe.restore(pilot.snapshot()), "Clone the unopened station checkpoint"):
		return
	probe.position = Orbit.sample(port, OPENING).position
	probe.velocity = Vector3.ZERO
	if not _expect(Flight.new().restore(probe.snapshot()), "The future station volume is clear before construction"):
		return
	var hull := probe.ship.hull
	probe.update(1.1, Vector2.ZERO, 0.0, false, false)
	_expect(probe.ship.hull == hull and probe.docked < 0 and probe.status_event == "thargoid_berth",
			"Warn the pilot instead of docking or damaging a ship inside the construction site")
	if not _expect(probe.thargoid_level(port) == 0 and probe._obstacle_at(probe.position) < 0,
			"An occupied construction site cannot acquire a solid station hull"):
		return
	probe = _reload(probe, "construction delayed by a nearby ship")
	if probe == null:
		return
	probe.change_throttle(0.18)
	probe.update(15.0, Vector2.ZERO, 0.0, false, false)
	if not _expect(probe.position.distance_to(probe.target_position(port)) > 110.0
			and not probe.station_operational(port), "Fly clear of the construction area before the next shift"):
		return
	probe._advance_world_calendar(OPENING + 300.0 - probe.orbit_time)
	_expect(probe.thargoid_level(port) == 1 and probe.station_operational(port)
			and probe.ship.hull == hull and Flight.new().restore(probe.snapshot()),
			"The next shift commissions the station after the pilot moves clear")


func _services(pilot: Flight, port: int) -> bool:
	var quote := pilot.market_quote("crystal", "sell", 1)
	var before := pilot.credits
	if not _expect(quote.ok and quote.cost > 0 and pilot.market_trade("crystal", "sell", 1)
			and pilot.credits == before + quote.cost and pilot.market.stock(port, "crystal") == quote.stock + 1,
			"A sale transfers a real crystal to the warehouse for the quoted price"):
		return false
	# This isolated wear fixture lets the repair test run even after a flawless approach.
	pilot.ship.apply_damage(2.0)
	var repair := pilot.service_offer("repair")
	before = pilot.credits
	if not _expect(repair.allowed and repair.cost == 2 * pilot.repair_unit_price()
			and pilot.service_action("repair") and pilot.ship.hull == 100.0 and pilot.credits == before - repair.cost
			and not pilot.service_action("repair"), "Repairs charge the quoted amount exactly once"):
		return false
	var buy := pilot.market_quote("ore", "buy", 1)
	before = pilot.credits
	if not _expect(buy.ok and pilot.market_trade("ore", "buy", 1) and pilot.mining.cargo_amount("ore") == 1
			and pilot.credits == before - buy.cost and pilot.market.stock(port, "ore") == buy.stock - 1,
			"The same counter supports purchases from the station inventory"):
		return false
	var cargo := pilot.mining.cargo_amount("crystal")
	var colony := pilot.thargoid_status()
	before = pilot.credits
	if not _expect(pilot.thargoid_action("deliver", port) and pilot.mining.cargo_amount("crystal") == cargo - 1,
			"A colony delivery consumes mined cargo independently of a market sale"):
		return false
	var changed := pilot.thargoid_status()
	return _expect(changed.trust == colony.trust + 1 and changed.crystal == colony.crystal + 1
			and pilot.credits > before and pilot.credits - before == colony.budget - changed.budget,
			"The reward comes from the colony budget and the colony receives the crystal")


func _test_other_approaches() -> void:
	# Individual approach fixtures for distant colonies. Only the main test
	# above travels between systems using the drive.
	var clock := Start.create()
	if clock == null:
		return
	clock._advance_world_calendar(36000.0)
	var state := clock.snapshot()
	for colony: Dictionary in Catalog.thargoid_colonies():
		var port: int = colony.port
		var pilot := Flight.new()
		if not _expect(pilot.restore(state) and pilot.thargoid_level(port) > 0,
				"%s has an active station in the late campaign" % colony.name):
			continue
		pilot.system_id = colony.system
		pilot.cartography.mark_discovered(colony.system, pilot.orbit_time)
		pilot.target = Catalog.star_for(colony.system)
		pilot.position = pilot.target_gate(pilot.target) + Vector3.BACK * Flight.ARRIVAL_OFFSET
		pilot.velocity = Vector3.ZERO
		if not _expect(_fly(pilot, port) and pilot.docked == port and pilot.ship.hull == 100.0,
				"Autopilot enters %s from the system arrival point" % colony.name):
			continue
		_expect(pilot.market_quote("ore", "buy", 1).listed and pilot.repair_unit_price() > 0
				and Flight.new().restore(pilot.snapshot()) and Fixture.depart(pilot),
				"%s has a market, repair tariff, restorable berth and working exit" % colony.name)


func _fly(pilot: Flight, site: int) -> bool:
	if not pilot.select_target(site):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 200):
		if not pilot.autopilot:
			return true
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _jump(pilot: Flight, destination: int) -> bool:
	if not pilot.plan_jump(destination):
		return false
	var fuel := pilot.ship.active_jump_fuel()
	var fare := pilot.jump_tariff(pilot.system_id, destination)
	pilot.change_throttle(0.18)
	for tick in range(60 * 30):
		if pilot.jump_status(destination).ok:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not pilot.start_jump():
		return false
	for tick in range(60 * 15):
		if pilot.system_id == destination:
			return fare > 0 and pilot.ship.active_jump_fuel() == fuel - fare
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _reload(pilot: Flight, when: String) -> Flight:
	var archive := Session.new().export_report(pilot.snapshot(), ARCHIVE)
	var cold := Flight.new()
	if not _expect(archive.ok and archive.flight_state_source == "live"
			and Import.load_file(ARCHIVE, cold.restore).error == OK
			and cold.system_id == pilot.system_id and cold.target == pilot.target and cold.docked == pilot.docked
			and cold.credits == pilot.credits and cold.mining.ore_hold == pilot.mining.ore_hold
			and is_equal_approx(cold.orbit_time, pilot.orbit_time), "Import the live ZIP " + when):
		return null
	return cold


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

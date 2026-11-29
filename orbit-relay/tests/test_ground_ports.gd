extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Frame := preload("res://scripts/flight_frame.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Session := preload("res://scripts/session_io.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")

const BODY := Catalog.GROUND_BODY
const PAD := Catalog.GROUND_PAD
const HANGAR := Catalog.GROUND_HANGAR
const ORBITAL := 10
const STEP := Fixture.STEP
const DEPARTURE_SAVE := "user://ground-hangar-departure.json"
const STREAMED_SAVE := "user://streamed-ground-port.json"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	var ship := _reach_velar()
	if ship != null:
		_test_closed_shutter(ship)
		_test_manual_pad(ship)
		_test_round_trip(ship)
	_test_streamed_berth(false)
	_test_streamed_berth(true)
	_test_streamed_port_migration()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STREAMED_SAVE))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(STREAMED_SAVE + ".previous"))
	print("Ground port integration: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_catalog() -> void:
	_expect(Catalog.PRE_GROUND_DESTINATION_COUNT == 87 and PAD == 87 and HANGAR == 88
		and Catalog.PRE_EXPANDED_DESTINATION_COUNT == 89 and Catalog.system(Catalog.VELAR_SYSTEM).arrival_port == ORBITAL
		and Catalog.ports_for(Catalog.VELAR_SYSTEM) == [10, 11, PAD, HANGAR],
		"New surface destinations append to the catalog without redirecting the existing orbital arrival")
	_expect(Catalog.site(PAD).name == "Откос" and Catalog.site(HANGAR).name == "Шлюз Лазури"
		and Catalog.is_port(PAD) and Catalog.is_port(HANGAR) and Catalog.is_mine_site(BODY)
		and Ground.body(PAD) == BODY and Ground.body(HANGAR) == BODY
		and not Ground.is_hangar(PAD) and Ground.is_hangar(HANGAR),
		"The two serviced ground ports differ from the retained free-landing moon")
	for port: int in [PAD, HANGAR]:
		var first := Orbit.sample(port, 0.0)
		var after := Orbit.sample(port, 14.0)
		var body := Orbit.sample(BODY, 14.0)
		var local: Vector3 = after.position - body.position
		var normal := Ground.basis(port, 14.0).z
		var velocity: Vector3 = body.velocity + Terrain.spin_velocity(BODY, local)
		_expect(Orbit.orbit_parent(port) == BODY and first.position.distance_to(Catalog.site(port).center) < 0.001
			and after.position.distance_to(first.position) > 0.05 and local.is_equal_approx(Ground.anchor_offset(port, 14.0))
			and normal.dot(local.normalized()) > 0.90 and after.velocity.is_equal_approx(velocity),
			"Surface port %d follows its host moon's moving position and terrain normal" % port)
	_expect(not Ground.local_hull(PAD, Vector3(6.0, 0.0, 2.0))
		and Ground.local_hull(HANGAR, Vector3(6.0, 0.0, 2.0))
		and not Ground.local_hull(HANGAR, Vector3(2.0, 0.0, 2.0)),
		"The open deck leaves the sky open while the enclosed berth has a narrow central aperture")
	_expect(Ground.hull_entry(PAD, Vector3(6.0, 0.0, 9.0), Vector3(6.0, 0.0, 2.0)) < 0.0
		and is_equal_approx(Ground.hull_entry(HANGAR, Vector3(6.0, 0.0, 9.0), Vector3(6.0, 0.0, 2.0)), 3.0 / 7.0)
		and is_equal_approx(Ground.hull_entry(HANGAR, Vector3(0.0, 0.0, 10.0), Vector3(0.0, 0.0, -3.0)), 11.6 / 13.0),
		"Ballistic prediction distinguishes the sky, the roof and the floor beyond the open corridor")
	var ship := Flight.new()
	var saved := ship.snapshot()
	_expect(saved.market.size() == 11 and saved.mining.reserves.size() == Catalog.DESTINATION_COUNT
		and ship.mining.reserve_at(BODY) == 192 and ship.mining.reserve_at(PAD) == 0 and ship.mining.reserve_at(HANGAR) == 0,
		"Ground markets get their own stocks while the existing moon remains the mining deposit")


func _reach_velar() -> Flight:
	var ship := Flight.new()
	if not _expect(ship.contract_action() and _autopilot_from_stop(ship, 1)
		and _until(ship, func() -> bool: return ship.docked == 1, 100.0)
		and ship.contract_action() and ship.deliveries == 1 and ship.credits == 240,
		"A real home courier flight earns market funds"):
		return null
	if not _expect(Fixture.depart(ship) and ship.plan_jump(Catalog.VELAR_SYSTEM),
		"Physically depart the home station and plan the old system"):
		return null
	ship.change_throttle(0.18)
	if not _expect(_until(ship, func() -> bool: return ship.jump_status(Catalog.VELAR_SYSTEM).ok, 14.0)
		and ship.start_jump() and _until(ship, func() -> bool: return ship.system_id == Catalog.VELAR_SYSTEM, 4.0)
		and ship.select_target(ORBITAL), "Fly a real paid jump into Velar with the orbital port still selected"):
		return null
	ship.set_autopilot(true)
	if not _expect(_until(ship, func() -> bool: return ship.docked == ORBITAL, 125.0),
		"Reach the original orbital berth using regular traffic clearance"):
		return null
	return ship


func _test_closed_shutter(docked: Flight) -> void:
	var ship := _copy(docked)
	if ship == null or not _expect(Fixture.depart(ship) and ship.select_target(HANGAR),
		"Enter normal airborne navigation to the destination hangar"):
		return
	var approach := _place_on_axis(ship, HANGAR, Ground.HANGAR_TOP + 0.04)
	ship.velocity -= approach * 12.0
	var hull := ship.ship.hull
	_tick(ship)
	var altitude := (ship.position - ship.docking_position(HANGAR)).dot(ship.station_axis(HANGAR))
	_expect(ship.docked < 0 and altitude >= Ground.HANGAR_TOP - 0.04 and ship.ship.hull == hull
		and not ship.dock_access_status(HANGAR).ready,
		"A physical inward sweep cannot pass a shut hatch")
	_place_on_axis(ship, HANGAR, 12.0)
	if not _expect(ship.dock_clearance_action() and ship.dock_access_status(HANGAR).phase == "queued",
		"The hangar takes a real traffic request and queues before moving its door"):
		return
	var opening_seen := false
	for _frame in range(ceili(13.0 / STEP)):
		var permit := ship.dock_access_status(HANGAR)
		if permit.ready:
			break
		opening_seen = opening_seen or (permit.phase == "opening" and permit.open_fraction > 0.0 and permit.open_fraction < 1.0)
		_tick(ship)
	if not _expect(opening_seen and ship.dock_access_status(HANGAR).ready,
		"Only a fully opened hangar becomes traversable"):
		return
	approach = _place_on_axis(ship, HANGAR, Ground.HANGAR_TOP + 0.04)
	ship.velocity -= approach * 12.0
	_tick(ship)
	altitude = (ship.position - ship.docking_position(HANGAR)).dot(ship.station_axis(HANGAR))
	_expect(altitude < Ground.HANGAR_TOP - 0.06 and ship.docked < 0
		and ship.ship.hull == hull, "The exact physical sweep crosses a fully authorized shutter without damage")
	_place_on_axis(ship, HANGAR, 2.5)
	ship.gear_deployed = true
	ship.gear_extension = 1.0
	_expect(ship.docking_guidance().ok and ship.dock_action() and ship.docked == HANGAR,
		"An aligned, authorized slow manual approach can capture the enclosed berth")


func _test_manual_pad(docked: Flight) -> void:
	var ship := _copy(docked)
	if ship == null or not _expect(Fixture.depart(ship) and ship.select_target(PAD),
		"Prepare a manual approach to the open terrace"):
		return
	_place_on_axis(ship, PAD, 2.5)
	var status := ship.docking_guidance()
	_expect(status.ground and not status.ground_hangar and not status.sync_available
		and not status.ok and status.awaiting_gear and not ship.gear_deployed
		and not ship.dock_action() and ship.gear_deployed and ship.docked < 0,
		"The normal manual docking action requests gear without teleporting onto the pad")
	if not _expect(_until(ship, func() -> bool: return ship.gear_extension >= 1.0, 4.0), "The actual gear animation reaches locked"):
		return
	_place_on_axis(ship, PAD, 2.5)
	_expect(ship.docking_guidance().ok and not ship.dock_clearance_action() and ship.dock_action()
		and ship.docked == PAD and ship.gear_extension == 1.0 and not ship.landed,
		"Manual open-pad capture requires landing gear and uses the serviced dock with no wait")
	_expect(not ship.gear_action() and ship.station_services_available(), "A surface-docked ship keeps its gear locked and opens services")


func _test_round_trip(ship: Flight) -> void:
	if not _expect(_autopilot_from_stop(ship, PAD), "Plan a route from orbital dock to the open terrace"):
		return
	if not _expect(_land_under_autopilot(ship, PAD, false), "Autopilot reaches the open site with gear and no shutter request"):
		return
	_expect(ship.docked == PAD and ship.landed_site == -1 and ship.gear_deployed and ship.gear_extension == 1.0
		and ship.station_services_available() and not ship.mine_action(), "Serviced open pad stays distinct from an off-port mining landing")
	var stock := ship.market.stock(PAD, "ice")
	var balance := ship.credits
	var quote := ship.market_quote("ice", "buy", 2)
	_expect(quote.ok and quote.cost > 0 and ship.market_trade("ice", "buy", 2)
		and ship.market.stock(PAD, "ice") == stock - 2 and ship.mining.cargo_amount("ice") == 2
		and ship.credits == balance - quote.cost, "Physical open-pad docking enables local stock trades and charges the exact quote")
	var fuel := ship.ship.fuel
	var fare := ship.service_offer("refuel")
	_expect(fuel < ship.ship.capacity() and fare.allowed and ship.service_action("refuel")
		and ship.ship.fuel > fuel, "The open surface port offers working fuel service")
	if not _expect(ship.select_target(HANGAR) and ship.dock_action() and ship.docked < 0 and ship.target == HANGAR,
		"Open-pad takeoff immediately releases the ship along its armed route"):
		return
	var outward := ship.station_axis(PAD)
	var relative := ship.velocity - ship.surface_velocity(PAD, ship.position)
	_expect(relative.dot(outward) > 5.0 and relative.slide(outward).length() < 0.08
		and not ship.station_services_available() and not ship.market_trade("ice", "buy", 1),
		"Takeoff follows the terrain normal with moving surface drift and disables station services")
	ship.set_autopilot(true)
	if not _expect(_land_under_autopilot(ship, HANGAR, true), "Fly between surface ports by the real gear, request, moving aperture and capture path"):
		return
	_expect(ship.docked == HANGAR and ship.gear_extension == 1.0 and ship.station_services_available()
		and ship.mining.cargo_amount("ice") == 2 and ship.market_quote("ice", "sell", 1).ok,
		"The enclosed ground berth recognizes the intact cargo and enables its independent services")
	_test_hangar_departure(ship)


func _test_hangar_departure(ship: Flight) -> void:
	if not _expect(ship.select_target(ORBITAL) and ship.dock_action() and ship.docked == HANGAR
		and ship.departure_status().active and not ship.station_services_available(),
		"A hangar requires a departure booking and closes station services immediately"):
		return
	_expect(not ship.service_action("refuel") and not ship.market_trade("ice", "sell", 1),
		"Outbound clearance cannot consume funds or cargo after the roster is locked")
	if not _expect(_until(ship, func() -> bool:
		return ship.departure_status().phase == "transit" and ship.departure_status().progress >= 0.45, 15.0),
		"Pass halfway through the actual active hangar departure"):
		return
	var snapshot := ship.snapshot()
	var departure := ship.departure_status()
	var position := ship.position
	var velocity := ship.velocity
	if not _expect(ship.dock_access_status(HANGAR).ready and ship.docked == HANGAR
		and snapshot.planned_target == ORBITAL and Session.save_state(snapshot, DEPARTURE_SAVE) == OK,
		"Save the live flight before it passes completely out of the shutter"):
		return
	var restored := Flight.new()
	if not _expect(restored.restore(Session.load_state(DEPARTURE_SAVE)) and restored.docked == HANGAR
		and restored.planned_target == ORBITAL and restored.departure_status().phase == "transit"
		and is_equal_approx(restored.departure_status().progress, departure.progress)
		and restored.position.is_equal_approx(position) and restored.velocity.is_equal_approx(velocity)
		and restored.gear_extension == ship.gear_extension and not restored.dock_action(),
		"Cold restore retains exact mid-exit trajectory, gear state, booked door and noncancellable crossing"):
		return
	var malformed := snapshot.duplicate(true)
	malformed.dock_access.port = PAD
	_expect(not Flight.new().restore(malformed), "Crossing a hangar cannot be restored with a permit for the open pad")
	if not _expect(Fixture.await_departure(restored) and restored.docked < 0 and restored.target == ORBITAL
		and restored.velocity.is_equal_approx(restored.surface_velocity(HANGAR, restored.position) + restored.station_axis(HANGAR) * 6.0)
		and restored.ship.hull == ship.ship.hull,
		"Continue the exact cold departure through the open hangar with no hull damage"):
		return
	restored.set_autopilot(true)
	_expect(_until(restored, func() -> bool: return restored.docked == ORBITAL, 120.0)
		and restored.gear_extension == 0.0 and restored.mining.cargo_amount("ice") == 2,
		"The released ship physically returns to the rotating orbital port and stows its landing gear")


func _test_streamed_berth(enclosed: bool) -> void:
	var ship := Flight.new()
	var destination := _find_streamed_berth(ship, enclosed)
	if not _expect(destination >= 0, "The radio neighborhood includes a streamed surface berth, enclosed=%s" % enclosed):
		return
	var system := Catalog.system_of_site(destination)
	var orbital: int = Catalog.ports_for(system).front()
	var star := Catalog.star_for(system)
	var body := Ground.body(destination)
	if not _expect(Catalog.is_streamed_port(orbital) and not Ground.is_port(orbital)
		and Ground.is_port(destination) and Ground.is_hangar(destination) == enclosed
		and Catalog.is_mine_site(body) and Catalog.system_of_site(body) == system
		and Orbit.orbit_parent(destination) == body,
		"The new berth uses the rotating surface of an actual local body and keeps the established orbital port"):
		return
	ship.credits = 1000
	var fuel := ship.ship.active_jump_fuel()
	var fare := ship.jump_tariff(Catalog.HOME_SYSTEM, system)
	if not _expect(not ship.system_known(system) and ship.scan_galaxy() and ship.plan_jump(system) and Fixture.depart(ship),
		"Ordinary radio discovery and physical departure prepare a paid jump to the ground-port system"):
		return
	var away := ship.target_position(0).direction_to(ship.position)
	ship.yaw = atan2(-away.x, -away.z)
	ship.pitch = asin(away.y)
	ship.change_throttle(0.18)
	if not _expect(_until(ship, func() -> bool: return ship.jump_status(system).ok, 24.0)
		and ship.start_jump() and _until(ship, func() -> bool: return ship.system_id == system, 8.0)
		and ship.target == star and ship.ship.active_jump_fuel() == fuel - fare,
		"Normal jump emergence and fuel charging still use the system's original primary"):
		return
	if not _expect(ship.select_target(orbital), "The earlier orbital berth is still selectable"):
		return
	ship.set_autopilot(true)
	if not _expect(_until(ship, func() -> bool: return ship.docked == orbital, 165.0) and ship.ship.hull == 100.0
		and _autopilot_from_stop(ship, destination),
		"Dock intact at the earlier orbital port and physically depart toward the surface"):
		return
	if not _expect(_land_under_autopilot(ship, destination, enclosed)
		and ship.ship.hull == 100.0 and ship.gear_status().locked and ship.landed_site == -1
		and ship.station_services_available() and not ship.mine_action(),
		"Autopilot tracks the descending berth, locks gear, obeys its actual hatch profile and lands intact (%s)" % ship.status_message):
		return
	var berth_before := ship.position
	var basis_before := Ground.basis(destination, ship.orbit_time)
	ship.update(0.5, Vector2.ZERO, 0.0, false, false)
	var berth_basis := Ground.basis(destination, ship.orbit_time)
	var host_offset := ship.position - ship.target_position(body)
	var host_velocity := ship.target_velocity(body) + Terrain.spin_velocity(body, host_offset)
	_expect(ship.position.distance_to(berth_before) > 0.05 and berth_basis.x.distance_to(basis_before.x) > 0.001
		and ship.position.is_equal_approx(ship.docking_position(destination))
		and ship.velocity.is_equal_approx(host_velocity) and (-ship.forward()).dot(berth_basis.z) > 0.9999,
		"The resting ship shares the position, normal and orbital plus rotational velocity of the moving ground berth")
	_expect(ship.survey_action(destination) and ship.body_dossier(destination).data.ground_body == body,
		"The live survey records the new surface port and its host")
	var commodity := _trade_and_refuel_streamed_berth(ship, destination)
	if not commodity.is_empty():
		_cold_streamed_lift(ship, destination, orbital, commodity, enclosed)


func _find_streamed_berth(ship: Flight, enclosed: bool) -> int:
	for system: int in Catalog.generated_systems_near(Catalog.HOME_SYSTEM, Catalog.GENERATED_SCAN_RANGE, true):
		if not Catalog.is_extended_system(system) or ship.jump_tariff(Catalog.HOME_SYSTEM, system) > ship.ship.active_jump_fuel():
			continue
		for port: int in Catalog.ports_for(system):
			if Catalog.is_streamed_surface_port(port) and Ground.is_hangar(port) == enclosed:
				return port
	return -1


func _trade_and_refuel_streamed_berth(ship: Flight, berth: int) -> String:
	var commodity := ""
	var buy := {}
	for good: String in Economy.GOODS:
		var quote := ship.market_quote(good, "buy", 2)
		if quote.ok and quote.cost > 0:
			commodity = good
			buy = quote
			break
	if not _expect(not commodity.is_empty(), "The serviced ground port offers a priced local commodity"):
		return ""
	var stock := ship.market.stock(berth, commodity)
	var funds := ship.credits
	if not _expect(ship.market_trade(commodity, "buy", 2) and ship.credits == funds - buy.cost
		and ship.market.stock(berth, commodity) == stock - 2,
		"Buying through the surface market debits the quote and its own warehouse"):
		return ""
	var sale := ship.market_quote(commodity, "sell", 1)
	if not _expect(sale.ok and ship.market_trade(commodity, "sell", 1)
		and ship.credits == funds - buy.cost + sale.cost and ship.market.stock(berth, commodity) == stock - 1
		and ship.mining.cargo_amount(commodity) == 1,
		"One unit sells back through that market and one remains aboard"):
		return ""
	var fee := ship.service_offer("jump_refuel")
	var before := ship.ship.active_jump_fuel()
	funds = ship.credits
	return commodity if _expect(fee.allowed and fee.cost > 0 and ship.service_action("jump_refuel")
		and ship.ship.active_jump_fuel() > before and ship.credits == funds - fee.cost,
		"Planetary berth services restore jump fuel at their normal quoted price") else ""


func _cold_streamed_lift(ship: Flight, berth: int, orbital: int, commodity: String, enclosed: bool) -> void:
	var cold := _restart_streamed_berth(ship)
	if not _expect(cold != null and cold.docked == berth and cold.gear_status().locked
		and cold.position.is_equal_approx(ship.position) and cold.velocity.is_equal_approx(ship.velocity)
		and cold.station_services_available() and cold.credits == ship.credits
		and cold.mining.cargo_amount(commodity) == 1 and cold.market.stock(berth, commodity) == ship.market.stock(berth, commodity)
		and is_equal_approx(cold.ship.active_jump_fuel(), ship.ship.active_jump_fuel()),
		"Cold berth restore keeps the physical ground pose, traded cargo, balance and fuel"):
		return
	if not _expect(cold.select_target(orbital) and cold.dock_action(), "Request the standard lift with the orbital route armed"):
		return
	if enclosed:
		var partly_open := func() -> bool:
			var status := cold.departure_status()
			return status.phase == "opening" and status.progress >= 0.35
		if not _expect(cold.docked == berth and not cold.station_services_available()
			and _until(cold, partly_open, 13.0),
			"The enclosed berth waits until the actual departure hatch is partly open"):
			return
		var restored := _restart_streamed_berth(cold)
		if not _expect(restored != null and restored.docked == berth and restored.planned_target == orbital
			and restored.departure_status().phase == "opening"
			and is_equal_approx(restored.departure_status().progress, cold.departure_status().progress)
			and Fixture.await_departure(restored),
			"Cold resume keeps the moving berth and partially open hangar lift, then completes normally"):
			return
		cold = restored
	var outward := cold.station_axis(berth)
	var relative := cold.velocity - cold.surface_velocity(berth, cold.position)
	_expect(cold.docked < 0 and not cold.landed and cold.target == orbital and cold.ship.hull == 100.0
		and cold.mining.cargo_amount(commodity) == 1
		and relative.dot(outward) > 5.0 and relative.slide(outward).length() < 0.1,
		"Ground lift inherits the moving surface and launches along the true normal with the planned course")


func _restart_streamed_berth(ship: Flight) -> Flight:
	if Session.save_state(ship.snapshot(), STREAMED_SAVE) != OK:
		return null
	var cold := Flight.new()
	return cold if cold.restore(Session.load_state(STREAMED_SAVE)) else null


func _test_streamed_port_migration() -> void:
	var pilot := Flight.new()
	var port := _find_streamed_berth(pilot, true)
	if not _expect(port >= 0 and Fixture.launch(pilot), "Prepare a schema 61 flight near a later ground hangar"):
		return
	var host := Ground.body(port)
	var system := Catalog.system_of_site(port)
	pilot.cartography.mark_discovered(system, 0.0)
	pilot.system_id = system
	pilot.target = host
	pilot.orbit_time = 240.0
	pilot.elapsed = 240.0
	pilot.freight.reset(pilot.orbit_time)
	pilot.frame.select(Frame.SYSTEM, pilot.local_targets())
	var platform := Ground.basis(port, pilot.orbit_time)
	var center := pilot.target_position(port)
	var overlap := center + platform * Vector3(6.0, 0.0, 2.0)
	pilot.position = overlap
	pilot.velocity = pilot.surface_velocity(port, overlap)
	var obsolete := pilot.snapshot()
	obsolete.schema = 61
	if not _expect(pilot._inside_hull(overlap, port) and not pilot._inside_hull(overlap, host),
		"The old airborne coordinate lies above the old terrain and inside only the new hangar shell"):
		return
	var cold := Flight.new()
	var gate := center + platform.z * float(Catalog.site(port).gate_offset)
	_expect(cold.restore(obsolete) and cold.position.is_equal_approx(gate)
		and cold.system_id == system and cold.target == host and not cold.landed and not cold._blocked(cold.position),
		"An older saved flight overlapping the new structure moves safely to the actual ground gate")
	var forged := obsolete.duplicate(true)
	forged.schema = Flight.SAVE_SCHEMA
	_expect(not Flight.new().restore(forged), "A current airborne save cannot claim the same impossible in-hull pose")
	var clear_position := gate + platform.z * 45.0
	pilot.position = clear_position
	pilot.velocity = Vector3(3.0, -1.0, 8.0)
	var clear := pilot.snapshot()
	clear.schema = 61
	_expect(cold.restore(clear) and cold.position.is_equal_approx(clear_position) and cold.velocity == pilot.velocity,
		"An unobstructed older saved flight keeps its position and momentum")
	forged = clear.duplicate(true)
	forged.target = port
	_expect(not Flight.new().restore(forged), "Schema 61 cannot name a newly introduced ground port as its target")
	_test_old_surface_footprint(pilot, port, host)


func _test_old_surface_footprint(pilot: Flight, port: int, host: int) -> void:
	var spin := Terrain.spin_basis(host, pilot.orbit_time)
	var platform := Ground.basis(port, pilot.orbit_time)
	var center := pilot.target_position(port)
	var old_ground := Ground.anchor_offset(port, pilot.orbit_time) - platform.z * Ground.BERTH_CLEARANCE
	var old_direction := (spin.transposed() * old_ground).normalized()
	pilot.mining.select_site(host)
	pilot.landed_site = host
	pilot.landing_direction = old_direction
	pilot.gear_extension = 1.0
	pilot.gear_deployed = true
	pilot._hold_landed_pose()
	if not _expect(Terrain.landable(host, old_direction)
		and Ground.covers(port, platform.transposed() * (pilot.position - center))
		and pilot.mine_action(), "The simulated schema 61 pilot had a valid landing and drill on the former bare patch"):
		return
	pilot.update(Rig.DEPLOY_SECONDS + 0.25, Vector2.ZERO, 0.0, false, false)
	var baseline := pilot.snapshot()
	baseline.schema = 61
	var cold := Flight.new()
	if not _expect(pilot.mining.phase == Rig.DRILLING and cold.restore(baseline) and cold.landed_site == host
		and cold.mining.phase == Rig.DRILLING and cold.mining.snapshot() == pilot.mining.snapshot(),
		"Migrating the old landed state preserves the existing attached drill and its phase"):
		return
	var anchor := cold.target_position(port)
	var frame := Ground.basis(port, cold.orbit_time)
	var expected_contact := cold.target_position(host) + Terrain.spin_basis(host, cold.orbit_time) * Terrain.contact(host, cold.landing_direction)
	_expect(not cold.landing_direction.is_equal_approx(old_direction) and Terrain.landable(host, cold.landing_direction)
		and cold.position.is_equal_approx(expected_contact)
		and not Ground.covers(port, frame.transposed() * (cold.position - anchor)),
		"The relocated landing remains on natural terrain clear of the new installation")
	var resource := str(Catalog.site(host).resource)
	var reserve := cold.mining.reserve_at(host)
	cold.update(float(Catalog.site(host).drill_seconds), Vector2.ZERO, 0.0, false, false)
	if not _expect(cold.mining.phase == Rig.READY and cold.mine_action(), "The migrated drill completes and can be recalled"):
		return
	cold.update(Rig.RETURN_SECONDS + 0.1, Vector2.ZERO, 0.0, false, false)
	_expect(cold.mining.cargo_amount(resource) == Rig.BATCH and cold.mining.reserve_at(host) == reserve - Rig.BATCH
		and cold.dock_action() and not cold.landed,
		"The pilot recovers one batch and safely lifts from the migrated patch")


func _land_under_autopilot(ship: Flight, port: int, hangar: bool) -> bool:
	var deploying := false
	var queued := false
	var opening := false
	var open := false
	for _frame in range(ceili(140.0 / STEP)):
		if ship.docked >= 0:
			break
		deploying = deploying or (ship.gear_deployed and ship.gear_extension < 1.0)
		var permit := ship.dock_access_status(port)
		queued = queued or permit.phase == "queued"
		opening = opening or permit.phase == "opening"
		open = open or permit.phase == "open"
		_tick(ship)
	return ship.docked == port and deploying and (queued and opening and open if hangar else not queued and not opening)


func _autopilot_from_stop(ship: Flight, port: int) -> bool:
	if not ship.select_target(port) or not Fixture.depart(ship):
		return false
	ship.set_autopilot(true)
	return ship.target == port and ship.autopilot


func _place_on_axis(ship: Flight, port: int, altitude: float) -> Vector3:
	var axis := ship.station_axis(port)
	ship.position = ship.docking_position(port) + axis * altitude
	ship.velocity = ship.surface_velocity(port, ship.position)
	ship.yaw = atan2(axis.x, axis.z)
	ship.pitch = clampf(asin(-axis.y), -Flight.MAX_PITCH, Flight.MAX_PITCH)
	ship.roll = ship.station_angle(port)
	return axis


func _copy(source: Flight) -> Flight:
	var ship := Flight.new()
	return ship if _expect(ship.restore(source.snapshot()), "Load an independent copy of the known good orbital berth") else null


func _until(ship: Flight, reached: Callable, timeout_seconds: float) -> bool:
	for _frame in range(ceili(timeout_seconds / STEP)):
		if reached.call():
			return true
		_tick(ship)
	return reached.call()


func _tick(ship: Flight) -> void:
	ship.update(STEP, Vector2.ZERO, 0.0, false, false)


func _expect(value: bool, description: String) -> bool:
	_checks += 1
	if not value:
		_failures.append("FAIL: " + description)
	return value

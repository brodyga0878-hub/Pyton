extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Galaxy := preload("res://scripts/streamed_galaxy.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_expect(Catalog.FIRST_RECURSIVE_MOON_SITE == 1764890044 and Catalog.FIRST_RECURSIVE_PORT_SITE == 1764890060
		and Catalog.FIRST_SETTLEMENT_SITE == 1764890068 and Catalog.GALAXY_SYSTEM_COUNT == 513937857,
		"Sixteen moons and eight settlements append stable IDs without changing galaxy addresses")
	_expect(not Catalog.is_recursive_moon(Catalog.FIRST_RECURSIVE_MOON_SITE - 1)
		and not Catalog.is_recursive_moon(Catalog.FIRST_RECURSIVE_PORT_SITE)
		and not Catalog.is_recursive_surface_port(Catalog.FIRST_RECURSIVE_PORT_SITE - 1)
		and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT), "Dense banks have exact strict bounds")
	for family in range(Galaxy.RED_FAMILY_COUNT):
		_test_family(family)
	_test_voyage()
	for failure: String in _failures:
		printerr(failure)
	print("Recursive settlements: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_family(family: int) -> void:
	var ordinal := Galaxy.red_family_ordinal(family)
	var system := Catalog.SYSTEM_COUNT + ordinal
	var primary := Catalog.DESTINATION_COUNT + ordinal * 3
	var secondary := Catalog.FIRST_STREAMED_RED_FAMILY_SITE + family * 2
	var planet := secondary + 1
	var old := Galaxy.build_system(ordinal, primary, -1, -1, -1, -1, -1, -1, -1, secondary)
	var targets := Catalog.targets_for(system)
	var unchanged: bool = targets.slice(0, 5) == old.system.targets
	for ordinal_in_system in range(5):
		var site := int(old.system.targets[ordinal_in_system])
		unchanged = unchanged and Catalog.site(site) == old.sites[ordinal_in_system]
	_expect(unchanged, "Every original five-body record and target order stays exact in family %d" % family)
	if family >= Galaxy.RECURSIVE_MOON_COUNT:
		_expect(targets == old.system.targets and Catalog.ports_for(system).is_empty(),
			"Outer half retains original no-moon and no-settlement structure")
		return
	var moon := Catalog.FIRST_RECURSIVE_MOON_SITE + family
	var has_port := family % 2 == 0
	_expect(targets.size() == 6 + int(has_port) and int(Catalog.system(system).recursive_moon) == moon
		and Catalog.system_of_site(moon) == system and Catalog.is_mine_site(moon),
		"Recursive moon belongs to its exact system and normal resource catalogue")
	_expect(Orbit.orbit_parent(moon) == planet and Orbit.orbit_parent(planet) == secondary
		and Orbit.orbit_parent(secondary) == primary,
		"Recursive tree traverses primary to secondary to planet to moon without cycles")
	var hill := Orbit.extrema(planet).x * pow(
		Orbit.body_gravity_parameter(planet) / (3.0 * Orbit.body_gravity_parameter(secondary)), 1.0 / 3.0)
	var lunar_state := Orbit.sample(moon, 0.0)
	var planet_state := Orbit.sample(planet, 0.0)
	var stellar_state := Orbit.sample(secondary, 0.0)
	var lunar_momentum: Vector3 = (lunar_state.position - planet_state.position).cross(
		lunar_state.velocity - planet_state.velocity).normalized()
	var planet_momentum: Vector3 = (planet_state.position - stellar_state.position).cross(
		planet_state.velocity - stellar_state.velocity).normalized()
	_expect(Orbit.extrema(moon).y < hill * 0.6 and lunar_momentum.dot(planet_momentum) < -0.9999,
		"Conservative Hill bound and opposite angular momenta support the circular retrograde hierarchy")
	var moon_gate := float(Catalog.site(moon).gate_offset)
	var moon_terrain := float(Catalog.site(moon).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
	var planet_terrain := float(Catalog.site(planet).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
	_expect(Orbit.extrema(moon).x - moon_gate > planet_terrain
		and float(Catalog.site(planet).gate_offset) - Orbit.extrema(moon).y > moon_terrain,
		"Moon approaches clear host terrain and the original host gate clears the satellite at every phase")
	var difference: Vector3 = Orbit.sample(moon, 12346.0).position - Orbit.sample(moon, 12344.0).position
	_expect((difference * 0.5).distance_to(Orbit.sample(moon, 12345.0).velocity) < 0.006
		and Orbit.orbit_points(moon, 12345.0).size() > 3,
		"Three moving ancestor velocities compose and match finite difference")
	if not has_port:
		_expect(Catalog.ports_for(system).is_empty() and not Catalog.system(system).has("settlement_port"),
			"Alternate moons have no settlement and do not advertise port services")
		return
	@warning_ignore("integer_division")
	var port := Catalog.FIRST_RECURSIVE_PORT_SITE + family / 2
	_expect(Catalog.ports_for(system) == [port] and Catalog.system_of_site(port) == system
		and Catalog.is_procedural_port(port) and Ground.is_port(port) and Ground.body(port) == moon
		and Orbit.orbit_parent(port) == moon, "Half the moons have a ground port attached to the moving surface")
	var spin := Terrain.spin_axis(moon)
	var berth_axis := Ground.basis(port, 0.0).z
	var tilt := acos(clampf(absf(spin.dot(lunar_momentum)), -1.0, 1.0))
	var polar_offset := acos(clampf(absf(berth_axis.dot(spin)), -1.0, 1.0))
	var cone := tilt + polar_offset
	_expect(cone < PI * 0.5 and Orbit.extrema(moon).x * cos(cone) > planet_terrain,
		"The polar berth's straight approach clears the host across all orbital and spin phases")
	var berth_state := Orbit.sample(port, 12345.0)
	var berth_difference: Vector3 = Orbit.sample(port, 12345.1).position - Orbit.sample(port, 12344.9).position
	_expect((berth_difference * 5.0).distance_to(berth_state.velocity) < 0.01
		and Vector3(berth_state.position).distance_to(Orbit.sample(moon, 12345.0).position) > 8.0,
		"Ground berth position and rotational velocity include the complete parent chain")


func _test_voyage() -> void:
	var flight := Flight.new()
	var system := Catalog.SYSTEM_COUNT + Galaxy.red_family_ordinal(0)
	_expect(flight.scan_galaxy() and flight.plan_jump(system) and Fixture.depart(flight),
		"The starter ship can discover and depart for the settlement")
	flight.change_throttle(0.18)
	if not _expect(_advance(flight, func() -> bool: return flight.jump_status(system).ok, 25.0)
		and flight.start_jump() and _advance(flight, func() -> bool: return flight.system_id == system, 8.0),
		"A paid jump reaches the nested system"):
		return
	_test_old_checkpoint(flight)
	var port := Catalog.FIRST_RECURSIVE_PORT_SITE
	var selected := flight.select_target(port)
	flight.set_autopilot(true)
	_expect(selected and flight.autopilot, "Docking autopilot accepts the new moving settlement")
	if not _expect(_advance(flight, func() -> bool: return not flight.autopilot, 330.0)
		and flight.docked == port and flight.ship.hull == 100.0,
		"Autopilot docks safely on the small moving moon through normal approach and clearance"):
		return
	_expect(flight.station_services_available() and flight.refuel_unit_price() > 0,
		"The nested settlement supplies station services")
	var stock := int(flight.market.stock(port, "ore"))
	var cargo := int(flight.mining.cargo_amount("ore"))
	_expect(flight.mining.insert_cargo("ore", 1), "The test cargo fits the ordinary hold")
	var quote := flight.market_quote("ore", "sell", 1)
	var credits := flight.credits
	_expect(quote.ok and flight.market_trade("ore", "sell", 1) and flight.credits == credits + int(quote.cost)
		and flight.mining.cargo_amount("ore") == cargo and flight.market.stock(port, "ore") == stock + 1,
		"An accepted sale conserves cargo, market stock and money")
	var dossier := Dossier.read(flight, system)
	_expect(dossier.population_range == Vector2i(18, 36) and "назем" in str(dossier.population),
		"The dossier identifies the lunar surface settlement")
	var cold := Flight.new()
	_expect(cold.restore(JSON.parse_string(JSON.stringify(flight.snapshot()))) and cold.docked == port
		and cold.station_services_available() and cold.market.stock(port, "ore") == stock + 1,
		"Cold save preserves the ground berth and changed procedural market")
	_expect(Fixture.depart(cold) and cold.docked < 0 and cold.ship.hull == 100.0,
		"Normal launch leaves the moving lunar settlement with intact controls")


func _test_old_checkpoint(flight: Flight) -> void:
	var original := flight.snapshot()
	var state: Dictionary = JSON.parse_string(JSON.stringify(original))
	state.schema = 72
	var moon := Catalog.FIRST_RECURSIVE_MOON_SITE
	var port := Catalog.FIRST_RECURSIVE_PORT_SITE
	var center: Vector3 = Orbit.sample(moon, flight.orbit_time).position
	state.position = [center.x, center.y, center.z]
	state.velocity = [0.0, 0.0, 0.0]
	var cold := Flight.new()
	_expect(cold.restore(state) and not cold._inside_hull(cold.position, moon, cold.orbit_time)
		and not cold._inside_hull(cold.position, port, cold.orbit_time) and cold.ship.hull == flight.ship.hull,
		"A pre-73 cruise checkpoint moves outside the new moon and deck without hull loss")
	var old: Dictionary = JSON.parse_string(JSON.stringify(original))
	old.schema = 72
	var forged := old.duplicate(true)
	forged.target = moon
	_expect(not Flight.new().restore(forged), "Older schemas cannot select an address that did not exist")
	var landed := old.duplicate(true)
	landed.landed_site = moon
	_expect(not Flight.new().restore(landed), "Older schemas cannot claim a landing on the new moon")
	var docked := old.duplicate(true)
	docked.docked = port
	docked.target = port
	_expect(not Flight.new().restore(docked), "Older schemas cannot claim the new settlement berth")
	_expect(flight.snapshot() == original, "Migration validation never mutates the live flight")


func _advance(flight: Flight, done: Callable, seconds: float) -> bool:
	for _tick in range(ceili(seconds / Fixture.STEP)):
		if done.call():
			return true
		flight.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return done.call()


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

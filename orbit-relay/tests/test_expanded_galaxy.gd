extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Gravity := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const HOME := Catalog.HOME_SYSTEM
const STEP := Fixture.STEP

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_catalog()
	_test_schema_45()
	_test_round_trip()
	_test_coordinate_catalog()
	_test_streamed_moon_bank()
	_test_streamed_companion_bank()
	_test_streamed_port_bank()
	_test_flyby_bank()
	_test_streamed_surface_port_bank()
	_test_streamed_gas_giant_bank()
	_test_streamed_gas_moon_bank()
	_test_schema_57_cruise()
	_test_schema_58_cruise()
	_test_schema_59_cruise()
	_test_center_corridor()
	_test_streamed_round_trip()
	for failure: String in _failures:
		printerr(failure)
	print("Expanded galaxy integration: %d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _test_catalog() -> void:
	_expect(Catalog.PRE_EXPANDED_SYSTEM_COUNT == 24 and Catalog.PRE_ATLAS_SYSTEM_COUNT == 96
		and Catalog.PRE_EXPANDED_DESTINATION_COUNT == 89 and Catalog.PRE_ATLAS_DESTINATION_COUNT == 305,
		"The previous expansion still occupies its original system and target IDs")
	_expect(Catalog.PRE_REACH_SYSTEM_COUNT == 512 and Catalog.PRE_RICH_SYSTEMS_DESTINATION_COUNT == 1553
		and Catalog.PRE_REACH_DESTINATION_COUNT == 1585 and Catalog.SYSTEM_COUNT == 1024
		and Catalog.DESTINATION_COUNT == 3197,
		"The outer reach appends 512 systems and preserves all 1,585 historical catalog IDs")
	var names := {}
	var targets := {}
	var sectors := {}
	for system in range(Catalog.SYSTEM_COUNT):
		var known: Array[int] = []
		for candidate in range(Catalog.AUTHORED_SYSTEM_COUNT, Catalog.SYSTEM_COUNT):
			if candidate != system and Catalog.jump_distance(system, candidate) <= Catalog.GENERATED_SCAN_RANGE:
				known.append(candidate)
		_expect(Catalog.generated_systems_near(system, Catalog.GENERATED_SCAN_RANGE) == known,
			"Indexed 3D radio lookup matches an exhaustive scan for system %d" % system)
		var row := Catalog.system(system)
		_expect(not names.has(row.name) and not Catalog.targets_for(system).is_empty(),
			"Every system has a distinct name and local objects")
		names[row.name] = true
		for target: int in Catalog.targets_for(system):
			_expect(not targets.has(target) and Catalog.system_of_site(target) == system and not Catalog.site(target).is_empty(),
				"Every local target has one stable owner and valid data")
			targets[target] = true
		if system >= Catalog.PRE_EXPANDED_SYSTEM_COUNT:
			var sector := Catalog.sector_coordinates(system)
			if system < Catalog.PRE_ATLAS_SYSTEM_COUNT:
				sectors[sector] = true
			var planet: int = row.mines[0]
			var ephemeris := Orbit.sample(planet, 123.0)
			_expect(row.sector == sector and row.targets.size() in [3, 4] and row.ports.is_empty()
				and row.arrival_target == row.star and Orbit.period(planet) > 0.0
				and ephemeris.position.is_finite() and not Vector3(ephemeris.velocity).is_zero_approx(),
				"The generated system has a navigable primary and orbiting survey targets")
	var permanent_targets := targets.keys().filter(func(site: int) -> bool: return not Catalog.is_strategy_port(site))
	_expect(permanent_targets.size() == Catalog.DESTINATION_COUNT and targets.size() == Catalog.DESTINATION_COUNT + Catalog.STRATEGY_COLONIES.size()
		and sectors.size() == 72, "The catalogue preserves all original destination IDs and gives each strategic port one separate index")
	var reachable: Array[int] = [HOME, Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM]
	var queue := 0
	var capacity := Flight.new().ship.jump_capacity()
	while queue < reachable.size():
		var origin := reachable[queue]
		queue += 1
		for neighbor: int in Catalog.generated_systems_near(origin, Catalog.GENERATED_SCAN_RANGE):
			if neighbor not in reachable and Catalog.jump_cost(origin, neighbor) <= capacity:
				reachable.append(neighbor)
	_expect(reachable.size() == Catalog.SYSTEM_COUNT - 2
		and Catalog.HEATHER_SYSTEM not in reachable and Catalog.LIMIT_SYSTEM not in reachable,
		"Every exploration sector is connected by radio and ordinary jump range while authored expeditions keep their own unlocks")


func _test_schema_45() -> void:
	var old := Flight.new().snapshot()
	old.schema = 45
	Fixture.remove_expanded_market_from_legacy(old)
	old.mining.reserves.resize(Catalog.PRE_EXPANDED_DESTINATION_COUNT)
	var first := Catalog.AUTHORED_SYSTEM_COUNT
	old.cartography.systems = [{"system": first, "epoch": 0.0}]
	old.mining.reserves[2] -= 12
	var restored := Flight.new()
	if not _expect(restored.restore(old), "A release 0.91 payload migrates with its original deposit and discovered systems"):
		return
	var fresh := Catalog.PRE_EXPANDED_SYSTEM_COUNT
	var new_planet: int = Catalog.mines_for(fresh)[0]
	_expect(restored.known_systems() == [HOME, Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM, first]
		and restored.mining.reserve_at(2) == old.mining.reserves[2]
		and restored.mining.reserve_at(new_planet) == int(Catalog.site(new_planet).reserve)
		and restored.snapshot().schema == Flight.SAVE_SCHEMA and not restored.system_known(fresh),
		"Legacy chart visibility is retained and newly introduced reserves start untouched")
	var before := restored.snapshot()
	var forged := old.duplicate(true)
	forged.cartography.systems.append({"system": fresh, "epoch": 0.0})
	_expect(not restored.restore(forged) and restored.snapshot() == before,
		"A legacy payload cannot introduce a discovered system beyond its original catalog range")
	forged = old.duplicate(true)
	forged.mining.reserves.append(0)
	_expect(not restored.restore(forged) and restored.snapshot() == before,
		"Appending reserve slots to an older schema cannot partially change the active flight")


func _test_round_trip() -> void:
	var flight := Flight.new()
	var outbound: Array[int] = [Catalog.AUTHORED_SYSTEM_COUNT]
	for x in [-2, -3, -4]:
		for system in range(Catalog.PRE_EXPANDED_SYSTEM_COUNT, Catalog.SYSTEM_COUNT):
			if Catalog.sector_coordinates(system) == Vector2i(x, 0):
				outbound.append(system)
				break
	if not _expect(outbound.size() == 4 and Fixture.depart(flight), "Begin a physical voyage west from the starter berth"):
		return
	var previous := HOME
	for system in outbound:
		if not _expect(flight.scan_galaxy() and flight.system_known(system) and flight.plan_jump(system)
			and _travel(flight, system, 0 if previous == HOME else Catalog.star_for(previous)),
			"Radio discover, refuel and physically jump from sector system %d to %d" % [previous, system]):
			return
		previous = system
	var frontier: int = outbound.back()
	var planet: int = Catalog.mines_for(frontier)[0]
	var resource: String = Catalog.site(planet).resource
	var reserve := flight.mining.reserve_at(planet)
	if not _expect(_approach(flight, planet) and flight.landed_site == planet and flight.survey_action(planet)
		and flight.mine_action() and _advance(flight, func() -> bool: return flight.mining.phase == Rig.READY, 25.0)
		and flight.mine_action() and _advance(flight, func() -> bool: return flight.mining.phase == Rig.STOWED, 6.0)
		and flight.mining.cargo_amount(resource) == Rig.BATCH and flight.mining.reserve_at(planet) == reserve - Rig.BATCH,
		"Land, survey and mine a body at the western edge of the expanded region"):
		return
	var save_path := "user://expanded-galaxy-route.json"
	var cold := Flight.new()
	if not _expect(Session.save_state(flight.snapshot(), save_path) == OK and cold.restore(Session.load_state(save_path))
		and cold.landed_site == planet and cold.body_dossier(planet).known
		and cold.mining.reserve_at(planet) == reserve - Rig.BATCH and cold.plan_route(HOME) and cold.dock_action(),
		"Cold restart on a new world preserves the survey and cargo, and accepts a return route"):
		return
	var return_legs := 0
	while cold.system_id != HOME and return_legs < 12:
		var next := cold.jump_target
		if not _expect(next >= 0 and _travel(cold, next, Catalog.star_for(cold.system_id)),
			"Refuel as needed and physically fly the next persisted return leg"):
			return
		return_legs += 1
	_expect(cold.system_id == HOME and return_legs >= 3 and _approach(cold, 0) and cold.docked == 0
		and cold.mining.cargo_amount(resource) == Rig.BATCH and cold.ship.hull == 100.0,
		"Return from the new frontier to the original dock with surveyed minerals and full hull")


func _test_coordinate_catalog() -> void:
	var center := Catalog.GALAXY_CENTER_SECTOR
	var center_id := Catalog.GALAXY_CENTER_SYSTEM
	var bounds := Catalog.GALAXY_BOUNDS
	var first := bounds.position
	var last := bounds.end - Vector2i.ONE
	_expect(bounds == Rect2i(-5912, -5413, 8192, 8192) and center == Vector2i(-1816, -1317),
		"The campaign origin maps to cell (5912, 5413) and the core to (4096, 4096)")
	_expect(Catalog.STREAMED_SYSTEM_LIMIT == 513933476 and Catalog.sector_coordinates(center_id) == center
		and Catalog.is_extended_system(center_id) and Catalog.system(center_id).name == "Quena" and Catalog.stars_for(center_id).size() == 2,
		"The same-scale extension has a stable address for its own central system")
	for corner: Vector2i in [first, Vector2i(last.x, first.y), Vector2i(first.x, last.y), last,
			first - Vector2i.ONE, bounds.end]:
		_expect(Catalog.galaxy_sector_count(corner) == 0 and Catalog.sector_system_ids(corner).is_empty(),
			"Empty corners and out-of-bounds sectors contain no synthetic stars at %s" % corner)
	# Explicit samples of the density grid, independent of the runtime index.
	var peak := Vector2i(-597, -3058)
	_expect(Catalog.galaxy_sector_count(center) == 22 and Catalog.galaxy_sector_count(peak) == 62,
		"The central address and a dense region retain their distinct populations")
	var edges := {
		Vector2i(-5886, -807): Vector2i.LEFT, Vector2i(2182, -1447): Vector2i.RIGHT,
		Vector2i(-3025, -5270): Vector2i.UP, Vector2i(-796, 2697): Vector2i.DOWN,
	}
	var sectors := [center, Vector2i.ZERO, peak]
	for edge: Vector2i in edges:
		var outside: Vector2i = edge + edges[edge]
		_expect(Catalog.galaxy_sector_count(edge) == 1 and Catalog.galaxy_sector_count(outside) == 0
			and Catalog.sector_system_ids(outside).is_empty(),
			"A final occupied sector borders the empty rim at %s" % edge)
		sectors.append(edge)
	for sector: Vector2i in sectors:
		var systems := Catalog.sector_system_ids(sector)
		var streamed := systems.filter(func(id: int) -> bool: return Catalog.is_extended_system(id))
		if not _expect(systems.size() == Catalog.galaxy_sector_count(sector) and not streamed.is_empty(),
			"Each requested sector matches its density count"):
			continue
		var id := int(streamed.back())
		var targets := Catalog.targets_for(id)
		var ordinal := id - Catalog.SYSTEM_COUNT
		var inhabited := Streamed.port_index(ordinal) >= 0
		var has_giant := ordinal >= 37 and (ordinal - 37) % 96 == 0
		var has_gas_moon := ordinal >= 37 and (ordinal - 37) % 384 == 0
		var settlement := Streamed.settlement_index(ordinal)
		var settlement_ports := 1 if settlement == 0 else 2 if settlement == 1 else 0
		var count := settlement_ports + 3 + 2 * int(inhabited) + int(ordinal % 3 == 1) + int(ordinal % 24 == 2) + int(has_giant) + int(has_gas_moon) + int(Streamed.rocky_moon_index(ordinal) >= 0) + 2 * int(Streamed.red_family_index(ordinal) >= 0) + int(Streamed.recursive_moon_index(ordinal) >= 0) + int(Streamed.recursive_port_index(ordinal) >= 0)
		_expect(Catalog.sector_coordinates(id) == sector and targets.size() == count
			and Catalog.ports_for(id).size() == 2 * int(inhabited) + settlement_ports
			and targets.all(func(site: int) -> bool: return Catalog.is_site_id(site) and Catalog.system_of_site(site) == id),
			"Streamed targets have stable IDs and owners including near the edge")
	_expect(not Catalog.is_system_id(Catalog.SYSTEM_ID_LIMIT) and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT),
		"Coordinates beyond the address limits cannot enter saves or routes")


func _test_streamed_moon_bank() -> void:
	var first_moon := Catalog.FIRST_STREAMED_MOON_SITE
	var last_moon := Catalog.FIRST_STREAMED_COMPANION_SITE - 1
	_expect(first_moon == 1541804973 and last_moon == 1713115789 and Streamed.MOON_COUNT == 171310817,
		"The supplemental moon range retains its schema-58 bounds")
	_expect(Catalog.STREAMED_SITE_LIMIT == 1541800553
		and Catalog.system_of_site(Catalog.STREAMED_SITE_LIMIT) == Catalog.SOLAR_SYSTEM
		and Catalog.system_of_site(first_moon - 1) == Catalog.SYSTEM_ID_LIMIT - 1
		and Catalog.site(first_moon - 1).kind == "star" and not Catalog.is_streamed_moon(first_moon - 1),
		"Solar and named-star addresses remain unchanged immediately before the moon bank")
	_expect(Catalog.system_of_site(first_moon) == Catalog.SYSTEM_COUNT + 1
		and Catalog.system_of_site(last_moon) == Catalog.SYSTEM_COUNT + 513932449,
		"The first and last supplementary IDs resolve to their owning streamed systems")
	_expect(not Catalog.is_streamed_moon(last_moon + 1) and Catalog.is_streamed_companion(last_moon + 1)
		and Catalog.site(last_moon).kind == "moon",
		"The moon range ends before the supplementary star IDs")

	for ordinal: int in [0, 1, 2, 37, 133, 513932389, 513932448, 513932449, 513932450, 513932451]:
		var system := Catalog.SYSTEM_COUNT + ordinal
		var first := Catalog.DESTINATION_COUNT + 3 * ordinal
		var targets := Catalog.targets_for(system).filter(func(id: int) -> bool: return not Catalog.is_streamed_rocky_moon(id))
		_expect(targets.slice(0, 3) == [first, first + 1, first + 2]
			and Catalog.system_of_site(first + 2) == system
			and Catalog.site(first).kind == "star" and Catalog.site(first + 1).kind == "planet"
			and Catalog.site(first + 2).kind == "asteroid",
			"The original target positions and ownership are unchanged for ordinal %d" % ordinal)
		if ordinal % 3 != 1:
			_expect(Streamed.moon_index(ordinal) == -1 and not Catalog.is_streamed_moon(int(targets.back())),
				"A streamed ordinal outside the lunar population cannot claim a moon")
			continue
		@warning_ignore("integer_division")
		var moon := first_moon + (ordinal - 1) / 3
		var has_giant := ordinal >= 37 and (ordinal - 37) % 96 == 0
		var has_gas_moon := ordinal >= 37 and (ordinal - 37) % 384 == 0
		_expect(targets.size() == 4 + int(has_giant) + int(has_gas_moon) and targets[3] == moon and Catalog.is_streamed_moon(moon)
			and Catalog.site(moon).kind == "moon" and Catalog.system_of_site(moon) == system
			and Orbit.orbit_parent(moon) == first + 1 and moon in Catalog.mines_for(system)
			and moon in Catalog.system(system).survey_sites,
			"The appended moon is a survey and landing destination around its original planet")

	var first_owner := Catalog.system_of_site(first_moon)
	var stored_site := Catalog.site(first_moon)
	var stored_targets := Catalog.targets_for(first_owner)
	for ordinal in range(2, 2 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	_expect(Catalog.site(first_moon) == stored_site and Catalog.targets_for(first_owner) == stored_targets,
		"Evicting and rebuilding a streamed system leaves lunar data and its address identical")


func _test_streamed_companion_bank() -> void:
	var first_companion := Catalog.FIRST_STREAMED_COMPANION_SITE
	var last_companion := Catalog.FIRST_STREAMED_PORT_SITE - 1
	_expect(first_companion == 1713115790 and Catalog.FIRST_STREAMED_PORT_SITE == 1734529643
		and Streamed.COMPANION_COUNT == 21413853 and last_companion < 2147483647,
		"The dense companion range fits 32-bit site IDs and begins after the saved moon range")
	_expect(Catalog.system_of_site(first_companion) == Catalog.SYSTEM_COUNT + 2
		and Catalog.system_of_site(last_companion) == Catalog.SYSTEM_COUNT + 513932450
		and Streamed.companion_index(513932450) == Streamed.COMPANION_COUNT - 1,
		"The first and last companions map back to their original system addresses")
	_expect(Streamed.companion_index(1) == -1 and Streamed.companion_index(513932451) == -1
		and Streamed.companion_ordinal(-1) == -1 and Streamed.companion_ordinal(Streamed.COMPANION_COUNT) == -1
		and not Catalog.is_streamed_companion(first_companion - 1)
		and not Catalog.is_streamed_companion(last_companion + 1)
		and Catalog.is_streamed_port(last_companion + 1),
		"Neighbors and out-of-range inputs cannot claim a companion")

	for index: int in [0, 1, 1200, 21413852]:
		var ordinal := 2 + index * 24
		var system := Catalog.SYSTEM_COUNT + ordinal
		var primary := Catalog.DESTINATION_COUNT + 3 * ordinal
		var companion := first_companion + index
		_expect(Streamed.moon_index(ordinal) == -1 and Streamed.companion_index(ordinal) == index
			and Streamed.companion_ordinal(index) == ordinal and Catalog.system_of_site(companion) == system
			and Catalog.targets_for(system) == [primary, primary + 1, primary + 2, companion]
			and Catalog.stars_for(system) == [primary, companion] and Catalog.mines_for(system) == [primary + 1, primary + 2]
			and Catalog.star_for(system) == primary and int(Catalog.system(system).arrival_target) == primary,
			"The pair appends exactly one star and keeps the three original targets and arrival star")
		var orbit := Orbit.extrema(companion)
		var asteroid_path := Orbit.extrema(primary + 2)
		var asteroid_gate := float(Catalog.site(primary + 2).gate_offset)
		_expect(Catalog.is_star(companion) and Orbit.orbit_parent(companion) == primary
			and Orbit.period(companion) > 0.0 and Orbit.period(primary) == 0.0
			and Catalog.stellar_clearance(companion) < Catalog.SCOOP_OUTER
			and orbit.x > 2.0 * Catalog.SCOOP_OUTER
			and orbit.x > asteroid_path.y + asteroid_gate + Catalog.SCOOP_OUTER
			and orbit.x > Orbit.extrema(primary + 1).y + float(Catalog.site(primary + 1).gate_offset) + Catalog.SCOOP_OUTER,
			"The companion's entire collection band clears the primary and both old approach gates")
	var record := Catalog.site(first_companion)
	for ordinal in range(1000, 1000 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	_expect(Catalog.site(first_companion) == record,
		"The same companion record is reconstructed after eviction")


func _test_streamed_port_bank() -> void:
	var first_port := Catalog.FIRST_STREAMED_PORT_SITE
	var bounds := Streamed.PORT_BOUNDS
	_expect(first_port == 1734529643 and Catalog.FIRST_FLYBY_SITE == 1734529724
		and Streamed.PORT_COUNT == 81 and bounds == Rect2i(-4, -4, 9, 9),
		"The dense station bank appends exactly 81 near-home addresses after the saved companion range")
	_expect(not Catalog.is_streamed_port(first_port - 1) and Catalog.is_streamed_companion(first_port - 1)
		and not Catalog.is_streamed_port(Catalog.FIRST_FLYBY_SITE) and Catalog.is_flyby(Catalog.FIRST_FLYBY_SITE)
		and Streamed.port_ordinal(-1) == -1 and Streamed.port_ordinal(Streamed.PORT_COUNT) == -1
		and Streamed.port_index(0) == -1 and Streamed.port_index(Streamed.SYSTEMS) == -1,
		"The station addresses have disjoint limits and leave the core untouched")
	for index in range(Streamed.PORT_COUNT):
		@warning_ignore("integer_division")
		var sector := bounds.position + Vector2i(index % bounds.size.x, index / bounds.size.x)
		var ordinal := Streamed.port_ordinal(index)
		var system := Catalog.SYSTEM_COUNT + ordinal
		var primary := Catalog.DESTINATION_COUNT + 3 * ordinal
		var port := first_port + index
		var surface_port := Catalog.FIRST_STREAMED_SURFACE_PORT_SITE + index
		var row := Catalog.system(system)
		var site := Catalog.site(port)
		_expect(Streamed.port_index(ordinal) == index and Streamed.moon_index(ordinal) == -1
			and Streamed.companion_index(ordinal) == -1 and Catalog.sector_coordinates(system) == sector
			and Catalog.system_of_site(port) == system and Catalog.is_streamed_port(port) and Catalog.is_port(port)
			and Catalog.targets_for(system).filter(_before_dos) == [primary, primary + 1, primary + 2, port, surface_port]
			and Catalog.ports_for(system).filter(_before_dos) == [port, surface_port] and Catalog.stars_for(system).filter(_before_dos) == [primary]
			and row.arrival_port == port and row.arrival_target == primary,
			"Near-home sector %s retains its orbital dock and original three addresses" % str(sector))
		var port_path := Orbit.extrema(port)
		var port_gate := float(site.gate_offset)
		var asteroid_gate := float(Catalog.site(primary + 2).gate_offset)
		_expect(Orbit.orbit_parent(port) == primary and Orbit.period(port) > 0.0 and absf(site.spin) > 0.0
			and port_path.x - port_gate > Catalog.SCOOP_OUTER
			and port_path.x - port_gate - Orbit.extrema(primary + 2).y - asteroid_gate > 215.0,
			"The rotating station in sector %s clears the original star and asteroid approaches" % str(sector))
		var candidates := Catalog.sector_system_ids(sector)
		_expect(candidates.filter(func(candidate: int) -> bool:
			return Catalog.ports_for(candidate).any(Catalog.is_streamed_port)) == [system],
			"The orbital and surface port pair occupies a unique slot within sector %s" % str(sector))
	var recorded := Catalog.site(first_port)
	for ordinal in range(1000, 1000 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	_expect(Catalog.site(first_port) == recorded, "Evicting the generated station leaves a stable dock record")


func _test_flyby_bank() -> void:
	const CYCLE_SECONDS := 10800.0
	const CLOCK_LIMIT := 3155760000.0
	const LAST_CYCLE := 292200
	var first := Catalog.FIRST_FLYBY_SITE
	var limit := Catalog.FIRST_STREAMED_SURFACE_PORT_SITE
	_expect(first == 1734529724 and limit == 1758198005
		and limit - first == (LAST_CYCLE + 1) * Streamed.PORT_COUNT
		and Catalog.SITE_ID_LIMIT < 2147483647,
		"The flyby range appends 81 scheduled IDs per cycle after all previous addresses")
	_expect(Catalog.is_streamed_port(first - 1) and not Catalog.is_flyby(first - 1)
		and Catalog.is_flyby(first) and Catalog.is_flyby(limit - 1)
		and not Catalog.is_flyby(limit) and Ground.is_port(limit)
		and not Catalog.is_flyby(Catalog.SITE_ID_LIMIT) and Catalog.system_of_site(Catalog.SITE_ID_LIMIT) == -1
		and Catalog.site(Catalog.SITE_ID_LIMIT).is_empty()
		and Catalog.flyby_open_time(first - 1) == -1.0 and Catalog.flyby_close_time(Catalog.SITE_ID_LIMIT) == -1.0,
		"Orbital ports, flybys, surface ports and out-of-range addresses remain mutually exclusive")
	_expect(Catalog.flyby_for(HOME, 5400.0) == -1
		and Catalog.flyby_for(Catalog.SOLAR_SYSTEM, 5400.0) == -1
		and Catalog.flyby_for(Catalog.GALAXY_CENTER_SYSTEM, 5400.0) == -1,
		"Authored, Solar and unpopulated core systems have no scheduled flyby")
	for index in range(Streamed.PORT_COUNT):
		var port := Catalog.FIRST_STREAMED_PORT_SITE + index
		var system := Catalog.system_of_site(port)
		var first_event := first + index
		var last_event := first + LAST_CYCLE * Streamed.PORT_COUNT + index
		_expect(Catalog.flyby_for(system, 0.0) == first_event and Catalog.system_of_site(first_event) == system
			and Catalog.flyby_for(system, CLOCK_LIMIT) == last_event and Catalog.system_of_site(last_event) == system
			and Catalog.flyby_for(system, -1.0) == -1 and Catalog.flyby_for(system, CLOCK_LIMIT + 1.0) == -1
			and not Catalog.flyby_open(last_event, CLOCK_LIMIT) and Catalog.flyby_open_time(last_event) > CLOCK_LIMIT
			and Catalog.targets_for(system).filter(_before_dos).size() == 5 and Catalog.ports_for(system).filter(_before_dos) == [port, limit + index],
			"Flyby IDs round-trip at both clock endpoints in sector %d without changing its base targets" % index)
	for cycle: int in [0, 1, 47, 2048, LAST_CYCLE - 1]:
		for index: int in [0, 40, 80]:
			var id := first + cycle * Streamed.PORT_COUNT + index
			var system := Catalog.system_of_site(Catalog.FIRST_STREAMED_PORT_SITE + index)
			var opens := Catalog.flyby_open_time(id)
			var closes := Catalog.flyby_close_time(id)
			var begin := cycle * CYCLE_SECONDS
			_expect(Catalog.system_of_site(id) == system and Catalog.flyby_for(system, begin) == id
				and Catalog.flyby_for(system, begin + CYCLE_SECONDS - 1.0) == id
				and Catalog.flyby_for(system, begin + CYCLE_SECONDS) == id + Streamed.PORT_COUNT
				and opens >= begin + 2900.0 and closes <= begin + 7900.0 and closes - opens == 3200.0
				and not Catalog.flyby_open(id, opens - 0.01) and Catalog.flyby_open(id, opens)
				and Catalog.flyby_open(id, closes - 0.01) and not Catalog.flyby_open(id, closes),
				"The cycle maintains a stable body address and a half-open tracking window, including near the clock limit")
			_check_flyby_orbit(id, system)
	var stored := Catalog.site(first)
	for id in range(first + 1, first + Catalog.MAX_CACHED_STREAMED_SYSTEMS + 1):
		Catalog.site(id)
	_expect(Catalog.site(first) == stored, "Eviction preserves the same flyby parameters for a scheduled ID")


func _check_flyby_orbit(id: int, system: int) -> void:
	var site := Catalog.site(id)
	var event: Dictionary = site.flyby
	var primary := Catalog.star_for(system)
	var epoch: float = event.periapsis_epoch
	var star: Vector3 = Orbit.sample(primary, epoch).position
	var state := Orbit.sample(id, epoch)
	var position: Vector3 = state.position
	var speed: Vector3 = state.velocity
	var closest: float = event.periapsis
	var relative := position - star
	var energy_speed := sqrt(float(event.excess_speed) ** 2.0 + 2.0 * Orbit.body_gravity_parameter(primary) / closest)
	_expect(site.kind == "asteroid" and Catalog.is_mine_site(id) and id not in Catalog.targets_for(system)
		and Orbit.orbit_parent(id) == primary and Orbit.period(id) == 0.0
		and closest >= 3900.0 and closest <= 4200.0 and Orbit.extrema(id).y == 0.0
		and is_equal_approx(Orbit.extrema(id).x, closest) and is_equal_approx(relative.length(), closest)
		and is_equal_approx(speed.length(), energy_speed) and absf(relative.normalized().dot(speed.normalized())) < 0.00001,
		"The unbound pass reaches its specified closest distance with the expected transverse speed")
	var earlier: Vector3 = Orbit.sample(id, epoch - 901.0).position
	var later: Vector3 = Orbit.sample(id, epoch - 899.0).position
	var middle := Orbit.sample(id, epoch - 900.0)
	var derivative := (later - earlier) * 0.5
	var path := Orbit.orbit_points(id, epoch)
	_expect(earlier.is_finite() and later.is_finite() and Vector3(middle.velocity).is_finite()
		and derivative.distance_to(middle.velocity) < 0.003
		and position.distance_to(middle.position) > 1000.0
		and path.size() > 2 and path[0].distance_to(path[-1]) > 4000.0,
		"The finite derivative agrees with analytic velocity and the visible path remains open")
	var old_envelope := Catalog.SCOOP_OUTER
	for target: int in Catalog.targets_for(system).filter(_before_dos):
		var distance: float = Orbit.extrema(target).y
		if Ground.is_port(target):
			distance = Orbit.extrema(Ground.body(target)).y + Ground.anchor_offset(target, 0.0).length()
		old_envelope = maxf(old_envelope, distance + float(Catalog.site(target).gate_offset))
	_expect(closest - float(site.gate_offset) - old_envelope > 550.0,
		"The whole flyby and its approach gate clear legacy gates regardless of docking rotation or orbital phase")


func _test_streamed_surface_port_bank() -> void:
	var first := Catalog.FIRST_STREAMED_SURFACE_PORT_SITE
	_expect(first == 1758198005 and Catalog.FIRST_STREAMED_GAS_GIANT_SITE == 1758198086
		and Catalog.FIRST_STREAMED_GAS_GIANT_SITE - first == Streamed.PORT_COUNT
		and Catalog.is_flyby(first - 1) and not Catalog.is_flyby(first)
		and Catalog.is_port(first) and not Catalog.is_streamed_surface_port(Catalog.FIRST_STREAMED_GAS_GIANT_SITE)
		and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT),
		"The 81 surface berth IDs append after the entire saved flyby range")
	_expect(Ground.is_port(Catalog.GROUND_PAD) and not Ground.is_hangar(Catalog.GROUND_PAD)
		and Ground.is_hangar(Catalog.GROUND_HANGAR) and Ground.body(Catalog.GROUND_HANGAR) == Catalog.GROUND_BODY,
		"The two historical surface berths still classify by their original IDs and host")
	for index in range(Streamed.PORT_COUNT):
		var port := first + index
		var orbital_port := Catalog.FIRST_STREAMED_PORT_SITE + index
		var system := Catalog.system_of_site(orbital_port)
		var primary := Catalog.star_for(system)
		var planet := primary + 1
		var site := Catalog.site(port)
		var hangar := index % 3 == 0
		var port_class := "surface_hangar" if hangar else "surface_pad"
		_expect(Catalog.system_of_site(port) == system and Ground.is_port(port) and Catalog.is_port(port)
			and not Ground.is_port(orbital_port) and Ground.body(port) == planet
			and Ground.is_hangar(port) == hangar and site.port_class == port_class
			and Catalog.ports_for(system).filter(_before_dos) == [orbital_port, port] and Catalog.system(system).arrival_port == orbital_port
			and Catalog.system(system).arrival_target == primary
			and Catalog.targets_for(system).filter(_before_dos) == [primary, planet, primary + 2, orbital_port, port],
			"The generated berth follows its parent planet and appends after the existing four sector targets")
		_check_surface_anchor(port, planet, 73.5 + float(index) * 103.0)
	var recorded := Catalog.site(first)
	var original_anchor := Ground.anchor_offset(first, 0.0)
	for ordinal in range(1000, 1000 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	_expect(Catalog.site(first) == recorded and Ground.anchor_offset(first, 0.0) == original_anchor,
		"Rebuilding a streamed sector gives the same surface site and terrain anchor")


func _test_streamed_gas_giant_bank() -> void:
	const FIRST_ORDINAL := 37
	const STRIDE := 96
	const COUNT := 5353463
	const LAST_ORDINAL := 513932389
	var first := Catalog.FIRST_STREAMED_GAS_GIANT_SITE
	var limit := Catalog.FIRST_STREAMED_GAS_MOON_SITE
	if not _expect(first == 1758198086 and Streamed.GAS_GIANT_COUNT == COUNT
		and limit == 1763551549 and limit - first == COUNT
		and Catalog.SITE_ID_LIMIT < 2147483647,
		"The dense giant bank appends 5,353,463 addresses after all 81 saved surface berths"):
		return
	_expect(Catalog.is_streamed_surface_port(first - 1) and not Catalog.is_streamed_gas_giant(first - 1)
		and not Catalog.is_streamed_surface_port(first) and Catalog.is_streamed_gas_giant(first)
		and Catalog.is_streamed_gas_giant(limit - 1) and not Catalog.is_streamed_gas_moon(limit - 1)
		and not Catalog.is_streamed_gas_giant(limit) and Catalog.is_streamed_gas_moon(limit)
		and not Catalog.is_streamed_gas_giant(-1) and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT)
		and Catalog.system_of_site(Catalog.SITE_ID_LIMIT) == -1 and Catalog.site(Catalog.SITE_ID_LIMIT).is_empty(),
		"The gas bank is disjoint from surface ports and rejects both exterior endpoints")
	_expect(Streamed.gas_giant_ordinal(0) == FIRST_ORDINAL
		and Streamed.gas_giant_ordinal(COUNT - 1) == LAST_ORDINAL
		and Catalog.system_of_site(first) == Catalog.SYSTEM_COUNT + FIRST_ORDINAL
		and Catalog.system_of_site(first + COUNT - 1) == Catalog.SYSTEM_COUNT + LAST_ORDINAL
		and Streamed.gas_giant_ordinal(-1) == -1 and Streamed.gas_giant_ordinal(COUNT) == -1,
		"The first and highest giant IDs map back without truncation or changing a system address")
	for ordinal: int in [-1, 0, 36, 38, 132, 134, LAST_ORDINAL - 1, LAST_ORDINAL + 1, Streamed.SYSTEMS - 1, Streamed.SYSTEMS]:
		_expect(Streamed.gas_giant_index(ordinal) == -1,
			"An ordinal outside 37 + 96n cannot claim a gas giant (%d)" % ordinal)

	# A dense prefix exercises adjacent seed values. Distributed and high-end
	# records also cross the three galactic density bands and integer-ID limits.
	var indices: Array[int] = []
	indices.assign(range(512))
	for sample in range(65):
		@warning_ignore("integer_division")
		var index := (COUNT - 1) * sample / 64
		if index not in indices:
			indices.append(index)
	for index in range(COUNT - 4, COUNT):
		if index not in indices:
			indices.append(index)
	for index: int in indices:
		var ordinal := FIRST_ORDINAL + STRIDE * index
		var system := Catalog.SYSTEM_COUNT + ordinal
		var primary := Catalog.DESTINATION_COUNT + 3 * ordinal
		@warning_ignore("integer_division")
		var moon := Catalog.FIRST_STREAMED_MOON_SITE + (ordinal - 1) / 3
		var giant := first + index
		var targets := Catalog.targets_for(system).filter(func(id: int) -> bool: return not Catalog.is_streamed_rocky_moon(id))
		var expected_targets := [primary, primary + 1, primary + 2, moon, giant]
		var expected_mines := [primary + 1, primary + 2, moon]
		if index % 4 == 0:
			@warning_ignore("integer_division")
			var gas_moon := Catalog.FIRST_STREAMED_GAS_MOON_SITE + index / 4
			expected_targets.append(gas_moon)
			expected_mines.append(gas_moon)
		_expect(Streamed.gas_giant_index(ordinal) == index and Streamed.gas_giant_ordinal(index) == ordinal
			and Streamed.companion_index(ordinal) == -1 and Streamed.port_index(ordinal) == -1
			and Catalog.system_of_site(giant) == system and Catalog.is_streamed_gas_giant(giant)
			and targets == expected_targets
			and Catalog.gas_giant_for(system) == giant and Catalog.gas_giants_for(system) == [giant]
			and Catalog.stars_for(system) == [primary] and Catalog.ports_for(system).is_empty(),
			"The giant appends after the resident moon while all old target addresses keep their owners (%d)" % index)
		_expect(Catalog.site(primary).kind == "star" and Catalog.site(primary + 1).kind == "planet"
			and Catalog.site(primary + 2).kind == "asteroid" and Catalog.site(moon).kind == "moon"
			and [primary, primary + 1, primary + 2, moon].all(func(id: int) -> bool:
				return Catalog.system_of_site(id) == system)
			and Orbit.orbit_parent(moon) == primary + 1 and Orbit.orbit_parent(primary) == -1
			and Orbit.period(primary) == 0.0 and Orbit.period(moon) > 0.0
			and Catalog.mines_for(system).filter(func(id: int) -> bool: return not Catalog.is_streamed_rocky_moon(id)) == expected_mines
			and giant in Catalog.system(system).survey_sites,
			"The old rocky planet retains its own moon, mining destinations and fixed primary (%d)" % index)
		var site := Catalog.site(giant)
		_expect(Catalog.is_site_id(giant) and Catalog.is_gas_giant(giant) and not Catalog.is_star(giant)
			and not Catalog.is_streamed_surface_port(giant) and not Ground.is_port(giant)
			and not Catalog.is_port(giant) and not Catalog.is_mine_site(giant)
			and not Terrain.landable(giant, Vector3.BACK) and not Terrain.landable(giant, Vector3.UP)
			and not site.has("resource") and site.has("atmosphere") and float(site.atmosphere.height) > 0.0,
			"A giant is a legal atmospheric survey target without a solid landing or mining surface (%d)" % index)
		_check_streamed_gas_geometry(giant, system, index in [0, 1, 511, COUNT - 1])

	var recorded := Catalog.site(first)
	var owner := Catalog.system_of_site(first)
	var moon := int(Catalog.targets_for(owner)[3])
	var recorded_moon := Catalog.site(moon)
	var original_targets := Catalog.targets_for(owner)
	for ordinal in range(1000, 1000 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	_expect(Catalog.site(first) == recorded and Catalog.site(moon) == recorded_moon
		and Catalog.targets_for(owner) == original_targets,
		"Evicting the sector reconstructs the giant and its pre-existing rocky moon identically")
	var flight := Flight.new()
	flight.system_id = owner
	flight.orbit_time = 12345.0
	var state := Orbit.sample(first, flight.orbit_time)
	var layer := Atmosphere.profile(first)
	var radial := Vector3.UP * (float(recorded.radius) + float(layer.height) * 0.5)
	var air := Atmosphere.sample(flight, Vector3(state.position) + radial, state.velocity)
	_expect(air.site == first and air.inside and air.density > 0.0,
		"The first extended giant supplies its actual moving atmosphere to flight sampling")


func _check_streamed_gas_geometry(giant: int, system: int, sample_phases: bool) -> void:
	var site := Catalog.site(giant)
	var primary := Catalog.star_for(system)
	var bounds := Orbit.extrema(giant)
	var period := Orbit.period(giant)
	if not _expect(Orbit.orbit_parent(giant) == primary and period > 0.0
		and bounds.x > 0.0 and bounds.y >= bounds.x and Catalog.system(system).arrival_target == primary,
		"The gas giant orbits the original primary and leaves the arrival target unchanged (%d)" % giant):
		return
	# The triangle inequality bounds every independent orbital phase, including
	# the planet's moving moon. No simultaneous-phase sampling is used as proof.
	var gas_envelope := maxf(float(site.gate_offset), float(site.radius) + float(site.atmosphere.height))
	gas_envelope = maxf(gas_envelope, float(site.radius) + Flight.GAS_SCOOP_MAX_ALTITUDE) + Flight.JUMP_CLEARANCE
	var arrival_envelope := maxf(Catalog.SCOOP_OUTER,
		float(Catalog.site(primary).gate_offset) + Flight.ARRIVAL_OFFSET)
	var resident_envelope := arrival_envelope
	for target: int in Catalog.targets_for(system):
		if target == giant or target == primary or Catalog.is_streamed_gas_moon(target) or Catalog.is_streamed_rocky_moon(target):
			continue
		var body := Catalog.site(target)
		var local_envelope := maxf(float(body.gate_offset), float(body.radius) * Terrain.MAX_RADIUS_FACTOR)
		resident_envelope = maxf(resident_envelope, _stellar_radial_envelope(target, primary) + local_envelope)
	_expect(bounds.x - gas_envelope > resident_envelope,
		"The full gas atmosphere, collection and approach envelope clears every old body and arrival at every phase (%d)" % giant)
	var epoch := 12345.0
	var state := Orbit.sample(giant, epoch)
	var before: Vector3 = Orbit.sample(giant, epoch - 1.0).position
	var after: Vector3 = Orbit.sample(giant, epoch + 1.0).position
	var position: Vector3 = state.position
	var velocity: Vector3 = state.velocity
	var star: Vector3 = Orbit.sample(primary, epoch).position
	_expect(position.is_finite() and velocity.is_finite() and not velocity.is_zero_approx()
		and (after - before).length() > 0.01 and ((after - before) * 0.5).distance_to(velocity) < 0.003
		and position.distance_to(star) >= bounds.x - 0.01 and position.distance_to(star) <= bounds.y + 0.01
		and Vector3(Orbit.sample(giant, period).position).distance_to(Orbit.sample(giant, 0.0).position) < 0.01,
		"The giant's moving conic and analytic velocity agree with a finite difference and one complete period (%d)" % giant)
	if not sample_phases:
		return
	for phase: float in [0.0, 0.0625, 0.25, 0.5, 0.75, 0.9375, 1.0, 3155760000.0 / period]:
		var at := phase * period
		var center: Vector3 = Orbit.sample(giant, at).position
		var clear := center.distance_to(Orbit.sample(primary, at).position) > gas_envelope + arrival_envelope
		for target: int in Catalog.targets_for(system):
			if target == giant or target == primary or Catalog.is_streamed_gas_moon(target) or Catalog.is_streamed_rocky_moon(target):
				continue
			var body := Catalog.site(target)
			var local_envelope := maxf(float(body.gate_offset), float(body.radius) * Terrain.MAX_RADIUS_FACTOR)
			clear = clear and center.distance_to(Orbit.sample(target, at).position) > gas_envelope + local_envelope
		_expect(clear, "Sampled moving geometry also clears the legacy gates at epoch %.3f (%d)" % [at, giant])


func _test_streamed_gas_moon_bank() -> void:
	const COUNT := 1338366
	const LAST_ORDINAL := 513932197
	var first := Catalog.FIRST_STREAMED_GAS_MOON_SITE
	var moon_limit := Catalog.LUNAR_OUTPOST_PORT
	if not _expect(first == 1763551549 and Streamed.GAS_MOON_COUNT == COUNT
		and moon_limit == 1764889915 and moon_limit - first == COUNT
		and Catalog.FIRST_STREAMED_ROCKY_MOON_SITE == moon_limit + 1
		and Catalog.SITE_ID_LIMIT < 2147483647,
		"The icy-moon bank appends 1,338,366 addresses after the entire published giant bank"):
		return
	_expect(Catalog.is_streamed_gas_giant(first - 1) and not Catalog.is_streamed_gas_moon(first - 1)
		and Catalog.is_streamed_gas_moon(first) and not Catalog.is_streamed_gas_giant(first)
		and not Catalog.is_streamed_surface_port(first) and not Catalog.is_streamed_moon(first)
		and Catalog.is_streamed_gas_moon(moon_limit - 1)
		and not Catalog.is_streamed_gas_moon(moon_limit) and not Catalog.is_streamed_gas_moon(-1)
		and Catalog.is_port(moon_limit) and Catalog.system_of_site(moon_limit) == Catalog.LUNAR_OUTPOST_SYSTEM
		and not Catalog.is_site_id(Catalog.SITE_ID_LIMIT) and Catalog.system_of_site(Catalog.SITE_ID_LIMIT) == -1
		and Catalog.site(Catalog.SITE_ID_LIMIT).is_empty(),
		"Giant, old lunar, surface-port and new icy-moon address ranges remain disjoint")
	_expect(Streamed.gas_moon_ordinal(0) == 37 and Streamed.gas_moon_ordinal(COUNT - 1) == LAST_ORDINAL
		and Catalog.system_of_site(first) == Catalog.SYSTEM_COUNT + 37
		and Catalog.system_of_site(moon_limit - 1) == Catalog.SYSTEM_COUNT + LAST_ORDINAL
		and Streamed.gas_moon_ordinal(-1) == -1 and Streamed.gas_moon_ordinal(COUNT) == -1,
		"The first and highest icy-moon addresses resolve to ordinals 37 + 384n")
	for ordinal: int in [-1, 0, 36, 38, 133, 229, 325, 420, 422, LAST_ORDINAL - 1, LAST_ORDINAL + 1, 513932389, Streamed.SYSTEMS]:
		_expect(Streamed.gas_moon_index(ordinal) == -1,
			"An ordinal outside every fourth giant cannot claim an icy satellite (%d)" % ordinal)
	var indices: Array[int] = []
	indices.assign(range(512))
	for sample in range(65):
		@warning_ignore("integer_division")
		var index := (COUNT - 1) * sample / 64
		if index not in indices:
			indices.append(index)
	for index in range(COUNT - 4, COUNT):
		if index not in indices:
			indices.append(index)
	for index: int in indices:
		var ordinal := 37 + 384 * index
		var system := Catalog.SYSTEM_COUNT + ordinal
		var primary := Catalog.DESTINATION_COUNT + 3 * ordinal
		@warning_ignore("integer_division")
		var rocky_moon := Catalog.FIRST_STREAMED_MOON_SITE + (ordinal - 1) / 3
		var giant := Catalog.FIRST_STREAMED_GAS_GIANT_SITE + 4 * index
		var moon := first + index
		var old_targets := [primary, primary + 1, primary + 2, rocky_moon, giant]
		_expect(Streamed.gas_moon_index(ordinal) == index and Streamed.gas_moon_ordinal(index) == ordinal
			and Streamed.gas_giant_index(ordinal) == 4 * index and Catalog.system_of_site(moon) == system
			and Catalog.targets_for(system).filter(func(id: int) -> bool: return not Catalog.is_streamed_rocky_moon(id)) == old_targets + [moon]
			and Catalog.mines_for(system).filter(func(id: int) -> bool: return not Catalog.is_streamed_rocky_moon(id)) == [primary + 1, primary + 2, rocky_moon, moon]
			and moon in Catalog.system(system).survey_sites and Catalog.gas_giants_for(system) == [giant]
			and Orbit.orbit_parent(rocky_moon) == primary + 1 and Orbit.orbit_parent(giant) == primary,
			"The sixth target belongs to its giant while the original five addresses and rocky moon retain their roles (%d)" % index)
		var site := Catalog.site(moon)
		_expect(Catalog.is_site_id(moon) and Catalog.is_streamed_gas_moon(moon)
			and site.kind == "moon" and site.resource == "ice" and int(site.reserve) > 0
			and float(site.drill_seconds) > 0.0 and Catalog.is_mine_site(moon)
			and not Catalog.is_gas_giant(moon) and not Catalog.is_streamed_gas_giant(moon)
			and not Catalog.is_streamed_moon(moon) and not Catalog.is_port(moon) and not Ground.is_port(moon)
			and float(site.radius) > 0.0 and float(site.pad_offset) > 0.0 and float(site.gate_offset) > float(site.pad_offset)
			and Terrain.landable(moon, Vector3.BACK) and Terrain.contact(moon, Vector3.BACK).length() > 0.0,
			"The separate icy satellite provides a positive landing corridor, extractable ice and no gas or port identity (%d)" % index)
		var detailed := index in [0, 1, 511, COUNT - 1]
		if detailed:
			# Rebuild the published five-target configuration with no new moon ID.
			# Appending the sixth target must not rewrite any of its old records.
			var previous := Streamed.build_system(ordinal, primary, rocky_moon, -1, -1, -1, giant)
			var unchanged: bool = previous.system.targets == old_targets and previous.sites.size() == 5
			for slot in range(5):
				unchanged = unchanged and Catalog.site(old_targets[slot]) == previous.sites[slot]
			_expect(unchanged,
				"Building the additional satellite leaves all five published site records identical (%d)" % index)
		_check_streamed_gas_moon_geometry(moon, giant, system, detailed)
	var recorded := Catalog.site(first)
	var first_owner := Catalog.system_of_site(first)
	var old_records: Array[Dictionary] = []
	for id: int in Catalog.targets_for(first_owner).slice(0, 5):
		old_records.append(Catalog.site(id))
	for ordinal in range(1000, 1000 + Catalog.MAX_CACHED_STREAMED_SYSTEMS):
		Catalog.system(Catalog.SYSTEM_COUNT + ordinal)
	var rebuilt := Catalog.site(first) == recorded
	for slot in range(5):
		rebuilt = rebuilt and Catalog.site(Catalog.targets_for(first_owner)[slot]) == old_records[slot]
	_expect(rebuilt, "Eviction reconstructs the icy satellite and all five historical records without changing their data")


func _check_streamed_gas_moon_geometry(moon: int, giant: int, system: int, sample_phases: bool) -> void:
	var site := Catalog.site(moon)
	var host := Catalog.site(giant)
	var primary := Catalog.star_for(system)
	var moon_bounds := Orbit.extrema(moon)
	var giant_bounds := Orbit.extrema(giant)
	var period := Orbit.period(moon)
	if not _expect(Orbit.orbit_parent(moon) == giant and period > 0.0
		and moon_bounds.x > 0.0 and absf(moon_bounds.y - moon_bounds.x) < 0.01,
		"The icy moon follows a positive circular orbit in its moving giant's frame (%d)" % moon):
		return
	var moon_envelope := maxf(float(site.gate_offset), float(site.radius) * Terrain.MAX_RADIUS_FACTOR)
	var giant_envelope := maxf(float(host.gate_offset), float(host.radius) + float(host.atmosphere.height))
	# A visible ring quad is at most 2.3 body radii. Ringless giants still
	# contribute their full approach corridor and entry atmosphere.
	if bool(host.get("rings", false)):
		giant_envelope = maxf(giant_envelope, float(host.radius) * 2.3)
	_expect(moon_bounds.x - moon_envelope > giant_envelope,
		"The moon's terrain and entire approach gate clear the giant gate, atmosphere and 2.3R ring bound at every local phase (%d)" % moon)
	var arrival_envelope := maxf(Catalog.SCOOP_OUTER,
		float(Catalog.site(primary).gate_offset) + Flight.ARRIVAL_OFFSET)
	var resident_envelope := arrival_envelope
	for target: int in Catalog.targets_for(system):
		if target == primary or target == giant or target == moon or Catalog.is_streamed_rocky_moon(target):
			continue
		var body := Catalog.site(target)
		var local_envelope := maxf(float(body.gate_offset), float(body.radius) * Terrain.MAX_RADIUS_FACTOR)
		resident_envelope = maxf(resident_envelope, _stellar_radial_envelope(target, primary) + local_envelope)
	_expect(giant_bounds.x - moon_bounds.y - moon_envelope > resident_envelope,
		"The nested lunar orbit and its gate clear every resident solid terrain, approach and stellar arrival for all independent phases (%d)" % moon)
	var epoch := 12345.0
	var state := Orbit.sample(moon, epoch)
	var parent := Orbit.sample(giant, epoch)
	var before := Orbit.sample(moon, epoch - 1.0)
	var after := Orbit.sample(moon, epoch + 1.0)
	var parent_before := Orbit.sample(giant, epoch - 1.0)
	var parent_after := Orbit.sample(giant, epoch + 1.0)
	var relative_before: Vector3 = Vector3(before.position) - Vector3(parent_before.position)
	var relative_after: Vector3 = Vector3(after.position) - Vector3(parent_after.position)
	var relative_velocity := (relative_after - relative_before) * 0.5
	var derivative := (Vector3(after.position) - Vector3(before.position)) * 0.5
	var velocity: Vector3 = state.velocity
	var relative_position: Vector3 = Vector3(state.position) - Vector3(parent.position)
	var zero: Vector3 = Vector3(Orbit.sample(moon, 0.0).position) - Vector3(Orbit.sample(giant, 0.0).position)
	var complete: Vector3 = Vector3(Orbit.sample(moon, period).position) - Vector3(Orbit.sample(giant, period).position)
	_expect(Vector3(state.position).is_finite() and velocity.is_finite()
		and not Vector3(parent.velocity).is_zero_approx() and not relative_velocity.is_zero_approx()
		and velocity.distance_to(derivative) < 0.004
		and velocity.distance_to(Vector3(parent.velocity) + relative_velocity) < 0.004
		and absf(relative_position.length() - moon_bounds.x) < 0.01 and complete.distance_to(zero) < 0.01,
		"World velocity includes the moving giant and moving moon and agrees with both finite differences and local-period closure (%d)" % moon)
	if not sample_phases:
		return
	for at: float in [0.0, period * 0.0625, period * 0.25, period * 0.5, period * 0.75, period, 3155760000.0]:
		var center: Vector3 = Orbit.sample(moon, at).position
		var parent_center: Vector3 = Orbit.sample(giant, at).position
		var clear := center.distance_to(parent_center) > moon_envelope + giant_envelope
		clear = clear and center.distance_to(Orbit.sample(primary, at).position) > moon_envelope + arrival_envelope
		for target: int in Catalog.targets_for(system):
			if target == primary or target == giant or target == moon or Catalog.is_streamed_rocky_moon(target):
				continue
			var body := Catalog.site(target)
			var local_envelope := maxf(float(body.gate_offset), float(body.radius) * Terrain.MAX_RADIUS_FACTOR)
			clear = clear and center.distance_to(Orbit.sample(target, at).position) > moon_envelope + local_envelope
		_expect(clear,
			"Sampled nested motion also leaves every terrain and approach envelope clear at epoch %.3f (%d)" % [at, moon])


func _stellar_radial_envelope(site: int, primary: int) -> float:
	var extent := 0.0
	var body := site
	for depth in range(4):
		if body == primary:
			return extent
		extent += Orbit.extrema(body).y
		body = Orbit.orbit_parent(body)
		if body < 0:
			return extent
	return INF


func _check_surface_anchor(port: int, planet: int, epoch: float) -> void:
	var anchor := Ground.anchor_offset(port, 0.0)
	var frame := Ground.basis(port, 0.0)
	var spin := Terrain.spin_basis(planet, epoch)
	var moving_anchor := spin * anchor
	var host := Orbit.sample(planet, epoch)
	var station := Orbit.sample(port, epoch)
	var velocity: Vector3 = host.velocity
	velocity += Terrain.spin_velocity(planet, moving_anchor)
	_expect(Orbit.orbit_parent(port) == planet and Orbit.period(planet) > 0.0
		and Orbit.period(port) == Orbit.period(planet)
		and Ground.anchor_offset(port, epoch).is_equal_approx(moving_anchor)
		and Ground.basis(port, epoch).is_equal_approx(spin * frame) and not Ground.basis(port, epoch).is_equal_approx(frame)
		and Vector3(station.position).is_equal_approx(Vector3(host.position) + moving_anchor)
		and Vector3(station.velocity).is_equal_approx(velocity),
		"The berth inherits both the planet's orbital motion and the rotation of its surface frame")
	var gate_offset := float(Catalog.site(port).gate_offset)
	var gate := anchor + frame.z * gate_offset
	var natural := Catalog.site(planet)
	var corridor := Geometry3D.get_closest_points_between_segments(
		Vector3.BACK * float(natural.pad_offset), Vector3.BACK * float(natural.gate_offset), anchor, gate)
	_expect(corridor[0].distance_to(corridor[1]) > 2.0 * Ground.DECK_RADIUS
		and Orbit.extrema(planet).x - anchor.length() - gate_offset > Catalog.SCOOP_OUTER,
		"The new surface approach clears the original natural landing corridor and stellar collection envelope")
	var base := anchor - frame.z * Ground.BERTH_CLEARANCE
	var highest := -Ground.BERTH_CLEARANCE
	var world_to_berth := frame.transposed()
	for ring in range(1, 17):
		var radius := Ground.DECK_RADIUS * float(ring) / 16.0
		for step in range(128):
			var angle := TAU * float(step) / 128.0
			var at := base + (frame.x * cos(angle) + frame.y * sin(angle)) * radius
			var local := world_to_berth * (Terrain.point(planet, at.normalized()) - anchor)
			if Vector2(local.x, local.y).length_squared() <= Ground.DECK_RADIUS * Ground.DECK_RADIUS:
				highest = maxf(highest, local.z)
	var wall := Vector3(Ground.HANGAR_APERTURE + 0.25, 0.0, 0.0)
	_expect(highest < Ground.DECK_HEIGHT - 0.25
		and not Ground.local_hull(port, Vector3.ZERO)
		and Ground.local_hull(port, Vector3(0.0, 0.0, Ground.DECK_HEIGHT - 1.0))
		and Ground.local_hull(port, wall) == Ground.is_hangar(port),
		"Port %d clears the sampled terrain at z=%.3f m and keeps the deck and hangar aperture distinct" % [port, highest])


func _test_schema_57_cruise() -> void:
	var moon := Catalog.FIRST_STREAMED_MOON_SITE
	var owner := Catalog.system_of_site(moon)
	var old := Flight.new().snapshot()
	old.schema = 57
	old.system_id = owner
	old.target = Catalog.star_for(owner)
	old.docked = -1
	old.position = [25.0, 15.0, 10.0]
	old.velocity = [7.0, 8.0, -9.0]
	old.cartography["sector_systems"] = [[0.0, [owner]]]
	var cold := Flight.new()
	if not _expect(cold.restore(old) and cold.system_id == owner and cold.target == old.target
		and cold.position == Vector3(25.0, 15.0, 10.0) and cold.velocity == Vector3(7.0, 8.0, -9.0),
		"Loading an ordinary schema-57 streamed cruise preserves position and velocity"):
		return
	var safe := cold.snapshot()
	var infixes := [
		{"target": moon},
		{"cartography": old.cartography.merged({"scans": [{"site": moon, "epoch": 0.0}]}, true)},
		{"mining": old.mining.merged({"site_id": moon}, true)},
		{"mining": old.mining.merged({"sector_reserves": {str(moon): int(Catalog.site(moon).reserve) - 1}}, true)},
	]
	for forged: Dictionary in infixes:
		_expect(not cold.restore(old.merged(forged, true)) and cold.snapshot() == safe,
			"A schema-57 save cannot contain a moon reference in %s" % str(forged.keys()))

	var center: Vector3 = Orbit.sample(moon, 0.0).position
	old.position = [center.x, center.y, center.z]
	if not _expect(cold.restore(old) and cold.position.distance_squared_to(center) > 1.0
		and cold.velocity.is_zero_approx() and cold.target == old.target and cold.ship.hull == 100.0,
		"A pre-moon cruise that overlaps a new surface resumes safely outside without damage"):
		return
	var relocated := cold.snapshot()
	_expect(Flight.new().restore(relocated), "The relocated cruise produces an ordinary valid current-format save")
	old.schema = Flight.SAVE_SCHEMA
	_expect(not cold.restore(old) and cold.snapshot() == relocated,
		"A new save inside a known lunar surface is rejected without mutating the running flight")


func _test_schema_58_cruise() -> void:
	var companion := Catalog.FIRST_STREAMED_COMPANION_SITE
	var owner := Catalog.system_of_site(companion)
	var old := Flight.new().snapshot()
	old.schema = 58
	old.system_id = owner
	old.target = Catalog.star_for(owner)
	old.docked = -1
	old.position = [25.0, 15.0, 10.0]
	old.velocity = [7.0, 8.0, -9.0]
	old.cartography["sector_systems"] = [[0.0, [owner]]]
	var cold := Flight.new()
	if not _expect(cold.restore(old) and cold.system_id == owner and cold.target == old.target
		and cold.position == Vector3(25.0, 15.0, 10.0) and cold.velocity == Vector3(7.0, 8.0, -9.0),
		"An ordinary schema-58 cruise keeps its primary target, position and velocity"):
		return
	var safe := cold.snapshot()
	var observed := [{"site": companion, "epoch": 0.0}]
	var forged := old.merged({"target": companion}, true)
	_expect(not cold.restore(forged) and cold.snapshot() == safe,
		"A schema-58 voyage cannot have a companion as its target")
	forged = old.merged({"cartography": old.cartography.merged({"scans": observed}, true)}, true)
	_expect(not cold.restore(forged) and cold.snapshot() == safe,
		"A schema-58 voyage cannot contain a companion observation")

	var orphan := safe.duplicate(true)
	var foreign_companion := companion + 1
	orphan.cartography.scans = [{"site": foreign_companion, "epoch": 0.0}]
	_expect(not cold.restore(orphan) and cold.snapshot() == safe,
		"Even the new schema rejects an observation of a companion in an undiscovered system")
	var foreign := safe.duplicate(true)
	var foreign_owner := Catalog.system_of_site(foreign_companion)
	foreign.cartography["sector_systems"] = [[0.0, [owner, foreign_owner]]]
	foreign.target = foreign_companion
	_expect(not cold.restore(foreign) and cold.snapshot() == safe,
		"A known companion in another system cannot be restored as a local target")
	var valid := safe.merged({"target": companion, "cartography": safe.cartography.merged({"scans": observed}, true)}, true)
	_expect(cold.restore(valid) and cold.target == companion and cold.body_dossier(companion).known,
		"A current voyage restores a local discovered companion and its observation")

	var center: Vector3 = Orbit.sample(companion, 0.0).position
	old.position = [center.x, center.y, center.z]
	if not _expect(cold.restore(old) and cold.position.distance_to(center) > Catalog.SCOOP_OUTER
		and cold.velocity.is_zero_approx() and cold.target == old.target and cold.ship.hull == 100.0,
		"A pre-companion voyage inside the new star resumes beyond the hot collection band without damage"):
		return
	var relocated := cold.snapshot()
	_expect(Flight.new().restore(relocated), "Relocating a schema-58 voyage leaves a valid current save")
	old.schema = Flight.SAVE_SCHEMA
	_expect(not cold.restore(old) and cold.snapshot() == relocated,
		"A new save inside the known star is rejected without replacing the working voyage")


func _test_schema_59_cruise() -> void:
	var port := Catalog.FIRST_STREAMED_PORT_SITE + 40
	var owner := Catalog.system_of_site(port)
	var old := Flight.new().snapshot()
	old.schema = 59
	old.system_id = owner
	old.target = Catalog.star_for(owner)
	old.docked = -1
	old.position = [25.0, 15.0, 10.0]
	old.velocity = [7.0, 8.0, -9.0]
	old.cartography["sector_systems"] = [[0.0, [owner]]]
	var cold := Flight.new()
	if not _expect(cold.restore(old) and cold.system_id == owner and cold.target == old.target
		and cold.position == Vector3(25.0, 15.0, 10.0) and cold.velocity == Vector3(7.0, 8.0, -9.0)
		and cold.station_operational(port),
		"A clear schema-59 cruise keeps its position, velocity and primary target and can visit the new dock"):
		return
	var safe := cold.snapshot()
	_expect(not cold.restore(old.merged({"target": port}, true)) and cold.snapshot() == safe,
		"A schema-59 voyage cannot claim a port as a target before the port bank exists")
	var stock := cold.market.stock(port, "ore")
	var updated := 1 if stock == 0 else stock - 1
	var changed_market: Dictionary = safe.market.duplicate(true)
	changed_market[str(port)] = {"ore": updated}
	_expect(not cold.restore(old.merged({"market": changed_market}, true)) and cold.snapshot() == safe,
		"A schema-59 voyage cannot introduce a generated port inventory")
	if not _expect(cold.restore(safe.merged({"market": changed_market}, true))
		and cold.market.stock(port, "ore") == updated and cold.snapshot().market == changed_market,
		"The current schema restores the exact sparse change for a known generated port"):
		return
	var stocked := cold.snapshot()
	var foreign := port + 1
	var foreign_stock := cold.market.stock(foreign, "ore")
	var forged: Dictionary = stocked.market.duplicate(true)
	forged[str(foreign)] = {"ore": 1 if foreign_stock == 0 else foreign_stock - 1}
	_expect(not cold.system_known(Catalog.system_of_site(foreign))
		and not cold.restore(stocked.merged({"market": forged}, true)) and cold.snapshot() == stocked,
		"Even the current schema rejects stock changes for a port in an undiscovered system")

	var center: Vector3 = Orbit.sample(port, 0.0).position
	var gate := center + Vector3.BACK * float(Catalog.site(port).gate_offset)
	old.position = [center.x, center.y, center.z]
	if not _expect(cold.restore(old) and cold.position.is_equal_approx(gate) and cold.target == old.target
		and cold.velocity.is_zero_approx() and cold.ship.hull == 100.0,
		"A schema-59 cruise inside the new station resumes undamaged outside its gate"):
		return
	var relocated := cold.snapshot()
	_expect(Flight.new().restore(relocated), "A relocated cruise round-trips as an ordinary current save")
	old.schema = Flight.SAVE_SCHEMA
	_expect(not cold.restore(old) and cold.snapshot() == relocated,
		"A new save inside an existing station is rejected without replacing the active voyage")


func _core_path(center: Vector2i) -> Array[Vector2i]:
	# Empty sectors rule out a single straight corridor. Search only cardinal
	# steps that approach the core, backtracking at holes in the star field.
	var path: Array[Vector2i] = [Vector2i.ZERO]
	var visited := {Vector2i.ZERO: true}
	while not path.is_empty():
		var current: Vector2i = path.back()
		if current == center:
			break
		var delta := center - current
		var steps := [Vector2i(signi(delta.x), 0), Vector2i(0, signi(delta.y))]
		if absi(delta.y) > absi(delta.x):
			steps.reverse()
		for step: Vector2i in steps:
			var candidate := current + step
			if visited.has(candidate):
				continue
			visited[candidate] = true
			if Streamed.sector_count(candidate) > 0:
				path.append(candidate)
				break
		if path.back() == current:
			path.pop_back()
	return path


func _test_center_corridor() -> void:
	var pilot := Flight.new()
	var path := _core_path(Catalog.GALAXY_CENTER_SECTOR)
	if _expect(path.size() == 3134, "A monotone route reaches the core in 3,133 adjacent-sector jumps"):
		_check_corridor(pilot, path)
	# A flight that had already charted the core before the new density
	# index must retain its old east-then-north route after loading.
	var old := pilot.snapshot()
	old.erase("galaxy_layout")
	old.cartography["sector_systems"] = [[0.0, [Catalog.GALAXY_CENTER_SYSTEM]]]
	var restored := Flight.new()
	if not _expect(restored.restore(old) and restored.legacy_galaxy() and not pilot.legacy_galaxy(),
			"Loading a distant discovery chooses legacy geometry for the restored flight alone"):
		return
	var old_path: Array[Vector2i] = []
	for x in range(129):
		old_path.append(Vector2i(x, 0))
	for y in range(-1, -49, -1):
		old_path.append(Vector2i(128, y))
	_check_corridor(restored, old_path)


func _check_corridor(pilot: Flight, path: Array[Vector2i]) -> void:
	var legacy := pilot.legacy_galaxy()
	var previous := HOME
	for index in range(path.size()):
		var coordinates := path[index]
		var systems := Catalog.sector_system_ids(coordinates, legacy)
		var streamed := systems.filter(func(id: int) -> bool: return Catalog.is_extended_system(id))
		if not _expect(not streamed.is_empty(), "A streamed navigation anchor is present at %s" % coordinates):
			return
		var anchor := int(streamed.front())
		var distance := Catalog.jump_distance(previous, anchor, legacy)
		var tariff := pilot.jump_tariff(previous, anchor)
		if not _expect(Catalog.sector_coordinates(anchor, legacy) == coordinates
				and (index == 0 or is_equal_approx(distance, Catalog.SECTOR_SIZE))
				and distance > 0.0 and distance <= Catalog.GENERATED_SCAN_RANGE
				and tariff > 0 and tariff <= pilot.ship.active_jump_capacity(),
				"Ordinary radio and jump reserves cover the leg to %s" % coordinates):
			return
		# Check the spatial index at both ends and periodically along the route.
		if legacy or index % 64 == 0 or index == 1 or index == path.size() - 1:
			var neighbors := Catalog.generated_systems_near(previous, Catalog.GENERATED_SCAN_RANGE, true, legacy)
			if not _expect(anchor in neighbors, "Scanner finds the next anchor at %s" % coordinates):
				return
		previous = anchor
	_expect(previous == Catalog.GALAXY_CENTER_SYSTEM,
		"The core is reachable from the starter route by ordinary scans and attainable jump legs")


func _test_streamed_round_trip() -> void:
	var flight := Flight.new()
	if not _expect(Fixture.depart(flight) and flight.scan_galaxy(),
		"Discover coordinate-addressed systems from the ordinary starter departure"):
		return
	var destination := _nearest_streamed(flight)
	if not _expect(destination >= 0 and flight.plan_jump(destination) and _travel(flight, destination, 0),
		"Physically jump from the original world into the streamed catalogue"):
		return
	var planet: int = Catalog.mines_for(destination)[0]
	var resource: String = Catalog.site(planet).resource
	var reserve := flight.mining.reserve_at(planet)
	var world := Orbit.sample(planet, flight.orbit_time)
	_expect(Orbit.period(planet) > 0.0 and not Vector3(world.velocity).is_zero_approx()
		and not Gravity.acceleration(flight, flight.position).is_zero_approx(),
		"The streamed system has its own moving targets and gravitational field")
	if not _expect(_approach(flight, planet) and flight.landed_site == planet and flight.survey_action(planet)
		and flight.mine_action() and _advance(flight, func() -> bool: return flight.mining.phase == Rig.READY, 25.0)
		and flight.mine_action() and _advance(flight, func() -> bool: return flight.mining.phase == Rig.STOWED, 6.0),
		"Survey, land and mine a body whose ID is outside the legacy reserve array"):
		return
	var save_path := "user://coordinate-galaxy-route.json"
	var state := flight.snapshot()
	var cold := Flight.new()
	if not _expect(state.mining.reserves.size() == Catalog.DESTINATION_COUNT
		and state.mining.get("sector_reserves", {}).size() == 1
		and Session.save_state(state, save_path) == OK and cold.restore(Session.load_state(save_path)),
		"The save stores a sparse deposit change and reloads through the ordinary session reader"):
		return
	_expect(cold.system_id == destination and cold.landed_site == planet and cold.body_dossier(planet).known
		and cold.mining.reserve_at(planet) == reserve - Rig.BATCH and cold.mining.cargo_amount(resource) == Rig.BATCH,
		"Cold loading preserves the same generated body, survey, hold and remaining ore")
	var forged := state.duplicate(true)
	forged.mining.sector_reserves[str(planet)] = reserve + 1
	_expect(not cold.restore(forged) and cold.mining.reserve_at(planet) == reserve - Rig.BATCH,
		"A forged sparse reserve is rejected before replacing the active flight")
	if not _expect(cold.plan_route(HOME) and cold.dock_action(), "Plan a normal return to the old world and lift off"):
		return
	_expect(_travel(cold, HOME, planet) and _approach(cold, 0) and cold.docked == 0,
		"Return from the coordinate sector to the original dock")


func _nearest_streamed(flight: Flight) -> int:
	var closest := -1
	var distance := INF
	for id: int in flight.known_systems():
		if not Catalog.is_extended_system(id):
			continue
		var gap := Catalog.jump_distance(flight.system_id, id)
		if gap < distance and flight.jump_tariff(flight.system_id, id) <= flight.ship.jump_fuel:
			closest = id
			distance = gap
	return closest


func _travel(flight: Flight, destination: int, nearest_site: int) -> bool:
	var fare := flight.jump_tariff(flight.system_id, destination)
	if flight.ship.jump_fuel < fare:
		var star := Catalog.star_for(flight.system_id)
		var needed := ceili((fare - flight.ship.jump_fuel) / 10.0)
		if not _approach(flight, star) or not flight.scoop_action():
			return false
		if not _advance(flight, func() -> bool: return flight.mining.cargo_amount("hydrogen") >= needed, 38.0):
			return false
		if flight.scooping:
			flight.scoop_action()
		if not flight.fuel_transfer("jump"):
			return false
		nearest_site = star
	var outgoing := (flight.position - flight.target_position(nearest_site)).normalized()
	flight.yaw = atan2(-outgoing.x, -outgoing.z)
	flight.pitch = asin(clampf(outgoing.y, -1.0, 1.0))
	flight.change_throttle(0.18)
	return _advance(flight, func() -> bool: return flight.jump_status(destination).ok, 25.0) \
		and flight.start_jump() and _advance(flight, func() -> bool: return flight.system_id == destination, 4.0)


func _approach(flight: Flight, site: int) -> bool:
	if not flight.select_target(site):
		return false
	flight.set_autopilot(true)
	return _advance(flight, func() -> bool: return not flight.autopilot, 160.0)


func _advance(flight: Flight, reached: Callable, maximum: float) -> bool:
	for _frame in range(ceili(maximum / STEP)):
		if reached.call():
			return true
		flight.update(STEP, Vector2.ZERO, 0.0, false, false)
	return reached.call()


func _expect(value: bool, description: String) -> bool:
	_checks += 1
	if not value:
		_failures.append(description)
	return value


static func _before_dos(id: int) -> bool:
	return id < Catalog.FIRST_DOS_SITE

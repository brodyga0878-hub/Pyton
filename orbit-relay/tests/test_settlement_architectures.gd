extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Galaxy := preload("res://scripts/streamed_galaxy.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Freight := preload("res://scripts/npc_freight.gd")
const Dossier := preload("res://scripts/system_dossier.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok

func run() -> void:
	_test_catalog()
	_test_freight()
	_test_schema73()
	_test_voyage()
	print("Settlement architectures: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func _test_catalog() -> void:
	var first := Catalog.FIRST_SETTLEMENT_SITE
	expect(first == 1764890068 and Catalog.FIRST_STRATEGY_PORT_SITE == 1764890071
		and Catalog.FIRST_DOS_SITE == 1764890076 and Catalog.FIRST_THARGOID_SITE == 1764891752 and Catalog.FIRST_STORY_SITE == 1764891758 and Catalog.FIRST_TERRITORY_SITE == 1764891908 and Catalog.SITE_ID_LIMIT == 1764891912 and Catalog.GALAXY_SYSTEM_COUNT == 513937857,
		"Two settlement architectures retain their exact three-site bank before the new strategy stations")
	expect(not Catalog.is_settlement_port(first - 1) and not Catalog.is_settlement_port(first + 3)
		and not Catalog.is_recursive_surface_port(first), "The old lunar bank and new settlement bank stay disjoint")
	for index in range(2):
		var ordinal: int = Galaxy.SETTLEMENT_ORDINALS[index]
		var system := Catalog.SYSTEM_COUNT + ordinal
		var moon_index := Galaxy.moon_index(ordinal)
		var moon := Catalog.FIRST_STREAMED_MOON_SITE + moon_index if moon_index >= 0 else -1
		var old := Galaxy.build_system(ordinal, Catalog.DESTINATION_COUNT + ordinal * 3, moon)
		var unchanged: bool = Catalog.targets_for(system).slice(0, old.system.targets.size()) == old.system.targets
		for n in range(old.system.targets.size()):
			var current := Catalog.site(old.system.targets[n]).duplicate()
			if current.has("dos_index"):
				unchanged = unchanged and current.kind == "star" and current.dos_name != ""
				unchanged = unchanged and current.dos_temperature_k > 0 and current.accent is Color
				var profile := Catalog.DosFlight.Profile.read(Catalog.sector_reference(system).id)
				var row: Dictionary = profile.rows[current.dos_index - 1]
				unchanged = unchanged and current.dos_gravity > 0 and current.dos_gravity == row.gravity_word
				current.erase("dos_gravity")
				current.accent = old.sites[n].accent
				for key in ["dos_index", "dos_name", "dos_type", "dos_parent", "dos_temperature_k"]:
					current.erase(key)
				current.name = old.sites[n].name
			unchanged = unchanged and current == old.sites[n]
		expect(unchanged and old.system.ports.is_empty(), "A previously uninhabited destination keeps every original record and orbit")
		var port := first + index
		expect(Catalog.system_of_site(port) == system and Catalog.is_procedural_port(port)
			and Orbit.orbit_parent(port) == Catalog.star_for(system) and not Ground.is_port(port),
			"New orbital stations use the ordinary parent/orbit/service representation")
		var old_outer := Catalog.SCOOP_OUTER
		for site: int in old.system.targets:
			if site == old.system.star:
				continue
			var envelope := Orbit.extrema(site).y + float(Catalog.site(site).gate_offset)
			var parent := Orbit.orbit_parent(site)
			if parent >= 0 and parent != Catalog.star_for(system):
				envelope += Orbit.extrema(parent).y
			old_outer = maxf(old_outer, envelope)
		expect(Orbit.extrema(port).x - float(Catalog.site(port).gate_offset) > old_outer,
			"The new circular station and full approach clear every old orbital envelope at all phases")
		var v: Vector3 = (Orbit.sample(port, 101.0).position - Orbit.sample(port, 99.0).position) * 0.5
		expect(v.distance_to(Orbit.sample(port, 100.0).velocity) < 0.002,
			"New station world velocity matches its analytic trajectory")
	var science := Catalog.RESEARCH_SETTLEMENT_SYSTEM
	var ground := first + 2
	var moon := Ground.body(ground)
	expect(Catalog.settlement_pair(science) == [first + 1, ground] and Ground.is_hangar(ground)
		and Catalog.site(moon).kind == "moon" and Orbit.orbit_parent(ground) == moon
		and Orbit.orbit_parent(moon) == Catalog.targets_for(science)[1],
		"The research architecture has a genuinely closed hangar on a nested moon")
	var host := Orbit.orbit_parent(moon)
	var reach := float(Catalog.site(moon).radius) * Terrain.MAX_RADIUS_FACTOR + Ground.BERTH_CLEARANCE + float(Catalog.site(ground).gate_offset)
	expect(Orbit.extrema(moon).x - reach > float(Catalog.site(host).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE,
		"Even the inward-most lunar hangar approach clears the old parent planet across all spin phases")
	var down := Economy.courier_at(first + 1)
	var up := Economy.courier_at(ground)
	expect(down.stops == [ground] and up.stops == [first + 1] and down.cargo == "Опечатанные приборные кассеты"
		and Economy.courier(down.id) == down and Economy.courier(up.id) == up,
		"Both research courier directions reconstruct from stable IDs and real science cargo")
	expect(Economy.courier_at(first).is_empty() and Catalog.settlement_pair(Catalog.SETTLEMENT_INDUSTRIAL_SYSTEM).is_empty(),
		"The independent industrial node does not gain a phantom planetary partner or courier")
	expect(Economy.repair_price(first) == 2 and Economy.repair_price(first + 1) == 3
		and Economy.profile(first, -1, 1, 0, false).specialty == "industry"
		and Economy.profile(first + 1, -1, 2, 0, false).specialty == "research",
		"Distinct industrial and scientific purposes affect actual repair costs and commodity profiles")

func _test_freight() -> void:
	var n := Freight.new()
	var m := Economy.new()
	var system := Catalog.RESEARCH_SETTLEMENT_SYSTEM
	var orbital := Catalog.FIRST_SETTLEMENT_SITE + 1
	var ground := orbital + 1
	expect(n.activate_planetary(system, 0.0) and not n.activate_planetary(Catalog.SETTLEMENT_INDUSTRIAL_SYSTEM, 0.0),
		"Research freight activates through the dynamic planetary scheduler; the isolated industry port does not")
	var original := n.snapshot()
	expect(original.ships.size() == 8 and original.frontier_epochs.size() == 2
		and original.planetary.size() == 1 and Catalog.PLANETARY_ROUTE_COUNT == 82,
		"The new science route consumes no legacy global NPC slot and keeps old snapshot dimensions")
	var before := m.stock(orbital, "computers") + m.stock(ground, "computers")
	var departure := 24.0 + float(system % 16)
	n.advance(m, 0.0, departure)
	var service: Dictionary = n.services(system, departure)[0]
	expect(service.in_transit and service.origin == orbital and service.destination == ground
		and service.good == "computers" and service.amount > 0
		and m.stock(orbital, "computers") + m.stock(ground, "computers") + service.amount == before,
		"Real NPC departure removes computers from the orbital market without creating goods")
	var saved := n.snapshot()
	var cold := Freight.new()
	expect(cold.restore(saved, departure, false, false, func(id: int) -> bool: return id == system)
		and cold.snapshot() == saved, "An in-transit dynamic research manifest cold-loads exactly")
	var arrival := departure + Freight.PLANETARY_TRANSIT_SECONDS
	cold.advance(m, departure, arrival)
	expect(m.stock(orbital, "computers") + m.stock(ground, "computers") == before,
		"NPC lunar arrival unloads the same manifest and conserves total market inventory")
	var optics := m.stock(orbital, "optics") + m.stock(ground, "optics")
	var return_departure := departure + Freight.PLANETARY_LEG_SECONDS
	cold.advance(m, arrival, return_departure)
	service = cold.services(system, return_departure)[0]
	expect(service.origin == ground and service.destination == orbital and service.good == "optics"
		and service.amount > 0 and m.stock(orbital, "optics") + m.stock(ground, "optics") + service.amount == optics,
		"Independent reverse freight lifts optics from the scientific surface market")
	cold.advance(m, return_departure, return_departure + Freight.PLANETARY_TRANSIT_SECONDS)
	expect(m.stock(orbital, "optics") + m.stock(ground, "optics") == optics,
		"The completed reverse leg conserves optical products")

func _test_schema73() -> void:
	# Emitted and successfully restored by the exact 0.130.0 runtime. The
	# orbital coordinate was empty old space, not a previously valid berth.
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/settlement_schema73_science_cruise.json"))
	if not expect(raw is Dictionary and int(raw.get("schema", -1)) == 73, "The migration fixture comes from the actual previous schema73 runtime"):
		return
	var state: Dictionary = raw
	var port := Catalog.FIRST_SETTLEMENT_SITE + 1
	var old := Vector3(state.position[0], state.position[1], state.position[2])
	var f := Flight.new()
	expect(f._inside_hull(old, port, float(state.orbit_time)), "The old cruise coordinate lies inside only the newly introduced orbital station")
	if expect(f.restore(state), "An actual schema73 cruise save restores into the new research destination"):
		expect(not f._inside_hull(f.position, port, f.orbit_time) and f.position.distance_to(old) >= float(Catalog.site(port).gate_offset) - 0.01
			and f.ship.hull == float(state.ship.hull), "Only the new orbital collision is moved to a safe approach without damage")
		var active := f.freight.snapshot()
		expect(f.freight.planetary_active(Catalog.RESEARCH_SETTLEMENT_SYSTEM)
			and float(active.planetary[str(Catalog.RESEARCH_SETTLEMENT_SYSTEM)].seed_epoch) == float(state.orbit_time),
			"The newly available research freight starts at the restored epoch without retroactive stock events")
	var forged := state.duplicate(true)
	forged.target = port
	expect(not Flight.new().restore(forged), "Schema73 cannot claim selection of a port introduced in schema74")
	var n := Freight.new()
	n.activate_planetary(Catalog.RESEARCH_SETTLEMENT_SYSTEM, float(state.orbit_time))
	forged = state.duplicate(true)
	forged.freight["planetary"] = n.snapshot().planetary
	expect(not Flight.new().restore(forged), "A known science system cannot smuggle its new dynamic freight state into schema73")
	var clear := state.duplicate(true)
	var position: Vector3 = Orbit.sample(Catalog.star_for(Catalog.RESEARCH_SETTLEMENT_SYSTEM), float(state.orbit_time)).position + Vector3.UP * 4500.0
	clear.position = [position.x, position.y, position.z]
	var unaffected := Flight.new()
	expect(unaffected.restore(clear) and unaffected.position == position and unaffected.ship.hull == float(state.ship.hull),
		"A clear old coordinate is preserved exactly instead of being relocated by the migration")

func _test_voyage() -> void:
	var f := Flight.new()
	expect(f.contract_action() and Fixture.depart(f) and f.select_target(1), "Starter pilot accepts the ordinary paid local delivery")
	f.set_autopilot(true)
	if not expect(advance(f, func() -> bool: return not f.autopilot, 180.0) and f.docked == 1 and f.contract_action() and f.credits >= 240,
		"Ordinary flying and delivery earn the budget for the new settlements without credit injection"):
		return
	if not expect(jump_to(f, Catalog.SETTLEMENT_INDUSTRIAL_SYSTEM), "The new industrial system is reachable by ordinary discovery and paid jump"):
		return
	var port := Catalog.FIRST_SETTLEMENT_SITE
	if not expect(dock_at(f, port), "Autopilot docks intact through the rotating industrial station throat"):
		return
	expect(f.station_services_available() and f.repair_unit_price() == 2, "The industrial node provides its advertised repair service")
	var credits := f.credits
	var quote := f.market_quote("circuits", "buy", 1)
	expect(quote.ok and f.market_trade("circuits", "buy", 1) and f.mining.cargo_amount("circuits") == 1
		and f.credits == credits - int(quote.cost), "Industrial hardware can actually be bought for earned money")
	var d := Dossier.read(f, f.system_id)
	expect(d.population_range == Vector2i(140, 240) and "промышленный" in str(d.population)
		and "ремонт" in str(d.economy), "Industrial census and dossier reflect its distinct operational purpose")
	if f.service_offer("jump_refuel").allowed:
		expect(f.service_action("jump_refuel"), "The industrial station sells real jump fuel")
	if not expect(jump_to(f, Catalog.RESEARCH_SETTLEMENT_SYSTEM), "A second ordinary interstellar leg links the industrial and research systems"):
		return
	port += 1
	if not expect(dock_at(f, port), "Autopilot docks at the research orbital station"):
		return
	var offer := f.courier_offer()
	expect(offer.allowed and f.accept_courier(offer.id), "The research service accepts a real timed instrument-cassette delivery")
	var cold := Flight.new()
	expect(cold.restore(JSON.parse_string(JSON.stringify(f.snapshot()))) and cold.contract_destination == port + 1,
		"A live research courier and dynamic NPC schedule cold-load through the normal save path")
	if not expect(Fixture.depart(cold) and dock_at(cold, port + 1), "Normal autopilot lands inside the moving lunar research hangar"):
		return
	credits = cold.credits
	expect(cold.contract_action() and cold.credits == credits + int(offer.reward),
		"The lunar institute receives the real courier and pays its advertised reward")
	d = Dossier.read(cold, cold.system_id)
	expect(d.population_range == Vector2i(60, 104) and "лунный институт" in str(d.population)
		and "приборостроение" in str(d.economy) and "компьютеры" in "\n".join(d.archive),
		"Research census, market purpose and archive describe the two real operational facilities")
	offer = cold.courier_offer()
	expect(offer.allowed and cold.accept_courier(offer.id), "A separate reverse instrument courier is available at the lunar service")
	if not expect(Fixture.depart(cold) and dock_at(cold, port), "The pilot can launch from the closed lunar hangar and return to orbit"):
		return
	credits = cold.credits
	expect(cold.contract_action() and cold.credits == credits + int(offer.reward) and cold.ship.hull == 100.0,
		"The complete paid round trip finishes intact through both settlement service desks")

func jump_to(f: Flight, destination: int) -> bool:
	f.scan_galaxy()
	if not f.plan_jump(destination) or not Fixture.depart(f):
		return false
	f.change_throttle(0.18)
	return advance(f, func() -> bool: return f.jump_status(destination).ok, 25.0) and f.start_jump() \
		and advance(f, func() -> bool: return f.system_id == destination, 8.0)

func dock_at(f: Flight, port: int) -> bool:
	if not f.select_target(port):
		return false
	f.set_autopilot(true)
	return advance(f, func() -> bool: return not f.autopilot, 270.0) and f.docked == port and f.ship.hull == 100.0

func advance(f: Flight, done: Callable, seconds: float) -> bool:
	for tick in range(ceili(seconds / Fixture.STEP)):
		if done.call():
			return true
		f.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return done.call()

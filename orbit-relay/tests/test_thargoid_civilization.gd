extends SceneTree
const C := preload("res://scripts/sector_catalog.gd")
const F := preload("res://scripts/flight_sim.gd")
const Fronts := preload("res://scripts/faction_fronts.gd")
const Civilization := preload("res://scripts/thargoid_civilization.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PORT := C.FIRST_THARGOID_SITE
const HOME := 419885686
const SHIFT := Civilization.SHIFT
var checks := 0
var failures := 0


func _initialize() -> void:
	_addresses()
	_stages()
	_conservation()
	_supplies()
	_idle()
	_migration()
	print("Thargoid civilization: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _check(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		printerr(label)
		failures += 1
	return value


func _addresses() -> void:
	var pilot := F.new()
	for colony: Dictionary in C.thargoid_colonies():
		var id := int(colony.system)
		_check(C.system(id).name == C.sector_reference(id).name and C.site(C.star_for(id)).name == C.system(id).name,
			"Actual DOS address " + str(id))
		_check(C.is_thargoid_port(colony.port) and not C.is_dos_site(colony.port) and C.is_procedural_port(colony.port)
			and C.system_of_site(colony.port) == id and C.ports_for(id) == [colony.port], "Stable appended port bank")
		_check(not pilot.station_operational(colony.port) and not pilot.thargoid_action("route", colony.port)
			and not pilot.system_known(id), "No flight to a planned colony")
	_check(not C.is_thargoid_port(C.FIRST_THARGOID_SITE - 1) and not C.is_thargoid_port(C.SITE_ID_LIMIT),
		"Isolated from prior DOS bank and invalid addresses")


func _stages() -> void:
	var p := F.new()
	p._advance_world_calendar(599.99)
	_check(p.thargoid_status().stations == 0 and p.thargoid_status().fleet == 3, "Survey and assembly take time")
	p._advance_world_calendar(0.01)
	var status := p.thargoid_status()
	_check(status.stations == 1 and status.population == 48 and p.thargoid_level(PORT) == 1, "First staffed outpost")
	_check(p.factions.controller(HOME) == Fronts.THARGOIDS and p.factions.owner(HOME) == -1
		and p.factions.system_state(HOME).owner == Fronts.THARGOIDS and p.system_faction_name(HOME) == "Таргоиды",
		"Independent government with no human military or customs issuer")
	_check(not p.system_known(HOME) and p.thargoid_action("route", PORT) and p.system_known(HOME)
		and p.station_operational(PORT) and p.system_dossier(HOME).ports == [PORT], "Accept the outpost broadcast")
	_check(not p.thargoid_action("deliver", PORT) and not p.thargoid_action("deliver", 0), "No remote donation")
	_check(not p.thargoid_action("route", PORT) and p.jump_target < 0, "A radio contact is not a jump bridge")
	var pre := F.new()
	var old := pre.snapshot()
	old.target = PORT
	_check(not pre.restore(old), "No dormant destination injection")
	_check(p.market_profile(PORT).owner == Fronts.THARGOIDS and not p.market_profile(PORT).get("upgraded", false),
		"The port starts at baseline output")
	p._advance_world_calendar(30.0 * SHIFT)
	_check(p.market_profile(PORT).get("upgraded", false) and p.thargoid_level(PORT) == 3,
		"Established shipyard replenishes specialist goods faster")
	var mine: int = C.mines_for(HOME)[0]
	var before_visit := p.snapshot()
	_check(not before_visit.mining.has("sector_reserves") and p.mining.reserve_at(mine) < int(C.site(mine).reserve),
		"Faction work never creates a pilot mining record")
	var remaining := p.mining.reserve_at(mine)
	_check(p.mining.extract_remote(mine, 2) == 2, "Pilot takes a second share of the same seam")
	var snapshot := p.snapshot()
	var loaded := F.new()
	if not _check(loaded.restore(JSON.parse_string(Session._state_bytes(snapshot).get_string_from_utf8()))
			and loaded.thargoid_status() == p.thargoid_status() and loaded.mining.reserve_at(mine) == remaining - 2
			and int(snapshot.mining.sector_reserves[str(mine)]) == int(C.site(mine).reserve) - 2,
			"Replay both journals and charge the same seam exactly once for each"):
		return
	for test: String in ["early", "foreign", "negative", "oversize", "depleted", "missing", "fractional", "future", "unbuilt"]:
		var bad: Dictionary = snapshot.duplicate(true)
		match test:
			"early": bad.thargoids.journal[0][0] = 0
			"foreign": bad.thargoids.journal[0] = [1, 2, 1]
			"negative": bad.thargoids.journal[0][2] = -1
			"oversize": bad.thargoids.journal[0][2] = 20
			"depleted": bad.mining["sector_reserves"] = {str(C.mines_for(HOME)[0]): 0}
			"missing": bad.erase("thargoids")
			"fractional": bad.thargoids.clock = 1.5
			"future": bad.thargoids.clock += 10
			"unbuilt": bad.thargoids.journal[0] = [0, PORT, 1]
		var before := loaded.snapshot()
		_check(not loaded.restore(bad) and loaded.snapshot() == before, "Atomic rejection " + test)


func _conservation() -> void:
	var p := F.new()
	var q := F.new()
	var civ := p.thargoids
	var previous := 0
	for tick in range(1, 91):
		p._advance_world_calendar(SHIFT)
		var status := p.thargoid_status()
		_check(status.population >= previous, "Habitat growth")
		previous = int(status.population)
		var raw := {"ore": 8, "crystal": 14, "ice": 12, "alloys": 6}
		for key: String in civ.mined:
			var id := int(key)
			var original: Dictionary = C.site(id)
			var remaining := p.mining.reserve_at(id)
			if not _check(remaining >= Civilization.RESERVE and remaining + int(civ.mined[key]) == int(original.reserve),
					"Extraction conserves the shared seam"):
				return
			raw[original.resource] += int(civ.mined[key])
		var vessels := 3
		for rank: int in civ.levels:
			for step in range(rank):
				var bill: Array = Civilization.COSTS[step]
				raw.alloys -= int(bill[0]) + 2
				raw.ice -= int(bill[1]) + 1
				raw.crystal -= int(bill[2])
				vessels += 1
		_check(raw.ore + 2 * raw.alloys == status.ore + 2 * status.alloys and status.ice == raw.ice and status.crystal == raw.crystal
			and vessels == status.fleet, "Materials are consumed exactly once, including transport construction")
	_check(civ.levels == [3, 3, 3, 3, 3, 3] and civ.fleet == 21, "All six mature colonies are attainable without the pilot")
	q._advance_world_calendar(90.0 * SHIFT)
	_check(q.thargoid_status() == p.thargoid_status() and q.thargoids.snapshot() == civ.snapshot()
		and q.mining.snapshot() == p.mining.snapshot(), "A single time skip preserves all decisions and extraction")
	var old: int = civ.snapshot().journal.size()
	civ.advance(p, 3155760000.0)
	_check(civ.snapshot().journal.size() == old and p.thargoid_status().population == 4320, "A mature network has bounded history and population")


func _supplies() -> void:
	var p := F.new()
	p._advance_world_calendar(600.0)
	p.system_id = HOME
	p.cartography.mark_discovered(HOME, p.orbit_time)
	p.target = PORT
	p._dock()
	var repair := p.repair_unit_price()
	var initial := p.credits
	var crystals := int(p.thargoids.stock.crystal)
	var funds := p.thargoids.budget
	_check(p.mining.insert_cargo("crystal", 5), "Prepare a five-unit shipment")
	for i in range(5):
		_check(p.thargoid_action("deliver", PORT), "Transfer one owned crystal")
	_check(not p.thargoid_action("deliver", PORT) and p.thargoids.trust == 5 and p.thargoids.stock.crystal == crystals + 5
		and p.credits == initial + 360 and p.thargoids.budget + 360 == funds and p.repair_unit_price() == repair - 1,
		"Cargo, trust, repair discount and both balances settle together")
	var report := Session.new().export_report(p.snapshot(), "user://civilization.zip")
	var copy := F.new()
	_check(report.ok and report.flight_state_source == "live" and Import.load_report(report.path, copy.restore) == OK
		and copy.docked == PORT and copy.thargoid_status() == p.thargoid_status() and copy.repair_unit_price() == repair - 1,
		"ZIP restore retains the correct faction, station, trust and ledger")
	p._advance_world_calendar(288 * SHIFT)
	p._hold_docked_pose()
	_check(p.mining.insert_cargo("crystal", 1) and p.thargoid_action("deliver", PORT) and F.new().restore(p.snapshot()),
		"A delivery after construction has finished survives a reload")


func _idle() -> void:
	var p := F.new()
	# Reserve the first system's only ore deposit for a pilot.
	var ore: int = C.mines_for(HOME)[0]
	var reserve := p.mining.reserve_at(ore)
	p.mining._site_id = ore
	p.mining.phase = 1
	p.thargoids.advance(p, 500 * SHIFT)
	_check(p.mining.reserve_at(ore) == reserve and p.thargoids.level(PORT) == 1 and p.thargoids.level(PORT + 1) == 0,
		"An occupied ore seam holds up expansion without duplicating resources")
	p.mining.phase = 0
	p.thargoids.advance(p, 700 * SHIFT)
	var copy := Civilization.new()
	_check(p.thargoids.levels.count(3) == 6 and copy.restore(p.thargoids.snapshot(), 700 * SHIFT)
		and copy.stock == p.thargoids.stock and copy.population == p.thargoids.population, "Release the drill after a long hold")


func _migration() -> void:
	var p := F.new()
	var state := p.snapshot()
	state.schema = 91
	state.erase("thargoids")
	var fresh := F.new()
	_check(fresh.restore(state) and fresh.thargoid_status().stations == 0, "Previous version starts with a new expedition")
	state.target = PORT
	_check(not fresh.restore(state), "Previous versions cannot reference new stations")

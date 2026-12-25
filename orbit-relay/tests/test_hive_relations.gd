extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const E := preload("res://scripts/port_economy.gd")
const D := preload("res://scripts/thargoid_diplomacy.gd")
const Save := preload("res://scripts/session_io.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Galaxy := preload("res://scripts/galaxy_map.gd")
const Sector := preload("res://scripts/sector_map.gd")
const SHIFT := E.SUPPLY_INTERVAL
const HOME := C.THARGOID_SYSTEMS[0]
const BORDER := C.THARGOID_SYSTEMS[1]
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr(label)


func _copy(sim: Flight) -> Flight:
	var fresh := Flight.new()
	_check(fresh.restore(Save._parse_save(Save._state_bytes(sim.snapshot()))), "Round trip at %s" % sim.orbit_time)
	return fresh


func _run() -> void:
	_markets()
	_replay()
	_actions()
	_corruptions()
	await _notices()
	print("Hive relations: %d checks, %d failures." % [checks, failures])
	quit(int(failures != 0))


func _markets() -> void:
	var sim := Flight.new()
	_check(not sim.diplomacy_action("guard", 0) and not sim.diplomacy_action("talk", 0), "No remote access")
	sim._advance_world_calendar(8 * SHIFT - 0.1)
	_check(sim.diplomacy_status().rows[0].sent == 0, "No shipment until the first shipyard")
	var stock := mini(E.MAX_STOCK, sim.market.stock(1, "protein") + E.supply_flow("protein", sim.market_profile(1)))
	sim._advance_world_calendar(0.1)
	var first: Dictionary = sim.diplomacy_status().rows[0]
	_check(first.sent == 1 and first.cargo == 3 and sim.market.stock(1, "protein") == stock - D.LOAD,
		"The dispatch removes the promised cargo after the supply tick")
	_check(not sim.system_known(HOME), "Trade does not reveal the port")
	var before := sim.market.stock(D.HUB, "protein")
	sim._advance_world_calendar(4 * SHIFT)
	_check(sim.market.stock(D.HUB, "protein") == before + D.LOAD and sim.diplomacy_status().rows[0].delivered == 1,
		"Destination receives the first real cargo exactly once")
	_check(sim.market.stock(D.HUB, "cultures") == E._initial_count(D.HUB, "cultures") - D.LOAD,
		"Return cargo loaded on the other side")
	var recorded := sim.snapshot()
	_check(not recorded.market.has(str(D.HUB)) and recorded.hive_exchange.size() == 2, "Uncharted depot is not a pilot market")
	var invalid := recorded.duplicate(true)
	invalid.hive_exchange["ore"] = 48
	_check(not Flight.new().restore(invalid), "Only goods from the treaty can change an undiscovered inventory")
	invalid = recorded.duplicate(true)
	invalid.market[str(D.HUB)] = invalid.hive_exchange
	_check(not Flight.new().restore(invalid), "Duplicate inventories rejected")
	invalid.hive_exchange = {}
	_check(not Flight.new().restore(invalid), "An unknown hive cannot inject a pilot market")
	var cold := _copy(sim)
	_check(cold.market.snapshot() == sim.market.snapshot() and not cold.system_known(HOME), "Unknown working hive can be restored")
	# Saturate the receiving dock during the crossing, then wait. No
	# second draw for piracy and no silent partial credit when room returns.
	var crowded := Flight.new()
	crowded._advance_world_calendar(11 * SHIFT)
	crowded.cartography.mark_discovered(HOME, crowded.orbit_time)
	crowded.market.change_stock(D.HUB, "protein", E.MAX_STOCK)
	crowded._advance_world_calendar(SHIFT)
	_check(crowded.diplomacy.snapshot().rows[0].due == -1 and crowded.diplomacy_status().rows[0].cargo == 3
		and crowded.market.stock(D.HUB, "protein") == E.MAX_STOCK - 1, "Full warehouse holds all three units")
	var queued := _copy(crowded)
	queued._advance_world_calendar(2 * SHIFT)
	_check(queued.market.stock(D.HUB, "protein") == E.MAX_STOCK and queued.diplomacy_status().rows[0].delivered == 1,
		"Wait survives a save, pending shipment settles once")


func _replay() -> void:
	var fast := Flight.new()
	var split := Flight.new()
	fast._advance_world_calendar(288 * SHIFT)
	var refit := [0, 0]
	for step in range(1, 289):
		var prev := split.diplomacy_status()
		split._advance_world_calendar(117.5)
		split._advance_world_calendar(SHIFT - 117.5)
		var status := split.diplomacy_status()
		for row: Dictionary in status.rows:
			_check(row.sent == row.delivered + row.lost + row.robbed + row.cargo / D.LOAD, "Every cargo has a unique owner")
			if prev.rows[row.id].lost != row.lost:
				refit[row.id] = step + D.REFIT
				split = _copy(split)
			if step < refit[row.id]:
				_check(row.cargo == 0 and prev.rows[row.id].sent == row.sent, "Replacement delay on every lost hull")
			var loot: Dictionary = split.piracy.loot.get(str(Havens.port_for(D.FENCES[row.id])), {})
			_check(int(loot.get(D.EXPORT[row.id], 0)) + int(loot.get(D.RETURN[row.id], 0)) == row.robbed * D.LOAD,
				"Stolen units can be purchased at the correct fence")
	_check(split.diplomacy.snapshot() == fast.diplomacy.snapshot() and split.piracy.loot == fast.piracy.loot
		and split.market.snapshot() == fast.market.snapshot(), "A day skip and split steps with reloads agree")
	var totals := split.diplomacy_status()
	_check(totals.rows.all(func(r): return r.lost > 0 and r.robbed > 0 and r.delivered > 0)
		and totals.history.size() == D.HISTORY, "Losses, theft, recovery and bounded news")
	var old := fast.snapshot()
	old.schema = 92
	# A day of treaty traffic now leaves pirate base records. Schema 92
	# predates the new warehouses and can only carry the old fence stock.
	_check(old.has("underworld") and not Flight.new().restore(old), "A mixed-format warehouse cannot be downgraded")
	preload("res://tests/flight_fixture.gd").remove_schema_95_from_legacy(old)
	old.erase("diplomacy")
	old.erase("first_contact")
	# Real old saves cannot contain a remote change at an undiscovered hive.
	old.erase("hive_exchange")
	var migrated := Flight.new()
	_check(migrated.restore(old) and migrated.diplomacy_status().history.is_empty(), "No retroactive deliveries on upgrade")
	migrated = _copy(migrated)
	migrated._advance_world_calendar(SHIFT)
	_check(migrated.diplomacy_status().rows[1].wars == 0, "Established colonies do not create backdated grievances")


func _actions() -> void:
	var sim := Flight.new()
	sim._advance_world_calendar(11 * SHIFT)
	sim._port_account.leave()
	sim.system_id = HOME
	sim.cartography.mark_discovered(HOME, sim.orbit_time)
	sim.target = D.HUB
	sim._dock()
	sim.mining.insert_cargo("crystal", 4)
	_check(not sim.diplomacy_action("talk", 0), "An introduction requires one legitimate supply")
	for i in 2:
		_check(sim.thargoid_action("deliver", D.HUB), "Own crystals delivered to the first hub")
	var refused := sim.snapshot()
	_check(not sim.diplomacy_action("talk", 2) and not sim.diplomacy_action("contact", 1)
		and not sim.diplomacy_action("pay", -1) and sim.snapshot() == refused, "Unknown requests are atomic")
	_check(sim.diplomacy_status().rows[1].phase == "Война" and sim.diplomacy_action("talk", 1), "Immediate mediation")
	_check(sim.diplomacy_status().rows[1].phase == "Перемирие" and not sim.diplomacy.contested(D.HUB + 1)
		and not sim.diplomacy_action("talk", 1) and sim.mining.cargo_amount("crystal") == 1, "Repeated tap cannot spend another crystal")
	var cash := sim.credits
	_check(sim.diplomacy_action("guard", 1) and not sim.diplomacy_action("guard", 1)
		and sim.credits == cash - D.COST and sim.diplomacy_status().rows[1].guarded == 12, "Guard contract debited once")
	var copy := _copy(sim)
	copy._advance_world_calendar(6 * SHIFT)
	_check(copy.diplomacy_status().rows[1].phase == "Торговля" and copy.diplomacy_status().rows[1].sent == 1
		and copy.diplomacy_status().rows[1].guarded == 6, "Resumed contract and trade")
	copy._advance_world_calendar(6 * SHIFT)
	_check(copy.diplomacy_status().rows[1].guarded == 0 and not copy.diplomacy_action("guard", 1), "Expiry without automatic renewal")


func _corruptions() -> void:
	var sim := Flight.new()
	sim._advance_world_calendar(12 * SHIFT)
	var prior := sim.snapshot()
	for column: String in ["score", "delivered", "due", "sent", "guard", "cooldown", "talks", "wins", "pressure", "ceasefire"]:
		var corrupt := prior.duplicate(true)
		corrupt.diplomacy.rows[1][column] = 100001
		_check(not sim.restore(corrupt) and sim.snapshot() == prior, "Bad " + column + " rejected without side effects")
	for field: String in ["first", "clock", "seen", "established", "origin", "history", "rows"]:
		var corrupt := prior.duplicate(true)
		corrupt.diplomacy[field] = 0.5
		_check(not sim.restore(corrupt) and sim.snapshot() == prior, "Invalid " + field)
	prior.diplomacy.rows[0].delivered += 1
	_check(not sim.restore(prior), "Duplicate unloading rejected")


func _notices() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(11 * SHIFT)
	var hub := D.HUB + 1
	_check(pilot.factions.controller(BORDER) == 2 and pilot.factions.owner(BORDER) == -1
		and pilot.market_profile(hub).blockaded, "Civilian jurisdiction remains independent")
	_check(pilot.news_article("hive-1-11-conflict").is_empty(), "Report waits for its edition")
	pilot._advance_world_calendar(61.0)
	_check(pilot.news_article("hive-1-11-conflict").get("system", -1) == BORDER, "Local issue reports the frontier")
	pilot._port_account.leave()
	pilot.system_id = BORDER
	pilot.docked = -1
	pilot.cartography.mark_discovered(BORDER, pilot.orbit_time)
	pilot.target = hub
	var galaxy := Galaxy.new()
	var local := Sector.new()
	root.add_child(galaxy)
	root.add_child(local)
	galaxy.open(pilot)
	galaxy._select_system(BORDER)
	_check("Война" in galaxy._description.text and "Стыковка открыта" in galaxy._description.text, "Galaxy war warning")
	galaxy.close()
	local.open(pilot)
	local._select_site(hub)
	_check(local._chart.border_alerts.has(hub) and "Война" in local._detail.text, "Local war marker")
	local.close()
	pilot._advance_world_calendar(4 * SHIFT)
	_check(pilot.diplomacy.border_notice(hub) == "Блокада" and not pilot.market_profile(hub).get("upgraded", false),
		"Contested shipyard loses its supply upgrade")
	pilot._advance_world_calendar(6 * SHIFT)
	local.open(pilot)
	_check(local._chart.border_alerts.is_empty() and pilot.market_profile(hub).get("upgraded", false),
		"Supply and map clear after the blockade")
	local.queue_free()
	galaxy.queue_free()
	await process_frame

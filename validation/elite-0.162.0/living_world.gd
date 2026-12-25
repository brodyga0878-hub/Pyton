extends SceneTree
## Replay the same full day as a calendar wait and as 288 individual shifts.
## The second voyage changes process state by restoring a report every hour.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Economy := preload("res://scripts/port_economy.gd")
const MARS := 1764891747
const SYSTEMS := [C.SOLAR_SYSTEM, C.LAVE_SYSTEM, C.LAVE_SYSTEM + 1, 949736, 906896, 906900]
var checks := 0
var failures := []
var statistics := {}


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures.append(label)
	return ok


func _initialize() -> void:
	_compare()
	var result := {"verified": failures.is_empty(), "checks": checks, "failures": failures, "statistics": statistics,
		"systems": SYSTEMS, "elapsed_seconds":86400, "shift_seconds":300, "hourly_reports":24}
	var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("living_world.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  ", true) + "\n")
	file.close()
	print(JSON.stringify(result))
	quit(int(not failures.is_empty()))


func _compare() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	sim.target = MARS
	sim._dock()
	for region: int in SYSTEMS:
		sim.cartography.mark_discovered(region, sim.orbit_time)
		sim.supply_network.activate(region)
	_check(sim.roster.act(sim, "watch"), "Monitor Sol")
	_check(sim.guild.act(sim, "join") and sim.guild.act(sim, "accept"), "Accept a timed warrant")
	_check(sim.director.act(sim, "invest"), "Industrial investment")
	var split := Flight.new()
	if not _check(split.restore(sim.snapshot()), "Read initial state"):
		return
	sim._advance_world_calendar(86400.0)
	sim._hold_docked_pose()
	_check(Flight.new().restore(sim.snapshot()), "Day-long wait")
	for hour in 24:
		for shift in 12:
			split._advance_world_calendar(Economy.SUPPLY_INTERVAL)
		split._hold_docked_pose()
		var saved := split.snapshot()
		var report := Session.new().export_report(saved, "user://world-%02d.zip" % hour)
		var fresh := Flight.new()
		if not _check(report.ok and report.flight_state_source == "live" and Import.load_report(report.path, fresh.restore) == OK, "Reload hour %d" % (hour+1)):
			return
		var loaded := fresh.snapshot()
		for key in ["supply_network", "market", "piracy", "underworld", "pilot_roster", "guild", "trade_director", "credits"]:
			_check(loaded.get(key) == saved.get(key), "Restored %s at hour %d" % [key, hour+1])
		split = fresh
	var a := sim.snapshot()
	var b := split.snapshot()
	for key in ["supply_network", "market", "piracy", "underworld", "pilot_roster", "guild", "trade_director", "credits"]:
		_check(a.has(key) and a[key] == b.get(key), "Same day-end " + key)
	_check(sim.guild.missed == 1 and not sim.guild.hunting() and sim.guild.claims == 0, "One expired warrant")
	var trade := sim.piracy
	var business := sim.director.snapshot()
	var plants := 0
	var extra := 0
	var guards := 0
	for plant: Dictionary in business.plants.values():
		plants += plant.upgrades.size()
		extra += plant.extra
	for board: Dictionary in business.councils.values():
		guards += board.guards
	var network := {"incoming_t":0,"sold_t":0,"seized_t":0,"raids":0,"revenue":0}
	for base: Dictionary in sim.underworld.bases.values():
		network.incoming_t += base.arrivals
		network.sold_t += base.sold
		network.seized_t += base.seized
		network.raids += base.raids
		network.revenue += base.revenue
	var veterans := 0
	for ship in range(1,trade.CAPACITY+1):
		_check(trade.captain(ship) == split.piracy.captain(ship), "Crew of ship %d" % ship)
		if trade.captain(ship).veteran:
			veterans += 1
	statistics = {"interstellar_deliveries":trade.total,"robbed_freighters":trade.robbed,"lost_freighters":trade.lost,
		"veterans":veterans,"convoy_runs_sol":sim.roster.snapshot().regions[str(C.SOLAR_SYSTEM)].runs,
		"councils":business.councils.size(),"production_upgrades":plants,"bonus_output_t":extra,"guards_hired":guards,
		"pirate_bases":network,"captain_income_due":business.plants[str(MARS)].earned}
	_check(trade.total > 0 and business.councils.size() == SYSTEMS.size() and plants > 1, "Autonomous orders and production")
	_check(network.incoming_t > 0 and network.raids > 0 and network.seized_t > 0, "Loot, response and police raids")

extends SceneTree
## The same day is run once as a calendar wait and once as 288 shifts.
## The second voyage is reloaded into a fresh simulator from a ZIP every hour.
## Lave is the controlled initial berth. Both runs begin the day at Mars High.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const MARS := 1764891747
const SYSTEMS := [C.SOLAR_SYSTEM, C.LAVE_SYSTEM, C.LAVE_SYSTEM + 1, 949736, 906896, 906900]
const MODULES := ["supply_network", "market", "piracy", "underworld", "pilot_roster", "guild", "trade_director", "credits",
	"company", "territory", "cartels", "hive_council", "diplomacy", "thargoids", "hive_exchange", "state_finance", "customs"]
var checks := 0
var failures := []
var statistics := {}
var hours := 0
var day_fields := 0


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures.append(label)
	return ok


func _initialize() -> void:
	_compare()
	var result := {"verified": failures.is_empty(), "checks": checks, "failures": failures, "statistics": statistics,
		"systems": SYSTEMS, "elapsed_seconds":86400, "shift_seconds":300, "hourly_reports":hours,
		"day_snapshot_fields":day_fields, "comparison":"All snapshot fields plus derived officials and captain records"}
	var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("living_world.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(result, "  ", true) + "\n")
	file.close()
	print(JSON.stringify(result))
	quit(int(not failures.is_empty()))


func _same(one: Flight, two: Flight, label: String) -> void:
	var a := one.snapshot()
	var b := two.snapshot()
	_check(a.size() == b.size(), label + " keys")
	for key: String in a:
		_check(b.has(key) and b[key] == a[key], label + " " + key)
	_check(one.thargoids.levels == two.thargoids.levels and one.thargoids.population == two.thargoids.population
		and one.thargoids.fleet == two.thargoids.fleet and one.thargoids.mined == two.thargoids.mined
		and one.thargoids.stock == two.thargoids.stock and one.thargoids.budget == two.thargoids.budget, label + " hive reconstruction")
	for region: int in C.TERRITORY_SYSTEMS:
		_check(one.territory.control(region) == two.territory.control(region)
			and one.customs_status(region).authority == two.customs_status(region).authority, label + " jurisdiction " + str(region))


func _start() -> Flight:
	var sim := Lave.create()
	sim.credits = 50000
	_check(sim.territory.act(sim, "charter"), "Open Lave and Diso frontier programme")
	for region: int in SYSTEMS:
		sim.cartography.mark_discovered(region, sim.orbit_time)
		sim.supply_network.activate(region)
	# Finance a Lave-based Adder with the regular company actions.
	for command: String in ["co_open", "co_fund", "co_fund", "co_fund", "co_fund", "co_loan", "co_buy", "co_hire", "co_auto"]:
		_check(sim.company.act(sim, command), "Commercial action " + command)
	sim.system_id = C.SOLAR_SYSTEM
	sim.frame.reset_on_arrival()
	sim.target = MARS
	sim._dock()
	_check(sim.roster.act(sim, "watch"), "Monitor Sol")
	_check(sim.guild.act(sim, "join") and sim.guild.act(sim, "accept"), "Accept a timed warrant")
	_check(sim.director.act(sim, "invest"), "Industrial investment")
	return sim


func _compare() -> void:
	var sim := _start()
	var split := Flight.new()
	if not _check(split.restore(sim.snapshot()), "Read initial state"):
		return
	_same(sim, split, "Initial")
	sim._advance_world_calendar(86400.0)
	sim._hold_docked_pose()
	var end := Flight.new()
	if _check(end.restore(sim.snapshot()), "Day-long wait"):
		_same(sim, end, "Day-long restore")
	_summarise(sim)
	for hour in 24:
		for shift in 12:
			split._advance_world_calendar(Economy.SUPPLY_INTERVAL)
		split._hold_docked_pose()
		var report := Session.new().export_report(split.snapshot(), "user://world-%02d.zip" % hour)
		var fresh := Flight.new()
		if not _check(report.ok and report.flight_state_source == "live" and Import.load_report(report.path, fresh.restore) == OK, "Reload hour %d" % (hour+1)):
			return
		hours += 1
		_same(split, fresh, "Restored hour %d" % hours)
		split = fresh
	_same(sim, split, "Same day-end")
	var a := sim.snapshot()
	day_fields = a.size()
	for key in MODULES:
		_check(a.has(key), "Activity recorded " + key)
	for ship in range(1,sim.piracy.CAPACITY+1):
		_check(sim.piracy.captain(ship) == split.piracy.captain(ship), "Crew of ship %d" % ship)
	_check(sim.company.fleet_status(sim) == split.company.fleet_status(split), "Player fleet screen matches")


func _summarise(sim: Flight) -> void:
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
		if trade.captain(ship).veteran:
			veterans += 1
	var company := sim.company.snapshot()
	var front := sim.territory.snapshot()
	var territory := {"stations":0,"plants":0,"output":0,"wars":0,"captures":0,"jurisdictions":[]}
	for i in front.rows.size():
		var row: Dictionary = front.rows[i]
		var region: int = C.TERRITORY_SYSTEMS[i]
		territory.stations += int(row.open > 0)
		territory.plants += int(row.plant > 0)
		territory.output += row.made
		territory.wars += row.wars
		territory.captures += row.captures
		territory.jurisdictions.append({"system": C.system(region).name, "authority":sim.territory.owner(region),
			"campaigns":row.wars,"captures":row.captures})
	var hive := {"levels":sim.thargoids.levels, "population":sim.thargoids.population, "fleet":sim.thargoids.fleet,
		"council": sim.hive_council.snapshot().get("rows", []), "agreements":[]}
	for treaty: Dictionary in sim.diplomacy.snapshot().rows:
		hive.agreements.append({"sent":treaty.sent, "delivered":treaty.delivered, "lost":treaty.lost, "robbed":treaty.robbed, "wars":treaty.wars})
	statistics = {"interstellar_deliveries":trade.total,"robbed_freighters":trade.robbed,"lost_freighters":trade.lost,
		"veterans":veterans,"convoy_runs_sol":sim.roster.snapshot().regions[str(C.SOLAR_SYSTEM)].runs,
		"councils":business.councils.size(),"production_upgrades":plants,"bonus_output_t":extra,"guards_hired":guards,
		"pirate_bases":network,"pilot_dividends_due":business.plants[str(MARS)].earned,
		"company":{"opening_equity":company.funds,"current_cash":company.cash,"ships":company.ships.size(),"runs":company.runs,
			"tonnes":company.tonnes,"losses":company.losses,"robbed":company.robbed,"loan_payments":company.paid,
			"debt":company.debt,"bankruptcies":company.failed,"income":company.income,"expenses":company.expenses},
		"front":territory,"hive":hive,"cartels":trade.cartels.ledger.duplicate()}
	_check(trade.total > 0 and business.councils.size() == SYSTEMS.size() and plants > 1, "Autonomous orders and production")
	_check(network.incoming_t > 0 and network.raids > 0 and network.seized_t > 0, "Loot, response and police raids")
	_check(company.runs > 0 and company.issued == 1 and company.paid == 2520 and company.debt == 0, "Freighter and loan settled")
	_check(territory.stations > 0 and territory.plants > 0 and territory.wars > 0 and territory.captures > 0, "New settlements and capture")
	_check(hive.council.size() == 2 and hive.levels.has(3), "Hive development and councils")
	_check(trade.cartels.ledger.attacks > 0, "Rival pirate groups")

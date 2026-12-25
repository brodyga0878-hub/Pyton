extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Industry := preload("res://scripts/industrial_development.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Session := preload("res://scripts/session_io.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_shortages()
	_month()
	for reason in failures:
		printerr(reason)
	print("Industrial development: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _shortages() -> void:
	var model := Industry.new()
	var market := Economy.new()
	var carrier := {"phase": "waiting_stock"}
	var exports := {"dispatched": 0, "delivered": 0}
	var accounts := [{"balance": 0}, {"balance": 0}]
	for port: int in [1, Catalog.FRINGE_SECOND_PORT]:
		market.change_stock(port, "ore", -market.stock(port, "ore"))
	model.advance(market, carrier, exports, 0, accounts, [0, 0])
	_check(model.mined == 0 and model.local_sales == 0 and model.snapshot().mine_action == "funds",
		"No production is paid with an empty state budget or undelivered chips")
	accounts[0].balance = Industry.SHIFT_COST
	market.change_stock(1, "rations", -market.stock(1, "rations"))
	model.advance(market, carrier, exports, 0, accounts, [0, 0])
	_check(model.mined == 0 and model.snapshot().mine_action == "rations", "Miners require provisions")
	market.change_stock(1, "rations", 1)
	model.advance(market, carrier, exports, 0, accounts, [0, 0])
	_check(model.mined == 8 and market.stock(1, "ore") == 8 and market.stock(1, "rations") == 0
		and model.extraction_cost() == 120, "An actual shift consumes provisions, pays the crew and stocks the supplier")
	market.change_stock(1, "ore", 6)
	model.advance(market, carrier, exports, 0, accounts, [0, 0])
	_check(model.mined == 8 and model.snapshot().mine_action == "reserve", "Available lots suspend new mining")
	var chips := market.stock(10, "circuits")
	var optics := market.stock(10, "optics")
	model.advance(market, carrier, exports, 8, accounts, [0, 0])
	_check(model.local_sales == 4 and market.stock(10, "circuits") == chips - 4
		and market.stock(10, "optics") == optics - 4, "A low League balance prioritises actual local assembly")
	exports.dispatched = 4
	model.advance(market, carrier, exports, 8, accounts, [0, 0])
	_check(model.local_sales == 4 and model.consumed == 0, "Freight in transit cannot be resold or used by the workshops")


func _month() -> void:
	var sim := Flight.new()
	sim._advance_world_calendar(3599.0)
	var base := sim.interstate_industry_status()
	_check(int(base.produced) == 64 and base.npc.phase == "waiting_stock", "Reproduce the previous production plateau")
	var previous := sim.snapshot()
	var direct := Flight.new()
	_check(direct.restore(previous), "Start the uninterrupted run with identical commercial treaties")
	previous.schema = 87
	previous.erase("industrial_development")
	var old := Flight.new()
	_check(old.restore(previous) and old.industrial_development_status().rounds == 0, "An older voyage starts without backdated shifts")
	var last := 0
	for end: int in [3600, 3650, 3830, 7200, 28890, 86400, 604800, 2592000]:
		sim._advance_world_calendar(end - sim.orbit_time)
		var development := sim.industrial_development_status()
		var factory := sim.interstate_industry_status()
		var exports := sim.industrial_export_status()
		var power := sim.industrial_power_status()
		var accounts: Array = sim.state_finance_status().treasuries
		var ledger := sim.industrial_ledger_status()
		_check(development.rounds == floori(float(end) / 3600.0) and factory.produced >= last,
			"One decision per hour at %d" % end)
		if end >= 7200:
			_check(factory.produced > (64 if end == 7200 else last) and factory.npc.completed > 8 and exports.completed > 7 and power.completed > 1,
				"All three routes keep working at %d" % end)
		last = int(factory.produced)
		_check(factory.npc.completed * 8 == factory.ore + factory.produced
			and exports.dispatched + development.local_sales <= factory.produced
			and development.consumed <= exports.delivered and power.reinvested_units * 2 <= exports.delivered + development.local_sales,
			"No shipment, factory input, local sale or energy reimbursement exceeds settled stock at %d" % end)
		var costs := [0, 0]
		for upgrade: Dictionary in development.upgrades:
			costs[int(upgrade.owner)] += development.investment_cost
			_check(sim.station_operational(upgrade.port) and sim.market_profile(upgrade.port).get("upgraded", false)
				and sim.factions.owner(Catalog.system_of_site(upgrade.port)) == upgrade.owner, "Investment requires an operating colony")
		_check(accounts[0].industrial_income == factory.npc.spent - factory.npc.loaded_cost - development.mine_cost - costs[0]
			and accounts[1].industrial_income == exports.spent - exports.loaded_cost + development.device_revenue - costs[1],
			"Earned income excludes booked loads and includes payroll and equipment at %d" % end)
		for a in accounts:
			_check(a.balance == 4800 + a.customs_income + a.industrial_income + a.tariffs - a.payouts and a.balance >= 0,
				"Public funds reconcile at %d" % end)
		_check(sim.credits == 0 and power.buyer_balance == 2600 + power.reinvested - power.paid
			and exports.buyer_balance == 2400 + development.retail_sales - exports.paid
			and ledger.recorded_count == factory.npc.completed + exports.completed + power.completed,
			"Each carrier settles once without touching pilot cash at %d" % end)
		var cold := Flight.new()
		var bytes := Session._state_bytes(sim.snapshot())
		if not _check(bytes.size() > 0 and cold.restore(Session._parse_save(bytes))
				and cold.industrial_development_status() == development and cold.state_finance_status().treasuries == accounts
				and cold.industrial_ledger_status() == ledger, "Check the actual save encoder, loader and receipts at %d" % end):
			return
		sim = cold
		if end == 86400:
			direct._advance_world_calendar(end - direct.orbit_time)
			_check(direct.market.snapshot() == sim.market.snapshot() and direct.diplomacy.snapshot() == sim.diplomacy.snapshot(),
				"All markets and in-flight shipments agree after a direct skip and serial reloads")
			old._advance_world_calendar(end - old.orbit_time)
			# Schema 87 has no alien stations. Its first trade starts eight
			# shifts after migration. The delayed barter schedule affects
			# clinic output as well as export and return inventories.
			var old_stock := old.market.snapshot()
			var live_stock := sim.market.snapshot()
			for stock in [old_stock, live_stock]:
				for index in 2:
					for port in [Flight.Diplomacy.HUMAN[index], Flight.Diplomacy.HUB]:
						for good in [Flight.Diplomacy.EXPORT[index], Flight.Diplomacy.RETURN[index]]:
							if stock.has(str(port)):
								stock[str(port)].erase(good)
								if stock[str(port)].is_empty():
									stock.erase(str(port))
			# Domestic freighters deliver the additional medicine to port 3.
			# Account for every tonne rather than excluding the commodity.
			var batches := int(old.hive_council.snapshot().rows[0].clinics) - int(sim.hive_council.snapshot().rows[0].clinics)
			var difference := old.market.stock(3, "medical") - sim.market.stock(3, "medical")
			_check(difference == 2 * batches, "All changes to medical stock are backed by real clinic output")
			old_stock["3"].medical -= 2 * batches
			_check(old_stock == live_stock and old.industrial_development_status() == development
				and old.industrial_ledger_status() == ledger and old.state_finance_status().treasuries == accounts,
				"A one-day skip, stepwise advances, migration and serial reloads agree")
	var final := sim.industrial_development_status()
	_check(last > 5000 and final.upgrades.size() == 5 and final.rounds == 720,
		"Thirty autonomous days sustain production with all five stations upgraded")
	var data := sim.snapshot()
	_check(data.industrial_power_supply.receipts.size() < 12 and data.trade_ledger.receipts.size() == 32,
		"Long-term accounts retain bounded receipt histories")
	for fault in ["mined", "consumed", "local_sales", "owner", "duplicate", "epoch", "missing"]:
		var corrupt := data.duplicate(true)
		var progress: Dictionary = corrupt.industrial_development
		match fault:
			"mined": progress.mined += 1
			"consumed": progress.consumed += 36
			"local_sales": progress.local_sales += 36
			"owner": progress.upgrades[0].owner = 1 - int(progress.upgrades[0].owner)
			"duplicate": progress.upgrades[1] = progress.upgrades[0].duplicate()
			"epoch": progress.upgrades[0].epoch = 0.0
			"missing": corrupt.erase("industrial_development")
		_check(not sim.restore(corrupt) and sim.industrial_development_status() == final,
			"Reject inconsistent progress atomically: " + fault)
	var port := int(final.upgrades[0].port)
	var live := sim.market_profile(port)
	var base_profile := live.duplicate()
	base_profile.erase("upgraded")
	var benefit := false
	for good: String in Economy.GOODS:
		if Economy.supply_flow(good, live) > Economy.supply_flow(good, base_profile):
			benefit = Economy.price(port, good, "buy", live) < Economy.price(port, good, "buy", base_profile)
			if benefit:
				break
	_check(benefit, "Colony equipment changes output and the actual buy quote")


func _check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures.append(message)
	return condition

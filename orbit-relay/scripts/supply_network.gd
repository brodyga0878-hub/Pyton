extends RefCounted
## A regional clearing house. Contracts are paid into escrow at dispatch.
## The same market and finite deposits are used by the pilot and firms.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Production := preload("res://scripts/production_plan.gd")
const Merchant := preload("res://scripts/merchant_plan.gd")
const Mining := preload("res://scripts/mining_rig.gd")
const GOODS := Economy.LOCAL_GOODS
const INTERVAL := Economy.SUPPLY_INTERVAL
const FIRM_CASH := 6000
const LABOUR_CASH := 3200
const CARRIER_CASH := 2400
const HISTORY := 6
const TARGETS := {
	"mining": {"rations": 32, "ore": 35, "ice": 36, "crystal": 36, "machinery": 24},
	"industry": {"ore": 30, "alloys": 34, "crystal": 32, "circuits": 22, "power_cells": 14},
	"research": {"grain": 28, "power_cells": 32, "circuits": 26},
	"food": {"ice": 32, "grain": 18, "rations": 14},
	"transit": {"ice": 30, "medical": 28, "hydrogen": 14},
	"recycling": {"scrap": 32, "machinery": 24},
}
const NORMAL := {"ore": 8, "ice": 8, "crystal": 8, "grain": 12, "rations": 22, "hydrogen": 21,
	"alloys": 12, "circuits": 14, "medical": 18, "power_cells": 18, "scrap": 10, "machinery": 12}

var _systems := {}


static func _new_region(system: int) -> Dictionary:
	if not Catalog.has_dos_system(system):
		return {}
	var ports := {}
	for id: int in Catalog.ports_for(system):
		if Catalog.is_dos_site(id):
			ports[str(id)] = {"cash": FIRM_CASH, "mined": 0, "made": 0, "consumed": 0, "unmet": 0,
				"production": "Первая смена ещё не началась", "extra": {}}
	if ports.is_empty():
		return {}
	return {"rounds": 0, "households": LABOUR_CASH * ports.size(), "carrier": CARRIER_CASH,
		"shipments": 0, "profit": 0, "external": 0, "routes": [], "history": [], "ports": ports}


func activate(system: int) -> void:
	var key := str(system)
	if not _systems.has(key):
		var region := _new_region(system)
		if not region.is_empty():
			_systems[key] = region


func _region(port: int) -> Dictionary:
	return _systems.get(str(Catalog.system_of_site(port)), {}) if Catalog.is_dos_site(port) else {}


func available_cash(port: int) -> int:
	var region := _region(port)
	return int(region.ports[str(port)].cash) if not region.is_empty() else FIRM_CASH


func pilot_payment(port: int, good: String, delta: int, quantity: int) -> void:
	if not Catalog.is_dos_site(port) or good not in GOODS:
		return
	activate(Catalog.system_of_site(port))
	var region := _region(port)
	var firm: Dictionary = region.ports[str(port)]
	firm.cash += delta
	region.external += delta
	# Temporary safety stock follows net retail demand. A pilot's sale
	# reverses the signal. Transfers between firms never create new demand.
	_signal(firm, good, quantity if delta > 0 else -quantity)


static func _signal(firm: Dictionary, good: String, units: int) -> void:
	var level := clampi(int(firm.extra.get(good, 0)) + units, 0, 12)
	if level > 0:
		firm.extra[good] = level
	else:
		firm.extra.erase(good)


func active() -> bool:
	return not _systems.is_empty()


func advance(sim: RefCounted, epoch: float) -> void:
	# Regions begin on the first market tick of a visit, not when the atlas
	# merely displays them. They keep working when the pilot leaves.
	if Catalog.has_dos_system(sim.system_id) and sim.system_known(sim.system_id):
		activate(sim.system_id)
	sim.piracy.before_shift(sim, epoch, _systems)
	var listings: Array[Dictionary] = []
	var international := _systems.size() > 1
	# Every sixth shift cross-system traffic has first refusal. Remaining
	# berths stay available for local shipments during this same shift.
	var export_first := international and floori(epoch / INTERVAL) % 6 == 0
	var deferred: Array[Dictionary] = []
	for key: String in _systems:
		_shift(sim, int(key), _systems[key], epoch, listings, deferred, export_first)
	if international:
		sim.company.dispatch(sim, listings, epoch)
		listings = listings.filter(func(row: Dictionary) -> bool: return not sim.company.busy(row.port))
		var count: int = sim.piracy.routes.size()
		sim.piracy.dispatch(sim, _systems, listings)
		for index in range(count, sim.piracy.routes.size()):
			sim.director.departed(sim.piracy.routes[index])
	for group in deferred:
		var free: Array = group.offers.filter(func(row: Dictionary) -> bool: return not sim.piracy.busy(row.port) and not sim.company.busy(row.port))
		if free.size() > 1:
			for order: Dictionary in Merchant.choose(free, epoch, group.limit):
				_dispatch(sim.market, group.region, order)


func _shift(sim: RefCounted, system: int, region: Dictionary, epoch: float, listings: Array[Dictionary],
		deferred: Array[Dictionary], export_first: bool) -> void:
	region.rounds += 1
	_arrivals(sim.market, region)
	var offers: Array[Dictionary] = []
	var shortage := {}
	var ids: Array = region.ports.keys()
	# Rotate dispatch priority so one plant cannot monopolise a shared seam.
	ids.sort()
	for i in range(ids.size()):
		var key: String = ids[(i + int(region.rounds)) % ids.size()]
		var port := int(key)
		var local: Dictionary = sim.market_profile(port)
		var firm: Dictionary = region.ports[key]
		_consume(sim.market, region, firm, port, local)
		var entry := _offer(sim.market, region, port, local)
		sim.piracy.account_for(entry)
		sim.company.account_for(entry)
		for good: String in GOODS:
			shortage[good] = int(shortage.get(good, 0)) + _shortfall(entry, good)
		offers.append(entry)
	sim.director.review(sim, system, region, offers, shortage)
	for entry: Dictionary in offers:
		_produce(sim, system, region, entry, shortage)
		if sim.director.can_rerun(entry.port, region.rounds):
			# The second shift sees new stocks, actual deposits and updated
			# prices. A lack of demand or inputs can still idle the new line.
			var factory: Dictionary = region.ports[str(entry.port)]
			var before: int = factory.mined + factory.made
			var first: String = factory.production
			_produce(sim, system, region, entry, shortage)
			var amount: int = factory.mined + factory.made - before
			sim.director.record_output(entry.port, amount)
			factory.production = first + (" · доп. %d т" % amount if amount else "")
	var limit: int = maxi(1, ceili(ids.size() / 4.0)) - region.routes.size()
	var busy := {}
	for route: Dictionary in region.routes:
		busy[route.source] = true
		busy[route.destination] = true
	offers = offers.filter(func(row: Dictionary) -> bool: return not busy.has(row.port) and not sim.piracy.busy(row.port) and not sim.company.busy(row.port))
	if export_first and limit > 0 and offers.size() > 1:
		deferred.append({"region": region, "offers": offers, "limit": limit})
	elif limit > 0 and offers.size() > 1:
		for order: Dictionary in Merchant.choose(offers, epoch, limit):
			_dispatch(sim.market, region, order)
			busy[order.source] = true
			busy[order.destination] = true
	# Only idle berths can accept a jump.
	for entry: Dictionary in offers:
		if not busy.has(entry.port):
			listings.append(entry)


static func _targets(port: int) -> Dictionary:
	var floors := NORMAL.duplicate()
	floors.merge(TARGETS[Catalog.site(port).specialty], true)
	return floors


static func _shortfall(entry: Dictionary, good: String) -> int:
	return maxi(0, int(entry.targets[good]) - int(entry.stock[good]) - int(entry.incoming[good]))


static func _offer(market: RefCounted, region: Dictionary, port: int, local: Dictionary) -> Dictionary:
	var entry := {"port": port, "cash": region.ports[str(port)].cash, "carrier_cash": region.carrier,
		"risk": local.risk, "stock": {}, "targets": _targets(port), "incoming": {},
		"bids": {}, "asks": {}, "market": market, "local": local}
	var extra: Dictionary = region.ports[str(port)].extra
	for good: String in GOODS:
		entry.targets[good] += int(extra.get(good, 0))
		entry.incoming[good] = 0
		_quote(entry, good)
	for route: Dictionary in region.routes:
		if int(route.destination) == port:
			entry.incoming[route.good] += int(route.quantity)
	return entry


static func _quote(entry: Dictionary, good: String) -> void:
	entry.stock[good] = entry.market.stock(entry.port, good)
	entry.bids[good] = entry.market.trade_value(entry.port, good, "sell", 1, entry.local)
	entry.asks[good] = entry.market.trade_value(entry.port, good, "buy", 1, entry.local)


static func _consume(market: RefCounted, region: Dictionary, firm: Dictionary, port: int, local: Dictionary) -> void:
	# Payroll and distributions circulate existing money back to buyers.
	var wages := mini(185, maxi(0, int(firm.cash) - FIRM_CASH * 2 / 3))
	firm.cash -= wages
	region.households += wages
	firm.consumed = 0
	firm.unmet = 0
	if int(region.rounds) % 3 == 0:
		for good: String in firm.extra.keys():
			_signal(firm, good, -1)
	var phase := int(region.rounds) + port
	# Stagger purchases over time. One market lot feeds several shifts.
	# Water and structural maintenance also create demand for raw material.
	var demand := ["rations", "hydrogen", "ice", "rations", "hydrogen", "medical",
		"rations", "ice", "power_cells", "hydrogen", "machinery", "circuits"]
	var basket := [demand[phase % demand.size()]]
	if phase % 4 == 0 and local.specialty == "industry":
		basket.append("ore")
	if phase % 6 == 0 and local.specialty == "research":
		basket.append("crystal")
	for good: String in basket:
		var price: int = market.trade_value(port, good, "buy", 1, local)
		if price <= 0 or price > int(region.households) or not market.change_stock(port, good, -1):
			firm.unmet += 1
			if market.stock(port, good) == 0:
				_signal(firm, good, 2)
			continue
		firm.consumed += 1
		region.households -= price
		firm.cash += price
		# Worn machinery becomes recoverable scrap, unless storage is full.
		if good == "machinery" and market.stock(port, "scrap") < Economy.MAX_STOCK:
			market.change_stock(port, "scrap", 1)


static func _deposits(sim: RefCounted, system: int) -> Array:
	var result := []
	for site: int in Catalog.mines_for(system):
		if not Catalog.is_mine_site(site) or sim._rig_fleet.active_at(site):
			continue
		if sim.mining.phase != Mining.STOWED and sim.mining.site_id == site:
			continue
		var remaining: int = sim.mining.reserve_at(site)
		if remaining > Production.DEPOSIT_RESERVE:
			result.append({"site": site, "good": Catalog.site(site).resource, "remaining": remaining})
	return result


static func _produce(sim: RefCounted, system: int, region: Dictionary, entry: Dictionary, shortage: Dictionary) -> void:
	var firm: Dictionary = region.ports[str(entry.port)]
	var deposits := _deposits(sim, system) if entry.local.specialty == "mining" else []
	var plan := Production.choose(entry.port, entry.stock, entry.targets, entry.cash, deposits, entry.bids, entry.asks, shortage)
	firm.production = plan.reason
	if plan.quantity <= 0:
		return
	var good: String = plan.good
	var amount: int = plan.quantity
	if int(entry.stock[good]) + int(entry.incoming[good]) + amount > Economy.MAX_STOCK:
		firm.production = "Пауза · место на складе занято поставкой"
		return
	if int(plan.cost) > int(firm.cash):
		return
	for input: String in plan.inputs:
		if int(entry.stock[input]) < int(plan.inputs[input]):
			return
	if plan.site >= 0:
		if sim.mining.reserve_at(plan.site) < amount + Production.DEPOSIT_RESERVE or sim.mining.extract_remote(plan.site, amount) != amount:
			firm.production = "Пауза · участок занят"
			return
		firm.mined += amount
		firm.production += " · " + str(Catalog.site(plan.site).name)
	else:
		firm.made += amount
	for input: String in plan.inputs:
		sim.market.change_stock(entry.port, input, -int(plan.inputs[input]))
		_reprice(entry, input, shortage)
	sim.market.change_stock(entry.port, good, amount)
	_reprice(entry, good, shortage)
	firm.cash -= int(plan.cost)
	entry.cash = firm.cash
	region.households += int(plan.cost)


static func _reprice(entry: Dictionary, good: String, shortage: Dictionary) -> void:
	shortage[good] -= _shortfall(entry, good)
	_quote(entry, good)
	shortage[good] += _shortfall(entry, good)


static func _dispatch(market: RefCounted, region: Dictionary, order: Dictionary) -> void:
	var buyer: Dictionary = region.ports[str(order.destination)]
	var seller: Dictionary = region.ports[str(order.source)]
	if order.sale > buyer.cash or int(order.purchase) + int(order.cost) > int(region.carrier):
		return
	if not market.change_stock(order.source, order.good, -int(order.quantity)):
		return
	# Buyer money is held in the contract. The haulier has to finance its
	# inventory until it actually delivers. No new money is issued.
	buyer.cash -= order.sale
	seller.cash += order.purchase
	region.carrier -= int(order.purchase) + int(order.cost)
	region.households += order.cost
	region.routes.append(order.duplicate())


static func _arrivals(market: RefCounted, region: Dictionary) -> void:
	var underway := []
	for route: Dictionary in region.routes:
		route.turns = maxi(0, int(route.turns) - 1)
		var port := int(route.destination)
		var amount := int(route.quantity)
		if route.turns > 0 or int(market.stock(port, route.good)) + amount > Economy.MAX_STOCK:
			# Keep both cargo and escrow until the entire lot can be unloaded.
			underway.append(route)
			continue
		if not market.change_stock(port, route.good, amount):
			underway.append(route)
			continue
		region.carrier += int(route.sale) - int(route.profit)
		region.households += route.profit
		region.shipments += 1
		region.profit += route.profit
		region.history.push_front("%s → %s · %s ×%d · +%d кр." % [Catalog.site(route.source).name,
			Catalog.site(port).name, Economy.good_name(route.good), amount, route.profit])
		if region.history.size() > HISTORY:
			region.history.pop_back()
	region.routes = underway


func status(sim: RefCounted) -> Dictionary:
	var port: int = sim.docked
	if not Catalog.is_dos_site(port) or not Catalog.is_port(port) or not sim.station_services_available():
		return {"available": false}
	var region := _region(port)
	if region.is_empty():
		region = _new_region(sim.system_id)
	var firm: Dictionary = region.ports[str(port)]
	var report := firm.duplicate()
	var orders := []
	var routes := []
	var entry := _offer(sim.market, region, port, sim.market_profile(port))
	sim.piracy.account_for(entry)
	sim.company.account_for(entry)
	for good: String in GOODS:
		if _shortfall(entry, good) > 0:
			orders.append({"good": good, "stock": entry.stock[good], "target": entry.targets[good],
				"price": entry.bids[good], "incoming": entry.incoming[good]})
	orders.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.target - a.stock - a.incoming > b.target - b.stock - b.incoming)
	var next_in := INTERVAL - fposmod(sim.orbit_time, INTERVAL)
	for route: Dictionary in region.routes:
		var copy := route.duplicate()
		copy["eta"] = next_in + maxi(0, int(route.turns) - 1) * INTERVAL
		routes.append(copy)
	report.merge({"available": true, "port": port, "orders": orders, "routes": routes,
		"rounds": region.rounds, "households": region.households, "shipments": region.shipments,
		"profit": region.profit, "next_in": next_in, "history": region.history.duplicate()})
	return report


func snapshot() -> Dictionary:
	return _systems.duplicate(true)


# Decode into a detached graph. JSON turns integers into floats. Reject
# fractional balances, missing ports and any shipment with an unbacked escrow.
func restore(raw: Variant, epoch: float, available: Callable) -> bool:
	if not raw is Dictionary or raw.size() > Catalog.DosFlight.Index.all_systems.size():
		return false
	var decoded := {}
	for key: Variant in raw:
		if not key is String or not key.is_valid_int() or key != str(int(key)):
			return false
		var region := _new_region(int(key))
		if region.is_empty() or not raw[key] is Dictionary:
			return false
		var item: Dictionary = raw[key]
		if item.size() != region.size() or not item.get("ports") is Dictionary or item.ports.size() != region.ports.size():
			return false
		if not _numbers(item, region, ["rounds", "households", "carrier", "shipments", "profit", "external"]):
			return false
		var cap := mini(region.ports.size() / 2, ceili(region.ports.size() / 4.0))
		if int(region.rounds) > floori(epoch / INTERVAL) or region.shipments > region.rounds * cap:
			return false
		if not item.get("history") is Array or item.history.size() != mini(HISTORY, int(region.shipments)):
			return false
		for line: Variant in item.history:
			if not line is String or line.length() > 240:
				return false
			region.history.append(line)
		var total := int(region.households) + int(region.carrier)
		for id: String in region.ports:
			if not available.call(int(id)) or not item.ports.get(id) is Dictionary:
				return false
			var saved: Dictionary = item.ports[id]
			var firm: Dictionary = region.ports[id]
			if saved.size() != firm.size() or not saved.get("production") is String or saved.production.length() > 240:
				return false
			firm.production = saved.production
			if not saved.get("extra") is Dictionary or saved.extra.size() > GOODS.size():
				return false
			for good: Variant in saved.extra:
				if not good in GOODS or not _numbers(saved.extra, firm.extra, [good]) or not int(firm.extra[good]) in range(1, 13):
					return false
			if not _numbers(saved, firm, ["cash", "mined", "made", "consumed", "unmet"]):
				return false
			# TradeDirector.restore checks the actual installation dates and units.
			if firm.mined + firm.made > region.rounds * 10 or firm.consumed + firm.unmet > 6:
				return false
			total += int(firm.cash)
		if not item.get("routes") is Array or item.routes.size() > cap or (region.rounds == 0 and not item.routes.is_empty()):
			return false
		var capital := int(region.carrier)
		var busy := {}
		for entry: Variant in item.routes:
			if not entry is Dictionary or entry.size() != 9 or not entry.get("good") in GOODS:
				return false
			var route := {"good": entry.good}
			if not _numbers(entry, route, ["source", "destination", "quantity", "purchase", "sale", "cost", "profit", "turns"]):
				return false
			if not region.ports.has(str(route.source)) or not region.ports.has(str(route.destination)) or route.source == route.destination:
				return false
			if route.quantity < 1 or route.quantity > Merchant.MAX_LOT or route.turns > 3 or route.cost < 2 or route.profit < 1 \
					or route.purchase < 1 or route.sale != route.purchase + route.cost + route.profit or route.sale > 256 * route.quantity:
				return false
			for end: int in [route.source, route.destination]:
				if busy.has(end):
					return false
				busy[end] = true
			region.routes.append(route)
			total += int(route.sale)
			capital += int(route.purchase) + int(route.cost)
		if capital != CARRIER_CASH or total != (FIRM_CASH + LABOUR_CASH) * region.ports.size() + CARRIER_CASH + region.external:
			return false
		decoded[key] = region
	_systems = decoded
	return true


static func _numbers(from: Dictionary, into: Dictionary, keys: Array) -> bool:
	for field: String in keys:
		var n: Variant = from.get(field)
		if not (n is float or n is int) or not is_finite(float(n)) or absf(float(n)) > 1000000000000.0 \
				or float(n) != floorf(float(n)) or (field != "external" and n < 0):
			return false
		into[field] = int(n)
	return true

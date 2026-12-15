extends SceneTree

const Merchant := preload("res://scripts/merchant_plan.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const ORDER_KEYS := ["source", "destination", "good", "quantity", "purchase", "sale", "cost", "profit", "turns"]

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_limits()
	_priority()
	_reservations()
	_prices()
	_regional_lots()
	_orbits()
	for failure in _failures:
		printerr(failure)
	print("Merchant planning: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _offer(port: int, qty: int, target: int, bid: int, ask: int, good := "ore") -> Dictionary:
	return {"port": port, "cash": 6000, "carrier_cash": 2400, "risk": 0, "stock": {good: qty},
		"targets": {good: target}, "incoming": {}, "bids": {good: bid}, "asks": {good: ask}}


func _limits() -> void:
	var source := _offer(0, 27, 15, 9, 10)
	source.cash = 0
	var buyer := _offer(1, 0, 20, 25, 30)
	var offers := [source, buyer]
	var before := offers.duplicate(true)
	var plan := Merchant.choose(offers, 0, 1)
	if not _expect(plan.size() == 1, "The seller can export without cash of its own"):
		return
	var order := plan[0]
	_expect(order.size() == ORDER_KEYS.size() and order.has_all(ORDER_KEYS)
		and order.source == 0 and order.destination == 1 and order.good == "ore"
		and order.quantity == 6 and order.purchase == 60 and order.sale == 150
		and order.profit == order.sale - order.purchase - order.cost and order.profit > 0,
		"The nine dispatch fields carry total batch costs and realized margin")
	_expect(offers == before, "Evaluation preserves the original market and orders")
	_expect(Merchant.choose(offers, 0, 0).is_empty() and Merchant.choose(offers, -1.0, 2).is_empty()
		and Merchant.choose(offers, INF, 2).is_empty(), "No lane without a valid clock or dispatch slot")
	source.stock.ore = 18
	_expect(_amount(offers) == 3, "The seller retains its own target stock")
	buyer.incoming.ore = 18
	_expect(_amount(offers) == 2, "In-flight units reduce actual unmet demand")
	buyer.incoming.ore = 20
	_expect(_amount(offers) == 0, "A fully covered buyer gets no duplicate order")
	buyer.incoming.ore = 0
	buyer.cash = 49
	_expect(_amount(offers) == 1, "The buyer must escrow the entire lot")
	buyer.cash = 24
	_expect(_amount(offers) == 0, "No purchase below the first unit price")
	buyer.cash = 6000
	buyer.carrier_cash = int(order.cost) + 20
	_expect(_amount(offers) == 2, "Carrier capital covers purchase and operating cost")
	buyer.carrier_cash -= 11
	_expect(_amount(offers) == 0, "A carrier cannot borrow from a future sale")
	buyer.carrier_cash = 2400
	source.stock.ore = 16
	buyer.bids.ore = 10 + order.cost
	_expect(_amount(offers) == 0, "Break-even cargo is skipped")
	buyer.bids.ore = 11 + order.cost
	_expect(_amount(offers) == 1, "A positive margin permits dispatch")
	source.risk = 1
	_expect(_amount(offers) == 0, "Extra risk makes a marginal shipment uneconomic")
	source.asks.ore = 0
	buyer.bids.ore = 100
	_expect(_amount(offers) == 0, "A zero ask is unavailable")
	source.asks.ore = 10
	buyer.bids.ore = -5
	_expect(_amount(offers) == 0, "Disposal prices are excluded")


func _priority() -> void:
	var supplier := _offer(0, 20, 2, 0, 10)
	var low := _offer(1, 54, 60, 25, 0)
	var empty := _offer(3, 0, 60, 25, 0)
	var first := Merchant.choose([low, supplier, empty], 30, 2)
	_expect(first.size() == 1 and first[0].destination == 3,
		"A near-empty port has priority when the alternatives pay similarly")
	low.bids.ore = 60
	var second := Merchant.choose([low, empty, supplier], 30, 2)
	_expect(second.size() == 1 and second[0].destination == 1,
		"A large profit improvement can pay for reassignment")
	empty.stock.ore = low.stock.ore
	empty.bids.ore = low.bids.ore
	_expect(Merchant.choose([supplier, low, empty], 30, 2) == Merchant.choose([empty, low, supplier], 30, 2),
		"Stable port order resolves tied scores after save/reload")
	_expect(Merchant.choose([supplier, supplier, low, low], 30, 5).size() == 1, "Duplicate offers cannot reuse a berth")
	var foreign := _offer(10, 0, 20, 100, 0)
	_expect(Merchant.choose([supplier, foreign], 0, 10).is_empty(), "Scene distances cannot connect two solar systems")


func _reservations() -> void:
	var a := _offer(Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6), 30, 10, 0, 10)
	var b := _offer(Catalog.dos_target(Catalog.SOLAR_SYSTEM, 7), 0, 10, 50, 0)
	var c := _offer(Catalog.dos_target(Catalog.SOLAR_SYSTEM, 8), 20, 10, 0, 10, "ice")
	var d := _offer(Catalog.dos_target(Catalog.SOLAR_SYSTEM, 9), 0, 10, 30, 0, "ice")
	var offers := [d, c, b, a]
	var full := Merchant.choose(offers, 0, 2)
	if not _expect(full.size() == 2 and full[0].good == "ore" and full[1].good == "ice",
			"Disjoint routes are sorted by reward before dispatch"):
		return
	_expect(Merchant.choose(offers, 0, 1) == [full[0]], "The caller controls available slots")
	var cash := 80 + int(full[0].cost) + int(full[1].cost)
	for row in offers:
		row.carrier_cash = cash
	var partial := Merchant.choose(offers, 0, 2)
	_expect(partial.size() == 2 and partial[0].quantity == 6 and partial[1].quantity == 2
		and partial[0].purchase + partial[0].cost + partial[1].purchase + partial[1].cost == cash,
		"The second shipment shrinks to the remaining shared carrier balance")
	b.targets.ice = 5
	b.stock.ice = 30
	b.asks.ice = 10
	_expect(Merchant.choose([a, b, d], 0, 2).size() == 1,
		"The same port cannot both load and receive a second job this shift")


func _prices() -> void:
	var market := Economy.new()
	market.change_stock(0, "ore", -4)
	var seller := _offer(0, market.stock(0, "ore"), 10, 0, market.trade_value(0, "ore", "buy", 1))
	var buyer := _offer(3, market.stock(3, "ore"), 20, market.trade_value(3, "ore", "sell", 1), 0)
	seller.market = market
	buyer.market = market
	var before := market.snapshot()
	var purchase := market.trade_value(0, "ore", "buy", 6)
	var sale := market.trade_value(3, "ore", "sell", 6)
	buyer.cash = sale
	var orders := Merchant.choose([seller, buyer], 0.0, 1)
	if not _expect(orders.size() == 1, "The buyer can fund the exact marginal sale"):
		return
	var order := orders[0]
	_expect(order.quantity == 6 and order.purchase == purchase and order.sale == sale
		and purchase > int(seller.asks.ore) * 6 and sale < int(buyer.bids.ore) * 6
		and order.profit == sale - purchase - order.cost, "Both prices cross stock steps within the batch")
	buyer.cash -= 1
	_expect(_amount([seller, buyer]) == 5, "The exact, repriced escrow is enforced")
	buyer.cash = sale
	seller.carrier_cash = purchase + order.cost - 1
	_expect(_amount([seller, buyer]) == 5, "The exact, repriced purchase is enforced")
	_expect(before == market.snapshot(), "Testing possible lots cannot alter warehouse balances")


func _regional_lots() -> void:
	# Compare the optimized planner to direct enumeration of all six lot
	# sizes, using the live stock curve, ownership and local risk profiles.
	var market := Economy.new()
	var a := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var b := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 14)
	var origin := Economy.profile(a, 0, 18, 0, false)
	var destination := Economy.profile(b, 1, 18, 0, false)
	var leg := Merchant.route(a, b, 0.0, origin.risk, destination.risk)
	var selected := 0
	for good: String in Economy.LOCAL_GOODS:
		for amount in [35, 60]:
			market.change_stock(a, good, int(amount) - market.stock(a, good))
			market.change_stock(b, good, 65 - int(amount) - market.stock(b, good))
			var seller := _offer(a, market.stock(a, good), 20, 0, market.trade_value(a, good, "buy", 1, origin), good)
			var buyer := _offer(b, market.stock(b, good), 40, market.trade_value(b, good, "sell", 1, destination), 0, good)
			seller.market = market
			seller.local = origin
			seller.risk = origin.risk
			buyer.market = market
			buyer.local = destination
			buyer.risk = destination.risk
			buyer.cash = 300
			buyer.carrier_cash = 230
			var best_quantity := 0
			var best_profit := 0
			for quantity in range(1, 7):
				var payment := market.trade_value(b, good, "sell", quantity, destination)
				var expense := market.trade_value(a, good, "buy", quantity, origin) + int(leg.cost)
				if expense <= buyer.carrier_cash and payment <= buyer.cash and payment > expense and payment - expense >= best_profit:
					best_quantity = quantity
					best_profit = payment - expense
			var plan := Merchant.choose([seller, buyer], 0, 1)
			var matches: bool = plan.is_empty() if best_quantity == 0 else (plan.size() == 1
				and plan[0].quantity == best_quantity and plan[0].profit == best_profit)
			selected += int(not plan.is_empty())
			_expect(matches, "All feasible regional lots compared for %s at stock %d" % [good, amount])
	_expect(selected > 0 and selected < 2 * Economy.LOCAL_GOODS.size(),
		"Regional quotes include both dispatch and rejection cases")


func _orbits() -> void:
	var source := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	var local := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 15)
	var remote := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 40)
	var distant := Merchant.route(source, remote, 0.0, 0, 0)
	var nearby := Merchant.route(source, local, 0.0, 0, 0)
	_expect(nearby.turns == 1 and distant.turns == 3 and distant.cost > nearby.cost,
		"Going to Titan is longer and dearer than ferrying freight between Earth stations")
	var start := _offer(source, 50, 6, 0, 10)
	var first := _offer(local, 0, 6, 30, 0)
	var second := _offer(remote, 0, 6, 40, 0)
	var plan := Merchant.choose([start, second, first], 0.0, 1)
	_expect(plan.size() == 1 and plan[0].destination == local,
		"Profit per shift outranks the higher gross return on a much longer route")
	var changed := false
	for epoch in [0.0, 1234567.0, 7777777.0, 18000000.0]:
		var quote := Merchant.route(source, remote, epoch, 3, 4)
		var point: Vector3 = Orbit.sample(source, epoch).position
		var distance := point.distance_to(Orbit.sample(remote, epoch).position)
		_expect(quote.cost == 2 + ceili(distance / 2000.0) + 7 and quote.turns == clampi(ceili(distance / 7200.0), 1, 3),
			"The cost uses the sampled epoch and risk at both ends")
		changed = changed or quote.cost != distant.cost + 7
	_expect(changed, "The evolving planetary positions can change the planned cost")
	_expect(Merchant.route(0, 0, 0.0, 0, 0).is_empty() and Merchant.route(0, 10, 0.0, 0, 0).is_empty(),
		"An invalid local leg has no quote")


func _amount(offers: Array) -> int:
	var plan := Merchant.choose(offers, 0.0, 1)
	return int(plan[0].quantity) if not plan.is_empty() else 0


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

extends SceneTree

const Plan := preload("res://scripts/interstellar_plan.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Supply := preload("res://scripts/supply_network.gd")
const KEYS := ["source", "destination", "good", "quantity", "purchase", "sale", "cost", "profit", "turns"]

var _lave := Catalog.dos_target(Catalog.LAVE_SYSTEM, 3)
var _diso := Catalog.dos_target(Catalog.LAVE_SYSTEM + 1, 3)
var _riedquat := Catalog.dos_target(Catalog.LAVE_SYSTEM + 2, 3)
var _leesti := Catalog.dos_target(Catalog.LAVE_SYSTEM + 3, 3)
var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_real_warehouses()
	_geography()
	_reservations()
	_priority()
	_fleet()
	for failure in _failures:
		printerr(failure)
	print("Interstellar planning: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition


func _offer(port: int, qty: int, target: int, bid: int, ask: int, good := "ore") -> Dictionary:
	return {"port": port, "cash": 6000, "carrier_cash": 0, "risk": 0, "pirate_risk": 0,
		"stock": {good: qty}, "targets": {good: target}, "incoming": {}, "bids": {good: bid}, "asks": {good: ask}}


func _real(market: RefCounted, port: int) -> Dictionary:
	var region := Supply._new_region(Catalog.system_of_site(port))
	var local := Economy.profile(port, -1, 1, 0, false)
	var offer := Supply._offer(market, region, port, local)
	offer.pirate_risk = 25
	return offer


func _real_warehouses() -> void:
	var market := Economy.new()
	var lave := _real(market, _lave)
	var diso := _real(market, _diso)
	var offers := [lave, diso]
	var before := offers.duplicate(true)
	var plan := Plan.choose(offers, false, 4, 2400)
	if not _expect(plan.size() == 1, "The single-port systems Lave and Diso can trade immediately"):
		return
	var order := plan[0]
	_expect(order.size() == KEYS.size() and order.has_all(KEYS) and order.source == _lave
		and order.destination == _diso and order.good == "rations" and order.quantity == 8,
		"An eight-unit ration shipment connects Lave Station to Shifnalport")
	var purchase := market.trade_value(_lave, "rations", "buy", 8, lave.local)
	var sale := market.trade_value(_diso, "rations", "sell", 8, diso.local)
	_expect(order.purchase == purchase and order.sale == sale and order.profit == sale - purchase - order.cost
		and order.profit > 0 and purchase > 8 * int(lave.asks.rations) and sale < 8 * int(diso.bids.rations),
		"Complete lots use the two marginal stock curves instead of flat retail prices")
	var leg := Plan.route(_lave, _diso, false, lave.risk, diso.risk, 25, 25)
	_expect(order.turns == 2 and leg.turns == order.turns and leg.cost == order.cost
		and order.cost == 2 * Catalog.jump_cost(Catalog.LAVE_SYSTEM, Catalog.LAVE_SYSTEM + 1)
			+ int(lave.risk) + int(diso.risk) + 7, "Both jump fares, port risks and piracy premium are funded")
	_expect(offers == before and market.stock(_lave, "rations") == lave.stock.rations
		and market.stock(_diso, "rations") == diso.stock.rations, "Planning reserves neither stock nor funds")
	var smaller := Plan.choose(offers, false, 1, purchase + int(order.cost) - 1)
	_expect(smaller.size() == 1 and smaller[0].quantity == 7, "The last unaffordable unit stays at the source")
	diso.cash = sale - 1
	smaller = Plan.choose(offers, false, 1, 2400)
	_expect(smaller.size() == 1 and smaller[0].quantity == 7, "The buyer can only reserve a fully funded lot")
	var other := Plan.choose([lave, _real(market, _riedquat)], false, 1, 2400)
	_expect(other.size() == 1 and other[0].destination == _riedquat and other[0].good == "medical"
		and other[0].profit > 0, "Riedquat can receive supplies even before the pilot reaches Diso")
	_expect(Plan.choose([lave], false, 1, 2400).is_empty(), "No destination is added from the atlas")

	_expect(market.change_stock(_lave, "rations", -15), "Pilot purchases change the export market")
	lave = _real(market, _lave)
	diso = _real(market, _diso)
	lave.pirate_risk = 0
	diso.pirate_risk = 0
	var optimum := Plan.choose([lave, diso], false, 1, 2400)
	_expect(optimum.size() == 1 and optimum[0].quantity == 7 and optimum[0].profit == 2,
		"The eighth ration now reduces profit, so the carrier deliberately departs below capacity")
	diso.pirate_risk = 25
	_expect(Plan.choose([lave, diso], false, 1, 2400).is_empty(),
		"With higher insurance the same inventory no longer covers the round trip")


func _geography() -> void:
	var moon := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 3)
	var lincoln := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 13)
	var planet := Catalog.dos_target(Catalog.LAVE_SYSTEM, 2)
	for pair: Array in [[moon, lincoln], [_lave, lincoln], [_lave, 0], [planet, _diso], [-1, _diso]]:
		var offers := [_offer(pair[0], 24, 16, 0, 10), _offer(pair[1], 0, 8, 200, 0)]
		_expect(Plan.route(pair[0], pair[1], false, 0, 0, 0, 0).is_empty()
			and Plan.choose(offers, false, 3, 1500).is_empty(), "Exclude local, remote or unsupported pair %s" % [pair])
	var sirius := Catalog.dos_target(892726, 5)
	var matthews := Catalog.dos_target(906899, 3)
	for legacy: bool in [true, false]:
		var leg := Plan.route(sirius, matthews, legacy, 0, 0, 0, 0)
		var orders := Plan.choose([_offer(sirius, 24, 16, 0, 10), _offer(matthews, 0, 8, 70, 0)], legacy, 1, 500)
		_expect(not leg.is_empty() and leg.turns == 6 and leg.cost == 2 * Catalog.jump_cost(892726, 906899, legacy)
			and orders.size() == 1 and orders[0].turns == leg.turns and orders[0].cost == leg.cost,
			"The outer edge of single-jump range takes six shifts with either navigation layout")


func _amount(offers: Array) -> int:
	var plan := Plan.choose(offers, false, 1, 600)
	return 0 if plan.is_empty() else int(plan[0].quantity)


func _reservations() -> void:
	var supplier := _offer(_lave, 12, 8, 0, 10)
	supplier.cash = 0
	var buyer := _offer(_diso, 4, 12, 45, 0)
	var offers := [supplier, buyer]
	_expect(_amount(offers) == 4, "Export only the surplus, even if the vendor and local carrier are broke")
	buyer.incoming.ore = 7
	_expect(_amount(offers) == 1, "Promised cargo covers all but one requested unit")
	buyer.incoming.ore = 8
	_expect(_amount(offers) == 0, "Incoming goods prevent duplicate orders")
	buyer.incoming.ore = 7
	buyer.bids.ore = 10 + Plan.route(_lave, _diso, false, 0, 0, 0, 0).cost
	_expect(_amount(offers) == 0, "Break-even shipments are rejected")
	buyer.bids.ore += 1
	_expect(_amount(offers) == 1, "A single profitable unit can travel")
	supplier.pirate_risk = 100
	_expect(_amount(offers) == 0, "Pirate exposure can price a marginal route out of the market")
	supplier.pirate_risk = 0
	buyer.risk = 1
	_expect(_amount(offers) == 0, "General port risk is a separate cost")
	buyer.risk = 0
	supplier.asks.ore = 0
	_expect(_amount(offers) == 0, "Zero asks do not create free cargo")
	supplier.asks.ore = 10
	buyer.bids.ore = -10
	_expect(_amount(offers) == 0, "Negative bids do not create freight contracts")


func _priority() -> void:
	var supplier := _offer(_lave, 20, 10, 0, 12)
	var buyer := _offer(_diso, 0, 10, 35, 0)
	supplier.stock.rations = 20
	supplier.targets.rations = 10
	supplier.asks.rations = 12
	buyer.targets.rations = 10
	buyer.bids.rations = 34
	var plan := Plan.choose([supplier, buyer], false, 2, 600)
	_expect(plan.size() == 1 and plan[0].good == "rations", "Essential supplies win at similar margins")
	buyer.targets.rations = 20
	buyer.stock.rations = 12
	plan = Plan.choose([supplier, buyer], false, 2, 600)
	_expect(plan.size() == 1 and plan[0].good == "ore", "A larger proportional shortage can take priority")


func _fleet() -> void:
	var source := _offer(_lave, 20, 10, 0, 10)
	var buyer := _offer(_diso, 0, 10, 100, 0)
	var second := _offer(_riedquat, 20, 10, 0, 10, "grain")
	var third := _offer(_leesti, 0, 10, 60, 0, "grain")
	var offers := [source, buyer, second, third]
	_expect(Plan.choose(offers, false, 0, 600).is_empty() and Plan.choose(offers, false, 2, 0).is_empty(),
		"Dispatch needs a free slot and working capital")
	var full := Plan.choose(offers, false, 3, 600)
	if not _expect(full.size() == 2 and full[0].source == _lave and full[1].source == _riedquat,
			"Both independent contracts can run, with the most rewarding one funded first"):
		return
	var first_cost := int(full[0].purchase) + int(full[0].cost)
	var partial := Plan.choose(offers, false, 2, first_cost + int(full[1].cost) + 39)
	_expect(partial.size() == 2 and partial[0] == full[0] and partial[1].quantity == 3,
		"Capital is shared across systems, and future proceeds cannot fund this shift")
	_expect(Plan.choose(offers, false, 3, first_cost).size() == 1
		and Plan.choose(offers, false, 1, 600).size() == 1, "Both cash and dispatch slots cap the fleet")
	offers.reverse()
	_expect(Plan.choose(offers, false, 3, 600) == full, "Results are stable after reordering active ports")
	buyer.stock.grain = 20
	buyer.targets.grain = 10
	buyer.asks.grain = 10
	_expect(Plan.choose([source, buyer, third, buyer], false, 3, 600).size() == 1,
		"A port cannot receive and dispatch another order in the same round")

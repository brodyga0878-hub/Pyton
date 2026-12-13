extends SceneTree

const Route := preload("res://scripts/industrial_power_supply.gd")
const Economy := preload("res://scripts/port_economy.gd")
const LOT := Route.LOT
const PERIOD := Route.COOLDOWN_SECONDS + Route.TRANSIT_SECONDS

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_in_flight()
	_reopen()
	_long_voyage()
	_reject_damage()
	for message: String in _failures:
		printerr(message)
	print("Power working capital: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _in_flight() -> void:
	var route := Route.new()
	var market := Economy.new()
	_reset(market)
	route.wake(0.0)
	var first := route.advance(market, 0.0, true)
	var booked := route.snapshot()
	_expect(route.reinvest(99, 1.0) == 0 and route.snapshot() == booked,
		"Booking does not create a completed invoice")
	route.advance(market, route.next_event_time(), false)
	var legacy := route.snapshot()
	_expect(legacy.version == 1 and not legacy.has("archive") and route.restore(_json(legacy), Route.TRANSIT_SECONDS),
		"An unrefinanced delivery still round-trips through the legacy data format")
	_expect(route.reinvest(LOT - 1, Route.TRANSIT_SECONDS) == 0
		and route.reinvest(LOT, 0.0) == 0 and route.reinvest(LOT, NAN) == 0 and route.snapshot() == legacy,
		"Partial use, out-of-order time and invalid clocks cannot turn over a whole invoice")
	_reset(market, 0)
	var second := route.advance(market, PERIOD, true)
	var before := route.status(market, PERIOD, true)
	var at := PERIOD + 5.0
	_expect(first.payment != second.payment and route.reinvest(LOT * 5, at) == first.payment
		and route.reinvested_units() == LOT and route.reinvest(LOT * 5, at) == 0,
		"Only already discharged cells qualify, once, at their own price")
	var funded := route.status(market, at, true)
	_expect(funded.buyer_balance == Route.OPENING_BUYER_BALANCE
		and funded.buyer_available == funded.buyer_balance - second.payment
		and funded.reserved == before.reserved and funded.last_payment == first.payment
		and before.duties_paid == funded.duties_paid and before.carrier_balance == funded.carrier_balance
		and before.spent == funded.spent and before.paid == funded.paid,
		"Refinancing leaves a second cargo's escrow, carrier, duty and historical totals intact")
	var cold := Route.new()
	_expect(cold.restore(_json(route.snapshot()), at) and cold.status(market, at, true) == funded,
		"An archived receipt and a reserved shipment coexist after loading")
	_reset(market, Economy.MAX_STOCK)
	var due := cold.next_event_time()
	cold.advance(market, due, false)
	_expect(cold.phase() == "holding" and cold.reinvest(LOT * 2, due) == 0
		and cold.restore(_json(cold.snapshot()), due + 2.0), "Holding cargo is not eligible for repayment")
	_reset(market, 0)
	cold.wake(due + 3.0)
	var delivered := cold.advance(market, due + 3.0, false)
	_expect(delivered.completed == 2 and cold.reinvest(LOT, due + 4.0) == 0
		and cold.reinvest(LOT * 2, due + 4.0) == second.payment
		and cold.restore(_json(cold.snapshot()), due + 4.0),
		"The second receipt waits for additional cumulative use and honours the held booking")


func _reopen() -> void:
	var route := Route.new()
	var market := Economy.new()
	route.wake(0.0)
	for _attempt in range(20):
		if not is_finite(route.next_event_time()):
			break
		_reset(market)
		if route.advance(market, route.next_event_time(), true).get("kind") == "departed":
			route.advance(market, route.next_event_time(), false)
	var closed := route.snapshot()
	var at := float(closed.clock)
	var before := route.status(market, at, true)
	if not _expect(route.phase() == "closed" and before.buyer_balance < Route._minimum_payment()
			and closed.version == 1 and route.restore(_json(closed), at), "Exhaustion closes the pre-upgrade route"):
		return
	_expect(route.reinvest(LOT, at) == int(closed.receipts[0].payment) and route.phase() == "scheduled"
		and route.next_event_time() == at + Route.COOLDOWN_SECONDS and not route.wake(at)
		and route.restore(_json(route.snapshot()), at), "An early payment cannot skip the carrier cooldown")
	_expect(route.reinvest(LOT, at) == 0 and route.reinvest(LOT * 2, at + 1.0) == int(closed.receipts[1].payment)
		and route.status(market, at + 1.0, true).last_delivery == at, "Archived invoices are processed FIFO")
	var later := at + 3600.0
	var old := Route.new()
	_expect(old.restore(_json(closed), later) and old.reinvest(before.delivered, later) == before.paid
		and old.phase() == "waiting_demand" and not old.wake(later - 1.0) and old.wake(later)
		and old.restore(_json(old.snapshot()), later), "A long-dormant route can wake on the next demand event")
	_reset(market)
	_expect(old.advance(market, later, true).get("kind") == "departed" and old.completed() == before.completed
		and old.duties_paid() == before.duties_paid, "Restart does not settle historical duties twice")
	var expired := Route.new()
	_expect(expired.restore(_json(closed), Route.MAX_EPOCH)
		and expired.reinvest(before.delivered, Route.MAX_EPOCH) == before.paid and expired.phase() == "closed"
		and not expired.wake(Route.MAX_EPOCH) and expired.restore(_json(expired.snapshot()), Route.MAX_EPOCH),
		"Even a solvent account cannot reserve a delivery past the calendar limit")


func _long_voyage() -> void:
	var route := Route.new()
	var market := Economy.new()
	var expected := {"spent": 0, "paid": 0, "duties_paid": 0}
	const TRIPS := 1500
	route.wake(0.0)
	for index in range(TRIPS):
		var at := index * PERIOD
		_reset(market, index % 5, Economy.MAX_STOCK - index % 17)
		var outbound := route.advance(market, at, true)
		var arrival := at + Route.TRANSIT_SECONDS
		var event := route.advance(market, arrival, false)
		if not _expect(outbound.get("kind") == "departed" and event.get("completed") == index + 1,
				"Sequential physical power shipment %d" % index):
			return
		expected.spent += event.cost
		expected.paid += event.payment
		expected.duties_paid += event.duty
		if index % 5 != 4:
			continue
		var amount := route.reinvest((index + 1) * LOT, arrival)
		var saved := route.snapshot()
		var cold := Route.new()
		if not _expect(amount > 0 and saved.receipts.is_empty() and saved.archive.quotes.size() <= 85
				and cold.restore(_json(saved), arrival) and cold.snapshot() == saved
				and cold.reinvest((index + 1) * LOT, arrival) == 0, "Compact history at shipment %d" % index):
			return
		route = cold
	var result := route.status(market, TRIPS * PERIOD, true)
	_expect(result.completed == TRIPS and result.reinvested_units == TRIPS * LOT and result.reinvested == expected.paid
		and result.spent == expected.spent and result.paid == expected.paid and result.duties_paid == expected.duties_paid
		and result.carrier_balance == Route.OPENING_CARRIER_BALANCE + expected.paid - expected.spent - expected.duties_paid
		and result.buyer_balance == Route.OPENING_BUYER_BALANCE, "All settlements reconcile after 1,500 trips and 300 reloads")


func _reject_damage() -> void:
	var route := Route.new()
	var market := Economy.new()
	_reset(market)
	route.wake(0.0)
	route.advance(market, 0.0, true)
	var at := route.next_event_time()
	route.advance(market, at, true)
	route.reinvest(LOT, at)
	var good := route.snapshot()
	for key: String in ["count", "paid", "spent", "duties", "reinvested_at"]:
		var corrupt := _json(good)
		corrupt.archive[key] += 1
		_expect(not route.restore(corrupt, at) and route.snapshot() == good, "Reject damaged archive field %s" % key)
	for invalid: Variant in [null, 1.5, 0, -1, "1", {}, NAN, INF]:
		var broken := _json(good)
		broken.archive.quotes[broken.archive.quotes.keys()[0]] = invalid
		_expect(not route.restore(broken, at) and route.snapshot() == good, "Reject an invalid price bucket count")
	var duplicate := _json(good)
	duplicate.receipts.append(duplicate.archive.last)
	_expect(not route.restore(duplicate, at) and route.snapshot() == good,
		"Archived and current receipts cannot overlap in time")
	var invalid_date := _json(good)
	invalid_date.archive.last.arrived_at -= 1.0
	_expect(not route.restore(invalid_date, at) and route.snapshot() == good, "Archived trips obey minimum transit time")
	var downgrade := _json(good)
	downgrade.version = 1
	_expect(not route.restore(downgrade, at) and route.snapshot() == good, "Legacy version cannot carry a repayment archive")


static func _reset(market: Economy, cells := Route.DEMAND_STOCK_LIMIT, stock := Economy.MAX_STOCK) -> void:
	market.change_stock(Route.SOURCE, Route.GOOD, stock - market.stock(Route.SOURCE, Route.GOOD))
	market.change_stock(Route.DESTINATION, Route.GOOD, cells - market.stock(Route.DESTINATION, Route.GOOD))


static func _json(snapshot: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(snapshot, "", true, true))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

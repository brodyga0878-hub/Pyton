extends SceneTree

const Route := preload("res://scripts/industrial_power_supply.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SOURCE := Route.SOURCE
const DESTINATION := Route.DESTINATION
const GOOD := Route.GOOD
const LOT := Route.LOT

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_demand()
	_test_book_and_settle()
	_test_hold()
	_test_finite_budget()
	for message: String in _failures:
		printerr(message)
	print("Industrial power supply: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_demand() -> void:
	var cargo := Route.new()
	var market := Economy.new()
	_expect(cargo.phase() == "waiting_demand" and cargo.next_event_time() == INF and cargo.flight().is_empty()
		and cargo.advance(market, 100.0, true).is_empty(), "A fresh carrier cannot trade without a demand event")
	var inventory := market.snapshot()
	cargo.wake(100.0)
	_expect(not cargo.wake(101.0) and cargo.advance(market, 99.0, true).is_empty()
		and cargo.advance(market, 100.0, false).is_empty() and market.snapshot() == inventory,
		"An early or unjustified wake cannot reserve or move any goods")
	_set_stock(market, DESTINATION, Route.DEMAND_STOCK_LIMIT + 1)
	cargo.wake(105.0)
	_expect(cargo.advance(market, 105.0, true).is_empty() and cargo.phase() == "waiting_demand",
		"Thresholded demand still protects a station whose real inventory recovered")
	_set_stock(market, DESTINATION, Route.DEMAND_STOCK_LIMIT)
	_set_stock(market, SOURCE, Route.STOCK_FLOOR + LOT - 1)
	cargo.wake(106.0)
	_expect(cargo.advance(market, 106.0, true).is_empty() and cargo.phase() == "waiting_stock"
		and market.stock(SOURCE, GOOD) == Route.STOCK_FLOOR + LOT - 1,
		"The backed off route leaves the local stock floor untouched")
	_set_stock(market, SOURCE, Economy.MAX_STOCK)
	cargo.wake(107.0)
	_expect(cargo.advance(market, 107.0, true, {}, {}, false).is_empty() and cargo.phase() == "waiting_market",
		"A closed port never opens a purchase")
	cargo.wake(108.0)
	_expect(cargo.advance(market, 108.0, true).get("kind") == "departed" and cargo.loaded() == LOT,
		"Precisely the shortage threshold can fund a profitable trip")


func _test_book_and_settle() -> void:
	var cargo := Route.new()
	var market := Economy.new()
	_set_stock(market, DESTINATION, Route.DEMAND_STOCK_LIMIT)
	var depart := 100.25
	var arrive := depart + Route.TRANSIT_SECONDS
	var source := market.stock(SOURCE, GOOD)
	var cost := market.trade_value(SOURCE, GOOD, "buy", LOT)
	var sale := market.trade_value(DESTINATION, GOOD, "sell", LOT)
	var duty := _duty(sale)
	cargo.wake(depart)
	var event := cargo.advance(market, depart, true)
	var loading := cargo.status(market, depart, true)
	_expect(event.get("kind") == "departed" and event.cost == cost and event.payment == sale and event.duty == duty
		and loading.dispatched == LOT and loading.reserved_duty == duty and loading.duties_paid == 0
		and market.stock(SOURCE, GOOD) == source - LOT and market.stock(DESTINATION, GOOD) == Route.DEMAND_STOCK_LIMIT,
		"Booking acquires a physical lot using the current source ask and freezes the buyer's bid and duty")
	_expect(loading.seller_received == cost and loading.carrier_balance == Route.OPENING_CARRIER_BALANCE - cost
		and loading.buyer_balance == Route.OPENING_BUYER_BALANCE and loading.buyer_available == loading.buyer_balance - sale
		and _balanced(loading) and cargo.flight() == {"loaded": LOT, "departed_at": depart, "arrival_at": arrive},
		"Departure moves only purchase funds and reports the audited transit clock")
	var cold := Route.new()
	var moving := cargo.snapshot()
	_expect(cold.restore(_json(moving), depart + 10.0) and cold.advance(market, arrive - 0.1, true).is_empty(),
		"A cold start with real pending terms neither purchases again nor unloads early")
	var forged := moving.duplicate(true)
	forged.cargo.payment = 1
	_expect(not cold.restore(forged, depart + 10.0) and cold.snapshot() == moving,
		"A forged pending duty base is rejected without changing the prior snapshot")
	forged = moving.duplicate(true)
	forged.next_at -= 1.0
	_expect(not cold.restore(forged, depart + 10.0) and cold.snapshot() == moving,
		"A forged pending arrival is rejected without changing the prior snapshot")
	_set_stock(market, DESTINATION, 36)
	var current_price := market.trade_value(DESTINATION, GOOD, "sell", LOT)
	event = cold.advance(market, arrive, false)
	var result := cold.status(market, arrive, false)
	_expect(current_price < sale and event.get("kind") == "delivered" and event.payment == sale and event.duty == duty
		and event.net == sale - duty and market.stock(DESTINATION, GOOD) == 36 + LOT,
		"Arrival honours the frozen price, duty and quantity after destination demand and prices change")
	_expect(result.duties_paid == duty and cold.duties_paid() == duty and result.last_duty == duty
		and result.buyer_balance == Route.OPENING_BUYER_BALANCE - sale and result.reserved == 0
		and result.carrier_balance == Route.OPENING_CARRIER_BALANCE - cost + sale - duty and _balanced(result),
		"A fulfilled settlement debits the buyer, pays the net carrier and books duty exactly once")
	var done := cold.snapshot()
	_expect(cold.restore(_json(done), arrive + 0.1) and cold.next_event_time() == arrive + Route.COOLDOWN_SECONDS
		and cold.advance(market, arrive + 0.1, true).is_empty() and cold.duties_paid() == duty,
		"A cold fulfilled invoice never replays inside the cooldown")
	forged = done.duplicate(true)
	forged.receipts.append(done.receipts[0].duplicate())
	_expect(not cold.restore(forged, arrive + 0.1) and cold.snapshot() == done,
		"A repeated receipt cannot inflate customs income")
	_set_stock(market, DESTINATION, 0)
	_set_stock(market, SOURCE, Economy.MAX_STOCK)
	var next_at := cold.next_event_time()
	var next_cost := market.trade_value(SOURCE, GOOD, "buy", LOT)
	event = cold.advance(market, next_at, true)
	_expect(event.get("kind") == "departed" and cost != next_cost and event.cost == next_cost
		and cold.duties_paid() == duty, "The next bargain uses its own live market quote without charging duty at departure")


func _test_hold() -> void:
	var cargo := Route.new()
	var market := Economy.new()
	_set_stock(market, DESTINATION, 0)
	cargo.wake(200.0)
	var booked := cargo.advance(market, 200.0, true)
	var arrival := cargo.next_event_time()
	_set_stock(market, DESTINATION, Economy.MAX_STOCK - LOT + 1)
	var full := market.stock(DESTINATION, GOOD)
	_expect(cargo.advance(market, arrival, true).is_empty() and cargo.phase() == "holding" and cargo.loaded() == LOT
		and cargo.next_event_time() == INF and market.stock(DESTINATION, GOOD) == full and cargo.duties_paid() == 0,
		"Capacity shortage leaves the entire shipment aboard without financial settlement or periodic polling")
	var cold := Route.new()
	var later := arrival + 500.0
	_expect(cold.restore(_json(cargo.snapshot()), later) and cold.flight().arrival_at == arrival and cold.wake(later)
		and cold.restore(_json(cold.snapshot()), later), "Cold saves preserve both the loaded voyage and the deferred wake")
	_set_stock(market, DESTINATION, Economy.MAX_STOCK - LOT)
	var receipt := cold.advance(market, later, false)
	_expect(receipt.get("kind") == "delivered" and receipt.payment == booked.payment and receipt.duty == booked.duty
		and cold.duties_paid() == int(booked.duty) and cold.loaded() == 0 and market.stock(DESTINATION, GOOD) == Economy.MAX_STOCK,
		"Reopening dock capacity pays the original invoice and fills precisely the available space")


func _test_finite_budget() -> void:
	var cargo := Route.new()
	var market := Economy.new()
	cargo.wake(0.0)
	for _trip in range(20):
		var at := cargo.next_event_time()
		if not is_finite(at):
			break
		_set_stock(market, SOURCE, Economy.MAX_STOCK)
		_set_stock(market, DESTINATION, 0)
		if cargo.advance(market, at, true).get("kind") == "departed":
			cargo.advance(market, cargo.next_event_time(), false)
	var ended := cargo.status(market, 10_000.0, true)
	_expect(cargo.phase() in ["closed", "waiting_funds"] and cargo.next_event_time() == INF and cargo.completed() > 5
		and ended.buyer_balance >= 0 and ended.paid + ended.quote_sale > Route.OPENING_BUYER_BALANCE
		and _balanced(ended) and cargo.restore(_json(cargo.snapshot()), 10_000.0),
		"Even unlimited inventory cannot overspend the fixed buyer account across repeated simulated voyages")
	var last_day := Route.new()
	var last_depart := Route.MAX_EPOCH - Route.TRANSIT_SECONDS + 1.0
	last_day.wake(last_depart)
	_expect(last_day.advance(market, last_depart, true).is_empty() and last_day.phase() == "closed"
		and not last_day.wake(Route.MAX_EPOCH) and last_day.restore(_json(last_day.snapshot()), last_depart),
		"The terminal clock cannot strand a new paid booking outside the calendar")


static func _duty(payment: int) -> int:
	@warning_ignore("integer_division")
	return payment * Route.DUTY_PERCENT / 100


static func _balanced(status: Dictionary) -> bool:
	return int(status.carrier_balance) + int(status.buyer_balance) + int(status.seller_received) + int(status.duties_paid) \
		== Route.OPENING_CARRIER_BALANCE + Route.OPENING_BUYER_BALANCE


static func _set_stock(market: RefCounted, port: int, amount: int) -> void:
	market.change_stock(port, GOOD, amount - market.stock(port, GOOD))


static func _json(snapshot: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(snapshot, "", true, true))


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

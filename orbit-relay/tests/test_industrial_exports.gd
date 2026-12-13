extends SceneTree

const Exports := preload("res://scripts/industrial_exports.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SOURCE := Exports.SOURCE
const DESTINATION := Exports.DESTINATION
const GOOD := Exports.GOOD
const LOT := Exports.LOT

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_purchase_and_settlement()
	_test_hold_and_reload()
	_test_dispatch_constraints()
	_test_terminal_states()
	for message: String in _failures:
		printerr(message)
	print("Industrial exports: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_purchase_and_settlement() -> void:
	var cargo := Exports.new()
	var market := Economy.new()
	market.change_stock(SOURCE, GOOD, LOT)
	var source_stock := market.stock(SOURCE, GOOD)
	var destination_stock := market.stock(DESTINATION, GOOD)
	var pickup := market.trade_value(SOURCE, GOOD, "buy", LOT)
	var sale := market.trade_value(DESTINATION, GOOD, "sell", LOT)
	var departure := 425.5
	var arrival := departure + Exports.TRANSIT_SECONDS
	_expect(cargo.phase() == "waiting_output" and cargo.next_event_time() == INF and cargo.wake(departure)
		and not cargo.wake(departure) and cargo.advance(market, departure - 0.01, LOT).is_empty(),
		"An idle carrier wakes only once and cannot dispatch ahead of the event")
	var departed := cargo.advance(market, departure, LOT)
	_expect(departed.get("kind") == "departed" and departed.at == departure and departed.amount == LOT
		and departed.cost == pickup and departed.payment == sale and cargo.next_event_time() == arrival
		and market.stock(SOURCE, GOOD) == source_stock - LOT and market.stock(DESTINATION, GOOD) == destination_stock,
		"Dispatch buys an actual six-unit lot and leaves the destination stock alone")
	var loading := cargo.status(market, departure, LOT)
	_expect(loading.dispatched == LOT and loading.delivered == 0 and loading.carrier_balance == Exports.OPENING_CARRIER_BALANCE - pickup
		and loading.seller_received == pickup and loading.buyer_balance == Exports.OPENING_BUYER_BALANCE
		and loading.reserved == sale and loading.buyer_available == loading.buyer_balance - sale and _closed_ledger(loading),
		"Dispatch debits the carrier, credits the producer and reserves the actual destination bid")
	_expect(cargo.flight() == {"loaded": LOT, "departed_at": departure, "arrival_at": arrival}
		and cargo.advance(market, arrival - 0.01, LOT).is_empty(),
		"The flight reports its true cargo and cannot deliver early")
	var cold := Exports.new()
	var snapshot := cargo.snapshot()
	_expect(cold.restore(_json(snapshot), departure + 25.0) and cold.snapshot() == snapshot,
		"An in-transit save round trips without buying the lot again")
	var forged := snapshot.duplicate()
	forged.next_at -= 1.0
	_expect(not cold.restore(forged, departure + 25.0) and cold.snapshot() == snapshot,
		"A forged earlier arrival is rejected atomically")
	forged = snapshot.duplicate()
	forged.reserved = 1
	_expect(not cold.restore(forged, departure + 25.0) and cold.snapshot() == snapshot,
		"A forged settlement reservation is rejected atomically")
	market.change_stock(DESTINATION, GOOD, 20)
	var arrival_price := market.trade_value(DESTINATION, GOOD, "sell", LOT)
	var delivered := cold.advance(market, arrival, LOT)
	var settled := cold.status(market, arrival, LOT)
	_expect(delivered.get("kind") == "delivered" and arrival_price < sale and delivered.payment == sale
		and market.stock(DESTINATION, GOOD) == destination_stock + 20 + LOT and market.stock(SOURCE, GOOD) == source_stock - LOT,
		"Arrival settles the locked bid despite later supply-driven market repricing")
	_expect(settled.completed == 1 and settled.delivered == LOT and settled.last_cost == pickup and settled.last_payment == sale
		and settled.paid == sale and settled.buyer_balance == Exports.OPENING_BUYER_BALANCE - sale
		and settled.carrier_balance == Exports.OPENING_CARRIER_BALANCE - pickup + sale and settled.reserved == 0
		and _closed_ledger(settled), "After unloading the two debits and two credits still balance to the opening funds")
	_expect(cold.flight().is_empty() and cold.advance(market, arrival, LOT).is_empty()
		and cold.next_event_time() == arrival + Exports.COOLDOWN_SECONDS,
		"Arrival cannot be repeated and empty return time is reserved before the next loading")
	var next_at := cold.next_event_time()
	_expect(cold.restore(_json(cold.snapshot()), next_at - 0.1) and cold.advance(market, next_at, LOT).is_empty()
		and cold.phase() == "waiting_output" and cold.completed() == 1 and cold.next_event_time() == INF,
		"Exhausted production allocation cannot export preexisting local inventory as new factory output")


func _test_hold_and_reload() -> void:
	var cargo := Exports.new()
	var market := Economy.new()
	cargo.wake(100.0)
	cargo.advance(market, 100.0, LOT)
	var arrival := cargo.next_event_time()
	var bid := int(cargo.status(market, 100.0, LOT).reserved)
	_set_stock(market, DESTINATION, Economy.MAX_STOCK - LOT + 1)
	var full_stock := market.stock(DESTINATION, GOOD)
	_expect(cargo.advance(market, arrival, LOT).is_empty() and cargo.phase() == "holding" and cargo.loaded() == LOT
		and cargo.next_event_time() == INF and cargo.status(market, arrival, LOT).paid == 0
		and market.stock(DESTINATION, GOOD) == full_stock,
		"A full destination holds the entire lot and does not pay or unload it partially")
	var cold := Exports.new()
	var later := arrival + 500.0
	_expect(cold.restore(_json(cargo.snapshot()), later) and cold.flight().arrival_at == arrival and cold.wake(later)
		and cold.restore(_json(cold.snapshot()), later), "Held cargo and a pending wake persist in the existing snapshot")
	_set_stock(market, DESTINATION, Economy.MAX_STOCK - LOT)
	var receipt := cold.advance(market, later, LOT)
	_expect(receipt.get("kind") == "delivered" and receipt.payment == bid and receipt.at == later
		and market.stock(DESTINATION, GOOD) == Economy.MAX_STOCK and cold.loaded() == 0
		and cold.status(market, later, LOT).paid == bid and cold.advance(market, later, LOT).is_empty(),
		"One freed unit allows the held cargo to fill the port and pay the original bid once")


func _test_dispatch_constraints() -> void:
	var cargo := Exports.new()
	var market := Economy.new()
	var original := market.snapshot()
	cargo.wake(10.0)
	_expect(cargo.advance(market, 10.0, 0).is_empty() and cargo.phase() == "waiting_output"
		and market.snapshot() == original and cargo.dispatched() == 0,
		"Existing market stock does not create factory output or authorize exports")
	_set_stock(market, SOURCE, Exports.STOCK_FLOOR + LOT - 1)
	cargo.wake(11.0)
	_expect(cargo.advance(market, 11.0, LOT).is_empty() and cargo.phase() == "waiting_stock" and cargo.dispatched() == 0
		and market.stock(SOURCE, GOOD) == Exports.STOCK_FLOOR + LOT - 1, "A loading cannot consume the source's local reserve")
	_set_stock(market, SOURCE, Exports.STOCK_FLOOR + LOT)
	_set_stock(market, DESTINATION, Economy.MAX_STOCK)
	cargo.wake(12.0)
	_expect(cargo.advance(market, 12.0, LOT).is_empty() and cargo.phase() == "waiting_capacity" and cargo.dispatched() == 0,
		"A known full destination prevents a speculative acquisition")
	_set_stock(market, DESTINATION, Economy.MAX_STOCK - LOT)
	cargo.wake(13.0)
	var quotes := cargo.status(market, 13.0, LOT)
	_expect(quotes.quote_sale - quotes.quote_cost < Exports.MIN_MARGIN and cargo.advance(market, 13.0, LOT).is_empty()
		and cargo.phase() == "waiting_market" and cargo.next_event_time() == INF,
		"A nearly full market depresses the real bid enough to stop trading without polling")
	_set_stock(market, DESTINATION, Economy.new().stock(DESTINATION, GOOD))
	cargo.wake(14.0)
	_expect(cargo.advance(market, 14.0, LOT, {}, {}, false).is_empty() and cargo.dispatched() == 0,
		"Even a profitable order cannot dispatch if the port has closed")
	cargo.wake(15.0)
	_expect(cargo.advance(market, 15.0, LOT).get("kind") == "departed"
		and market.stock(SOURCE, GOOD) == Exports.STOCK_FLOOR, "A profitable ready order preserves exactly the local stock floor")


func _test_terminal_states() -> void:
	var cargo := Exports.new()
	var market := Economy.new()
	var source_stock := market.stock(SOURCE, GOOD)
	var destination_stock := market.stock(DESTINATION, GOOD)
	cargo.wake(50.0)
	for _trip in range(Exports.MAX_TRIPS):
		var next := cargo.next_event_time()
		if not is_finite(next):
			break
		_set_stock(market, SOURCE, source_stock)
		_set_stock(market, DESTINATION, destination_stock)
		if cargo.advance(market, next, LOT * Exports.MAX_TRIPS).get("kind") == "departed":
			cargo.advance(market, cargo.next_event_time(), LOT * Exports.MAX_TRIPS)
	var terminal := cargo.status(market, 1_000_000.0, LOT * Exports.MAX_TRIPS)
	_expect(terminal.completed > 0 and terminal.buyer_balance < Exports.MIN_PAYMENT and terminal.buyer_balance >= 0
		and _closed_ledger(terminal) and cargo.phase() == "closed" and not cargo.wake(1_000_000.0),
		"A finite account closes without creating money even if both markets continually receive stock")
	_expect(cargo.restore(_json(cargo.snapshot()), 1_000_000.0) and not cargo.restore({}, 1_000_000.0),
		"Closed history survives a cold reload and cannot be stripped to an empty account")
	var late := Exports.new()
	var forged := late.snapshot()
	forged.phase = "closed"
	_expect(not late.restore(forged, 0.0) and late.phase() == "waiting_output",
		"A live account cannot be forged into a terminal phase without a recorded reason")
	var late_epoch := Exports.MAX_EPOCH - Exports.TRANSIT_SECONDS + 1.0
	late.wake(late_epoch)
	_expect(late.advance(market, late_epoch, LOT).is_empty() and late.phase() == "closed" and late.dispatched() == 0
		and late.restore(_json(late.snapshot()), late_epoch), "A late departure never traps goods past the valid calendar")


static func _closed_ledger(status: Dictionary) -> bool:
	return int(status.carrier_balance) + int(status.buyer_balance) + int(status.seller_received) \
		== Exports.OPENING_CARRIER_BALANCE + Exports.OPENING_BUYER_BALANCE


static func _set_stock(market: RefCounted, port: int, amount: int) -> void:
	market.change_stock(port, GOOD, amount - market.stock(port, GOOD))


static func _json(snapshot: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(snapshot, "", true, true))


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

extends SceneTree

const Transport := preload("res://scripts/player_transport.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Hangar := preload("res://scripts/ship_hangar.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
var checks := 0
var failures: Array[String] = []
var hangar := Hangar.new()

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	return ok

func owns(slot: String, hull: String, origin: int) -> bool:
	var row := hangar.find(slot)
	return not row.is_empty() and row.hull == hull and row.port == origin

func available(port: int) -> bool:
	return port in [0, 1]

func _run() -> void:
	hangar.park("courier", 100.0, 0)
	_basic_round_trip()
	_partial_wait_and_receipts()
	_cancel_and_rejection()
	_late_clock_and_limits()
	for failure: String in failures:
		printerr(failure)
	print("Player autonomous transport: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func _cold(t: Transport, now: float, label: String) -> Transport:
	var clone := Transport.new()
	expect(clone.restore(JSON.parse_string(JSON.stringify(t.snapshot())), now, owns, available)
		and clone.snapshot() == t.snapshot(), label)
	return clone

func _basic_round_trip() -> void:
	var t := Transport.new()
	var market := Economy.new()
	var pilot := Ships.new()
	var pilot_before := pilot.snapshot()
	var original := market.snapshot()
	var parked := hangar.rows()
	var q := t.quote("hangar-1", "courier", 0, 1, "circuits", 8, 0.0, market, 1000)
	expect(q.allowed and q.duration == 112.0 and q.cost == q.goods_cost + q.fuel_cost + q.wages + q.hire_cost
		and q.fuel_units == 8 and t.snapshot().is_empty() and market.snapshot() == original,
		"A read-only quote books real cargo, two fuel legs and independent captain costs")
	var balance := 1000
	var booking := t.dispatch("hangar-1", "courier", 0, 1, "circuits", 8, 0.0, market, balance)
	balance -= int(booking.cost)
	expect(booking.ok and market.stock(0, "circuits") == int(original["0"].circuits) - 8
		and t.locked("hangar-1") and not t.locked("hangar-2") and t.status(0.0).cargo_remaining == 8,
		"A real hangar-owned second hull takes actual purchased stock and becomes the sole delegated ship")
	expect(pilot.snapshot() == pilot_before and hangar.rows() == parked,
		"The active pilot ship and the physical ownership registry are untouched by the backend")
	var before := t.snapshot()
	expect(not t.dispatch("hangar-1", "courier", 0, 1, "circuits", 8, 0.0, market, balance).ok
		and t.snapshot() == before, "A second dispatch cannot duplicate the locked ship or debit another purchase")
	t = _cold(t, 0.0, "Booked cargo, fuel and receipt identity cold-load exactly")
	var result := t.advance(market, 12.0, Transport.MAX_CREDITS - balance)
	balance += int(result.credit_delta)
	expect(t.status(12.0).phase == "transit" and t.status(12.0).fuel == 8.0 and result.credit_delta == 0,
		"Departure progresses on the game clock without another wallet debit")
	expect(not t.cancel(market, 12.0).ok and t.busy(), "A departed order cannot be cancelled mid-flight")
	t = _cold(t, 12.0, "The in-flight autonomous ship preserves its own tank and exact reservation")
	var destination := market.stock(1, "circuits")
	result = t.advance(market, 62.0, Transport.MAX_CREDITS - balance)
	balance += int(result.credit_delta)
	expect(t.status(62.0).phase == "returning" and t.status(62.0).cargo_remaining == 0
		and market.stock(1, "circuits") == destination + 8 and result.credit_delta > 0
		and t.status(62.0).fuel == 4.0 and t.locked("hangar-1"),
		"Actual delivery and sale credit one receipt while the registered ship stays locked for its return")
	t = _cold(t, 62.0, "Return-leg fuel, completed sale and paid-out revenue cold-load exactly")
	var credited := balance
	result = t.advance(market, 62.0)
	balance += int(result.credit_delta)
	expect(result.credit_delta == 0 and balance == credited, "Replaying an arrival time cannot sell or pay the same cargo twice")
	result = t.advance(market, 112.0)
	balance += int(result.credit_delta)
	var status := t.status(112.0)
	expect(status.phase == "completed" and not t.busy() and not t.locked("hangar-1") and status.fuel == 0.0
		and status.current_port == 0 and balance == 1000 - int(booking.cost) + int(status.revenue)
		and status.profit == balance - 1000 and hangar.rows() == parked,
		"The captain returns to the registered yard, burns only booked fuel, unlocks the owned hull and balances the ledger")
	_cold(t, 112.0, "Completed history restores without restarting any transport event")

func _partial_wait_and_receipts() -> void:
	var t := Transport.new()
	var market := Economy.new()
	market.change_stock(1, "circuits", Economy.MAX_STOCK - market.stock(1, "circuits"))
	var q := t.dispatch("hangar-1", "courier", 0, 1, "circuits", 8, 100.25, market, 1000)
	expect(q.ok, "A fixed purchased load may wait for a full destination market")
	var result := t.advance(market, 162.25, 0)
	expect(t.status(162.25).phase == "waiting" and t.status(162.25).cargo_remaining == 8
		and result.credit_delta == 0 and t.pending_credit() == 0, "No destination capacity means no lost cargo and no fictitious revenue")
	t = _cold(t, 162.25, "A full-market wait persists at a fractional game epoch")
	market.change_stock(1, "circuits", -3)
	result = t.advance(market, t.next_event_time(), 0)
	expect(t.status(177.25).cargo_remaining == 5 and t.status(177.25).revenue > 0
		and result.credit_delta == 0 and t.pending_credit() == t.status(177.25).revenue
		and market.stock(1, "circuits") == Economy.MAX_STOCK,
		"A partial unload retains five owned units and safely holds revenue when the player's wallet has no room")
	t = _cold(t, 177.25, "Partial cargo and unpaid credit receipts survive JSON without a second market withdrawal")
	market.change_stock(1, "circuits", -5)
	result = t.advance(market, t.next_event_time(), 40)
	expect(result.credit_delta == 40 and t.pending_credit() == t.status(192.25).revenue - 40
		and t.status(192.25).phase == "returning", "A bounded payout pays only available wallet space and retains every remaining credit")
	result = t.advance(market, t.next_event_time(), 0)
	expect(t.status(242.25).phase == "completed" and t.pending_credit() > 0
		and not t.quote("hangar-1", "courier", 0, 1, "circuits", 1, 243.0, market, 1000).allowed,
		"Completed pending receipts cannot be overwritten by a new transport order")
	var revenue := int(t.status(242.25).revenue)
	var a := t.collect_receipt(80, 243.0)
	var b := t.collect_receipt(Transport.MAX_CREDITS, 244.0)
	var c := t.collect_receipt(Transport.MAX_CREDITS, 244.0)
	expect(int(a.credit_delta) + int(b.credit_delta) + 40 == revenue and c.credit_delta == 0
		and a.receipt != b.receipt and t.pending_credit() == 0, "Independent capped receipts exhaust the true sale revenue exactly once")
	var raw := t.snapshot()
	expect(Transport.new().restore(raw, 244.0, func(_s: String, _h: String, _p: int) -> bool: return false, available),
		"Finished history does not prevent a legitimate later sale or switch of the no-longer-busy hull")

func _cancel_and_rejection() -> void:
	var t := Transport.new()
	var market := Economy.new()
	var original := market.snapshot()
	var book := t.dispatch("hangar-1", "courier", 0, 1, "ore", 4, 0.0, market, 1000)
	var result := t.cancel(market, 1.0, 0)
	expect(result.ok and result.refund == book.cost and result.credit_delta == 0 and not t.busy()
		and market.snapshot() == original and t.status(1.0).fuel == 0.0,
		"Atomic cancellation before departure restores all reserved stock and retains the exact booked refund")
	var restored := _cold(t, 1.0, "A cancelled but unpaid refund remains a persistent valid receipt")
	expect(restored.collect_receipt(Transport.MAX_CREDITS, 2.0).credit_delta == book.cost
		and restored.collect_receipt(Transport.MAX_CREDITS, 2.0).credit_delta == 0
		and not restored.cancel(market, 2.0).ok, "A cancellation refund cannot be paid or cancelled twice")
	book = restored.dispatch("hangar-1", "courier", 0, 1, "ore", 4, 3.0, market, 1000)
	market.change_stock(0, "ore", Economy.MAX_STOCK - market.stock(0, "ore"))
	var before := restored.snapshot()
	var stock := market.snapshot()
	expect(not restored.cancel(market, 4.0).ok and restored.snapshot() == before and market.snapshot() == stock,
		"A full source market cannot silently discard returned cargo or manufacture a cancellation refund")
	var bad := before.duplicate(true)
	bad.order.cargo = 8
	expect(not restored.restore(bad, 4.0, owns, available) and restored.snapshot() == before, "Inconsistent cargo quantities are rejected atomically")
	bad = before.duplicate(true)
	bad.order.cost += 1
	expect(not restored.restore(bad, 4.0, owns, available), "Booked costs must equal goods, exact fuel and wages")
	bad = before.duplicate(true)
	bad.order.revenue = Transport.MAX_CREDITS
	expect(not restored.restore(bad, 4.0, owns, available), "A forged early payout cannot create arbitrary player credits")
	expect(not restored.restore(before, 4.0, func(_s: String, _h: String, _p: int) -> bool: return false, available),
		"An active job must still name a real owned hull parked at its registered yard")
	expect(not restored.restore(before, 4.0, owns, func(_p: int) -> bool: return false), "Unavailable route endpoints cannot be smuggled into active saves")
	var fresh := Transport.new()
	for args: Array in [[0, 10, "ore", 1], [0, 1, Economy.HYDROGEN, 1], [0, 1, "ore", 9], [0, 0, "ore", 1]]:
		expect(not fresh.dispatch("hangar-1", "courier", args[0], args[1], args[2], args[3], 0.0, market, 1000).ok,
			"Reject an unsupported route, commodity or capacity without any debit")
	expect(not fresh.dispatch("hangar-01", "courier", 0, 1, "ore", 1, 0.0, market, 1000).ok
		and not fresh.dispatch("hangar-1", "missing", 0, 1, "ore", 1, 0.0, market, 1000).ok,
		"Stable ownership identifiers and real hull profiles are mandatory")
	expect(not fresh.dispatch("hangar-1", "courier", 0, 1, "ore", 1, 0.0, market, 0).ok
		and fresh.snapshot().is_empty(), "Insufficient funds leave both owned-ship state and booking sequence untouched")

func _late_clock_and_limits() -> void:
	var t := Transport.new()
	var market := Economy.new()
	var start := Transport.MAX_EPOCH - 1000.0 + 0.137
	var booked := t.dispatch("hangar-1", "courier", 0, 1, "circuits", 8, start, market, 1000)
	expect(booked.ok, "A complete trip may be booked near the supported century limit")
	_cold(t, start, "Large fractional epoch booking survives JSON with absolute timing checks")
	var invalid := t.snapshot()
	invalid.order.departure_at += 1000.0
	invalid.order.arrival_at += 1000.0
	invalid.order.next_at += 1000.0
	expect(not Transport.new().restore(invalid, Transport.MAX_EPOCH, owns, available),
		"Relative floating-point tolerance cannot hide a forged thousand-second departure at a large epoch")
	var receipt := t.advance(market, start + 112.0, 0)
	expect(t.status(start + 112.0).phase == "completed" and receipt.credit_delta == 0 and t.pending_credit() > 0,
		"A single bounded clock catch-up completes both physical legs and retains a max-wallet payout")
	var clone := _cold(t, start + 112.0, "Completed unpaid revenue survives a late-century cold save")
	var before := clone.snapshot()
	expect(clone.collect_receipt(-1, start + 113.0).credit_delta == 0
		and clone.collect_receipt(Transport.MAX_CREDITS + 1, start + 113.0).credit_delta == 0
		and clone.snapshot() == before, "Invalid wallet space cannot consume a stored receipt")
	var late := Transport.new()
	expect(not late.dispatch("hangar-1", "courier", 0, 1, "ore", 1, Transport.MAX_EPOCH - 1.0, market, 1000).ok,
		"A booking that could not return before the calendar limit is rejected before purchase")

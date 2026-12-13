extends SceneTree

const Tender := preload("res://scripts/pilot_power_tender.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_lifecycle()
	_test_budget_and_receipts()
	_test_calendar_and_invalid_state()
	for message: String in _failures:
		printerr(message)
	print("Pilot power tender: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_lifecycle() -> void:
	var order := Tender.new()
	var initial := order.status(0.0)
	_expect(initial.phase == "open" and initial.id == 0 and initial.can_accept and initial.reserved == 0
		and initial.buyer_available == 1360 and order.next_event_time() == INF,
		"The factory opens the catalogue with a fresh, separate purchase reserve")
	_expect(order.accept(50.0) and not order.accept(50.0) and order.pending()
		and order.next_event_time() == 770.0, "One active order owns the exact deadline")
	var booked := order.status(52.0)
	_expect(booked.id == 1 and booked.phase == "in_transit" and booked.deadline == 770.0 and booked.eta == 718.0
		and booked.buyer_balance == 1360 and booked.buyer_available == 1020 and booked.reserved == 340
		and booked.duties_paid == 0 and not booked.can_accept, "Acceptance reserves the gross without spending or collecting duty")
	var cold := Tender.new()
	var original := order.snapshot()
	_expect(cold.restore(_json(original), 52.0) and cold.status(52.0) == booked,
		"A JSON restore retains the exact accepted order and payment terms")
	_expect(not cold.cancel(49.9) and not cold.settle(49.9).ok and not cold.expire(769.999)
		and cold.snapshot() == original, "Earlier or premature operations leave the order unchanged")
	_expect(cold.cancel(120.0) and not cold.cancel(120.0) and cold.duties_paid() == 0
		and cold.status(120.0).phase == "cancelled" and cold.status(120.0).buyer_available == 1360
		and cold.next_event_time() == INF, "One cancellation releases the reserved funds")
	_expect(not cold.accept(119.99) and cold.accept(120.0) and cold.status(120.0).id == 2,
		"A later acceptance uses a new identity and retains monotonic timing")
	var deadline := cold.next_event_time()
	_expect(not cold.settle(deadline).ok and not cold.cancel(deadline) and cold.expire(deadline + 30.0)
		and not cold.expire(deadline + 30.0), "Once the deadline arrives, the order can only expire")
	var expired := cold.status(deadline + 30.0)
	_expect(expired.phase == "expired" and expired.resolved_at == deadline and expired.reserved == 0
		and expired.duties_paid == 0 and expired.buyer_available == 1360 and expired.can_accept,
		"The expiry remains at the fixed deadline even if evaluated by a coarse clock")
	_expect(order.restore(_json(cold.snapshot()), deadline + 30.0)
		and order.accept(deadline + 30.0) and order.status(deadline + 30.0).id == 3,
		"Abandoned IDs stay consumed after a cold save")


func _test_budget_and_receipts() -> void:
	var order := Tender.new()
	for index in range(Tender.MAX_DELIVERIES):
		var accepted_at := float(index * 100)
		var delivered_at := accepted_at + 33.25
		_expect(order.accept(accepted_at), "The outstanding buyer reserve funds delivery %d" % (index + 1))
		var receipt := order.settle(delivered_at)
		var status := order.status(delivered_at)
		_expect(receipt.ok and receipt.id == index + 1 and receipt.at == delivered_at \
			and receipt.gross == 340 and receipt.duty == 17 and receipt.net == 323 \
			and status.completed == index + 1 and status.duties_paid == (index + 1) * 17 \
			and status.buyer_balance == 1360 - (index + 1) * 340 and status.reserved == 0,
			"One delivered order debits the gross and books only its own duty")
		var snapshot := order.snapshot()
		_expect(not order.settle(delivered_at).ok and order.restore(_json(snapshot), delivered_at + 0.125)
			and order.snapshot() == snapshot, "Only one receipt survives delivery and JSON roundtrip")
	_expect(order.status(500.0).phase == "closed" and not order.status(500.0).can_accept \
		and not order.accept(500.0) and order.completed() == 4 and order.duties_paid() == 68,
		"The real buyer budget runs out after four paid deliveries")


func _test_calendar_and_invalid_state() -> void:
	var order := Tender.new()
	var boundary := Tender.MAX_EPOCH - Tender.TERM_SECONDS
	_expect(not order.accept(-1.0) and not order.accept(NAN) and not order.accept(INF) and not order.accept(boundary + 0.25)
		and order.accept(boundary) and order.next_event_time() == Tender.MAX_EPOCH,
		"Only one term fitting the finite calendar opens at its last legal start time")
	var pending := order.snapshot()
	_expect(not order.restore(pending, boundary - 1.0) and order.snapshot() == pending
		and order.restore(_json(pending), Tender.MAX_EPOCH) and order.expire(Tender.MAX_EPOCH),
		"A future opening is rejected and an exact-boundary save can expire once on resume")
	var expired := order.snapshot()
	var invalid := expired.duplicate(true)
	invalid.resolved_at -= 1.0
	_expect(not order.restore(invalid, Tender.MAX_EPOCH) and order.snapshot() == expired,
		"An invalid expiry date is rejected transactionally")
	order = Tender.new()
	order.accept(1.0)
	order.settle(10.0)
	order.accept(10.0)
	order.settle(20.0)
	var settled := order.snapshot()
	invalid = settled.duplicate(true)
	invalid.receipts[0].id = invalid.receipts[1].id
	_expect(not order.restore(invalid, 21.0) and order.snapshot() == settled,
		"Duplicate paid identifiers cannot claim additional orders")
	invalid = settled.duplicate(true)
	invalid.receipts[1].accepted_at = 9.0
	_expect(not order.restore(invalid, 21.0) and order.snapshot() == settled,
		"Overlapping paid orders cannot create conflicting payment history")
	invalid = settled.duplicate(true)
	invalid.resolved_at = false
	_expect(not order.restore(invalid, 21.0) and order.snapshot() == settled,
		"Invalid fields cannot alter the accepted paid history")


static func _json(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

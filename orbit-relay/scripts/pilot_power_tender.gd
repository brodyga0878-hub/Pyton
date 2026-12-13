extends RefCounted
## A fixed-price purchase order with a dedicated, finite plant reserve.

const Industry := preload("res://scripts/interstate_industry.gd")
const SOURCE := 0
const DESTINATION := Industry.MARKET_PORT
const GOOD := Industry.POWER
const LOT := 4
const GROSS := 340
const DUTY := 17
const NET := GROSS - DUTY
const MAX_DELIVERIES := 4
const OPENING_BUDGET := GROSS * MAX_DELIVERIES
const TERM_SECONDS := 720.0
const MAX_EPOCH := Industry.MAX_EPOCH
const CLOCK_TOLERANCE := Industry.CLOCK_TOLERANCE
const MAX_ID := 1000000000
const VERSION := 1
const FIELDS := ["version", "id", "phase", "accepted_at", "resolved_at", "receipts"]
const RECEIPT_FIELDS := ["id", "accepted_at", "at"]

var _id := 0
var _phase := "open"
var _accepted_at := -1.0
var _resolved_at := -1.0
var _receipts: Array[Dictionary] = []


func pending() -> bool:
	return _phase == "in_transit"


func completed() -> int:
	return _receipts.size()


func duties_paid() -> int:
	return completed() * DUTY


func next_event_time() -> float:
	return _accepted_at + TERM_SECONDS if pending() else INF


func status(epoch: float) -> Dictionary:
	var balance := OPENING_BUDGET - completed() * GROSS
	var reserved := GROSS if pending() else 0
	var deadline := next_event_time() if pending() else -1.0
	var phase := _phase
	if not pending() and (balance < GROSS or _id >= MAX_ID or epoch > MAX_EPOCH - TERM_SECONDS):
		phase = "closed"
	return {"phase": phase, "id": _id, "accepted_at": _accepted_at, "resolved_at": _resolved_at,
		"deadline": deadline, "eta": maxf(0.0, deadline - epoch) if pending() else 0.0,
		"source": SOURCE, "destination": DESTINATION, "good": GOOD, "lot": LOT,
		"term": TERM_SECONDS, "gross": GROSS, "duty": DUTY, "net": NET,
		"reserved": reserved, "buyer_balance": balance, "buyer_available": balance - reserved,
		"completed": completed(), "duties_paid": duties_paid(), "can_accept": _can_accept(epoch)}


func accept(epoch: float) -> bool:
	if not _can_accept(epoch):
		return false
	_id += 1
	_phase = "in_transit"
	_accepted_at = epoch
	_resolved_at = -1.0
	return true


func settle(epoch: float) -> Dictionary:
	if not _can_resolve(epoch):
		return {"ok": false}
	_phase = "settled"
	_resolved_at = epoch
	_receipts.append({"id": _id, "accepted_at": _accepted_at, "at": epoch})
	return {"ok": true, "id": _id, "at": epoch, "gross": GROSS, "duty": DUTY, "net": NET}


func cancel(epoch: float) -> bool:
	if not _can_resolve(epoch):
		return false
	_phase = "cancelled"
	_resolved_at = epoch
	return true


func expire(epoch: float) -> bool:
	if not pending() or not _number(epoch, next_event_time(), MAX_EPOCH):
		return false
	_resolved_at = next_event_time()
	_phase = "expired"
	return true


func snapshot() -> Dictionary:
	return {"version": VERSION, "id": _id, "phase": _phase, "accepted_at": _accepted_at,
		"resolved_at": _resolved_at, "receipts": _receipts.duplicate(true)}


func restore(raw: Variant, epoch: float) -> bool:
	if not _number(epoch, 0.0, MAX_EPOCH) or not _has_fields(raw, FIELDS) \
			or not _integer(raw.version, VERSION, VERSION) or not _integer(raw.id, 0, MAX_ID) \
			or not raw.phase is String or not raw.receipts is Array or raw.receipts.size() > MAX_DELIVERIES:
		return false
	var receipts: Array[Dictionary] = []
	var last_id := 0
	var last_at := 0.0
	for value: Variant in raw.receipts:
		if not _has_fields(value, RECEIPT_FIELDS) or not _integer(value.id, last_id + 1, int(raw.id)) \
				or not _valid_acceptance(value.accepted_at, epoch, last_at) \
				or not _valid_completion(value.at, float(value.accepted_at), epoch):
			return false
		last_id = int(value.id)
		last_at = float(value.at)
		receipts.append({"id": last_id, "accepted_at": float(value.accepted_at), "at": last_at})
	if not _valid_order(raw, epoch, receipts):
		return false
	_id = int(raw.id)
	_phase = str(raw.phase)
	_accepted_at = float(raw.accepted_at)
	_resolved_at = float(raw.resolved_at)
	_receipts = receipts
	return true


func _can_accept(epoch: float) -> bool:
	return not pending() and completed() < MAX_DELIVERIES and _id < MAX_ID \
		and _number(epoch, maxf(0.0, _resolved_at), MAX_EPOCH - TERM_SECONDS)


func _can_resolve(epoch: float) -> bool:
	return pending() and _number(epoch, _accepted_at, MAX_EPOCH) and epoch < next_event_time()


static func _valid_order(raw: Dictionary, epoch: float, receipts: Array[Dictionary]) -> bool:
	if raw.phase == "open":
		return raw.id == 0 and receipts.is_empty() \
			and _number(raw.accepted_at, -1.0, -1.0) and _number(raw.resolved_at, -1.0, -1.0)
	var last: Dictionary = {} if receipts.is_empty() else receipts.back()
	if raw.phase == "settled":
		return not last.is_empty() and raw.id == last.id \
			and _number(raw.accepted_at, float(last.accepted_at), float(last.accepted_at)) \
			and _number(raw.resolved_at, float(last.at), float(last.at))
	if int(raw.id) <= int(last.get("id", 0)) or receipts.size() >= MAX_DELIVERIES \
			or not _valid_acceptance(raw.accepted_at, epoch, float(last.get("at", 0.0))):
		return false
	var accepted_at := float(raw.accepted_at)
	var deadline := accepted_at + TERM_SECONDS
	match raw.phase:
		"in_transit":
			return _number(raw.resolved_at, -1.0, -1.0) and epoch <= deadline + CLOCK_TOLERANCE
		"cancelled":
			return _valid_completion(raw.resolved_at, accepted_at, epoch)
		"expired":
			return _number(raw.resolved_at, deadline - CLOCK_TOLERANCE, minf(epoch + CLOCK_TOLERANCE, deadline + CLOCK_TOLERANCE))
	return false


static func _valid_acceptance(value: Variant, epoch: float, previous: float) -> bool:
	return _number(value, maxf(0.0, previous - CLOCK_TOLERANCE), minf(MAX_EPOCH - TERM_SECONDS, epoch + CLOCK_TOLERANCE))


static func _valid_completion(value: Variant, accepted_at: float, epoch: float) -> bool:
	return _number(value, maxf(0.0, accepted_at - CLOCK_TOLERANCE), minf(MAX_EPOCH, epoch + CLOCK_TOLERANCE)) \
		and float(value) < accepted_at + TERM_SECONDS


static func _has_fields(value: Variant, fields: Array) -> bool:
	return value is Dictionary and value.size() == fields.size() and value.has_all(fields)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

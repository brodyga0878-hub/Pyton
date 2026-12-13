extends RefCounted
## A Velar circuit works supplied by real ore shipments and the local energy market.

const Economy := preload("res://scripts/port_economy.gd")
const MARKET_PORT := 10
const ORE := "ore"
const POWER := "power_cells"
const OUTPUT := "circuits"
const ORE_CAPACITY := 24
const ORE_PER_BATCH := 2
const POWER_PER_BATCH := 1
const OUTPUT_PER_BATCH := 2
const CYCLE_SECONDS := 45.0
const RETRY_SECONDS := 30.0
const MAX_EPOCH := 3155760000.0
const MAX_RECEIVED := 1000000000
const CLOCK_TOLERANCE := 0.000002
const VERSION := 1
const FIELDS := ["version", "activated_at", "clock", "ore_received", "batches", "next_at"]
const PHASE_REASONS := {
	"inactive": "Производственная линия ожидает заказ на снабжение.",
	"waiting_ore": "Нужна руда для следующей партии.",
	"waiting_power": "На рынке Велара не хватает энергоячеек.",
	"output_full": "На рынке Велара нет места для готовой партии.",
	"clock_limit": "Достигнут предел игрового календаря.",
	"producing": "Следующая партия в производственном расписании.",
}

var _activated_at := -1.0
var _clock := 0.0
var _ore_received := 0
var _batches := 0
var _next_at := -1.0


func active() -> bool:
	return _activated_at >= 0.0


func produced_units() -> int:
	return _batches * OUTPUT_PER_BATCH


func has_feedstock() -> bool:
	return _ore() >= ORE_PER_BATCH


func activate(epoch: float) -> bool:
	if not _epoch(epoch) or epoch < _clock:
		return false
	if not active():
		_activated_at = epoch
		_clock = epoch
	return true


func can_receive(units: int) -> bool:
	return active() and units > 0 and units <= ORE_CAPACITY - _ore() and units <= MAX_RECEIVED - _ore_received


func receive_ore(units: int, epoch: float) -> bool:
	if not can_receive(units) or not _epoch(epoch) or epoch < _clock or epoch + CYCLE_SECONDS > MAX_EPOCH:
		return false
	_ore_received += units
	_clock = epoch
	if _next_at < 0.0 and _ore() >= ORE_PER_BATCH:
		_schedule(epoch, CYCLE_SECONDS)
	return true


func next_event_time() -> float:
	return _next_at if _next_at >= 0.0 else INF


func advance(market: RefCounted, epoch: float) -> Dictionary:
	if market == null or not _epoch(epoch) or epoch < _clock or _next_at < 0.0 or epoch < _next_at:
		return {}
	_clock = epoch
	var phase := _phase(market)
	if phase != "producing":
		_schedule(epoch, RETRY_SECONDS)
		return _event(phase)
	if not market.change_stock(MARKET_PORT, POWER, -POWER_PER_BATCH):
		_schedule(epoch, RETRY_SECONDS)
		return _event("waiting_power")
	if not market.change_stock(MARKET_PORT, OUTPUT, OUTPUT_PER_BATCH):
		# The synchronous withdrawal made precisely enough room for the refund.
		market.change_stock(MARKET_PORT, POWER, POWER_PER_BATCH)
		_schedule(epoch, RETRY_SECONDS)
		return _event("output_full")
	_batches += 1
	_schedule(epoch, CYCLE_SECONDS)
	return _event("produced", OUTPUT_PER_BATCH)


func status(market: RefCounted, epoch: float) -> Dictionary:
	var phase := _phase(market)
	return {"active": active(), "phase": phase, "reason": str(PHASE_REASONS[phase]), "port": MARKET_PORT,
		"ore": _ore(), "ore_capacity": ORE_CAPACITY, "ore_received": _ore_received,
		"power": int(market.stock(MARKET_PORT, POWER)) if market != null else 0,
		"circuits": int(market.stock(MARKET_PORT, OUTPUT)) if market != null else 0,
		"produced": produced_units(), "batches": _batches,
		"ore_per_batch": ORE_PER_BATCH, "power_per_batch": POWER_PER_BATCH, "output_per_batch": OUTPUT_PER_BATCH,
		"next_at": _next_at, "eta": maxf(0.0, _next_at - epoch) if _next_at >= 0.0 else 0.0}


func snapshot() -> Dictionary:
	if not active():
		return {}
	return {"version": VERSION, "activated_at": _activated_at, "clock": _clock,
		"ore_received": _ore_received, "batches": _batches, "next_at": _next_at}


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or not _epoch(epoch):
		return false
	if raw.is_empty():
		_activated_at = -1.0
		_clock = 0.0
		_ore_received = 0
		_batches = 0
		_next_at = -1.0
		return true
	if raw.size() != FIELDS.size() or not raw.has_all(FIELDS) or not _integer(raw.version, VERSION, VERSION):
		return false
	if not _number(raw.clock, 0.0, epoch + CLOCK_TOLERANCE) or not _number(raw.activated_at, 0.0, float(raw.clock)):
		return false
	if not _integer(raw.ore_received, 0, MAX_RECEIVED) or not _integer(raw.batches, 0, MAX_RECEIVED):
		return false
	var stored := int(raw.ore_received) - int(raw.batches) * ORE_PER_BATCH
	if stored < 0 or stored > ORE_CAPACITY:
		return false
	if float(raw.activated_at) + float(raw.batches) * CYCLE_SECONDS > float(raw.clock) + CLOCK_TOLERANCE:
		return false
	var earliest_due := float(raw.activated_at) + (float(raw.batches) + 1.0) * CYCLE_SECONDS
	if raw.next_at != -1.0 and (stored < ORE_PER_BATCH or not _number(raw.next_at, earliest_due - CLOCK_TOLERANCE,
			minf(MAX_EPOCH, float(raw.clock) + CYCLE_SECONDS + CLOCK_TOLERANCE))):
		return false
	if stored >= ORE_PER_BATCH and raw.next_at == -1.0 and float(raw.clock) + CYCLE_SECONDS <= MAX_EPOCH:
		return false
	_activated_at = float(raw.activated_at)
	_clock = float(raw.clock)
	_ore_received = int(raw.ore_received)
	_batches = int(raw.batches)
	_next_at = float(raw.next_at)
	return true


func _ore() -> int:
	return _ore_received - _batches * ORE_PER_BATCH


func _schedule(epoch: float, interval: float) -> void:
	_next_at = epoch + interval if _ore() >= ORE_PER_BATCH and epoch + interval <= MAX_EPOCH else -1.0


func _phase(market: RefCounted) -> String:
	if not active():
		return "inactive"
	if _ore() < ORE_PER_BATCH:
		return "waiting_ore"
	if _next_at < 0.0:
		return "clock_limit"
	if market == null or int(market.stock(MARKET_PORT, POWER)) < POWER_PER_BATCH:
		return "waiting_power"
	if int(market.stock(MARKET_PORT, OUTPUT)) > Economy.MAX_STOCK - OUTPUT_PER_BATCH:
		return "output_full"
	return "producing"


func _event(kind: String, produced := 0) -> Dictionary:
	return {"event": kind, "produced": produced, "ore_used": ORE_PER_BATCH if produced > 0 else 0,
		"power_used": POWER_PER_BATCH if produced > 0 else 0, "next_at": _next_at}


static func _epoch(value: Variant) -> bool:
	return _number(value, 0.0, MAX_EPOCH)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

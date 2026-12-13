extends RefCounted
## A booked power delivery holds its quote until the destination can unload the full lot.

const Industry := preload("res://scripts/interstate_industry.gd")
const Economy := preload("res://scripts/port_economy.gd")
const NAME := "Перевозчик энергоячеек"
const SOURCE := 0
const DESTINATION := Industry.MARKET_PORT
const GOOD := Industry.POWER
const LOT := 4
const STOCK_FLOOR := 6
const DEMAND_STOCK_LIMIT := 4
const TRANSIT_SECONDS := 50.0
const COOLDOWN_SECONDS := 120.0
const DUTY_PERCENT := 5
const OPENING_CARRIER_BALANCE := 600
const OPENING_BUYER_BALANCE := 2600
const MIN_MARGIN := 6
const MAX_EPOCH := Industry.MAX_EPOCH
const CLOCK_TOLERANCE := Industry.CLOCK_TOLERANCE
const VERSION := 2
const FIELDS := ["version", "clock", "phase", "next_at", "cargo", "receipts"]
const ARCHIVE_FIELDS := ["count", "spent", "paid", "duties", "last", "reinvested_at", "quotes"]
const EMPTY_ARCHIVE := {"count": 0, "spent": 0, "paid": 0, "duties": 0, "last": {}, "reinvested_at": -1.0, "quotes": {}}
# The route has fixed ports. Only their eligible stock levels can change the two prices.
const QUOTE_LIMIT := (Economy.MAX_STOCK - STOCK_FLOOR - LOT + 1) * (DEMAND_STOCK_LIMIT + 1)
const TERMS := ["departed_at", "cost", "payment"]
const WAITING := ["waiting_demand", "waiting_stock", "waiting_market", "waiting_capacity", "waiting_funds"]
const PHASE_REASONS := {
	"waiting_demand": "Завод заказывает энергоячейки при низком запасе и наличии руды.",
	"waiting_stock": "Мало энергоячеек в порту отправления с учётом местного резерва.",
	"waiting_market": "Торговля по текущим ценам не окупается или порт недоступен.",
	"waiting_capacity": "На рынке «Створа» нет места для партии.",
	"waiting_funds": "Текущая цена выше доступного остатка средств.",
	"in_transit": "Партия в пути. Цена и пошлина закреплены до разгрузки.",
	"holding": "Партия на борту. Перевозчик ожидает возможности разгрузки.",
	"scheduled": "Следующая проверка запасов запланирована.",
	"closed": "Закупки приостановлены до пополнения счёта или завершены по календарю.",
}

var _clock := 0.0
var _phase := "waiting_demand"
var _next_at := -1.0
var _cargo: Dictionary = {}
var _receipts: Array[Dictionary] = []
var _archive := EMPTY_ARCHIVE.duplicate(true)
var _spent := 0
var _paid := 0
var _duties := 0


func phase() -> String:
	return _phase


func loaded() -> int:
	return 0 if _cargo.is_empty() else LOT


func completed() -> int:
	return int(_archive.count) + _receipts.size()


func reinvested_units() -> int:
	return int(_archive.count) * LOT


## Reimburse complete, already delivered invoices once, in arrival order. The
## caller supplies cumulative factory consumption, never an increment or a price.
func reinvest(used_cells: int, epoch: float) -> int:
	if not _number(epoch, maxf(_clock, float(_archive.reinvested_at)), minf(MAX_EPOCH, next_event_time())) \
			or used_cells < reinvested_units() + LOT or _receipts.is_empty():
		return 0
	var reimbursement := 0
	while not _receipts.is_empty() and reinvested_units() + LOT <= used_cells:
		var receipt: Dictionary = _receipts.pop_front()
		var cost := int(receipt.cost)
		var payment := int(receipt.payment)
		var bucket := _quote_key(cost, payment)
		if not _archive.quotes.has(bucket):
			_archive.quotes[bucket] = 0
		_archive.quotes[bucket] += 1
		_archive.count += 1
		_archive.spent += cost
		_archive.paid += payment
		_archive.duties += _duty(payment)
		_archive.last = receipt
		_archive.reinvested_at = epoch
		reimbursement += payment
	if _phase == "closed" and _buyer_balance() >= _minimum_payment():
		var ready := float(_last_receipt().arrived_at) + COOLDOWN_SECONDS
		if maxf(ready, epoch) + TRANSIT_SECONDS <= MAX_EPOCH:
			if epoch < ready:
				_phase = "scheduled"
				_next_at = ready
			else:
				_phase = "waiting_demand"
				_clock = epoch
		else:
			# The calendar, not a depleted account, now keeps the route closed.
			_clock = epoch
	return reimbursement


func _last_receipt() -> Dictionary:
	return _archive.last if _receipts.is_empty() else _receipts.back()


func duties_paid() -> int:
	return _duties


func next_event_time() -> float:
	return _next_at if _next_at >= 0.0 else INF


func flight() -> Dictionary:
	if _cargo.is_empty():
		return {}
	var departed := float(_cargo.departed_at)
	return {"loaded": LOT, "departed_at": departed, "arrival_at": departed + TRANSIT_SECONDS}


func wake(epoch: float) -> bool:
	if not _number(epoch, maxf(float(_archive.reinvested_at), maxf(0.0, _clock - CLOCK_TOLERANCE)), MAX_EPOCH) or _next_at >= 0.0 \
			or (_phase not in WAITING and _phase != "holding"):
		return false
	_clock = maxf(epoch, _clock)
	_next_at = _clock
	return true


func advance(market: RefCounted, epoch: float, demand: bool, source_profile := {}, destination_profile := {},
		operational := true) -> Dictionary:
	if not _number(epoch, _clock - CLOCK_TOLERANCE, MAX_EPOCH) or epoch < next_event_time():
		return {}
	_clock = epoch
	_next_at = -1.0
	if loaded() > 0:
		return _unload(market, operational)
	var quote := _quote(market, source_profile, destination_profile)
	var blocked := _departure_block(quote, demand, operational)
	if not blocked.is_empty():
		_phase = blocked
		return {}
	if not market.change_stock(SOURCE, GOOD, -LOT):
		_phase = "waiting_stock"
		return {}
	_cargo = {"departed_at": _clock, "cost": int(quote.cost), "payment": int(quote.sale)}
	_spent += int(quote.cost)
	_phase = "in_transit"
	_next_at = _clock + TRANSIT_SECONDS
	return _event("departed", _cargo)


func status(market: RefCounted, epoch: float, demand: bool, source_profile := {}, destination_profile := {},
		operational := true) -> Dictionary:
	var quote := _quote(market, source_profile, destination_profile)
	var last := _last_receipt()
	var last_payment := int(last.get("payment", 0))
	var reserved := int(_cargo.get("payment", 0))
	return {"phase": _phase, "reason": PHASE_REASONS[_phase], "name": NAME, "source": SOURCE, "destination": DESTINATION,
		"good": GOOD, "lot": LOT, "loaded": loaded(), "amount": loaded(), "demand": demand, "operational": operational,
		"dispatched": completed() * LOT + loaded(), "delivered": completed() * LOT, "completed": completed(),
		"source_stock": quote.source_stock, "destination_stock": quote.destination_stock,
		"quote_cost": quote.cost, "quote_sale": quote.sale, "quote_duty": _duty(quote.sale),
		"next_at": _next_at, "eta": maxf(0.0, _next_at - epoch) if _next_at >= 0.0 else 0.0,
		"departed_at": _cargo.get("departed_at", -1.0), "loaded_cost": _cargo.get("cost", 0),
		"reserved": reserved, "reserved_payment": reserved, "reserved_duty": _duty(reserved),
		"carrier_balance": _carrier_balance(), "buyer_balance": _buyer_balance(), "buyer_available": _buyer_balance() - reserved,
		"reinvested": int(_archive.paid), "reinvested_units": reinvested_units(), "reinvested_at": float(_archive.reinvested_at),
		"seller_received": _spent, "spent": _spent, "paid": _paid, "duties_paid": _duties,
		"last_cost": last.get("cost", 0), "last_payment": last_payment, "last_duty": _duty(last_payment),
		"last_net": last_payment - _duty(last_payment), "last_delivery": last.get("arrived_at", -1.0)}


func _departure_block(quote: Dictionary, demand: bool, operational: bool) -> String:
	if _clock + TRANSIT_SECONDS > MAX_EPOCH or _buyer_balance() < _minimum_payment():
		return "closed"
	if not demand:
		return "waiting_demand"
	if not operational or int(quote.cost) < LOT or int(quote.sale) < _minimum_payment():
		return "waiting_market"
	if int(quote.destination_stock) > Economy.MAX_STOCK - LOT:
		return "waiting_capacity"
	if int(quote.destination_stock) > DEMAND_STOCK_LIMIT:
		return "waiting_demand"
	if int(quote.source_stock) < STOCK_FLOOR + LOT:
		return "waiting_stock"
	if int(quote.cost) > _carrier_balance() or int(quote.sale) > _buyer_balance():
		return "waiting_funds"
	return "" if _valid_quote(int(quote.cost), int(quote.sale)) else "waiting_market"


func _unload(market: RefCounted, operational: bool) -> Dictionary:
	if not operational or market == null or market.stock(DESTINATION, GOOD) > Economy.MAX_STOCK - LOT \
			or not market.change_stock(DESTINATION, GOOD, LOT):
		_phase = "holding"
		return {}
	var receipt := _cargo
	receipt["arrived_at"] = _clock
	_cargo = {}
	_receipts.append(receipt)
	_paid += int(receipt.payment)
	_duties += _duty(receipt.payment)
	if _clock + COOLDOWN_SECONDS + TRANSIT_SECONDS > MAX_EPOCH or _buyer_balance() < _minimum_payment():
		_phase = "closed"
	else:
		_phase = "scheduled"
		_next_at = _clock + COOLDOWN_SECONDS
	return _event("delivered", receipt)


func _event(kind: String, invoice: Dictionary) -> Dictionary:
	var payment := int(invoice.payment)
	var duty := _duty(payment)
	return {"kind": kind, "source": SOURCE, "destination": DESTINATION, "good": GOOD, "amount": LOT,
		"at": _clock, "cost": invoice.cost, "payment": payment, "duty": duty, "net": payment - duty,
		"completed": completed()}


func _carrier_balance() -> int:
	return OPENING_CARRIER_BALANCE + _paid - _duties - _spent


func _buyer_balance() -> int:
	return OPENING_BUYER_BALANCE + int(_archive.paid) - _paid


func snapshot() -> Dictionary:
	var result := {"version": 1, "clock": _clock, "phase": _phase, "next_at": _next_at,
		"cargo": _cargo.duplicate(), "receipts": _receipts.duplicate(true)}
	if int(_archive.count) > 0:
		result.version = VERSION
		result["archive"] = _archive.duplicate(true)
	return result


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or not raw.has_all(FIELDS) or not _integer(raw.version, 1, VERSION) \
			or raw.size() != FIELDS.size() + int(raw.version == VERSION) or not _number(epoch, 0.0, MAX_EPOCH) \
			or not _number(raw.clock, 0.0, minf(MAX_EPOCH, epoch + CLOCK_TOLERANCE)) \
			or not raw.cargo is Dictionary or not raw.receipts is Array:
		return false
	var clock := float(raw.clock)
	var minimum := _minimum_payment()
	if raw.receipts.size() > floori(float(OPENING_BUYER_BALANCE) / minimum):
		return false
	var receipts: Array[Dictionary] = []
	var next_departure := 0.0
	var archive := EMPTY_ARCHIVE.duplicate(true)
	if raw.version == VERSION:
		archive = _read_archive(raw.get("archive"), epoch, clock)
		if archive.is_empty() or (raw.next_at != -1.0 and not _number(raw.next_at, float(archive.reinvested_at), MAX_EPOCH)):
			return false
		next_departure = float(archive.last.arrived_at) + COOLDOWN_SECONDS
	# All archived invoices have been reimbursed. Validate the remaining
	# purchases against the original working capital, including cargo in transit.
	var spent := 0
	var paid := 0
	var duties := 0
	for value: Variant in raw.receipts:
		if not _valid_terms(value, 4, minimum, next_departure, clock, spent, paid, duties) \
				or not _number(value.get("arrived_at"), float(value.departed_at) + TRANSIT_SECONDS - CLOCK_TOLERANCE, clock):
			return false
		var receipt := _read_terms(value)
		receipt["arrived_at"] = float(value.arrived_at)
		receipts.append(receipt)
		next_departure = float(receipt.arrived_at) + COOLDOWN_SECONDS
		spent += int(receipt.cost)
		paid += int(receipt.payment)
		duties += _duty(receipt.payment)
	var cargo := {}
	if not raw.cargo.is_empty():
		if not _valid_terms(raw.cargo, TERMS.size(), minimum, next_departure, clock, spent, paid, duties):
			return false
		cargo = _read_terms(raw.cargo)
		spent += int(cargo.cost)
	if not _valid_schedule(raw, cargo, next_departure, minimum, paid):
		return false
	_clock = clock
	_phase = str(raw.phase)
	_next_at = float(raw.next_at)
	_cargo = cargo
	_receipts = receipts
	_archive = archive
	_spent = spent + int(archive.spent)
	_paid = paid + int(archive.paid)
	_duties = duties + int(archive.duties)
	return true


static func _quote_key(cost: int, payment: int) -> String:
	return "%d/%d" % [cost, payment]


static func _valid_quote(cost: int, payment: int) -> bool:
	return cost >= LOT and payment >= _minimum_payment() and payment <= _maximum_payment() \
		and absi(cost - LOT * Economy.price(SOURCE, GOOD, "buy")) <= LOT * Economy.MAX_STOCK_PRICE_CHANGE \
		and payment - _duty(payment) - cost >= MIN_MARGIN


# Recompute every archived total from counts by quote. Summing the rounded
# duty of each invoice is different from rounding the duty of their sum.
static func _read_archive(raw: Variant, epoch: float, clock: float) -> Dictionary:
	var max_trips := floori((clock + COOLDOWN_SECONDS + CLOCK_TOLERANCE) / (TRANSIT_SECONDS + COOLDOWN_SECONDS))
	if not raw is Dictionary or raw.size() != ARCHIVE_FIELDS.size() or not raw.has_all(ARCHIVE_FIELDS) \
			or not _integer(raw.count, 1, max_trips) or not _number(raw.reinvested_at, 0.0, epoch) \
			or not raw.quotes is Dictionary or raw.quotes.is_empty() or raw.quotes.size() > QUOTE_LIMIT:
		return {}
	var limit := int(raw.count)
	var minimum := _minimum_payment()
	var departure := (limit - 1) * (TRANSIT_SECONDS + COOLDOWN_SECONDS)
	if not _valid_terms(raw.last, 4, minimum, departure, clock, 0, 0, 0) \
			or not _number(raw.last.get("arrived_at"), float(raw.last.departed_at) + TRANSIT_SECONDS - CLOCK_TOLERANCE,
				minf(clock, float(raw.reinvested_at))) \
			or not raw.quotes.has(_quote_key(int(raw.last.cost), int(raw.last.payment))):
		return {}
	var archive := EMPTY_ARCHIVE.duplicate(true)
	for key: Variant in raw.quotes:
		if not key is String or key.length() > 16 or not _integer(raw.quotes[key], 1, limit - int(archive.count)):
			return {}
		var values: PackedStringArray = key.split("/")
		if values.size() != 2 or not values[0].is_valid_int() or not values[1].is_valid_int():
			return {}
		var cost := values[0].to_int()
		var payment := values[1].to_int()
		if key != _quote_key(cost, payment) or not _valid_quote(cost, payment):
			return {}
		var count := int(raw.quotes[key])
		archive.quotes[key] = count
		archive.count += count
		archive.paid += payment * count
		archive.spent += cost * count
		archive.duties += _duty(payment) * count
	for field: String in ["count", "paid", "spent", "duties"]:
		if not _integer(raw[field], int(archive[field]), int(archive[field])):
			return {}
	archive.last = _read_terms(raw.last)
	archive.last["arrived_at"] = float(raw.last.arrived_at)
	archive.reinvested_at = float(raw.reinvested_at)
	return archive


static func _valid_terms(raw: Variant, size: int, minimum: int, earliest: float, clock: float,
		spent: int, paid: int, duties: int) -> bool:
	if not raw is Dictionary or raw.size() != size or not raw.has_all(TERMS) \
			or not _number(raw.departed_at, maxf(0.0, earliest - CLOCK_TOLERANCE), minf(clock, MAX_EPOCH - TRANSIT_SECONDS)) \
			or not _integer(raw.cost, LOT, OPENING_CARRIER_BALANCE + paid - duties - spent) \
			or not _integer(raw.payment, minimum, OPENING_BUYER_BALANCE - paid):
		return false
	return _valid_quote(int(raw.cost), int(raw.payment))


static func _read_terms(raw: Dictionary) -> Dictionary:
	return {"departed_at": float(raw.departed_at), "cost": int(raw.cost), "payment": int(raw.payment)}


static func _valid_schedule(raw: Dictionary, cargo: Dictionary, next_departure: float, minimum: int, paid: int) -> bool:
	var clock := float(raw.clock)
	var scheduled: bool = raw.next_at != -1.0
	if not raw.phase is String or (scheduled and not _number(raw.next_at, 0.0, MAX_EPOCH)):
		return false
	if not cargo.is_empty():
		var depart := float(cargo.departed_at)
		var arrive := depart + TRANSIT_SECONDS
		if raw.phase == "in_transit":
			return scheduled and absf(clock - depart) <= CLOCK_TOLERANCE and absf(float(raw.next_at) - arrive) <= CLOCK_TOLERANCE
		return raw.phase == "holding" and clock >= arrive - CLOCK_TOLERANCE \
			and (not scheduled or absf(float(raw.next_at) - clock) <= CLOCK_TOLERANCE)
	var funded := OPENING_BUYER_BALANCE - paid >= minimum
	match raw.phase:
		"scheduled":
			return scheduled and next_departure > 0.0 and absf(clock - next_departure + COOLDOWN_SECONDS) <= CLOCK_TOLERANCE \
				and absf(float(raw.next_at) - next_departure) <= CLOCK_TOLERANCE and funded \
				and next_departure + TRANSIT_SECONDS <= MAX_EPOCH + CLOCK_TOLERANCE
		"closed":
			return not scheduled and (not funded or maxf(clock, next_departure) + TRANSIT_SECONDS > MAX_EPOCH - CLOCK_TOLERANCE)
		_:
			return raw.phase in WAITING and clock >= next_departure - CLOCK_TOLERANCE and funded \
				and (not scheduled or absf(float(raw.next_at) - clock) <= CLOCK_TOLERANCE)


static func _quote(market: RefCounted, source_profile: Dictionary, destination_profile: Dictionary) -> Dictionary:
	if market == null:
		return {"source_stock": 0, "destination_stock": 0, "cost": 0, "sale": 0}
	return {"source_stock": market.stock(SOURCE, GOOD), "destination_stock": market.stock(DESTINATION, GOOD),
		"cost": market.trade_value(SOURCE, GOOD, "buy", LOT, source_profile),
		"sale": market.trade_value(DESTINATION, GOOD, "sell", LOT, destination_profile)}


static func _minimum_payment() -> int:
	return LOT * maxi(1, Economy.price(DESTINATION, GOOD, "sell") - Economy.MAX_STOCK_PRICE_CHANGE)


static func _maximum_payment() -> int:
	return LOT * (Economy.price(DESTINATION, GOOD, "sell") + Economy.MAX_STOCK_PRICE_CHANGE)


static func _duty(payment: int) -> int:
	@warning_ignore("integer_division")
	return payment * DUTY_PERCENT / 100


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

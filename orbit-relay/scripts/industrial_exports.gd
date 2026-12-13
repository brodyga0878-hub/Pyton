extends RefCounted
## A commercial freighter carries part of the Velar factory's output to Helion.

const Industry := preload("res://scripts/interstate_industry.gd")
const Economy := preload("res://scripts/port_economy.gd")
const NAME := "Перевозчик микросхем"
const SOURCE := Industry.MARKET_PORT
const DESTINATION := 3
const GOOD := Industry.OUTPUT
const LOT := 6
const STOCK_FLOOR := 6
const OPENING_CARRIER_BALANCE := 600
const OPENING_BUYER_BALANCE := 2400
const MIN_MARGIN := 6
const DUTY_PERCENT := 5
const TRANSIT_SECONDS := 50.0
const COOLDOWN_SECONDS := 120.0
const MAX_EPOCH := Industry.MAX_EPOCH
const CLOCK_TOLERANCE := Industry.CLOCK_TOLERANCE
const MIN_COST := LOT * (Economy.BUY_PRICES[SOURCE][GOOD] - Economy.MAX_STOCK_PRICE_CHANGE)
const MAX_COST := LOT * (Economy.BUY_PRICES[SOURCE][GOOD] + Economy.MAX_STOCK_PRICE_CHANGE)
const MIN_PAYMENT := LOT * (Economy.SUPPLY_SELL_PRICES[DESTINATION][GOOD] - Economy.MAX_STOCK_PRICE_CHANGE)
const MAX_PAYMENT := LOT * (Economy.SUPPLY_SELL_PRICES[DESTINATION][GOOD] + Economy.MAX_STOCK_PRICE_CHANGE)
@warning_ignore("integer_division")
const MAX_TRIPS := OPENING_BUYER_BALANCE / MIN_PAYMENT
const VERSION := 2
const RETAIL_PER_UNIT := 60
var _retail_sales := 0
const PHASE_REASONS := {
	"waiting_output": "Ожидает партию с завода.",
	"waiting_stock": "Мало микросхем для вывоза с учётом местного резерва.",
	"waiting_market": "Торговля по текущим ценам не окупается или порт недоступен.",
	"waiting_capacity": "На рынке «Перевала» нет места для партии.",
	"waiting_funds": "Текущая цена выше доступного остатка средств.",
	"in_transit": "Партия в пути. Цена продажи закреплена до разгрузки.",
	"holding": "Партия на борту. Грузовик ожидает возможности разгрузки.",
	"scheduled": "Следующий рейс запланирован.",
	"closed": "Закупки приостановлены до сбыта запасов или завершены по календарю.",
}
const WAITING := ["waiting_output", "waiting_stock", "waiting_market", "waiting_capacity", "waiting_funds"]
const LEGACY_FIELDS := ["version", "clock", "phase", "next_at", "departed_at", "loaded_cost", "reserved", "completed",
	"spent", "paid", "last_cost", "last_payment", "last_delivery"]
const DUTY_FIELDS := ["reserved_duty", "duties_paid", "last_duty"]

var _state := {"version": VERSION, "clock": 0.0, "phase": "waiting_output", "next_at": -1.0,
	"departed_at": -1.0, "loaded_cost": 0, "reserved": 0, "completed": 0, "spent": 0, "paid": 0,
	"last_cost": 0, "last_payment": 0, "last_delivery": -1.0, "reserved_duty": 0, "duties_paid": 0, "last_duty": 0}


func phase() -> String:
	return str(_state.phase)


func loaded() -> int:
	return LOT if float(_state.departed_at) >= 0.0 else 0


func completed() -> int:
	return int(_state.completed)


func dispatched() -> int:
	return completed() * LOT + loaded()


func duties_paid() -> int:
	return int(_state.duties_paid)


func next_event_time() -> float:
	return float(_state.next_at) if float(_state.next_at) >= 0.0 else INF


func flight() -> Dictionary:
	if loaded() == 0:
		return {}
	var departed := float(_state.departed_at)
	return {"loaded": LOT, "departed_at": departed, "arrival_at": departed + TRANSIT_SECONDS}


func wake(epoch: float) -> bool:
	if not _number(epoch, float(_state.clock) - CLOCK_TOLERANCE, MAX_EPOCH) or epoch < 0.0 \
			or is_finite(next_event_time()) or (phase() not in WAITING and phase() != "holding"):
		return false
	_state.clock = maxf(epoch, float(_state.clock))
	_state.next_at = float(_state.clock)
	return true


func advance(market: RefCounted, epoch: float, produced: int, source_profile := {}, destination_profile := {},
		operational := true, apply_duty := false) -> Dictionary:
	if not _number(epoch, 0.0, MAX_EPOCH) or epoch < next_event_time() or epoch < float(_state.clock) - CLOCK_TOLERANCE:
		return {}
	_state.clock = epoch
	_state.next_at = -1.0
	if loaded() > 0:
		return _arrive(market, epoch, operational)

	var quote := _quote(market, source_profile, destination_profile, apply_duty)
	var blocked := _departure_block(epoch, produced, quote, operational)
	if not blocked.is_empty():
		_state.phase = blocked
		return {}
	if not market.change_stock(SOURCE, GOOD, -LOT):
		_state.phase = "waiting_stock"
		return {}
	_state.phase = "in_transit"
	_state.departed_at = epoch
	_state.loaded_cost = int(quote.cost)
	_state.reserved = int(quote.sale)
	_state.reserved_duty = int(quote.duty)
	_state.spent += int(quote.cost)
	_state.next_at = epoch + TRANSIT_SECONDS
	return _event("departed", epoch, int(_state.loaded_cost), int(_state.reserved), int(_state.reserved_duty))


func status(market: RefCounted, epoch: float, produced: int, source_profile := {}, destination_profile := {},
		operational := true, apply_duty := false) -> Dictionary:
	var quote := _quote(market, source_profile, destination_profile, apply_duty)
	var due := float(_state.next_at)
	var reserved := int(_state.reserved)
	return {"phase": phase(), "reason": str(PHASE_REASONS[phase()]), "source": SOURCE, "destination": DESTINATION,
		"name": NAME, "good": GOOD, "lot": LOT, "loaded": loaded(), "next_at": due,
		"eta": maxf(0.0, due - epoch) if due >= 0.0 else 0.0, "departed_at": float(_state.departed_at),
		"dispatched": dispatched(), "delivered": completed() * LOT, "completed": completed(),
		"produced": produced, "eligible_output": maxi(0, produced - dispatched()),
		"source_stock": int(quote.source_stock), "destination_stock": int(quote.destination_stock),
		"quote_cost": int(quote.cost), "quote_sale": int(quote.sale), "quote_duty": int(quote.duty),
		"quote_net": int(quote.sale) - int(quote.duty), "operational": operational,
		"loaded_cost": int(_state.loaded_cost), "reserved": reserved, "reserved_payment": reserved,
		"reserved_duty": int(_state.reserved_duty), "duties_paid": duties_paid(),
		"retail_sales": _retail_sales, "carrier_balance": _carrier_balance(), "buyer_balance": _buyer_balance(), "buyer_available": _buyer_balance() - reserved,
		"seller_received": int(_state.spent), "spent": int(_state.spent), "paid": int(_state.paid),
		"last_cost": int(_state.last_cost), "last_payment": int(_state.last_payment), "last_duty": int(_state.last_duty),
		"last_delivery": float(_state.last_delivery)}


func snapshot() -> Dictionary:
	return _state.duplicate()


func restore(raw: Variant, epoch: float, allow_legacy := true, consumed := 0) -> bool:
	if not raw is Dictionary or not raw.has_all(LEGACY_FIELDS) or not _number(epoch, 0.0, MAX_EPOCH):
		return false
	var state: Dictionary = raw.duplicate()
	if allow_legacy and _integer(raw.version, 1, 1) and raw.size() == LEGACY_FIELDS.size():
		# Preserve the gross quote on every booking from before market duties.
		state.version = VERSION
		for key: String in DUTY_FIELDS:
			state[key] = 0
	elif not _integer(raw.version, VERSION, VERSION) or not raw.has_all(DUTY_FIELDS) \
			or raw.size() != LEGACY_FIELDS.size() + DUTY_FIELDS.size():
		return false
	var funding := OPENING_BUYER_BALANCE + consumed * RETAIL_PER_UNIT
	if consumed < 0 or consumed > 1000000000 or not _number(state.clock, 0.0, minf(MAX_EPOCH, epoch + CLOCK_TOLERANCE)) \
			or not _integer(state.completed, 0, floori(float(funding) / MIN_PAYMENT)) or consumed > int(state.completed) * LOT \
			or not _valid_account(state, funding) or not _valid_timing(state, funding):
		return false
	_retail_sales = consumed * RETAIL_PER_UNIT
	_state = state
	for key: String in ["version", "loaded_cost", "reserved", "completed", "spent", "paid", "last_cost", "last_payment"] + DUTY_FIELDS:
		_state[key] = int(_state[key])
	return true


func _departure_block(epoch: float, produced: int, quote: Dictionary, operational: bool) -> String:
	if epoch + TRANSIT_SECONDS > MAX_EPOCH or _buyer_balance() < MIN_PAYMENT:
		return "closed"
	if produced - dispatched() < LOT:
		return "waiting_output"
	if not operational or int(quote.cost) <= 0 or int(quote.sale) <= 0:
		return "waiting_market"
	if int(quote.source_stock) < STOCK_FLOOR + LOT:
		return "waiting_stock"
	if int(quote.destination_stock) > Economy.MAX_STOCK - LOT:
		return "waiting_capacity"
	if int(quote.cost) > _carrier_balance() or int(quote.sale) > _buyer_balance():
		return "waiting_funds"
	return "waiting_market" if int(quote.sale) - int(quote.duty) - int(quote.cost) < MIN_MARGIN else ""


func _arrive(market: RefCounted, epoch: float, operational: bool) -> Dictionary:
	if not operational or market == null or market.stock(DESTINATION, GOOD) > Economy.MAX_STOCK - LOT \
			or not market.change_stock(DESTINATION, GOOD, LOT):
		_state.phase = "holding"
		return {}
	_state.completed += 1
	_state.last_cost = int(_state.loaded_cost)
	_state.last_payment = int(_state.reserved)
	_state.last_duty = int(_state.reserved_duty)
	_state.last_delivery = epoch
	_state.paid += int(_state.last_payment)
	_state.duties_paid += int(_state.last_duty)
	_state.loaded_cost = 0
	_state.reserved = 0
	_state.reserved_duty = 0
	_state.departed_at = -1.0
	if epoch + COOLDOWN_SECONDS + TRANSIT_SECONDS > MAX_EPOCH or _buyer_balance() < MIN_PAYMENT:
		_state.phase = "closed"
	else:
		_state.phase = "scheduled"
		_state.next_at = epoch + COOLDOWN_SECONDS
	return _event("delivered", epoch, int(_state.last_cost), int(_state.last_payment), int(_state.last_duty))


func _event(kind: String, epoch: float, cost: int, payment: int, duty: int) -> Dictionary:
	return {"kind": kind, "source": SOURCE, "destination": DESTINATION, "good": GOOD, "amount": LOT,
		"at": epoch, "cost": cost, "payment": payment, "duty": duty, "net": payment - duty, "completed": completed()}


func _carrier_balance() -> int:
	return OPENING_CARRIER_BALANCE + int(_state.paid) - duties_paid() - int(_state.spent)


func _buyer_balance() -> int:
	return OPENING_BUYER_BALANCE + _retail_sales - int(_state.paid)


# Units come from the downstream workshop. Loading a save reuses the same
# cumulative figure instead of booking a second sale.
func reinvest(consumed: int, epoch: float) -> void:
	if consumed <= 0 or consumed > completed() * LOT or consumed * RETAIL_PER_UNIT <= _retail_sales:
		return
	_retail_sales = consumed * RETAIL_PER_UNIT
	if phase() != "closed" or _buyer_balance() < MIN_PAYMENT or epoch + TRANSIT_SECONDS > MAX_EPOCH:
		return
	var ready := float(_state.last_delivery) + COOLDOWN_SECONDS
	if ready + TRANSIT_SECONDS > MAX_EPOCH:
		return
	if ready > epoch:
		_state.phase = "scheduled"
		_state.clock = _state.last_delivery
		_state.next_at = ready
	else:
		_state.clock = epoch
		_state.phase = "waiting_output"


@warning_ignore("integer_division")
static func calculate_duty(gross: int) -> int:
	return maxi(0, gross) * DUTY_PERCENT / 100


static func _quote(market: RefCounted, source_profile: Dictionary, destination_profile: Dictionary, apply_duty: bool) -> Dictionary:
	if market == null:
		return {"source_stock": 0, "destination_stock": 0, "cost": 0, "sale": 0, "duty": 0}
	var sale: int = market.trade_value(DESTINATION, GOOD, "sell", LOT, destination_profile)
	return {"source_stock": market.stock(SOURCE, GOOD), "destination_stock": market.stock(DESTINATION, GOOD),
		"cost": market.trade_value(SOURCE, GOOD, "buy", LOT, source_profile),
		"sale": sale, "duty": calculate_duty(sale) if apply_duty else 0}


static func _valid_account(raw: Dictionary, funding: int) -> bool:
	if not _integer(raw.loaded_cost, 0, MAX_COST) or not _integer(raw.reserved, 0, MAX_PAYMENT) \
			or not _integer(raw.spent, 0, OPENING_CARRIER_BALANCE + funding) \
			or not _integer(raw.paid, 0, funding) or not _integer(raw.last_cost, 0, MAX_COST) \
			or not _integer(raw.last_payment, 0, MAX_PAYMENT) \
			or not _valid_locked_duty(raw.reserved_duty, int(raw.reserved)) \
			or not _valid_locked_duty(raw.last_duty, int(raw.last_payment)) \
			or not _integer(raw.duties_paid, int(raw.last_duty), calculate_duty(int(raw.paid))):
		return false
	var count := int(raw.completed)
	var cost := int(raw.loaded_cost)
	var reserved := int(raw.reserved)
	var reserved_duty := int(raw.reserved_duty)
	var settled_cost := int(raw.spent) - cost
	var paid := int(raw.paid)
	var duties := int(raw.duties_paid)
	var last_cost := int(raw.last_cost)
	var last_payment := int(raw.last_payment)
	var last_duty := int(raw.last_duty)
	if cost > 0:
		if cost < MIN_COST or reserved < maxi(MIN_PAYMENT, cost + reserved_duty + MIN_MARGIN) \
				or paid + reserved > funding or int(raw.spent) > OPENING_CARRIER_BALANCE + paid - duties:
			return false
	elif reserved != 0:
		return false
	if count == 0:
		return settled_cost == 0 and paid == 0 and last_cost == 0 and last_payment == 0
	var earlier := count - 1
	var earlier_paid := paid - last_payment
	var earlier_cost := settled_cost - last_cost
	var earlier_duty := duties - last_duty
	return last_cost >= MIN_COST and last_payment >= maxi(MIN_PAYMENT, last_cost + last_duty + MIN_MARGIN) \
		and _integer(earlier_cost, earlier * MIN_COST, earlier * MAX_COST) \
		and _integer(earlier_paid, earlier * MIN_PAYMENT, earlier * MAX_PAYMENT) \
		and _integer(earlier_duty, 0, calculate_duty(earlier_paid)) \
		and (earlier_duty == 0 or earlier_duty >= calculate_duty(MIN_PAYMENT)) \
		and (earlier != 1 or _valid_locked_duty(earlier_duty, earlier_paid)) \
		and earlier_paid - earlier_duty - earlier_cost >= earlier * MIN_MARGIN


static func _valid_locked_duty(value: Variant, gross: int) -> bool:
	var due := calculate_duty(gross)
	return _integer(value, 0, due) and (int(value) == 0 or int(value) == due)


static func _valid_timing(raw: Dictionary, funding: int) -> bool:
	var clock := float(raw.clock)
	var completed := int(raw.completed)
	var ready := 0.0
	if completed == 0:
		if raw.last_delivery != -1.0:
			return false
	else:
		var first_possible := TRANSIT_SECONDS + (completed - 1) * (COOLDOWN_SECONDS + TRANSIT_SECONDS)
		if not _number(raw.last_delivery, first_possible - CLOCK_TOLERANCE, clock):
			return false
		ready = float(raw.last_delivery) + COOLDOWN_SECONDS
	var carrying := int(raw.loaded_cost) > 0
	var arrival := -1.0
	if carrying:
		if not _number(raw.departed_at, maxf(0.0, ready - CLOCK_TOLERANCE), minf(clock, MAX_EPOCH - TRANSIT_SECONDS)):
			return false
		arrival = float(raw.departed_at) + TRANSIT_SECONDS
	elif raw.departed_at != -1.0:
		return false
	match raw.phase:
		"in_transit":
			return carrying and absf(clock - float(raw.departed_at)) <= CLOCK_TOLERANCE and _same_time(raw.next_at, arrival)
		"holding":
			return carrying and clock >= arrival - CLOCK_TOLERANCE and _sleeping_schedule(raw.next_at, clock)
		"scheduled":
			return not carrying and completed > 0 and absf(clock - float(raw.last_delivery)) <= CLOCK_TOLERANCE \
				and ready + TRANSIT_SECONDS <= MAX_EPOCH + CLOCK_TOLERANCE \
				and int(raw.paid) + MIN_PAYMENT <= funding and _same_time(raw.next_at, ready)
		"closed":
			var earliest := maxf(clock, ready)
			return not carrying and raw.next_at == -1.0 and (int(raw.paid) + MIN_PAYMENT > funding \
				or earliest + TRANSIT_SECONDS > MAX_EPOCH - CLOCK_TOLERANCE)
		_:
			return raw.phase in WAITING and not carrying and clock >= ready - CLOCK_TOLERANCE \
				and _sleeping_schedule(raw.next_at, clock)


static func _sleeping_schedule(value: Variant, clock: float) -> bool:
	return value == -1.0 or _same_time(value, clock)


static func _same_time(value: Variant, expected: float) -> bool:
	return _number(value, maxf(0.0, expected - CLOCK_TOLERANCE), minf(MAX_EPOCH, expected + CLOCK_TOLERANCE))


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

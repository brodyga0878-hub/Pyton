extends RefCounted
## One owned, captain-operated local round trip. Wallet credits are explicit receipts.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Ground := preload("res://scripts/ground_port.gd")
const VERSION := 1
const MAX_CREDITS := 1000000000
const MAX_EPOCH := 3155760000.0
const MAX_QUANTITY := 8
const BOOKING_SECONDS := 12.0
const TRANSIT_SECONDS := 50.0
const RETRY_SECONDS := 15.0
const CAPTAIN_HIRE_COST := 12
const CAPTAIN_WAGE := 18
const EXTRA_CREW_WAGE := 8
const CAPACITY := 100.0
const CLOCK_TOLERANCE := 0.00001
const PHASES := ["booked", "transit", "waiting", "returning", "completed", "cancelled"]
const FIELDS := ["id", "slot", "hull", "origin", "destination", "good", "quantity", "cargo", "phase",
	"fuel", "fuel_per_leg", "goods_cost", "fuel_cost", "wages", "hire_cost", "cost", "estimated_revenue",
	"sold", "revenue", "refund", "paid_out", "receipt_seq", "booked_at", "departure_at", "arrival_at",
	"return_at", "completed_at", "next_at"]

var _order: Dictionary = {}
var _next_id := 1
var _clock := 0.0

func busy() -> bool:
	return not _order.is_empty() and _order.phase not in ["completed", "cancelled"]

func locked(slot: String) -> bool:
	return busy() and _order.slot == slot

func pending_credit() -> int:
	return _pending()

func next_event_time() -> float:
	return float(_order.next_at) if busy() else INF

func quote(slot: String, hull: String, origin: int, destination: int, good: String, qty: int,
		epoch: float, market: RefCounted, available_credits: int) -> Dictionary:
	var result := {"ok": false, "allowed": false, "reason": "", "cost": 0, "goods_cost": 0,
		"fuel_cost": 0, "wages": 0, "hire_cost": CAPTAIN_HIRE_COST, "fuel_units": 0,
		"estimated_revenue": 0, "estimated_profit": 0, "duration": BOOKING_SECONDS + 2.0 * TRANSIT_SECONDS,
		"flight_seconds": 2.0 * TRANSIT_SECONDS,
		"departure_at": epoch + BOOKING_SECONDS, "arrival_at": epoch + BOOKING_SECONDS + TRANSIT_SECONDS}
	if busy() or _pending() > 0:
		result.reason = "Завершите текущий рейс и получите оставшуюся выручку."
	elif not _slot(slot) or Ships.profile(hull).is_empty():
		result.reason = "Нужен собственный корабль из ангара."
	elif not _local_ports(origin, destination):
		result.reason = "Выберите два разных орбитальных порта одной основной системы."
	elif good not in Economy.LEGACY_GOODS or good == Economy.HYDROGEN:
		result.reason = "Этот товар недоступен для обычного транспортного рейса."
	elif qty < 1 or qty > MAX_QUANTITY or qty > int(Ships.profile(hull).cargo):
		result.reason = "Количество должно помещаться в трюм и составлять от1до8 единиц."
	elif not _epoch(epoch) or epoch < _clock or epoch + BOOKING_SECONDS + 2.0 * TRANSIT_SECONDS > MAX_EPOCH:
		result.reason = "Недостаточно времени игрового календаря для возвращения."
	elif available_credits < 0 or available_credits > MAX_CREDITS:
		result.reason = "Недопустимый баланс."
	elif int(market.stock(origin, good)) < qty:
		result.reason = "В исходном порту недостаточно товара."
	if not str(result.reason).is_empty():
		return result
	var profile := Ships.profile(hull)
	var legal := Economy.allowance(int([0, 1, 0][Catalog.system_of_site(origin)]), good)
	if legal >= 0 and qty > legal:
		result.reason = "Размер партии превышает разрешённый объём обычной торговли."
		return result
	var per_leg := maxi(1, ceili(4.0 * float(profile.burn_factor)))
	var goods_cost := int(market.trade_value(origin, good, "buy", qty))
	var fuel_cost := per_leg * 2 * Catalog.refuel_price(origin)
	var wages := 2 * (CAPTAIN_WAGE + int(profile.crew_required) * EXTRA_CREW_WAGE)
	var cost := goods_cost + fuel_cost + wages + CAPTAIN_HIRE_COST
	if goods_cost <= 0 or fuel_cost <= 0 or cost > MAX_CREDITS or per_leg * 2 > CAPACITY:
		result.reason = "Порт не может подтвердить обычную покупку и снабжение рейса."
		return result
	result.goods_cost = goods_cost
	result.fuel_cost = fuel_cost
	result.fuel_units = per_leg * 2
	result.wages = wages
	result.cost = cost
	result.estimated_revenue = maxi(0, int(market.trade_value(destination, good, "sell", qty)))
	result.estimated_profit = int(result.estimated_revenue) - cost
	result.ok = cost <= available_credits
	result.allowed = result.ok
	result.reason = "" if result.ok else "Недостаточно средств на товар, топливо и капитана."
	return result

func dispatch(slot: String, hull: String, origin: int, destination: int, good: String, qty: int,
		epoch: float, market: RefCounted, available_credits: int) -> Dictionary:
	var offer := quote(slot, hull, origin, destination, good, qty, epoch, market, available_credits)
	if not offer.ok:
		return _failure(str(offer.reason))
	if _next_id >= MAX_CREDITS or not market.change_stock(origin, good, -qty):
		return _failure("Партия больше недоступна на исходном рынке.")
	_order = {"id": _next_id, "slot": slot, "hull": hull, "origin": origin, "destination": destination,
		"good": good, "quantity": qty, "cargo": qty, "phase": "booked", "fuel": float(offer.fuel_units),
		"fuel_per_leg": int(offer.fuel_units) / 2, "goods_cost": int(offer.goods_cost), "fuel_cost": int(offer.fuel_cost),
		"wages": int(offer.wages), "hire_cost": CAPTAIN_HIRE_COST, "cost": int(offer.cost), "estimated_revenue": int(offer.estimated_revenue),
		"sold": 0, "revenue": 0, "refund": 0, "paid_out": 0, "receipt_seq": 0,
		"booked_at": epoch, "departure_at": float(offer.departure_at), "arrival_at": float(offer.arrival_at),
		"return_at": -1.0, "completed_at": -1.0, "next_at": float(offer.departure_at)}
	_next_id += 1
	_clock = epoch
	var result := _result("player_transport_booked", "Капитан принял товар, топливо и оплату кругового рейса.")
	result["cost"] = int(offer.cost)
	result.receipt = "transport-%d-booking" % int(_order.id)
	return result

func advance(market: RefCounted, now: float, credit_room := MAX_CREDITS) -> Dictionary:
	if not _epoch(now) or now < _clock or not _integer(credit_room, 0, MAX_CREDITS):
		return _failure("Недопустимый момент расчёта рейса.")
	var events: Array[Dictionary] = []
	for _step in range(4):
		if not busy() or float(_order.next_at) > now:
			break
		var at := maxf(_clock, float(_order.next_at))
		if _order.phase == "booked":
			_order.phase = "transit"
			_order.next_at = float(_order.arrival_at)
			events.append({"event": "player_transport_departed", "at": at})
		elif _order.phase == "transit":
			_order.fuel = float(_order.fuel_per_leg)
			_order.phase = "waiting"
			_order.next_at = at
			events.append({"event": "player_transport_arrived", "at": at, "at_port": int(_order.destination)})
		elif _order.phase == "waiting":
			var count := mini(int(_order.cargo), maxi(0, Economy.MAX_STOCK - int(market.stock(int(_order.destination), str(_order.good)))))
			var price := int(market.trade_value(int(_order.destination), str(_order.good), "sell", count)) if count > 0 else 0
			if count <= 0 or price <= 0 or int(_order.revenue) > MAX_CREDITS - price \
					or not market.change_stock(int(_order.destination), str(_order.good), count):
				_order.next_at = maxf(at, now) + RETRY_SECONDS
				events.append({"event": "player_transport_waiting", "at": at})
				break
			_order.cargo -= count
			_order.sold += count
			_order.revenue += price
			events.append({"event": "player_transport_sold", "at": at, "quantity": count, "revenue": price})
			if _order.cargo > 0:
				_order.next_at = maxf(at, now) + RETRY_SECONDS
				break
			_order.phase = "returning"
			_order.return_at = at + TRANSIT_SECONDS
			_order.next_at = float(_order.return_at)
			events.append({"event": "player_transport_returning", "at": at})
		elif _order.phase == "returning":
			_order.fuel = 0.0
			_order.phase = "completed"
			_order.completed_at = at
			_order.next_at = -1.0
			events.append({"event": "player_transport_completed", "at": at, "at_port": int(_order.origin)})
	_clock = now
	var result := collect_receipt(credit_room, now)
	result.events = events
	result.ok = not events.is_empty() or int(result.credit_delta) > 0
	if not events.is_empty():
		result.event = str(events.back().event)
		result.message = "Капитан обновил состояние транспортного рейса."
	return result

func cancel(market: RefCounted, now: float, credit_room := MAX_CREDITS) -> Dictionary:
	if _order.is_empty() or _order.phase != "booked" or not _epoch(now) or now < _clock \
			or now >= float(_order.departure_at) or not _integer(credit_room, 0, MAX_CREDITS):
		return _failure("После отправления отмена недоступна: дождитесь возврата капитана.")
	var current := int(market.stock(int(_order.origin), str(_order.good)))
	if current > Economy.MAX_STOCK - int(_order.cargo) \
			or not market.change_stock(int(_order.origin), str(_order.good), int(_order.cargo)):
		return _failure("На исходном рынке нет места для безопасного возврата всей партии.")
	_order.cargo = 0
	_order.fuel = 0.0
	_order.refund = int(_order.cost)
	_order.phase = "cancelled"
	_order.completed_at = now
	_order.next_at = -1.0
	_clock = now
	var result := collect_receipt(credit_room, now)
	result.ok = true
	result.event = "player_transport_cancelled"
	result.message = "Рейс отменён до отправления; товар возвращён, оплата доступна к возврату."
	result["refund"] = int(_order.refund)
	return result

func collect_receipt(credit_room: int, epoch: float) -> Dictionary:
	if not _integer(credit_room, 0, MAX_CREDITS) or not _epoch(epoch) or epoch < _clock:
		return _failure("Недопустимый расчёт выручки.")
	var amount := mini(credit_room, _pending())
	var receipt := ""
	if amount > 0:
		_order.paid_out += amount
		_order.receipt_seq += 1
		receipt = "transport-%d-credit-%d" % [int(_order.id), int(_order.receipt_seq)]
	return {"ok": amount > 0, "event": "player_transport_receipt" if amount > 0 else "", "message": "Выручка капитана зачислена." if amount > 0 else "",
		"credit_delta": amount, "pending_credit": _pending(), "receipt": receipt, "slot": str(_order.get("slot", "")), "events": []}

func status(now: float) -> Dictionary:
	var profile := Ships.profile(str(_order.get("hull", "")))
	var phase := str(_order.get("phase", "idle"))
	var next := float(_order.get("next_at", -1.0))
	var origin := int(_order.get("origin", -1))
	var destination := int(_order.get("destination", -1))
	var current := destination if phase in ["waiting", "returning"] else origin
	return {"phase": phase, "busy": busy(), "id": int(_order.get("id", 0)), "order_id": int(_order.get("id", 0)),
		"receipt_id": "transport-%d-credit-%d" % [int(_order.get("id", 0)), int(_order.get("receipt_seq", 0))],
		"slot": str(_order.get("slot", "")), "hull": str(_order.get("hull", "")),
		"origin": origin, "destination": destination, "current_port": current,
		"good": str(_order.get("good", "")), "quantity": int(_order.get("quantity", 0)), "cargo_remaining": int(_order.get("cargo", 0)),
		"captain_name": "Наёмный капитан", "crew_count": 1 + int(profile.get("crew_required", 0)),
		"fuel": float(_order.get("fuel", 0.0)), "fuel_capacity": CAPACITY, "next_at": next,
		"eta": maxf(0.0, next - now) if next >= 0.0 and _epoch(now) else 0.0,
		"departed_at": float(_order.get("departure_at", -1.0)), "arrival_at": float(_order.get("arrival_at", -1.0)), "return_at": float(_order.get("return_at", -1.0)),
		"goods_cost": int(_order.get("goods_cost", 0)), "fuel_cost": int(_order.get("fuel_cost", 0)),
		"wages": int(_order.get("wages", 0)), "hire_cost": int(_order.get("hire_cost", 0)), "cost": int(_order.get("cost", 0)),
		"revenue": int(_order.get("revenue", 0)), "paid_out": int(_order.get("paid_out", 0)), "pending_credit": _pending(),
		"profit": int(_order.get("revenue", 0)) - int(_order.get("cost", 0)) + int(_order.get("refund", 0)),
		"can_cancel": phase == "booked" and _epoch(now) and now < float(_order.departure_at)}

func snapshot() -> Dictionary:
	return {} if _order.is_empty() else {"version": VERSION, "next_id": _next_id, "clock": _clock, "order": _order.duplicate(true)}

func restore(raw: Variant, epoch: float, owns: Callable, available: Callable) -> bool:
	if not _epoch(epoch) or not raw is Dictionary:
		return false
	if raw.is_empty():
		_order = {}
		_next_id = 1
		_clock = 0.0
		return true
	if raw.size() != 4 or not raw.has_all(["version", "next_id", "clock", "order"]) or raw.version != VERSION \
			or not _integer(raw.next_id, 2, MAX_CREDITS) or not _number(raw.clock, 0.0, epoch) or not raw.order is Dictionary \
			or raw.order.size() != FIELDS.size() or not raw.order.has_all(FIELDS):
		return false
	var value: Dictionary = raw.order
	if not _integer(value.id, 1, int(raw.next_id) - 1) or value.id != raw.next_id - 1 \
			or not value.slot is String or not _slot(value.slot) or not value.hull is String or Ships.profile(value.hull).is_empty() \
			or not value.phase is String or value.phase not in PHASES or not value.good is String \
			or value.good not in Economy.LEGACY_GOODS or value.good == Economy.HYDROGEN \
			or not _integer(value.origin, 0, Catalog.SITE_ID_LIMIT - 1) or not _integer(value.destination, 0, Catalog.SITE_ID_LIMIT - 1) \
			or not _local_ports(int(value.origin), int(value.destination)) \
			or not _integer(value.quantity, 1, mini(MAX_QUANTITY, int(Ships.profile(value.hull).cargo))):
		return false
	var profile := Ships.profile(value.hull)
	var per_leg := maxi(1, ceili(4.0 * float(profile.burn_factor)))
	var buy_base := Economy.price(int(value.origin), str(value.good), "buy")
	var sell_base := Economy.price(int(value.destination), str(value.good), "sell")
	for key: String in ["goods_cost", "fuel_cost", "wages", "hire_cost", "cost", "estimated_revenue", "sold", "revenue", "refund", "paid_out", "receipt_seq", "cargo", "fuel_per_leg"]:
		if not _integer(value[key], 0, MAX_CREDITS):
			return false
	if value.goods_cost <= 0 or value.fuel_per_leg != per_leg \
			or value.goods_cost < int(value.quantity) * maxi(1, buy_base - Economy.MAX_STOCK_PRICE_CHANGE) \
			or value.goods_cost > int(value.quantity) * (buy_base + Economy.MAX_STOCK_PRICE_CHANGE) \
			or value.revenue > int(value.sold) * (sell_base + Economy.MAX_STOCK_PRICE_CHANGE) \
			or value.fuel_cost != per_leg * 2 * Catalog.refuel_price(int(value.origin)) \
			or value.wages != 2 * (CAPTAIN_WAGE + int(profile.crew_required) * EXTRA_CREW_WAGE) or value.hire_cost != CAPTAIN_HIRE_COST \
			or value.cost != value.goods_cost + value.fuel_cost + value.wages + value.hire_cost \
			or value.paid_out > value.revenue + value.refund or value.revenue + value.refund > MAX_CREDITS \
			or value.receipt_seq > value.paid_out or (value.receipt_seq == 0) != (value.paid_out == 0) \
			or not _number(value.fuel, 0.0, CAPACITY) or not _number(value.booked_at, 0.0, float(raw.clock)) \
			or not _number(value.departure_at, float(value.booked_at), MAX_EPOCH) \
			or not _number(value.arrival_at, float(value.departure_at), MAX_EPOCH) \
			or not _same_time(value.departure_at, float(value.booked_at) + BOOKING_SECONDS) \
			or not _same_time(value.arrival_at, float(value.departure_at) + TRANSIT_SECONDS):
		return false
	var active: bool = value.phase not in ["completed", "cancelled"]
	if active and (not owns.is_valid() or not bool(owns.call(str(value.slot), str(value.hull), int(value.origin)))):
		return false
	if not available.is_valid() or not bool(available.call(int(value.origin))) or not bool(available.call(int(value.destination))):
		return false
	if value.phase == "booked" or value.phase == "transit":
		if value.cargo != value.quantity or value.sold != 0 or value.revenue != 0 or value.refund != 0 or value.paid_out != 0 \
				or value.fuel != per_leg * 2 or value.return_at != -1.0 or value.completed_at != -1.0 \
				or not _same_time(value.next_at, value.departure_at if value.phase == "booked" else value.arrival_at):
			return false
		if value.phase == "transit" and float(raw.clock) < float(value.departure_at):
			return false
		if float(raw.clock) > float(value.departure_at if value.phase == "booked" else value.arrival_at) + CLOCK_TOLERANCE:
			return false
	elif value.phase == "cancelled":
		if value.cargo != 0 or value.sold != 0 or value.revenue != 0 or value.refund != value.cost or value.fuel != 0.0 \
				or value.return_at != -1.0 or value.next_at != -1.0 \
				or not _number(value.completed_at, float(value.booked_at), minf(float(raw.clock), float(value.departure_at))) \
				or float(value.completed_at) >= float(value.departure_at):
			return false
	else:
		if value.cargo + value.sold != value.quantity or value.refund != 0 or (value.sold == 0) != (value.revenue == 0) \
				or float(raw.clock) < float(value.arrival_at):
			return false
		if value.phase == "waiting":
			if value.cargo < 1 or value.fuel != per_leg or value.return_at != -1.0 or value.completed_at != -1.0 \
					or not _number(value.next_at, float(value.arrival_at), MAX_EPOCH + RETRY_SECONDS):
				return false
		else:
			if value.cargo != 0 or value.sold != value.quantity or value.revenue <= 0 \
					or not _number(value.return_at, float(value.arrival_at) + TRANSIT_SECONDS, MAX_EPOCH + TRANSIT_SECONDS):
				return false
			if value.phase == "returning":
				if value.fuel != per_leg or value.completed_at != -1.0 or value.next_at != value.return_at \
						or float(raw.clock) > float(value.return_at) + CLOCK_TOLERANCE:
					return false
			elif value.fuel != 0.0 or value.next_at != -1.0 or value.completed_at != value.return_at \
					or not _number(value.completed_at, 0.0, float(raw.clock)):
				return false
	var normalized := value.duplicate(true)
	for key: String in ["id", "origin", "destination", "quantity", "cargo", "fuel_per_leg", "goods_cost", "fuel_cost", "wages", "hire_cost", "cost", "estimated_revenue", "sold", "revenue", "refund", "paid_out", "receipt_seq"]:
		normalized[key] = int(value[key])
	for key: String in ["fuel", "booked_at", "departure_at", "arrival_at", "return_at", "completed_at", "next_at"]:
		normalized[key] = float(value[key])
	_order = normalized
	_next_id = int(raw.next_id)
	_clock = float(raw.clock)
	return true

func _pending() -> int:
	return int(_order.get("revenue", 0)) + int(_order.get("refund", 0)) - int(_order.get("paid_out", 0))

func _result(event: String, message: String) -> Dictionary:
	return {"ok": true, "event": event, "message": message, "credit_delta": 0, "pending_credit": _pending(), "receipt": "",
		"slot": str(_order.get("slot", "")), "events": []}

func _failure(reason: String) -> Dictionary:
	var result := _result("", reason)
	result.ok = false
	result["reason"] = reason
	return result

static func _local_ports(origin: int, destination: int) -> bool:
	return origin != destination and Catalog.is_port(origin) and Catalog.is_port(destination) \
		and not Ground.is_port(origin) and not Ground.is_port(destination) \
		and Catalog.system_of_site(origin) == Catalog.system_of_site(destination) \
		and Catalog.system_of_site(origin) >= 0 and Catalog.system_of_site(origin) < Catalog.CORE_SYSTEM_COUNT

static func _slot(value: String) -> bool:
	if not value.begins_with("hangar-"):
		return false
	var digits := value.trim_prefix("hangar-")
	return not digits.is_empty() and digits.is_valid_int() and digits == str(digits.to_int()) and digits.to_int() > 0 and digits.to_int() < MAX_CREDITS

static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value == int(value) and value >= low and value <= high

static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high

static func _epoch(value: Variant) -> bool:
	return _number(value, 0.0, MAX_EPOCH)

static func _same_time(left: Variant, right: Variant) -> bool:
	return (left is int or left is float) and (right is int or right is float) and absf(float(left) - float(right)) <= CLOCK_TOLERANCE

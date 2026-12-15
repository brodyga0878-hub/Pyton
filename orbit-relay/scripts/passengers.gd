extends RefCounted
## One passenger booking occupies cabins rather than cargo space.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Finance := preload("res://scripts/state_finance.gd")
const CABIN_CAPACITY := 2
const PREMIUM_SEATS := 3
const PREMIUM_FARE := 260
const PREMIUM_TIME_REDUCTION := 50.0
const MIN_REPUTATION := -20
const MAX_REPUTATION := 20
const MAX_RIDES := 10000000
const LEGACY_ADVANCE_LIMIT := 225
const ADVANCE_REQUIREMENTS := {0: MIN_REPUTATION, 25: MIN_REPUTATION, 50: 2, 100: 6}
const MAX_EPOCH := 3155760000.0
const CLOCK_PRECISION := 0.0001
const SAVE_FIELDS := ["origin", "destination", "accepted_at", "deadline", "overdue",
	"reputation", "debt", "completed", "late"]

var _origin := -1
var _destination := -1
var _accepted_at := 0.0
var _deadline := 0.0
var _overdue := false
var _premium := false
var _advance_percent := 25
var _reputation := 0
var _debt := 0
var _debt_ticket := {}
var _completed := 0
var _late := 0
var legacy_layout := false


static func offer(origin: int, destination: int, premium := false, advance_percent := 25, legacy := false) -> Dictionary:
	if not ADVANCE_REQUIREMENTS.has(advance_percent) or origin == destination or not Catalog.is_port(origin) or not Catalog.is_port(destination):
		return {}
	var origin_system := Catalog.system_of_site(origin)
	var destination_system := Catalog.system_of_site(destination)
	var interstellar := origin_system != destination_system
	if premium and not interstellar:
		return {}
	var seats := 1
	var fare := 0
	var duration := 0.0
	if interstellar:
		var jump_cost := Catalog.jump_cost(origin_system, destination_system, legacy, false)
		if jump_cost <= 0:
			return {}
		seats = CABIN_CAPACITY
		fare = 420 + jump_cost * 4
		duration = 350.0 + ceilf(Catalog.jump_distance(origin_system, destination_system, legacy) * 12.0)
	else:
		var distance: float = Catalog.site(origin).center.distance_to(Catalog.site(destination).center)
		if Catalog.is_dos_site(origin) or Catalog.is_dos_site(destination):
			# Keep tickets deterministic on reload. Solar hosts share a zero
			# local origin until parent motion and ground rotation are applied.
			var start: Vector3 = Orbit.sample(origin, 0.0).position
			distance = start.distance_to(Orbit.sample(destination, 0.0).position)
		fare = 240 + ceili(distance / 18.0)
		duration = 210.0 + ceilf(distance / 12.0)
	if premium:
		seats = PREMIUM_SEATS
		fare += PREMIUM_FARE
		duration -= PREMIUM_TIME_REDUCTION
	@warning_ignore("integer_division")
	var advance_payment := fare * advance_percent / 100
	# Pre-87 premium bookings must settle against the exact amount already credited.
	if premium and advance_percent == 25:
		advance_payment = mini(LEGACY_ADVANCE_LIMIT, advance_payment)
	return {
		"origin": origin, "destination": destination, "seats": seats, "fare": fare,
		"advance": advance_payment, "advance_percent": advance_percent, "duration": duration,
		"required_reputation": ADVANCE_REQUIREMENTS[advance_percent],
		"premium": premium,
	}


func begin(origin: int, destination: int, epoch: float, premium := false, advance_percent := 25) -> Dictionary:
	if _origin >= 0:
		return _rejected("На борту уже есть пассажиры.")
	if _debt > 0:
		return _rejected("Погасите долг за предыдущий рейс.")
	var quote := offer(origin, destination, premium, advance_percent, legacy_layout)
	if quote.is_empty() or not _valid_epoch(epoch) or epoch + float(quote.duration) > MAX_EPOCH:
		return _rejected("Этот рейс недоступен.")
	if _reputation < int(quote.required_reputation):
		return _rejected("Для такого аванса нужна репутация от %d." % int(quote.required_reputation))
	_origin = origin
	_destination = destination
	_accepted_at = epoch
	_deadline = epoch + float(quote.duration)
	_premium = premium
	_advance_percent = advance_percent
	var advance_payment := int(quote.advance)
	if advance_payment == 0:
		return _result("passenger_accepted", "Пассажиры на борту. Оплата по прибытии.")
	return _result("passenger_accepted", "Пассажиры на борту. Аванс %d кр." % advance_payment, advance_payment)


func advance(epoch: float) -> Dictionary:
	if _origin < 0 or _overdue or not _valid_epoch(epoch) or epoch < _deadline:
		return {}
	_overdue = true
	return _result("passenger_overdue", "Срок пассажирского рейса истёк. Высадите пассажиров в действующем порту.")


func discharge(port: int, epoch: float, credits: int) -> Dictionary:
	if _origin < 0 or not Catalog.is_port(port) or not _valid_epoch(epoch) or epoch < _accepted_at or credits < 0:
		return _rejected("Высадка доступна в действующем порту во время рейса.")
	var quote := offer(_origin, _destination, _premium, _advance_percent, legacy_layout)
	if _overdue or epoch >= _deadline:
		_late = mini(MAX_RIDES, _late + 1)
		return _refund_advance(quote.advance, credits, -2, "passenger_late", "Пассажиры высажены с опозданием.")
	if port == _destination:
		var balance := int(quote.fare) - int(quote.advance)
		if credits > Finance.MAX_CREDITS - balance:
			return _rejected("Освободите место на счёте для выплаты.")
		_completed = mini(MAX_RIDES, _completed + 1)
		_reputation = mini(MAX_REPUTATION, _reputation + 2)
		_clear_booking()
		if balance == 0:
			return _result("passenger_paid", "Пассажиры прибыли в срок. Рейс полностью оплачен при посадке.")
		return _result("passenger_paid", "Пассажиры прибыли в срок. Получено %d кр." % balance, balance)
	if port == _origin:
		return _refund_advance(quote.advance, credits, -1, "passenger_canceled", "Пассажирский рейс отменён.")
	return _rejected("До истечения срока высадка доступна в порту назначения или отправления.")


func repay(credits: int) -> Dictionary:
	if credits <= 0 or _debt == 0:
		return _rejected("Нет суммы для погашения долга.")
	var paid := mini(credits, _debt)
	_debt -= paid
	if _debt == 0:
		_debt_ticket.clear()
	var message := "Долг за пассажирский рейс погашен."
	if _debt > 0:
		message = "Погашено %d кр. Остаток долга %d кр." % [paid, _debt]
	return _result("passenger_debt_paid", message, -paid)


func status(epoch: float) -> Dictionary:
	var active := _origin >= 0
	var quote := offer(_origin, _destination, _premium, _advance_percent, legacy_layout) if active else {}
	var overdue := active and (_overdue or (_valid_epoch(epoch) and epoch >= _deadline))
	var remaining := maxf(0.0, _deadline - epoch) if active and not overdue and _valid_epoch(epoch) else 0.0
	return {
		"active": active, "overdue": overdue, "origin": _origin, "destination": _destination,
		"seats": int(quote.get("seats", 0)), "capacity": CABIN_CAPACITY, "fare": int(quote.get("fare", 0)),
		"advance": int(quote.get("advance", 0)), "accepted_at": _accepted_at, "deadline": _deadline,
		"advance_percent": _advance_percent,
		"remaining": remaining, "reputation": _reputation, "debt": _debt, "completed": _completed, "late": _late,
		"premium": _premium,
	}


func snapshot() -> Dictionary:
	var state := {
		"origin": _origin, "destination": _destination, "accepted_at": _accepted_at, "deadline": _deadline,
		"overdue": _overdue, "reputation": _reputation, "debt": _debt, "completed": _completed, "late": _late,
	}
	if _premium:
		state["premium"] = true
	if _advance_percent != 25:
		state["advance_percent"] = _advance_percent
		state["advance_amount"] = offer(_origin, _destination, _premium, _advance_percent, legacy_layout).advance
	if not _debt_ticket.is_empty():
		state["debt_ticket"] = _debt_ticket.duplicate()
	return state


func restore(raw: Variant, epoch: float, port_limit := Catalog.SITE_ID_LIMIT, allow_premium := true, allow_terms := true) -> bool:
	if not _valid_epoch(epoch) or not raw is Dictionary or not raw.has_all(SAVE_FIELDS):
		return false
	var premium: bool = raw.has("premium")
	var terms: bool = raw.has("advance_percent")
	var receipt: bool = raw.has("debt_ticket")
	if raw.size() != SAVE_FIELDS.size() + int(premium) + 2 * int(terms) + int(receipt):
		return false
	if premium and (not allow_premium or not raw.premium is bool or not raw.premium):
		return false
	if (terms or receipt) and not allow_terms:
		return false
	if terms and (not _integer(raw.advance_percent, 0, 100) or raw.advance_percent == 25 or not raw.has("advance_amount")):
		return false
	var advance_percent := int(raw.get("advance_percent", 25))
	if not _integer(raw.origin, -1, port_limit - 1) or not _integer(raw.destination, -1, port_limit - 1):
		return false
	if not _number(raw.accepted_at, 0.0, MAX_EPOCH) or not _number(raw.deadline, 0.0, MAX_EPOCH + 600.0) or not raw.overdue is bool:
		return false
	if not _integer(raw.reputation, MIN_REPUTATION, MAX_REPUTATION) or not _integer(raw.debt, 0, Finance.MAX_CREDITS):
		return false
	if not _integer(raw.completed, 0, MAX_RIDES) or not _integer(raw.late, 0, MAX_RIDES):
		return false
	var origin := int(raw.origin)
	var destination := int(raw.destination)
	var accepted_at := float(raw.accepted_at)
	var deadline := float(raw.deadline)
	var debt_ticket := {}
	if receipt:
		debt_ticket = _read_debt_ticket(raw.debt_ticket, int(raw.debt), port_limit, allow_premium)
		if debt_ticket.is_empty():
			return false
	elif int(raw.debt) > LEGACY_ADVANCE_LIMIT:
		return false
	if origin == -1:
		if destination != -1 or accepted_at != 0.0 or deadline != 0.0 or raw.overdue or premium or terms:
			return false
	else:
		var quote := offer(origin, destination, premium, advance_percent, legacy_layout)
		if quote.is_empty() or raw.debt != 0 or accepted_at > epoch + CLOCK_PRECISION or ((premium or terms) and deadline > MAX_EPOCH):
			return false
		if terms and (raw.reputation < quote.required_reputation or not _integer(raw.advance_amount, quote.advance, quote.advance)):
			return false
		if absf(deadline - accepted_at - float(quote.duration)) > CLOCK_PRECISION:
			return false
		# The state on a rounded clock boundary retains whether its alert was sent.
		if (raw.overdue and epoch < deadline - CLOCK_PRECISION) or (not raw.overdue and epoch > deadline + CLOCK_PRECISION):
			return false
	_origin = origin
	_destination = destination
	_accepted_at = accepted_at
	_deadline = deadline
	_overdue = raw.overdue
	_premium = premium
	_advance_percent = advance_percent
	_reputation = int(raw.reputation)
	_debt = int(raw.debt)
	_debt_ticket = debt_ticket
	_completed = int(raw.completed)
	_late = int(raw.late)
	return true


func _read_debt_ticket(raw: Variant, debt: int, port_limit: int, allow_premium: bool) -> Dictionary:
	if debt <= 0 or not raw is Dictionary or raw.size() != 4 or not raw.has_all(["origin", "destination", "premium", "advance_percent"]):
		return {}
	if not _integer(raw.origin, 0, port_limit - 1) or not _integer(raw.destination, 0, port_limit - 1) \
			or not raw.premium is bool or (raw.premium and not allow_premium) or not _integer(raw.advance_percent, 0, 100):
		return {}
	var ticket := {"origin": int(raw.origin), "destination": int(raw.destination), "premium": raw.premium,
		"advance_percent": int(raw.advance_percent)}
	var quote := offer(ticket.origin, ticket.destination, ticket.premium, ticket.advance_percent, legacy_layout)
	return ticket if not quote.is_empty() and debt <= int(quote.advance) else {}


func _refund_advance(advance_payment: int, credits: int, penalty: int, event: String, message: String) -> Dictionary:
	var refund := mini(credits, advance_payment)
	_debt = advance_payment - refund
	# Keep the original route as evidence of the largest amount that may be owed.
	if _debt > 0:
		_debt_ticket = {"origin": _origin, "destination": _destination, "premium": _premium, "advance_percent": _advance_percent}
	_reputation = maxi(MIN_REPUTATION, _reputation + penalty)
	_clear_booking()
	if refund > 0:
		message += " Возвращено %d кр. аванса." % refund
	if _debt > 0:
		message += " Долг %d кр." % _debt
	return _result(event, message, -refund)


func _clear_booking() -> void:
	_origin = -1
	_destination = -1
	_accepted_at = 0.0
	_deadline = 0.0
	_overdue = false
	_premium = false
	_advance_percent = 25


static func _result(event: String, message: String, credits := 0) -> Dictionary:
	return {"ok": true, "event": event, "message": message, "credits": credits}


static func _rejected(message: String) -> Dictionary:
	return {"ok": false, "event": "", "message": message, "credits": 0}


static func _valid_epoch(epoch: float) -> bool:
	return _number(epoch, 0.0, MAX_EPOCH)


static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return _number(value, minimum, maximum) and float(value) == floorf(float(value))


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= minimum and value <= maximum

extends RefCounted
## Each booking has its own receipt, deadline and advance. Standalone tickets
## still serialize in the original shape when the old format represents them.

const Ticket := preload("res://scripts/passenger_ticket.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const CABIN_CAPACITY := Ticket.CABIN_CAPACITY
const MAX_SEATS := CABIN_CAPACITY + 2
const ADVANCE_REQUIREMENTS := Ticket.ADVANCE_REQUIREMENTS
const PREMIUM_FARE := Ticket.PREMIUM_FARE
const CLOCK_PRECISION := Ticket.CLOCK_PRECISION
const MAX_EPOCH := Ticket.MAX_EPOCH
const GROUP_FIELDS := ["groups", "selected", "reputation", "completed", "late"]

var legacy_layout := false
var _active: Array[Ticket] = []
var _debts: Array[Ticket] = []
var _selected := 0
var _reputation := 0
var _completed := 0
var _late := 0


static func offer(origin: int, destination: int, premium := false, advance_percent := 25, legacy := false) -> Dictionary:
	return Ticket.offer(origin, destination, premium, advance_percent, legacy)


func reserved(origin: int, destination: int) -> bool:
	for ticket: Ticket in _active:
		if ticket._origin == origin and ticket._destination == destination:
			return true
	return false


func begin(origin: int, destination: int, epoch: float, premium := false, advance_percent := 25, capacity := -1) -> Dictionary:
	if not _debts.is_empty():
		return Ticket._rejected("Погасите долг за предыдущий рейс.")
	if reserved(origin, destination):
		return Ticket._rejected("Эта группа уже на борту.")
	var quote := offer(origin, destination, premium, advance_percent, legacy_layout)
	if capacity < 0:
		capacity = Ticket.PREMIUM_SEATS if premium else CABIN_CAPACITY
	if quote.is_empty() or int(status(epoch).seats) + int(quote.seats) > mini(MAX_SEATS, capacity):
		return Ticket._rejected("Для этой группы нет свободных мест.")
	var ticket := Ticket.new()
	ticket.legacy_layout = legacy_layout
	ticket._reputation = _reputation
	var result := ticket.begin(origin, destination, epoch, premium, advance_percent)
	if result.ok:
		_active.append(ticket)
		_selected = _active.size() - 1
	return result


func select_next() -> bool:
	if _active.size() < 2:
		return false
	_selected = (_selected + 1) % _active.size()
	return true


func advance(epoch: float) -> Dictionary:
	var alerts := 0
	for ticket: Ticket in _active:
		if not ticket.advance(epoch).is_empty():
			alerts += 1
	if alerts == 0:
		return {}
	return Ticket._result("passenger_overdue", "Просрочено рейсов · %d. Высадите эти группы в действующем порту." % alerts)


func next_deadline() -> float:
	var deadline := INF
	for ticket: Ticket in _active:
		if not ticket._overdue:
			deadline = minf(deadline, ticket._deadline)
	return deadline


func discharge(port: int, epoch: float, credits: int) -> Dictionary:
	if _active.is_empty():
		return Ticket._rejected("Нет пассажиров для высадки.")
	var ticket := _active[_selected]
	var result := ticket.discharge(port, epoch, credits)
	if not result.ok:
		return result
	_active.remove_at(_selected)
	_selected = maxi(0, mini(_selected, _active.size() - 1))
	if ticket._debt > 0:
		_debts.append(ticket)
	match result.event:
		"passenger_paid":
			_completed = mini(Ticket.MAX_RIDES, _completed + 1)
			_reputation = mini(Ticket.MAX_REPUTATION, _reputation + 2)
		"passenger_late":
			_late = mini(Ticket.MAX_RIDES, _late + 1)
			_reputation = maxi(Ticket.MIN_REPUTATION, _reputation - 2)
		"passenger_canceled":
			_reputation = maxi(Ticket.MIN_REPUTATION, _reputation - 1)
	return result


func repay(credits: int) -> Dictionary:
	if credits <= 0 or _debts.is_empty():
		return Ticket._rejected("Нет суммы для погашения долга.")
	var paid := 0
	while paid < credits and not _debts.is_empty():
		var ticket := _debts[0]
		paid -= int(ticket.repay(credits - paid).credits)
		if ticket._debt == 0:
			_debts.pop_front()
	return Ticket._result("passenger_debt_paid", "Пассажирам возвращено %d кр." % paid, -paid)


func status(epoch: float) -> Dictionary:
	var rows: Array[Dictionary] = []
	var seats := 0
	var premium := false
	for ticket: Ticket in _active:
		var row := ticket.status(epoch)
		seats += int(row.seats)
		premium = premium or row.premium
		rows.append(row)
	var selected: Dictionary = Ticket.new().status(epoch) if rows.is_empty() else rows[_selected].duplicate()
	var total := 0
	for debt: Ticket in _debts:
		total += debt._debt
	selected.merge({"groups": rows, "selected": _selected, "group_seats": selected.seats,
		"seats": seats, "any_premium": premium, "debt": total, "reputation": _reputation,
		"completed": _completed, "late": _late}, true)
	return selected


func snapshot() -> Dictionary:
	var ledger := {"reputation": _reputation, "completed": _completed, "late": _late}
	if _active.size() + _debts.size() <= 1:
		var ticket := Ticket.new()
		if not _active.is_empty():
			ticket = _active[0]
		elif not _debts.is_empty():
			ticket = _debts[0]
		# A second group's cancellation may lower current reputation below
		# the level required when a remaining ticket was issued.
		if ticket._origin < 0 or _reputation >= int(ADVANCE_REQUIREMENTS[ticket._advance_percent]):
			var single := ticket.snapshot()
			single.merge(ledger, true)
			return single
	var groups: Array[Dictionary] = []
	for ticket: Ticket in _active + _debts:
		var raw := ticket.snapshot()
		raw.completed = 0
		raw.late = 0
		groups.append(raw)
	ledger["groups"] = groups
	ledger["selected"] = _selected
	return ledger


func restore(raw: Variant, epoch: float, port_limit := Catalog.SITE_ID_LIMIT, allow_premium := true, allow_terms := true) -> bool:
	if not raw is Dictionary:
		return false
	var multi: bool = raw.has("groups")
	if multi and (not allow_terms or not raw.has_all(GROUP_FIELDS) or raw.size() != GROUP_FIELDS.size()
			or not raw.groups is Array or raw.groups.is_empty() or raw.groups.size() > MAX_SEATS
			or not Ticket._integer(raw.reputation, Ticket.MIN_REPUTATION, Ticket.MAX_REPUTATION)
			or not Ticket._integer(raw.completed, 0, Ticket.MAX_RIDES) or not Ticket._integer(raw.late, 0, Ticket.MAX_RIDES)):
		return false
	var staged: Array[Ticket] = []
	var debts: Array[Ticket] = []
	var seats := 0
	var routes := {}
	for entry: Variant in (raw.groups if multi else [raw]):
		var ticket := Ticket.new()
		ticket.legacy_layout = legacy_layout
		if not ticket.restore(entry, epoch, port_limit, allow_premium, allow_terms):
			return false
		if multi and (ticket._completed > 0 or ticket._late > 0):
			return false
		if ticket._origin >= 0:
			var route := "%d:%d" % [ticket._origin, ticket._destination]
			if routes.has(route) or not debts.is_empty():
				return false
			routes[route] = true
			seats += int(ticket.status(epoch).seats)
			staged.append(ticket)
		elif ticket._debt > 0:
			if multi and ticket._debt_ticket.is_empty():
				return false
			debts.append(ticket)
		elif multi:
			return false
	if seats > MAX_SEATS or not Ticket._integer(raw.get("selected", 0), 0, maxi(0, staged.size() - 1)):
		return false
	_selected = int(raw.get("selected", 0))
	_active = staged
	_debts = debts
	_reputation = int(raw.reputation)
	_completed = int(raw.completed)
	_late = int(raw.late)
	return true

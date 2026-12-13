extends RefCounted
## A freight operator purchases ore, carries it in transit and settles at the factory.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Industry := preload("res://scripts/interstate_industry.gd")
const NAME := "Рудовоз «Сплав»"
const DESTINATION := Industry.MARKET_PORT
const SOURCES := [1, Catalog.FRINGE_SECOND_PORT]
const LOT := 8
const STOCK_FLOOR := 6
const INITIAL_BALANCE := 400
const FIRST_DEPARTURE := 240.0
const TRANSIT_SECONDS := 50.0
const COOLDOWN_SECONDS := 160.0
const MAX_CREDITS := 1000000000
const MAX_EPOCH := Industry.MAX_EPOCH
const CLOCK_TOLERANCE := Industry.CLOCK_TOLERANCE
const VERSION := 1
const WAIT_PHASES := ["waiting_stock", "waiting_capacity", "waiting_budget", "holding"]
const FIELDS := ["version", "activated_at", "clock", "phase", "next_at", "source", "departed_at",
	"loaded_cost", "completed", "last_source", "last_delivery", "spent", "received"]

var _state: Dictionary = {}


func activate(epoch: float) -> bool:
	if not _state.is_empty() or not _epoch(epoch):
		return false
	_state = {"version": VERSION, "activated_at": epoch, "clock": epoch, "phase": "scheduled", "next_at": -1.0,
		"source": -1, "departed_at": -1.0, "loaded_cost": 0, "completed": 0, "last_source": -1,
		"last_delivery": -1.0, "spent": 0, "received": 0}
	_schedule(epoch, FIRST_DEPARTURE)
	return true


func next_event_time() -> float:
	var due := float(_state.get("next_at", -1.0))
	return due if due >= 0.0 else INF


func phase() -> String:
	return str(_state.get("phase", "inactive"))


func loaded() -> int:
	return LOT if int(_state.get("source", -1)) >= 0 else 0


func completed() -> int:
	return int(_state.get("completed", 0))


func flight() -> Dictionary:
	if loaded() == 0:
		return {}
	var departed := float(_state.departed_at)
	return {"source": int(_state.source), "loaded": LOT, "departed_at": departed,
		"arrival_at": departed + TRANSIT_SECONDS}


func resume_funded(epoch: float) -> void:
	# Old versions stored an exhausted contracting authority as a terminal route.
	if phase() == "closed" and _epoch(epoch) and epoch + TRANSIT_SECONDS <= MAX_EPOCH \
			and epoch >= float(_state.clock) and epoch >= float(_state.last_delivery) + COOLDOWN_SECONDS:
		_state.phase = "waiting_budget"
	if phase() == "waiting_budget":
		wake(epoch)


func wake(epoch: float) -> bool:
	if _state.is_empty() or _state.phase not in WAIT_PHASES or _state.next_at >= 0.0 \
			or not _epoch(epoch) or epoch < float(_state.clock):
		return false
	# A world event can unblock a stopped carrier without replaying failed attempts.
	_state.clock = epoch
	_state.next_at = epoch
	return true


func advance(market: RefCounted, epoch: float, dispatch_limit: String, settle: Callable,
		source_profile: Callable = Callable()) -> Dictionary:
	if _state.is_empty() or not _epoch(epoch) or epoch < float(_state.clock) or epoch < next_event_time():
		return {}
	_state.clock = epoch
	_state.next_at = -1.0
	if int(_state.source) >= 0:
		return _arrive(epoch, settle)
	if dispatch_limit != "ready" or epoch + TRANSIT_SECONDS > MAX_EPOCH:
		_state.phase = dispatch_limit if dispatch_limit in ["waiting_capacity", "waiting_budget"] \
			and epoch + TRANSIT_SECONDS <= MAX_EPOCH else "closed"
		return {}
	var supply := _find_supply(market, source_profile)
	if supply.is_empty() or not market.change_stock(int(supply.port), Industry.ORE, -LOT):
		_state.phase = "waiting_stock"
		return {}
	_state.phase = "in_transit"
	_state.source = int(supply.port)
	_state.departed_at = epoch
	_state.loaded_cost = int(supply.cost)
	_state.spent += int(supply.cost)
	_schedule(epoch, TRANSIT_SECONDS)
	return {"kind": "departed", "source": int(supply.port), "amount": LOT, "at": epoch, "cost": int(supply.cost)}


func status(epoch: float) -> Dictionary:
	var due := float(_state.get("next_at", -1.0))
	return {"phase": phase(), "name": NAME, "source": int(_state.get("source", -1)),
		"destination": DESTINATION, "loaded": loaded(), "next_at": due,
		"eta": maxf(0.0, due - epoch) if due >= 0.0 else 0.0,
		"departed_at": float(_state.get("departed_at", -1.0)), "completed": completed(),
		"last_source": int(_state.get("last_source", -1)), "last_delivery": float(_state.get("last_delivery", -1.0)),
		"loaded_cost": int(_state.get("loaded_cost", 0)), "balance": _balance(), "spent": int(_state.get("spent", 0)), "received": int(_state.get("received", 0))}


func snapshot() -> Dictionary:
	return _state.duplicate()


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or not _epoch(epoch):
		return false
	if raw.is_empty():
		_state.clear()
		return true
	if raw.size() != FIELDS.size() or not raw.has_all(FIELDS) or not _integer(raw.version, VERSION, VERSION):
		return false
	if not _number(raw.clock, 0.0, epoch + CLOCK_TOLERANCE) or not _number(raw.activated_at, 0.0, float(raw.clock)):
		return false
	if not _integer(raw.completed, 0, MAX_CREDITS) or not _integer(raw.received, int(raw.completed), MAX_CREDITS) \
			or not _integer(raw.spent, maxi(0, INITIAL_BALANCE + int(raw.received) - MAX_CREDITS),
				mini(MAX_CREDITS, INITIAL_BALANCE + int(raw.received))):
		return false
	if not _integer(raw.loaded_cost, 0, int(raw.spent)) or not _valid_source(raw.source) or not _valid_source(raw.last_source):
		return false
	if not _valid_history(raw) or not _valid_schedule(raw):
		return false
	_state = raw.duplicate()
	for key: String in ["version", "source", "loaded_cost", "completed", "last_source", "spent", "received"]:
		_state[key] = int(_state[key])
	return true


func _arrive(epoch: float, settle: Callable) -> Dictionary:
	var source := int(_state.source)
	var amount: Variant = settle.call(source, LOT, epoch) if settle.is_valid() else -1
	if not amount is int or int(amount) <= 0:
		_state.phase = "holding"
		return {}
	_state.received += int(amount)
	_state.completed += 1
	_state.last_source = source
	_state.last_delivery = epoch
	_state.departed_at = -1.0
	_state.source = -1
	_state.loaded_cost = 0
	_state.phase = "scheduled"
	_schedule(epoch, COOLDOWN_SECONDS)
	return {"kind": "delivered", "source": source, "amount": LOT, "at": epoch, "net": int(amount),
		"completed": int(_state.completed)}


func _schedule(epoch: float, delay: float) -> void:
	if epoch + delay > MAX_EPOCH:
		_state.phase = "closed"
	else:
		_state.next_at = epoch + delay


func _find_supply(market: RefCounted, source_profile: Callable) -> Dictionary:
	if market == null:
		return {}
	var source := -1
	var best_cost := _balance() + 1
	for port: int in SOURCES:
		if int(market.stock(port, Industry.ORE)) < LOT + STOCK_FLOOR:
			continue
		var profile: Dictionary = source_profile.call(port) if source_profile.is_valid() else {}
		if source_profile.is_valid() and profile.is_empty():
			continue
		var cost := int(market.trade_value(port, Industry.ORE, "buy", LOT, profile))
		if cost > 0 and cost < best_cost:
			source = port
			best_cost = cost
	return {"port": source, "cost": best_cost} if source >= 0 else {}


func _balance() -> int:
	return INITIAL_BALANCE + int(_state.get("received", 0)) - int(_state.get("spent", 0))


static func _valid_history(raw: Dictionary) -> bool:
	var completed := int(raw.completed)
	var earliest := float(raw.activated_at) + FIRST_DEPARTURE
	var loaded := int(raw.source) >= 0
	if completed == 0:
		if raw.last_source != -1 or raw.last_delivery != -1.0 or raw.received != 0 or raw.spent != raw.loaded_cost:
			return false
	else:
		var earliest_delivery := earliest + TRANSIT_SECONDS + (completed - 1) * (TRANSIT_SECONDS + COOLDOWN_SECONDS)
		if raw.last_source == -1 or not _number(raw.last_delivery, earliest_delivery - CLOCK_TOLERANCE, float(raw.clock)) \
				or int(raw.spent) - int(raw.loaded_cost) < completed:
			return false
		earliest = float(raw.last_delivery) + COOLDOWN_SECONDS
	if loaded:
		return int(raw.loaded_cost) > 0 and _number(raw.departed_at, earliest - CLOCK_TOLERANCE,
			minf(MAX_EPOCH - TRANSIT_SECONDS, float(raw.clock)))
	return raw.departed_at == -1.0 and raw.loaded_cost == 0


static func _valid_schedule(raw: Dictionary) -> bool:
	var loaded := int(raw.source) >= 0
	var clock := float(raw.clock)
	var dispatch_at := float(raw.activated_at) + FIRST_DEPARTURE if int(raw.completed) == 0 \
		else float(raw.last_delivery) + COOLDOWN_SECONDS
	match raw.phase:
		"scheduled":
			var delay := FIRST_DEPARTURE if int(raw.completed) == 0 else COOLDOWN_SECONDS
			return not loaded and absf(clock + delay - dispatch_at) <= CLOCK_TOLERANCE \
				and _number(raw.next_at, dispatch_at - CLOCK_TOLERANCE, minf(MAX_EPOCH, dispatch_at + CLOCK_TOLERANCE))
		"in_transit":
			var earliest := float(raw.departed_at) + TRANSIT_SECONDS
			return loaded and absf(clock - float(raw.departed_at)) <= CLOCK_TOLERANCE \
				and _number(raw.next_at, earliest - CLOCK_TOLERANCE, minf(MAX_EPOCH, earliest + CLOCK_TOLERANCE))
		"holding":
			return loaded and clock >= float(raw.departed_at) + TRANSIT_SECONDS - CLOCK_TOLERANCE \
				and _wake_valid(raw.next_at, clock)
		"waiting_stock", "waiting_capacity", "waiting_budget":
			return not loaded and clock >= dispatch_at - CLOCK_TOLERANCE and _wake_valid(raw.next_at, clock)
		"closed":
			return not loaded and raw.next_at == -1.0
	return false


static func _wake_valid(due: Variant, clock: float) -> bool:
	return due == -1.0 or _number(due, clock - CLOCK_TOLERANCE, minf(MAX_EPOCH, clock + CLOCK_TOLERANCE))


static func _valid_source(value: Variant) -> bool:
	return _integer(value, -1, Catalog.FRINGE_SECOND_PORT) and (int(value) == -1 or int(value) in SOURCES)


static func _epoch(value: Variant) -> bool:
	return _number(value, 0.0, MAX_EPOCH)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high

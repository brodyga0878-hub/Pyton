extends SceneTree

const Procurement := preload("res://scripts/interstate_procurement.gd")
const Economy := preload("res://scripts/port_economy.gd")
const ORE := "ore"
const NET := 456

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_physical_shipment()
	_test_blocked_dispatch_and_sources()
	_test_unfunded_and_late_clock()
	for message: String in _failures:
		printerr(message)
	print("Interstate procurement: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_physical_shipment() -> void:
	var procurement := Procurement.new()
	var market := Economy.new()
	var source: int = Procurement.SOURCES[0]
	var stock := market.stock(source, ORE)
	var lot := Procurement.LOT
	var purchase := market.trade_value(source, ORE, "buy", lot)
	var settlements: Array[Array] = []
	var settle := func(port: int, amount: int, epoch: float) -> int:
		settlements.append([port, amount, epoch])
		return NET
	var reject := func(_port: int, _amount: int, _epoch: float) -> int: return -1
	var departure := 10.0 + Procurement.FIRST_DEPARTURE
	var arrival := departure + Procurement.TRANSIT_SECONDS
	_expect(procurement.activate(10.0) and not procurement.activate(11.0) and procurement.next_event_time() == departure,
		"The startup schedule is created once at the supplied game epoch")
	_expect(procurement.advance(market, departure - 0.01, "ready", settle).is_empty() and market.stock(source, ORE) == stock,
		"The supplier keeps all ore until the scheduled dispatch")
	var departed := procurement.advance(market, departure, "ready", settle)
	_expect(departed.get("kind") == "departed" and departed.get("source") == source and market.stock(source, ORE) == stock - lot
		and procurement.status(departure).balance == Procurement.INITIAL_BALANCE - purchase,
		"Loading removes the whole lot from the cheapest port and charges the carrier the real market price")
	_expect(procurement.flight() == {"source": source, "loaded": lot, "departed_at": departure, "arrival_at": arrival}
		and procurement.advance(market, arrival - 0.01, "ready", settle).is_empty() and settlements.is_empty(),
		"The route exposes actual cargo and timing while the ore and settlement are in transit")
	var snapshot := procurement.snapshot()
	var cold := Procurement.new()
	_expect(cold.restore(JSON.parse_string(JSON.stringify(snapshot, "", true, true)), departure + 25.0)
		and cold.flight() == procurement.flight() and cold.status(departure).spent == purchase,
		"Cold restore keeps the carrier's payment and the exact cargo already removed from the source")
	var forged := snapshot.duplicate()
	forged.next_at = arrival - 1.0
	_expect(not cold.restore(forged, departure + 20.0) and cold.snapshot() == snapshot,
		"A forged early arrival is rejected without changing the existing shipment")
	_expect(cold.advance(market, arrival, "closed", reject).is_empty() and cold.phase() == "holding"
		and cold.loaded() == lot and cold.completed() == 0 and cold.next_event_time() == INF,
		"A blocked settlement keeps loaded ore and sleeps until the factory can accept it")
	var wake_at := arrival + 100.0
	_expect(cold.wake(wake_at) and not cold.wake(wake_at) and cold.restore(cold.snapshot(), wake_at),
		"A wakeup survives a save at the same clock boundary")
	var delivered := cold.advance(market, wake_at, "closed", settle)
	_expect(delivered.get("kind") == "delivered" and cold.completed() == 1 and cold.loaded() == 0
		and cold.flight().is_empty() and cold.status(wake_at).balance == Procurement.INITIAL_BALANCE - purchase + NET,
		"The held shipment earns exactly one payment after it can unload")
	_expect(cold.advance(market, wake_at, "ready", settle).is_empty() and settlements == [[source, lot, wake_at]]
		and cold.next_event_time() == wake_at + Procurement.COOLDOWN_SECONDS,
		"A repeated arrival cannot duplicate the cargo sale or shorten the cooldown")
	_expect(cold.restore(cold.snapshot(), wake_at + 20.0) and cold.status(wake_at).received == NET,
		"A completed invoice and the carrier's earned revenue survive a cold save")


func _test_blocked_dispatch_and_sources() -> void:
	var market := Economy.new()
	var carrier := Procurement.new()
	carrier.activate(0.0)
	var departure := carrier.next_event_time()
	var source: int = Procurement.SOURCES[0]
	var fallback: int = Procurement.SOURCES[1]
	var main_stock := market.stock(source, ORE)
	var fallback_stock := market.stock(fallback, ORE)
	_expect(carrier.advance(market, departure, "waiting_capacity", Callable()).is_empty()
		and carrier.phase() == "waiting_capacity" and carrier.next_event_time() == INF
		and market.stock(source, ORE) == main_stock and market.stock(fallback, ORE) == fallback_stock,
		"A full destination leaves both inventories untouched and needs no polling")
	var profile := func(port: int) -> Dictionary:
		return {"owner": 0, "specialty": "recycling", "risk": 0} if port == fallback else {}
	carrier.wake(departure + 1.0)
	var bought := carrier.advance(market, departure + 1.0, "ready", Callable(), profile)
	_expect(bought.get("source") == fallback and market.stock(source, ORE) == main_stock
		and market.stock(fallback, ORE) == fallback_stock - Procurement.LOT,
		"A port unavailable to traffic is skipped in favor of a stocked alternate source")
	var empty := Procurement.new()
	empty.activate(0.0)
	market.change_stock(source, ORE, Procurement.LOT + Procurement.STOCK_FLOOR - 1 - main_stock)
	var state := market.snapshot()
	_expect(empty.advance(market, departure, "ready", Callable()).is_empty() and empty.phase() == "waiting_stock"
		and market.snapshot() == state,
		"Remaining reserves below the floor prevent an ordinary dispatch from either market")
	market.change_stock(source, ORE, 1)
	empty.wake(departure + 3.0)
	var restocked := empty.advance(market, departure + 3.0, "ready", Callable())
	_expect(restocked.get("source") == source and market.stock(source, ORE) == Procurement.STOCK_FLOOR,
		"One restocked unit enables a full lot and leaves the exact public reserve")


func _test_unfunded_and_late_clock() -> void:
	var market := Economy.new()
	var old := Procurement.new()
	_expect(old.restore({}, 2000.0) and old.phase() == "inactive" and old.activate(2000.0),
		"A previous game can start the carrier schedule at its existing world time")
	var due := old.next_event_time()
	_expect(old.advance(market, due, "waiting_budget", Callable()).is_empty() and old.phase() == "waiting_budget"
		and old.next_event_time() == INF and old.restore(old.snapshot(), due + 300.0),
		"A treasury reservation defers dispatch across a reload without moving money or ore")
	old.wake(due + 400.0)
	_expect(old.advance(market, due + 400.0, "closed", Callable()).is_empty() and old.phase() == "closed"
		and old.next_event_time() == INF and not old.wake(Procurement.MAX_EPOCH),
		"A permanently exhausted program produces no repeated events or artificial income")
	var late := Procurement.new()
	var late_epoch := Procurement.MAX_EPOCH - Procurement.FIRST_DEPARTURE + 1.0
	_expect(late.activate(late_epoch) and late.phase() == "closed" and late.restore(late.snapshot(), late_epoch),
		"Migration near the end of the calendar produces a valid closed schedule")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

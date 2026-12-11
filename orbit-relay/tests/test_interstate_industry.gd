extends SceneTree

const Industry := preload("res://scripts/interstate_industry.gd")
const Economy := preload("res://scripts/port_economy.gd")
const DEPOT := Industry.MARKET_PORT
const ORE := Industry.ORE
const POWER := Industry.POWER
const OUTPUT := Industry.OUTPUT

class RejectingMarket extends RefCounted:
	var stock_data := {Industry.POWER: 5, Industry.OUTPUT: 0}

	func stock(_port: int, good: String) -> int:
		return stock_data.get(good, 0)

	func change_stock(_port: int, good: String, delta: int) -> bool:
		if good == Industry.OUTPUT:
			return false
		stock_data[good] += delta
		return true


var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_physical_batches()
	_test_atomic_output_failure()
	_test_end_of_calendar()
	for message: String in _failures:
		printerr(message)
	print("Interstate industry: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_physical_batches() -> void:
	var plant := Industry.new()
	var market := Economy.new()
	var other_port_stock := market.stock(0, OUTPUT)
	_expect(plant.restore({}, 0.0) and plant.status(market, 0.0).phase == "inactive"
		and is_inf(plant.next_event_time()) and not plant.receive_ore(6, 0.0),
		"A legacy or new voyage has no production and cannot take unauthorized ore")
	_expect(plant.activate(100.25) and plant.status(market, 100.25).phase == "waiting_ore"
		and is_inf(plant.next_event_time()) and plant.snapshot().ore_received == 0,
		"A commission alone never creates ore or changes the live market")
	var empty := plant.snapshot()
	_expect(not plant.receive_ore(25, 100.25) and not plant.receive_ore(6, 100.0)
		and not plant.receive_ore(0, 100.25) and plant.snapshot() == empty,
		"Oversized, zero or backdated shipments leave the facility untouched")
	_expect(plant.receive_ore(6, 103.25) and not plant.can_receive(19)
		and plant.next_event_time() == 148.25 and plant.advance(market, 148.0).is_empty(),
		"The real input fits only in a bounded factory store and waits for its due time")
	market.change_stock(DEPOT, POWER, -market.stock(DEPOT, POWER))
	market.change_stock(DEPOT, OUTPUT, Economy.MAX_STOCK - market.stock(DEPOT, OUTPUT))
	var blocked := plant.advance(market, 148.25)
	_expect(blocked.event == "waiting_power" and blocked.ore_used == 0 and blocked.power_used == 0
		and plant.status(market, 148.25).ore == 6 and market.stock(DEPOT, OUTPUT) == Economy.MAX_STOCK,
		"A shortage of live power cells consumes no fuel, ore or factory batches")
	market.change_stock(DEPOT, POWER, 4)
	market.change_stock(DEPOT, OUTPUT, -1)
	var full := plant.advance(market, 178.25)
	_expect(full.event == "output_full" and full.produced == 0 and market.stock(DEPOT, POWER) == 4
		and plant.status(market, 178.25).ore == 6 and market.stock(DEPOT, OUTPUT) == Economy.MAX_STOCK - 1,
		"A circuit store with room for only half a batch keeps all inputs untouched")
	market.change_stock(DEPOT, OUTPUT, -5)
	var kept := plant.snapshot()
	var reloaded := Industry.new()
	_expect(reloaded.restore(JSON.parse_string(JSON.stringify(kept, "", true, true)), 200.25)
		and reloaded.snapshot() == kept and reloaded.next_event_time() == 208.25,
		"JSON preserves the exact retry deadline and the paid input")
	var produced := reloaded.advance(market, 208.25)
	_expect(produced.event == "produced" and produced.ore_used == 2 and produced.power_used == 1 and produced.produced == 2
		and market.stock(DEPOT, POWER) == 3 and market.stock(DEPOT, OUTPUT) == Economy.MAX_STOCK - 4
		and reloaded.status(market, 208.25).ore == 4 and market.stock(0, OUTPUT) == other_port_stock,
		"Production consumes exactly two ore and one real Velar power cell, releasing two microchips in the intended market")
	var after := reloaded.snapshot()
	_expect(reloaded.advance(market, 208.25).is_empty() and reloaded.snapshot() == after,
		"Repeated event processing cannot create a duplicate batch")
	var forged := after.duplicate(true)
	forged.batches = 4
	_expect(not reloaded.restore(forged, 208.25) and reloaded.snapshot() == after,
		"A forged ledger cannot claim produced batches beyond real ore receipts")
	forged = after.duplicate(true)
	forged.next_at = 110.0
	_expect(not reloaded.restore(forged, 208.25) and reloaded.snapshot() == after,
		"A forged due date cannot schedule a second batch in the first batch's interval")
	_expect(reloaded.advance(market, 253.25).event == "produced" and reloaded.advance(market, 298.25).event == "produced"
		and reloaded.status(market, 298.25).produced == 6 and reloaded.status(market, 298.25).ore == 0
		and market.stock(DEPOT, POWER) == 1 and market.stock(DEPOT, OUTPUT) == Economy.MAX_STOCK
		and is_inf(reloaded.next_event_time()), "An adapter spends exactly the three delivered batches and then idles")
	_expect(reloaded.receive_ore(1, 298.25) and is_inf(reloaded.next_event_time())
		and reloaded.receive_ore(1, 400.25) and reloaded.next_event_time() == 445.25,
		"Small shipments accumulate without fractional output and resume the stopped line once the recipe can run")


func _test_atomic_output_failure() -> void:
	var plant := Industry.new()
	var market := RejectingMarket.new()
	plant.activate(0.0)
	plant.receive_ore(2, 0.0)
	var result := plant.advance(market, 45.0)
	_expect(result.event == "output_full" and result.produced == 0 and market.stock(DEPOT, POWER) == 5
		and plant.status(market, 45.0).ore == 2 and plant.status(market, 45.0).batches == 0,
		"A failed market deposit rolls back its real power withdrawal before any factory commitment")


func _test_end_of_calendar() -> void:
	var plant := Industry.new()
	var market := Economy.new()
	var end := Industry.MAX_EPOCH
	plant.activate(end - Industry.CYCLE_SECONDS)
	_expect(not plant.receive_ore(4, end - 1.0) and plant.receive_ore(4, end - Industry.CYCLE_SECONDS),
		"Orders cannot commit new stock after the last runnable production date")
	_expect(plant.advance(market, end).event == "produced" and is_inf(plant.next_event_time())
		and plant.status(market, end).phase == "clock_limit", "Production stops safely at the calendar ceiling")
	var copy := Industry.new()
	_expect(copy.restore(JSON.parse_string(JSON.stringify(plant.snapshot(), "", true, true)), end)
		and copy.snapshot() == plant.snapshot(), "A final partial ledger still restores with its leftover input")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

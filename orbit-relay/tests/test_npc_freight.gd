extends SceneTree

const Fixture := preload("res://tests/flight_fixture.gd")

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Expedition := preload("res://scripts/expedition.gd")
const Industry := preload("res://scripts/interstate_industry.gd")
const NpcFreight := preload("res://scripts/npc_freight.gd")
const OrbitRelay := preload("res://main.tscn")
const HOME := Catalog.HOME_SYSTEM
const VELAR := Catalog.VELAR_SYSTEM
const FIRST_DEPARTURE := 28.0
const FIRST_ARRIVAL := 78.0
const FIRST_RETURN := 144.0
const LUNAR_SYSTEM := Catalog.LUNAR_OUTPOST_SYSTEM
const LUNAR_PORT := Catalog.LUNAR_OUTPOST_PORT
const LUNAR_SHIP := "freighter-frontier-921125"

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_remote_shipments()
	_test_capacity_guards()
	_test_supply_event_projection()
	_test_mid_leg_restart()
	_test_rounded_arrival_restart()
	_test_interval_and_migration()
	_test_stock_sensitive_prices()
	_test_quick_sale()
	_test_lunar_freight_activation()
	_test_lunar_freight_ledger()
	_test_lunar_freight_partial_unloading()
	_test_lunar_freight_visual_phases()
	await _test_market_touch()
	await _test_planetary_freight()
	print("NPC freight and market integration: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_remote_shipments() -> void:
	var flight := Flight.new()
	var totals := _supplies(flight)
	var source := flight.market.stock(0, "circuits")
	var destination := flight.market.stock(1, "circuits")
	var remote_source := flight.market.stock(10, "ice")
	var remote_destination := flight.market.stock(11, "ice")
	var initial := _service(flight, HOME, 0)
	if not _expect(not initial.is_empty() and not initial.in_transit and initial.origin == 0 and initial.destination == 1
		and is_equal_approx(initial.departure_eta, FIRST_DEPARTURE) and initial.arrival_eta >= FIRST_DEPARTURE,
		"A scheduled local trader exposes its real endpoints and time to first departure"):
		return
	_expect(flight.freight_status(Catalog.HEATHER_PORT).is_empty() and flight.freight_status(999).is_empty(),
		"Undiscovered and nonexistent ports expose no scheduled cargo traffic")
	_tick(flight, FIRST_DEPARTURE - 0.25)
	_expect(flight.market.stock(0, "circuits") == source and flight.market.stock(10, "ice") == remote_source,
		"Warehouses retain cargo until the actual scheduled departure")
	_tick(flight, 0.5)
	var loaded := _service(flight, HOME, 0)
	var remote := _service(flight, VELAR, 0)
	if not _expect(loaded.in_transit and loaded.good == "circuits" and loaded.amount == NpcFreight.CAPACITY
		and remote.in_transit and remote.good == "ice" and remote.amount == NpcFreight.CAPACITY
		and flight.market.stock(0, "circuits") == source - loaded.amount and flight.market.stock(1, "circuits") == destination
		and flight.market.stock(10, "ice") == remote_source - remote.amount and flight.market.stock(11, "ice") == remote_destination,
		"Departures transfer real stock into the haulers in both the current and remote sectors"):
		return
	_expect(flight.market_quote("circuits", "buy", 1).unit == Economy.price(0, "circuits", "buy") + 1,
		"The same live port quote reflects the shortage created by the departing trader")
	_tick(flight, 25.0)
	var moving := _service(flight, HOME, 0)
	_expect(moving.progress > loaded.progress and moving.progress > 0.25 and moving.progress < 0.75
		and moving.arrival_eta < loaded.arrival_eta and not flight.freight_status(1).is_empty(),
		"Trader service rows report progress and a decreasing arrival estimate during flight")
	_tick(flight, 25.0)
	var unloaded := _service(flight, HOME, 0)
	_expect(flight.docked == 0 and flight.system_id == HOME and not unloaded.in_transit
		and unloaded.last_port == 1 and unloaded.last_delivered == loaded.amount and unloaded.last_good == "circuits"
		and flight.market.stock(1, "circuits") == destination + loaded.amount
		and flight.market.stock(11, "ice") == remote_destination + remote.amount,
		"Both shipments arrive at their real warehouses even though the player stayed docked in the original system")
	_expect(_supplies(flight) == totals, "No commodity is created or lost while the scheduled ships move cargo")


func _test_capacity_guards() -> void:
	var scarce := Flight.new()
	_set_stock(scarce, 0, "circuits", NpcFreight.STOCK_FLOOR + 3)
	_set_stock(scarce, 1, "circuits", Economy.MAX_STOCK - 1)
	_tick(scarce, FIRST_DEPARTURE + 0.25)
	_expect(_service(scarce, HOME, 0).amount == 1 and scarce.market.stock(0, "circuits") == NpcFreight.STOCK_FLOOR + 2,
		"A departing trader loads only the known free capacity at its destination")
	_tick(scarce, FIRST_ARRIVAL - FIRST_DEPARTURE)
	_expect(scarce.market.stock(1, "circuits") == Economy.MAX_STOCK and _service(scarce, HOME, 0).amount == 0,
		"The one-unit shipment fits exactly without overflowing the warehouse")
	var flight := Flight.new()
	_set_stock(flight, 0, "circuits", NpcFreight.STOCK_FLOOR + 3)
	_tick(flight, FIRST_DEPARTURE + 0.25)
	_expect(_service(flight, HOME, 0).amount == 3 and flight.market.stock(0, "circuits") == NpcFreight.STOCK_FLOOR,
		"A trader draws only the surplus above the origin's commodity reserve")
	_set_stock(flight, 1, "circuits", Economy.MAX_STOCK)
	var after_injection := _supplies(flight)
	_tick(flight, FIRST_ARRIVAL - FIRST_DEPARTURE)
	var waiting := _service(flight, HOME, 0)
	_expect(not waiting.in_transit and waiting.amount == 3 and waiting.last_delivered == 0
		and flight.market.stock(1, "circuits") == Economy.MAX_STOCK and _supplies(flight) == after_injection,
		"If the destination fills during travel, the ship retains all undelivered cargo")
	_tick(flight, FIRST_RETURN - FIRST_ARRIVAL)
	var returning := _service(flight, HOME, 0)
	_expect(not returning.in_transit and returning.last_port == 0 and returning.last_delivered == 3 and returning.last_good == "circuits"
		and returning.amount == 0 and flight.market.stock(0, "circuits") == NpcFreight.STOCK_FLOOR + 3
		and _supplies(flight) == after_injection,
		"Retained cargo returns to the open warehouse without duplication or a new incompatible load")


func _test_mid_leg_restart() -> void:
	var flight := Flight.new()
	_tick(flight, FIRST_DEPARTURE + 15.0)
	var persisted := _json(flight.snapshot())
	var resumed := Flight.new()
	if not _expect(persisted.schema == Flight.SAVE_SCHEMA and resumed.restore(persisted)
		and _service(resumed, HOME, 0) == _service(flight, HOME, 0)
		and _service(resumed, HOME, 0).amount > 0 and resumed.market.snapshot() == flight.market.snapshot(),
		"A cold mid-flight restore keeps the actual cargo, phase, timings and market debit"):
		return
	var invalid := persisted.duplicate(true)
	invalid.freight.ships[0].amount = NpcFreight.CAPACITY + 1
	var unchanged := resumed.snapshot()
	_expect(not resumed.restore(invalid) and resumed.snapshot() == unchanged,
		"A persisted hauler above its capacity cannot partially replace a live market or route")
	_tick(flight, 46.0)
	_tick(resumed, 46.0)
	_expect(resumed.market.snapshot() == flight.market.snapshot() and resumed.freight.snapshot() == flight.freight.snapshot()
		and _service(resumed, HOME, 0).last_delivered == NpcFreight.CAPACITY,
		"Once resumed, the same leg unloads only once and the next dock schedule remains deterministic")


func _test_supply_event_projection() -> void:
	var market := Economy.new()
	var freight := NpcFreight.new()
	var origin := Catalog.FRINGE_ARRIVAL_PORT
	var destination := Catalog.FRINGE_SECOND_PORT
	var floor_stock := NpcFreight.STOCK_FLOOR
	market.change_stock(origin, "ore", floor_stock - market.stock(origin, "ore"))
	_expect(is_inf(freight.next_supply_event_time(market, destination, "ore")),
		"Empty freighter trips are skipped when the source has no ore above its trading floor")
	market.change_stock(origin, "ore", 3)
	var start := market.stock(destination, "ore")
	_expect(freight.next_supply_event_time(market, destination, "ore") == FIRST_DEPARTURE
		and is_inf(freight.next_supply_event_time(market, 1, "ore")),
		"Only the terminal with a viable incoming ore lane exposes the actual next pickup")
	freight.advance(market, 0.0, FIRST_DEPARTURE)
	_expect(freight.next_supply_event_time(market, destination, "ore") == FIRST_ARRIVAL
		and market.stock(destination, "ore") == start and market.stock(origin, "ore") == floor_stock,
		"Loaded ore has one exact arrival even after the seller is down to its reserve")
	freight.advance(market, FIRST_DEPARTURE, FIRST_ARRIVAL)
	_expect(is_inf(freight.next_supply_event_time(market, destination, "ore"))
		and market.stock(destination, "ore") == start + 3,
		"After the waiting shipment arrives, other empty legs do not schedule a wake-up")


func _test_rounded_arrival_restart() -> void:
	var flight := Flight.new()
	_tick(flight, 34.0)
	var frontier := flight.expedition.snapshot()
	frontier.projects[0] = {"phase": Expedition.COMPLETE, "sponsor_port": 0, "sponsor": 0,
		"scan_index": Expedition.SURVEY_TOTAL, "build_index": Expedition.BUILD_TOTAL}
	if not _expect(flight.expedition.restore(frontier) and flight.factions.commission(Catalog.HEATHER_SYSTEM, 0, flight.orbit_time)
		and flight.freight.activate_frontier(Catalog.HEATHER_SYSTEM, flight.orbit_time), "Prepare two simultaneous scheduled arrivals"):
		return
	_tick(flight, 78.0 - 1e-14)
	var saved := _json(flight.snapshot())
	# Round to the boundary if the JSON writer happened to retain the final digit.
	saved.orbit_time = 112.0
	var resumed := Flight.new()
	var core_stock := flight.market.stock(3, "medical")
	var frontier_stock := flight.market.stock(Catalog.HEATHER_PORT, "medical")
	if not _expect(flight.orbit_time < 112.0 and saved.freight.ships[1].amount == NpcFreight.CAPACITY
		and saved.freight.ships[6].amount == NpcFreight.CAPACITY and resumed.restore(saved)
		and resumed.freight.snapshot() == flight.freight.snapshot(), "A rounded arrival epoch preserves both pending ledgers on restart"):
		return
	var stale := saved.duplicate(true)
	stale.orbit_time = 112.01
	var before := resumed.snapshot()
	_expect(not resumed.restore(stale) and resumed.snapshot() == before, "A stale arrival step away from the boundary is still rejected atomically")
	_tick(resumed, 0.5)
	var delivered := _json(resumed.snapshot())
	delivered.orbit_time = 112.0 - 1e-12
	_expect(resumed.market.stock(3, "medical") == core_stock + NpcFreight.CAPACITY
		and resumed.market.stock(Catalog.HEATHER_PORT, "medical") == frontier_stock + NpcFreight.CAPACITY
		and resumed.restore(delivered), "Pending arrivals unload, and a backward-rounded clock accepts both completed steps")
	_tick(resumed, 0.5)
	_expect(resumed.market.stock(3, "medical") == core_stock + NpcFreight.CAPACITY
		and resumed.market.stock(Catalog.HEATHER_PORT, "medical") == frontier_stock + NpcFreight.CAPACITY,
		"Neither cargo is delivered twice after reopening the completed boundary")


func _test_interval_and_migration() -> void:
	var bulk := Flight.new()
	var fragmented := Flight.new()
	var warp := Flight.new()
	var initial := _supplies(bulk)
	_tick(bulk, 600.0)
	for _step in range(60):
		_tick(fragmented, 10.0)
	warp.cycle_time_scale()
	warp.cycle_time_scale()
	_tick(warp, 37.5)
	_expect(bulk.market.snapshot() == fragmented.market.snapshot() and bulk.freight.snapshot() == fragmented.freight.snapshot()
		and bulk.market.snapshot() == warp.market.snapshot() and bulk.freight.snapshot() == warp.freight.snapshot()
		and bulk.industrial_export_status() == fragmented.industrial_export_status()
		and bulk.industrial_export_status() == warp.industrial_export_status()
		and bulk.orbit_time == warp.orbit_time and _supplies(bulk) == initial,
		"One 600-second interval, sixty intervals and 16× time produce the same cargo and inventories")
	var historical := Flight.new()
	_set_stock(historical, 0, "circuits", 37)
	var old := _json(historical.snapshot())
	old.schema = 15
	Fixture.remove_ground_ports_from_legacy(old)
	old.ship.erase("mining_laser")
	old.ship.erase("fragment_collector")
	old.ship.erase("hydrogen_scoop")
	old.ship.erase("fuel_pump")
	old.ship.erase("pump_mode")
	old.ship.erase("range_drive")
	old.ship.erase("drive_kind")
	old.ship.erase("autopilot_fitted")
	old.ship.erase("hull_id")
	old.ship.erase("jump_fuel")
	old.mining.cargo.erase("hydrogen")
	old.mining.reserves.resize(Catalog.PRE_GAS_DESTINATION_COUNT)
	for stocks: Dictionary in old.market.values():
		stocks.erase("hydrogen")
	old.orbit_time = 1234.25
	old.elapsed = 1234.25
	old.erase("freight")
	if not _expect(historical.restore(old) and _legacy_market(historical) == old.market
		and historical.orbit_time == 1234.25 and is_equal_approx(_service(historical, HOME, 0).departure_eta, FIRST_DEPARTURE),
		"Migrating an older save preserves its market and schedules new deliveries from the saved epoch"):
		return
	_tick(historical, FIRST_DEPARTURE - 0.25)
	_expect(_legacy_market(historical) == old.market and not _service(historical, HOME, 0).in_transit,
		"Migrated time does not retroactively replay old transactions")
	_tick(historical, 0.5)
	_expect(historical.market.stock(0, "circuits") == 37 - NpcFreight.CAPACITY and _service(historical, HOME, 0).in_transit,
		"The first shipment after migration uses the saved inventory at its new departure time")


func _test_stock_sensitive_prices() -> void:
	var flight := Flight.new()
	var stock := flight.market.stock(0, "ore")
	var base_buy := Economy.price(0, "ore", "buy")
	var base_sell := Economy.price(0, "ore", "sell")
	var quote := flight.market_quote("ore", "buy", 18)
	var expected_buy := 18 * base_buy + 18
	_expect(quote.cost == expected_buy and quote.unit == base_buy and quote.stock == stock,
		"Taking 18 units prices each set of six against the progressively lower inventory")
	flight.credits = expected_buy - 1
	_expect(flight.market_limit("ore", "buy") == 17 and not flight.market_quote("ore", "buy", 18).ok,
		"Maximum affordable quantity uses the sum of changing unit prices")
	var denied := flight.snapshot()
	_expect(not flight.market_trade("ore", "buy", 18) and flight.snapshot() == denied,
		"An order one credit beyond the quote leaves the market and hold untouched")
	flight.credits = expected_buy
	if not _expect(flight.market_trade("ore", "buy", 18) and flight.market.stock(0, "ore") == stock - 18
		and flight.credits == 0 and flight.mining.cargo_amount("ore") == 18,
		"Paying the exact marginal quote transfers all 18 units"):
		return
	var return_quote := flight.market_quote("ore", "sell", 18)
	var expected_sale := 18 * base_sell + 18
	_expect(return_quote.ok and return_quote.cost == expected_sale and expected_buy > expected_sale,
		"Selling the bulk back prices the same stock levels at the lower sell tariff")
	_expect(flight.market_trade("ore", "sell", 18) and flight.credits == expected_sale
		and flight.market.stock(0, "ore") == stock and flight.mining.cargo_amount("ore") == 0,
		"A buy and sell at the same dock cannot create money or stock")
	_set_stock(flight, 0, "ice", 1)
	_set_stock(flight, 0, "ore", Economy.MAX_STOCK)
	_expect(flight.market_quote("ice", "buy", 1).unit == Economy.price(0, "ice", "buy") + 8
		and flight.market_quote("ore", "buy", 1).unit == base_buy - 8,
		"Scarcity premiums and surplus discounts stop at eight credits")


func _test_quick_sale() -> void:
	var flight := Flight.new()
	flight.credits = 1500
	if not _expect(flight.market_trade("ore", "buy", 10) and flight.market_trade("ice", "buy", 4)
		and flight.market_trade("crystal", "buy", 3), "Prepare a mixed hold through actual market transactions"):
		return
	_set_stock(flight, 0, "ore", Economy.MAX_STOCK - 2)
	_set_stock(flight, 0, "crystal", Economy.MAX_STOCK)
	var expected := int(flight.market_quote("ore", "sell", 2).cost) + int(flight.market_quote("ice", "sell", 4).cost)
	var balance := flight.credits
	var unchanged := flight.snapshot()
	_expect(flight.raw_sale_quote() == expected, "The HUD's raw-material quote includes only units that can actually be sold")
	_expect(flight.market_limit("ore", "sell") == 2 and flight.market_limit("crystal", "sell") == 0
		and not flight.market_trade("ore", "sell", 3) and flight.snapshot() == unchanged,
		"The normal sell route rejects units beyond free warehouse space without removing cargo")
	_expect(flight.sell_ore_action() and flight.credits == balance + expected and flight.market.stock(0, "ore") == Economy.MAX_STOCK
		and flight.mining.cargo_amount("ore") == 8 and flight.mining.cargo_amount("ice") == 0
		and flight.mining.cargo_amount("crystal") == 3,
		"Quick sale uses the same prices and keeps goods that the port cannot store")


func _test_lunar_freight_activation() -> void:
	var freight := NpcFreight.new()
	freight.reset(100.0)
	var original := freight.snapshot()
	_expect(original.ships.size() == 8 and original.frontier_epochs == [-1.0, -1.0]
		and not freight.frontier_active(LUNAR_SYSTEM) and freight.status_for(LUNAR_PORT, 0.0).is_empty(),
		"An uncommissioned lunar shuttle allocates neither a ninth saved ship nor a third activation epoch")
	for epoch: float in [-1.0, 99.0, INF, NpcFreight.MAX_EPOCH + 1.0]:
		_expect(not freight.activate_frontier(LUNAR_SYSTEM, epoch) and freight.snapshot() == original,
			"An invalid lunar activation time leaves every historical route untouched")
	_expect(freight.can_activate_frontier(LUNAR_SYSTEM, 100.0) and freight.activate_frontier(LUNAR_SYSTEM, 100.0)
		and not freight.frontier_active(Catalog.HEATHER_SYSTEM) and not freight.frontier_active(Catalog.LIMIT_SYSTEM),
		"The independent lunar route can start without either previous frontier colony")
	var activated := freight.snapshot()
	var row := _lunar_service(freight, 100.0)
	_expect(activated.ships.size() == 9 and activated.ships.slice(0, 8) == original.ships
		and activated.frontier_epochs == [-1.0, -1.0, 100.0] and row.id == LUNAR_SHIP
		and "Снегирь" in str(row.name) and row.origin == 1 and row.destination == LUNAR_PORT
		and row.good == "circuits" and row.amount == 0 and not row.in_transit
		and row.departure_eta == 28.0 and row.arrival_eta == 78.0,
		"Commissioning appends only Snowbird, carrying circuits from Quiet Port on its fresh 28/50-second schedule")
	_expect(not freight.activate_frontier(LUNAR_SYSTEM, 101.0) and freight.snapshot() == activated
		and not freight.can_activate_frontier(Catalog.LIMIT_SYSTEM, 101.0),
		"Repeated lunar activation cannot reset its clock or bypass the old two-colony activation order")
	var cold := NpcFreight.new()
	_expect(cold.restore(_json(original), 100.0, false, false, Callable(), false)
		and cold.snapshot() == original and not cold.frontier_active(LUNAR_SYSTEM),
		"The old eight-ship/two-epoch format remains exact without retroactive lunar shipments")
	_expect(cold.restore(_json(activated), 100.0) and cold.snapshot() == activated,
		"The canonical nine-ship/three-epoch activation restores without requiring old frontier slots")
	var intact := cold.snapshot()
	_expect(not cold.restore(activated, 100.0, false, false, Callable(), false) and cold.snapshot() == intact,
		"An older schema cannot introduce the optional lunar route")
	var malformed: Array[Dictionary] = []
	var bad := activated.duplicate(true); bad.ships.resize(8); malformed.append(bad)
	bad = activated.duplicate(true); bad.frontier_epochs.resize(2); malformed.append(bad)
	bad = activated.duplicate(true); bad.frontier_epochs[2] = -1.0; malformed.append(bad)
	bad = activated.duplicate(true); bad.frontier_epochs[2] = 100.01; malformed.append(bad)
	bad = activated.duplicate(true); bad.ships[8].id = "trader-0-0"; malformed.append(bad)
	bad = activated.duplicate(true); bad.ships[8].amount = 9; malformed.append(bad)
	for payload: Dictionary in malformed:
		_expect(not cold.restore(payload, 100.0) and cold.snapshot() == intact,
			"A malformed optional ship, epoch, capacity or identity cannot replace the active freight ledger")
	freight.reset(200.0)
	_expect(freight.snapshot().ships.size() == 8 and freight.snapshot().frontier_epochs == [-1.0, -1.0]
		and not freight.frontier_active(LUNAR_SYSTEM), "Reset restores the compact historical freight shape")


func _test_lunar_freight_ledger() -> void:
	var fixture := _lunar_freight_fixture()
	var freight: NpcFreight = fixture.freight
	var market: Economy = fixture.market
	var balance := _lunar_freight_totals(market, freight)
	for epoch: float in [127.999, 128.0, 177.999, 178.0, 193.999, 194.0, 243.999, 244.0]:
		freight.advance(market, fixture.epoch, epoch)
		fixture.epoch = epoch
		_expect(_lunar_freight_totals(market, freight) == balance,
			"Departure, travel, arrival and layover conserve both actual commodities at epoch %.3f" % epoch)
		var saved := _json(freight.snapshot())
		var resumed := NpcFreight.new()
		_expect(resumed.restore(saved, epoch) and resumed.snapshot() == freight.snapshot()
			and _lunar_service(resumed, epoch) == _lunar_service(freight, epoch),
			"A save on either side of a precise cargo boundary retains the same schedule and manifest")
		var row := _lunar_service(freight, epoch)
		match epoch:
			127.999:
				_expect(row.amount == 0 and market.stock(1, "circuits") == 30, "Cargo stays in Quiet Port before the first departure")
			128.0:
				_expect(row.amount == 8 and row.good == "circuits" and market.stock(1, "circuits") == 22
					and market.stock(LUNAR_PORT, "circuits") == 10, "The exact departure debits eight real circuit units once")
			178.0:
				_expect(row.amount == 0 and row.last_delivered == 8 and row.last_good == "circuits"
					and row.origin == LUNAR_PORT and row.destination == 1 and row.departure_eta == 16.0
					and market.stock(LUNAR_PORT, "circuits") == 18, "Arrival unloads once at Inney and starts the sixteen-second turnaround")
			194.0:
				_expect(row.amount == 8 and row.good == "optics" and row.origin == LUNAR_PORT
					and market.stock(LUNAR_PORT, "optics") == 22, "The return departure loads distinct optical cargo from Inney")
			244.0:
				_expect(row.amount == 0 and row.last_delivered == 8 and row.last_good == "optics"
					and row.last_port == 1 and market.stock(1, "optics") == 18, "Return arrival credits the real Quiet Port optical warehouse")
	var saved := _json(freight.snapshot())
	var cold := NpcFreight.new()
	if _expect(cold.restore(saved, 244.0), "Restore the delivered lunar cargo boundary"):
		cold.advance(market, 244.0, 244.5)
		_expect(market.stock(1, "optics") == 18 and _lunar_freight_totals(market, cold) == balance,
			"A resumed exact arrival cannot deliver the same cargo twice")


func _test_lunar_freight_partial_unloading() -> void:
	var fixture := _lunar_freight_fixture()
	var freight: NpcFreight = fixture.freight
	var market: Economy = fixture.market
	freight.advance(market, 0.0, 128.0)
	market.change_stock(LUNAR_PORT, "circuits", Economy.MAX_STOCK - 3 - market.stock(LUNAR_PORT, "circuits"))
	var balance := _lunar_freight_totals(market, freight)
	freight.advance(market, 128.0, 178.0)
	var waiting := _lunar_service(freight, 178.0)
	_expect(waiting.amount == 5 and waiting.good == "circuits" and waiting.last_delivered == 3
		and market.stock(LUNAR_PORT, "circuits") == Economy.MAX_STOCK
		and _lunar_freight_totals(market, freight) == balance,
		"A destination filled during transit accepts only three units and leaves five aboard without overflow")
	var cold := NpcFreight.new()
	_expect(cold.restore(_json(freight.snapshot()), 178.0) and _lunar_service(cold, 178.0) == waiting,
		"Partial unloading preserves its exact retained remainder across restart")
	cold.advance(market, 178.0, 194.0)
	_expect(_lunar_service(cold, 194.0).amount == 5 and _lunar_service(cold, 194.0).good == "circuits"
		and market.stock(LUNAR_PORT, "optics") == 30,
		"The returning ship retains undelivered circuits instead of mixing a new optical load")
	cold.advance(market, 194.0, 244.0)
	_expect(_lunar_service(cold, 244.0).amount == 0 and _lunar_service(cold, 244.0).last_delivered == 5
		and market.stock(1, "circuits") == 27 and market.stock(LUNAR_PORT, "circuits") == Economy.MAX_STOCK
		and _lunar_freight_totals(market, cold) == balance,
		"The retained five units return to their origin exactly once with both ledgers conserved")
	fixture = _lunar_freight_fixture(); freight = fixture.freight; market = fixture.market
	market.change_stock(1, "circuits", NpcFreight.STOCK_FLOOR + 3 - market.stock(1, "circuits"))
	market.change_stock(LUNAR_PORT, "circuits", Economy.MAX_STOCK - 1 - market.stock(LUNAR_PORT, "circuits"))
	freight.advance(market, 0.0, 128.0)
	_expect(_lunar_service(freight, 128.0).amount == 1 and market.stock(1, "circuits") == NpcFreight.STOCK_FLOOR + 2,
		"Snowbird respects both the origin's reserve and the destination's last free warehouse unit")
	freight.advance(market, 128.0, 178.0)
	_expect(market.stock(LUNAR_PORT, "circuits") == Economy.MAX_STOCK and _lunar_service(freight, 178.0).amount == 0,
		"A capped destination never overflows on its exact lunar arrival")


func _test_lunar_freight_visual_phases() -> void:
	var fixture := _lunar_freight_fixture()
	var freight: NpcFreight = fixture.freight
	var market: Economy = fixture.market
	var previous := 0.0
	var arrival_position := Vector3.ZERO
	for epoch: float in [134.0, 142.0, 166.0, 172.0, 178.0, 200.0, 208.0, 232.0, 244.0]:
		freight.advance(market, previous, epoch); previous = epoch
		var row := _lunar_service(freight, epoch)
		var phase := "waiting" if epoch in [178.0, 244.0] else ("hyperspace" if epoch in [142.0, 208.0] else ("arrival" if epoch in [166.0, 172.0, 232.0] else "departure"))
		var system := -1 if phase == "hyperspace" else (LUNAR_SYSTEM if epoch in [166.0, 172.0, 178.0, 200.0] else HOME)
		_expect(row.visual_phase == phase and row.system == system and row.slot == 4,
			"Snowbird retains its appended slot and correct physical system during %s at %.0f" % [phase, epoch])
		for local_system: int in [HOME, LUNAR_SYSTEM]:
			var listed := freight.services(local_system, epoch).any(func(service: Dictionary) -> bool: return service.id == LUNAR_SHIP)
			_expect(listed == (local_system == system), "A generated arrival lists the physical ship only in its current endpoint system")
		var sim := _lunar_visual_fixture(freight, market, system if system >= 0 else LUNAR_SYSTEM, epoch)
		var contact := _freight_contact(sim, LUNAR_SHIP)
		_expect(contact.is_empty() == (phase == "hyperspace"), "The world contact follows the same manifest's visible local phase")
		if not contact.is_empty():
			_expect(contact.position.is_finite() and contact.velocity.is_finite() and contact.freight == row
				and not sim._blocked(contact.position), "The visible transport uses a clear physical lane and actual cargo at its current berth")
			if epoch == 166.0: arrival_position = contact.position
			if epoch == 172.0: _expect(contact.position.distance_to(arrival_position) > 50.0, "The incoming transport visibly moves beside the generated Inney station")
		if epoch in [142.0, 172.0, 208.0]:
			var origin := HOME if epoch < 194.0 else LUNAR_SYSTEM
			var destination := LUNAR_SYSTEM if origin == HOME else HOME
			var echoes := freight.hyperspace_windows(destination, epoch).filter(func(echo: Dictionary) -> bool: return str(echo.id).begins_with(LUNAR_SHIP + "-echo-"))
			_expect(echoes.size() == 1 and echoes[0].origin == origin and echoes[0].destination == destination
				and echoes[0].cargo == 8 and echoes[0].kind == ("residual" if epoch == 172.0 else "incoming"),
				"The generated-endpoint hyperspace echo retains real cargo, direction and arrival timing")
			sim.system_id = destination
			var physical_echoes := sim.local_hyperspace_trails().filter(func(echo: Dictionary) -> bool: return str(echo.id).begins_with(LUNAR_SHIP + "-echo-"))
			_expect(physical_echoes.size() == 1 and physical_echoes[0].position.is_finite() and physical_echoes[0].mass > 0.0,
				"The actual flight trace places the loaded interstellar echo near its operational destination")


func _lunar_freight_fixture() -> Dictionary:
	var freight := NpcFreight.new()
	var market := Economy.new()
	var ports := market.snapshot().keys()
	ports.append(str(LUNAR_PORT))
	for key: String in ports:
		for good: String in Economy.GOODS:
			market.change_stock(int(key), good, -market.stock(int(key), good))
	for port: int in [1, LUNAR_PORT]:
		market.change_stock(port, "circuits", 30 if port == 1 else 10)
		market.change_stock(port, "optics", 10 if port == 1 else 30)
	_expect(freight.activate_frontier(LUNAR_SYSTEM, 100.0), "Prepare one independent lunar service with isolated real warehouse inventories")
	return {"freight": freight, "market": market, "epoch": 0.0}


func _lunar_service(freight: NpcFreight, epoch: float) -> Dictionary:
	for row: Dictionary in freight.status_for(LUNAR_PORT, epoch):
		if row.id == LUNAR_SHIP:
			return row
	return {}


func _lunar_freight_totals(market: Economy, freight: NpcFreight) -> Dictionary:
	var totals := {}
	for good: String in ["circuits", "optics"]:
		totals[good] = market.stock(1, good) + market.stock(LUNAR_PORT, good)
	for ship: Dictionary in freight.snapshot().ships:
		if int(ship.amount) > 0 and totals.has(ship.good): totals[ship.good] += int(ship.amount)
	return totals


func _lunar_visual_fixture(freight: NpcFreight, market: Economy, system: int, epoch: float) -> Flight:
	var sim := Flight.new()
	sim.scan_galaxy()
	_expect(sim.expedition.lunar.restore({"lots": 2, "commissioned_at": 100.0}, epoch)
		and sim.factions.commission(LUNAR_SYSTEM, 0, 100.0), "Stage the commissioned station for isolated freight rendering checks")
	sim.freight = freight
	sim.market = market
	sim.orbit_time = epoch
	sim.system_id = system
	sim.docked = -1
	sim.target = Catalog.star_for(system)
	return sim


func _test_market_touch() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := OrbitRelay.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var flight := Flight.new()
	game.flight = flight
	flight.credits = int(flight.market_quote("ore", "buy", 18).cost) - 1
	var balance := flight.credits
	var payment: int = flight.market_quote("ore", "buy", 17).cost
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["market"], "Open the actual exchange by touch")
	await process_frame
	_tap(viewport, game._market._buy_max_button, "Use the maximum-purchase touch control")
	await process_frame
	_expect(game._market._quantity == 17, "The maximum purchase button selects the largest affordable marginal quote")
	_tap(viewport, game._market._buy_button, "Complete the quantity chosen by the maximum button")
	await process_frame
	_expect(flight.mining.cargo_amount("ore") == 17 and flight.credits == balance - payment,
		"The touch transaction debits the sum shown for the affordable lot")
	_set_stock(flight, 0, "ore", Economy.MAX_STOCK - 1)
	game._market.refresh()
	await process_frame
	_tap(viewport, game._market._sell_max_button, "Select the maximum sale with only one free warehouse slot")
	await process_frame
	_expect(game._market._quantity == 1, "The maximum sale control limits the quantity to existing warehouse space")
	_tap(viewport, game._market._sell_button, "Sell the single unit that fits")
	await process_frame
	_expect(flight.mining.cargo_amount("ore") == 16 and flight.market.stock(0, "ore") == Economy.MAX_STOCK
		and game._market._sell_max_button.disabled, "The touch sale keeps all remaining cargo as the warehouse fills")
	_tick(flight, FIRST_DEPARTURE + 17.0)
	_tap(viewport, game._market._freight_tab, "Open the actual NPC supply page by touch")
	await process_frame
	var route := _service(flight, HOME, 0)
	if _expect(game._market._freight_page.is_visible_in_tree() and not game._market._freight_rows.is_empty(),
		"The current dock's supply page renders its progressing service"):
		var row: Dictionary = game._market._freight_rows[0]
		_expect(Economy.good_name("circuits") in row.cargo.text and str(route.amount) in row.cargo.text
			and row.progress.visible and absf(row.progress.value - float(route.progress)) <= maxf(row.progress.step * 0.51, 0.001)
			and "Прибытие" in row.eta.text,
			"The freight card reads real cargo, progress and arrival time from the simulation")
	viewport.queue_free()
	await process_frame


func _test_planetary_freight() -> void:
	var flight := Flight.new()
	var system := -1
	for candidate: int in Catalog.generated_systems_near(HOME, Catalog.GENERATED_SCAN_RANGE, true):
		var reachable := 2 * flight.jump_tariff(HOME, candidate) <= flight.ship.active_jump_fuel()
		if reachable and Catalog.is_extended_system(candidate) and Catalog.freight_pair(candidate).size() == 2:
			system = candidate
			break
	if not _expect(system >= 0, "One of the nearby published systems has a paired orbital and planetary berth"):
		return
	var ports := Catalog.ports_for(system)
	var orbital: int = ports[0]
	var ground: int = ports[1]
	if not _expect(Catalog.is_streamed_port(orbital) and Catalog.is_streamed_surface_port(ground)
		and flight.scan_galaxy() and not flight.freight.planetary_active(system)
		and flight.freight_status(orbital).is_empty(),
		"Discovering a sector from afar does not begin its physical trading route"):
		return
	if not _expect(Fixture.depart(flight) and _paid_freight_jump(flight, system, 0),
		"An ordinary paid jump reaches the system whose cargo route is about to start"):
		return
	var pending := _planetary_row(flight, system)
	if not _expect(flight.freight.planetary_active(system) and pending.get("id") == "planetary-freighter-%d" % system
		and pending.origin == orbital and pending.destination == ground and not pending.in_transit
		and not pending.interstellar and pending.amount == 0 and flight.freight_status(orbital).has(pending)
		and flight.freight_status(ground).has(pending),
		"Arrival registers one empty local shuttle with the same manifest at both endpoints"):
		return
	var before_routes := flight.freight.snapshot()
	_expect(flight.freight.activate_planetary(system, flight.orbit_time) and flight.freight.snapshot() == before_routes,
		"Revisiting the same system cannot start a second route or reset its departure")
	var historical := _json(flight.snapshot())
	historical.schema = 62
	historical.freight.erase("planetary")
	var migrated := Flight.new()
	_expect(migrated.restore(historical) and migrated.system_id == system
		and migrated.freight.planetary_active(system) and _planetary_row(migrated, system).get("amount", -1) == 0
		and migrated.market.snapshot() == flight.market.snapshot(),
		"A schema 62 save in the inhabited system starts prospectively without inventing old shipments")

	var outbound := _planetary_transition(flight, system, false)
	if outbound.is_empty():
		return
	_tick(flight, float(outbound.arrival_eta) * 0.40)
	var moving := _planetary_row(flight, system)
	var contact := _freight_contact(flight, str(moving.id))
	if not _expect(moving.in_transit and moving.progress > 0.15 and moving.progress < 0.85
		and moving.arrival_eta < outbound.arrival_eta and not contact.is_empty()
		and contact.freight == moving and contact.role == "trader" and contact.position.is_finite()
		and not flight._blocked(contact.position),
		"The same loaded transport is a moving, clear in-world contact with live cargo and arrival progress"):
		return
	var persisted := _json(flight.snapshot())
	var resumed := Flight.new()
	if not _expect(persisted.freight.planetary.has(str(system)) and resumed.restore(persisted)
		and _planetary_row(resumed, system) == moving and resumed.market.snapshot() == flight.market.snapshot(),
		"Mid-leg cold load retains location, active cargo, its prior debit and the same timed job"):
		return
	_test_planetary_radio(persisted, contact, moving)
	var invalid := persisted.duplicate(true)
	invalid.freight.planetary[str(system)].ship.amount = NpcFreight.CAPACITY + 1
	var intact := resumed.snapshot()
	_expect(not resumed.restore(invalid) and resumed.snapshot() == intact,
		"An oversized forged planetary manifest cannot replace the live warehouse ledger")
	var arrived := _planetary_transition(flight, system, true)
	var cold_arrival := _planetary_transition(resumed, system, true)
	if not _expect(not arrived.is_empty() and arrived == cold_arrival
		and resumed.market.snapshot() == flight.market.snapshot() and resumed.freight.snapshot() == flight.freight.snapshot(),
		"Reloaded and uninterrupted flights both unload exactly once at the surface market"):
		return
	var inbound := _planetary_transition(resumed, system, false)
	if not _expect(not inbound.is_empty() and inbound.origin == ground and inbound.destination == orbital
		and inbound.good != outbound.good and inbound.id == outbound.id,
		"The same physical shuttle loads a distinct standard commodity from the surface for the return leg"):
		return
	if _planetary_transition(resumed, system, true).is_empty():
		return
	await _test_planetary_exchange(resumed, system, orbital, ground)
	_test_remote_planetary_freight(resumed, system)


func _planetary_transition(flight: Flight, system: int, unloading: bool) -> Dictionary:
	var phase := _planetary_row(flight, system)
	if not _expect(not phase.is_empty() and phase.in_transit == unloading,
		"The shuttle has the expected phase before a scheduled warehouse movement"):
		return {}
	var eta := float(phase.arrival_eta if unloading else phase.departure_eta)
	if eta > 0.08:
		_tick(flight, eta - 0.08)
	var previous := _planetary_row(flight, system)
	var origin: int = previous.origin
	var destination: int = previous.destination
	var good: String = previous.good
	var source := flight.market.stock(origin, good)
	var sink := flight.market.stock(destination, good)
	var supply_tick := floori(flight.orbit_time / Economy.SUPPLY_INTERVAL)
	_tick(flight, float(previous.arrival_eta if unloading else previous.departure_eta) + 0.03)
	var next := _planetary_row(flight, system)
	if not _expect(floori(flight.orbit_time / Economy.SUPPLY_INTERVAL) == supply_tick and not next.is_empty()
		and next.in_transit != unloading and next.id == previous.id,
		"Isolate one real cargo event from independent market replenishment"):
		return {}
	if unloading:
		if not _expect(next.origin == destination and next.destination == origin and next.last_good == good
			and next.last_port == destination and next.last_delivered == previous.amount and next.amount == 0
			and flight.market.stock(origin, good) == source and flight.market.stock(destination, good) == sink + int(previous.amount),
			"Exactly the loaded commodity reaches the destination, without a second source debit"):
			return {}
	elif not _expect(next.origin == origin and next.destination == destination and next.good == good
		and next.amount > 0 and source - int(next.amount) == flight.market.stock(origin, good)
		and sink == flight.market.stock(destination, good),
		"Each actual departure loads from its origin inventory while the destination waits"):
		return {}
	return next


func _test_planetary_radio(checkpoint: Dictionary, contact: Dictionary, route: Dictionary) -> void:
	var observer := Flight.new()
	if not _expect(observer.restore(checkpoint), "Prepare a second observer for the live radio channel"):
		return
	observer.position = contact.position + Vector3.UP * 40.0
	observer.velocity = contact.velocity
	var port: int = route.destination
	_expect(observer.comms_action("report", str(contact.id)) and observer.target_name(port) in observer.status_message
		and Economy.good_name(str(route.good)) in observer.status_message and str(route.amount) in observer.status_message
		and observer.comms_action("route", str(contact.id)) and observer.target == port,
		"The freighter's radio replies with actual cargo and sets its real destination")


func _test_planetary_exchange(flight: Flight, system: int, orbital: int, ground: int) -> void:
	if not _expect(flight.select_target(orbital), "Select the real orbital berth serving the planetary freight shuttle"):
		return
	flight.set_autopilot(true)
	if not _expect(_advance_freight_flight(flight, func() -> bool: return flight.docked == orbital, 165.0),
		"Dock physically at an endpoint to open its actual exchange"):
		return
	var service := _planetary_row(flight, system)
	var duration := float(service.arrival_eta) * 0.4
	_tick(flight, duration)
	service = _planetary_row(flight, system)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var scene := OrbitRelay.instantiate()
	viewport.add_child(scene)
	scene.set_process(false)
	scene.set_physics_process(false)
	scene.flight = flight
	scene._update_display(0.0)
	await process_frame
	_tap(viewport, scene._hud._actions["market"], "Open the real orbital station's exchange")
	await process_frame
	_tap(viewport, scene._market._freight_tab, "Read the planetary route on the exchange's supply page")
	await process_frame
	var displayed := false
	for row: Dictionary in scene._market._freight_rows:
		var endpoints: bool = flight.target_name(orbital) in row.route.text and flight.target_name(ground) in row.route.text
		if row.panel.is_visible_in_tree() and endpoints:
			var progress_visible: bool = row.progress.visible == bool(service.in_transit)
			var progress_matches := absf(row.progress.value - float(service.progress)) <= maxf(row.progress.step * 0.51, 0.001)
			displayed = progress_visible and progress_matches
	_expect(displayed, "The exchange card names both actual routes and shows the same activity and progress as the shuttle")
	viewport.queue_free()
	await process_frame


func _test_remote_planetary_freight(flight: Flight, system: int) -> void:
	if not _expect(Fixture.depart(flight) and _paid_freight_jump(flight, HOME, Catalog.star_for(system)),
		"Leave the tested system through an ordinary jump after docking"):
		return
	var service := _planetary_row(flight, system)
	if not _expect(flight.system_id == HOME and not service.is_empty()
		and flight.freight.planetary_active(system) and _freight_contact(flight, str(service.id)).is_empty(),
		"The known planetary freight ledger survives leaving its system while its contact is local to its own sky"):
		return
	var resume := _json(flight.snapshot())
	var eta := float(service.arrival_eta if service.in_transit else service.departure_eta)
	_tick(flight, eta + 0.15)
	var after := _planetary_row(flight, system)
	_expect(not after.is_empty() and after.in_transit != service.in_transit
		and flight.freight.snapshot().planetary[str(system)].ship.step == int(resume.freight.planetary[str(system)].ship.step) + 1,
		"The remote shuttle continues through a physical event while the pilot is in Home")


func _planetary_row(flight: Flight, system: int) -> Dictionary:
	for row: Dictionary in flight.freight.services(system, flight.orbit_time):
		if row.get("planetary", false):
			return row
	return {}


func _freight_contact(flight: Flight, id: String) -> Dictionary:
	for contact: Dictionary in flight.traffic_contacts():
		if contact.id == id:
			return contact
	return {}


func _paid_freight_jump(flight: Flight, destination: int, reference: int) -> bool:
	if not flight.plan_jump(destination):
		return false
	var outward := flight.target_position(reference).direction_to(flight.position)
	flight.yaw = atan2(-outward.x, -outward.z)
	flight.pitch = asin(outward.y)
	flight.change_throttle(0.18)
	if not _advance_freight_flight(flight, func() -> bool: return flight.jump_status(destination).ok, 24.0):
		return false
	var reserve := flight.ship.active_jump_fuel()
	var fare := flight.jump_tariff(flight.system_id, destination)
	if not flight.start_jump() or not _advance_freight_flight(flight, func() -> bool: return flight.system_id == destination, 8.0):
		return false
	flight.change_throttle(-1.0)
	return is_equal_approx(flight.ship.active_jump_fuel(), reserve - fare)


func _advance_freight_flight(flight: Flight, complete: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / Fixture.STEP)):
		if complete.call():
			return true
		_tick(flight, Fixture.STEP)
	return complete.call()


func _set_stock(flight: Flight, port: int, good: String, amount: int) -> void:
	flight.market.change_stock(port, good, amount - flight.market.stock(port, good))


func _service(flight: Flight, system: int, slot: int) -> Dictionary:
	for route: Dictionary in flight.freight.services(system, flight.orbit_time):
		if route.slot == slot:
			return route
	return {}


func _supplies(flight: Flight) -> Dictionary:
	var totals := {}
	for good: String in Economy.LEGACY_GOODS:
		totals[good] = 0
	for inventory: Dictionary in flight.market.snapshot().values():
		for good: String in Economy.LEGACY_GOODS:
			totals[good] += inventory[good]
	for system in range(Catalog.CORE_SYSTEM_COUNT):
		for route: Dictionary in flight.freight.services(system, flight.orbit_time):
			if route.amount > 0:
				totals[route.good] += route.amount
	# Include ore in the carrier and at Velar, then back out completed recipes.
	var industry := flight.interstate_industry_status()
	var carrier: Dictionary = industry.get("npc", {})
	var batches := floori(float(industry.produced) / Industry.OUTPUT_PER_BATCH)
	totals.ore += int(carrier.get("loaded", 0)) + int(industry.ore) + batches * Industry.ORE_PER_BATCH
	totals.circuits += int(flight.industrial_export_status().loaded) - int(industry.produced)
	return totals


func _json(value: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(value, "", true, true)) as Dictionary


func _tick(flight: Flight, seconds: float) -> void:
	flight.update(seconds, Vector2.ZERO, 0.0, false, false)


func _tap(viewport: SubViewport, button: Button, description: String) -> void:
	if not _expect(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled, description):
		return
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 9
		event.position = button.get_global_rect().get_center()
		event.pressed = pressed
		viewport.push_input(event, true)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition


func _legacy_market(flight: Flight) -> Dictionary:
	var stocks := _json(flight.market.snapshot())
	stocks.erase(str(Catalog.GROUND_PAD))
	stocks.erase(str(Catalog.GROUND_HANGAR))
	for inventory: Dictionary in stocks.values():
		inventory.erase("hydrogen")
		for good: String in Economy.NEW_GOODS:
			inventory.erase(good)
	return stocks

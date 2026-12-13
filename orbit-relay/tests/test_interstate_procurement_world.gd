extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Procurement := preload("res://scripts/interstate_procurement.gd")
const QUIET_PORT := 1
const FRINGE_PORT := Catalog.FRINGE_SECOND_PORT
const FACTORY_PORT := Flight.INDUSTRY_DESTINATION
const LOT := Flight.INDUSTRY_LOT
const NET := Flight.INDUSTRY_GROSS - Flight.INDUSTRY_DUTY
const EPSILON := 0.125

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_remote_arrival_and_reload()
	_test_stock_wake()
	_test_stock_and_capacity_reservations()
	_test_finite_treasury()
	_test_alternate_offices()
	_test_previous_industrial_voyage()
	for message: String in _failures:
		printerr(message)
	print("Interstate procurement world: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_remote_arrival_and_reload() -> void:
	var pilot := Flight.new()
	pilot.credits = 125
	var departure := float(_npc(pilot).next_at)
	var initial_treasury := _treasury(pilot)
	var opening_cash := pilot.credits
	if not _expect(is_equal_approx(departure, Procurement.FIRST_DEPARTURE) and _npc(pilot).loaded == 0
		and not pilot.interstate_industry_status().active, "New voyages start with a scheduled carrier and an idle factory"):
		return
	_advance_to(pilot, departure - EPSILON)
	var quiet_ore := pilot.market.stock(QUIET_PORT, "ore")
	var fringe_ore := pilot.market.stock(FRINGE_PORT, "ore")
	_expect(_npc(pilot).loaded == 0 and _npc(pilot).spent == 0 and _treasury(pilot) == initial_treasury,
		"The carrier cannot charge the treasury or buy stock before its departure")
	_advance_to(pilot, departure + EPSILON)
	var loaded := _npc(pilot)
	if not _expect(loaded.phase == "in_transit" and loaded.loaded == LOT and loaded.source in [QUIET_PORT, FRINGE_PORT]
		and is_equal_approx(float(loaded.next_at), departure + Procurement.TRANSIT_SECONDS)
		and pilot.market.stock(QUIET_PORT, "ore") == quiet_ore - (LOT if loaded.source == QUIET_PORT else 0)
		and pilot.market.stock(FRINGE_PORT, "ore") == fringe_ore - (LOT if loaded.source == FRINGE_PORT else 0)
		and int(loaded.spent) > 0 and _treasury(pilot) == initial_treasury
		and pilot.interstate_industry_status().ore == 0 and pilot.interstate_industry_status().active,
		"At departure a real purchase moves one lot to the carrier while the treasury and destination inventory wait"):
		return
	var midflight := _json(pilot.snapshot())
	var resumed := Flight.new()
	if not _expect(resumed.restore(midflight) and _npc(resumed) == loaded
		and resumed.market.snapshot() == pilot.market.snapshot(), "A reload in transit keeps the actual cargo and market purchase"):
		return
	var tracking := Flight.new()
	_expect(tracking.restore(midflight) and _dock(tracking, int(loaded.source)) and tracking.traffic_contacts().any(
		func(row: Dictionary) -> bool:
			return row.id == Flight.INDUSTRY_CARRIER_ID and row.freight.amount == LOT and row.freight.visual_phase == "departure"),
		"The real loaded carrier appears in the source system contact list after reload")
	var arrival := float(loaded.next_at)
	_advance_to(resumed, arrival - EPSILON)
	_expect(_npc(resumed).loaded == LOT and resumed.interstate_industry_status().ore == 0 and _treasury(resumed) == initial_treasury,
		"The cargo is still aboard and unpaid just before its due arrival")
	_advance_to(resumed, arrival + EPSILON)
	_advance_to(pilot, arrival + EPSILON)
	var delivered := _npc(resumed)
	var treasury := _treasury(resumed)
	if not _expect(delivered.loaded == 0 and delivered.completed == 1 and delivered.last_source == loaded.source
		and delivered.received == NET and delivered.balance == loaded.balance + NET and resumed.docked == 0
		and resumed.credits == opening_cash and resumed.interstate_industry_status().ore == LOT
		and treasury.balance == initial_treasury.balance - NET and treasury.payouts == Flight.INDUSTRY_GROSS
		and treasury.tariffs == Flight.INDUSTRY_DUTY and _npc(pilot) == delivered,
		"Remote arrival settles one duty and carrier receipt without paying the docked pilot"):
		return
	var round_trip := _json(resumed.snapshot())
	var paid := Flight.new()
	if not _expect(paid.restore(round_trip) and _npc(paid).completed == 1 and _treasury(paid) == treasury,
		"A saved receipt and its delivered lot reconcile after cold restore"):
		return
	var forged := round_trip.duplicate(true)
	forged.interstate_industry.ore_received += 2
	var unchanged := paid.snapshot()
	_expect(not paid.restore(forged) and paid.snapshot() == unchanged,
		"An otherwise plausible factory ledger cannot claim unshipped ore and corrupt a live voyage")
	var factory := paid.interstate_industry_status()
	_advance_to(paid, float(factory.next_at) - EPSILON)
	var unprocessed := paid.interstate_industry_status()
	_advance_to(paid, float(factory.next_at) + EPSILON)
	var processed := paid.interstate_industry_status()
	_expect(processed.produced == 2 and processed.ore == unprocessed.ore - 2
		and processed.power == unprocessed.power - 1 and processed.circuits == unprocessed.circuits + 2
		and _npc(paid).completed == 1 and _treasury(paid) == treasury and paid.credits == opening_cash,
		"Delivered ore becomes market chips at the normal due time and never pays twice")
	var finish := arrival + Procurement.COOLDOWN_SECONDS + Procurement.TRANSIT_SECONDS + 4.0
	_advance_to(pilot, finish)
	while resumed.orbit_time < finish:
		_advance_to(resumed, minf(finish, resumed.orbit_time + 2.0))
	_expect(_npc(pilot) == _npc(resumed) and _treasury(pilot) == _treasury(resumed)
		and pilot.market.snapshot() == resumed.market.snapshot()
		and pilot.interstate_industry_status().produced == resumed.interstate_industry_status().produced,
		"One long calendar step and many short ones settle identical freight and production")


func _test_stock_wake() -> void:
	var pilot := Flight.new()
	if not _expect(_set_stock(pilot, QUIET_PORT, "ore", Procurement.STOCK_FLOOR)
		and _set_stock(pilot, FRINGE_PORT, "ore", Procurement.STOCK_FLOOR)
		and _set_stock(pilot, Catalog.FRINGE_ARRIVAL_PORT, "ore", Procurement.STOCK_FLOOR),
		"Leave only protected reserves at the two suppliers and Свод's local feeder port"):
		return
	_advance_to(pilot, float(_npc(pilot).next_at) + EPSILON)
	if not _expect(_npc(pilot).phase == "waiting_stock" and _npc(pilot).loaded == 0 and _npc(pilot).spent == 0,
		"A sold-out carrier waits without charging anybody or loading from the protected stock"):
		return
	var sleeping := _json(pilot.snapshot())
	var local_supply := Flight.new()
	if _expect(local_supply.restore(sleeping)
		and _set_stock(local_supply, Catalog.FRINGE_ARRIVAL_PORT, "ore", Procurement.STOCK_FLOOR + LOT),
		"Restore the sleeping carrier with ore available to the existing local feeder route"):
		_advance_to(local_supply, local_supply.orbit_time + 200.0)
		_expect(_npc(local_supply).completed == 1 and _npc(local_supply).last_source == FRINGE_PORT
			and local_supply.market.stock(FRINGE_PORT, "ore") == Procurement.STOCK_FLOOR,
			"A local NPC delivery into Свод wakes the interstate buyer on the same world clock")
	_test_captain_stock_wake(sleeping)
	if not _expect(_dock(pilot, QUIET_PORT) and pilot.mining.insert_cargo("ore", LOT),
		"The pilot can replenish the actual supplier warehouse through its market"):
		return
	var quote := pilot.market_quote("ore", "sell", LOT)
	if not _expect(quote.ok and pilot.market_trade("ore", "sell", LOT), "Complete an ordinary sale rather than subsidizing an invisible shipment"):
		return
	_advance_to(pilot, pilot.orbit_time + EPSILON)
	_expect(_npc(pilot).phase == "in_transit" and _npc(pilot).source == QUIET_PORT and _npc(pilot).loaded == LOT
		and pilot.market.stock(QUIET_PORT, "ore") == Procurement.STOCK_FLOOR and pilot.credits == quote.cost,
		"Selling enough ore wakes procurement with a real transfer and pays the pilot only the market quote")


func _test_captain_stock_wake(sleeping: Dictionary) -> void:
	var pilot := Flight.new()
	if not _expect(pilot.restore(sleeping), "Restore an independent captain's voyage while the interstate carrier is asleep"):
		return
	pilot.credits = 12000
	if not _expect(pilot.shipyard_action("catalog_purchase", "outline"), "Buy a second hull and keep the first for a local ore voyage"):
		return
	var slot := str(pilot.player_transport_status().ships[0].id)
	var quote := pilot.player_transport_quote(slot, QUIET_PORT, "ore", LOT)
	if not _expect(quote.allowed and pilot.player_transport_dispatch(slot, QUIET_PORT, "ore", LOT),
		"Book the player's captain to sell ore into Тихий порт through the normal transport module"):
		return
	var cash := pilot.credits
	_advance_to(pilot, float(quote.arrival_at) + EPSILON)
	var receipt: Dictionary = pilot.player_transport_status().orders[0]
	_expect(receipt.revenue > 0 and pilot.credits == cash + int(receipt.revenue)
		and _npc(pilot).phase == "in_transit" and _npc(pilot).source == QUIET_PORT and _npc(pilot).loaded == LOT
		and pilot.market.stock(QUIET_PORT, "ore") == Procurement.STOCK_FLOOR,
		"The captain's sale funds the pilot once and directly wakes the independent buyer")


func _test_stock_and_capacity_reservations() -> void:
	var pilot := Flight.new()
	var cash := 620
	pilot.credits = cash
	if not _expect(pilot.interstate_industry_action("accept") and _set_stock(pilot, QUIET_PORT, "ore", Procurement.STOCK_FLOOR)
		and _set_stock(pilot, Catalog.FRINGE_ARRIVAL_PORT, "ore", Procurement.STOCK_FLOOR)
		and _set_stock(pilot, FRINGE_PORT, "ore", Economy.MAX_STOCK)
		and _set_stock(pilot, FACTORY_PORT, "circuits", Economy.MAX_STOCK),
		"Reserve the player's lot, deplete the usual supplier and block the finished goods market"):
		return
	var first := float(_npc(pilot).next_at)
	var fringe_stock := pilot.market.stock(FRINGE_PORT, "ore")
	_advance_to(pilot, first + EPSILON)
	var outbound := _npc(pilot)
	if not _expect(outbound.loaded == LOT and outbound.source == FRINGE_PORT
		and pilot.market.stock(QUIET_PORT, "ore") == Procurement.STOCK_FLOOR
		and pilot.market.stock(FRINGE_PORT, "ore") == fringe_stock - LOT,
		"The carrier buys an actual lot from Свод when Тихий порт has only its reserve stock"):
		return
	_advance_to(pilot, float(outbound.next_at) + EPSILON)
	var second := float(_npc(pilot).next_at)
	_advance_to(pilot, second + Procurement.TRANSIT_SECONDS + EPSILON)
	var twice := _npc(pilot)
	if not _expect(twice.completed == 2 and pilot.interstate_industry_status().ore == 2 * LOT,
		"Two NPC deliveries fill the unreserved factory space while the product market remains full"):
		return
	var last_visit := float(twice.next_at) + EPSILON
	var fringe_before := pilot.market.stock(FRINGE_PORT, "ore")
	var treasury_before := _treasury(pilot)
	_advance_to(pilot, last_visit)
	var waiting := _npc(pilot)
	_expect(waiting.phase == "waiting_capacity" and waiting.loaded == 0 and waiting.completed == 2
		and pilot.market.stock(FRINGE_PORT, "ore") == fringe_before and _treasury(pilot) == treasury_before,
		"The NPC waits instead of buying ore that would consume the player's reserved warehouse space")
	if not _expect(_dock(pilot, FACTORY_PORT) and pilot.mining.insert_cargo("ore", LOT)
		and pilot.interstate_industry_status().can_deliver and pilot.interstate_industry_action("deliver"),
		"The accepted delivery still fits at the real destination after NPC traffic has filled the rest"):
		return
	_expect(pilot.interstate_industry_status().ore == 3 * LOT and _npc(pilot).completed == 2
		and pilot.credits == cash + NET and _treasury(pilot).payouts == 3 * Flight.INDUSTRY_GROSS
		and _treasury(pilot).tariffs == 3 * Flight.INDUSTRY_DUTY,
		"The shared ledger counts three physical lots while only one payout enters the pilot wallet")
	var reopened := Flight.new()
	_expect(reopened.restore(_json(pilot.snapshot())) and reopened.interstate_industry_status().ore == 3 * LOT
		and _npc(reopened).completed == 2 and not reopened.interstate_industry_action("deliver"),
		"Combined player and NPC receipts restore cleanly with no duplicate payment")


func _test_finite_treasury() -> void:
	var pilot := Flight.new()
	var opening := int(_treasury(pilot).balance)
	var funded_lots := 1 + floori(float(opening - Flight.INDUSTRY_GROSS) / NET)
	if not _expect(_set_stock(pilot, QUIET_PORT, "ore", Economy.MAX_STOCK)
		and _set_stock(pilot, FRINGE_PORT, "ore", Economy.MAX_STOCK)
		and _set_stock(pilot, FACTORY_PORT, "power_cells", Economy.MAX_STOCK)
		and _set_stock(pilot, FACTORY_PORT, "circuits", 0),
		"Leave raw materials and output capacity available to isolate the treasury limit"):
		return
	var exhausted_at := Procurement.FIRST_DEPARTURE + (funded_lots + 1) * (Procurement.TRANSIT_SECONDS + Procurement.COOLDOWN_SECONDS)
	_advance_to(pilot, exhausted_at)
	var hauling := _npc(pilot)
	var treasury := _treasury(pilot)
	_expect(hauling.phase in ["closed", "waiting_budget"] and hauling.loaded == 0 and hauling.completed == funded_lots
		and treasury.balance == opening - funded_lots * NET and treasury.balance < Flight.INDUSTRY_GROSS
		and treasury.payouts == funded_lots * Flight.INDUSTRY_GROSS and treasury.tariffs == funded_lots * Flight.INDUSTRY_DUTY
		and not pilot.interstate_industry_status().can_accept and pilot.credits == 0,
		"A depleted treasury stops both dispatch and new player orders at the exact funded lot count")
	var later := Flight.new()
	if not _expect(later.restore(_json(pilot.snapshot())), "An exhausted carrier and treasury can be restored"):
		return
	_advance_to(later, 3599.0)
	_expect(_npc(later).completed == funded_lots and _treasury(later) == treasury and later.credits == 0,
		"An idle carrier cannot mint a new budget or replay a receipt before economic settlement")
	_advance_to(later, exhausted_at + 10000.0)
	var funded := _treasury(later)
	_expect(_npc(later).completed > funded_lots and funded.industrial_income > 0 and later.credits == 0
		and funded.balance == opening + funded.industrial_income + funded.customs_income + funded.tariffs - funded.payouts
		and funded.payouts == _npc(later).completed * Flight.INDUSTRY_GROSS,
		"Paid sales reopen the exhausted route and only newly delivered ore earns a settlement")


func _test_alternate_offices() -> void:
	for origin: int in [QUIET_PORT, FRINGE_PORT]:
		var pilot := Flight.new()
		if not _expect(_dock(pilot, origin) and pilot.interstate_industry_status().source == origin
			and pilot.interstate_industry_status().can_accept and pilot.interstate_industry_action("accept"),
			"The alternate station %d publishes and accepts its own origin quote" % origin):
			continue
		if not _expect(_dock(pilot, 0), "Open the original office after signing at station %d" % origin):
			continue
		var resumed := Flight.new()
		_expect(resumed.restore(_json(pilot.snapshot())) and resumed.interstate_industry_status().source == origin
			and resumed.interstate_industry_status().phase == "in_transit" and not resumed.interstate_industry_action("accept")
			and resumed.interstate_industry_action("route") and resumed.jump_target == Catalog.VELAR_SYSTEM,
			"The accepted origin %d survives a different dock and directs the same shipment to Velar" % origin)


func _test_previous_industrial_voyage() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, 100.0)
	if not _expect(pilot.service_action("bank_borrow") and pilot.interstate_industry_action("accept")
		and _dock(pilot, FACTORY_PORT) and pilot.mining.insert_cargo("ore", LOT) and pilot.interstate_industry_action("deliver"),
		"Prepare a paid old-style supply order with an active bank loan"):
		return
	var old := _json(pilot.snapshot())
	old.schema = 82
	old.erase("interstate_procurement")
	old.industry_order = {"id": old.industry_order.id, "settled": old.industry_order.settled}
	var migrated := Flight.new()
	_expect(migrated.restore(old) and migrated.snapshot().schema == Flight.SAVE_SCHEMA and migrated.credits == pilot.credits
		and migrated.state_finance_status().remaining == pilot.state_finance_status().remaining
		and _treasury(migrated) == _treasury(pilot) and _npc(migrated).completed == 0 and _npc(migrated).loaded == 0
		and is_equal_approx(float(_npc(migrated).next_at), migrated.orbit_time + Procurement.FIRST_DEPARTURE)
		and migrated.interstate_industry_status().ore == LOT and not migrated.interstate_industry_action("deliver"),
		"Schema 82 upgrades without replaying a paid contract or inventing earlier NPC traffic")


static func _treasury(pilot: Flight) -> Dictionary:
	return pilot.state_finance_status().treasuries[Flight.INDUSTRY_AUTHORITY]


static func _npc(pilot: Flight) -> Dictionary:
	return pilot.interstate_industry_status().get("npc", {})


static func _advance_to(pilot: Flight, target_time: float) -> void:
	pilot._advance_world_calendar(maxf(0.0, target_time - pilot.orbit_time))


static func _set_stock(pilot: Flight, port: int, good: String, units: int) -> bool:
	return pilot.market.change_stock(port, good, units - pilot.market.stock(port, good))


static func _dock(pilot: Flight, port: int) -> bool:
	if pilot.docked >= 0 and not Fixture.launch(pilot):
		return false
	pilot.system_id = Catalog.system_of_site(port)
	pilot.target = port
	pilot._dock()
	return pilot.docked == port and pilot.station_services_available()


static func _json(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

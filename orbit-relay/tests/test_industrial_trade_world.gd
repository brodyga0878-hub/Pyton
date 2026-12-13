extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Industry := preload("res://scripts/interstate_industry.gd")
const Power := preload("res://scripts/industrial_power_supply.gd")
const Procurement := preload("res://scripts/interstate_procurement.gd")
const POWER_ROUTE := "freighter-velar-power"
const FIRST_ORE_ARRIVAL := Procurement.FIRST_DEPARTURE + Procurement.TRANSIT_SECONDS
const EPSILON := 0.125

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_power_delivery()
	_test_waiting_for_warehouse()
	_test_supplier_restock()
	_test_repeated_trade_calendar()
	_test_previous_save()
	for message: String in _failures:
		printerr(message)
	print("Industrial trade world: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_power_delivery() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, FIRST_ORE_ARRIVAL + EPSILON)
	var opening := pilot.industrial_power_status()
	var industry := pilot.interstate_industry_status()
	if not _expect(industry.active and industry.ore == Procurement.LOT and _stock(pilot, Power.DESTINATION) > Power.DEMAND_STOCK_LIMIT
		and opening.loaded == 0 and opening.spent == 0 and opening.paid == 0,
		"An active, provisioned factory does not start a power shipment just because its ore has arrived"):
		return
	pilot.credits = 5000
	var available := Power.DEMAND_STOCK_LIMIT + 1
	if not _expect(_dock(pilot, Power.DESTINATION) and _set_stock(pilot, Power.DESTINATION, available),
		"Start an ordinary market purchase from a low but adequate factory inventory"):
		return
	var retail := pilot.market_quote(Power.GOOD, "buy", available)
	if not _expect(retail.ok and pilot.market_trade(Power.GOOD, "buy", available)
		and pilot.credits == 5000 - int(retail.cost) and _stock(pilot, Power.DESTINATION) == 0
		and pilot.interstate_industry_status().factory_phase == "waiting_power",
		"An actual docked purchase takes the last cells and stops the factory on the ordinary market"):
		return
	var source_stock := _stock(pilot, Power.SOURCE)
	var ask := _quote(pilot, Power.SOURCE, "buy")
	var gross := _quote(pilot, Power.DESTINATION, "sell")
	var duty := _duty(gross)
	var cash := pilot.credits
	var treasuries := _treasuries(pilot)
	_advance_to(pilot, pilot.orbit_time + EPSILON)
	var booked := pilot.industrial_power_status()
	if not _expect(booked.phase == "in_transit" and booked.loaded == Power.LOT and booked.spent == ask
		and booked.seller_received == ask and booked.reserved == gross and booked.reserved_duty == duty
		and booked.carrier_balance == opening.carrier_balance - ask and booked.buyer_balance == opening.buyer_balance
		and booked.paid == 0 and booked.duties_paid == 0 and _stock(pilot, Power.SOURCE) == source_stock - Power.LOT
		and _stock(pilot, Power.DESTINATION) == 0 and pilot.credits == cash and _treasuries(pilot) == treasuries,
		"A shortage loads four real cells at the wholesale price and reserves the actual bid and tariff without paying the buyer's bill"):
		return
	var voyage := pilot.industrial_power_flight()
	if not _expect(voyage.get("id", "") == POWER_ROUTE and voyage.source == Power.SOURCE and voyage.destination == Power.DESTINATION
		and is_equal_approx(float(voyage.arrival_at) - float(voyage.departed_at), Power.TRANSIT_SECONDS)
		and _listed(pilot, Power.SOURCE) and _listed(pilot, Power.DESTINATION),
		"Both freight endpoints publish the same actual power shipment and travel time"):
		return
	var resumed := _reload(pilot.snapshot())
	if resumed == null:
		return
	_expect(resumed.industrial_power_status() == booked and _treasuries(resumed) == treasuries,
		"A cold save preserves the real purchase, unpaid duty, selected ports and frozen bid")
	var arrival := float(voyage.arrival_at)
	_advance_to(resumed, arrival - EPSILON)
	_expect(_stock(resumed, Power.DESTINATION) == 0 and resumed.industrial_power_status().paid == 0
		and resumed.interstate_industry_status().produced == 0 and _treasuries(resumed) == treasuries,
		"Cells remain aboard and the actual factory still stalls before the booked arrival")
	_advance_to(resumed, arrival + EPSILON)
	var delivered := resumed.industrial_power_status()
	var final_treasuries := _treasuries(resumed)
	if not _expect(delivered.completed == 1 and delivered.loaded == 0 and delivered.delivered == Power.LOT
		and delivered.paid == gross and delivered.last_payment == gross and delivered.last_duty == duty
		and delivered.last_net == gross - duty and delivered.duties_paid == duty and delivered.reserved == 0
		and delivered.carrier_balance == opening.carrier_balance + gross - duty - ask
		and delivered.buyer_balance == opening.buyer_balance - gross and delivered.seller_received == ask
		and final_treasuries[0] == treasuries[0] and final_treasuries[1].customs_income == duty
		and final_treasuries[1].balance == int(treasuries[1].balance) + duty
		and _stock(resumed, Power.DESTINATION) == Power.LOT and resumed.credits == cash,
		"A real unload credits the carrier and the Velar treasury in separate shares of the frozen gross purchase"):
		return
	var settled := _reload(resumed.snapshot())
	if settled == null:
		return
	_advance_to(settled, float(settled.interstate_industry_status().next_at) + EPSILON)
	var recovered := settled.interstate_industry_status()
	_expect(recovered.produced == Industry.OUTPUT_PER_BATCH and recovered.ore == Procurement.LOT - Industry.ORE_PER_BATCH
		and _stock(settled, Power.DESTINATION) == Power.LOT - Industry.POWER_PER_BATCH
		and settled.industrial_power_status().duties_paid == duty and settled.industrial_power_status().completed == 1
		and _treasuries(settled) == final_treasuries,
		"Delivered cells power the next normal batch and a settled shipment does not debit or credit anyone twice after reload")


func _test_waiting_for_warehouse() -> void:
	var pilot := Flight.new()
	pilot.credits = 5000
	if not _expect(_set_stock(pilot, Power.DESTINATION, 0), "Prepare an empty destination for its first real power purchase"):
		return
	_advance_to(pilot, FIRST_ORE_ARRIVAL + EPSILON)
	var booked := pilot.industrial_power_status()
	if not _expect(booked.loaded == Power.LOT and _set_stock(pilot, Power.DESTINATION, Economy.MAX_STOCK)
		and _dock(pilot, Power.DESTINATION), "The receiver can fill its inventory after cargo has physically departed"):
		return
	_advance_to(pilot, float(booked.next_at) + EPSILON)
	var held := pilot.industrial_power_status()
	var treasuries := _treasuries(pilot)
	if not _expect(held.phase == "holding" and held.loaded == Power.LOT and held.reserved == booked.reserved
		and held.reserved_duty == booked.reserved_duty and held.duties_paid == 0 and held.paid == 0
		and held.buyer_balance == booked.buyer_balance and treasuries[1].customs_income == 0,
		"A full destination retains the entire lot and its original tariff without collecting either the duty or the buyer payment"):
		return
	var resumed := _reload(pilot.snapshot())
	if resumed == null:
		return
	var remove := _stock(resumed, Power.DESTINATION) - Economy.MAX_STOCK + Power.LOT
	var retail := resumed.market_quote(Power.GOOD, "buy", remove)
	var cash := resumed.credits
	if not _expect(resumed.industrial_power_flight().holding and resumed.industrial_power_status() == held
		and retail.ok and resumed.market_trade(Power.GOOD, "buy", remove),
		"A saved orbiting carrier retains its invoice and a regular buyer can create the exact missing warehouse space"):
		return
	_advance_to(resumed, resumed.orbit_time + EPSILON)
	var settled := resumed.industrial_power_status()
	_expect(settled.completed == 1 and settled.loaded == 0 and settled.last_payment == booked.reserved
		and settled.last_duty == booked.reserved_duty and _stock(resumed, Power.DESTINATION) == Economy.MAX_STOCK
		and _treasuries(resumed)[1].customs_income == booked.reserved_duty and resumed.credits == cash - int(retail.cost),
		"One ordinary purchase wakes the held ship at its original invoice without charging an extra tariff to the pilot")


func _test_supplier_restock() -> void:
	var pilot := Flight.new()
	if not _expect(_set_stock(pilot, Power.SOURCE, Power.STOCK_FLOOR) and _set_stock(pilot, Power.DESTINATION, 0),
		"Prepare demand with only the supplier's protected stock available"):
		return
	var restock := (floorf(FIRST_ORE_ARRIVAL / Economy.SUPPLY_INTERVAL) + 1.0) * Economy.SUPPLY_INTERVAL
	_advance_to(pilot, restock - EPSILON)
	var blocked := pilot.industrial_power_status()
	if not _expect(blocked.phase == "waiting_stock" and blocked.loaded == 0 and blocked.spent == 0
		and _stock(pilot, Power.SOURCE) == Power.STOCK_FLOOR,
		"The supplier keeps its protected reserve and the blocked carrier waits for a real replenishment"):
		return
	var supply := Economy.supply_flow(Power.GOOD, pilot.market_profile(Power.SOURCE))
	_advance_to(pilot, restock + EPSILON)
	var shipment := pilot.industrial_power_flight()
	_expect(not shipment.is_empty() and float(shipment.departed_at) == restock
		and _stock(pilot, Power.SOURCE) == Power.STOCK_FLOOR + supply - Power.LOT,
		"The regular market production tick wakes the carrier at the same epoch and pays only for actual replenished cells")


func _test_repeated_trade_calendar() -> void:
	var fast := Flight.new()
	var slow := Flight.new()
	if not _expect(_set_stock(fast, Power.DESTINATION, 0) and _set_stock(slow, Power.DESTINATION, 0),
		"Both clocks begin with the same power shortage"):
		return
	var original := _treasuries(fast)
	const END_TIME := 810.125
	const STEP := 2.0
	_advance_to(fast, END_TIME)
	for index in range(1, ceili(END_TIME / STEP) + 1):
		_advance_to(slow, minf(float(index) * STEP, END_TIME))
	var power := fast.industrial_power_status()
	var chips := fast.industrial_export_status()
	var treasury := _treasuries(fast)
	_expect(fast.orbit_time == END_TIME and slow.orbit_time == END_TIME
		and power == slow.industrial_power_status() and chips == slow.industrial_export_status()
		and _treasuries(slow) == treasury and fast.market.snapshot() == slow.market.snapshot()
		and fast.interstate_industry_status().produced == slow.interstate_industry_status().produced and fast.credits == slow.credits,
		"A single calendar advance and many shorter steps keep both physical lanes and their financial balances identical")
	_expect(power.completed > 0 and chips.completed > 0 and power.duties_paid > 0 and chips.duties_paid > 0
		and treasury[0].customs_income == chips.duties_paid and treasury[1].customs_income == power.duties_paid
		and int(treasury[0].balance) == int(original[0].balance) + int(chips.duties_paid)
		and int(treasury[1].balance) == int(original[1].balance) + int(power.duties_paid) - int(treasury[1].payouts) + int(treasury[1].tariffs),
		"Chip imports replenish the Commonwealth treasury and power imports replenish the League while each keeps its independent accounts")


func _test_previous_save() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, FIRST_ORE_ARRIVAL + EPSILON)
	if not _expect(_set_stock(pilot, Power.DESTINATION, 0), "Prepare a previously saved plant that already has an energy shortfall"):
		return
	var old := _json(pilot.snapshot())
	old.schema = 84
	old.erase("industrial_power_supply")
	old.industrial_exports = _legacy_export(old.industrial_exports)
	var migrated := _reload(old)
	if migrated == null:
		return
	var initial := migrated.industrial_power_status()
	_expect(migrated.snapshot().schema == Flight.SAVE_SCHEMA and initial.completed == 0 and initial.loaded == 0 and initial.duties_paid == 0
		and migrated.market.snapshot() == pilot.market.snapshot() and _treasuries(migrated) == _treasuries(pilot),
		"Opening a schema 84 save adds the new route without retroactively buying goods or paying an import duty")
	var before := _treasuries(migrated)
	_advance_to(migrated, migrated.orbit_time + EPSILON)
	var booked := migrated.industrial_power_status()
	if not _expect(booked.loaded == Power.LOT and booked.paid == 0 and _treasuries(migrated) == before,
		"Calendar advancement may process the pre-existing shortage after upgrade"):
		return
	var saved := migrated.snapshot()
	var missing := _json(saved)
	missing.erase("industrial_power_supply")
	_expect(not migrated.restore(missing) and migrated.snapshot() == saved,
		"An incomplete current save does not partially restore supplies or erase a genuine reserved invoice")


static func _treasuries(pilot: Flight) -> Array:
	return pilot.state_finance_status().treasuries


static func _quote(pilot: Flight, port: int, side: String) -> int:
	return pilot.market.trade_value(port, Power.GOOD, side, Power.LOT, pilot.market_profile(port))


static func _duty(gross: int) -> int:
	return floori(float(gross * Power.DUTY_PERCENT) / 100.0)


static func _stock(pilot: Flight, port: int) -> int:
	return pilot.market.stock(port, Power.GOOD)


static func _set_stock(pilot: Flight, port: int, quantity: int) -> bool:
	return pilot.market.change_stock(port, Power.GOOD, quantity - _stock(pilot, port))


static func _listed(pilot: Flight, port: int) -> bool:
	return pilot.freight_status(port).any(func(item: Dictionary) -> bool:
		return item.id == POWER_ROUTE and item.good == Power.GOOD and item.amount == Power.LOT and item.in_transit)


static func _advance_to(pilot: Flight, epoch: float) -> void:
	pilot._advance_world_calendar(maxf(0.0, epoch - pilot.orbit_time))


static func _dock(pilot: Flight, port: int) -> bool:
	if pilot.docked >= 0 and not Fixture.launch(pilot):
		return false
	pilot.system_id = Catalog.system_of_site(port)
	pilot.target = port
	pilot._dock()
	return pilot.docked == port and pilot.station_services_available()


static func _legacy_export(record: Dictionary) -> Dictionary:
	var legacy := {"version": 1}
	for key: String in ["clock", "phase", "next_at", "departed_at", "loaded_cost", "reserved", "completed",
			"spent", "paid", "last_cost", "last_payment", "last_delivery"]:
		legacy[key] = record[key]
	return legacy


static func _json(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _reload(state: Dictionary) -> Flight:
	var resumed := Flight.new()
	return resumed if _expect(resumed.restore(_json(state)), "The trade checkpoint is restored through a cold JSON save") else null


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

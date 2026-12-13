extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Exports := preload("res://scripts/industrial_exports.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Industry := preload("res://scripts/interstate_industry.gd")
const Procurement := preload("res://scripts/interstate_procurement.gd")
const DEPARTURE := Procurement.FIRST_DEPARTURE + Procurement.TRANSIT_SECONDS \
	+ Industry.CYCLE_SECONDS * (float(Exports.LOT) / Industry.OUTPUT_PER_BATCH)
const EPSILON := 0.125

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_manufacture_and_trade()
	_test_waiting_for_warehouse()
	_test_calendar_determinism()
	_test_previous_save()
	_test_grandfathered_booking()
	for explanation: String in _failures:
		printerr(explanation)
	print("Industrial exports world: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_manufacture_and_trade() -> void:
	var pilot := Flight.new()
	pilot.credits = 1500
	var opening_cash := pilot.credits
	var opening := pilot.industrial_export_status()
	_advance_to(pilot, DEPARTURE - EPSILON)
	var before := pilot.industrial_export_status()
	var treasury := _finance(pilot)
	var factory := pilot.interstate_industry_status()
	if not _expect(factory.npc.completed == 1 and factory.produced == Exports.LOT - Industry.OUTPUT_PER_BATCH
		and before.loaded == 0 and before.dispatched == 0 and before.spent == 0 and before.paid == 0,
		"Real NPC ore becomes four circuits and existing dock stock does not allow an early export"):
		return
	var supplier_before := _stock(pilot, Exports.SOURCE)
	var buyer_before := _stock(pilot, Exports.DESTINATION)
	var bid := pilot.market.trade_value(Exports.DESTINATION, Exports.GOOD, "sell", Exports.LOT,
		pilot.market_profile(Exports.DESTINATION))
	var duty := Exports.calculate_duty(bid)
	var pricing := _reload(pilot.snapshot())
	if pricing == null:
		return
	pricing.market.change_stock(Exports.SOURCE, Exports.GOOD, Industry.OUTPUT_PER_BATCH)
	var ask := pricing.market.trade_value(Exports.SOURCE, Exports.GOOD, "buy", Exports.LOT,
		pricing.market_profile(Exports.SOURCE))
	_advance_to(pilot, DEPARTURE + EPSILON)
	var loaded := pilot.industrial_export_status()
	if not _expect(loaded.phase == "in_transit" and loaded.loaded == Exports.LOT and loaded.dispatched == Exports.LOT
		and loaded.completed == 0 and loaded.delivered == 0 and loaded.spent == ask and loaded.reserved == bid
		and duty > 0 and loaded.reserved_duty == duty and loaded.duties_paid == 0
		and loaded.buyer_balance == opening.buyer_balance and loaded.paid == 0 and loaded.seller_received == ask
		and loaded.carrier_balance == opening.carrier_balance - ask and bid > ask
		and _stock(pilot, Exports.SOURCE) == supplier_before + Industry.OUTPUT_PER_BATCH - Exports.LOT
		and _stock(pilot, Exports.DESTINATION) == buyer_before and pilot.credits == opening_cash and _finance(pilot) == treasury,
		"The third real batch launches a paid purchase at the current ask and reserves the actual bid without paying it"):
		return
	var voyage := pilot.industrial_export_flight()
	_expect(voyage.source == Exports.SOURCE and voyage.destination == Exports.DESTINATION
		and float(voyage.departed_at) == DEPARTURE and float(voyage.arrival_at) > pilot.orbit_time
		and _shown_in_freight(pilot, Exports.SOURCE, str(voyage.id))
		and _shown_in_freight(pilot, Exports.DESTINATION, str(voyage.id)),
		"Both real endpoint boards expose the same shipment and physical travel times")
	var in_flight := _json(pilot.snapshot())
	var resumed := _reload(in_flight)
	if resumed == null:
		return
	_expect(resumed.industrial_export_status() == loaded and resumed.market.snapshot() == pilot.market.snapshot(),
		"Cold JSON reload retains the actual purchase, cargo and reserved bid")
	var missing_export := in_flight.duplicate(true)
	missing_export.erase("industrial_exports")
	var intact := resumed.snapshot()
	_expect(not resumed.restore(missing_export) and resumed.snapshot() == intact,
		"A current save missing its shipment ledger is rejected without damaging the existing voyage")
	var forged_output := in_flight.duplicate(true)
	forged_output.interstate_industry.batches -= 1
	_expect(not resumed.restore(forged_output) and resumed.snapshot() == intact,
		"A shipment cannot restore if its loaded amount exceeds all manufactured output")
	var arrival := float(voyage.arrival_at)
	_advance_to(resumed, arrival - EPSILON)
	var just_before := resumed.industrial_export_status()
	var price_before := resumed.market.trade_value(Exports.DESTINATION, Exports.GOOD, "buy", 1,
		resumed.market_profile(Exports.DESTINATION))
	_expect(just_before.paid == 0 and just_before.loaded == Exports.LOT and _stock(resumed, Exports.DESTINATION) == buyer_before,
		"The receiving port receives neither goods nor a debit one tick before arrival")
	_advance_to(resumed, arrival + EPSILON)
	var settled := resumed.industrial_export_status()
	var price_after := resumed.market.trade_value(Exports.DESTINATION, Exports.GOOD, "buy", 1,
		resumed.market_profile(Exports.DESTINATION))
	var expected_treasury := treasury.duplicate(true)
	expected_treasury[0].customs_income += duty
	expected_treasury[0].balance += duty
	if not _expect(settled.completed == 1 and settled.delivered == Exports.LOT and settled.loaded == 0 and settled.reserved == 0
		and settled.paid == bid and settled.last_payment == bid and settled.last_cost == ask
		and settled.duties_paid == duty and settled.last_duty == duty and settled.reserved_duty == 0
		and settled.buyer_balance == opening.buyer_balance - bid and settled.carrier_balance == opening.carrier_balance + bid - ask - duty
		and settled.seller_received == ask and _stock(resumed, Exports.DESTINATION) == buyer_before + Exports.LOT
		and price_after < price_before and resumed.credits == opening_cash and _finance(resumed) == expected_treasury,
		"Arrival settles the locked gross bid, carrier net and Helion duty once, while actual supply lowers the market price"):
		return
	var post_delivery := _reload(resumed.snapshot())
	if post_delivery == null:
		return
	_advance_to(post_delivery, arrival + 1.0)
	_expect(post_delivery.industrial_export_status().paid == bid and post_delivery.industrial_export_status().completed == 1
		and _stock(post_delivery, Exports.DESTINATION) == buyer_before + Exports.LOT and _finance(post_delivery) == expected_treasury,
		"Reopening a paid trip does not replay the unload, invoice or customs income")
	var reports: Array = post_delivery.news.snapshot().reports.filter(func(report: Dictionary) -> bool:
		return report.kind == "industry_export_delivered")
	_expect(reports.size() == 1 and reports.front().system == Catalog.HOME_SYSTEM and float(reports.front().at) == arrival,
		"The receiving system records the actual delivery date once and keeps it across reload")


func _test_waiting_for_warehouse() -> void:
	var pilot := Flight.new()
	pilot.credits = 2200
	_advance_to(pilot, DEPARTURE + EPSILON)
	var voyage := pilot.industrial_export_flight()
	if not _expect(not voyage.is_empty() and _set_stock(pilot, Exports.DESTINATION, Economy.MAX_STOCK)
		and _dock(pilot, Exports.DESTINATION),
		"An otherwise regular transaction fills the buyer market after the chips have loaded"):
		return
	var booked := pilot.industrial_export_status()
	var initial_duty: int = _finance(pilot)[0].customs_income
	_advance_to(pilot, float(voyage.arrival_at) + EPSILON)
	var waiting := pilot.industrial_export_status()
	if not _expect(waiting.phase == "holding" and waiting.loaded == Exports.LOT and waiting.paid == 0
		and waiting.reserved == booked.reserved and waiting.reserved_duty == booked.reserved_duty
		and _finance(pilot)[0].customs_income == initial_duty and waiting.carrier_balance == booked.carrier_balance
		and waiting.buyer_balance == booked.buyer_balance and _stock(pilot, Exports.DESTINATION) == Economy.MAX_STOCK,
		"A full destination leaves the lot, the buyer's money and the frozen bid intact"):
		return
	var resumed := _reload(pilot.snapshot())
	if resumed == null:
		return
	var money_before := resumed.credits
	var quote := resumed.market_quote(Exports.GOOD, "buy", Exports.LOT)
	if not _expect(resumed.industrial_export_flight().holding and quote.ok
		and resumed.market_trade(Exports.GOOD, "buy", Exports.LOT),
		"Cold-held freight survives and an actual pilot purchase creates exact room for it"):
		return
	_advance_to(resumed, resumed.orbit_time + EPSILON)
	var delivered := resumed.industrial_export_status()
	_expect(delivered.completed == 1 and delivered.loaded == 0 and delivered.paid == booked.reserved
		and _finance(resumed)[0].customs_income == initial_duty + int(booked.reserved_duty)
		and delivered.buyer_balance == booked.buyer_balance - booked.reserved
		and _stock(resumed, Exports.DESTINATION) == Economy.MAX_STOCK
		and resumed.mining.cargo_amount(Exports.GOOD) == Exports.LOT and resumed.credits == money_before - int(quote.cost),
		"Normal local trading wakes the unload and the pilot pays only the ordinary market quote")


func _test_calendar_determinism() -> void:
	var fast := Flight.new()
	var slow := Flight.new()
	const END_TIME := 827.125
	_advance_to(fast, END_TIME)
	while slow.orbit_time < END_TIME:
		_advance_to(slow, minf(slow.orbit_time + 2.0, END_TIME))
	_expect(fast.industrial_export_status() == slow.industrial_export_status()
		and fast.industrial_export_status().completed >= 2 and fast.market.snapshot() == slow.market.snapshot()
		and fast.interstate_industry_status().produced == slow.interstate_industry_status().produced
		and _finance(fast) == _finance(slow) and fast.credits == slow.credits,
		"Fast-forward and fine steps agree across repeated exports, manufacture, shipping and private settlements")


func _test_previous_save() -> void:
	var pilot := Flight.new()
	var open_stock := _stock(pilot, Exports.DESTINATION)
	if not _expect(_set_stock(pilot, Exports.DESTINATION, Economy.MAX_STOCK), "Prepare a legacy factory with produced chips and no current exporter"):
		return
	_advance_to(pilot, DEPARTURE + EPSILON)
	if not _expect(pilot.interstate_industry_status().produced == Exports.LOT and pilot.industrial_export_status().dispatched == 0
		and _set_stock(pilot, Exports.DESTINATION, open_stock), "The legacy snapshot has real output and no dispatched export"):
		return
	var old := _json(pilot.snapshot())
	old.schema = 83
	old.erase("industrial_exports")
	var migrated := _reload(old)
	if migrated == null:
		return
	var before := migrated.industrial_export_status()
	_expect(migrated.snapshot().schema == Flight.SAVE_SCHEMA and before.paid == 0 and before.completed == 0
		and before.loaded == 0 and before.spent == 0 and migrated.market.snapshot() == pilot.market.snapshot()
		and _finance(migrated) == _finance(pilot),
		"An earlier version keeps inventory and finance and does not invent an earlier payment")
	_advance_to(migrated, migrated.orbit_time + Industry.CYCLE_SECONDS + Procurement.TRANSIT_SECONDS + 1.0)
	_expect(migrated.industrial_export_status().completed == 1 and _stock(migrated, Exports.DESTINATION) == open_stock + Exports.LOT,
		"After clock resumes the exporter can use actual production left in the legacy market")


func _test_grandfathered_booking() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, DEPARTURE + EPSILON)
	var old := _json(pilot.snapshot())
	old.schema = 84
	old.industrial_exports.version = 1
	for key: String in Exports.DUTY_FIELDS:
		old.industrial_exports.erase(key)
	var resumed := _reload(old)
	if resumed == null:
		return
	var history := resumed.industrial_export_status()
	var initial_duty: int = _finance(resumed)[0].customs_income
	_expect(history.phase == "in_transit" and history.reserved_duty == 0
		and history.reserved == int(old.industrial_exports.reserved), "Schema 84 keeps the pre-update gross bid and no duty on its loaded booking")
	_advance_to(resumed, DEPARTURE + Exports.TRANSIT_SECONDS + EPSILON)
	var settled := resumed.industrial_export_status()
	_expect(settled.completed == 1 and settled.duties_paid == 0 and settled.last_duty == 0
		and settled.paid == history.reserved and _finance(resumed)[0].customs_income == initial_duty,
		"A restored shipment unloads without assessing an import duty retrospectively")
	var next_booking := DEPARTURE + Exports.TRANSIT_SECONDS + Exports.COOLDOWN_SECONDS
	_advance_to(resumed, next_booking + EPSILON)
	resumed = _reload(resumed.snapshot())
	if resumed == null:
		return
	_advance_to(resumed, next_booking + Exports.TRANSIT_SECONDS + EPSILON)
	var next_invoice := resumed.industrial_export_status()
	_expect(next_invoice.completed == 2 and next_invoice.last_duty > 0
		and _finance(resumed)[0].customs_income == initial_duty + int(next_invoice.last_duty),
		"The next new booking uses the current tax and only its completed unloading funds Helion")


static func _finance(pilot: Flight) -> Array:
	return pilot.state_finance_status().treasuries


static func _shown_in_freight(pilot: Flight, port: int, id: String) -> bool:
	return pilot.freight_status(port).any(func(item: Dictionary) -> bool:
		return item.id == id and item.good == Exports.GOOD and item.amount == Exports.LOT and item.in_transit)


static func _advance_to(pilot: Flight, target_epoch: float) -> void:
	pilot._advance_world_calendar(maxf(0.0, target_epoch - pilot.orbit_time))


static func _stock(pilot: Flight, port: int) -> int:
	return pilot.market.stock(port, Exports.GOOD)


static func _set_stock(pilot: Flight, port: int, quantity: int) -> bool:
	return pilot.market.change_stock(port, Exports.GOOD, quantity - _stock(pilot, port))


static func _dock(pilot: Flight, port: int) -> bool:
	if pilot.docked >= 0 and not Fixture.launch(pilot):
		return false
	pilot.system_id = Catalog.system_of_site(port)
	pilot.target = port
	pilot._dock()
	return pilot.docked == port and pilot.station_services_available()


static func _json(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _reload(state: Dictionary) -> Flight:
	var restored := Flight.new()
	return restored if _expect(restored.restore(_json(state)), "The world snapshot survives a cold JSON restore") else null


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

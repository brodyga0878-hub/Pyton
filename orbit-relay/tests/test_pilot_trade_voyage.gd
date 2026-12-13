extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Tender := preload("res://scripts/pilot_power_tender.gd")
const Ledger := preload("res://scripts/trade_ledger.gd")
const FIRST_NATURAL_OFFER := 1600.0
const EPSILON := 0.125

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_bank_funded_voyage()
	_test_routing_cancellation_and_deadline()
	_test_capacity_and_budget()
	_test_previous_save()
	for message: String in _failures:
		printerr(message)
	print("Pilot power tender voyage: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_bank_funded_voyage() -> void:
	var pilot := Flight.new()
	if not _expect(pilot.credits == 0 and not pilot.pilot_power_tender_action("accept"),
		"The fresh docked pilot cannot accept a tender before the plant needs power"):
		return
	_advance_to(pilot, FIRST_NATURAL_OFFER)
	var offer := pilot.pilot_power_tender_status()
	if not _expect(offer.can_accept and pilot.interstate_industry_status().ore >= 2
		and _stock(pilot, Tender.DESTINATION) <= 8 and pilot.industrial_ledger_status("ore_npc").count > 0
		and pilot.industrial_ledger_status("circuits_npc").count > 0,
		"The ordinary supply, factory and chip export cycles create a real shortage and ledger entries while parked"):
		return
	var old_reserve := int(pilot.state_finance_status().bank_reserve)
	if not _expect(pilot.service_action("bank_borrow") and pilot.credits == 300 and pilot.state_finance_status().remaining == 330,
		"A normal issue of credit finances the power purchase"):
		return
	var before_accept := _treasuries(pilot)
	if not _expect(pilot.pilot_power_tender_action("accept") and not pilot.pilot_power_tender_action("accept")
		and not pilot.pilot_power_tender_action("deliver") and pilot.credits == 300 and _treasuries(pilot) == before_accept,
		"Accept exactly one physical delivery and reserve the buyer's funds without paying the pilot or the state"):
		return
	var booked := pilot.pilot_power_tender_status()
	_expect(booked.id == 1 and booked.phase == "in_transit" and booked.reserved == Tender.GROSS
		and booked.buyer_balance == Tender.OPENING_BUDGET and booked.buyer_available == Tender.OPENING_BUDGET - Tender.GROSS
		and booked.deadline == pilot.orbit_time + Tender.TERM_SECONDS,
		"The accepted batch has a fixed gross invoice, published budget reserve and real deadline")
	var old_stock := _stock(pilot, Tender.SOURCE)
	var price := pilot.market_quote(Tender.GOOD, "buy", Tender.LOT)
	if not _expect(price.ok and pilot.market_trade(Tender.GOOD, "buy", Tender.LOT)
		and _stock(pilot, Tender.SOURCE) == old_stock - Tender.LOT
		and pilot.mining.cargo_amount(Tender.GOOD) == Tender.LOT and pilot.credits == 300 - int(price.cost),
		"The player buys and carries the precise lot via the normal port market"):
		return
	if not _expect(pilot.pilot_power_tender_action("route") and pilot.jump_target == Catalog.VELAR_SYSTEM
		and _jump_to_velar(pilot) and _autopilot_to_port(pilot, Tender.DESTINATION),
		"A live tender sends the loaded ship through actual departure, jump and autopilot docking"):
		return
	var saved := pilot.snapshot()
	var resumed := Flight.new()
	if not _expect(Session.save_state(saved) == OK and resumed.restore(Session.load_state())
		and resumed.pilot_power_tender_status().can_deliver and resumed.pilot_power_tender_status().id == booked.id
		and resumed.mining.cargo_amount(Tender.GOOD) == Tender.LOT and resumed.state_finance_status().remaining == 330,
		"A cold save preserves the pending accepted invoice, its real cargo and its unpaid bank loan"):
		return
	var balance := resumed.credits
	var warehouse := _stock(resumed, Tender.DESTINATION)
	var pre_delivery := _treasuries(resumed)
	if not _expect(resumed.pilot_power_tender_action("deliver") and not resumed.pilot_power_tender_action("deliver")
		and resumed.credits == balance + Tender.NET and _stock(resumed, Tender.DESTINATION) == warehouse + Tender.LOT
		and resumed.mining.cargo_amount(Tender.GOOD) == 0,
		"Settlement moves the carried cells to the actual factory market and pays the pilot exactly once"):
		return
	var settled := resumed.pilot_power_tender_status()
	var post_delivery := _treasuries(resumed)
	_expect(settled.phase == "settled" and settled.completed == 1 and settled.reserved == 0
		and settled.buyer_balance == Tender.OPENING_BUDGET - Tender.GROSS and settled.duties_paid == Tender.DUTY
		and post_delivery[0] == pre_delivery[0] and post_delivery[1].balance == int(pre_delivery[1].balance) + Tender.DUTY
		and post_delivery[1].customs_income == int(pre_delivery[1].customs_income) + Tender.DUTY
		and resumed.state_finance_status().bank_reserve == old_reserve - 300,
		"The fixed invoice conserves payer, pilot and public duty balances without charging the bank or other jurisdiction")
	var register := resumed.industrial_ledger_status("power_player")
	if not _expect(register.count == 1 and register.rows.size() == 1 and register.gross == Tender.GROSS
		and register.duty == Tender.DUTY and register.net == Tender.NET,
		"The public register includes exactly one player receipt with reconciled totals"):
		return
	var row: Dictionary = register.rows[0]
	_expect(row.actor == "player" and row.good == Tender.GOOD and row.lot == Tender.LOT and row.sequence == booked.id
		and row.source == Tender.SOURCE and row.destination == Tender.DESTINATION
		and resumed.industrial_ledger_csv("power_player").contains("%d" % Tender.NET),
		"The stored and exported register preserves routes, units, actor and exact payout")
	var cold := Flight.new()
	_expect(cold.restore(_json(resumed.snapshot())) and not cold.pilot_power_tender_action("deliver")
		and cold.credits == balance + Tender.NET and cold.industrial_ledger_status("power_player") == register
		and _treasuries(cold) == post_delivery and _stock(cold, Tender.DESTINATION) == warehouse + Tender.LOT,
		"A second cold load restores the settled invoice and register without replaying credits, cells or fees")
	var repayment_before := cold.credits
	_expect(cold.service_action("bank_repay") and cold.credits == repayment_before - 100 and cold.state_finance_status().remaining == 230,
		"The earned credits remain spendable through the normal bank repayment service")
	var checkpoint := cold.snapshot()
	var forged := _json(checkpoint)
	var book := Ledger.new()
	if _expect(book.restore(forged.trade_ledger, cold.orbit_time)
		and book.record("power_player", int(booked.id) + 1, Tender.SOURCE, Tender.GROSS, Tender.DUTY, cold.orbit_time),
		"The test constructs a locally valid receipt with no corresponding paid flight"):
		forged.trade_ledger = book.snapshot()
		_expect(not cold.restore(forged) and cold.snapshot() == checkpoint,
			"A register entry unsupported by a completed physical order is rejected without changing the open voyage")


func _test_routing_cancellation_and_deadline() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, FIRST_NATURAL_OFFER)
	if not _expect(_dock_fixture(pilot, Tender.DESTINATION) and pilot.pilot_power_tender_action("accept"),
		"The ordinary buyer berth can issue the emergency order as well as the seller"):
		return
	var first := pilot.pilot_power_tender_status()
	_expect(first.can_route and first.target == Tender.SOURCE and pilot.pilot_power_tender_action("route")
		and pilot.jump_target == Catalog.HOME_SYSTEM,
		"An empty hold at the buyer directs the route to the source market")
	_expect(pilot.pilot_power_tender_action("cancel") and not pilot.pilot_power_tender_action("cancel")
		and pilot.pilot_power_tender_status().reserved == 0 and pilot.industrial_ledger_status("power_player").count == 0,
		"Cancellation releases the buyer reserve and emits no paid invoice")
	if not _expect(pilot.pilot_power_tender_action("accept") and pilot.pilot_power_tender_status().id > first.id,
		"Rebooking uses a new order identity without charging twice for the same cancelled offer"):
		return
	var deadline := float(pilot.pilot_power_tender_status().deadline)
	_advance_to(pilot, deadline - EPSILON)
	var before := pilot.pilot_power_tender_status()
	_expect(before.phase == "in_transit" and before.reserved == Tender.GROSS and before.eta > 0.0,
		"The order remains reserved immediately before its scheduled deadline")
	var resumed := Flight.new()
	if not _expect(resumed.restore(_json(pilot.snapshot())), "An accepted order near expiry survives a cold reload"):
		return
	_advance_to(resumed, deadline + EPSILON)
	var expired := resumed.pilot_power_tender_status()
	_expect(expired.phase == "expired" and expired.reserved == 0 and expired.completed == 0
		and expired.buyer_balance == Tender.OPENING_BUDGET and not resumed.pilot_power_tender_action("deliver")
		and resumed.industrial_ledger_status("power_player").count == 0,
		"The normal calendar expires the order, restores funding and keeps unpaid deliveries out of the register")


func _test_capacity_and_budget() -> void:
	var pilot := Flight.new()
	_advance_to(pilot, FIRST_NATURAL_OFFER)
	pilot.credits = 2000
	if not _expect(pilot.pilot_power_tender_action("accept")
		and pilot.market_trade(Tender.GOOD, "buy", Tender.LOT) and _dock_fixture(pilot, Tender.DESTINATION)
		and _set_power(pilot, Economy.MAX_STOCK - Tender.LOT + 1),
		"Prepare a real market purchase before the destination is blocked by its warehouse capacity"):
		return
	var blocked := pilot.snapshot()
	_expect(not pilot.pilot_power_tender_action("deliver") and pilot.snapshot() == blocked,
		"A warehouse one unit short rejects the whole delivery without touching cargo, finances or receipt state")
	var exact_room := Economy.MAX_STOCK - Tender.LOT
	if not _expect(_set_power(pilot, exact_room) and pilot.pilot_power_tender_action("deliver")
		and _stock(pilot, Tender.DESTINATION) == Economy.MAX_STOCK,
		"Once four slots are available, the entire blocked delivery settles at the agreed price"):
		return
	var available_orders := Tender.MAX_DELIVERIES
	for _order in range(1, available_orders):
		if not _expect(_set_power(pilot, 8) and _dock_fixture(pilot, Tender.SOURCE)
			and pilot.pilot_power_tender_action("accept") and pilot.market_trade(Tender.GOOD, "buy", Tender.LOT)
			and _dock_fixture(pilot, Tender.DESTINATION) and pilot.pilot_power_tender_action("deliver"),
			"Each new funded order requires a fresh physical cargo purchase and independent settlement"):
			return
	var state := pilot.pilot_power_tender_status()
	_expect(_set_power(pilot, 8) and not pilot.pilot_power_tender_action("accept") and state.completed == available_orders
		and state.buyer_balance == 0 and state.buyer_available == 0 and state.reserved == 0
		and pilot.industrial_ledger_status("power_player").count == available_orders,
		"The finite purchasing fund cannot issue an unfunded extra order and records each real delivery once")


func _test_previous_save() -> void:
	var pilot := Flight.new()
	if not _expect(_set_power(pilot, 0), "Prepare real existing commercial power and circuit deliveries for the old schema test"):
		return
	_advance_to(pilot, 810.125)
	var old := _json(pilot.snapshot())
	old.schema = 85
	old.erase("pilot_power_tender")
	old.erase("trade_ledger")
	var resumed := Flight.new()
	if not _expect(pilot.industrial_power_status().duties_paid > 0 and pilot.industrial_export_status().duties_paid > 0
		and pilot.industrial_ledger_status("power_npc").duty == pilot.industrial_power_status().duties_paid
		and resumed.restore(old), "Restore a schema 85 checkpoint containing actual paid tariffs in both jurisdictions"):
		return
	var state := resumed.pilot_power_tender_status()
	_expect(resumed.snapshot().schema == Flight.SAVE_SCHEMA and resumed.industrial_ledger_status().count == 0
		and state.completed == 0 and state.reserved == 0 and state.buyer_balance == Tender.OPENING_BUDGET
		and resumed.credits == pilot.credits and resumed.market.snapshot() == pilot.market.snapshot()
		and _treasuries(resumed) == _treasuries(pilot),
		"Opening an older save keeps its balances and inventory and starts the new order and register without invented receipts")


static func _jump_to_velar(pilot: Flight) -> bool:
	if not Fixture.depart(pilot):
		return false
	pilot.change_throttle(0.18)
	for _frame in range(1800):
		if pilot.jump_status(Catalog.VELAR_SYSTEM).ok:
			break
		_tick(pilot)
	if not pilot.start_jump():
		return false
	for _frame in range(360):
		_tick(pilot)
		if pilot.jump_seconds_left <= 0.0:
			return pilot.system_id == Catalog.VELAR_SYSTEM
	return false


static func _autopilot_to_port(pilot: Flight, port: int) -> bool:
	if not pilot.select_target(port):
		return false
	pilot.set_autopilot(true)
	for _frame in range(9600):
		_tick(pilot)
		if not pilot.autopilot:
			return pilot.docked == port
	return false


static func _dock_fixture(pilot: Flight, port: int) -> bool:
	if pilot.docked == port:
		return pilot.station_services_available()
	if pilot.docked >= 0 and not Fixture.launch(pilot):
		return false
	pilot.system_id = Catalog.system_of_site(port)
	pilot.target = port
	pilot._dock()
	return pilot.docked == port and pilot.station_services_available()


static func _set_power(pilot: Flight, amount: int) -> bool:
	return pilot.market.change_stock(Tender.DESTINATION, Tender.GOOD, amount - _stock(pilot, Tender.DESTINATION))


static func _stock(pilot: Flight, port: int) -> int:
	return pilot.market.stock(port, Tender.GOOD)


static func _treasuries(pilot: Flight) -> Array[Dictionary]:
	return pilot.state_finance_status().treasuries


static func _advance_to(pilot: Flight, epoch: float) -> void:
	pilot._advance_world_calendar(maxf(0.0, epoch - pilot.orbit_time))


static func _tick(pilot: Flight) -> void:
	pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)


static func _json(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

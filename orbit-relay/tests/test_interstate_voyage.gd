extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_bank_funded_voyage()
	_test_previous_save()
	for message: String in _failures:
		printerr(message)
	print("Interstate industry and bank voyage: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_bank_funded_voyage() -> void:
	var pilot := Flight.new()
	var reserve := int(pilot.state_finance_status().bank_reserve)
	var budget := int(pilot.interstate_industry_status().treasury)
	if not _expect(pilot.credits == 0 and pilot.interstate_industry_status().phase == "open"
		and pilot.service_action("bank_borrow") and pilot.credits == 300 and not pilot.service_action("bank_borrow"),
		"Borrow the actual first purchase from the bank once"):
		return
	_expect(pilot.state_finance_status().remaining == 330 and pilot.state_finance_status().bank_reserve == reserve - 300,
		"The issued principal leaves the bank's own reserve and creates the fixed debt")
	if not _expect(pilot.interstate_industry_action("accept") and not pilot.interstate_industry_action("accept")
		and pilot.interstate_industry_status().factory_phase == "waiting_ore" and not pilot.interstate_industry_action("deliver"),
		"A single accepted order exposes the unmet factory demand"):
		return
	var initial_ore := pilot.market.stock(0, "ore")
	var initial_funds := pilot.credits
	var purchase := pilot.market_quote("ore", "buy", Flight.INDUSTRY_LOT)
	if not _expect(purchase.ok and pilot.market_trade("ore", "buy", Flight.INDUSTRY_LOT)
		and pilot.market.stock(0, "ore") == initial_ore - Flight.INDUSTRY_LOT and pilot.credits == initial_funds - purchase.cost,
		"Buy the shipment through the ordinary source port market"):
		return
	if not _expect(pilot.interstate_industry_action("route") and pilot.jump_target == Catalog.VELAR_SYSTEM
		and _jump(pilot) and _dock(pilot, Flight.INDUSTRY_DESTINATION),
		"Fly an actual interstate jump and dock at the buyer"):
		return
	var before_delivery := pilot.snapshot()
	var cold := Flight.new()
	if not _expect(Session.save_state(before_delivery) == OK and cold.restore(Session.load_state())
		and cold.state_finance_status().remaining == 330 and cold.interstate_industry_status().can_deliver,
		"A cold save preserves the real cargo and its unpaid bank loan before delivery"):
		return
	var cash := cold.credits
	if not _expect(cold.interstate_industry_action("deliver") and not cold.interstate_industry_action("deliver")
		and cold.mining.cargo_amount("ore") == 0 and cold.credits == cash + Flight.INDUSTRY_GROSS - Flight.INDUSTRY_DUTY,
		"One physical delivery transfers exactly eight ore and pays the net amount once"):
		return
	var state := cold.state_finance_status()
	_expect(state.treasuries[1].payouts == Flight.INDUSTRY_GROSS and state.treasuries[1].tariffs == Flight.INDUSTRY_DUTY
		and state.treasuries[1].balance == budget - Flight.INDUSTRY_GROSS + Flight.INDUSTRY_DUTY
		and state.treasuries[0].balance == budget,
		"The two treasuries stay separate and the Velar treasury funds the invoice and retains its exact duty")
	var order_snapshot := cold.snapshot()
	var invalid := order_snapshot.duplicate(true)
	invalid.interstate_industry.ore_received += 2
	_expect(not cold.restore(invalid) and cold.snapshot() == order_snapshot,
		"Forge-proof save checks reconcile received ore against the funded contracts")
	var quote := cold.interstate_industry_status()
	if not _expect(quote.ore == Flight.INDUSTRY_LOT and quote.next_at > cold.orbit_time,
		"Factory stock is committed immediately while the first batch is scheduled"):
		return
	var plant_clock := float(quote.next_at)
	cold._advance_world_calendar(plant_clock - cold.orbit_time - 0.01)
	var before := cold.interstate_industry_status()
	var high_price := int(cold.market_quote("circuits", "buy", 1).unit)
	cold._advance_world_calendar(plant_clock - cold.orbit_time + 0.01)
	var after := cold.interstate_industry_status()
	_expect(after.ore == before.ore - 2 and after.power == before.power - 1 and after.circuits == before.circuits + 2
		and after.produced == 2 and cold.market_quote("circuits", "buy", 1).unit <= high_price,
		"The due batch consumes ore and market energy, deposits finished chips and reprices the local market")
	var settled := cold.snapshot()
	if not _expect(pilot.restore(JSON.parse_string(JSON.stringify(settled, "", true, true)))
		and pilot.interstate_industry_status().produced == 2 and not pilot.interstate_industry_action("deliver"),
		"A completed invoice and live production resume from disk without duplicate payout"):
		return
	cold._advance_world_calendar(144.0)
	for _tick_index in range(72):
		pilot._advance_world_calendar(2.0)
	_expect(cold.interstate_industry_status().produced == 8 and pilot.interstate_industry_status().produced == 8
		and cold.interstate_industry_status().ore == 0 and cold.market.snapshot() == pilot.market.snapshot(),
		"Small and accelerated calendar steps yield the same market state and exact four batches")
	for _payment in range(4):
		_expect(cold.service_action("bank_repay"), "Repay a bounded instalment at the destination bank")
	_expect(cold.state_finance_status().remaining == 0 and cold.state_finance_status().bank_reserve == reserve + 30
		and not cold.service_action("bank_repay"), "Paid principal and interest return to the bank with the loan cleared")


func _test_previous_save() -> void:
	var old := Flight.new().snapshot()
	old.schema = 81
	old.credits = 234
	for key: String in ["state_finance", "interstate_industry", "industry_order"]:
		old.erase(key)
	var pilot := Flight.new()
	_expect(pilot.restore(old) and pilot.credits == 234 and not pilot.interstate_industry_status().active
		and not pilot.state_finance_status().loan_active and pilot.snapshot().schema == Flight.SAVE_SCHEMA,
		"Prior voyages keep their wallet and start with no industrial order or debt")


func _jump(pilot: Flight) -> bool:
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


func _dock(pilot: Flight, port: int) -> bool:
	if not pilot.select_target(port):
		return false
	pilot.set_autopilot(true)
	for _frame in range(9600):
		_tick(pilot)
		if not pilot.autopilot:
			return pilot.docked == port
	return false


func _tick(pilot: Flight) -> void:
	pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

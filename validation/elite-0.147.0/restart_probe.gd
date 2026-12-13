extends SceneTree
## Start the idle factory with a normal pilot order after one quiet game day.
## Uses the same takeoff/docking controls and time step as test_interstate_voyage.

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fixture := preload("res://tests/flight_fixture.gd")


func _initialize() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(86400.0)
	var cold := Flight.new()
	if not cold.restore(JSON.parse_string(JSON.stringify(pilot.snapshot(), "", true, true))):
		quit(1)
		return
	var before := cold.interstate_industry_status()
	var purchase := cold.market_quote("ore", "buy", 8)
	print("Before ", before.factory_phase, " ", before.produced, " / starting stock ", cold.market.stock(0, "ore"), " quote ", purchase)
	if not cold.service_action("bank_borrow") or not cold.interstate_industry_action("accept") \
			or not cold.market_trade("ore", "buy", 8) or not cold.interstate_industry_action("route") \
			or not _jump(cold) or not _dock(cold, Flight.INDUSTRY_DESTINATION):
		printerr("Cannot supply from starting port. ", cold.status_message, " ", cold.market_quote("ore", "buy", 8))
		quit(1)
		return
	var cash := cold.credits
	if not cold.interstate_industry_action("deliver") or cold.credits - cash != 456 \
			or cold.interstate_industry_action("deliver") or not cold.service_action("bank_payoff"):
		quit(1)
		return
	cold._advance_world_calendar(181.0)
	var after := cold.interstate_industry_status()
	print(JSON.stringify({"from": before.produced, "to": after.produced, "queue": after.factory_phase,
		"wallet": cold.credits, "bank_remaining": cold.state_finance_status().remaining, "dock": cold.docked,
		"ore_paid": 300 - cash, "elapsed": cold.orbit_time - 86400.0}))
	quit(int(after.produced != before.produced + 8 or not Flight.new().restore(cold.snapshot())))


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

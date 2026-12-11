extends SceneTree

const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const DESTINATION := 1
const GOOD := "ore"
const QUANTITY := 4

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_owned_voyage()
	for message: String in _failures:
		printerr(message)
	print("Player transport voyage: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_owned_voyage() -> void:
	var pilot := Flight.new()
	pilot.credits = 12000
	if not _expect(pilot.shipyard_action("catalog_purchase", "outline"), "Buy a real second hull from the original yard"):
		return
	var fleet := pilot.player_transport_status()
	if not _expect(fleet.ships.size() == 1 and fleet.ships[0].available and fleet.destinations.any(
		func(row: Dictionary) -> bool: return row.id == DESTINATION), "The management panel sees a parked ship and a real local port"):
		return
	var slot := str(fleet.ships[0].id)
	var from_before := pilot.market.stock(0, GOOD)
	var funds := pilot.credits
	var quote := pilot.player_transport_quote(slot, DESTINATION, GOOD, QUANTITY)
	if not _expect(quote.allowed and pilot.player_transport_dispatch(slot, DESTINATION, GOOD, QUANTITY)
		and pilot.market.stock(0, GOOD) == from_before - QUANTITY and pilot.credits == funds - int(quote.cost),
		"The captain takes the stock off a real market and charges the quoted total once"):
		return
	_expect(pilot.ship.hull_id == "outline" and not pilot.shipyard_action("sell", slot)
		and not pilot.shipyard_action("switch", slot) and not pilot.player_transport_dispatch(slot, DESTINATION, GOOD, QUANTITY),
		"The player's active vessel stays independent and the booked hull cannot be sold, switched or booked twice")
	_expect(pilot.service_action("player_transport_cancel") and not pilot.service_action("player_transport_cancel")
		and pilot.market.stock(0, GOOD) == from_before and pilot.player_transport_status().orders[0].phase == "cancelled",
		"Cancellation before departure returns exactly one shipment to the origin market")
	if not _expect(pilot.player_transport_dispatch(slot, DESTINATION, GOOD, QUANTITY) and Fixture.launch(pilot),
		"The next booking can continue while the pilot leaves the port"):
		return
	var order: Dictionary = pilot.player_transport_status().orders[0]
	pilot._advance_world_calendar(maxf(0.0, float(order.next_at) - pilot.orbit_time) + 0.1)
	var underway: Dictionary = pilot.player_transport_status().orders[0]
	if not _expect(underway.phase == "transit" and underway.cargo_remaining == QUANTITY and pilot.docked < 0,
		"The remote vessel departs independently with its own cargo while the pilot is in flight"):
		return
	var cold := Flight.new()
	if not _expect(Session.save_state(pilot.snapshot()) == OK and cold.restore(Session.load_state())
		and cold.player_transport_status().orders[0] == underway,
		"A disk reload preserves the cargo, fuel, captain, phase and next due time"):
		return
	var fake := cold.snapshot()
	fake.ship_hangar.rows.clear()
	var state := cold.snapshot()
	_expect(not cold.restore(fake) and cold.snapshot() == state,
		"A busy order without its owned hull cannot be loaded")
	var cash_before := cold.credits
	cold._advance_world_calendar(maxf(0.0, float(underway.next_at) - cold.orbit_time) + 0.1)
	var returning: Dictionary = cold.player_transport_status().orders[0]
	if not _expect(returning.phase == "returning" and int(returning.revenue) > 0
		and cold.credits == cash_before + int(returning.revenue) and int(returning.cargo_remaining) == 0,
		"Delivery generates a single real sale and starts the return leg"):
		return
	cold._advance_world_calendar(maxf(0.0, float(returning.next_at) - cold.orbit_time) + 0.1)
	var completed: Dictionary = cold.player_transport_status().orders[0]
	_expect(completed.phase == "completed" and not completed.busy and completed.current_port == 0
		and cold.shipyard_storage()[0].port == 0 and cold.credits == cash_before + int(completed.revenue),
		"The hull returns to its actual berth, with no second payout after arrival")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

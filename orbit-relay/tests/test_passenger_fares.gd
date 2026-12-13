extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Finance := preload("res://scripts/state_finance.gd")
const Passengers := preload("res://scripts/passengers.gd")
const SessionIO := preload("res://scripts/session_io.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_terms_and_arrival()
	_test_refunds()
	_test_compatibility()
	_test_wallet_limit()
	print("Passenger fares: %d checks, %d failures" % [_checks, _failures.size()])
	for failure in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_terms_and_arrival() -> void:
	var book := Passengers.new()
	var original := book.snapshot()
	for percent: int in [-1, 1, 30, 75, 101]:
		_expect(Passengers.offer(0, 1, false, percent).is_empty()
			and not book.begin(0, 1, 0.0, false, percent).ok and book.snapshot() == original,
			"Unknown percentage %d cannot start a booking" % percent)
	for percent: int in [50, 100]:
		var quote := Passengers.offer(0, 1, false, percent)
		_expect(quote.required_reputation == (2 if percent == 50 else 6)
			and not book.begin(0, 1, 0.0, false, percent).ok and book.snapshot() == original,
			"High advance %d is visible but unavailable to a new pilot" % percent)
	_expect(not book.begin(0, 1, Passengers.MAX_EPOCH).ok
		and not book.begin(0, 10, Passengers.MAX_EPOCH, true, 0).ok and book.snapshot() == original,
		"Both classes refuse to create a deadline beyond the calendar")
	var epoch := 0.0
	for percent: int in [0, 50, 25, 100]:
		var premium := percent == 100
		var destination := 10 if premium else 1
		var quote := Passengers.offer(0, destination, premium, percent)
		var accepted := book.begin(0, destination, epoch, premium, percent)
		if not _expect(accepted.ok and accepted.credits == floori(quote.fare * percent / 100.0)
			and book.status(epoch).advance_percent == percent and book.status(epoch).advance == accepted.credits,
			"Advance %d is paid once on boarding" % percent):
			return
		var saved := book.snapshot()
		var loaded := Passengers.new()
		_expect(loaded.restore(JSON.parse_string(JSON.stringify(saved)), epoch)
			and loaded.snapshot() == saved and not loaded.begin(0, 1, epoch).ok,
			"Active advance %d survives JSON without a second payout" % percent)
		if percent != 25:
			_expect(not loaded.restore(saved, epoch, Catalog.SITE_ID_LIMIT, true, false),
				"Unknown passenger terms cannot enter older schemas")
			var forged := saved.duplicate(true)
			forged.advance_amount += 1
			_expect(not loaded.restore(forged, epoch) and loaded.snapshot() == saved, "A forged advance is rejected atomically")
			forged = saved.duplicate(true)
			forged.advance_percent = 15
			_expect(not loaded.restore(forged, epoch) and loaded.snapshot() == saved, "Only advertised percentages may be restored")
			if percent >= 50:
				forged = saved.duplicate(true)
				forged.reputation = quote.required_reputation - 1
				_expect(not loaded.restore(forged, epoch) and loaded.snapshot() == saved, "An active advance requires its reputation")
		epoch += 10.0
		var settled := loaded.discharge(destination, epoch, int(accepted.credits))
		_expect(settled.ok and int(accepted.credits) + int(settled.credits) == int(quote.fare)
			and not loaded.discharge(destination, epoch, 0).ok,
			"Timely arrival at %d percent pays one full fare overall" % percent)
		book = loaded
	_expect(book.status(epoch).completed == 4 and book.status(epoch).reputation == 8,
		"All four payment schedules award equal reputation on timely arrival")


func _test_refunds() -> void:
	var flight := Flight.new()
	flight.credits = 0
	_expect(not flight.passenger_accept(1, false, 50) and flight.passenger_board(false, 67).is_empty(),
		"Both the live board and booking entry point validate payment terms")
	for _trip in range(3):
		if not _expect(flight.passenger_accept(1, false, 0) and _arrive_local(flight) and flight.passenger_discharge(),
				"A local paid-on-arrival trip builds real reputation"):
			return
		if _trip < 2:
			if not _expect(_arrive_local(flight, 0), "Return to the issuing berth"):
				return
	if not _expect(flight.passenger_status().reputation == 6 and _arrive_local(flight, 0)
			and flight.passenger_accept(10, false, 100), "Three trips qualify for the full interstellar advance"):
		return
	var ticket := flight.passenger_status()
	var path := "user://passenger-fare.json"
	var cold := Flight.new()
	if not _expect(ticket.fare == ticket.advance and ticket.advance > 225 and SessionIO.save_state(flight.snapshot(), path) == OK
			and cold.restore(SessionIO.load_state(path)) and cold.passenger_status().advance_percent == 100,
			"The full advance and named berth survive an actual voyage file"):
		return
	cold.credits = 1
	if not _expect(cold.passenger_discharge() and cold.credits == 0 and cold.passenger_status().debt == int(ticket.advance) - 1
			and not cold.passenger_accept(1, false, 0) and not cold.passenger_discharge(),
			"Canceling with an already spent advance records one debt and blocks new rides"):
		return
	var saved := cold.snapshot()
	var forged := saved.duplicate(true)
	forged.passengers.debt = int(ticket.advance) + 1
	_expect(not cold.restore(forged) and cold.snapshot() == saved, "Debt cannot exceed the recorded ticket's advance")
	forged = saved.duplicate(true)
	forged.passengers.erase("debt_ticket")
	_expect(not cold.restore(forged), "Debt beyond the legacy limit needs the original fare")
	var reloaded := Flight.new()
	if not _expect(reloaded.restore(saved) and reloaded.passenger_status().debt == int(ticket.advance) - 1,
			"Large debts survive a cold reload"):
		return
	reloaded.credits = 300
	_expect(reloaded.passenger_repay() and reloaded.credits == 0 and reloaded.restore(reloaded.snapshot())
		and reloaded.passenger_status().debt == int(ticket.advance) - 301, "Partial repayment survives another load")
	reloaded.credits = int(ticket.advance)
	_expect(reloaded.passenger_repay() and reloaded.credits == 301 and not reloaded.passenger_repay()
		and not reloaded.snapshot().passengers.has("debt_ticket") and reloaded.passenger_accept(1, false, 50),
		"Final repayment clears the receipt without taking more than owed")
	var model := reloaded.passengers
	var advance := int(model.status(0.0).advance)
	var deadline := float(model.status(0.0).deadline)
	var late := model.discharge(1, deadline, advance)
	_expect(late.ok and late.credits == -advance and model.status(deadline).late == 1
		and model.status(deadline).debt == 0, "Arrival on the exact deadline refunds the agreed half fare")
	_expect(model.begin(0, 1, deadline, false, 0).ok and model.discharge(0, deadline, 0).credits == 0
		and model.status(deadline).debt == 0, "Canceling a pay-on-arrival booking never creates debt")


func _test_compatibility() -> void:
	var old := Passengers.new()
	var accepted := old.begin(0, Catalog.LUNAR_OUTPOST_PORT, 0.0, true)
	var snapshot := old.snapshot()
	var model := Passengers.new()
	_expect(accepted.credits == 225 and not snapshot.has("advance_percent")
		and model.restore(snapshot, 0.0, Catalog.SITE_ID_LIMIT, true, false) and model.status(0.0).advance_percent == 25,
		"Legacy premium journeys preserve their 225-credit ceiling and original save fields")
	_expect(model.discharge(Catalog.LUNAR_OUTPOST_PORT, 1.0, 225).credits == int(old.status(0.0).fare) - 225,
		"Legacy premium tickets pay exactly the remaining fare")
	var debt := Passengers.new().snapshot()
	debt.debt = 225
	_expect(model.restore(debt, 0.0, Catalog.SITE_ID_LIMIT, true, false) and model.repay(225).credits == -225,
		"Legacy debts can be settled without a receipt")
	debt.debt = 226
	_expect(not model.restore(debt, 0.0, Catalog.SITE_ID_LIMIT, true, false), "Legacy debt validation remains bounded")


func _test_wallet_limit() -> void:
	var flight := Flight.new()
	flight.credits = Finance.MAX_CREDITS
	var full := flight.snapshot()
	_expect(not flight.passenger_accept(1) and flight.snapshot() == full and flight.restore(full),
		"Ordinary boarding cannot overflow a full wallet or break saving")
	_expect(flight.passenger_accept(1, false, 0) and flight.credits == Finance.MAX_CREDITS and flight.passenger_discharge(),
		"A zero advance is possible even at the exact wallet limit")
	var quote := Passengers.offer(0, 1)
	flight.credits -= int(quote.advance)
	if not _expect(flight.passenger_accept(1) and flight.credits == Finance.MAX_CREDITS and _arrive_local(flight),
			"The exact maximum after a standard advance remains a valid save"):
		return
	var before := flight.snapshot()
	_expect(not flight.passenger_status().can_discharge and not flight.passenger_discharge()
		and not flight.passengers.discharge(1, flight.orbit_time, flight.credits).ok
		and flight.snapshot() == before and flight.restore(before),
		"Both the simulation and the ticket refuse an overflowing arrival payout without losing the booking")
	flight.credits -= int(quote.fare) - int(quote.advance)
	_expect(flight.passenger_discharge() and flight.credits == Finance.MAX_CREDITS
		and flight.restore(flight.snapshot()) and not flight.passenger_discharge(),
		"Making exactly enough room allows one final payout and a valid reload")


func _arrive_local(flight: Flight, port := 1) -> bool:
	var state := flight.snapshot()
	state.target = port
	state.docked = port
	state.planned_target = -1
	var contact := flight.docking_position(port)
	state.position = [contact.x, contact.y, contact.z]
	state.velocity = [0.0, 0.0, 0.0]
	state.dock_access = Flight.new().dock_access.snapshot()
	return flight.restore(state)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

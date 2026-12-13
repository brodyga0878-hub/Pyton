extends SceneTree

const Finance := preload("res://scripts/state_finance.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const SMALL := "bank_deposit_small"
const LARGE := "bank_deposit_large"
const CLOSE := "bank_withdraw"
var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	_voyage()
	_credit_and_early_close()
	_invalid_accounts()
	_liquidity()
	for failure in failures:
		printerr(failure)
	print("Bank deposits: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _voyage() -> void:
	var pilot := Flight.new()
	pilot.credits = 550
	var total := pilot.credits + int(pilot.state_finance_status().bank_reserve)
	var initial := pilot.snapshot()
	var quote := pilot.service_offer(LARGE)
	_expect(quote.allowed and quote.cost == 500 and quote.total == 520 and pilot.snapshot() == initial, "Pure quote")
	_expect(pilot.service_action(LARGE) and pilot.credits == 50 and not pilot.service_action(SMALL)
		and not pilot.service_action("bank_borrow"), "One funded deposit, mutually exclusive with debt")
	var account: Dictionary = pilot.state_finance_status().deposit
	_expect(account.active and not account.mature and account.reserved == 520 and account.due == 1200.0
		and pilot.credits + pilot.state_finance_status().bank_reserve == total, "Principal moves to the bank")
	_expect(pilot.toggle_time_pause(), "Pause the game clock")
	pilot.update(4000.0, Vector2.ZERO, 0.0, false, false)
	_expect(not pilot.state_finance_status().deposit.mature and pilot.orbit_time == 0.0 and pilot.toggle_time_pause(),
		"Paused time earns nothing")
	_expect(pilot.wait_on_calendar(1199.5), "Use the normal fast calendar")
	pilot.update(2.0, Vector2.ZERO, 0.0, false, false)
	_expect(pilot.orbit_time == 1199.5 and pilot.service_offer(CLOSE).cost == 500, "Half a second early")
	var path := "user://deposit.json"
	var cold := Flight.new()
	_expect(Session.save_state(pilot.snapshot(), path) == OK and cold.restore(Session.load_state(path))
		and cold.state_finance_status().deposit == account, "Read the actual pending deposit from disk")
	cold._advance_world_calendar(0.5)
	_expect(cold.state_finance_status().deposit.mature and cold.service_offer(CLOSE).cost == 520
		and cold.status_event == "bank_matured", "Clock boundary makes interest claimable and raises the reminder")
	var due := cold.snapshot()
	_expect(pilot.restore(due) and pilot.credits == cold.credits, "Loading a matured term pays nothing automatically")
	pilot._advance_world_calendar(2400.0)
	var cash := pilot.credits
	_expect(pilot.service_action(CLOSE) and pilot.credits == cash + 520 and not pilot.service_action(CLOSE),
		"Late collection is single-use and has no compound interest")
	var status := pilot.state_finance_status()
	_expect(not status.deposit.active and status.deposit.interest_paid == 20
		and status.bank_reserve == Finance.BANK_OPENING_RESERVE - 20, "Bank cash funds the payout")
	_expect(cold.restore(pilot.snapshot()) and not cold.service_action(CLOSE)
		and cold.state_finance_status().deposit.interest_paid == 20, "No duplicate claim after reload")
	_expect(cold.service_action(SMALL) and cold.dock_action() and not cold.service_action(CLOSE),
		"A departing ship loses access to the teller")


func _credit_and_early_close() -> void:
	var p := Flight.new()
	p.credits = 99
	_expect(not p.service_action(SMALL) and not p.service_action(CLOSE), "Insufficient balance")
	_expect(p.service_action("bank_borrow") and not p.service_action(SMALL)
		and p.service_action("bank_payoff") and p.credits == 69 and not p.service_action("bank_payoff"),
		"One-touch payoff debits the outstanding amount exactly once")
	_expect(p.service_action("bank_borrow"), "Reopen a loan")
	p.credits = 5
	_expect(not p.service_action("bank_payoff") and p.credits == 5 and p.service_action("bank_repay")
		and p.state_finance_status().remaining == 325, "No silent partial payment for payoff")
	p.credits = 1000
	_expect(p.service_action("bank_payoff") and p.service_action(SMALL), "Open after repayment")
	p._advance_world_calendar(1.5)
	_expect(p.service_action(CLOSE) and p.credits == 675 and p.state_finance_status().deposit.interest_paid == 0,
		"Early withdrawal returns principal only")
	_expect(p.service_action(SMALL), "Restart a fresh term")
	p.credits = Finance.MAX_CREDITS
	var full := p.snapshot()
	_expect(not p.service_action(CLOSE) and p.snapshot() == full, "A full wallet cannot destroy the deposit")
	p.credits = Finance.MAX_CREDITS - 104
	p._advance_world_calendar(1200.0)
	_expect(p.service_action(CLOSE) and p.credits == Finance.MAX_CREDITS and Flight.new().restore(p.snapshot()),
		"The last admissible payout remains loadable")


func _invalid_accounts() -> void:
	var old := Flight.new().snapshot()
	old.schema = 86
	old.state_finance.version = 1
	old.state_finance.erase("deposit")
	var p := Flight.new()
	_expect(p.restore(old) and not p.state_finance_status().deposit.active, "Pre-87 migration")
	old.schema = Flight.SAVE_SCHEMA
	_expect(not p.restore(old), "New saves require the deposit record")
	p.credits = 500
	_expect(p.service_action(SMALL), "Fund the baseline")
	var baseline := p.snapshot()
	for pair: Array in [["principal", 50], ["principal", "100"], ["closed_at", 1.0], ["paid", 20],
			["opened_at", -0.5], ["opened_at", 0.1], ["principal", 0], ["bad", 0]]:
		var bad := baseline.duplicate(true)
		bad.state_finance.deposit[pair[0]] = pair[1]
		_expect(not p.restore(bad) and p.snapshot() == baseline, "Atomic rejection of %s" % [pair])
	var bad := baseline.duplicate(true)
	bad.state_finance.loan = {"principal": 300, "paid": 0, "opened_at": 0.0, "paid_at": -1.0}
	_expect(not p.restore(bad) and p.snapshot() == baseline, "Cannot borrow against a locked term")
	var bank := Finance.new()
	_expect(not bank.deposit_quote(SMALL, Finance.MAX_EPOCH - 1.0, 100).allowed, "Deadline must fit")
	_expect(not bank.deposit_action("unknown", 0.0, 500).ok, "Unknown product rejected")


func _liquidity() -> void:
	var bank := Finance.new()
	var epoch := 0.0
	for term in range(60):
		_expect(bank.deposit_action(LARGE, epoch, 500).ok, "Fund term %d" % term)
		epoch += Finance.DEPOSIT_TERM
		_expect(bank.deposit_action(CLOSE, epoch, 0).credit_delta == 520, "Settle term %d" % term)
	_expect(not bank.deposit_action(SMALL, epoch, 100).ok and bank.status(epoch).bank_reserve == 1200,
		"The finite bank keeps its lending floor")
	_expect(bank.issue_loan(300, epoch, 0).ok and Finance.new().restore(bank.snapshot(), epoch)
		and bank.repay_loan(330, epoch, 330).ok and bank.deposit_action(LARGE, epoch, 500).ok,
		"Real loan income replenishes future deposit interest")


func _expect(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures.append(message)

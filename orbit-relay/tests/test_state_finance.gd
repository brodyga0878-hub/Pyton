extends SceneTree

const Finance := preload("res://scripts/state_finance.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_public_payment()
	_test_rollover_and_restore()
	_test_trade_income()
	_test_loan()
	for message in _failures:
		printerr(message)
	print("State treasury and commercial bank: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_public_payment() -> void:
	var finance := Finance.new()
	var wallet := 84
	var baseline := finance.status(0.0)
	_expect(baseline.treasuries[0].balance == Finance.INITIAL_TREASURY
		and baseline.treasuries[1].balance == Finance.INITIAL_TREASURY, "Each government has a distinct initial treasury")
	var before := finance.snapshot()
	var quote := finance.supply_quote(1, 150, 12, wallet, "industry-1")
	_expect(quote.allowed and quote.net == 138 and finance.snapshot() == before, "The quote previews a duty without moving funds")
	var payment := finance.settle_supply(1, 150, 12, wallet, 2.5, "industry-1")
	wallet += int(payment.credit_delta)
	var current := finance.status(2.5)
	var velar: Dictionary = current.treasuries[1]
	_expect(payment.ok and payment.receipt.net == 138 and payment.receipt.duty == 12
		and payment.receipt.epoch == 2.5 and payment.receipt.reference == "industry-1", "Settlement issues the complete public receipt")
	_expect(wallet == 222 and velar.balance == Finance.INITIAL_TREASURY - 150 + 12
		and velar.payouts == 150 and velar.tariffs == 12 and velar.last_reference == "industry-1",
		"The state budgets the gross order, keeps the tariff and pays only the net amount")
	_expect(wallet + velar.balance + current.treasuries[0].balance + current.bank_reserve
		== 84 + Finance.INITIAL_TREASURY * 2 + Finance.BANK_OPENING_RESERVE, "Settlement conserves all credits across the institutions and wallet")
	before = finance.snapshot()
	for attempt: Array in [
		[1, 150, 12, wallet, 3.0, "industry-1"],
		[0, 150, 12, wallet, 3.0, "industry-1"],
		[1, Finance.INITIAL_TREASURY, 20, wallet, 3.0, "industry-2"],
		[1, 10, 10, wallet, 3.0, "industry-2"],
		[-1, 10, 2, wallet, 3.0, "industry-2"],
		[0, 10, 2, -1, 3.0, "industry-2"],
		[0, 10, 2, Finance.MAX_CREDITS, 3.0, "industry-2"],
		[0, 10, 2, wallet, 3.0, "industry-02"],
		[0, 10, 2, wallet, 1.0, "industry-2"],
	]:
		var result := finance.settle_supply(attempt[0], attempt[1], attempt[2], attempt[3], attempt[4], attempt[5])
		_expect(not result.ok and result.credit_delta == 0 and finance.snapshot() == before, "Invalid settlement cannot alter funds or receipts: %s" % [attempt])


func _test_rollover_and_restore() -> void:
	var finance := Finance.new()
	var wallet := 0
	for sequence in range(1, Finance.RECEIPT_LIMIT + 6):
		var result := finance.settle_supply(sequence % 2, 20, 3, wallet, float(sequence), "industry-%d" % sequence)
		if not _expect(result.ok, "Budget permits order %d" % sequence):
			return
		wallet += int(result.credit_delta)
	var status := finance.status(30.0)
	_expect(status.tariffs.size() == Finance.RECEIPT_LIMIT and status.tariffs[0].reference == "industry-6",
		"The journal retains the most recent receipts and compacts old ones")
	_expect(status.treasuries[0].tariffs == 30 and status.treasuries[1].tariffs == 33
		and status.treasuries[0].payouts == 200 and status.treasuries[1].payouts == 220,
		"Compaction preserves gross payouts and tariff receipts of each authority")
	_expect(status.treasuries[0].balance + status.treasuries[1].balance + wallet == Finance.INITIAL_TREASURY * 2,
		"Ledger compaction preserves treasury balances exactly")
	var before := finance.snapshot()
	var cold := Finance.new()
	_expect(cold.restore(JSON.parse_string(JSON.stringify(before)), 30.0) and cold.snapshot() == before,
		"JSON preserves the exact ordered finance ledger")
	_expect(not cold.settle_supply(1, 20, 3, wallet, 31.0, "industry-2").ok and cold.snapshot() == before,
		"The same receipt cannot be reused after it has left the recent journal")
	for change in ["duplicate", "overspend", "future", "archive_value", "wrong_type"]:
		var bad := before.duplicate(true)
		match change:
			"duplicate": bad.receipts[1].reference = bad.receipts[0].reference
			"overspend": bad.receipts[0].gross = Finance.INITIAL_TREASURY
			"future": bad.receipts.back().epoch = 31.0
			"archive_value": bad.archived[0].tariffs = bad.archived[0].payouts
			"wrong_type": bad.receipts[0].authority = "0"
		_expect(not cold.restore(bad, 30.0) and cold.snapshot() == before, "Rejected finance ledger preserves previous state: %s" % change)


func _test_trade_income() -> void:
	var finance := Finance.new()
	var baseline := finance.snapshot()
	_expect(finance.set_trade_income(31, 44) and finance.snapshot() == baseline,
		"Customs totals come from carrier ledgers and leave the finance save layout intact")
	var funded := finance.status(0.0)
	_expect(funded.treasuries[0].customs_income == 31 and funded.treasuries[1].customs_income == 44
		and funded.treasuries[0].balance == Finance.INITIAL_TREASURY + 31
		and funded.treasuries[1].balance == Finance.INITIAL_TREASURY + 44
		and funded.treasuries[1].tariffs == 0 and funded.bank_reserve == Finance.BANK_OPENING_RESERVE,
		"Each authority receives its own customs income separately from public supply duty and bank cash")
	_expect(finance.set_trade_income(31, 44) and not finance.set_trade_income(30, 45)
		and not finance.set_trade_income(32, -1) and not finance.set_trade_income(32, Finance.MAX_TRADE_INCOME + 1)
		and finance.status(0.0) == funded,
		"Reapplying cumulative fees is idempotent and invalid pairs change neither treasury")
	var gross := Finance.INITIAL_TREASURY + 40
	var first := finance.settle_supply(1, gross, 24, 0, 1.0, "industry-1")
	_expect(first.ok and first.receipt.net == gross - 24 and finance.status(1.0).treasuries[1].balance == 28,
		"Collected fees can fund an actual public order above the opening balance")
	var json: Variant = JSON.parse_string(JSON.stringify(finance.snapshot()))
	var cold := Finance.new()
	_expect(not cold.restore(json, 1.0) and not cold.restore(json, 1.0, 44, 31)
		and cold.snapshot() == baseline,
		"The funded order cannot be restored without income or against the other treasury's income")
	_expect(cold.restore(json, 1.0, 31, 44) and cold.status(1.0) == finance.status(1.0),
		"A linked reload reconstructs the exact public balance, original duty and separate customs totals")
	for sequence in range(2, Finance.RECEIPT_LIMIT + 2):
		if not _expect(finance.settle_supply(1, 1, 0, 0, float(sequence), "industry-%d" % sequence).ok,
			"Remaining public funds can be spent after order %d" % sequence):
			return
	var settled := finance.snapshot()
	var epoch := float(Finance.RECEIPT_LIMIT + 1)
	_expect(int(settled.archived[1].payouts) == gross and not cold.restore(settled, epoch),
		"A compacted receipt still requires its linked customs income")
	_expect(cold.restore(settled, epoch, 31, 44) and cold.status(epoch) == finance.status(epoch)
		and cold.status(epoch).treasuries[1].balance == 28 - Finance.RECEIPT_LIMIT,
		"Income-funded orders remain valid after they leave the recent journal")
	var before := cold.status(epoch)
	_expect(not cold.restore(settled, epoch, 32, -1) and cold.status(epoch) == before
		and cold.snapshot() == settled, "Failed restore preserves both paired balances and the receipt history")


func _test_loan() -> void:
	var finance := Finance.new()
	var wallet := 0
	var start := 5.5
	var before := finance.snapshot()
	_expect(not finance.issue_loan(49, start, wallet).ok and not finance.issue_loan(1201, start, wallet).ok
		and not finance.issue_loan(51, Finance.MAX_EPOCH, wallet).ok
		and not finance.issue_loan(51, start, Finance.MAX_CREDITS).ok and finance.snapshot() == before,
		"Invalid principal, calendar and wallet values cannot draw on the bank")
	var quote := finance.loan_quote(51, start, wallet)
	_expect(quote.allowed and quote.interest == 6 and quote.total == 57 and quote.due == start + Finance.LOAN_TERM,
		"The quoted due date and rounded fixed interest are disclosed before issue")
	var loan := finance.issue_loan(51, start, wallet)
	wallet += int(loan.credit_delta)
	var state := finance.status(start)
	_expect(loan.ok and wallet == 51 and state.remaining == 57 and state.loan_active
		and state.bank_reserve == Finance.BANK_OPENING_RESERVE - 51, "The first disbursement comes from finite bank cash")
	var paid := finance.repay_loan(20, start + 1.0, wallet)
	wallet += int(paid.credit_delta)
	_expect(paid.ok and wallet == 31 and finance.status(start + 1.0).remaining == 37
		and finance.status(start + 1.0).bank_reserve == Finance.BANK_OPENING_RESERVE - 31,
		"A partial repayment reduces the debt and returns the same amount to the bank")
	var due := float(quote.due)
	_expect(not finance.status(due - 0.001).overdue and finance.status(due).overdue,
		"The loan becomes overdue at the exact agreed epoch")
	_expect(finance.status(due + 7200.0).remaining == 37 and not finance.issue_loan(50, due, wallet).ok,
		"An overdue loan blocks another draw and does not compound")
	before = finance.snapshot()
	var cold := Finance.new()
	_expect(cold.restore(JSON.parse_string(JSON.stringify(before)), due) and cold.snapshot() == before
		and cold.status(due).overdue, "A partially repaid loan resumes with the same due date and cash")
	for change in ["overpaid", "future", "earned_interest", "wrong_date_type"]:
		var bad := before.duplicate(true)
		match change:
			"overpaid": bad.loan.paid = 58
			"future": bad.loan.opened_at = due + 1.0
			"earned_interest": bad.earned_interest = Finance.MAX_CREDITS
			"wrong_date_type": bad.loan.paid_at = "now"
		_expect(not cold.restore(bad, due) and cold.snapshot() == before, "Rejected loan data is atomic: %s" % change)
	var capped := cold.repay_loan(100, due + 1.0, wallet)
	_expect(capped.ok and capped.credit_delta == -31 and capped.remaining == 6,
		"A repayment cannot exceed the pilot's actual available credits")
	var final_payment := cold.repay_loan(100, due + 2.0, 20)
	_expect(final_payment.ok and final_payment.credit_delta == -6 and not cold.status(due + 2.0).loan_active
		and cold.status(due + 2.0).bank_reserve == Finance.BANK_OPENING_RESERVE + 6,
		"The final repayment stops at the outstanding debt and clears overdue status")
	var next := cold.issue_loan(50, due + 3.0, 14)
	_expect(next.ok and cold.status(due + 3.0).bank_reserve == Finance.BANK_OPENING_RESERVE + 6 - 50,
		"A later loan carries forward exactly the interest earned on the previous loan")
	_expect(finance.restore(cold.snapshot(), due + 3.0) and finance.status(due + 3.0) == cold.status(due + 3.0),
		"The reserve and new repayment schedule remain invariant on restore")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

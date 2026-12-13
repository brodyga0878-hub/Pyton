extends RefCounted
## Public supply payments and one commercial loan in common credits.
## The flight simulation applies each successful wallet change to the pilot once.

const Factions := preload("res://scripts/faction_fronts.gd")
const VERSION := 1
const MAX_CREDITS := 1000000000
const MAX_EPOCH := 3155760000.0
const INITIAL_TREASURY := 4800
const MAX_PUBLIC_TOTAL := INITIAL_TREASURY * INITIAL_TREASURY
const MAX_TRADE_INCOME := 10000
const RECEIPT_LIMIT := 16
const BANK_NAME := "Расчётный банк"
const BANK_OPENING_RESERVE := 2400
const MINIMUM_PRINCIPAL := 50
const MAXIMUM_PRINCIPAL := 1200
const INTEREST_PERCENT := 10
const LOAN_TERM := 900.0
const REFERENCE_PREFIX := "industry-"

const SAVE_FIELDS := ["version", "archived", "receipts", "earned_interest", "loan"]
const ARCHIVE_FIELDS := ["payouts", "tariffs", "sequence", "epoch"]
const RECEIPT_FIELDS := ["reference", "authority", "gross", "duty", "epoch"]
const LOAN_FIELDS := ["principal", "paid", "opened_at", "paid_at"]

var _archived: Array[Dictionary] = [_empty_archive(), _empty_archive()]
var _receipts: Array[Dictionary] = []
var _earned_interest := 0
var _loan := {}
var _trade_income: Array[int] = [0, 0]


func set_trade_income(helion: int, velar: int) -> bool:
	if not _valid_trade_income(helion, velar) or helion < _trade_income[0] or velar < _trade_income[1]:
		return false
	# Settled trade receipts own these totals. Reapplying them cannot collect fees twice.
	_trade_income = [helion, velar]
	return true


func supply_quote(authority: int, gross: int, duty: int, wallet: int, reference: String) -> Dictionary:
	var treasury := _treasury(authority)
	var quote := {"ok": false, "allowed": false, "reason": "", "authority": authority,
		"gross": gross, "duty": duty, "net": 0, "treasury": int(treasury.get("balance", 0))}
	var sequence := _sequence(reference)
	if treasury.is_empty() or sequence == 0 or gross < 1 or duty < 0 or duty >= gross:
		quote.reason = "Не удалось подтвердить условия государственного заказа."
	elif not _receipts.is_empty() and sequence <= _sequence(_receipts.back().reference):
		quote.reason = "Эта накладная уже закрыта."
	elif gross > int(treasury.balance):
		quote.reason = "В казне заказчика недостаточно средств."
	elif wallet < 0 or wallet > MAX_CREDITS - (gross - duty):
		quote.reason = "На счету пилота нет места для выплаты."
	else:
		quote.ok = true
		quote.allowed = true
		quote.net = gross - duty
	return quote


func settle_supply(authority: int, gross: int, duty: int, wallet: int, epoch: float, reference: String) -> Dictionary:
	var quote := supply_quote(authority, gross, duty, wallet, reference)
	if not quote.ok:
		return _failure(quote.reason)
	if not _epoch(epoch) or (not _receipts.is_empty() and epoch < float(_receipts.back().epoch)):
		return _failure("Некорректное время расчёта по накладной.")
	var receipt := {"reference": reference, "authority": authority, "gross": gross, "duty": duty, "epoch": epoch}
	_receipts.append(receipt)
	if _receipts.size() > RECEIPT_LIMIT:
		var previous: Dictionary = _receipts.pop_front()
		var archive := _archived[int(previous.authority)]
		archive.payouts += int(previous.gross)
		archive.tariffs += int(previous.duty)
		archive.sequence = _sequence(previous.reference)
		archive.epoch = float(previous.epoch)
	var net := int(quote.net)
	return {"ok": true, "reason": "", "credit_delta": net, "receipt": _public_receipt(receipt),
		"event": "state_supply_paid", "message": "Выплачено %d кр. Пошлина %d кр. зачислена в казну заказчика." % [net, duty]}


func loan_quote(principal: int, epoch: float, wallet: int) -> Dictionary:
	var reserve := _bank_reserve()
	var quote := {"ok": false, "allowed": false, "reason": "", "principal": principal,
		"interest": 0, "total": 0, "due": -1.0, "bank_reserve": reserve}
	if principal < MINIMUM_PRINCIPAL or principal > MAXIMUM_PRINCIPAL:
		quote.reason = "Размер кредита должен быть от %d до %d кр." % [MINIMUM_PRINCIPAL, MAXIMUM_PRINCIPAL]
		return quote
	quote.interest = _loan_interest(principal)
	quote.total = principal + int(quote.interest)
	if not _epoch(epoch) or epoch + LOAN_TERM > MAX_EPOCH or epoch < float(_loan.get("paid_at", -1.0)):
		quote.reason = "Недостаточно времени игрового календаря до погашения."
	elif _remaining() > 0:
		quote.reason = "Погасите действующий кредит прежде, чем брать новый."
	elif wallet < 0 or wallet > MAX_CREDITS - principal:
		quote.reason = "На счету пилота нет места для выдачи кредита."
	elif reserve < principal or reserve > MAX_CREDITS - int(quote.interest):
		quote.reason = "Банк не может выдать кредит из доступного резерва."
	else:
		quote.ok = true
		quote.allowed = true
		quote.due = epoch + LOAN_TERM
	return quote


func issue_loan(principal: int, epoch: float, wallet: int) -> Dictionary:
	var quote := loan_quote(principal, epoch, wallet)
	if not quote.ok:
		return _failure(quote.reason)
	if not _loan.is_empty():
		_earned_interest += _loan_interest(int(_loan.principal))
	_loan = {"principal": principal, "paid": 0, "opened_at": epoch, "paid_at": -1.0}
	return {"ok": true, "reason": "", "credit_delta": principal, "total": quote.total, "due": quote.due,
		"event": "bank_loan_issued", "message": "Выдано %d кр. Полная сумма к возврату %d кр." % [principal, int(quote.total)]}


func repay_loan(amount: int, epoch: float, wallet: int) -> Dictionary:
	var remaining := _remaining()
	if remaining == 0:
		return _failure("Нет действующего кредита.")
	if amount <= 0 or wallet <= 0 or wallet > MAX_CREDITS or not _epoch(epoch) \
			or epoch < maxf(float(_loan.opened_at), float(_loan.paid_at)):
		return _failure("Не удалось подтвердить платёж по кредиту.")
	var payment := mini(amount, mini(wallet, remaining))
	_loan.paid += payment
	_loan.paid_at = epoch
	return {"ok": true, "reason": "", "credit_delta": -payment, "remaining": remaining - payment,
		"event": "bank_loan_paid", "message": "Уплачено %d кр. Остаток кредита %d кр." % [payment, remaining - payment]}


func status(epoch: float) -> Dictionary:
	var remaining := _remaining()
	var principal := int(_loan.get("principal", 0))
	var interest := _loan_interest(principal)
	var due := float(_loan.opened_at) + LOAN_TERM if _loan.has("opened_at") else -1.0
	var treasuries: Array[Dictionary] = []
	for authority in range(_archived.size()):
		var treasury := _treasury(authority)
		var sequence := int(treasury.sequence)
		treasury.authority = authority
		treasury.name = Factions.faction_name(authority)
		treasury.last_reference = REFERENCE_PREFIX + str(sequence) if sequence > 0 else ""
		treasury.erase("sequence")
		treasuries.append(treasury)
	var receipts: Array[Dictionary] = []
	for receipt in _receipts:
		receipts.append(_public_receipt(receipt))
	return {"bank_name": BANK_NAME, "bank_reserve": _bank_reserve(), "loan_active": remaining > 0,
		"principal": principal, "interest": interest, "total": principal + interest, "paid": int(_loan.get("paid", 0)),
		"remaining": remaining, "opened_at": float(_loan.get("opened_at", -1.0)), "due": due,
		"overdue": remaining > 0 and _epoch(epoch) and epoch >= due, "minimum_principal": MINIMUM_PRINCIPAL,
		"maximum_principal": MAXIMUM_PRINCIPAL, "interest_percent": INTEREST_PERCENT, "duration": LOAN_TERM,
		"treasuries": treasuries, "tariffs": receipts}


func snapshot() -> Dictionary:
	return {"version": VERSION, "archived": _archived.duplicate(true), "receipts": _receipts.duplicate(true),
		"earned_interest": _earned_interest, "loan": _loan.duplicate()}


func restore(raw: Variant, epoch: float, helion_trade_income := 0, velar_trade_income := 0) -> bool:
	if not _valid_trade_income(helion_trade_income, velar_trade_income) or not _epoch(epoch) \
			or not _has_fields(raw, SAVE_FIELDS) or not _integer(raw.version, VERSION, VERSION):
		return false
	if not raw.archived is Array or raw.archived.size() != 2 or not raw.receipts is Array \
			or raw.receipts.size() > RECEIPT_LIMIT or not _integer(raw.earned_interest, 0, MAX_CREDITS - BANK_OPENING_RESERVE):
		return false
	var archived: Array[Dictionary] = []
	var totals: Array[Dictionary] = []
	var restored_income: Array[int] = [helion_trade_income, velar_trade_income]
	var last_epoch := 0.0
	var last_sequence := 0
	for authority in range(restored_income.size()):
		var funding := INITIAL_TREASURY + restored_income[authority]
		var entry := _read_archive(raw.archived[authority], epoch, funding)
		if entry.is_empty() or (int(entry.sequence) > 0 and raw.receipts.size() != RECEIPT_LIMIT):
			return false
		archived.append(entry)
		totals.append(entry.duplicate())
		last_epoch = maxf(last_epoch, float(entry.epoch))
		last_sequence = maxi(last_sequence, int(entry.sequence))
	if int(archived[0].sequence) > 0 and archived[0].sequence == archived[1].sequence:
		return false
	var receipts: Array[Dictionary] = []
	for value: Variant in raw.receipts:
		if not _has_fields(value, RECEIPT_FIELDS) or not _integer(value.authority, 0, 1) \
				or not value.reference is String or not _number(value.epoch, last_epoch, epoch):
			return false
		var authority := int(value.authority)
		var tally := totals[authority]
		var balance := INITIAL_TREASURY + restored_income[authority] - int(tally.payouts) + int(tally.tariffs)
		if not _integer(value.gross, 1, balance) or not _integer(value.duty, 0, int(value.gross) - 1):
			return false
		var sequence := _sequence(value.reference)
		if sequence <= last_sequence:
			return false
		tally.payouts += int(value.gross)
		tally.tariffs += int(value.duty)
		last_sequence = sequence
		last_epoch = float(value.epoch)
		receipts.append({"reference": value.reference, "authority": int(value.authority), "gross": int(value.gross),
			"duty": int(value.duty), "epoch": last_epoch})
	var bank := _read_bank(raw.loan, int(raw.earned_interest), epoch)
	if not bank.ok:
		return false
	_archived = archived
	_receipts = receipts
	_earned_interest = int(raw.earned_interest)
	_loan = bank.loan
	_trade_income = restored_income
	return true


func _treasury(authority: int) -> Dictionary:
	if authority < 0 or authority >= _archived.size():
		return {}
	var result := _archived[authority].duplicate()
	for row in _receipts:
		if int(row.authority) != authority:
			continue
		result.payouts += int(row.gross)
		result.tariffs += int(row.duty)
		result.sequence = _sequence(row.reference)
	result.customs_income = _trade_income[authority]
	result.balance = INITIAL_TREASURY + _trade_income[authority] - int(result.payouts) + int(result.tariffs)
	result.erase("epoch")
	return result


func _bank_reserve() -> int:
	return BANK_OPENING_RESERVE + _earned_interest + int(_loan.get("paid", 0)) - int(_loan.get("principal", 0))


func _remaining() -> int:
	var principal := int(_loan.get("principal", 0))
	return principal + _loan_interest(principal) - int(_loan.get("paid", 0))


static func _loan_interest(principal: int) -> int:
	return ceili(float(principal * INTEREST_PERCENT) / 100.0)


static func _empty_archive() -> Dictionary:
	return {"payouts": 0, "tariffs": 0, "sequence": 0, "epoch": 0.0}


static func _public_receipt(receipt: Dictionary) -> Dictionary:
	var row := receipt.duplicate()
	row.net = int(row.gross) - int(row.duty)
	return row


static func _read_archive(raw: Variant, epoch: float, funding: int) -> Dictionary:
	if not _has_fields(raw, ARCHIVE_FIELDS) or not _integer(raw.payouts, 0, MAX_PUBLIC_TOTAL) \
			or not _integer(raw.tariffs, 0, int(raw.payouts)) or not _integer(raw.sequence, 0, MAX_CREDITS) \
			or not _number(raw.epoch, 0.0, epoch):
		return {}
	if int(raw.sequence) == 0:
		return _empty_archive() if raw.payouts == 0 and raw.tariffs == 0 and raw.epoch == 0.0 else {}
	var net := int(raw.payouts) - int(raw.tariffs)
	if net <= 0 or net > funding:
		return {}
	return {"payouts": int(raw.payouts), "tariffs": int(raw.tariffs), "sequence": int(raw.sequence), "epoch": float(raw.epoch)}


static func _valid_trade_income(helion: int, velar: int) -> bool:
	return helion >= 0 and helion <= MAX_TRADE_INCOME and velar >= 0 and velar <= MAX_TRADE_INCOME


static func _read_bank(raw: Variant, earned: int, epoch: float) -> Dictionary:
	if not raw is Dictionary:
		return {"ok": false}
	if raw.is_empty():
		return {"ok": earned == 0, "loan": {}}
	if not _has_fields(raw, LOAN_FIELDS) or not _integer(raw.principal, MINIMUM_PRINCIPAL, MAXIMUM_PRINCIPAL) \
			or not _number(raw.opened_at, 0.0, minf(epoch, MAX_EPOCH - LOAN_TERM)):
		return {"ok": false}
	var principal := int(raw.principal)
	var total := principal + _loan_interest(principal)
	if not _integer(raw.paid, 0, total) or BANK_OPENING_RESERVE + earned + _loan_interest(principal) > MAX_CREDITS:
		return {"ok": false}
	var paid := int(raw.paid)
	if (paid == 0 and not _number(raw.paid_at, -1.0, -1.0)) or (paid > 0 and not _number(raw.paid_at, float(raw.opened_at), epoch)):
		return {"ok": false}
	return {"ok": true, "loan": {"principal": principal, "paid": paid,
		"opened_at": float(raw.opened_at), "paid_at": float(raw.paid_at)}}


static func _sequence(reference: String) -> int:
	if not reference.begins_with(REFERENCE_PREFIX) or reference.length() > REFERENCE_PREFIX.length() + 10:
		return 0
	var digits := reference.trim_prefix(REFERENCE_PREFIX)
	if not digits.is_valid_int():
		return 0
	var value := int(digits)
	return value if value > 0 and value <= MAX_CREDITS and str(value) == digits else 0


static func _epoch(value: Variant) -> bool:
	return _number(value, 0.0, MAX_EPOCH)


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, low, high) and float(value) == floorf(float(value))


static func _has_fields(value: Variant, fields: Array) -> bool:
	return value is Dictionary and value.size() == fields.size() and value.has_all(fields)


static func _failure(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "credit_delta": 0, "message": reason}

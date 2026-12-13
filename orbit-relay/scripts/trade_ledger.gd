extends RefCounted
## A bounded register of settlements from the industrial routes.

const Calendar := preload("res://scripts/mission_calendar.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Factions := preload("res://scripts/faction_fronts.gd")
const Industry := preload("res://scripts/interstate_industry.gd")
const Procurement := preload("res://scripts/interstate_procurement.gd")
const Exports := preload("res://scripts/industrial_exports.gd")
const Power := preload("res://scripts/industrial_power_supply.gd")
const Tender := preload("res://scripts/pilot_power_tender.gd")

const VERSION := 1
const MAX_ROWS := 32
const MAX_SEQUENCE := 1000000000
const ORE_GROSS := 480
const ORE_DUTY := 24
const KINDS := ["ore_npc", "ore_player", "circuits_npc", "power_npc", "power_player"]
const FILTERS := ["", "pilot", "npc"]
const STATE_FIELDS := ["version", "archive_epoch", "archive", "receipts"]
const ARCHIVE_FIELDS := ["sequence", "count", "gross", "duty"]
const RECEIPT_FIELDS := ["kind", "sequence", "source", "gross", "duty", "epoch"]
const RULES := {
	"ore_npc": {"name": "Руда перевозчика", "actor": "npc", "sources": Procurement.SOURCES,
		"destination": Industry.MARKET_PORT, "good": Industry.ORE, "lot": Procurement.LOT, "authority": 1},
	"ore_player": {"name": "Руда пилота", "actor": "player", "sources": [0, 1, Catalog.FRINGE_SECOND_PORT],
		"destination": Industry.MARKET_PORT, "good": Industry.ORE, "lot": Procurement.LOT, "authority": 1},
	"circuits_npc": {"name": "Микросхемы перевозчика", "actor": "npc", "sources": [Exports.SOURCE],
		"destination": Exports.DESTINATION, "good": Exports.GOOD, "lot": Exports.LOT, "authority": 0},
	"power_npc": {"name": "Энергоячейки перевозчика", "actor": "npc", "sources": [Power.SOURCE],
		"destination": Power.DESTINATION, "good": Power.GOOD, "lot": Power.LOT, "authority": 1},
	"power_player": {"name": "Энергоячейки пилота", "actor": "player", "sources": [Tender.SOURCE],
		"destination": Tender.DESTINATION, "good": Tender.GOOD, "lot": Tender.LOT, "authority": 1},
}

var _archive_epoch := -1.0
var _archive: Dictionary = {}
var _receipts: Array[Dictionary] = []


func record(kind: String, sequence: int, source: int, gross: int, duty: int, epoch: float) -> bool:
	var receipt := {"kind": kind, "sequence": sequence, "source": source, "gross": gross, "duty": duty, "epoch": epoch}
	var last_epoch := float(_receipts.back().epoch) if not _receipts.is_empty() else _archive_epoch
	if not _valid_receipt(receipt, last_epoch, Calendar.MAX_EPOCH):
		return false
	for index in range(_receipts.size() - 1, -1, -1):
		var prior := _receipts[index]
		if prior.kind == kind:
			if sequence <= int(prior.sequence):
				return false
			break
	if sequence <= int(_archive.get(kind, {}).get("sequence", 0)):
		return false
	_receipts.append(receipt)
	if _receipts.size() > MAX_ROWS:
		var oldest: Dictionary = _receipts.pop_front()
		_tally(_archive, oldest)
		_archive_epoch = float(oldest.epoch)
	return true


func status(kind := "", watch := false) -> Dictionary:
	var rows: Array[Dictionary] = []
	var gross := 0
	var duty := 0
	var units := 0
	var archived := 0
	for lane: String in _archive:
		if _matches_filter(lane, kind):
			archived += int(_archive[lane].count)
	for index in range(_receipts.size() - 1, -1, -1):
		var receipt := _receipts[index]
		if not _matches_filter(str(receipt.kind), kind):
			continue
		var row := _public_row(receipt, watch)
		rows.append(row)
		gross += int(row.gross)
		duty += int(row.duty)
		units += int(row.lot)
	return {"rows": rows, "count": rows.size(), "recorded_count": archived + rows.size(), "gross": gross,
		"duty": duty, "net": gross - duty, "lot": units, "available_kinds": KINDS.duplicate(), "available_filters": FILTERS.duplicate()}


func csv(kind := "") -> String:
	var lines := PackedStringArray(["id,epoch,kind,actor,source,destination,good,quantity,gross,duty,net,authority"])
	for row: Dictionary in status(kind).rows:
		lines.append("%s,%.6f,%s,%s,%s,%s,%s,%d,%d,%d,%d,%s" % [
			row.id, row.epoch, row.kind, row.actor, _csv_text(row.source_name), _csv_text(row.destination_name),
			_csv_text(row.good_name), row.lot, row.gross, row.duty, row.net, _csv_text(row.authority_name)])
	return "\n".join(lines) + "\n"


func snapshot() -> Dictionary:
	return {"version": VERSION, "archive_epoch": _archive_epoch, "archive": _archive.duplicate(true),
		"receipts": _receipts.duplicate(true)}


func restore(raw: Variant, epoch: float) -> bool:
	if not _has_fields(raw, STATE_FIELDS) or not _integer(raw.version, VERSION, VERSION) \
			or not _number(epoch, 0.0, Calendar.MAX_EPOCH) or not raw.archive is Dictionary \
			or not raw.receipts is Array or raw.receipts.size() > MAX_ROWS:
		return false
	var archive := {}
	var last_epoch := -1.0
	if raw.archive.is_empty():
		if not _number(raw.archive_epoch, -1.0, -1.0):
			return false
	else:
		if raw.receipts.size() != MAX_ROWS or not _number(raw.archive_epoch, 0.0, epoch) or raw.archive.size() > KINDS.size():
			return false
		last_epoch = float(raw.archive_epoch)
		for kind: Variant in raw.archive:
			if not kind is String or not RULES.has(kind):
				return false
			var entry: Variant = raw.archive[kind]
			if not _valid_archive(kind, entry):
				return false
			archive[kind] = {"sequence": int(entry.sequence), "count": int(entry.count), "gross": int(entry.gross), "duty": int(entry.duty)}

	var receipts: Array[Dictionary] = []
	var latest := archive.duplicate(true)
	for receipt: Variant in raw.receipts:
		if not _valid_receipt(receipt, last_epoch, epoch) or int(receipt.sequence) <= int(latest.get(receipt.kind, {}).get("sequence", 0)):
			return false
		var entry := {"kind": str(receipt.kind), "sequence": int(receipt.sequence), "source": int(receipt.source),
			"gross": int(receipt.gross), "duty": int(receipt.duty), "epoch": float(receipt.epoch)}
		receipts.append(entry)
		_tally(latest, entry)
		last_epoch = float(entry.epoch)
	_archive_epoch = float(raw.archive_epoch)
	_archive = archive
	_receipts = receipts
	return true


func fits_history(limits: Dictionary) -> bool:
	var totals := _archive.duplicate(true)
	for receipt: Dictionary in _receipts:
		_tally(totals, receipt)
	for kind: String in totals:
		var limit: Variant = limits.get(kind)
		var actual: Dictionary = totals[kind]
		if not limit is Dictionary or not _integer(limit.get("sequence"), int(actual.sequence), MAX_SEQUENCE) \
				or not _integer(limit.get("completed"), int(actual.count), MAX_SEQUENCE) \
				or not _integer(limit.get("duties"), int(actual.duty), MAX_SEQUENCE * Economy.MAX_STOCK):
			return false
		if limit.has("gross") and not _integer(limit.gross, int(actual.gross), MAX_SEQUENCE * Power.OPENING_BUYER_BALANCE):
			return false
	return true


static func _tally(totals: Dictionary, receipt: Dictionary) -> void:
	var old: Dictionary = totals.get(receipt.kind, {"count": 0, "gross": 0, "duty": 0})
	totals[receipt.kind] = {"sequence": receipt.sequence, "count": int(old.count) + 1,
		"gross": int(old.gross) + int(receipt.gross), "duty": int(old.duty) + int(receipt.duty)}


static func _matches_filter(kind: String, filter: String) -> bool:
	if filter.is_empty() or filter == kind:
		return true
	var actor := "player" if filter == "pilot" else filter
	return RULES[kind].actor == actor


static func _public_row(receipt: Dictionary, watch: bool) -> Dictionary:
	var rule: Dictionary = RULES[receipt.kind]
	var row := receipt.duplicate()
	row.merge({"id": "%s-%d" % [receipt.kind, receipt.sequence], "kind_name": rule.name,
		"stamp": Calendar.stamp(float(receipt.epoch), watch), "actor": rule.actor, "actor_name": "Пилот" if rule.actor == "player" else "Перевозчик",
		"destination": rule.destination, "source_name": Catalog.site(int(receipt.source)).name,
		"destination_name": Catalog.site(int(rule.destination)).name, "good": rule.good, "good_name": Economy.good_name(str(rule.good)),
		"lot": rule.lot, "authority": rule.authority, "authority_name": Factions.faction_name(int(rule.authority)),
		"net": int(receipt.gross) - int(receipt.duty)})
	return row


static func _valid_receipt(receipt: Variant, earliest: float, latest: float) -> bool:
	if not _has_fields(receipt, RECEIPT_FIELDS) or not receipt.kind is String or not RULES.has(receipt.kind) \
			or not _integer(receipt.sequence, 1, MAX_SEQUENCE) or not _number(receipt.epoch, maxf(0.0, earliest), latest):
		return false
	if not _integer(receipt.source, 0, Catalog.FRINGE_SECOND_PORT) or int(receipt.source) not in RULES[receipt.kind].sources:
		return false
	return _valid_totals(receipt.kind, 1, receipt.gross, receipt.duty)


static func _valid_archive(kind: String, entry: Variant) -> bool:
	return _has_fields(entry, ARCHIVE_FIELDS) and _integer(entry.sequence, 1, MAX_SEQUENCE) \
		and _integer(entry.count, 1, int(entry.sequence)) and _valid_totals(kind, int(entry.count), entry.gross, entry.duty)


static func _valid_totals(kind: String, count: int, raw_gross: Variant, raw_duty: Variant) -> bool:
	if kind in ["ore_npc", "ore_player"]:
		return _integer(raw_gross, count * ORE_GROSS, count * ORE_GROSS) and _integer(raw_duty, count * ORE_DUTY, count * ORE_DUTY)
	if kind == "power_player":
		return _integer(raw_gross, count * Tender.GROSS, count * Tender.GROSS) and _integer(raw_duty, count * Tender.DUTY, count * Tender.DUTY)
	if kind == "circuits_npc":
		if not _integer(raw_gross, count * Exports.MIN_PAYMENT, count * Exports.MAX_PAYMENT):
			return false
		var maximum := Exports.calculate_duty(int(raw_gross))
		var minimum := maximum if count == 1 else Exports.calculate_duty(Exports.MIN_PAYMENT)
		return _integer(raw_duty, 0, 0) or _integer(raw_duty, minimum, maximum)
	if not _integer(raw_gross, count * Power._minimum_payment(), count * Power.OPENING_BUYER_BALANCE):
		return false
	# Summed rounding losses are bounded by one credit for each additional receipt.
	var upper := Power._duty(int(raw_gross))
	return _integer(raw_duty, maxi(0, upper - count + 1), upper)


static func _has_fields(value: Variant, fields: Array) -> bool:
	return value is Dictionary and value.size() == fields.size() and value.has_all(fields)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return _number(value, float(low), float(high)) and float(value) == floorf(float(value))


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and float(value) >= low and float(value) <= high


static func _csv_text(value: String) -> String:
	return '"%s"' % value.replace('"', '""')

extends RefCounted
## Portable source fields for a voyage created from a DOS Commander save.

const VERSION := 0x11
const MIN_SIGNED := -0x80000000
const MAX_SIGNED := 0x7fffffff
const MAX_UNSIGNED := 0xffffffff
const DECICREDITS_PER_CREDIT := 10
const MAX_PILOT_LENGTH := 23
const REQUIRED_FIELDS := ["version", "pilot", "balance_decicredits", "combat", "federal", "imperial"]
const CONTEXT_FIELDS := {"system_code": 0xffffffff, "phase": 255, "day": 0xffffffff,
	"tick": 0xffffffff, "contracts": 6}
const SUPPLY_FIELDS := {"hydrogen_tonnes": 65535, "jet_raw": 0xffffffff, "jet_nominal": 0xffffffff}
const ShipSystems := preload("res://scripts/ship_systems.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const DOS_START_DAY := 0x121cf7
const SAFE_EMPTY_TANK_PERCENT := 10.0


static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not _integer(raw.get("version"), VERSION, VERSION):
		return {}
	for key: Variant in raw:
		if key not in REQUIRED_FIELDS and key != "model_id" and not CONTEXT_FIELDS.has(key) and not SUPPLY_FIELDS.has(key):
			return {}
	var pilot: Variant = raw.get("pilot")
	if not pilot is String or pilot.length() > MAX_PILOT_LENGTH or pilot != pilot.strip_edges():
		return {}
	for index in pilot.length():
		if pilot.unicode_at(index) < 0x20 or pilot.unicode_at(index) > 0x7e:
			return {}
	if not _integer(raw.get("balance_decicredits"), MIN_SIGNED, MAX_SIGNED) \
			or not _integer(raw.get("combat"), MIN_SIGNED, MAX_SIGNED) \
			or not _integer(raw.get("federal"), 0, MAX_UNSIGNED) \
			or not _integer(raw.get("imperial"), 0, MAX_UNSIGNED):
		return {}
	var record := {"version": VERSION, "pilot": pilot, "balance_decicredits": int(raw.balance_decicredits),
		"combat": int(raw.combat), "federal": int(raw.federal), "imperial": int(raw.imperial)}
	if raw.has("model_id"):
		if not _integer(raw.model_id, 0, MAX_UNSIGNED):
			return {}
		record["model_id"] = int(raw.model_id)
	for fields: Dictionary in [CONTEXT_FIELDS, SUPPLY_FIELDS]:
		for key: String in fields:
			if not raw.has(key):
				continue
			if not _integer(raw[key], 0, fields[key]):
				return {}
			record[key] = int(raw[key])
	if record.has("day") != record.has("tick") or record.has("jet_raw") != record.has("jet_nominal") \
			or int(record.get("jet_nominal", 1)) == 0:
		return {}
	return record


static func initial_credits(record: Dictionary) -> int:
	@warning_ignore("integer_division")
	return maxi(0, int(record.balance_decicredits) / DECICREDITS_PER_CREDIT)


static func compatible_hulls() -> Array[String]:
	var result: Array[String] = []
	for id: String in ShipSystems.hull_ids():
		if int(ShipSystems.profile(id).crew_required) == 0:
			result.append(id)
	return result


static func initial_supplies(record: Dictionary, capacity: int) -> Dictionary:
	var hydrogen := mini(int(record.get("hydrogen_tonnes", 0)), capacity)
	var percent := 100.0
	if record.has("jet_nominal"):
		percent = clampf(100.0 * float(record.jet_raw) / float(record.jet_nominal), 0.0, 100.0)
	# A depleted source ship with no usable reserve must still be able to manoeuvre at the new start.
	var reserve := is_zero_approx(percent) and hydrogen == 0
	return {"hydrogen": hydrogen, "reaction_percent": SAFE_EMPTY_TANK_PERCENT if reserve else percent,
		"starter_reserve": reserve}


static func describe(record: Dictionary, show_context := false) -> String:
	var balance: int = record.balance_decicredits
	var amount := absi(balance)
	var pilot: String = record.pilot if not record.pilot.is_empty() else "Без имени"
	@warning_ignore("integer_division")
	var header := "Пилот DOS · %s · баланс %s%d,%d кр." % [pilot, "-" if balance < 0 else "",
		amount / DECICREDITS_PER_CREDIT, amount % DECICREDITS_PER_CREDIT]
	var points := "Очки DOS · бой %d · Федерация %d · Империя %d" % [record.combat, record.federal, record.imperial]
	if record.has("model_id"):
		points += " · код корпуса %d" % record.model_id
	var lines := PackedStringArray([header, points])
	if show_context:
		var context := PackedStringArray()
		if record.has("system_code"):
			var code: int = record.system_code
			context.append("Сектор DOS (%d, %d), запись %d" % [(code & 8191) - 5912, ((code >> 13) & 8191) - 5412, code >> 26])
		if record.has("phase"):
			var phases := {0: "полёт", 2: "автопилот", 4: "гиперпереход", 0x2a: "в доке",
				0x30: "на площадке", 0x34: "на грунте"}
			context.append(str(phases.get(record.phase, "режим %d" % record.phase)))
		if record.has("contracts"):
			context.append("активные контракты DOS %d" % record.contracts)
		if record.has("day"):
			var epoch := (int(record.day) - DOS_START_DAY) * Calendar.SECONDS_PER_DAY + floorf(float(record.tick) / 49710.0) - 43200.0
			var date := Calendar.stamp(epoch, true)
			if not date.is_empty():
				context.append(date)
		if not context.is_empty():
			lines.append(" · ".join(context))
		var supplies := PackedStringArray()
		if record.has("hydrogen_tonnes"):
			supplies.append("Водород DOS %d т" % record.hydrogen_tonnes)
		if record.has("jet_nominal"):
			supplies.append("Реактивный бак DOS %.1f%%" % (100.0 * float(record.jet_raw) / float(record.jet_nominal)))
		if not supplies.is_empty():
			lines.append(" · ".join(supplies))
	return "\n".join(lines)


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == floorf(value)

extends RefCounted
## Portable source fields for a voyage created from a DOS Commander save.

const VERSION := 0x11
const MIN_SIGNED := -0x80000000
const MAX_SIGNED := 0x7fffffff
const MAX_UNSIGNED := 0xffffffff
const DECICREDITS_PER_CREDIT := 10
const MAX_PILOT_LENGTH := 23
const REQUIRED_FIELDS := ["version", "pilot", "balance_decicredits", "combat", "federal", "imperial"]


static func normalize(raw: Variant) -> Dictionary:
	if not raw is Dictionary or not _integer(raw.get("version"), VERSION, VERSION):
		return {}
	for key: Variant in raw:
		if key not in REQUIRED_FIELDS and key != "model_id":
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
	return record


static func initial_credits(record: Dictionary) -> int:
	@warning_ignore("integer_division")
	return maxi(0, int(record.balance_decicredits) / DECICREDITS_PER_CREDIT)


static func describe(record: Dictionary) -> String:
	var balance: int = record.balance_decicredits
	var amount := absi(balance)
	var pilot: String = record.pilot if not record.pilot.is_empty() else "Без имени"
	@warning_ignore("integer_division")
	var header := "Пилот DOS · %s · баланс %s%d,%d кр." % [pilot, "-" if balance < 0 else "",
		amount / DECICREDITS_PER_CREDIT, amount % DECICREDITS_PER_CREDIT]
	var points := "Очки DOS · бой %d · Федерация %d · Империя %d" % [record.combat, record.federal, record.imperial]
	if record.has("model_id"):
		points += " · код корпуса %d" % record.model_id
	return header + "\n" + points


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and value >= low and value <= high and value == floorf(value)

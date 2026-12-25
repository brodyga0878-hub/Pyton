extends RefCounted
## Only typed fields cross from the DOS object and starport arrays.
## Never use a saved pointer or use the object slot as an Android site ID.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Trade := preload("res://scripts/dos_trade.gd")
const Fit := preload("res://scripts/dos_outfitting.gd")
const Motion := preload("res://scripts/commander_flight.gd")
const SOURCE := "dos_origin"
const STARPORT_BASE := 0x44a
const STARPORT_STRIDE := 0x322
const ROSTER := 0x4ef4
const CONTRACT_BYTES := 0x34
const JOB_FIELDS := ["id", "kind", "state", "destination", "tick", "day", "reward", "origin"]


static func extract(game: PackedByteArray, raw: Dictionary) -> void:
	if raw.has("hydrogen_tonnes"):
		var cargo := {}
		var total := 0
		for i in range(Trade.ITEMS.size()):
			var mass := game.decode_u16(0x134 + i * 2)
			if mass > 0:
				cargo[Trade.ITEMS[i]] = mass
				total += mass
		if total > 0 and total <= game.decode_s32(0x120):
			raw["cargo"] = cargo
	var roster: Array[Dictionary] = []
	for n in range(int(raw.get("contracts", 0))):
		var pos := ROSTER + n * CONTRACT_BYTES
		if game.slice(pos, pos + CONTRACT_BYTES).count(0) == CONTRACT_BYTES:
			continue
		roster.append({"id": game.decode_u32(pos), "kind": game[pos + 4], "state": game[pos + 5],
			"destination": game.decode_u32(pos + 6), "tick": game.decode_u32(pos + 10),
			"day": game.decode_u32(pos + 14), "reward": game.decode_u32(pos + 18),
			"origin": game.decode_u32(pos + 48)})
	if not roster.is_empty():
		raw["roster"] = roster
	var count := game.decode_s32(0x442)
	var index := game.decode_u16(0x20e)
	if count < 1 or count > 18:
		return
	var moored := int(raw.phase) in [0x2a, 0x30]
	var rows := []
	var objects := {}
	var order := []
	for n in range(count):
		var at := STARPORT_BASE + n * STARPORT_STRIDE
		var slot := int(game[at + 0x130])
		if slot == 0 or objects.has(slot):
			continue
		objects[slot] = true
		order.append(Motion.LAST_SLOT + 1 - slot)
		var stock := []
		for i in range(Trade.ITEMS.size()):
			stock.append(maxi(0, game.decode_s32(at + 8 * i + 4)))
		var row := {"index": n, "count": count, "orbital": (game[at + 0x131] & 16) != 0, "stock": stock}
		if moored and n == index and slot == game[0xc5]:
			raw["port_market"] = row
		rows.append(row)
	# Keep the old single-dock fallback for incomplete Commander tables.
	if rows.size() == count and (not moored or raw.has("port_market")):
		# A complete F927 bank identifies ports even when the market list
		# uses a different order than the system catalogue.
		var system := system_for(int(raw.get("system_code", -1)))
		if not Catalog.has_dos_system(system):
			return
		var ports := _ports(system)
		if ports.size() != count:
			return
		var sorted := []
		for id: int in ports:
			var n := order.find(Catalog.site(id).dos_index)
			if n < 0 or bool(rows[n].orbital) == Catalog.site(id).has("ground_body"):
				return
			sorted.append(rows[n])
		for n in range(sorted.size()):
			sorted[n].index = n
		raw["markets"] = sorted


static func _market(port: Variant) -> Dictionary:
	if not port is Dictionary or port.size() != 4 or not _unsigned(port.get("count"), 18) \
			or not _unsigned(port.get("index"), int(port.count) - 1) or not port.get("orbital") is bool \
			or not port.get("stock") is Array or port.stock.size() != Trade.ITEMS.size():
		return {}
	var stock := []
	for value: Variant in port.stock:
		if not _unsigned(value, 0x7fffffff):
			return {}
		stock.append(int(value))
	return {"index": int(port.index), "count": int(port.count), "orbital": port.orbital, "stock": stock}


static func normalize(raw: Dictionary, record: Dictionary) -> bool:
	if not Motion.normalize(raw, record):
		return false
	if raw.has("cargo"):
		if not raw.cargo is Dictionary or raw.cargo.is_empty() or not raw.has("hydrogen_tonnes"):
			return false
		var cargo := {}
		for key: Variant in raw.cargo:
			if not key is String or key not in Trade.ITEMS or not _unsigned(raw.cargo[key], 65535) or raw.cargo[key] == 0:
				return false
			cargo[key] = int(raw.cargo[key])
		if int(cargo.get("hydrogen", 0)) != record.hydrogen_tonnes:
			return false
		record["cargo"] = cargo
	if raw.has("roster"):
		if not raw.roster is Array or raw.roster.is_empty() or raw.roster.size() > int(record.get("contracts", 0)) or not record.has("day"):
			return false
		var jobs: Array[Dictionary] = []
		for row: Variant in raw.roster:
			if not row is Dictionary or row.size() != JOB_FIELDS.size():
				return false
			var job := {}
			for field: String in JOB_FIELDS:
				if not _unsigned(row.get(field), 255 if field in ["kind", "state"] else 0xffffffff):
					return false
				job[field] = int(row[field])
			jobs.append(job)
		record["roster"] = jobs
	if raw.has("port_market"):
		var port := _market(raw.port_market)
		if port.is_empty() or record.get("phase") not in [0x2a, 0x30]:
			return false
		record["port_market"] = port
	if raw.has("markets"):
		if not raw.markets is Array or raw.markets.is_empty() or raw.markets.size() > 18 or not record.has("system_code"):
			return false
		var rows := []
		for source: Variant in raw.markets:
			var row := _market(source)
			if row.is_empty() or row.count != raw.markets.size() or row.index != rows.size():
				return false
			rows.append(row)
		if record.get("phase") in [0x2a, 0x30] and (not record.has("port_market") or record.port_market not in rows):
			return false
		record["markets"] = rows
	return true


static func _unsigned(value: Variant, ceiling: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= ceiling and int(value) == value


static func system_for(code: int) -> int:
	if code < 0:
		return -1
	for system: int in Catalog.DosFlight.Index.all_systems:
		if int(Catalog.DosFlight.Index.all_systems[system][0]) == code:
			return system
	var sector := Vector2i(code & 8191, (code >> 13) & 8191) - Catalog.Density.OFFSET
	for id: int in Catalog.sector_system_ids(sector):
		if Catalog.sector_reference(id).get("id", -1) == code:
			return id
	return -1


static func _ports(system: int) -> Array[int]:
	var ports: Array[int] = []
	for id: int in Catalog.ports_for(system):
		if Catalog.is_dos_site(id):
			ports.append(id)
	ports.sort_custom(func(a: int, b: int) -> bool: return Catalog.site(a).dos_index < Catalog.site(b).dos_index)
	return ports


static func origin(record: Dictionary) -> Dictionary:
	var model := int(record.get("model_id", -1))
	var spec := Fit.ship(model)
	if spec.is_empty() or not spec.regular:
		return {}
	var system := system_for(int(record.get("system_code", -1)))
	if system < 0:
		return {}
	var drive := int(record.get("drive_id", spec.drive))
	if not Fit.accepts(model, drive):
		drive = spec.drive
	var port := -1
	var ports := _ports(system)
	var market: Dictionary = record.get("port_market", {})
	if not market.is_empty() and ports.size() == int(market.count):
		var candidate := ports[int(market.index)]
		if bool(market.orbital) != Catalog.site(candidate).has("ground_body"):
			port = candidate
	var stocks := {}
	if record.has("markets") and ports.size() == record.markets.size():
		for n in range(ports.size()):
			var row: Dictionary = record.markets[n]
			if bool(row.orbital) == Catalog.site(ports[n]).has("ground_body"):
				stocks.clear()
				break
			stocks[ports[n]] = row.stock
	if stocks.is_empty() and port >= 0:
		stocks[port] = market.stock
	return {"system": system, "model": model, "drive": drive, "port": port, "name": spec.name, "stocks": stocks,
		"location": Catalog.site(port).name if port >= 0 else Catalog.system(system).name}


# Return-only contracts can be settled using FFE's recorded outcome. Pending
# interception, reconnaissance and strike targets need a live mission engine.
static func return_duty(job: Dictionary, record: Dictionary, age: float) -> String:
	var kind := int(job.kind) & 15
	if kind > 6:
		return "archive"
	var elapsed := float(record.tick) / 4294967296.0 + age / 86400.0
	var day := int(record.day) + floori(elapsed)
	if kind >= 3 and day > int(job.day):
		return "expired"
	if int(job.state) == 0:
		# F300 compares the two signed dwords only for pending type 0..2.
		var now := floori(fposmod(elapsed, 1.0) * 4294967296.0)
		var tick := (now ^ 0x80000000) - 0x80000000
		var due := (int(job.tick) ^ 0x80000000) - 0x80000000
		if kind < 3 and (day > int(job.day) or (day == int(job.day) and tick > due)):
			return "expired"
		return "archive"
	return "claim" if kind >= 3 or int(job.state) >= 128 else "failed"


static func settle(record: Dictionary, system: int, age: float, balance: int) -> Dictionary:
	var code := int(Catalog.sector_reference(system).get("id", -1))
	var earned := 0
	var count := 0
	for i in range(record.get("roster", []).size()):
		var job: Dictionary = record.roster[i]
		var bit := 1 << i
		if int(record.get("closed", 0)) & bit or int(job.origin) != code:
			continue
		var status := return_duty(job, record, age)
		if status == "archive":
			continue
		if status == "claim":
			if int(job.reward) + balance + earned > 1000000000:
				continue
			earned += int(job.reward)
		record["closed"] = int(record.get("closed", 0)) | bit
		count += 1
	return {"count": count, "reward": earned}

extends RefCounted
## F860, using the F830/F853/F856 adapters already used by the mobile atlas.
## Always address the historical sector. Campaign anchor positions are different.
const Density := preload("res://scripts/sector_density.gd")
const Names := preload("res://scripts/sector_names.gd")
const Metadata := preload("res://scripts/ffe_systems/source_system_metadata.gd")
const DATA_PATH := "res://data/ffe_systems/ffe_galaxy.json"
const MASK := 0xffffffff

static var _fixed: Dictionary[int, int] = {}
static var _masses := PackedByteArray()
static var _counts := PackedByteArray()
static var _types := PackedByteArray()


static func _load_tables() -> bool:
	if not _masses.is_empty():
		return true
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if not raw is Dictionary or raw.get("source_sha256") != Metadata.SOURCE_SHA:
		return false
	var tables := {}
	for key in ["6795", "6799", "6800", "6801", "6803", "6804", "6805", "6810", "6811"]:
		if not raw.tables_hex.get(key) is String:
			return false
		tables[key] = str(raw.tables_hex[key]).hex_decode()
	var starts: PackedByteArray = tables["6800"] + tables["6801"]
	var sectors: PackedByteArray = tables["6799"]
	var headers: PackedByteArray = tables["6795"]
	var masses: PackedByteArray = tables["6803"] + tables["6804"] + tables["6805"]
	if sectors.size() != 49 * 4 or headers.size() != 117 * 2 or starts.size() < 50 * 4:
		return false
	if masses.size() < 17 * 4 or tables["6810"].size() != 32 or tables["6811"].size() != 32:
		return false
	for i in range(49):
		var x := sectors.decode_u16(i * 4)
		var y := sectors.decode_u16(i * 4 + 2)
		var first := starts.decode_u32(i * 4)
		var end := starts.decode_u32(i * 4 + 4)
		if end < first or end > 117:
			return false
		for j in range(first, end):
			_fixed[x | (y << 13) | ((j - first) << 26)] = headers.decode_u16(j * 2)
	_masses = masses
	_counts = tables["6810"]
	_types = tables["6811"]
	return true


static func _star_record(id: int, x: int, y: int, slot: int) -> int:
	if _fixed.has(id):
		return _fixed[id]
	# F861 has three warm-up iterations. F894 inside the body generator
	# uses a different recurrence.
	var first := y | (x << 16)
	var second := x | (y << 16)
	for iteration in range(4 + slot):
		var total := (first + second) & MASK
		first = (((first << 3) | (first >> 29)) + total) & MASK
		second = ((total << 5) | (total >> 27)) & MASK
	return _types[(second >> 16) & 31] | (_counts[second & 31] << 8)


static func header(id: int) -> Dictionary:
	if id < 0 or id > MASK:
		return {}
	var x := id & 8191
	var y := (id >> 13) & 8191
	var slot := id >> 26
	var cell := Vector2i(x, y) - Density.OFFSET
	if slot >= Density.original_count(cell) or not _load_tables():
		return {}
	var label := Names.original(x, y, slot)
	var policy := Metadata.query(id)
	if label.is_empty() or policy.is_empty():
		return {}
	var record := _star_record(id, x, y, slot)
	var kind := record & 15
	var count := record >> 8
	var low := _masses.decode_u32(kind * 4)
	var high := _masses.decode_u32((kind + 1) * 4)
	var mass := (low + ((((high - low) & MASK) >> 16) * ((count & 0xf8) << 8))) & MASK
	# The native positions are binary fractions. Multiplying light years by
	# 8192 reconstructs every Q16 integer without a decimal round trip.
	var point := Density.position_at(cell, slot)
	var px := roundi(point.x * 8192.0) + (Density.OFFSET.x << 16)
	var py := roundi(point.y * 8192.0) + (Density.OFFSET.y << 16)
	var pz := roundi(point.z * 8192.0)
	var seed := 0 if (record & 128) else ((py >> 16) + (py << 16) + px - pz) & MASK
	return {"system_id": id, "system_name": label, "seed_a": seed, "mass": mass,
		"num_stars": count & 7, "population_raw": int(policy.F869_values[2])}

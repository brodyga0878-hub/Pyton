extends RefCounted
## F868–F870 read the original DOS policy, with 329 fixed and eight
## distance-selected rows. Planet generation keeps its own JJFFE table.
const Text := preload("res://scripts/ffe_systems/source_information_text.gd")
const HASH := "3d49f71bfb2de5842d1639346d6a164fb4e21f9f15012c1eb8511c920ae556e0"
const STRIDE := 54
const NEGATIVE := 8
const COUNT := 329
const DISTANCES := [0x4c90, 0x121, 0x64, 0x31, 0x19, 0x9]

static var _bytes := PackedByteArray()
static var _fixed: Dictionary[int, int] = {}
static var _exceptions: Array[int] = []
static var _labels: Dictionary[int, String] = {}


static func _load() -> bool:
	if not _bytes.is_empty():
		return true
	var source := Text.source_resource()
	if source.get("metadata_variant") != "dos-original-info-only" or source.get("metadata_stride_bytes") != STRIDE \
			or source.get("dos_handcoded_count") != COUNT or source.get("negative_rows") != NEGATIVE:
		return false
	var raw := str(source.get("dos_metadata_hex", "")).hex_decode()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(raw)
	if raw.size() != 18268 or hash.finish().hex_encode() != HASH:
		return false
	for index in range(COUNT):
		var id := raw.decode_u32((NEGATIVE + index) * STRIDE)
		if not _fixed.has(id):
			_fixed[id] = index
	for exception: int in source.source_exception_ids:
		_exceptions.append(exception)
	_bytes = raw
	return true


static func _index(id: int) -> int:
	if _fixed.has(id):
		return _fixed[id]
	if (id & 0x03ffffff) in _exceptions:
		return -1
	var offset := (id >> 26) & 7
	var x := absi((id & 8191) - 0x1718) + offset
	var y := absi(((id >> 13) & 8191) - 0x1524) + offset
	var distance := x*x + y*y
	for i in range(DISTANCES.size()):
		if distance >= DISTANCES[i]:
			return i - NEGATIVE
	return -2


static func read(packed: int) -> Dictionary:
	if packed < 0 or packed > 0xffffffff or not _load():
		return {}
	var result := record(_index(packed))
	result.id = packed
	return result


static func record(index: int) -> Dictionary:
	if index < -NEGATIVE or index >= COUNT or not _load():
		return {}
	var at := (index + NEGATIVE) * STRIDE
	var word := _bytes.decode_u16(at + 10)
	# F870 copies 31 commodity bytes. Output +32 aliases DATA8791.
	var flags := _bytes.slice(at + 13, at + 44)
	flags.resize(37)
	flags[32] = 13
	return {"id": _bytes.decode_u32(at), "policy_index": index, "population_class": _bytes[at + 4],
		"population_raw": _bytes[at + 5], "political_word": word, "government_id": word & 63,
		"allegiance_id": word >> 6, "danger_id": _bytes[at + 12], "commodity_flags": flags,
		"short_code": _bytes.decode_u32(at + 46), "long_code": _bytes.decode_u32(at + 50)}


static func label(code: int) -> String:
	if not _labels.has(code):
		var line := Text.render_code(code)
		if not line.ok:
			return ""
		_labels[code] = str(line.text).strip_edges()
	return _labels[code]


static func census_codes(policy: Dictionary) -> Array:
	return [0x84cb + int(policy.government_id), 0x84bb + int(policy.government_id),
		0x84b7 + int(policy.allegiance_id), 0x84db + int(policy.population_class), 0]


static func information(packed: int) -> Dictionary:
	var policy := read(packed)
	if policy.is_empty():
		return {}
	var info := {"short": label(policy.short_code), "long": "", "demography": "", "trade": "",
		"population_class": int(policy.population_class), "known": policy.population_raw > 0}
	if not info.known:
		return info
	info.long = label(policy.long_code)
	var census := Text.render_code(0x84b5, census_codes(policy))
	var location := Text.render_code(0x84b6, [(packed & 8191) - 0x1718,
		((packed >> 13) & 8191) - 0x1524, packed >> 26])
	if census.ok and location.ok:
		info.demography = _columns(census.text)
		info.location = _columns(location.text)
	var groups := {"major_imports": [], "minor_imports": [], "major_exports": [],
		"minor_exports": [], "illegal_goods": []}
	for i in range(33):
		var flags := int(policy.commodity_flags[i])
		var level := flags & 7
		if flags & 128:
			groups.illegal_goods.append(label(0x8e00 + i))
		elif level >= 3:
			var group := ("major_" if level >= 5 else "minor_") + ("exports" if flags & 8 else "imports")
			groups[group].append(label(0x8e00 + i))
	var trade := PackedStringArray()
	for key: String in groups:
		if not groups[key].is_empty():
			trade.append("%s · %s" % [Text.ui(key), ", ".join(groups[key])])
	info.trade = "\n".join(trade)
	return info


static func _columns(raw: String) -> String:
	return raw.replace(":\t", " · ").replace("\t", " ").strip_edges()

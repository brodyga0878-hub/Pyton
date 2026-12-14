extends RefCounted
## Compact, sorted pairs of sector keys. Each crossing has an inverse entry.
## Endpoints are always the center stars of the two campaign sectors.
const Density := preload("res://scripts/sector_density.gd")
const PATH := "res://data/galaxy/links.bin"
const COUNT := 168869
const BASE_FARE := 82
const MAX_FARE := 94
static var _entries := PackedInt32Array()
static var _loaded := false


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var raw := FileAccess.get_file_as_bytes(PATH)
	if (raw.size() != 8 + 16 * COUNT or raw.slice(0, 4).get_string_from_ascii() != "EL01"
			or raw.decode_u32(4) != COUNT * 2):
		push_error("Повреждён индекс дальних переходов")
		return
	_entries = raw.slice(8).to_int32_array()


static func _first(cell: Vector2i) -> int:
	_load()
	if not Density.BOUNDS.has_point(cell):
		return -1
	var key := Density._key(cell)
	var low := 0
	var high := _entries.size() >> 1
	while low < high:
		var middle := (low + high) >> 1
		if _entries[middle * 2] < key:
			low = middle + 1
		else:
			high = middle
	return low * 2 if low * 2 < _entries.size() and _entries[low * 2] == key else -1


static func neighbors(cell: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	var index := _first(cell)
	if index < 0:
		return result
	var key := _entries[index]
	while index < _entries.size() and _entries[index] == key:
		var next := _entries[index + 1]
		result.append(Vector2i(next & 8191, next >> 13) - Density.OFFSET)
		index += 2
	return result


static func connects(a: Vector2i, b: Vector2i) -> bool:
	var index := _first(a)
	if index < 0 or not Density.BOUNDS.has_point(b):
		return false
	var key := _entries[index]
	var other := Density._key(b)
	while index < _entries.size() and _entries[index] == key:
		if _entries[index + 1] == other:
			return true
		index += 2
	return false


static func fare(distance: float) -> int:
	# A bridge assists the jump, without altering distance or elapsed time.
	# Normal mass, drive type and waste modifiers are applied by the ship.
	return mini(MAX_FARE, BASE_FARE + ceili(distance / 8.0))

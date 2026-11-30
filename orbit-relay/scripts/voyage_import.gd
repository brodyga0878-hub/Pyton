extends RefCounted
## Reads a diagnostic ZIP into a caller-supplied flight validator.
## The caller owns the candidate flight and any decision to save it.

const ReportShare := preload("res://scripts/android_report_share.gd")
const SessionIO := preload("res://scripts/session_io.gd")
const ENTRY_LIMITS := {
	"report.json": 4096,
	"events.jsonl": SessionIO.MAX_JOURNAL_BYTES,
	"flight.json": SessionIO.MAX_STATE_BYTES,
}
const COMMANDER_VERSION := 0x11
const COMMANDER_SCRAMBLE_SEED := 0x12354582
const COMMANDER_SIGNATURE := 0x8b264593
const COMMANDER_FILE_LIMIT := 1024 * 1024
const COMMANDER_PHYSICS_BYTES := 0x984a
const COMMANDER_GAME_BYTES := 0x556a
const COMMANDER_FLAGS_BYTES := 0x51
const COMMANDER_FIXED_BYTES := 256 + 64
const COMMANDER_MIN_CORE := 4 + COMMANDER_FIXED_BYTES + 6
const COMMANDER_MAX_CORE := 5 + COMMANDER_FIXED_BYTES + 2 * (
	COMMANDER_PHYSICS_BYTES + COMMANDER_GAME_BYTES + COMMANDER_FLAGS_BYTES)


static func load_file(path: String, validator: Callable) -> Dictionary:
	var result := {"format": "", "error": ERR_FILE_CORRUPT}
	if path.is_empty() or not validator.is_valid():
		result.error = ERR_INVALID_PARAMETER
		return result
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		result.error = FileAccess.get_open_error()
		return result
	var size := source.get_length()
	var prefix := source.get_buffer(mini(size, 64))
	var extension := path.get_extension().to_lower()
	if extension == "zip" or (prefix.size() >= 4 and prefix.decode_u32(0) == 0x04034b50):
		source.close()
		return {"format": "zip", "error": load_report(path, validator)}
	var json := extension == "json"
	if not json:
		for octet: int in prefix:
			if octet not in [9, 10, 13, 32]:
				json = octet == 123
				break
	var limit := SessionIO.MAX_STATE_BYTES if json else COMMANDER_FILE_LIMIT
	if size <= 0 or size > limit:
		return {"format": "json" if json else "", "error": ERR_FILE_CORRUPT}
	source.seek(0)
	var bytes := source.get_buffer(size)
	source.close()
	if bytes.size() != size:
		return result
	if json:
		var state := SessionIO._parse_save(bytes)
		return {"format": "json", "error": OK if _validated(state, validator) else ERR_INVALID_DATA}
	var commander := inspect_commander(bytes)
	return result if commander.is_empty() else {"format": "commander", "error": ERR_UNAVAILABLE, "commander": commander}


static func inspect_commander(bytes: PackedByteArray) -> Dictionary:
	if bytes.size() < COMMANDER_MIN_CORE + 4 or bytes.size() > COMMANDER_FILE_LIMIT:
		return {}
	# Commander files prepend mission records. The scrambled little-endian
	# version identifies the compressed tail independently of those records.
	var checksum_at := bytes.size() - 4
	var first := maxi(0, checksum_at - COMMANDER_MAX_CORE)
	var candidates := 0
	for start in range(checksum_at - COMMANDER_MIN_CORE, first - 1, -1):
		if (checksum_at - start) % 2 != 0 or bytes.decode_u32(start) != COMMANDER_SIGNATURE:
			continue
		candidates += 1
		if candidates > 32:
			return {}
		if _commander_core_valid(bytes, start, checksum_at):
			return {"version": COMMANDER_VERSION, "bytes": bytes.size(), "core_offset": start,
				"physics_bytes": COMMANDER_PHYSICS_BYTES, "game_bytes": COMMANDER_GAME_BYTES}
	return {}


static func _commander_core_valid(bytes: PackedByteArray, start: int, checksum_at: int) -> bool:
	var decoded := bytes.slice(start, checksum_at)
	var checksum := COMMANDER_SCRAMBLE_SEED
	for index in range(0, decoded.size(), 2):
		var word := decoded.decode_u16(index) ^ (checksum & 0xffff)
		decoded.encode_u16(index, word)
		var signed_word := word if word < 0x8000 else word - 0x10000
		checksum = ((checksum + signed_word) * 2) & 0xffffffff
	if decoded.decode_u32(0) != COMMANDER_VERSION or checksum != bytes.decode_u32(checksum_at):
		return false
	var offset := _commander_rle_end(decoded, 4, COMMANDER_PHYSICS_BYTES)
	if offset < 0:
		return false
	offset = _commander_rle_end(decoded, offset + COMMANDER_FIXED_BYTES, COMMANDER_GAME_BYTES)
	if offset < 0:
		return false
	offset = _commander_rle_end(decoded, offset, COMMANDER_FLAGS_BYTES)
	return offset >= 0 and offset + offset % 2 == decoded.size()


static func _commander_rle_end(bytes: PackedByteArray, offset: int, length: int) -> int:
	while length > 0 and offset < bytes.size():
		var value := bytes[offset]
		offset += 1
		length -= 1
		if value == 0:
			if offset >= bytes.size() or int(bytes[offset]) > length:
				return -1
			length -= int(bytes[offset])
			offset += 1
	return offset if length == 0 else -1


static func load_report(path: String, validator: Callable) -> Error:
	if path.is_empty() or not validator.is_valid():
		return ERR_INVALID_PARAMETER
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return FileAccess.get_open_error()
	var length := source.get_length()
	if length < 22 or length > ReportShare.MAX_ZIP_BYTES:
		return ERR_FILE_CORRUPT
	var bytes := source.get_buffer(length)
	source.close()
	if bytes.size() != length:
		return ERR_FILE_CORRUPT
	var sizes := ReportShare._zip_entry_sizes(bytes)
	if sizes.is_empty():
		return ERR_FILE_CORRUPT
	for name: String in sizes:
		if sizes[name] > ENTRY_LIMITS[name]:
			return ERR_INVALID_DATA

	# ZIPReader takes a path. Give it a private copy of exactly the bytes that passed
	# the size and entry checks, even if the selected file changes or is a content URI.
	var staged := FileAccess.create_temp(FileAccess.WRITE, "orbital-relay-import", "zip")
	if staged == null:
		return FileAccess.get_open_error()
	var written := staged.store_buffer(bytes)
	staged.flush()
	var error := staged.get_error()
	var staged_path := staged.get_path_absolute()
	staged.close()
	if not written or error != OK:
		return error if error != OK else ERR_FILE_CANT_WRITE
	var result := _read_report(staged_path, sizes, validator)
	staged = null
	return result


static func _read_report(path: String, sizes: Dictionary, validator: Callable) -> Error:
	var zip := ZIPReader.new()
	if zip.open(path) != OK:
		return ERR_FILE_CORRUPT
	var names := zip.get_files()
	var has_state := names.has("flight.json")
	if names.size() != sizes.size() or not names.has("report.json") or not names.has("events.jsonl"):
		return ERR_FILE_CORRUPT
	var metadata_bytes := zip.read_file("report.json", true)
	var journal_bytes := zip.read_file("events.jsonl", true)
	if metadata_bytes.size() != sizes["report.json"] or journal_bytes.size() != sizes["events.jsonl"]:
		return ERR_FILE_CORRUPT
	var metadata := SessionIO._parse_save(metadata_bytes)
	var includes_state: Variant = metadata.get("includes_flight_state")
	if metadata.get("game") != ReportShare.REPORT_GAME_ID or not includes_state is bool or includes_state != has_state:
		return ERR_INVALID_DATA
	if not _valid_journal(journal_bytes, metadata.get("event_count")):
		return ERR_INVALID_DATA
	if not has_state:
		return ERR_UNAVAILABLE
	var state_bytes := zip.read_file("flight.json", true)
	zip.close()
	if state_bytes.size() != sizes.get("flight.json", -1):
		return ERR_FILE_CORRUPT
	return OK if _validated(SessionIO._parse_save(state_bytes), validator) else ERR_INVALID_DATA


static func _validated(state: Dictionary, validator: Callable) -> bool:
	if state.is_empty():
		return false
	var accepted: Variant = validator.call(state)
	return accepted is bool and accepted


static func _valid_journal(bytes: PackedByteArray, event_count: Variant) -> bool:
	if not event_count is float or not SessionIO._valid_utf8(bytes):
		return false
	var lines := bytes.get_string_from_utf8().split("\n", false)
	if lines.size() != event_count or lines.size() > SessionIO.MAX_EVENTS:
		return false
	for line: String in lines:
		var encoded := line.to_utf8_buffer()
		if encoded.size() > SessionIO.MAX_EVENT_BYTES or SessionIO._parse_save(encoded).is_empty():
			return false
	return true

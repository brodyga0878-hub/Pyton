extends RefCounted
## Reads Elite saves and previews known fields from a DOS Commander block.
## Only the caller can create or activate a flight.

const ReportShare := preload("res://scripts/android_report_share.gd")
const AndroidSelectedDocument := preload("res://scripts/android_selected_document.gd")
const SessionIO := preload("res://scripts/session_io.gd")
const CommanderRecord := preload("res://scripts/commander_record.gd")
const ENTRY_LIMITS := {
	"report.json": 16 * 1024, # Galaxy, industry and the local economy summary.
	"events.jsonl": SessionIO.MAX_JOURNAL_BYTES,
	"flight.json": SessionIO.MAX_STATE_BYTES,
}
const COMMANDER_VERSION := CommanderRecord.VERSION
const COMMANDER_SCRAMBLE_SEED := 0x12354582
const COMMANDER_SIGNATURE := 0x8b264593
const COMMANDER_FILE_LIMIT := 1024 * 1024
const COMMANDER_PHYSICS_BYTES := 0x984a
const COMMANDER_GAME_BYTES := 0x556a
const COMMANDER_DAY_OFFSET := 4
const COMMANDER_PHASE_OFFSET := 0xe8
const COMMANDER_SYSTEM_OFFSET := 0x010a
const COMMANDER_PLAYER_SLOT_OFFSET := 0x00c0
const COMMANDER_BALANCE_OFFSET := 0x0114
const COMMANDER_CARGO_CAPACITY_OFFSET := 0x0118
const COMMANDER_CARGO_USED_OFFSET := 0x0120
const COMMANDER_HYDROGEN_OFFSET := 0x015a
const COMMANDER_CONTRACT_COUNT_OFFSET := 0x4ef0
const COMMANDER_COMBAT_POINTS_OFFSET := 0x019c
const COMMANDER_FEDERAL_POINTS_OFFSET := 0x01a0
const COMMANDER_IMPERIAL_POINTS_OFFSET := 0x01a4
const COMMANDER_PILOT_OFFSET := 0x5552
const COMMANDER_OBJECT_TABLE_OFFSET := 0x74
const COMMANDER_OBJECT_BYTES := 0x152
const COMMANDER_OBJECT_MODEL_OFFSET := 0x82
const COMMANDER_OBJECT_SLOT_OFFSET := 0x86
const COMMANDER_OBJECT_CONTROL_OFFSET := 0x87
const COMMANDER_OBJECT_DRIVE_OFFSET := 0xd0
const COMMANDER_OBJECT_JET_OFFSET := 0x11e
const COMMANDER_PLAYER_CONTROL := 3
const COMMANDER_FUEL_TONNE := 0x20000000
const DECICREDITS_PER_CREDIT := CommanderRecord.DECICREDITS_PER_CREDIT
const COMMANDER_FLAGS_BYTES := 0x51
const COMMANDER_FIXED_BYTES := 256 + 64
const COMMANDER_MIN_CORE := 4 + COMMANDER_FIXED_BYTES + 6
const COMMANDER_MAX_CORE := 5 + COMMANDER_FIXED_BYTES + 2 * (
	COMMANDER_PHYSICS_BYTES + COMMANDER_GAME_BYTES + COMMANDER_FLAGS_BYTES)


static func load_file(path: String, validator: Callable) -> Dictionary:
	var result := {"format": "", "error": ERR_INVALID_PARAMETER}
	if path.is_empty() or not validator.is_valid():
		return result
	var extension := path.get_file().get_extension().to_lower()
	var selected := _read_selected_bytes(path, ReportShare.MAX_ZIP_BYTES)
	if selected.error != OK:
		result.error = selected.error
		if selected.error == ERR_FILE_CORRUPT and extension in ["zip", "json"]:
			result.format = extension
		return result
	return _load_bytes(selected.bytes, extension, validator)


static func _load_bytes(bytes: PackedByteArray, extension: String, validator: Callable) -> Dictionary:
	var prefix := bytes.slice(0, 64)
	if extension == "zip" or (prefix.size() >= 4 and prefix.decode_u32(0) == 0x04034b50):
		return {"format": "zip", "error": _load_report_bytes(bytes, validator)}
	var json := extension == "json"
	if not json:
		for octet: int in prefix:
			if octet not in [9, 10, 13, 32]:
				json = octet == 123
				break
	var limit := SessionIO.MAX_STATE_BYTES if json else COMMANDER_FILE_LIMIT
	if bytes.is_empty() or bytes.size() > limit:
		return {"format": "json" if json else "", "error": ERR_FILE_CORRUPT}
	if json:
		var state := SessionIO._parse_save(bytes)
		if extension == "json" or not state.is_empty():
			return {"format": "json", "error": OK if _validated(state, validator) else ERR_INVALID_DATA}
	var commander := inspect_commander(bytes)
	if not commander.is_empty():
		return {"format": "commander", "error": ERR_UNAVAILABLE, "commander": commander}
	return {"format": "json" if json else "", "error": ERR_INVALID_DATA if json else ERR_FILE_CORRUPT}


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
		var blocks := _commander_blocks(bytes, start, checksum_at)
		if not blocks.is_empty():
			var game: PackedByteArray = blocks.game
			var profile := {"version": COMMANDER_VERSION, "bytes": bytes.size(), "core_offset": start,
				"physics_bytes": COMMANDER_PHYSICS_BYTES, "game_bytes": COMMANDER_GAME_BYTES,
				"pilot": _commander_pilot(game),
				"rank_points": {
					"combat": game.decode_s32(COMMANDER_COMBAT_POINTS_OFFSET),
					"federal": game.decode_u32(COMMANDER_FEDERAL_POINTS_OFFSET),
					"imperial": game.decode_u32(COMMANDER_IMPERIAL_POINTS_OFFSET),
				},
			}
			profile.merge(_commander_context(game, blocks.physics))
			var balance := game.decode_s32(COMMANDER_BALANCE_OFFSET)
			profile["source_balance_decicredits"] = balance
			if balance >= 0:
				profile["balance_decicredits"] = balance
				@warning_ignore("integer_division")
				profile["balance_credits"] = balance / DECICREDITS_PER_CREDIT
			return profile
	return {}


static func portable_commander(profile: Dictionary) -> Dictionary:
	var points: Dictionary = profile.get("rank_points", {})
	var record := {"version": profile.get("version"), "pilot": profile.get("pilot"),
		"balance_decicredits": profile.get("source_balance_decicredits"), "combat": points.get("combat"),
		"federal": points.get("federal"), "imperial": points.get("imperial")}
	if profile.has("model_id"):
		record["model_id"] = profile.model_id
	for key: String in ["cargo", "port_market", "roster", "flight", "markets"]:
		if profile.has(key):
			record[key] = profile[key]
	for fields: Dictionary in [CommanderRecord.CONTEXT_FIELDS, CommanderRecord.SUPPLY_FIELDS]:
		for key: String in fields:
			if profile.has(key):
				record[key] = profile[key]
	return CommanderRecord.normalize(record)


static func _commander_blocks(bytes: PackedByteArray, start: int, checksum_at: int) -> Dictionary:
	var decoded := bytes.slice(start, checksum_at)
	var checksum := COMMANDER_SCRAMBLE_SEED
	for index in range(0, decoded.size(), 2):
		var word := decoded.decode_u16(index) ^ (checksum & 0xffff)
		decoded.encode_u16(index, word)
		var signed_word := word if word < 0x8000 else word - 0x10000
		checksum = ((checksum + signed_word) * 2) & 0xffffffff
	if decoded.decode_u32(0) != COMMANDER_VERSION or checksum != bytes.decode_u32(checksum_at):
		return {}
	var physics := _commander_rle(decoded, 4, COMMANDER_PHYSICS_BYTES, true)
	if physics.is_empty():
		return {}
	var game := _commander_rle(decoded, int(physics.end) + COMMANDER_FIXED_BYTES, COMMANDER_GAME_BYTES, true)
	if game.is_empty():
		return {}
	var flags := _commander_rle(decoded, int(game.end), COMMANDER_FLAGS_BYTES)
	if flags.is_empty() or int(flags.end) + int(flags.end) % 2 != decoded.size():
		return {}
	return {"game": game.data, "physics": physics.data}


static func _commander_context(game: PackedByteArray, physics: PackedByteArray) -> Dictionary:
	var details := {"day": game.decode_u32(COMMANDER_DAY_OFFSET), "tick": game.decode_u32(0),
		"phase": game[COMMANDER_PHASE_OFFSET], "system_code": game.decode_u32(COMMANDER_SYSTEM_OFFSET)}
	var contracts := game.decode_s32(COMMANDER_CONTRACT_COUNT_OFFSET)
	if contracts >= 0 and contracts <= 6:
		details["contracts"] = contracts
	var hydrogen := game.decode_u16(COMMANDER_HYDROGEN_OFFSET)
	var occupied := game.decode_s32(COMMANDER_CARGO_USED_OFFSET)
	if occupied >= hydrogen and occupied <= game.decode_s32(COMMANDER_CARGO_CAPACITY_OFFSET):
		details["hydrogen_tonnes"] = hydrogen
	var start := _commander_player_offset(game.decode_s32(COMMANDER_PLAYER_SLOT_OFFSET), physics)
	if start >= 0:
		details["model_id"] = physics.decode_u32(start + COMMANDER_OBJECT_MODEL_OFFSET)
		CommanderRecord.World.Motion.extract(details, physics, start)
		var drive := physics[start + COMMANDER_OBJECT_DRIVE_OFFSET]
		details["equipment"] = (physics.decode_u16(start + 0xc8) << 16) | physics.decode_u16(start + 0xca)
		details["shield_raw"] = physics.decode_u16(start + 0xe2)
		var nominal := _commander_nominal_jet(drive)
		if nominal > 0:
			details["drive_id"] = drive
			details["jet_raw"] = physics.decode_u32(start + COMMANDER_OBJECT_JET_OFFSET)
			details["jet_nominal"] = nominal
	CommanderRecord.World.extract(game, details)
	return details


static func _commander_nominal_jet(drive: int) -> int:
	# DOS uses a different nominal reaction tank for each drive. Several drive IDs share a capacity.
	match drive:
		1, 2, 10, 14: return COMMANDER_FUEL_TONNE
		3, 4, 5, 6, 7, 8: return (drive - 1) * COMMANDER_FUEL_TONNE
		9: return 0xffffffff
		11, 12, 13: return (drive - 9) * COMMANDER_FUEL_TONNE
	return 0


static func _commander_player_offset(slot: int, physics: PackedByteArray) -> int:
	if slot < 0:
		return -1
	var start := COMMANDER_OBJECT_TABLE_OFFSET + slot * COMMANDER_OBJECT_BYTES
	if start + COMMANDER_OBJECT_BYTES > physics.size():
		return -1
	# A slot echo and the player control tag distinguish the active hull from
	# inactive, oversized or non-player entries in the saved physics table.
	if physics[start + COMMANDER_OBJECT_SLOT_OFFSET] != slot \
			or physics[start + COMMANDER_OBJECT_CONTROL_OFFSET] != COMMANDER_PLAYER_CONTROL:
		return -1
	return start


static func _commander_rle(bytes: PackedByteArray, offset: int, length: int, capture := false) -> Dictionary:
	var unpacked := PackedByteArray()
	if capture:
		unpacked.resize(length)
	var written := 0
	while written < length and offset < bytes.size():
		var value := bytes[offset]
		offset += 1
		if capture:
			unpacked[written] = value
		written += 1
		if value == 0:
			if offset >= bytes.size() or written + int(bytes[offset]) > length:
				return {}
			written += int(bytes[offset])
			offset += 1
	return {"end": offset, "data": unpacked} if written == length else {}


static func _commander_pilot(game: PackedByteArray) -> String:
	# The original slot used a DOS code page. Treat only plain ASCII as a
	# portable name so the player can choose a readable label in any locale.
	for index in range(COMMANDER_PILOT_OFFSET, game.size()):
		var value := game[index]
		if value == 0:
			return game.slice(COMMANDER_PILOT_OFFSET, index).get_string_from_ascii().strip_edges()
		if value < 0x20 or value > 0x7e:
			return ""
	return ""


static func load_report(path: String, validator: Callable) -> Error:
	if path.is_empty() or not validator.is_valid():
		return ERR_INVALID_PARAMETER
	var selected := _read_selected_bytes(path, ReportShare.MAX_ZIP_BYTES)
	if selected.error != OK:
		return selected.error
	return _load_report_bytes(selected.bytes, validator)


static func _read_selected_bytes(path: String, limit: int) -> Dictionary:
	if OS.has_feature("android") and path.begins_with("content://"):
		return AndroidSelectedDocument.read(path, limit)
	var source := FileAccess.open(path, FileAccess.READ)
	if source == null:
		return {"error": FileAccess.get_open_error()}
	var length := source.get_length()
	if length <= 0 or length > limit:
		return {"error": ERR_FILE_CORRUPT}
	var bytes := source.get_buffer(length)
	source.close()
	if bytes.size() != length:
		return {"error": ERR_FILE_CORRUPT}
	return {"error": OK, "bytes": bytes}


static func _load_report_bytes(bytes: PackedByteArray, validator: Callable) -> Error:
	if bytes.size() < 22 or bytes.size() > ReportShare.MAX_ZIP_BYTES:
		return ERR_FILE_CORRUPT
	var sizes := ReportShare._zip_entry_sizes(bytes)
	if sizes.is_empty():
		return ERR_FILE_CORRUPT
	for name: String in sizes:
		if sizes[name] > ENTRY_LIMITS[name]:
			return ERR_INVALID_DATA

	# ZIPReader takes a path, so stage the same bytes used for validation.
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

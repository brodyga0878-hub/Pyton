extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const ReportShare := preload("res://scripts/android_report_share.gd")
const SessionIO := preload("res://scripts/session_io.gd")
const VoyageImport := preload("res://scripts/voyage_import.gd")
const CommanderRecord := preload("res://scripts/commander_record.gd")
const ShipSystems := preload("res://scripts/ship_systems.gd")
const Library := preload("res://scripts/voyage_library.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Main := preload("res://main.tscn")

var _directory: String
var _checks := 0
var _validator_calls := 0
var _failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_directory = ProjectSettings.globalize_path("user://voyage-import-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	if _expect(DirAccess.make_dir_absolute(_directory) == OK, "Create an isolated directory"):
		_test_report_roundtrip()
		_test_invalid_reports()
		_test_json_and_commander()
		_test_commander_record_roundtrip()
		await _test_commander_copy()
		for path: String in DirAccess.get_files_at(_directory):
			DirAccess.remove_absolute(_directory.path_join(path))
		DirAccess.remove_absolute(_directory)
	for failure: String in _failures:
		printerr(failure)
	print("Voyage ZIP import: %d checks, %d failures" % [_checks, _failures.size()])
	quit(0 if _failures.is_empty() else 1)


func _test_report_roundtrip() -> void:
	var flight := Flight.new()
	flight.credits = 714
	flight.ship.fuel = 69.3
	_expect(flight.market_trade("ore", "buy", 1) and flight.contract_action(), "Create a real purchase and tracked contract")
	var log := SessionIO.new()
	log.trace("probe", {"text": "Проверка 🚀"})
	var archive := _directory.path_join("received by mail.zip")
	var result := log.export_report(flight.snapshot(), archive)
	if not _expect(result.ok and result.includes_flight_state, "Export a complete ZIP to a user-selected filename"):
		return
	var expected_zip := FileAccess.get_file_as_bytes(archive)
	var save_before := _saved_files()
	var restored := Flight.new()
	_expect(VoyageImport.load_report(archive, restored.restore) == OK and restored.credits == flight.credits
		and is_equal_approx(restored.ship.fuel, 69.3) and restored.contract_stage == flight.contract_stage,
		"Restore a real flight, including currency, fuel and the active contract")
	_expect(FileAccess.get_file_as_bytes(archive) == expected_zip and _saved_files() == save_before,
		"Import only reads the selected archive and leaves the active save and backup untouched")
	_expect(VoyageImport.load_report(archive, func(_state: Dictionary) -> int: return 1) == ERR_INVALID_DATA,
		"Acceptance must be an explicit bool from the validator")


func _test_json_and_commander() -> void:
	var flight := Flight.new()
	flight.credits = 502
	var raw := _directory.path_join("standalone-save")
	if not _expect(SessionIO.save_state(flight.snapshot(), raw) == OK, "Write a real unwrapped Elite save"):
		return
	var cold := Flight.new()
	var before := _saved_files()
	var result := VoyageImport.load_file(raw, cold.restore)
	_expect(result.format == "json" and result.error == OK and cold.credits == 502 and _saved_files() == before,
		"Detect the selected standalone JSON by content and validate the restored flight without writing active slots")
	var bytes := _commander_fixture(false)
	var core := VoyageImport.inspect_commander(bytes)
	_expect(core.get("version") == 17 and core.get("core_offset") == 20
		and core.get("physics_bytes") == 0x984a and core.get("game_bytes") == 0x556a
		and core.get("pilot") == "TALVEX" and core.get("balance_decicredits") == 43129
		and core.get("balance_credits") == 4312,
		"Recognize the checked Commander tail behind an opaque mission prefix in a synthetic format fixture")
	_expect(core.get("rank_points") == {"combat": -12, "federal": 0x80000035, "imperial": 1250}
		and core.get("model_id") == 43,
		"Read signed combat points, unsigned military points and the active player model from separate blocks")
	_expect(core.get("system_code") == 0x02a49718 and core.get("phase") == 0x2a and core.get("contracts") == 2
		and core.get("hydrogen_tonnes") == 29 and core.get("jet_raw") == 0x30000000 and core.get("jet_nominal") == 0x60000000,
		"System, docking phase, accepted contract count and both kinds of fuel use their independent offsets")
	for profile: Dictionary in [
		VoyageImport.inspect_commander(_commander_fixture(false, 43129, "TALVEX", 2)),
		VoyageImport.inspect_commander(_commander_fixture(false, 43129, "TALVEX", 3, 115)),
		VoyageImport.inspect_commander(_commander_fixture(false, 43129, "TALVEX", 3, 17, 18)),
	]:
		_expect(profile.get("balance_credits") == 4312 and not profile.has("model_id") and not profile.has("jet_nominal"),
			"An unrelated, out-of-range or mismatched physics object cannot supply the model or reaction tank")
	var input := _directory.path_join("legacy-pilot")
	var writer := FileAccess.open(input, FileAccess.WRITE)
	writer.store_buffer(bytes)
	writer.close()
	var checks_before := _validator_calls
	result = VoyageImport.load_file(input, _validator)
	_expect(result.format == "commander" and result.error == ERR_UNAVAILABLE and _validator_calls == checks_before
		and _saved_files() == before, "Legacy diagnosis cannot submit or replace a flight")
	var ambiguous := bytes.duplicate()
	ambiguous[0] = 0x7b
	result = VoyageImport._load_bytes(ambiguous, "_01", _validator)
	_expect(result.format == "commander" and _validator_calls == checks_before,
		"An opaque DOS prefix resembling JSON falls back to the verified Commander checksum")
	bytes[-1] ^= 0x10
	_expect(VoyageImport.inspect_commander(bytes).is_empty()
		and VoyageImport.inspect_commander(_commander_fixture(true)).is_empty(),
		"A bad checksum or an impossible zero run cannot be diagnosed as a valid core")
	var negative := VoyageImport.inspect_commander(_commander_fixture(false, -21))
	var negative_card := VoyageImport.portable_commander(negative)
	_expect(negative.get("version") == 17 and not negative.has("balance_credits")
		and negative_card.balance_decicredits == -21 and CommanderRecord.initial_credits(negative_card) == 0
		and "-2,1" in CommanderRecord.describe(negative_card),
		"A signed negative balance stays on the card and the new voyage starts at zero")
	var maximum := VoyageImport.inspect_commander(_commander_fixture(false, 0x7fffffff, "БОРИС"))
	_expect(maximum.get("balance_credits") == 214748364 and maximum.get("pilot") == "",
		"Signed positive limits are safe and unknown DOS name encodings allow a manual slot label")


func _test_commander_record_roundtrip() -> void:
	var record := VoyageImport.portable_commander(VoyageImport.inspect_commander(_commander_fixture(false)))
	var flight := Flight.new()
	var native := flight.snapshot()
	_expect(not flight.start_commander_voyage(record, ShipSystems.HAULER_HULL) and flight.snapshot() == native,
		"Reject a crew-dependent hull without modifying the current state")
	var reserve := record.duplicate()
	reserve.hydrogen_tonnes = 0
	reserve.jet_raw = 0
	_expect(CommanderRecord.initial_supplies(reserve, 24) == {"hydrogen": 0, "reaction_percent": 10.0, "starter_reserve": true},
		"Keep a documented starter reserve only for a completely depleted source")
	if not _expect(flight.start_commander_voyage(record, ShipSystems.INTERCEPTOR_HULL) and flight.commander_record() == record
			and flight.credits == 4312 and flight.ship.hull_id == ShipSystems.INTERCEPTOR_HULL
			and flight.mining.cargo_amount("hydrogen") == 12 and is_equal_approx(flight.ship.fuel, 50.0),
			"Start a playable chosen hull with constrained source cargo and the original reaction fraction"):
		return
	var public_copy := flight.commander_record()
	public_copy.pilot = "Other"
	flight.credits += 300
	var imported := flight.snapshot()
	var archive := _directory.path_join("pilot report.zip")
	var log := SessionIO.new()
	var cold := Flight.new()
	_expect(log.export_report(imported, archive).ok and VoyageImport.load_report(archive, cold.restore) == OK
		and cold.commander_record() == record and cold.credits == 4612 and cold.career.snapshot() == flight.career.snapshot()
		and cold.ship.hull_id == ShipSystems.INTERCEPTOR_HULL and cold.combat.ordnance.slots.size() == 6
		and cold.mining.cargo_amount("hydrogen") == 12 and is_equal_approx(cold.ship.fuel, 50.0),
		"The ZIP preserves the chosen hull, rack capacity, supplies, original dossier and independent active progress")
	_expect(not native.has("dos_commander"), "An ordinary flight has no fictional import history in its save")
	for pair: Array in [["combat", -2147483649], ["federal", -1], ["imperial", 2.5], ["model_id", 4294967296],
			["pilot", "A\nB"], ["version", 0x12], ["unexpected_field", 11], ["phase", 256], ["contracts", 7],
			["jet_nominal", 0], ["hydrogen_tonnes", -1]]:
		var invalid := imported.duplicate(true)
		invalid.dos_commander[pair[0]] = pair[1]
		_expect(not flight.restore(invalid) and flight.snapshot() == imported,
			"An invalid Commander field cannot change an active flight: " + str(pair[0]))
	native.schema = 74
	_expect(flight.restore(native) and flight.commander_record().is_empty(),
		"Restoring a pre-card save clears the previous flight's import history")


func _test_commander_copy() -> void:
	var path := _directory.path_join("portable-identity")
	var bytes := _commander_fixture(false)
	var writer := FileAccess.open(path, FileAccess.WRITE)
	if not _expect(writer != null and writer.store_buffer(bytes), "Write a synthetic input file for the live importer"):
		return
	writer.close()
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Main.instantiate()
	game.show_voyage_menu_on_launch = true
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight.credits = 207
	game._flight_active = true
	game._open_voyages()
	await process_frame
	var before: Dictionary = game.flight.snapshot()
	var autosaves := _saved_files()
	var slots_before := Library.list_slots()
	game._import_voyage_file(path)
	await process_frame
	var menu: Node = game._voyages
	_expect(menu._pending_action == "commander_copy" and menu._name_field.text == "Commander · TALVEX"
		and "4312,9" in menu._prompt.text and "Федерация 2147483701" in menu._prompt.text
		and "код корпуса 43" in menu._prompt.text and viewport.get_visible_rect().encloses(menu._accept.get_global_rect()),
		"The narrow preview displays source counters and model separately from the transferable balance")
	_tap(viewport, menu._cancel)
	await process_frame
	_expect(menu._pending_action.is_empty() and Library.list_slots() == slots_before and _saved_files() == autosaves,
		"Cancel clears the preview without creating a slot or modifying autosaves")
	game._import_voyage_file(path)
	var name := "Test Commander %d" % Time.get_ticks_usec()
	menu._name_field.text = name
	await process_frame
	var hull_button: Button = menu._commander_hull
	_expect(hull_button.visible and viewport.get_visible_rect().encloses(hull_button.get_global_rect()),
		"The compact phone confirmation exposes a usable hull selector")
	_tap(viewport, hull_button)
	var chosen := CommanderRecord.compatible_hulls()[1]
	_expect(ShipSystems.profile(chosen).name in hull_button.text and "тяга 50.0%" in menu._prompt.text,
		"A real touch revises the hull and previews the tank reserve")
	_tap(viewport, menu._accept)
	await process_frame
	var slot_id := ""
	for slot: Dictionary in Library.list_slots():
		if slot.name == name:
			slot_id = slot.id
			break
	var reloaded := Flight.new()
	var record := VoyageImport.portable_commander(VoyageImport.inspect_commander(bytes))
	_expect(not slot_id.is_empty() and Library.load_slot(slot_id, reloaded.restore)
		and reloaded.credits == 4312 and reloaded.system_id == Catalog.SOLAR_SYSTEM
		and reloaded.target == Catalog.SOLAR_EARTH and reloaded.contract_stage == 0
		and reloaded.commander_record() == record and reloaded.ship.hull_id == chosen
		and reloaded.mining.cargo_amount("hydrogen") == reloaded.ship.cargo_capacity(),
		"Confirming saves an independent Earth voyage with the selected hull and the verified source data")
	_expect(game.flight.snapshot() == before and _saved_files() == autosaves
		and FileAccess.get_file_as_bytes(path) == bytes,
		"The source file, active flight, and autosaves remain intact throughout named import")
	game._import_voyage_file(path)
	menu._name_field.text = name
	await process_frame
	_tap(viewport, menu._accept)
	await process_frame
	_expect(menu._pending_action == "commander_copy" and menu._name_field.text == name
		and "уже есть" in menu._status.text and Library.list_slots().size() == slots_before.size() + 1,
		"A duplicate slot keeps the approved input on screen so the player can edit and retry")
	var retried := name + " B"
	menu._name_field.text = retried
	await process_frame
	_tap(viewport, menu._accept)
	await process_frame
	var retry_id := ""
	for slot: Dictionary in Library.list_slots():
		if slot.name == retried:
			retry_id = slot.id
			break
	_expect(not retry_id.is_empty() and menu._pending_action.is_empty()
		and Library.load_slot(retry_id, reloaded.restore) and reloaded.credits == 4312,
		"The edited name succeeds without reopening the file chooser")
	game._voyage_action("load", retry_id, "")
	game._open_voyages()
	await process_frame
	var card_button: Button = menu._actions["commander_card"]
	if _expect(card_button.visible and viewport.get_visible_rect().encloses(card_button.get_global_rect()),
			"The imported pilot card remains accessible at phone size after opening the saved voyage"):
		_tap(viewport, card_button)
		await process_frame
		_expect("TALVEX" in menu._status.text and "4312,9" in menu._status.text
			and "Империя 1250" in menu._status.text and "код корпуса 43" in menu._status.text
			and "Сектор DOS (0, 0)" in menu._status.text and "активные контракты DOS 2" in menu._status.text
			and "01.01.3250" in menu._status.text,
			"A real touch shows the persisted pilot card after cold loading the same named slot")
	if not retry_id.is_empty():
		Library.delete_slot(retry_id)
	if not slot_id.is_empty():
		Library.delete_slot(slot_id)
	viewport.queue_free()
	await process_frame


func _tap(viewport: SubViewport, button: Button) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.pressed = pressed
		event.position = button.get_global_rect().get_center()
		viewport.push_input(event, true)


func _commander_fixture(malformed: bool, balance := 43129, pilot := "TALVEX", control_tag := 3,
		player_slot := 17, slot_echo := 17) -> PackedByteArray:
	var core := PackedByteArray([17, 0, 0, 0])
	for block: int in [0x984a, 0x556a, 0x51]:
		var expanded := PackedByteArray()
		expanded.resize(block)
		if block == 0x984a:
			var object_start := 0x74 + 17 * 0x152
			expanded.encode_u32(object_start + 0x82, 43)
			expanded[object_start + 0x86] = slot_echo
			expanded[object_start + 0x87] = control_tag
			expanded[object_start + 0xd0] = 4
			expanded.encode_u32(object_start + 0x11e, 0x30000000)
		if block == 0x556a:
			expanded.encode_u32(0, 0x80000000)
			expanded.encode_u32(4, 0x00121cf7)
			expanded.encode_s32(0x00c0, player_slot)
			expanded[0xe8] = 0x2a
			expanded.encode_u32(0x010a, 0x02a49718)
			expanded.encode_s32(0x0114, balance)
			expanded.encode_s32(0x0118, 48)
			expanded.encode_s32(0x0120, 31)
			expanded.encode_u16(0x015a, 29)
			expanded.encode_s32(0x019c, -12)
			expanded.encode_u32(0x01a0, 0x80000035)
			expanded.encode_u32(0x01a4, 1250)
			expanded.encode_s32(0x4ef0, 2)
			var encoded := pilot.to_utf8_buffer()
			for i in range(encoded.size()):
				expanded[0x5552 + i] = encoded[i]
		if malformed and block == 0x51:
			core.append_array(PackedByteArray([0, 255]))
		else:
			var cursor := 0
			while cursor < expanded.size():
				var value := expanded[cursor]
				core.append(value)
				cursor += 1
				if value == 0:
					var following := 0
					while following < 255 and cursor < expanded.size() and expanded[cursor] == 0:
						following += 1
						cursor += 1
					core.append(following)
		if block == 0x984a:
			var fixed := PackedByteArray()
			fixed.resize(320)
			fixed[9] = 238
			core.append_array(fixed)
	if core.size() % 2 != 0:
		core.append(0)
	var seal := 0x12354582
	for index in range(0, core.size(), 2):
		var original := core.decode_s16(index)
		core.encode_u16(index, (original ^ seal) & 0xffff)
		seal = (2 * (seal + original)) & 0xffffffff
	var wrapped := PackedByteArray()
	wrapped.resize(20)
	wrapped.append_array(core)
	wrapped.resize(wrapped.size() + 4)
	wrapped.encode_u32(wrapped.size() - 4, seal)
	return wrapped


func _test_invalid_reports() -> void:
	var snapshot := Flight.new().snapshot()
	var valid_state := JSON.stringify(snapshot, "", true, true).to_utf8_buffer()
	var metadata := {"game": "Орбитальный рейс", "includes_flight_state": true, "event_count": 0}
	_check_archive("extra entry", metadata, valid_state, "", {"../flight.json": valid_state}, ERR_FILE_CORRUPT)
	_check_archive("unknown entry case", metadata, null, "", {"Flight.json": valid_state}, ERR_FILE_CORRUPT)
	_check_archive("missing flight", metadata, null, "", {}, ERR_INVALID_DATA)
	var journal_only := metadata.duplicate()
	journal_only.includes_flight_state = false
	_check_archive("journal only", journal_only, null, "", {}, ERR_UNAVAILABLE)
	_check_archive("unexpected flight", journal_only, valid_state, "", {}, ERR_INVALID_DATA)
	var wrong_type := metadata.duplicate()
	wrong_type.includes_flight_state = 1
	_check_archive("non-boolean flight flag", wrong_type, valid_state, "", {}, ERR_INVALID_DATA)
	var foreign := metadata.duplicate()
	foreign.game = "Another game"
	_check_archive("different game", foreign, valid_state, "", {}, ERR_INVALID_DATA)
	var wrong_count := metadata.duplicate()
	wrong_count.event_count = 1
	_check_archive("inconsistent event count", wrong_count, valid_state, "", {}, ERR_INVALID_DATA)
	_check_archive("invalid journal line", wrong_count, valid_state, "broken\n", {}, ERR_INVALID_DATA)
	_check_archive("non-UTF8 state", metadata, PackedByteArray([0x7b, 0xc0, 0x7d]), "", {}, ERR_INVALID_DATA)
	_check_archive("malformed state", metadata, "[1, 2, 3]".to_utf8_buffer(), "", {}, ERR_INVALID_DATA)
	_check_archive("oversized expanded state", metadata, " ".repeat(SessionIO.MAX_STATE_BYTES + 1).to_utf8_buffer(),
		"", {}, ERR_FILE_CORRUPT)
	var bad_crc := _directory.path_join("altered crc.zip")
	if _expect(_create_zip(bad_crc, metadata, valid_state, "", {}) and _alter_crc(bad_crc, "flight.json"),
		"Create a ZIP with valid JSON bytes and bad CRC headers"):
		var print_errors := Engine.print_error_messages
		Engine.print_error_messages = false # ZIPReader logs the expected CRC failure.
		var result := VoyageImport.load_report(bad_crc, _validator)
		Engine.print_error_messages = print_errors
		_expect(result == ERR_FILE_CORRUPT, "Reject a CRC mismatch even when the underlying flight still parses")
	var empty_bad_crc := _directory.path_join("altered empty crc.zip")
	if _expect(_create_zip(empty_bad_crc, metadata, valid_state, "", {}) and _alter_crc(empty_bad_crc, "events.jsonl"),
		"Create a ZIP with a bad CRC for its empty journal"):
		_expect(VoyageImport.load_report(empty_bad_crc, _validator) == ERR_FILE_CORRUPT,
			"Distinguish a corrupt journal from valid empty contents")

	snapshot.credits = -1
	var invalid := _directory.path_join("invalid flight schema fields.zip")
	if _expect(_create_zip(invalid, metadata, JSON.stringify(snapshot).to_utf8_buffer(), "", {}), "Create a semantic rejection fixture"):
		var candidate := Flight.new()
		var credits := candidate.credits
		_expect(VoyageImport.load_report(invalid, candidate.restore) == ERR_INVALID_DATA and candidate.credits == credits,
			"The flight validator rejects a structurally valid ZIP with impossible state")
	var oversized := _directory.path_join("oversized.zip")
	var file := FileAccess.open(oversized, FileAccess.WRITE)
	if _expect(file != null, "Create an oversized raw archive fixture"):
		file.seek(ReportShare.MAX_ZIP_BYTES)
		file.store_8(0)
		file.close()
		_expect(VoyageImport.load_report(oversized, _validator) == ERR_FILE_CORRUPT, "Reject a ZIP above the raw file-size limit")
	_expect(VoyageImport.load_report(_directory.path_join("missing.zip"), _validator) != OK,
		"An unreadable input fails before involving the flight validator")
	_expect(_validator_calls == 0, "Invalid or journal-only input never reaches the validator")


func _check_archive(label: String, metadata: Dictionary, state: Variant, journal: String, extras: Dictionary, error: Error) -> void:
	var path := _directory.path_join(label + ".zip")
	if _expect(_create_zip(path, metadata, state, journal, extras), "Create archive: " + label):
		_expect(VoyageImport.load_report(path, _validator) == error, "Reject archive: " + label)


func _create_zip(path: String, metadata: Dictionary, state: Variant, journal: String, extras: Dictionary) -> bool:
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return false
	var entries := {"report.json": JSON.stringify(metadata).to_utf8_buffer(), "events.jsonl": journal.to_utf8_buffer()}
	if state != null:
		entries["flight.json"] = state
	entries.merge(extras)
	for name: String in entries:
		if zip.start_file(name) != OK or zip.write_file(entries[name]) != OK or zip.close_file() != OK:
			zip.close()
			return false
	return zip.close() == OK


func _alter_crc(path: String, entry: String) -> bool:
	var bytes := FileAccess.get_file_as_bytes(path)
	var end := bytes.size() - 22
	var central := int(bytes.decode_u32(end + 16))
	for index in range(bytes.decode_u16(end + 10)):
		var size := bytes.decode_u16(central + 28)
		if bytes.slice(central + 46, central + 46 + size).get_string_from_ascii() == entry:
			var local := int(bytes.decode_u32(central + 42))
			var crc := bytes.decode_u32(central + 16) ^ 1
			bytes.encode_u32(central + 16, crc)
			bytes.encode_u32(local + 14, crc)
			var file := FileAccess.open(path, FileAccess.WRITE)
			return file != null and file.store_buffer(bytes)
		central += 46 + size + bytes.decode_u16(central + 30) + bytes.decode_u16(central + 32)
	return false


func _saved_files() -> Array:
	var result := []
	for path in [SessionIO.SAVE_PATH, SessionIO.SAVE_PATH + ".previous"]:
		result.append(FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null)
	return result


func _validator(_state: Dictionary) -> bool:
	_validator_calls += 1
	return true


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

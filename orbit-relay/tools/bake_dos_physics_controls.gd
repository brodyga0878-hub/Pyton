extends SceneTree
# Run from the reference project (one level above orbit-relay).
# godot --headless --path .. --script res://orbit-relay/tools/bake_dos_physics_controls.gd
# Keep the raw inputs used by the mobile subset and native output words.
const PATH := "res://tests/fixtures/"
const EXE := "d919566140abfc298bc9929bc9141d92526586821f017be1336253a04bca1e72"


func _initialize() -> void:
	var bank_class := load("res://scripts/source_reference_bank.gd")
	if bank_class == null:
		quit(1)
		return
	var gravity: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH + "source_gravity_native.json"))
	var bank: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PATH + "source_reference_bank_native.json"))
	assert(gravity.source_sha256 == EXE and bank.source_executable_sha256 == EXE)
	var out := {"source": EXE, "mass": [], "kick": [], "drift": [], "selection": []}
	for row: Dictionary in gravity.mass_cases:
		out.mass.append([row.record_hex.left(8), row.expected_a4_u32])
	for row: Dictionary in gravity.cases:
		var body := str(row.body_hex).hex_decode()
		var result := str(row.expected.body_hex).hex_decode()
		var parent := str(row.parent_hex).hex_decode()
		out.kick.append([body.slice(0x3e, 0x57).hex_encode(), _speed(body), parent.decode_u32(0xa4),
			row.step_s32, _speed(result)])
	for row: Dictionary in gravity.integration_cases:
		var body := str(row.body_hex).hex_decode()
		var result := str(row.expected_body_hex).hex_decode()
		out.drift.append([body.slice(0x3e, 0x56).hex_encode(), _speed(body),
			row.step_words, result.slice(0x3e, 0x56).hex_encode()])
	for row: Dictionary in bank.cases:
		if row.operation != "select_parent":
			continue
		var body := str(row.body_hex).hex_decode()
		var result := str(row.expected_body_hex).hex_decode()
		var flags := str(row.flags_hex).hex_decode()
		var objects := {}
		for key: String in row.objects_by_index:
			objects[int(key)] = str(row.objects_by_index[key]).hex_decode()
		var state: RefCounted = bank_class.new()
		assert(state.configure(body, objects, flags, {"tick_u32": 0, "day_u32": 0}))
		var options := {}
		for index: int in objects:
			var entry: PackedByteArray = objects[index]
			options[index] = [entry[0x56], entry.decode_s16(0xda), state._distance_shift(index, row.source_frame_byte), flags[index] & 16]
		out.selection.append([body[0x56], body[0x57], options, result[0x56]])
	var file := FileAccess.open("res://orbit-relay/tests/fixtures/dos_physics_controls.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(out))
	file.close()
	quit()


func _speed(body: PackedByteArray) -> String:
	return body.slice(0x8c, 0x98).hex_encode() + body.slice(0xec, 0xf2).hex_encode()

extends SceneTree

const Names := preload("res://scripts/sector_names.gd")

# From the valid native source_system_definition_native.json cases, independent of
# the implementation. Hash the ASCII lines "<unsigned id> <name>\n", sorted by id.
const FIXED_DIGEST := "d6680b219d864c9ce72a64aceb650a69e3cd82bc1a394c2595d41e1dc458c279"
const PROCEDURAL_DIGESTS := {
	Vector3i(4096, 4096, 22): "8d63eab39949e8d55b14b2a03cfab0a68b5f96e2da7743e083355455737af6f8",
	Vector3i(4000, 5400, 37): "d0673bae00d0dfe738e76cae9fa94b04e7966bff3231654f57ad02eb70a819c7",
	Vector3i(5352, 4287, 58): "4ce83d1f7ddbdc43c14811d7fc23ddae9006f31a41b5bb3e663ec67cadf32b41",
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var exact := Names.exact_names()
	_expect(exact.size() == 117, "Number of fixed names")
	_expect(exact.get(44341016) == "Sol", "Sol at the native packed id")
	_expect(exact.get(44341016 + (1 << 26)) == "Alpha Centauri", "Slot bits follow the two axes")
	_expect(Names.original(5909, 5406, 0) == "Lave", "Lave")
	_expect(Names.original(5909, 5407, 3) == "Quator", "Last fixed name")
	var ids := exact.keys()
	ids.sort()
	var text := ""
	for id: int in ids:
		var actual := Names.original(id & 8191, (id >> 13) & 8191, id >> 26)
		_expect(actual == exact[id], "Fixed name at %d" % id)
		text += "%d %s\n" % [id, actual]
	_expect(text.sha256_text() == FIXED_DIGEST, "All native fixed names including spelling and spaces")
	exact.clear()
	_expect(Names.exact_names().size() == 117, "A caller cannot mutate the name index")

	for sample: Vector3i in PROCEDURAL_DIGESTS:
		var lines := ""
		for slot in range(sample.z):
			var id := (slot << 26) | (sample.y << 13) | sample.x
			lines += "%d %s\n" % [id, Names.original(sample.x, sample.y, slot)]
		_expect(lines.sha256_text() == PROCEDURAL_DIGESTS[sample], "Native sector %s" % sample)
	_expect(Names.original(789, 5564, 1) == "Exackla", "Low x coordinate")
	_expect(Names.original(6922, 6662, 4) == "Fatida", "High x and y coordinates")
	_expect(Names.original(5911, 5416, 6) == "Gateway", "Single procedural name override")
	_expect(Names.original(5911, 5416, 5) != "Gateway", "Override applies only to slot 6")

	for cell in [Vector2i.ZERO, Vector2i(5912, 5411), Vector2i(5908, 5407), Vector2i(5908, 5406), Vector2i(5910, 5416)]:
		_expect(Names.original(cell.x, cell.y, 0).is_empty(), "Empty reserved sector %s" % cell)
	_expect(Names.original(5912, 5412, 11).is_empty(), "Fixed names cannot spill into a neighboring sector")
	for address in [Vector3i(-1, 0, 0), Vector3i(0, -1, 0), Vector3i(8192, 0, 0), Vector3i(0, 8192, 0),
			Vector3i(4096, 4096, -1), Vector3i(4096, 4096, 62), Vector3i(8191, 8191, 63)]:
		_expect(Names.original(address.x, address.y, address.z).is_empty(), "Invalid address %s" % address)
	print("Sector names: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)

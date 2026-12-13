extends SceneTree
## Round-trip dense addresses, slot permutations and simultaneous flight layouts.
const Density := preload("res://scripts/sector_density.gd")
const Names := preload("res://scripts/sector_names.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Passengers := preload("res://scripts/passengers.gd")
const Session := preload("res://scripts/session_io.gd")
const Route := preload("res://scripts/galactic_route.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_index()
	_test_references()
	_test_layouts()
	print("Sector density: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _test_index() -> void:
	_expect(FileAccess.get_sha256(Density.INDEX_PATH) == "76c46a20cfddd76b56f1d4e96708a4f7b7aa1c6bcb7d404d2235427091233e24",
		"Index, protected intervals, 117 fixed positions and overview have the reviewed checksum")
	_expect(Density._prefix.size() == 1048577 and Density._prefix[0] == 0 and Density._prefix[-1] == Streamed.SYSTEMS,
		"Only streamed addresses are represented by prefix sums")
	_expect(Density.address(-1).z == -1 and Density.address(Streamed.SYSTEMS).z == -1, "Invalid ordinals have no slot")
	var checked := {}
	for sector_y in range(-20, 21):
		for sector_x in range(-20, 21):
			var sector := Vector2i(sector_x, sector_y)
			var before := Streamed.sector_ordinals(sector, true)
			_expect(before == Streamed.sector_ordinals(sector) and before.size() == 14, "Preserved local sector %s" % sector)
			for slot in range(before.size()):
				var ordinal := before[slot]
				checked[ordinal] = true
				var now := Streamed.position_at(ordinal, sector, slot)
				_expect(now == Streamed.position_at(ordinal, sector, slot, true), "Preserved position %d" % ordinal)
	_expect(checked.size() == 23534, "All protected addresses are distinct")
	# Deliberately discard the forward cache before testing reverse lookup.
	Density._addresses.clear()
	for ordinal: int in checked:
		if Streamed.address(ordinal) != Streamed.address(ordinal, true):
			_expect(false, "Stable reverse lookup %d" % ordinal)
			break
	for i in range(Density._swap_from.size()):
		var first := Density._swap_from[i]
		var last := first + Density._swap_size[i] - 1
		_expect(Density._permute(first) == Density._swap_to[i] and Density._permute(Density._permute(last)) == last,
			"Every remapped interval has an inverse at both ends")
	var random := RandomNumberGenerator.new()
	random.seed = 149
	var probes := [0, 1, 2, Streamed.SYSTEMS - 2, Streamed.SYSTEMS - 1]
	for i in range(2048):
		probes.append(random.randi_range(0, Streamed.SYSTEMS - 1))
	for ordinal: int in probes:
		var raw := Streamed.address(ordinal)
		var coordinates := Vector2i(raw.x, raw.y)
		var ids := Streamed.sector_ordinals(coordinates)
		var position := Catalog.system_position3(Catalog.SYSTEM_COUNT + ordinal)
		var cell := Vector2i(floori(position.x / 8.0), floori(position.y / 8.0))
		_expect(cell == coordinates and ids.size() == Streamed.sector_count(cell)
			and raw.z >= 0 and raw.z < ids.size() and ids[raw.z] == ordinal, "Round trip %d" % ordinal)
	_expect(Density._blocks.size() <= 512 and Density._positions.size() <= 512
		and Density._addresses.size() < 8192 + 62, "Travel does not permanently cache the entire galaxy")


func _test_references() -> void:
	var exact := Names.exact_names()
	exact[Names.GATEWAY_ID] = "Gateway"
	for raw: int in exact:
		var coordinates := Vector2i(raw & 8191, (raw >> 13) & 8191) - Density.OFFSET
		var ids := Streamed.sector_ordinals(coordinates)
		var slot := raw >> 26
		if slot >= ids.size():
			_expect(false, "Missing reference %s" % exact[raw])
			continue
		var id := Catalog.SOLAR_SYSTEM if exact[raw] == "Sol" else Catalog.SYSTEM_COUNT + ids[slot]
		var source := Catalog.sector_reference(id)
		_expect(source.get("id") == raw and source.get("name") == exact[raw], "Reference %s" % exact[raw])
	var vacant := Vector2i(5912, 5411) - Density.OFFSET
	_expect(Density.original_count(vacant) == 0 and Streamed.sector_count(vacant) == 14
		and Catalog.sector_reference(Catalog.SYSTEM_COUNT + Streamed.sector_ordinals(vacant)[0]).is_empty(),
		"An extra campaign slot in an originally empty sector has no historical designation")


func _test_layouts() -> void:
	var old := Flight.new()
	var modern := Flight.new()
	var id := Catalog.GALAXY_CENTER_SYSTEM
	modern.cartography.mark_discovered(id, 0.0)
	var snapshot := modern.snapshot()
	_expect(snapshot.galaxy_layout == 2 and modern.restore(snapshot) and not modern.legacy_galaxy(),
		"A new voyage with far discoveries keeps its index")
	snapshot.erase("galaxy_layout")
	_expect(old.restore(snapshot) and old.legacy_galaxy() and old.snapshot().galaxy_layout == 1,
		"A pre-index flight with far discoveries keeps the old addresses")
	var again := Flight.new()
	_expect(again.restore(old.snapshot()) and again.legacy_galaxy() and not modern.legacy_galaxy(),
		"A legacy and current session can coexist")
	for bad in [-1, 0, 3, 1.5, "1", true, null]:
		var broken := old.snapshot()
		broken.galaxy_layout = bad
		var previous := modern.snapshot()
		_expect(not modern.restore(broken) and modern.snapshot() == previous, "Reject invalid layout marker atomically")
	old.jump_target = id
	modern.jump_target = id
	var old_report := Session._galaxy_summary(old)
	var new_report := Session._galaxy_summary(modern)
	_expect(old_report.layout == 1 and old_report.destination.sector == [128, -48]
		and not old_report.destination.has("dos_reference") and new_report.layout == 2
		and new_report.destination.sector == [-1816, -1317] and new_report.destination.dos_reference.x == 4096,
		"Diagnostic destination matches the actual voyage and never invents an old-layout DOS match")
	var neighbor := Catalog.SYSTEM_COUNT + Streamed.sector_ordinals(Streamed.LEGACY_CORE + Vector2i.RIGHT, true)[0]
	var path: Array[int] = [id, neighbor]
	_expect(Route.describe(path, Callable(), Callable(), true).distance == 8.0 and Route.describe(path).distance != 8.0,
		"Distances distinguish the two layouts for identical IDs")
	_expect(old.jump_tariff(id, neighbor) != modern.jump_tariff(id, neighbor)
		and old.jump_travel_seconds(id, neighbor) != modern.jump_travel_seconds(id, neighbor),
		"Tariff and transit duration use the flight layout")
	var port := Catalog.FIRST_RECURSIVE_PORT_SITE + 1
	var former := Passengers.offer(0, port, false, 25, true)
	var current := Passengers.offer(0, port)
	_expect(former.fare != current.fare and former.duration != current.duration,
		"Passenger pricing follows the layout of distant settlements")
	old.passengers.begin(0, port, 0.0)
	var receipt := old.passengers.snapshot()
	_expect(again.passengers.restore(receipt, 0.0) and again.passengers.status(0.0).fare == former.fare
		and not modern.passengers.restore(receipt, 0.0), "Passenger deadlines survive the old layout only")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 8:
			printerr(message)

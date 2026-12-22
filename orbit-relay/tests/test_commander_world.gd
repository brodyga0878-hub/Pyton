extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Card := preload("res://scripts/commander_record.gd")
const World := Card.World
const SOL := 44341016
var checks := 0
var failures := 0

func _initialize() -> void:
	for system: int in Catalog.DosFlight.Index.SYSTEMS:
		var code := int(Catalog.DosFlight.Index.SYSTEMS[system][0])
		_check(World.system_for(code) == system, "Packed address %d" % code)
	var record := _record()
	if _check(not record.is_empty(), "Decode bounded DOS blocks"):
		_check(record.roster.size() == 2 and int(record.roster[1].reward) == 230 and record.cargo.water == 2, "Read six-slot mission table and cargo array")
		_check(Card.compatible_hulls(record).back() == World.SOURCE, "Offer optional original-hull copy")
		_transfer(record)
		_invalid(record)
	print("Commander world: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func _record() -> Dictionary:
	var game := PackedByteArray()
	game.resize(Import.COMMANDER_GAME_BYTES)
	var objects := PackedByteArray()
	objects.resize(Import.COMMANDER_PHYSICS_BYTES)
	var at := 0x74 + 0x152 * 17
	game.encode_u32(4, 1187063)
	game.encode_u32(0xc0, 17)
	game[0xe8] = 0x2a
	game.encode_u32(0x10a, SOL)
	game.encode_u32(0x118, 40)
	game.encode_u32(0x120, 5)
	game.encode_u16(0x134, 2)
	game.encode_u16(0x15a, 3)
	game.encode_u32(0x4ef0, 2)
	for i in range(2):
		var job := 0x4ef4 + i * 0x34
		game.encode_u32(job, 200 + i)
		game[job + 4] = 3
		game[job + 5] = i
		game.encode_u32(job + 6, 44373790)
		game.encode_u32(job + 14, 1187065)
		game.encode_u32(job + 18, 220 + 10 * i)
		game.encode_u32(job + 48, SOL)
	var ports: Array[int] = []
	for id: int in Catalog.ports_for(Catalog.SOLAR_SYSTEM):
		if Catalog.is_dos_site(id):
			ports.append(id)
	ports.sort_custom(func(a: int, b: int) -> bool: return Catalog.site(a).dos_index < Catalog.site(b).dos_index)
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var slot := ports.find(london)
	game.encode_u16(0x20e, slot)
	game.encode_u32(0x442, ports.size())
	game[0xc5] = 42
	var market := 0x44a + 0x322 * slot
	game[market + 0x130] = 42
	game.encode_u32(market + 4, 19)
	objects.encode_u32(at + 0x82, 38)
	objects[at + 0x86] = 17
	objects[at + 0x87] = 3
	objects[at + 0xd0] = 3
	objects.encode_u16(at + 0xca, 0x4180)
	objects.encode_u16(at + 0xe2, 64)
	objects.encode_u32(at + 0x11e, 0x20000000)
	var record := Import._commander_context(game, objects)
	record.merge({"version": 17, "pilot": "C", "balance_decicredits": 700, "combat": 0, "imperial": 0, "federal": 0})
	return Card.normalize(record)

func _transfer(record: Dictionary) -> void:
	var pilot := Flight.new()
	if not _check(pilot.start_commander_voyage(record, World.SOURCE), "Create a separate voyage"):
		return
	_check(pilot.ship.dos_model == 38 and pilot.ship.dos_drive == 3 and pilot.ship.heat_shield and pilot._hyperspace.installed
		and pilot.combat.ecm_advanced and pilot.combat.shield_fitted, "Retain model, drive, ECM, cloud analyser, shield and heat shield")
	_check(pilot.mining.cargo_amount("water") == 2 and pilot.mining.cargo_amount("hydrogen") == 3, "Carry over source supplies")
	_check(pilot.docked == Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6) and pilot.market.stock(pilot.docked, "water") == 19, "Match landing and market by validated port index")
	var cold := Flight.new()
	if _check(Session.save_state(pilot.snapshot(), "user://source.json") == OK and cold.restore(Session.load_single_state("user://source.json")), "Disk roundtrip with DOS market and contracts"):
		cold._dock()
		var again := Flight.new()
		_check(cold.credits == 300 and again.restore(cold.snapshot()), "Pay only completed duty at source")
		again._dock()
		_check(again.credits == cold.credits, "No repeat payment")
		var file := "user://source.zip"
		_check(Session.new().export_report(again.snapshot(), file).ok and Import.load_report(file, pilot.restore) == OK and pilot.credits == 300,
			"ZIP roundtrip after settlement")
	var flight := record.duplicate(true)
	flight.erase("port_market")
	flight.phase = 0
	flight.system_code = 44373790
	var alternate := Flight.new()
	_check(alternate.start_commander_voyage(flight, World.SOURCE) and alternate.system_id == 823790 and alternate.docked < 0
		and Flight.new().restore(alternate.snapshot()), "Unknown flight position maps to safe arrival in correct system")
	_check(World.return_duty(record.roster[1], record, 4.0 * 86400.0) == "expired", "Outstanding missions retain deadline")
	_check(World.return_duty(record.roster[0], record, 3.0 * 86400.0) == "expired", "Pending task expires even without active target")
	var due: Dictionary = record.roster[0].duplicate()
	due.kind = 1
	due.day = record.day
	_check(World.return_duty(due, record, 0) == "archive" and World.return_duty(due, record, 10.0) == "expired", "Assassination mission tick boundary")
	var exposed := pilot.commander_record()
	exposed.cargo.water = 50
	_check(pilot.commander_record().cargo.water == 2, "Independent nested records")

func _invalid(record: Dictionary) -> void:
	for field: String in ["port_market", "cargo", "roster", "closed"]:
		var corrupt := record.duplicate(true)
		match field:
			"port_market": corrupt.port_market.stock.pop_back()
			"cargo": corrupt.cargo.water = -1
			"roster": corrupt.roster[0].state = 0.5
			"closed": corrupt["closed"] = 8
		_check(Card.normalize(corrupt).is_empty(), "Reject malformed " + field)

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok

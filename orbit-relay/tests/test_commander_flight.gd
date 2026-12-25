extends SceneTree
const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Card := preload("res://scripts/commander_record.gd")
const Motion := Card.World.Motion
const EARTH := Catalog.SOLAR_EARTH
const EARTH_SLOT := 115 - 5
const PLAYER := 0x74 + 0x152 * 17
const PARENT := 0x74 + 0x152 * EARTH_SLOT
const OFFSET := Vector3(12, 208, -32)
const SPEED := Vector3(1, -0.5, 2)
var checks := 0
var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	for phase: int in [0, 2]:
		_resume(phase)
	_invalid()
	print("DOS Commander free flight · %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr("Failure ", label)
		failures += 1
	return ok


func _objects(offset := OFFSET, velocity := SPEED) -> PackedByteArray:
	var physics := PackedByteArray()
	physics.resize(Import.COMMANDER_PHYSICS_BYTES)
	var gravity: int = Catalog.site(EARTH).dos_gravity
	var force := Dynamics.DosForce.new(gravity, Orbit.body_gravity_parameter(EARTH))
	var body := force.body_at(offset, velocity)
	body.encode_u16(0xec, 0x62ef)
	for i in range(body.size()):
		physics[PLAYER + i] = body[i]
	physics[PLAYER + 0x56] = EARTH_SLOT
	physics.encode_u32(PLAYER + 0x82, 38)
	physics[PLAYER + 0x86] = 17
	physics[PLAYER + 0x87] = 3
	physics[PLAYER + 0xd0] = 3
	physics[EARTH_SLOT] = 0x1d
	physics[PARENT + 0x56] = 114
	physics[PARENT + 0x86] = EARTH_SLOT
	physics[PARENT + 0x87] = 1
	physics.encode_u32(PARENT + 0xa4, gravity)
	return physics


func _read(physics: PackedByteArray, phase := 0, system := 44341016) -> Dictionary:
	var game := PackedByteArray()
	game.resize(Import.COMMANDER_GAME_BYTES)
	game.encode_u32(4, 1187063)
	game.encode_u32(0xc0, 17)
	game[0xe8] = phase
	game.encode_u32(0x10a, system)
	var record := Import._commander_context(game, physics)
	record.merge({"version": 17, "pilot": "C", "balance_decicredits": 700, "combat": 0, "imperial": 0, "federal": 0})
	return Card.normalize(record)


func _resume(phase: int) -> void:
	var objects := _objects()
	var old := objects.duplicate()
	var record := _read(objects, phase)
	if not _check(objects == old and record.has("flight") and record.flight.parent == 5,
			"Recognize the original Earth index in descending F927 allocation"):
		return
	var f := Flight.new()
	if not _check(f.start_commander_voyage(record, Card.World.SOURCE) and f.dos_coast != null,
			"Resume free flight %d" % phase):
		return
	_check(f.system_id == Catalog.SOLAR_SYSTEM and f.docked < 0 and not f.landed and f.target == EARTH
		and not f.flight_assist and not f.autopilot and f.local_gravity
		and f.position.distance_to(f.target_position(EARTH) + OFFSET) < 0.0002
		and f.velocity.distance_to(f.target_velocity(EARTH) + SPEED) < 0.00002
		and f.dos_coast._checkpoint.decode_u16(0xec) == 0x62ef, "Restore relative vector, center velocity and fractional word")
	var path := "user://world160-cmdr-%d.json" % phase
	var cold := Flight.new()
	_check(Session.save_state(f.snapshot(), path) == OK and cold.restore(Session.load_single_state(path))
		and cold.snapshot() == f.snapshot(), "Replayable new save")
	for i in range(16):
		f.update(0.0625, Vector2.ZERO, 0.0, false, false)
		cold.update(0.0625, Vector2.ZERO, 0.0, false, false)
	_check(cold.snapshot() == f.snapshot() and f.position.distance_to(f.target_position(EARTH) + OFFSET) > 1.0,
		"The resumed ship actually moves after restart")
	var zip := "user://world160-cmdr-%d.zip" % phase
	var fresh := Flight.new()
	_check(Session.new().export_report(f.snapshot(), zip).ok and Import.load_report(zip, fresh.restore) == OK
		and fresh.snapshot() == f.snapshot(), "Report reopens in a third flight")


func _invalid() -> void:
	for pair: Array in [[EARTH_SLOT, 0], [PLAYER + 0x56, 115], [PLAYER + 0x57, 1], [PARENT + 0x56, 0],
			[PARENT + 0x86, 5], [PARENT + 0x87, 3], [PARENT + 0xa4, 0], [PLAYER + 0x86, 5]]:
		var bad := _objects()
		bad[pair[0]] = pair[1]
		var row := _read(bad)
		_check(not row.is_empty() and not row.has("flight"), "Ignore mismatched bank offset %d" % pair[0])
	for phase: int in [4, 0x2a, 0x30]:
		_check(not _read(_objects(), phase).has("flight"), "Exclude transit and docked phases")
	_check(not _read(_objects(), 0, 44373790).has("flight"), "Exclude a different system")
	for args: Array in [[Vector3.ZERO, SPEED], [OFFSET, Vector3(320, 0, 0)], [Vector3.UP * 20000000, SPEED]]:
		var record := _read(_objects(args[0], args[1]))
		var pilot := Flight.new()
		_check(record.has("flight") and pilot.start_commander_voyage(record, Card.World.SOURCE)
			and pilot.dos_coast == null and pilot.velocity == Vector3.ZERO
			and Flight.new().restore(pilot.snapshot()), "Unsafe flight starts at the usual gate")
	var original := _read(_objects())
	if not original.has("flight"):
		return
	for pair: Array in [["gravity", 0], ["parent", 1.5], ["parent", 114], ["words", "a".repeat(83)],
			["words", "z".repeat(84)], ["extra", false]]:
		var bad := original.duplicate(true)
		bad.flight[pair[0]] = pair[1]
		_check(Card.normalize(bad).is_empty(), "Reject malformed persistent field %s" % pair[0])
	var raw := {"phase": 0, "system_code": 44341016}
	Motion.extract(raw, PackedByteArray(), PLAYER)
	Motion.extract(raw, _objects(), PLAYER + 1)
	_check(not raw.has("flight"), "Truncated or unaligned record")

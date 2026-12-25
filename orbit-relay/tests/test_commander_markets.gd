extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Card := preload("res://scripts/commander_record.gd")
const World := Card.World
const Trade := World.Trade
var checks := 0
var failures := 0

func _initialize() -> void:
	var ports: Array[int] = []
	for id: int in Catalog.ports_for(Catalog.SOLAR_SYSTEM):
		if Catalog.is_dos_site(id):
			ports.append(id)
	ports.sort_custom(func(a: int, b: int) -> bool: return Catalog.site(a).dos_index < Catalog.site(b).dos_index)
	var game := PackedByteArray()
	game.resize(Import.COMMANDER_GAME_BYTES)
	game.encode_u32(0x442, ports.size())
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var slot := ports.size() - 1 - ports.find(london)
	game.encode_u16(0x20e, slot)
	game[0xc5] = 115 - int(Catalog.site(london).dos_index)
	for n in range(ports.size()):
		var offset := World.STARPORT_BASE + (ports.size() - 1 - n) * World.STARPORT_STRIDE
		game[offset + 0x130] = 115 - int(Catalog.site(ports[n]).dos_index)
		game[offset + 0x131] = 0 if Catalog.site(ports[n]).has("ground_body") else 16
		for i in range(Trade.ITEMS.size()):
			game.encode_s32(offset + 8 * i + 4, n + 4 * i - 2)
	for phase in [0x2a, 0]:
		var data := _record(game, phase)
		var sim := Flight.new()
		if not _check(sim.start_commander_voyage(data, World.SOURCE), "Create historical commander"):
			continue
		_check(sim.docked == (london if phase else -1), "Independent dock and free-flight records")
		var cold := Flight.new()
		_check(cold.restore(JSON.parse_string(JSON.stringify(sim.snapshot()))), "Reload every custom market")
		for n in range(ports.size()):
			for i in range(Trade.ITEMS.size()):
				_check(cold.market.stock(ports[n], Trade.ITEMS[i]) == clampi(n + 4 * i - 2, 0, Flight.Economy.MAX_STOCK), "Port %d good %d" % [n, i])
		var bad := data.duplicate(true)
		bad.markets[0].stock[0] = 1.5
		_check(Card.normalize(bad).is_empty(), "No fractional stock")
		bad = data.duplicate(true)
		bad.markets[1].index = 0
		_check(Card.normalize(bad).is_empty(), "No repeated port index")
		bad = data.duplicate(true)
		var other := (ports.find(london) + 1) % ports.size()
		bad.markets[other].orbital = not bad.markets[other].orbital
		_check(World.origin(bad).stocks.size() == int(phase != 0), "Fallback only to the independently matched current port")
		var profile := data.duplicate(true)
		profile.source_balance_decicredits = 0
		profile.rank_points = {"combat": 0, "federal": 0, "imperial": 0}
		_check(Import.portable_commander(profile).markets == data.markets, "Import preview round trip")
	game[World.STARPORT_BASE + World.STARPORT_STRIDE + 0x130] = game[World.STARPORT_BASE + 0x130]
	_check(not _record(game, 0).has("markets"), "Ignore ambiguous object slots")
	print("Commander port inventories: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))

func _record(game: PackedByteArray, phase: int) -> Dictionary:
	var raw := {"version": 17, "pilot": "C", "balance_decicredits": 0, "combat": 0, "imperial": 0, "federal": 0,
		"system_code": 44341016, "model_id": 38, "phase": phase}
	World.extract(game, raw)
	return Card.normalize(raw)

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok

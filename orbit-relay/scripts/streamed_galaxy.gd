extends RefCounted
## The address of each system is derived from its sector and local slot.
## The old ring layout remains available to flights with distant discoveries.

const ProceduralSystems := preload("res://scripts/procedural_systems.gd")
const Density := preload("res://scripts/sector_density.gd")
const CORE_SECTOR := Density.CORE
const BOUNDS := Density.BOUNDS
const GRID_WIDTH := 8192
const QUADRANT_WIDTH := GRID_WIDTH / 2
const QUADRANT_AREA := QUADRANT_WIDTH * QUADRANT_WIDTH
const LEGACY_CORE := Vector2i(128, -48)
const LEGACY_BOUNDS := Rect2i(LEGACY_CORE - Vector2i(QUADRANT_WIDTH, QUADRANT_WIDTH),
	Vector2i(GRID_WIDTH, GRID_WIDTH))
# Each rank represents four sectors. The three bands account for every
# implicit address arithmetically, including the partially filled middle ring.
const INNER_RANKS := 2048 * 2048
const MIDDLE_RANKS := INNER_RANKS + 6848297
const INNER_DENSITY := 14
const MIDDLE_DENSITY := 6
const OUTER_DENSITY := 5
const INNER_SYSTEMS := 4 * INNER_RANKS * INNER_DENSITY
const MIDDLE_SYSTEMS := 4 * (MIDDLE_RANKS - INNER_RANKS) * MIDDLE_DENSITY
const SYSTEMS := INNER_SYSTEMS + MIDDLE_SYSTEMS + 4 * (QUADRANT_AREA - MIDDLE_RANKS) * OUTER_DENSITY
const SITES_PER_SYSTEM := ProceduralSystems.TARGETS_PER_SYSTEM
const MOON_STRIDE := 3
const FIRST_MOON_ORDINAL := 1
const MOON_COUNT := (SYSTEMS + 1) / MOON_STRIDE
const GAS_GIANT_STRIDE := 96
const FIRST_GAS_GIANT_ORDINAL := 37
const GAS_GIANT_COUNT := (SYSTEMS - FIRST_GAS_GIANT_ORDINAL + GAS_GIANT_STRIDE - 1) / GAS_GIANT_STRIDE
const GAS_MOON_STRIDE := GAS_GIANT_STRIDE * 4
const GAS_MOON_COUNT := (GAS_GIANT_COUNT + 3) / 4
# Fixed safe families retain persistent addresses; no galaxy-wide scan runs at startup.
const ROCKY_MOON_ORDINALS := [
	920101, 8029861, 16060069, 24090277, 32120485, 40150693, 48180901, 56211109,
	64241317, 72271525, 80301733, 88331941, 96362149, 104392357, 112422565, 120452773,
	128482981, 136513189, 144543397, 152573605, 160603813, 168634021, 176664229, 184694437,
	192724645, 200754853, 208785061, 216815269, 224845477, 232875685, 240905893, 248936101,
	256966309, 264996133, 273026341, 281056549, 289086757, 297116965, 305147173, 313177381,
	321207589, 329237797, 337268005, 345298213, 353328421, 361358629, 369388837, 377419045,
	385449253, 393479461, 401509669, 409539877, 417570085, 425600293, 433630501, 441660709,
	449690917, 457721125, 465751333, 473781541, 481811749, 489841957, 497872165, 505902373,
]
const ROCKY_MOON_COUNT := 64
const RED_FAMILY_ORDINALS := [
	891768, 16060389, 32120778, 48181167, 64241556, 80301945, 96362334, 112422723,
	128483115, 144543503, 160603892, 176664281, 192724670, 208785059, 224845448, 240905837,
	256966227, 273026615, 289087004, 305147393, 321207782, 337268171, 353328560, 369388949,
	385449339, 401509728, 417570117, 433630506, 449690895, 465751284, 481811673, 497872062,
]
const RED_FAMILY_COUNT := 32
# The first half of the persistent red families receive a deeper satellite level.
const RECURSIVE_MOON_COUNT := 16
const RECURSIVE_PORT_COUNT := 8
# Original near-home destinations: industrial orbital and paired lunar campus.
const SETTLEMENT_ORDINALS := [905939, 905929]
const SETTLEMENT_SITE_COUNT := 3
const COMPANION_STRIDE := 24
const FIRST_COMPANION_ORDINAL := 2
const COMPANION_COUNT := (SYSTEMS + COMPANION_STRIDE - FIRST_COMPANION_ORDINAL - 1) / COMPANION_STRIDE
const PORT_BOUNDS := Rect2i(-4, -4, 9, 9)
const PORT_COUNT := PORT_BOUNDS.size.x * PORT_BOUNDS.size.y
const PORT_ORDINAL_MULTIPLE := 3
const CORE_NAME := "Сердцевина"


static func sector_count(coordinates: Vector2i, legacy := false) -> int:
	if not legacy:
		return Density.sector_count(coordinates)
	if not LEGACY_BOUNDS.has_point(coordinates):
		return 0
	return _density(_rank(_fold(coordinates)))


static func sector_ordinals(coordinates: Vector2i, legacy := false) -> Array[int]:
	if not legacy:
		return Density.sector_ordinals(coordinates)
	var result: Array[int] = []
	if not LEGACY_BOUNDS.has_point(coordinates):
		return result
	var rank := _rank(_fold(coordinates))
	var density := _density(rank)
	var quadrant := int(coordinates.x < LEGACY_CORE.x) + 2 * int(coordinates.y < LEGACY_CORE.y)
	var first := _first_ordinal(rank) + quadrant * density
	for slot in range(density):
		result.append(first + slot)
	return result


static func address(ordinal: int, legacy := false) -> Vector3i:
	if not legacy:
		return Density.address(ordinal)
	var rank: int
	var density: int
	var local := ordinal
	@warning_ignore("integer_division")
	if ordinal < INNER_SYSTEMS:
		density = INNER_DENSITY
		rank = local / (4 * density)
	elif ordinal < INNER_SYSTEMS + MIDDLE_SYSTEMS:
		density = MIDDLE_DENSITY
		local -= INNER_SYSTEMS
		rank = INNER_RANKS + local / (4 * density)
	else:
		density = OUTER_DENSITY
		local -= INNER_SYSTEMS + MIDDLE_SYSTEMS
		rank = MIDDLE_RANKS + local / (4 * density)
	@warning_ignore("integer_division")
	var quadrant := (local % (4 * density)) / density
	var ring := floori(sqrt(float(rank)))
	var along_ring := rank - ring * ring
	var folded := Vector2i(ring, along_ring) if along_ring <= ring else Vector2i(along_ring - ring - 1, ring)
	var x := folded.x if (quadrant & 1) == 0 else -folded.x - 1
	var y := folded.y if (quadrant & 2) == 0 else -folded.y - 1
	return Vector3i(LEGACY_CORE.x + x, LEGACY_CORE.y + y, local % density)


static func position_at(ordinal: int, coordinates: Vector2i, slot: int, legacy := false) -> Vector3:
	var corner := Vector2(coordinates) * ProceduralSystems.SECTOR_SIZE
	# The central system of each sector is one 8 ly leg from its neighbors.
	# The other slots follow offset rings with enough separation even in the core.
	if slot == 0:
		return Vector3(corner.x + 4.0, corner.y + 4.0, 0.0)
	if not legacy and not Density.LOCAL.has_point(coordinates):
		return Density.position_at(coordinates, slot)
	var seed := _seed(ordinal)
	var index := slot - 1
	var angle := float(index) * 2.39996322972865
	angle += lerpf(-0.14, 0.14, ProceduralSystems._sample(seed, 1))
	var radial := lerpf(1.0, 3.35, sqrt(float(index) / float(INNER_DENSITY - 2)))
	var plane := corner + Vector2(4.0, 4.0) + Vector2(cos(angle), sin(angle)) * radial
	return Vector3(plane.x, plane.y, lerpf(-0.85, 0.85, ProceduralSystems._sample(seed, 2)))


static func moon_index(ordinal: int) -> int:
	# Ordinals 1, 4, 7, … share a dense supplemental bank. The old three-site stride stays intact.
	if ordinal < FIRST_MOON_ORDINAL or ordinal >= SYSTEMS or ordinal % MOON_STRIDE != FIRST_MOON_ORDINAL:
		return -1
	@warning_ignore("integer_division")
	return (ordinal - FIRST_MOON_ORDINAL) / MOON_STRIDE


static func moon_ordinal(index: int) -> int:
	return index * MOON_STRIDE + FIRST_MOON_ORDINAL if index >= 0 and index < MOON_COUNT else -1


static func gas_giant_index(ordinal: int) -> int:
	# This fixed moon-family subset never shares a companion or inhabited pair.
	if ordinal < FIRST_GAS_GIANT_ORDINAL or ordinal >= SYSTEMS or (ordinal - FIRST_GAS_GIANT_ORDINAL) % GAS_GIANT_STRIDE != 0:
		return -1
	@warning_ignore("integer_division")
	return (ordinal - FIRST_GAS_GIANT_ORDINAL) / GAS_GIANT_STRIDE


static func gas_giant_ordinal(index: int) -> int:
	return FIRST_GAS_GIANT_ORDINAL + index * GAS_GIANT_STRIDE if index >= 0 and index < GAS_GIANT_COUNT else -1


static func gas_moon_index(ordinal: int) -> int:
	var giant := gas_giant_index(ordinal)
	if giant < 0 or giant % 4 != 0:
		return -1
	@warning_ignore("integer_division")
	return giant / 4


static func gas_moon_ordinal(index: int) -> int:
	return FIRST_GAS_GIANT_ORDINAL + index * GAS_MOON_STRIDE if index >= 0 and index < GAS_MOON_COUNT else -1


static func rocky_moon_index(ordinal: int) -> int:
	return ROCKY_MOON_ORDINALS.find(ordinal)


static func rocky_moon_ordinal(index: int) -> int:
	return ROCKY_MOON_ORDINALS[index] if index >= 0 and index < ROCKY_MOON_COUNT else -1


static func red_family_index(ordinal: int) -> int:
	return RED_FAMILY_ORDINALS.find(ordinal)


static func red_family_ordinal(index: int) -> int:
	return RED_FAMILY_ORDINALS[index] if index >= 0 and index < RED_FAMILY_COUNT else -1


static func companion_index(ordinal: int) -> int:
	# This bank uses ordinals 2, 26, 50, …, separate from the moon bank.
	if ordinal < FIRST_COMPANION_ORDINAL or ordinal >= SYSTEMS or ordinal % COMPANION_STRIDE != FIRST_COMPANION_ORDINAL:
		return -1
	@warning_ignore("integer_division")
	return (ordinal - FIRST_COMPANION_ORDINAL) / COMPANION_STRIDE


static func companion_ordinal(index: int) -> int:
	return index * COMPANION_STRIDE + FIRST_COMPANION_ORDINAL if index >= 0 and index < COMPANION_COUNT else -1


static func port_index(ordinal: int) -> int:
	if ordinal <= 0 or ordinal >= SYSTEMS or ordinal % PORT_ORDINAL_MULTIPLE != 0:
		return -1
	var coordinates := address(ordinal, true)
	var sector := Vector2i(coordinates.x, coordinates.y)
	if not PORT_BOUNDS.has_point(sector):
		return -1
	var local := sector - PORT_BOUNDS.position
	var index := local.y * PORT_BOUNDS.size.x + local.x
	return index if port_ordinal(index) == ordinal else -1


static func port_ordinal(index: int) -> int:
	# Save IDs use rows of the fixed near-home square. The first multiple of
	# three in each sector is among its three central slots and has no moon or companion.
	if index < 0 or index >= PORT_COUNT:
		return -1
	var width := PORT_BOUNDS.size.x
	@warning_ignore("integer_division")
	var sector := PORT_BOUNDS.position + Vector2i(index % width, index / width)
	var first: int = sector_ordinals(sector, true)[0]
	return first + posmod(-first, PORT_ORDINAL_MULTIPLE)


static func recursive_moon_index(ordinal: int) -> int:
	var index := red_family_index(ordinal)
	return index if index >= 0 and index < RECURSIVE_MOON_COUNT else -1


static func recursive_port_index(ordinal: int) -> int:
	var index := recursive_moon_index(ordinal)
	@warning_ignore("integer_division")
	return index / 2 if index >= 0 and index % 2 == 0 else -1


static func settlement_index(ordinal: int) -> int:
	return SETTLEMENT_ORDINALS.find(ordinal)


static func build_system(ordinal: int, first_site: int, moon_site := -1, companion_site := -1,
		port_site := -1, surface_port_site := -1, gas_giant_site := -1, gas_moon_site := -1, rocky_moon_site := -1, red_family_site := -1, recursive_moon_site := -1, recursive_port_site := -1, settlement_site := -1) -> Dictionary:
	var coordinates := address(ordinal)
	var sector := Vector2i(coordinates.x, coordinates.y)
	var seed := _seed(ordinal)
	var systems: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	var name := _name(ordinal, seed)
	ProceduralSystems._append_single(systems, sites, first_site, sector, seed, name,
		position_at(ordinal, sector, coordinates.z))
	if moon_site >= 0 and moon_index(ordinal) >= 0:
		ProceduralSystems._append_streamed_moon(systems, sites, moon_site)
	elif companion_site >= 0 and companion_index(ordinal) >= 0:
		ProceduralSystems._append_streamed_companion(systems, sites, companion_site)
	elif port_site >= 0:
		var port_order := port_index(ordinal)
		if port_order >= 0:
			ProceduralSystems._append_streamed_port(systems, sites, port_site, surface_port_site, port_order)
	if gas_giant_site >= 0 and moon_site >= 0 and gas_giant_index(ordinal) >= 0:
		ProceduralSystems._append_streamed_gas_giant(systems, sites, gas_giant_site)
		if gas_moon_site >= 0 and gas_moon_index(ordinal) >= 0:
			ProceduralSystems._append_streamed_gas_moon(systems, sites, gas_moon_site)
	if rocky_moon_site >= 0 and gas_moon_site >= 0 and rocky_moon_index(ordinal) >= 0:
		ProceduralSystems._append_streamed_rocky_moon(systems, sites, rocky_moon_site)
	if red_family_site >= 0 and red_family_index(ordinal) >= 0:
		ProceduralSystems._append_red_family(systems, sites, red_family_site)
	if recursive_moon_site >= 0 and red_family_site >= 0 and recursive_moon_index(ordinal) >= 0:
		ProceduralSystems._append_recursive_moon(systems, sites, recursive_moon_site, recursive_port_site)
	if settlement_site >= 0 and settlement_index(ordinal) >= 0:
		ProceduralSystems._append_settlement(systems, sites, settlement_site, settlement_index(ordinal))
	var system := systems[0]
	if ordinal == 0:
		var accent := Color("#b4d7ff")
		system = system.duplicate()
		system.accent = accent
		system.stellar_heat = 1.20
		system.description = "Система в центральном скоплении галактики. Голубая звезда, каменистая планета «Остов» и ледяной астероид «Скол». Портов нет."
		system.make_read_only()
		sites[0].accent = accent
		sites[0].cool_star = true
		sites[1].name = "Остов"
		sites[1].resource = "ore"
		sites[1].surface_color = ProceduralSystems.SURFACE_COLORS[0]
		sites[1].accent = ProceduralSystems.MINERAL_COLORS[0]
		sites[2].name = "Скол"
		sites[2].resource = "ice"
		sites[2].surface_color = ProceduralSystems.SURFACE_COLORS[2]
		sites[2].accent = ProceduralSystems.MINERAL_COLORS[2]
	for site: Dictionary in sites:
		site.make_read_only()
	sites.make_read_only()
	return {"system": system, "sites": sites}


static func _fold(coordinates: Vector2i) -> Vector2i:
	var offset := coordinates - LEGACY_CORE
	return Vector2i(offset.x if offset.x >= 0 else -offset.x - 1,
		offset.y if offset.y >= 0 else -offset.y - 1)


static func _rank(folded: Vector2i) -> int:
	var ring := maxi(folded.x, folded.y)
	return ring * ring + (folded.y if folded.x == ring else ring + 1 + folded.x)


static func _density(rank: int) -> int:
	if rank < INNER_RANKS:
		return INNER_DENSITY
	return MIDDLE_DENSITY if rank < MIDDLE_RANKS else OUTER_DENSITY


static func _first_ordinal(rank: int) -> int:
	var inner := mini(rank, INNER_RANKS)
	var middle := clampi(rank - INNER_RANKS, 0, MIDDLE_RANKS - INNER_RANKS)
	var outer := maxi(0, rank - MIDDLE_RANKS)
	return 4 * (inner * INNER_DENSITY + middle * MIDDLE_DENSITY + outer * OUTER_DENSITY)


static func _seed(ordinal: int) -> int:
	return ((ordinal + 11) * 73856093 ^ (ordinal + 37) * 19349663) & 0x7fffffff


static func _name(ordinal: int, seed: int) -> String:
	if ordinal == 0:
		return CORE_NAME
	var prefix: String = ProceduralSystems.FRONTIER_PREFIXES[seed % ProceduralSystems.FRONTIER_PREFIXES.size()]
	var suffix: String = ProceduralSystems.FRONTIER_SUFFIXES[(seed >> 8) % ProceduralSystems.FRONTIER_SUFFIXES.size()]
	return "%s%s %X" % [prefix, suffix, ordinal + 1]

extends RefCounted
## Stable site IDs are used by navigation, visuals and saved flights.

const ProceduralSystems = preload("res://scripts/procedural_systems.gd")
const StreamedGalaxy := preload("res://scripts/streamed_galaxy.gd")
const AsteroidFlyby := preload("res://scripts/asteroid_flyby.gd")
const Solar := preload("res://scripts/solar_system.gd")
const StellarCatalog := preload("res://scripts/stellar_catalog.gd")
const SECTOR_SIZE := ProceduralSystems.SECTOR_SIZE
const GENERATED_SCAN_RANGE := 10.5
const GENERATED_JUMP_ENTRY := 5.0
const GENERATED_JUMP_PER_LIGHT_YEAR := 7.0
const GENERATED_SYSTEM_COUNT := ProceduralSystems.SINGLE_SYSTEM_COUNT + 1 + ProceduralSystems.FRONTIER_SYSTEM_COUNT + ProceduralSystems.OUTER_SYSTEM_COUNT + ProceduralSystems.REACH_SYSTEM_COUNT
const SITE_COUNT := 9
const STAR_ID := SITE_COUNT
const TARGET_COUNT := SITE_COUNT + 1
const HOME_SYSTEM := 0
const VELAR_SYSTEM := 1
const PRE_TRAFFIC_SYSTEM_COUNT := 2
const FRINGE_SYSTEM := PRE_TRAFFIC_SYSTEM_COUNT
const CORE_SYSTEM_COUNT := PRE_TRAFFIC_SYSTEM_COUNT + 1
const HEATHER_SYSTEM := CORE_SYSTEM_COUNT
const LIMIT_SYSTEM := HEATHER_SYSTEM + 1
const AUTHORED_SYSTEM_COUNT := LIMIT_SYSTEM + 1
const PRE_BINARY_SYSTEM_COUNT := AUTHORED_SYSTEM_COUNT + ProceduralSystems.SINGLE_SYSTEM_COUNT
const BINARY_SYSTEM := PRE_BINARY_SYSTEM_COUNT
const PRE_EXPANDED_SYSTEM_COUNT := BINARY_SYSTEM + 1
const PRE_ATLAS_SYSTEM_COUNT := PRE_EXPANDED_SYSTEM_COUNT + ProceduralSystems.FRONTIER_SYSTEM_COUNT
const PRE_REACH_SYSTEM_COUNT := PRE_ATLAS_SYSTEM_COUNT + ProceduralSystems.OUTER_SYSTEM_COUNT
const SYSTEM_COUNT := AUTHORED_SYSTEM_COUNT + GENERATED_SYSTEM_COUNT
const PRE_SURFACE_DESTINATION_COUNT := 15
const PRE_TRAFFIC_DESTINATION_COUNT := PRE_SURFACE_DESTINATION_COUNT + 1
const PRE_EXPANSION_DESTINATION_COUNT := PRE_TRAFFIC_DESTINATION_COUNT + 4
const PRE_GAS_DESTINATION_COUNT := PRE_EXPANSION_DESTINATION_COUNT + 8
const GAS_GIANT_ID := PRE_GAS_DESTINATION_COUNT
const AUTHORED_DESTINATION_COUNT := GAS_GIANT_ID + 1
const PRE_BINARY_DESTINATION_COUNT := AUTHORED_DESTINATION_COUNT + ProceduralSystems.SINGLE_SYSTEM_COUNT * ProceduralSystems.TARGETS_PER_SYSTEM
const BINARY_PRIMARY := PRE_BINARY_DESTINATION_COUNT
const BINARY_SECONDARY := BINARY_PRIMARY + 1
const BINARY_PLANET := BINARY_SECONDARY + 1
const BINARY_MOON := BINARY_PLANET + 1
const PRE_GROUND_DESTINATION_COUNT := BINARY_MOON + 1
const GROUND_PAD := PRE_GROUND_DESTINATION_COUNT
const GROUND_HANGAR := GROUND_PAD + 1
const PRE_EXPANDED_DESTINATION_COUNT := GROUND_HANGAR + 1
const PRE_ATLAS_DESTINATION_COUNT := PRE_EXPANDED_DESTINATION_COUNT + ProceduralSystems.FRONTIER_SYSTEM_COUNT * ProceduralSystems.TARGETS_PER_SYSTEM
const PRE_RICH_SYSTEMS_DESTINATION_COUNT := PRE_ATLAS_DESTINATION_COUNT + ProceduralSystems.OUTER_SYSTEM_COUNT * ProceduralSystems.TARGETS_PER_SYSTEM
const PRE_REACH_DESTINATION_COUNT := PRE_RICH_SYSTEMS_DESTINATION_COUNT + ProceduralSystems.MOON_COUNT + ProceduralSystems.GAS_GIANT_COUNT
const DESTINATION_COUNT := PRE_REACH_DESTINATION_COUNT + ProceduralSystems.REACH_SITE_COUNT
const STREAMED_SYSTEM_LIMIT := SYSTEM_COUNT + StreamedGalaxy.SYSTEMS
const STREAMED_SITE_LIMIT := DESTINATION_COUNT + StreamedGalaxy.SYSTEMS * StreamedGalaxy.SITES_PER_SYSTEM
const SOLAR_SYSTEM := STREAMED_SYSTEM_LIMIT
const SOLAR_EARTH := STREAMED_SITE_LIMIT + Solar.EARTH_INDEX
const SOLAR_POSITION_LY := Vector3(0.0, -5.0, 0.0)
const GALACTIC_CENTER_LY := SOLAR_POSITION_LY + Vector3(26700.0, 0.0, 0.0)
const FIRST_ASTRONOMICAL_STAR := SOLAR_SYSTEM + 1
const FIRST_ASTRONOMICAL_STAR_SITE := STREAMED_SITE_LIMIT + Solar.SITE_COUNT
const GALAXY_SYSTEM_COUNT := FIRST_ASTRONOMICAL_STAR + StellarCatalog.COUNT
const SYSTEM_ID_LIMIT := GALAXY_SYSTEM_COUNT
const FIRST_STREAMED_MOON_SITE := FIRST_ASTRONOMICAL_STAR_SITE + StellarCatalog.COUNT
const FIRST_STREAMED_COMPANION_SITE := FIRST_STREAMED_MOON_SITE + StreamedGalaxy.MOON_COUNT
const FIRST_STREAMED_PORT_SITE := FIRST_STREAMED_COMPANION_SITE + StreamedGalaxy.COMPANION_COUNT
const FIRST_FLYBY_SITE := FIRST_STREAMED_PORT_SITE + StreamedGalaxy.PORT_COUNT
const FIRST_STREAMED_SURFACE_PORT_SITE := FIRST_FLYBY_SITE + AsteroidFlyby.CYCLE_COUNT * StreamedGalaxy.PORT_COUNT
const FIRST_STREAMED_GAS_GIANT_SITE := FIRST_STREAMED_SURFACE_PORT_SITE + StreamedGalaxy.PORT_COUNT
const FIRST_STREAMED_GAS_MOON_SITE := FIRST_STREAMED_GAS_GIANT_SITE + StreamedGalaxy.GAS_GIANT_COUNT
const LUNAR_OUTPOST_PORT := FIRST_STREAMED_GAS_MOON_SITE + StreamedGalaxy.GAS_MOON_COUNT
const LUNAR_OUTPOST_SYSTEM := 921125
const FIRST_STREAMED_ROCKY_MOON_SITE := LUNAR_OUTPOST_PORT + 1
const FIRST_STREAMED_RED_FAMILY_SITE := FIRST_STREAMED_ROCKY_MOON_SITE + StreamedGalaxy.ROCKY_MOON_COUNT
const FIRST_RECURSIVE_MOON_SITE := FIRST_STREAMED_RED_FAMILY_SITE + StreamedGalaxy.RED_FAMILY_COUNT * 2
const FIRST_RECURSIVE_PORT_SITE := FIRST_RECURSIVE_MOON_SITE + StreamedGalaxy.RECURSIVE_MOON_COUNT
const FIRST_SETTLEMENT_SITE := FIRST_RECURSIVE_PORT_SITE + StreamedGalaxy.RECURSIVE_PORT_COUNT
const SETTLEMENT_INDUSTRIAL_SYSTEM := SYSTEM_COUNT + StreamedGalaxy.SETTLEMENT_ORDINALS[0]
const SETTLEMENT_SCIENCE_SYSTEM := SYSTEM_COUNT + StreamedGalaxy.SETTLEMENT_ORDINALS[1]
const RESEARCH_SETTLEMENT_SYSTEM := SETTLEMENT_SCIENCE_SYSTEM
const PLANETARY_ROUTE_COUNT := StreamedGalaxy.PORT_COUNT + 1
const FIRST_STRATEGY_SITE := FIRST_SETTLEMENT_SITE + StreamedGalaxy.SETTLEMENT_SITE_COUNT
const FIRST_STRATEGY_PORT_SITE := FIRST_STRATEGY_SITE
const STRATEGY_COLONIES := [
	{"system": 7, "port": FIRST_STRATEGY_SITE, "name": "Фактория Мориксы", "specialty": "industry",
		"source_ports": [0, 10], "materials": {"ore": 12, "circuits": 6}, "orbit_radius": 3300.0},
	{"system": 8, "port": FIRST_STRATEGY_SITE + 1, "name": "Вестридский узел", "specialty": "transit",
		"source_ports": [0, 10], "materials": {"ore": 14, "circuits": 8}, "orbit_radius": 3500.0},
	{"system": 10, "port": FIRST_STRATEGY_SITE + 2, "name": "Астрэвская обсерватория", "specialty": "research",
		"source_ports": [0, 10], "materials": {"ore": 16, "circuits": 10}, "orbit_radius": 3700.0},
	{"system": 5, "port": FIRST_STRATEGY_SITE + 3, "name": "Тальвена · рудник", "specialty": "mining",
		"source_ports": [0, 10], "materials": {"machinery": 8, "robotics": 4}, "orbit_radius": 3400.0},
	{"system": 9, "port": FIRST_STRATEGY_SITE + 4, "name": "Ольвенир · переработка", "specialty": "recycling",
		"source_ports": [0, 10], "materials": {"machinery": 6, "computers": 4}, "orbit_radius": 3600.0},
]
const STRATEGY_SYSTEM_INDEX := {7: 0, 8: 1, 10: 2, 5: 3, 9: 4}
const DosPolicy := preload("res://scripts/ffe_systems/dos_policy.gd")
const DosFlight := preload("res://scripts/dos_flight.gd")
const FIRST_DOS_SITE := FIRST_STRATEGY_SITE + len(STRATEGY_COLONIES)
const FIRST_THARGOID_SITE := FIRST_DOS_SITE + DosFlight.Index.COUNT
# Existing sector addresses. Only the six orbital objects are new. No DOS
# dossier, settlement, procedural site or previous save address is renumbered.
const THARGOID_SYSTEMS := [419885686, 419885695, 419885691, 414463183, 414383184, 410729973]
const THARGOID_SPECIALTIES := ["research", "mining", "industry", "research", "transit", "recycling"]
const FIRST_STORY_SITE := FIRST_THARGOID_SITE + len(THARGOID_SYSTEMS)
const FIRST_STORY_PORT := FIRST_STORY_SITE + 2
const FIRST_TERRITORY_SITE := FIRST_STORY_SITE + DosFlight.Index.STORY_COUNT
# Vacant DOS map addresses outside Lave. The stations themselves are
# campaign objects and never count as DOS port rows.
const TERRITORY_SYSTEMS := [949680, 949678, 935184, 935181]
const TERRITORY_SPECIALTIES := ["industry", "research", "mining", "recycling"]
const SITE_ID_LIMIT := FIRST_TERRITORY_SITE + len(TERRITORY_SYSTEMS)
const LAVE_SYSTEM := 949734
const HOTICE_SYSTEM := 949959
const GATEWAY_SYSTEM := 921404
const DeepLinks := preload("res://scripts/deep_space_links.gd")
const Density := preload("res://scripts/sector_density.gd")
const SectorNames := preload("res://scripts/sector_names.gd")
const GALAXY_BOUNDS := StreamedGalaxy.BOUNDS
const GALAXY_CENTER_SECTOR := StreamedGalaxy.CORE_SECTOR
const GALAXY_CENTER_SYSTEM := SYSTEM_COUNT
const MAX_CACHED_STREAMED_SYSTEMS := 128
const MAX_STREAMED_QUERY_LY := 64.0
const GROUND_BODY := 12
const VELAR_STAR_ID := 14
const TERRACE_ID := PRE_SURFACE_DESTINATION_COUNT
const FRINGE_ARRIVAL_PORT := PRE_TRAFFIC_DESTINATION_COUNT
const FRINGE_SECOND_PORT := FRINGE_ARRIVAL_PORT + 1
const FRINGE_ASTEROID_ID := FRINGE_SECOND_PORT + 1
const FRINGE_STAR_ID := FRINGE_ASTEROID_ID + 1
const HEATHER_PORT := PRE_EXPANSION_DESTINATION_COUNT
const HEATHER_PLANET := HEATHER_PORT + 1
const HEATHER_MOON := HEATHER_PORT + 2
const HEATHER_STAR := HEATHER_PORT + 3
const LIMIT_PORT := HEATHER_PORT + 4
const LIMIT_PLANET := LIMIT_PORT + 1
const LIMIT_ASTEROID := LIMIT_PORT + 2
const LIMIT_STAR := LIMIT_PORT + 3
const JUMP_FUEL := 26
const JUMP_COSTS := [
	[0, JUMP_FUEL, 36, 48, 66],
	[JUMP_FUEL, 0, 19, 25, 42],
	[36, 19, 0, 19, 36],
	[48, 25, 19, 0, 18],
	[66, 42, 36, 18, 0],
]
const STAR_CLEARANCE := 250.0
const SCOOP_INNER := 268.0
const SCOOP_OUTER := 382.0
const SCOOP_MIN_SPEED := 6.0
const SCOOP_SPEED := 38.0
const GAS_SCOOP_SPEED := 36.0
const PORT_IDS := [0, 1, 3]
const MINING_IDS := [2, 4, 5, 6, 7, 8]
const SYSTEMS := [
	{
		"name": "Гелион", "position": Vector2.ZERO, "accent": Color("#ffc778"),
		"description": "Три порта, шесть месторождений, жёлтая звезда и газовый гигант «Янтарь».",
		"arrival_port": 0, "targets": [0, 1, 2, 3, 4, 5, 6, 7, 8, STAR_ID, GAS_GIANT_ID], "ports": PORT_IDS,
		"mines": MINING_IDS, "star": STAR_ID, "gas_giant": GAS_GIANT_ID, "stellar_heat": 1.0,
	},
	{
		"name": "Велар", "position": Vector2(3.6, -2.2), "accent": Color("#9dcaff"),
		"description": "Голубая звезда, два орбитальных порта, площадка и ангар на Лазури, залежи кристаллов и скальная планета «Терраса».",
		"arrival_port": 10, "targets": [10, 11, 12, 13, VELAR_STAR_ID, TERRACE_ID, GROUND_PAD, GROUND_HANGAR],
		"ports": [10, 11, GROUND_PAD, GROUND_HANGAR],
		"mines": [12, 13, TERRACE_ID], "star": VELAR_STAR_ID, "stellar_heat": 1.16,
	},
	{
		"name": "Кромка", "position": Vector2(5.7, 0.15), "accent": Color("#ffc2a4"),
		"description": "Два перевалочных порта и астероид «Рубец» с месторождением кристаллов.",
		"arrival_port": FRINGE_ARRIVAL_PORT,
		"targets": [FRINGE_ARRIVAL_PORT, FRINGE_SECOND_PORT, FRINGE_ASTEROID_ID, FRINGE_STAR_ID],
		"ports": [FRINGE_ARRIVAL_PORT, FRINGE_SECOND_PORT],
		"mines": [FRINGE_ASTEROID_ID], "star": FRINGE_STAR_ID, "stellar_heat": 0.89,
	},
	{
		"name": "Вереск", "position": Vector2(7.7, -2.5), "accent": Color("#b9e4af"),
		"description": "Каменистый Ковыль и ледяная луна Ломь. На орбите предусмотрено место для форпоста.",
		"arrival_port": HEATHER_PORT, "construction_port": HEATHER_PORT, "frontier": true,
		"survey_sites": [HEATHER_PLANET, HEATHER_MOON],
		"targets": [HEATHER_PORT, HEATHER_PLANET, HEATHER_MOON, HEATHER_STAR], "ports": [HEATHER_PORT],
		"mines": [HEATHER_PLANET, HEATHER_MOON], "star": HEATHER_STAR, "stellar_heat": 0.95,
	},
	{
		"name": "Предел", "position": Vector2(10.1, -4.0), "accent": Color("#ddbfff"),
		"description": "Скальная Северина и кристаллическая Стежка. Дальний узел рассчитан на межзвёздные рейсы.",
		"arrival_port": LIMIT_PORT, "construction_port": LIMIT_PORT, "frontier": true,
		"survey_sites": [LIMIT_PLANET, LIMIT_ASTEROID],
		"targets": [LIMIT_PORT, LIMIT_PLANET, LIMIT_ASTEROID, LIMIT_STAR], "ports": [LIMIT_PORT],
		"mines": [LIMIT_PLANET, LIMIT_ASTEROID], "star": LIMIT_STAR, "stellar_heat": 1.12,
	},
]
const RESOURCES := ["ore", "crystal", "ice"]
const SITES := [
	{"name": "Маяк-7", "kind": "port", "center": Vector3(0, 0, -160), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": 0.19, "angle": 0.0, "accent": Color("#5df6c9")},
	{"name": "Тихий порт", "kind": "port", "center": Vector3(330, 65, -870), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": -0.27, "angle": 0.55, "accent": Color("#ffb66f")},
	{"name": "Осколок", "kind": "asteroid", "center": Vector3(-215, -70, -415), "radius": 43.0, "pad_offset": 43.0, "gate_offset": 105.0, "seed": 29, "surface_color": Color("#796456"), "accent": Color("#fac974"), "resource": "ore", "reserve": 120, "drill_seconds": 9.0},
	{"name": "Перевал", "kind": "port", "center": Vector3(-550, 90, -1590), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": 0.34, "angle": 1.1, "accent": Color("#aab9ff")},
	{"name": "Грань", "kind": "asteroid", "center": Vector3(625, 42, -410), "radius": 54.0, "pad_offset": 54.0, "gate_offset": 116.0, "seed": 45, "surface_color": Color("#6d646d"), "accent": Color("#d5adff"), "resource": "crystal", "reserve": 96, "drill_seconds": 12.0},
	{"name": "Ржавый камень", "kind": "asteroid", "center": Vector3(-830, 35, -740), "radius": 48.0, "pad_offset": 48.0, "gate_offset": 110.0, "seed": 71, "surface_color": Color("#9b624a"), "accent": Color("#ffb389"), "resource": "ore", "reserve": 180, "drill_seconds": 7.0},
	{"name": "Иней", "kind": "moon", "center": Vector3(-990, -105, -1160), "radius": 86.0, "pad_offset": 86.0, "gate_offset": 163.0, "seed": 97, "surface_color": Color("#829bb4"), "accent": Color("#9fe8ff"), "resource": "ice", "reserve": 156, "drill_seconds": 8.0},
	{"name": "Сланец", "kind": "moon", "center": Vector3(1090, -125, -1470), "radius": 105.0, "pad_offset": 105.0, "gate_offset": 182.0, "seed": 113, "surface_color": Color("#586488"), "accent": Color("#d5adff"), "resource": "crystal", "reserve": 132, "drill_seconds": 14.0},
	{"name": "Дымка", "kind": "comet", "center": Vector3(450, 170, -2090), "radius": 68.0, "pad_offset": 68.0, "gate_offset": 142.0, "seed": 137, "surface_color": Color("#517e7e"), "accent": Color("#9fe8ff"), "resource": "ice", "reserve": 216, "drill_seconds": 10.0},
	{"name": "Гелион", "kind": "star", "center": Vector3(2000, 380, -1850), "radius": 220.0, "pad_offset": 310.0, "gate_offset": 470.0, "accent": Color("#ffc778")},
	{"name": "Створ", "kind": "port", "center": Vector3(0, 0, -160), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": -0.23, "angle": 0.74, "accent": Color("#76bcff")},
	{"name": "Гранитный причал", "kind": "port", "center": Vector3(-540, 110, -1080), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": 0.29, "angle": 1.85, "accent": Color("#f2ab8d")},
	{"name": "Лазурь", "kind": "moon", "center": Vector3(620, -95, -880), "radius": 98.0, "pad_offset": 98.0, "gate_offset": 174.0, "seed": 163, "surface_color": Color("#658bad"), "accent": Color("#83dfff"), "resource": "ice", "reserve": 192, "drill_seconds": 11.0},
	{"name": "Просека", "kind": "asteroid", "center": Vector3(-260, -165, -590), "radius": 60.0, "pad_offset": 60.0, "gate_offset": 132.0, "seed": 181, "surface_color": Color("#475c5d"), "accent": Color("#98eab5"), "resource": "crystal", "reserve": 144, "drill_seconds": 13.0},
	{"name": "Велар", "kind": "star", "center": Vector3(1800, 280, -1600), "radius": 220.0, "pad_offset": 310.0, "gate_offset": 470.0, "accent": Color("#9dcaff")},
	{"name": "Терраса", "kind": "planet", "center": Vector3(1580, -340, -1180), "radius": 170.0, "pad_offset": 170.0, "gate_offset": 280.0, "seed": 223, "surface_color": Color("#936a55"), "accent": Color("#f3bf85"), "resource": "ore", "reserve": 240, "drill_seconds": 15.0},
	{"name": "Рубеж", "kind": "port", "center": Vector3(0, 0, -160), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": 0.26, "angle": 0.50, "accent": Color("#f4a987")},
	{"name": "Свод", "kind": "port", "center": Vector3(-950, 130, -1240), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": -0.32, "angle": 1.48, "accent": Color("#8fded1")},
	{"name": "Рубец", "kind": "asteroid", "center": Vector3(740, -210, -1170), "radius": 72.0, "pad_offset": 72.0, "gate_offset": 149.0, "seed": 269, "surface_color": Color("#74677c"), "accent": Color("#ffc5f0"), "resource": "crystal", "reserve": 180, "drill_seconds": 12.0},
	{"name": "Кромка", "kind": "star", "center": Vector3(1720, 310, -1600), "radius": 220.0, "pad_offset": 310.0, "gate_offset": 470.0, "accent": Color("#ffc2a4")},
	{"name": "Форпост Вереска", "kind": "port", "center": Vector3(0, 0, -160), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": 0.24, "angle": 2.12, "accent": Color("#addda1")},
	{"name": "Ковыль", "kind": "planet", "center": Vector3(950, -225, -985), "radius": 146.0, "pad_offset": 146.0, "gate_offset": 254.0, "seed": 419, "surface_color": Color("#837658"), "accent": Color("#dcc386"), "resource": "ore", "reserve": 276, "drill_seconds": 14.0},
	{"name": "Ломь", "kind": "moon", "center": Vector3(1580, 90, -1670), "radius": 78.0, "pad_offset": 78.0, "gate_offset": 153.0, "seed": 427, "surface_color": Color("#739b9f"), "accent": Color("#a0e8d9"), "resource": "ice", "reserve": 168, "drill_seconds": 9.0},
	{"name": "Вереск", "kind": "star", "center": Vector3(2350, 160, -1650), "radius": 220.0, "pad_offset": 310.0, "gate_offset": 470.0, "accent": Color("#b9e4af")},
	{"name": "Дальний узел", "kind": "port", "center": Vector3(0, 0, -160), "radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": -0.19, "angle": 1.1, "accent": Color("#d5bbf3")},
	{"name": "Северина", "kind": "planet", "center": Vector3(860, -250, -1050), "radius": 143.0, "pad_offset": 143.0, "gate_offset": 257.0, "seed": 503, "surface_color": Color("#766b8f"), "accent": Color("#cbc2f5"), "resource": "ore", "reserve": 252, "drill_seconds": 13.0},
	{"name": "Стежка", "kind": "asteroid", "center": Vector3(1490, 110, -1800), "radius": 67.0, "pad_offset": 67.0, "gate_offset": 143.0, "seed": 509, "surface_color": Color("#71697e"), "accent": Color("#e5b9fa"), "resource": "crystal", "reserve": 216, "drill_seconds": 15.0},
	{"name": "Предел", "kind": "star", "center": Vector3(2320, 265, -1775), "radius": 220.0, "pad_offset": 310.0, "gate_offset": 470.0, "accent": Color("#ddbfff")},
	{"name": "Янтарь", "kind": "gas", "center": Vector3(-2380, -680, -3970), "radius": 460.0, "pad_offset": 505.0, "gate_offset": 650.0, "accent": Color("#efb082")},
]
const GROUND_SITES := [
	{"name": "Откос", "kind": "port", "port_class": "surface_pad", "ground_body": GROUND_BODY,
		"ground_direction": Vector3(0.75, 0.10, 0.65), "center": Vector3(697.772583, -84.920189, -812.896179),
		"radius": 12.0, "pad_offset": 0.0, "gate_offset": 66.0, "spin": 0.0, "angle": 0.0, "accent": Color("#ffc279")},
	{"name": "Шлюз Лазури", "kind": "port", "port_class": "surface_hangar", "ground_body": GROUND_BODY,
		"ground_direction": Vector3(-0.75, -0.10, 0.65), "center": Vector3(541.722168, -104.914070, -811.454041),
		"radius": 12.0, "pad_offset": 0.0, "gate_offset": 66.0, "spin": 0.0, "angle": 0.0, "accent": Color("#78e5d2")},
]
const PORT_PRICES := {
	0: {"ore": 20, "crystal": 38, "ice": 14},
	1: {"ore": 20, "crystal": 30, "ice": 27},
	3: {"ore": 29, "crystal": 50, "ice": 22},
	10: {"ore": 27, "crystal": 46, "ice": 17},
	11: {"ore": 33, "crystal": 35, "ice": 32},
	FRINGE_ARRIVAL_PORT: {"ore": 25, "crystal": 48, "ice": 25},
	FRINGE_SECOND_PORT: {"ore": 35, "crystal": 36, "ice": 19},
	HEATHER_PORT: {"ore": 38, "crystal": 49, "ice": 16},
	LIMIT_PORT: {"ore": 35, "crystal": 32, "ice": 41},
	GROUND_PAD: {"ore": 25, "crystal": 38, "ice": 19},
	GROUND_HANGAR: {"ore": 34, "crystal": 43, "ice": 27},
}
const FUEL_PRICES := {
	0: 2, 1: 3, 3: 1, 10: 2, 11: 3, FRINGE_ARRIVAL_PORT: 2, FRINGE_SECOND_PORT: 1,
	HEATHER_PORT: 3, LIMIT_PORT: 4,
	GROUND_PAD: 2, GROUND_HANGAR: 3,
}
const ROUTES := {
	0: {1: ["Регуляторы охлаждения", 240], 3: ["Катушки связи", 340]},
	1: {0: ["Калибровочные датчики", 180], 3: ["Оптические блоки", 280]},
	3: {0: ["Контейнеры с фильтрами", 320], 1: ["Сенсоры давления", 260]},
	10: {11: ["Теплообменники", 270]},
	11: {10: ["Защитные экраны", 230]},
	FRINGE_ARRIVAL_PORT: {FRINGE_SECOND_PORT: ["Ретрансляторы", 290]},
	FRINGE_SECOND_PORT: {FRINGE_ARRIVAL_PORT: ["Запасные гироскопы", 260]},
	HEATHER_PORT: {FRINGE_ARRIVAL_PORT: ["Геологические пробы", 540]},
	LIMIT_PORT: {FRINGE_SECOND_PORT: ["Сводка дальнего наблюдения", 680]},
	GROUND_PAD: {10: ["Ледяные керны", 295], GROUND_HANGAR: ["Фильтры компрессоров", 180]},
	GROUND_HANGAR: {10: ["Пломбы для кассет", 315], GROUND_PAD: ["Запасные опоры", 170]},
}

static var _generated := ProceduralSystems.build(AUTHORED_DESTINATION_COUNT)
static var _frontier := ProceduralSystems.build_frontier(PRE_EXPANDED_DESTINATION_COUNT)
static var _outer := ProceduralSystems.build_outer(PRE_ATLAS_DESTINATION_COUNT, _frontier.systems)
static var _reach := ProceduralSystems.build_reach(PRE_REACH_DESTINATION_COUNT, _outer.systems)
static var _generated_index := _index_generated_systems()
static var _streamed: Dictionary[int, Dictionary] = {}
static var _flybys: Dictionary[int, Dictionary] = {}
static var _solar := Solar.build(STREAMED_SITE_LIMIT, SOLAR_POSITION_LY)
static var _astronomical_index := _index_astronomical_systems()
static var _strategy_systems: Dictionary[int, Dictionary] = {}
static var _strategy_sites: Dictionary[int, Dictionary] = {}


static var _dos_owners := DosFlight.owners(FIRST_DOS_SITE)
static var _dos_systems: Dictionary[int, Dictionary] = {}


static func is_dos_site(id: int) -> bool:
	return (id >= FIRST_DOS_SITE and id < FIRST_THARGOID_SITE) or (id >= FIRST_STORY_SITE and id < FIRST_TERRITORY_SITE)


static func _add_territory_orbit(entry: Dictionary, region: int) -> void:
	var index := TERRITORY_SYSTEMS.find(region)
	var port := FIRST_TERRITORY_SITE + index
	var system_data: Dictionary = entry.system.duplicate(true)
	var label: String = sector_reference(region).name
	var previous: String = system_data.name
	var locations: Array = entry.sites.duplicate(true)
	for body: Dictionary in locations:
		body.name = str(body.name).replace(previous, label)
		body.make_read_only()
	locations.make_read_only()
	system_data.name = label
	system_data.description = "Система «%s». Под строительство орбитальной станции выделена внешняя орбита." % label
	for field: String in ["ports", "targets"]:
		system_data[field] = system_data[field] + [port]
		system_data[field].make_read_only()
	system_data.make_read_only()
	var ray := Vector3.BACK.rotated(Vector3.UP, 0.41 + index * 1.17).rotated(Vector3.RIGHT, 0.17 + index * 0.045)
	var station := {"name": "Орбитальная станция · " + label, "kind": "port",
		"center": Vector3(locations[0].center) + ray * (3300.0 + index * 110.0),
		"orbit_parent": system_data.star, "orbital_elements": Vector3(0.0, 0.0, 21.0 + index * 3.0),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0,
		"spin": 0.13 + index * 0.012, "angle": 0.6 + index * 0.89,
		"accent": Color("#aabfdb"), "specialty": TERRITORY_SPECIALTIES[index]}
	station.make_read_only()
	entry["territory_station"] = station
	entry.system = system_data
	entry.sites = locations


static func is_territory_port(id: int) -> bool:
	return id >= FIRST_TERRITORY_SITE and id < SITE_ID_LIMIT


static func is_thargoid_port(id: int) -> bool:
	return id >= FIRST_THARGOID_SITE and id < FIRST_STORY_SITE


static func thargoid_colonies() -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for i in range(THARGOID_SYSTEMS.size()):
		var system_id: int = THARGOID_SYSTEMS[i]
		var port := FIRST_THARGOID_SITE + i
		list.append({"system": system_id, "port": port, "name": site(port).name, "specialty": THARGOID_SPECIALTIES[i]})
	return list


static func _add_thargoid_orbit(entry: Dictionary, id: int, index: int) -> void:
	var system_data: Dictionary = entry.system.duplicate(true)
	var locations: Array = entry.sites.duplicate(true)
	var port := FIRST_THARGOID_SITE + index
	var label: String = sector_reference(id).name
	var previous: String = system_data.name
	system_data.name = label
	for item: Dictionary in locations:
		item.name = str(item.name).replace(previous, label)
		item.make_read_only()
	locations.make_read_only()
	if index < 0:
		system_data.description = str(system_data.description).replace(previous, label)
		system_data.make_read_only()
		entry.system = system_data
		entry.sites = locations
		return
	system_data.description = "Система «%s». Каменистая планета и астероид. Состояние внешней орбиты уточняется по сигналам." % label
	for field: String in ["ports", "targets"]:
		system_data[field] = system_data[field] + [port]
		system_data[field].make_read_only()
	# Arrival is always at the original star. The site may not yet be built.
	system_data["thargoid_port"] = port
	system_data.make_read_only()
	var ray := Vector3.BACK.rotated(Vector3.UP, 0.49 + index * 1.15).rotated(Vector3.RIGHT, 0.23 + index * 0.045)
	var station := {"name": "Улей · " + label, "kind": "port",
		"center": Vector3(locations[0].center) + ray * (3100.0 + index * 110.0),
		"orbit_parent": system_data.star, "orbital_elements": Vector3(0.0, 0.0, 18.0 + index * 3.0),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0,
		"spin": 0.11 + index * 0.012, "angle": 0.4 + index * 0.82,
		"accent": Color("#75efbf"), "specialty": THARGOID_SPECIALTIES[index], "thargoid": true}
	station.make_read_only()
	entry["thargoid_station"] = station
	entry.system = system_data
	entry.sites = locations


static func has_dos_system(id: int) -> bool:
	return DosFlight.Index.all_systems.has(id)


static func dos_policy(system_id: int, legacy := false) -> Dictionary:
	if not is_system_id(system_id) or (legacy and system_id != SOLAR_SYSTEM):
		return {}
	if has_dos_system(system_id):
		return DosPolicy.read(DosFlight.Index.all_systems[system_id][0])
	var historical := sector_reference(system_id)
	return DosPolicy.read(historical.id) if not historical.is_empty() else {}


static func _dos_entry(id: int) -> Dictionary:
	if not _dos_systems.has(id):
		_dos_systems[id] = DosFlight.build(id, _base_system(id), FIRST_DOS_SITE, _base_site)
	return _dos_systems[id]


static func dos_target(system_id: int, row_index: int) -> int:
	if not has_dos_system(system_id):
		return -1
	return int(_dos_entry(system_id).by_row.get(row_index, -1))


static func site(id: int) -> Dictionary:
	if _dos_owners.has(id):
		return _dos_entry(_dos_owners[id]).sites[id]
	return _base_site(id)


static func _base_site(id: int) -> Dictionary:
	if not is_site_id(id):
		return {}
	if is_territory_port(id):
		return _streamed_for(system_of_site(id)).territory_station
	if is_thargoid_port(id):
		return _streamed_for(system_of_site(id)).thargoid_station
	if is_strategy_port(id):
		return _strategy_site(id)
	if is_settlement_port(id):
		return _streamed_for(system_of_site(id)).sites[3 if id == FIRST_SETTLEMENT_SITE else 4 + id - FIRST_SETTLEMENT_SITE - 1]
	if is_recursive_surface_port(id):
		return _streamed_for(system_of_site(id)).sites[6]
	if is_recursive_moon(id):
		return _streamed_for(system_of_site(id)).sites[5]
	if is_streamed_red_family(id):
		return _streamed_for(system_of_site(id)).sites[3 + (id - FIRST_STREAMED_RED_FAMILY_SITE) % 2]
	if is_streamed_rocky_moon(id):
		return _streamed_for(system_of_site(id)).sites.back()
	if id == LUNAR_OUTPOST_PORT:
		return _streamed_for(LUNAR_OUTPOST_SYSTEM).sites[StreamedGalaxy.SITES_PER_SYSTEM + 3]
	if is_flyby(id):
		return _flyby_site(id)
	if is_streamed_gas_moon(id):
		return _streamed_for(system_of_site(id)).sites[StreamedGalaxy.SITES_PER_SYSTEM + 2]
	if is_streamed_gas_giant(id):
		return _streamed_for(system_of_site(id)).sites[StreamedGalaxy.SITES_PER_SYSTEM + 1]
	if is_streamed_surface_port(id):
		return _streamed_for(system_of_site(id)).sites[StreamedGalaxy.SITES_PER_SYSTEM + 1]
	if id >= FIRST_STREAMED_MOON_SITE:
		return _streamed_for(system_of_site(id)).sites[StreamedGalaxy.SITES_PER_SYSTEM]
	if id >= STREAMED_SITE_LIMIT:
		var astronomy := _astronomical_entry(system_of_site(id))
		return astronomy.sites[id - STREAMED_SITE_LIMIT if id < FIRST_ASTRONOMICAL_STAR_SITE else 0]
	if id >= DESTINATION_COUNT:
		var entry := _streamed_for(system_of_site(id))
		return entry.sites[(id - DESTINATION_COUNT) % StreamedGalaxy.SITES_PER_SYSTEM]
	if id >= PRE_REACH_DESTINATION_COUNT:
		return _reach.sites[id - PRE_REACH_DESTINATION_COUNT]
	if id >= PRE_ATLAS_DESTINATION_COUNT:
		return _outer.sites[id - PRE_ATLAS_DESTINATION_COUNT]
	if id >= PRE_EXPANDED_DESTINATION_COUNT:
		return _frontier.sites[id - PRE_EXPANDED_DESTINATION_COUNT]
	if id >= PRE_GROUND_DESTINATION_COUNT:
		return GROUND_SITES[id - GROUND_PAD]
	if id < AUTHORED_DESTINATION_COUNT:
		return SITES[id]
	return _generated.sites[id - AUTHORED_DESTINATION_COUNT]


static func system(id: int) -> Dictionary:
	if has_dos_system(id):
		return _dos_entry(id).system
	if STRATEGY_SYSTEM_INDEX.has(id):
		return _strategy_system(id)
	return _base_system(id)


static func _base_system(id: int) -> Dictionary:
	if not is_system_id(id):
		return {}
	if is_astronomical_system(id):
		return _astronomical_entry(id).system
	if is_extended_system(id):
		return _streamed_for(id).system
	if id >= PRE_REACH_SYSTEM_COUNT:
		return _reach.systems[id - PRE_REACH_SYSTEM_COUNT]
	if id >= PRE_ATLAS_SYSTEM_COUNT:
		return _outer.systems[id - PRE_ATLAS_SYSTEM_COUNT]
	if id >= PRE_EXPANDED_SYSTEM_COUNT:
		return _frontier.systems[id - PRE_EXPANDED_SYSTEM_COUNT]
	if id < AUTHORED_SYSTEM_COUNT:
		return SYSTEMS[id]
	return _generated.systems[id - AUTHORED_SYSTEM_COUNT]


static func is_generated_system(id: int) -> bool:
	return id >= AUTHORED_SYSTEM_COUNT and id < SYSTEM_ID_LIMIT


static func is_system_id(id: int) -> bool:
	return id >= 0 and id < SYSTEM_ID_LIMIT


static func is_site_id(id: int) -> bool:
	return id >= 0 and id < SITE_ID_LIMIT


static func is_streamed_moon(id: int) -> bool:
	return id >= FIRST_STREAMED_MOON_SITE and id < FIRST_STREAMED_COMPANION_SITE


static func is_streamed_companion(id: int) -> bool:
	return id >= FIRST_STREAMED_COMPANION_SITE and id < FIRST_STREAMED_PORT_SITE


static func is_streamed_port(id: int) -> bool:
	return id >= FIRST_STREAMED_PORT_SITE and id < FIRST_FLYBY_SITE


static func is_streamed_surface_port(id: int) -> bool:
	return id >= FIRST_STREAMED_SURFACE_PORT_SITE and id < FIRST_STREAMED_GAS_GIANT_SITE


static func is_streamed_gas_giant(id: int) -> bool:
	return id >= FIRST_STREAMED_GAS_GIANT_SITE and id < FIRST_STREAMED_GAS_MOON_SITE


static func is_streamed_gas_moon(id: int) -> bool:
	return id >= FIRST_STREAMED_GAS_MOON_SITE and id < LUNAR_OUTPOST_PORT


static func is_streamed_rocky_moon(id: int) -> bool:
	return id >= FIRST_STREAMED_ROCKY_MOON_SITE and id < FIRST_STREAMED_RED_FAMILY_SITE


static func is_streamed_red_family(id: int) -> bool:
	return id >= FIRST_STREAMED_RED_FAMILY_SITE and id < FIRST_RECURSIVE_MOON_SITE


static func is_recursive_moon(id: int) -> bool:
	return id >= FIRST_RECURSIVE_MOON_SITE and id < FIRST_RECURSIVE_PORT_SITE


static func is_recursive_surface_port(id: int) -> bool:
	return id >= FIRST_RECURSIVE_PORT_SITE and id < FIRST_SETTLEMENT_SITE


static func is_settlement_port(id: int) -> bool:
	return id >= FIRST_SETTLEMENT_SITE and id < FIRST_STRATEGY_SITE


static func is_strategy_port(id: int) -> bool:
	return id >= FIRST_STRATEGY_SITE and id < FIRST_DOS_SITE


static func strategy_colonies() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for colony: Dictionary in STRATEGY_COLONIES:
		result.append(colony.duplicate(true))
	return result


static func _strategy_system(id: int) -> Dictionary:
	if _strategy_systems.has(id):
		return _strategy_systems[id]
	var colony: Dictionary = STRATEGY_COLONIES[int(STRATEGY_SYSTEM_INDEX[id])]
	var entry := _base_system(id).duplicate(true)
	# A descriptor reserves an address and safe orbit. Flight's strategy state
	# decides whether this planned port is visible, serviceable or commissioned.
	for field: String in ["targets", "ports"]:
		entry[field] = entry[field] + [int(colony.port)]
		entry[field].make_read_only()
	entry["strategy_port"] = int(colony.port)
	entry.description = "Каменистая планета и астероид доступны для исследования. На выделенной внешней орбите находится участок «%s». Готовность причала определяется программой освоения." % colony.name
	entry.make_read_only()
	_strategy_systems[id] = entry
	return entry


static func _strategy_site(id: int) -> Dictionary:
	if _strategy_sites.has(id):
		return _strategy_sites[id]
	var index := id - FIRST_STRATEGY_SITE
	var colony: Dictionary = STRATEGY_COLONIES[index]
	var parent := star_for(int(colony.system))
	var ray := Vector3.BACK.rotated(Vector3.UP, 0.65 + float(index) * 1.15).rotated(Vector3.RIGHT, 0.12 + float(index) * 0.04)
	var colors := [Color("#91b7dc"), Color("#83c9cb"), Color("#c1afe4"), Color("#e6ae7c"), Color("#9fc7a3")]
	var port := {"name": str(colony.name), "kind": "port", "center": Vector3(site(parent).center) + ray * float(colony.orbit_radius),
		"orbit_parent": parent, "orbital_elements": Vector3(0.0, 0.0, 14.0 + float(index) * 4.0),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0,
		"spin": 0.12 + float(index) * 0.02, "angle": 0.4 + float(index) * 0.7,
		"accent": colors[index], "specialty": str(colony.specialty), "strategy_colony": index}
	port.make_read_only()
	_strategy_sites[id] = port
	return port


static func is_settlement_surface_port(id: int) -> bool:
	return id == FIRST_SETTLEMENT_SITE + 2


static func settlement_pair(system_id: int) -> Array[int]:
	var result: Array[int] = []
	if system_id == SETTLEMENT_SCIENCE_SYSTEM:
		result.assign([FIRST_SETTLEMENT_SITE + 1, FIRST_SETTLEMENT_SITE + 2])
	return result


static func freight_pair(system_id: int) -> Array:
	# New terminals must not displace a running two-stop freight service.
	var research := settlement_pair(system_id)
	if not research.is_empty():
		return research
	if not is_extended_system(system_id):
		return []
	var index := StreamedGalaxy.port_index(system_id - SYSTEM_COUNT)
	return [FIRST_STREAMED_PORT_SITE + index, FIRST_STREAMED_SURFACE_PORT_SITE + index] if index >= 0 else []


static func is_procedural_surface_port(id: int) -> bool:
	return is_streamed_surface_port(id) or is_recursive_surface_port(id) or is_settlement_surface_port(id) \
		or (is_dos_site(id) and site(id).dos_type == 35)


static func is_procedural_port(id: int) -> bool:
	if is_dos_site(id):
		return site(id).kind == "port"
	return id == LUNAR_OUTPOST_PORT or is_streamed_port(id) or is_procedural_surface_port(id) or is_settlement_port(id) or is_strategy_port(id) or is_thargoid_port(id) or is_territory_port(id)


static func is_flyby(id: int) -> bool:
	return id >= FIRST_FLYBY_SITE and id < FIRST_STREAMED_SURFACE_PORT_SITE


static func flyby_for(system_id: int, epoch: float) -> int:
	if not is_extended_system(system_id):
		return -1
	var cycle := AsteroidFlyby.cycle_at(epoch)
	var port_index := StreamedGalaxy.port_index(system_id - SYSTEM_COUNT)
	if cycle < 0 or port_index < 0:
		return -1
	return FIRST_FLYBY_SITE + cycle * StreamedGalaxy.PORT_COUNT + port_index


static func flyby_open(id: int, epoch: float) -> bool:
	if not is_flyby(id) or AsteroidFlyby.cycle_at(epoch) != _flyby_cycle(id):
		return false
	var periapsis_epoch := _flyby_periapsis_epoch(id)
	return epoch >= periapsis_epoch - AsteroidFlyby.VISIBILITY_HALF_WINDOW \
		and epoch < periapsis_epoch + AsteroidFlyby.VISIBILITY_HALF_WINDOW


static func flyby_open_time(id: int) -> float:
	return _flyby_periapsis_epoch(id) - AsteroidFlyby.VISIBILITY_HALF_WINDOW if is_flyby(id) else -1.0


static func flyby_close_time(id: int) -> float:
	return _flyby_periapsis_epoch(id) + AsteroidFlyby.VISIBILITY_HALF_WINDOW if is_flyby(id) else -1.0


static func _flyby_periapsis_epoch(id: int) -> float:
	return AsteroidFlyby.periapsis_epoch(_flyby_cycle(id), _flyby_port_index(id))


static func _flyby_cycle(id: int) -> int:
	@warning_ignore("integer_division")
	return (id - FIRST_FLYBY_SITE) / StreamedGalaxy.PORT_COUNT


static func _flyby_port_index(id: int) -> int:
	return (id - FIRST_FLYBY_SITE) % StreamedGalaxy.PORT_COUNT


static func _flyby_site(id: int) -> Dictionary:
	if _flybys.has(id):
		return _flybys[id]
	if _flybys.size() >= MAX_CACHED_STREAMED_SYSTEMS:
		_flybys.erase(_flybys.keys()[0])
	var star := star_for(system_of_site(id))
	var record := AsteroidFlyby.site(_flyby_cycle(id), _flyby_port_index(id), star, site(star).center)
	_flybys[id] = record
	return record


static func is_extended_system(id: int) -> bool:
	return id >= SYSTEM_COUNT and id < STREAMED_SYSTEM_LIMIT


static func is_astronomical_system(id: int) -> bool:
	return id >= SOLAR_SYSTEM and id < SYSTEM_ID_LIMIT


static func find_measured_systems(query: String, limit := 32) -> Array[int]:
	var result: Array[int] = []
	if query.length() > 96 or limit <= 0: return result
	if StellarCatalog.normalize_search(query) in ["sol", "sun", "солнце", "солнечнаясистема"]:
		if limit > 0: result.append(SOLAR_SYSTEM)
		return result
	for index: int in StellarCatalog.search(query, limit): result.append(FIRST_ASTRONOMICAL_STAR + index)
	return result


static func astronomical_system_ids() -> Array[int]:
	return _astronomical_index.ids


static func astronomical_sector_system_ids(coordinates: Vector2i) -> Array[int]:
	var ids: Array[int] = []
	ids.assign(_astronomical_index.sectors.get(coordinates, []))
	return ids


static func _astronomical_entry(id: int) -> Dictionary:
	if id == SOLAR_SYSTEM:
		return _solar
	return _streamed_for(id)


static func _streamed_for(id: int) -> Dictionary:
	if _streamed.has(id):
		return _streamed[id]
	if _streamed.size() >= MAX_CACHED_STREAMED_SYSTEMS:
		_streamed.erase(_streamed.keys()[0])
	var entry: Dictionary
	if is_astronomical_system(id):
		var index := id - FIRST_ASTRONOMICAL_STAR
		entry = StellarCatalog.build(index, FIRST_ASTRONOMICAL_STAR_SITE + index, system_position3(id))
	else:
		var ordinal := id - SYSTEM_COUNT
		var first_site := DESTINATION_COUNT + ordinal * StreamedGalaxy.SITES_PER_SYSTEM
		var moon_index := StreamedGalaxy.moon_index(ordinal)
		var moon_site := FIRST_STREAMED_MOON_SITE + moon_index if moon_index >= 0 else -1
		var companion_index := StreamedGalaxy.companion_index(ordinal)
		var companion_site := FIRST_STREAMED_COMPANION_SITE + companion_index if companion_index >= 0 else -1
		var port_index := StreamedGalaxy.port_index(ordinal)
		var port_site := FIRST_STREAMED_PORT_SITE + port_index if port_index >= 0 else -1
		var surface_port_site := FIRST_STREAMED_SURFACE_PORT_SITE + port_index if port_index >= 0 else -1
		var gas_giant_index := StreamedGalaxy.gas_giant_index(ordinal)
		var gas_giant_site := FIRST_STREAMED_GAS_GIANT_SITE + gas_giant_index if gas_giant_index >= 0 else -1
		var gas_moon_index := StreamedGalaxy.gas_moon_index(ordinal)
		var gas_moon_site := FIRST_STREAMED_GAS_MOON_SITE + gas_moon_index if gas_moon_index >= 0 else -1
		var rocky_index := StreamedGalaxy.rocky_moon_index(ordinal)
		var rocky_site := FIRST_STREAMED_ROCKY_MOON_SITE + rocky_index if rocky_index >= 0 else -1
		var red_index := StreamedGalaxy.red_family_index(ordinal)
		var red_site := FIRST_STREAMED_RED_FAMILY_SITE + red_index * 2 if red_index >= 0 else -1
		var recursive_index := StreamedGalaxy.recursive_moon_index(ordinal)
		var recursive_site := FIRST_RECURSIVE_MOON_SITE + recursive_index if recursive_index >= 0 else -1
		var recursive_port_index := StreamedGalaxy.recursive_port_index(ordinal)
		var recursive_port := FIRST_RECURSIVE_PORT_SITE + recursive_port_index if recursive_port_index >= 0 else -1
		var settlement_index := StreamedGalaxy.settlement_index(ordinal)
		var settlement_site := FIRST_SETTLEMENT_SITE + settlement_index if settlement_index >= 0 else -1
		entry = StreamedGalaxy.build_system(ordinal, first_site, moon_site, companion_site, port_site, surface_port_site, gas_giant_site, gas_moon_site, rocky_site if id != LUNAR_OUTPOST_SYSTEM else -1, red_site, recursive_site, recursive_port, settlement_site)
		if id == LUNAR_OUTPOST_SYSTEM:
			_append_lunar_outpost(entry)
			if rocky_site >= 0:
				var systems: Array[Dictionary] = [entry.system]
				var sites: Array[Dictionary] = []
				sites.assign(entry.sites)
				ProceduralSystems._append_streamed_rocky_moon(systems, sites, rocky_site)
				sites.back().make_read_only()
				sites.make_read_only()
				entry.system = systems[0]
				entry.sites = sites
		if id == HOTICE_SYSTEM:
			# The vaccine site already had a pilot ID in the campaign. Preserve
			# the ice deposit, trajectory and every saved visit to that body.
			var archive := DosFlight.Profile.read(sector_reference(id).id)
			if not archive.is_empty() and archive.rows.size() > 1:
				var renamed: Dictionary = entry.system.duplicate()
				var locations: Array = entry.sites.duplicate(true)
				renamed.name = archive.name
				locations[0].name = archive.rows[0].name
				locations[1].name = archive.rows[1].name
				locations[2].name = archive.name + " / астероид"
				for item: Dictionary in locations:
					item.make_read_only()
				locations.make_read_only()
				renamed.make_read_only()
				entry.system = renamed
				entry.sites = locations
		if id in THARGOID_SYSTEMS or id == 419885690: # Quwaack, the neighbouring departure star
			_add_thargoid_orbit(entry, id, THARGOID_SYSTEMS.find(id))
		if id in TERRITORY_SYSTEMS:
			_add_territory_orbit(entry, id)
	_streamed[id] = entry
	return entry


static func _append_lunar_outpost(entry: Dictionary) -> void:
	var system: Dictionary = entry.system.duplicate()
	var star: Dictionary = entry.sites[0]
	var ray := Vector3.BACK.rotated(Vector3.UP, 1.3).rotated(Vector3.RIGHT, 0.12)
	# The entire old gas-moon approach envelope lies inside 5826 m of the star.
	# A circular 6800 m orbit leaves over 900 m before this station's approach gate.
	var station := {
		"name": "Иней", "kind": "port", "center": Vector3(star.center) + ray * 6800.0,
		"orbit_parent": int(system.star), "orbital_elements": Vector3(0.0, 0.0, 16.0),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0,
		"spin": 0.18, "angle": 0.86, "accent": Color("#82cdff"), "specialty": "research",
	}
	station.make_read_only()
	var sites: Array = entry.sites.duplicate()
	sites.append(station)
	sites.make_read_only()
	for key: String in ["targets", "ports"]:
		system[key] = system[key] + [LUNAR_OUTPOST_PORT]
		system[key].make_read_only()
	system.make_read_only()
	entry["system"] = system
	entry["sites"] = sites


static func system_position3(id: int, legacy := false) -> Vector3:
	if id == SOLAR_SYSTEM:
		return SOLAR_POSITION_LY
	if is_astronomical_system(id):
		return SOLAR_POSITION_LY + StellarCatalog.position_at(id - FIRST_ASTRONOMICAL_STAR)
	if is_extended_system(id):
		var ordinal := id - SYSTEM_COUNT
		var address := StreamedGalaxy.address(ordinal, legacy)
		return StreamedGalaxy.position_at(ordinal, Vector2i(address.x, address.y), address.z, legacy)
	var entry := system(id)
	if is_generated_system(id):
		return entry.position_3d
	var position: Vector2 = entry.get("position", Vector2.ZERO)
	return Vector3(position.x, position.y, 0.0)


static func sector_coordinates(id: int, legacy := false) -> Vector2i:
	if is_extended_system(id):
		var address := StreamedGalaxy.address(id - SYSTEM_COUNT, legacy)
		return Vector2i(address.x, address.y)
	var position := system_position3(id)
	return Vector2i(floori(position.x / SECTOR_SIZE), floori(position.y / SECTOR_SIZE))


static func sector_system_ids(coordinates: Vector2i, legacy := false) -> Array[int]:
	var result: Array[int] = []
	result.append_array(_generated_index.authored.get(coordinates, []))
	result.append_array(_generated_index.sectors.get(coordinates, []))
	for ordinal: int in StreamedGalaxy.sector_ordinals(coordinates, legacy):
		result.append(SYSTEM_COUNT + ordinal)
	result.append_array(astronomical_sector_system_ids(coordinates))
	return result


static func galaxy_sector_count(coordinates: Vector2i, legacy := false) -> int:
	return campaign_sector_count(coordinates, legacy) + _astronomical_index.sectors.get(coordinates, []).size()


static func campaign_sector_count(coordinates: Vector2i, legacy := false) -> int:
	return StreamedGalaxy.sector_count(coordinates, legacy) + _generated_index.authored.get(coordinates, []).size() \
		+ _generated_index.sectors.get(coordinates, []).size()


static func galaxy_bounds(legacy := false) -> Rect2i:
	return StreamedGalaxy.LEGACY_BOUNDS if legacy else GALAXY_BOUNDS


static func galaxy_density_pixels() -> PackedByteArray:
	return Density.pixels()


static func sector_reference(id: int, legacy := false) -> Dictionary:
	# A historical address is a cross-reference. Never attach a DOS name to
	# an extra campaign slot or a duplicate of the solar navigation target.
	var solar := id == SOLAR_SYSTEM
	if not solar and (legacy or not is_extended_system(id)):
		return {}
	var address := Vector3i(0, -1, 0) if solar else StreamedGalaxy.address(id - SYSTEM_COUNT)
	var coordinates := Vector2i(address.x, address.y)
	if address.z < 0 or address.z >= Density.original_count(coordinates):
		return {}
	var source := coordinates + Density.OFFSET
	var label := SectorNames.original(source.x, source.y, address.z)
	if label.is_empty() or (not solar and label == "Sol"):
		return {}
	return {"name": label, "id": source.x | (source.y << 13) | (address.z << 26),
		"x": source.x, "y": source.y, "slot": address.z}


static func generated_systems_near(system_id: int, radius: float, include_extension := false, legacy := false) -> Array[int]:
	var found: Array[int] = []
	if not is_system_id(system_id) or not is_finite(radius) or radius <= 0.0:
		return found
	var position := system_position3(system_id, legacy)
	var plane := Vector2(position.x, position.y)
	var extent := Vector2.ONE * radius
	var bounds: Rect2i = _generated_index.bounds
	var first := Vector2i(((plane - extent) / SECTOR_SIZE).floor().max(Vector2(bounds.position)))
	var last := Vector2i(((plane + extent) / SECTOR_SIZE).floor().min(Vector2(bounds.end - Vector2i.ONE)))
	var sectors: Dictionary = _generated_index.sectors
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for candidate: int in sectors.get(Vector2i(x, y), []):
				if candidate != system_id and position.distance_to(system_position3(candidate)) <= radius:
					found.append(candidate)
	if include_extension or is_extended_system(system_id) or is_astronomical_system(system_id):
		# The extension only streams local searches. Chart density uses sector counts.
		var query_radius := minf(radius, MAX_STREAMED_QUERY_LY)
		_append_streamed_near(found, system_id, position, query_radius, legacy)
		_append_astronomical_near(found, system_id, position, query_radius)
	found.sort()
	return found


static func _append_astronomical_near(found: Array[int], origin: int, position: Vector3, radius: float) -> void:
	var plane := Vector2(position.x, position.y)
	var extent := Vector2.ONE * radius
	var first := Vector2i(((plane - extent) / SECTOR_SIZE).floor())
	var last := Vector2i(((plane + extent) / SECTOR_SIZE).floor())
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			for id: int in _astronomical_index.sectors.get(Vector2i(x, y), []):
				if id != origin and position.distance_squared_to(system_position3(id)) <= radius * radius:
					found.append(id)


static func _index_astronomical_systems() -> Dictionary:
	var ids: Array[int] = []
	var sectors := {}
	for id in range(SOLAR_SYSTEM, SYSTEM_ID_LIMIT):
		ids.append(id)
		var sector := sector_coordinates(id)
		if not sectors.has(sector):
			sectors[sector] = []
		sectors[sector].append(id)
	ids.make_read_only()
	return {"ids": ids, "sectors": sectors}


static func _append_streamed_near(found: Array[int], origin: int, position: Vector3, radius: float, legacy := false) -> void:
	var plane := Vector2(position.x, position.y)
	var extent := Vector2.ONE * radius
	var first := Vector2i(((plane - extent) / SECTOR_SIZE).floor().max(Vector2(galaxy_bounds(legacy).position)))
	var last := Vector2i(((plane + extent) / SECTOR_SIZE).floor().min(Vector2(galaxy_bounds(legacy).end - Vector2i.ONE)))
	var radius_squared := radius * radius
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var sector := Vector2i(x, y)
			var slot := 0
			for ordinal: int in StreamedGalaxy.sector_ordinals(sector, legacy):
				var id := SYSTEM_COUNT + ordinal
				if id != origin and position.distance_squared_to(StreamedGalaxy.position_at(ordinal, sector, slot, legacy)) <= radius_squared:
					found.append(id)
				slot += 1


static func _index_generated_systems() -> Dictionary:
	var sectors := {}
	var authored := {}
	for id in range(AUTHORED_SYSTEM_COUNT):
		var sector := sector_coordinates(id)
		if not authored.has(sector):
			authored[sector] = []
		authored[sector].append(id)
	var first := Vector2i.ZERO
	var last := Vector2i.ZERO
	for id in range(AUTHORED_SYSTEM_COUNT, SYSTEM_COUNT):
		var sector := sector_coordinates(id)
		first = first.min(sector)
		last = last.max(sector)
		if not sectors.has(sector):
			sectors[sector] = []
		sectors[sector].append(id)
	return {"sectors": sectors, "authored": authored, "bounds": Rect2i(first, last - first + Vector2i.ONE)}


static func system_of_site(id: int) -> int:
	if is_dos_site(id):
		return _dos_owners[id]
	if not is_site_id(id):
		return -1
	if is_territory_port(id):
		return TERRITORY_SYSTEMS[id - FIRST_TERRITORY_SITE]
	if is_thargoid_port(id):
		return THARGOID_SYSTEMS[id - FIRST_THARGOID_SITE]
	if is_strategy_port(id):
		return int(STRATEGY_COLONIES[id - FIRST_STRATEGY_SITE].system)
	if is_settlement_port(id):
		return SETTLEMENT_INDUSTRIAL_SYSTEM if id == FIRST_SETTLEMENT_SITE else SETTLEMENT_SCIENCE_SYSTEM
	if is_recursive_surface_port(id):
		return SYSTEM_COUNT + StreamedGalaxy.red_family_ordinal((id - FIRST_RECURSIVE_PORT_SITE) * 2)
	if is_recursive_moon(id):
		return SYSTEM_COUNT + StreamedGalaxy.red_family_ordinal(id - FIRST_RECURSIVE_MOON_SITE)
	if is_streamed_red_family(id):
		@warning_ignore("integer_division")
		return SYSTEM_COUNT + StreamedGalaxy.red_family_ordinal((id - FIRST_STREAMED_RED_FAMILY_SITE) / 2)
	if is_streamed_rocky_moon(id):
		return SYSTEM_COUNT + StreamedGalaxy.rocky_moon_ordinal(id - FIRST_STREAMED_ROCKY_MOON_SITE)
	if id == LUNAR_OUTPOST_PORT:
		return LUNAR_OUTPOST_SYSTEM
	if is_flyby(id):
		return SYSTEM_COUNT + StreamedGalaxy.port_ordinal(_flyby_port_index(id))
	if is_streamed_gas_moon(id):
		return SYSTEM_COUNT + StreamedGalaxy.gas_moon_ordinal(id - FIRST_STREAMED_GAS_MOON_SITE)
	if is_streamed_gas_giant(id):
		return SYSTEM_COUNT + StreamedGalaxy.gas_giant_ordinal(id - FIRST_STREAMED_GAS_GIANT_SITE)
	if is_procedural_port(id):
		var first := FIRST_STREAMED_SURFACE_PORT_SITE if is_streamed_surface_port(id) else FIRST_STREAMED_PORT_SITE
		return SYSTEM_COUNT + StreamedGalaxy.port_ordinal(id - first)
	if is_streamed_companion(id):
		return SYSTEM_COUNT + StreamedGalaxy.companion_ordinal(id - FIRST_STREAMED_COMPANION_SITE)
	if is_streamed_moon(id):
		return SYSTEM_COUNT + StreamedGalaxy.moon_ordinal(id - FIRST_STREAMED_MOON_SITE)
	if id >= FIRST_ASTRONOMICAL_STAR_SITE:
		return FIRST_ASTRONOMICAL_STAR + id - FIRST_ASTRONOMICAL_STAR_SITE
	if id >= STREAMED_SITE_LIMIT:
		return SOLAR_SYSTEM
	if id >= DESTINATION_COUNT:
		@warning_ignore("integer_division")
		return SYSTEM_COUNT + (id - DESTINATION_COUNT) / StreamedGalaxy.SITES_PER_SYSTEM
	if id >= PRE_REACH_DESTINATION_COUNT:
		return PRE_REACH_SYSTEM_COUNT + int(_reach.owners[id - PRE_REACH_DESTINATION_COUNT])
	if id >= PRE_RICH_SYSTEMS_DESTINATION_COUNT:
		return PRE_ATLAS_SYSTEM_COUNT + int(site(id).system_index)
	if id >= PRE_ATLAS_DESTINATION_COUNT:
		@warning_ignore("integer_division")
		return PRE_ATLAS_SYSTEM_COUNT + (id - PRE_ATLAS_DESTINATION_COUNT) / ProceduralSystems.TARGETS_PER_SYSTEM
	if id >= PRE_EXPANDED_DESTINATION_COUNT:
		@warning_ignore("integer_division")
		return PRE_EXPANDED_SYSTEM_COUNT + (id - PRE_EXPANDED_DESTINATION_COUNT) / ProceduralSystems.TARGETS_PER_SYSTEM
	if id >= PRE_GROUND_DESTINATION_COUNT:
		return VELAR_SYSTEM
	if id >= PRE_BINARY_DESTINATION_COUNT:
		return BINARY_SYSTEM
	if id >= AUTHORED_DESTINATION_COUNT:
		@warning_ignore("integer_division")
		return AUTHORED_SYSTEM_COUNT + (id - AUTHORED_DESTINATION_COUNT) / ProceduralSystems.TARGETS_PER_SYSTEM
	if id == GAS_GIANT_ID:
		return HOME_SYSTEM
	if id >= LIMIT_PORT:
		return LIMIT_SYSTEM
	if id >= PRE_EXPANSION_DESTINATION_COUNT:
		return HEATHER_SYSTEM
	if id >= PRE_TRAFFIC_DESTINATION_COUNT:
		return FRINGE_SYSTEM
	return HOME_SYSTEM if id < TARGET_COUNT else VELAR_SYSTEM


static func targets_for(system_id: int) -> Array:
	return system(system_id).get("targets", [])


static func ports_for(system_id: int) -> Array:
	return system(system_id).get("ports", [])


static func mines_for(system_id: int) -> Array:
	return system(system_id).get("mines", [])


static func star_for(system_id: int) -> int:
	return system(system_id).get("star", -1)


static func stars_for(system_id: int) -> Array:
	var entry := system(system_id)
	return entry.get("stars", [entry.star]) if not entry.is_empty() else []


static func is_star(site_id: int) -> bool:
	return site(site_id).get("kind", "") == "star"


static func stellar_clearance(site_id: int) -> float:
	return site(site_id).get("star_clearance", STAR_CLEARANCE)


static func gas_giant_for(system_id: int) -> int:
	return system(system_id).get("gas_giant", -1)


static func gas_giants_for(system_id: int) -> Array:
	var entry := system(system_id)
	var primary := int(entry.get("gas_giant", -1))
	return entry.get("gas_giants", [primary] if primary >= 0 else [])


static func stellar_heat(system_id: int) -> float:
	return system(system_id).get("stellar_heat", 1.0)


static func deep_anchor(system_id: int, legacy := false) -> int:
	if legacy or not is_system_id(system_id) or is_astronomical_system(system_id):
		return -1
	var ids := StreamedGalaxy.sector_ordinals(sector_coordinates(system_id))
	return -1 if ids.is_empty() else SYSTEM_COUNT + ids[0]


static func deep_exits(system_id: int, legacy := false) -> Array[int]:
	var result: Array[int] = []
	if legacy or not is_extended_system(system_id):
		return result
	var origin := StreamedGalaxy.address(system_id - SYSTEM_COUNT)
	if origin.z != 0:
		return result
	for cell: Vector2i in DeepLinks.neighbors(Vector2i(origin.x, origin.y)):
		var ids := StreamedGalaxy.sector_ordinals(cell)
		if not ids.is_empty():
			result.append(SYSTEM_COUNT + ids[0])
	return result


static func is_deep_link(origin: int, destination: int, legacy := false) -> bool:
	if legacy or not is_extended_system(origin) or not is_extended_system(destination) or origin == destination:
		return false
	var a := StreamedGalaxy.address(origin - SYSTEM_COUNT)
	if a.z != 0:
		return false
	var b := StreamedGalaxy.address(destination - SYSTEM_COUNT)
	return b.z == 0 and DeepLinks.connects(Vector2i(a.x, a.y), Vector2i(b.x, b.y))


static func jump_cost(origin: int, destination: int, legacy := false, with_links := true) -> int:
	if origin == destination or not is_system_id(origin) or not is_system_id(destination):
		return 0
	if origin < AUTHORED_SYSTEM_COUNT and destination < AUTHORED_SYSTEM_COUNT:
		return JUMP_COSTS[origin][destination]
	var distance := jump_distance(origin, destination, legacy)
	if with_links and distance > GENERATED_SCAN_RANGE and is_deep_link(origin, destination, legacy):
		return DeepLinks.fare(distance)
	return ceili(distance * GENERATED_JUMP_PER_LIGHT_YEAR + GENERATED_JUMP_ENTRY)


static func jump_candidates(origin: int, base_budget: int, include_extension := false, legacy := false) -> Array[int]:
	# Keep the authored fare table eligible even when its fares differ from the distance formula.
	var distance := (base_budget - GENERATED_JUMP_ENTRY) / GENERATED_JUMP_PER_LIGHT_YEAR
	var candidates: Array[int] = []
	if distance >= 0.0:
		candidates = generated_systems_near(origin, distance + 0.00001, include_extension, legacy)
	# Distant bridge endpoints are not in the local spatial lookup. The route
	# planner intersects these candidates with the pilot's discoveries.
	if not legacy and base_budget >= DeepLinks.BASE_FARE and is_extended_system(origin):
		for id: int in deep_exits(origin):
			if id not in candidates and jump_cost(origin, id) <= base_budget:
				candidates.append(id)
	for id in range(AUTHORED_SYSTEM_COUNT):
		if id != origin:
			candidates.append(id)
	return candidates


static func jump_distance(origin: int, destination: int, legacy := false) -> float:
	if origin == destination or not is_system_id(origin) or not is_system_id(destination):
		return 0.0
	if is_generated_system(origin) or is_generated_system(destination):
		return system_position3(origin, legacy).distance_to(system_position3(destination, legacy))
	var departure: Vector2 = system(origin).position
	return departure.distance_to(system(destination).position)


static func is_port(id: int) -> bool:
	return id in ports_for(system_of_site(id))


static func is_mine_site(id: int) -> bool:
	return is_flyby(id) or id in mines_for(system_of_site(id))


static func is_gas_giant(id: int) -> bool:
	return site(id).get("kind", "") == "gas"


static func kind_name(kind: String) -> String:
	match kind:
		"port": return "Порт"
		"asteroid": return "Астероид"
		"moon": return "Луна"
		"planet": return "Планета"
		"gas": return "Газовый гигант"
		"comet": return "Комета"
		"star": return "Звезда"
		_: return ""


static func resource_name(resource: String) -> String:
	match resource:
		"ore": return "Руда"
		"crystal": return "Кристаллы"
		"ice": return "Лёд"
		_: return ""


static func price(port_id: int, resource: String) -> int:
	var prices: Dictionary = PORT_PRICES.get(port_id, {})
	return prices.get(resource, 0)


static func refuel_price(port_id: int) -> int:
	if is_procedural_port(port_id):
		return 2 if site(port_id).specialty == "transit" else 3
	return FUEL_PRICES.get(port_id, 0)


static func contract(origin: int, destination: int) -> Array:
	return ROUTES.get(origin, {}).get(destination, [])


static func first_contract_destination(origin: int) -> int:
	if not ROUTES.has(origin):
		return -1
	return ROUTES[origin].keys()[0]

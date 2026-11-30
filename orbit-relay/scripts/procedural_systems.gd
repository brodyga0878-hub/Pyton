extends RefCounted
## Deterministic catalog for uncharted systems. Sector and slot order define save IDs.

const SECTOR_SIZE := 8.0
const SYSTEMS_PER_SECTOR := 3
const TARGETS_PER_SYSTEM := 3
const SECTORS := [
	Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 1),
	Vector2i(1, 0), Vector2i(1, 1), Vector2i(2, 0),
]
const SECTOR_COUNT := len(SECTORS)
const SINGLE_SYSTEM_COUNT := SECTOR_COUNT * SYSTEMS_PER_SECTOR
const FRONTIER_RADIUS := 4
const FRONTIER_WIDTH := 2 * FRONTIER_RADIUS + 1
const OCCUPIED_CORE_SECTORS := [Vector2i.ZERO, Vector2i(0, -1), Vector2i(1, -1)]
const FRONTIER_SYSTEM_COUNT := FRONTIER_WIDTH * FRONTIER_WIDTH - SECTOR_COUNT - len(OCCUPIED_CORE_SECTORS)
const ARM_ROOTS := [Vector2i(4, 0), Vector2i(0, 4), Vector2i(-4, -1), Vector2i(-1, -4)]
const ARM_NAMES := ["Кадир", "Талерис", "Мирас", "Сирин"]
const ARM_MEMBER_SUFFIXES := ["", "а", "б", "в"]
const ARM_GROUP_COUNT := 26
const ARM_GROUP_SIZE := len(ARM_MEMBER_SUFFIXES)
const OUTER_SYSTEM_COUNT := len(ARM_ROOTS) * ARM_GROUP_COUNT * ARM_GROUP_SIZE
const COMPANION_GROUPS := [0, 6, 12, 18]
const MOON_COUNT := len(ARM_ROOTS) * len(COMPANION_GROUPS)
const GAS_GIANT_COUNT := MOON_COUNT
const REACH_GROUP_COUNT := 32
const REACH_SYSTEM_COUNT := len(ARM_ROOTS) * REACH_GROUP_COUNT * ARM_GROUP_SIZE
const REACH_BINARY_GROUPS := [3, 15, 27]
const REACH_MOON_GROUPS := [2, 7, 12, 17, 22, 29]
const REACH_GIANT_GROUPS := [4, 11, 18, 25]
const REACH_COMET_GROUPS := [1, 6, 11, 16, 21, 26]
const REACH_SITE_COUNT := REACH_SYSTEM_COUNT * TARGETS_PER_SYSTEM + len(ARM_ROOTS) * (
	len(REACH_BINARY_GROUPS) + len(REACH_MOON_GROUPS) + len(REACH_GIANT_GROUPS) + len(REACH_COMET_GROUPS))
const NAMES := [
	"Тальвена", "Ирсавель", "Морикса", "Вестрида", "Ольвенир", "Астрэва",
	"Ниварис", "Сельтура", "Каэлин", "Дорвейн", "Ярсела", "Энтурин",
	"Ровайна", "Остриэль", "Тавернис", "Умберас", "Меллория", "Зарвелион",
]
const FRONTIER_PREFIXES := ["Айл", "Брин", "Вэр", "Гарн", "Дел", "Ирн", "Кел", "Лэйс", "Морн", "Нэв", "Орк", "Рин"]
const FRONTIER_SUFFIXES := ["адар", "алис", "авен", "еваль", "ирас", "онир", "ория", "улет", "эсса", "ювар"]
const SLOT_OFFSETS := [Vector2.ZERO, Vector2(-2.0, 1.5), Vector2(1.7, -1.7)]
const STELLAR_COLORS := [Color("#ffc195"), Color("#ffe3a8"), Color("#b4d7ff")]
const SURFACE_COLORS := [Color("#906d5f"), Color("#776e8a"), Color("#69919d")]
const MINERAL_COLORS := [Color("#f8b981"), Color("#d9b4f4"), Color("#ade6f0")]
const RESOURCES := ["ore", "crystal", "ice"]
const MOON_TERRAIN_ENVELOPE := 1.13
const MOON_ORBIT_CLEARANCE := 18.0
const PORT_SPECIALTIES := ["mining", "industry", "food", "research", "transit", "recycling"]
const PORT_COLORS := [Color("#e6ae7c"), Color("#91b7dc"), Color("#a6cea0"),
	Color("#c1afe4"), Color("#83c9cb"), Color("#dfc890")]
const STREAMED_GAS_LOW := [Color("#6c493a"), Color("#284868"), Color("#51435e")]
const STREAMED_GAS_HIGH := [Color("#e7c399"), Color("#99c7d5"), Color("#c7b7cf")]


static func build(first_target: int) -> Dictionary:
	var systems: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	for sector: Vector2i in SECTORS:
		for slot in range(SYSTEMS_PER_SECTOR):
			var seed := ((sector.x + 17) * 73856093 ^ (sector.y + 17) * 19349663 ^ (slot + 1) * 83492791) & 0x7fffffff
			var name: String = NAMES[systems.size()]
			var position := _system_position(sector, slot, seed)
			_append_single(systems, sites, first_target + sites.size(), sector, seed, name, position)
	_append_binary(systems, sites, first_target + sites.size())
	for site in sites:
		site.make_read_only()
	return {"systems": systems, "sites": sites}


static func build_frontier(first_target: int) -> Dictionary:
	var systems: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	# Adding an outer ring appends its IDs after all previously published rings.
	for ring in range(1, FRONTIER_RADIUS + 1):
		for y in range(-ring, ring + 1):
			for x in range(-ring, ring + 1):
				if maxi(absi(x), absi(y)) != ring:
					continue
				var sector := Vector2i(x, y)
				if sector in SECTORS or sector in OCCUPIED_CORE_SECTORS:
					continue
				var seed := ((x + 157) * 73856093 ^ (y + 179) * 19349663 ^ 613683211) & 0x7fffffff
				var center := (Vector2(sector) + Vector2(0.5, 0.5)) * SECTOR_SIZE
				var jitter := Vector2(_sample(seed, 0) - 0.5, _sample(seed, 1) - 0.5) * 0.8
				var plane := center + jitter
				var position := Vector3(plane.x, plane.y, lerpf(-0.7, 0.7, _sample(seed, 2)))
				var name := _frontier_name(systems.size())
				_append_single(systems, sites, first_target + sites.size(), sector, seed, name, position)
	for site in sites:
		site.make_read_only()
	return {"systems": systems, "sites": sites}


static func build_outer(first_target: int, frontier: Array[Dictionary]) -> Dictionary:
	var centers: Array[Vector3] = []
	var occupied: Array[Vector3] = []
	for system: Dictionary in frontier:
		occupied.append(system.position_3d)
	# Plan the relay chain first so cluster members cannot overlap an upcoming relay.
	for arm in range(ARM_ROOTS.size()):
		var position := _arm_origin(frontier, ARM_ROOTS[arm])
		for group in range(ARM_GROUP_COUNT):
			var seed := _arm_seed(arm, group, 0)
			var heading := _arm_heading(arm, group)
			var step := lerpf(5.9, 8.4, _sample(seed, 0))
			position += Vector3(cos(heading) * step, sin(heading) * step, 0.0)
			position.z = lerpf(-0.9, 0.9, _sample(seed, 1))
			centers.append(position)
			occupied.append(position)

	var systems: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	for arm in range(ARM_ROOTS.size()):
		for group in range(ARM_GROUP_COUNT):
			var center := centers[arm * ARM_GROUP_COUNT + group]
			for slot in range(ARM_GROUP_SIZE):
				var seed := _arm_seed(arm, group, slot)
				var position := center
				var name := "%s-%02d%s" % [ARM_NAMES[arm], group + 1, ARM_MEMBER_SUFFIXES[slot]]
				if slot != 0:
					position = _cluster_member(center, _arm_heading(arm, group), seed, slot, occupied)
					occupied.append(position)
				var sector := Vector2i(floori(position.x / SECTOR_SIZE), floori(position.y / SECTOR_SIZE))
				_append_single(systems, sites, first_target + sites.size(), sector, seed, name, position)
	# Append bodies only after every existing site ID has been assigned.
	for arm in range(ARM_ROOTS.size()):
		for group: int in COMPANION_GROUPS:
			var relay_index := (arm * ARM_GROUP_COUNT + group) * ARM_GROUP_SIZE
			_append_outer_moon(systems, sites, relay_index + 1, first_target)
			_append_outer_giant(systems, sites, relay_index + 2, first_target)
	for site: Dictionary in sites:
		site.make_read_only()
	return {"systems": systems, "sites": sites}


static func build_reach(first_target: int, outer: Array[Dictionary]) -> Dictionary:
	var systems: Array[Dictionary] = []
	var sites: Array[Dictionary] = []
	var occupied: Array[Vector3] = []
	for old: Dictionary in outer:
		occupied.append(old.position_3d)
	var relays: Array[Vector3] = []
	var headings: Array[float] = []
	# Continue from the established tips. Every new relay has a short leg to its predecessor.
	for arm in range(ARM_ROOTS.size()):
		var previous: Vector3 = outer[((arm + 1) * ARM_GROUP_COUNT - 1) * ARM_GROUP_SIZE].position_3d
		var outward := Vector2(previous.x, previous.y).angle()
		for group in range(REACH_GROUP_COUNT):
			var seed := _arm_seed(arm, ARM_GROUP_COUNT + group, 0)
			var heading := outward + 0.24 * sin(float(group) * 0.19 + arm) + 0.008 * group
			var step := lerpf(6.0, 7.45, _sample(seed, 0))
			previous += Vector3(cos(heading) * step, sin(heading) * step, 0.0)
			previous.z = lerpf(-1.35, 1.35, _sample(seed, 1))
			relays.append(previous)
			headings.append(heading)
			occupied.append(previous)

	for arm in range(ARM_ROOTS.size()):
		for group in range(REACH_GROUP_COUNT):
			var relay := arm * REACH_GROUP_COUNT + group
			var center := relays[relay]
			for slot in range(ARM_GROUP_SIZE):
				var seed := _arm_seed(arm, ARM_GROUP_COUNT + group, slot)
				var position := center
				if slot != 0:
					position = _cluster_member(center, headings[relay], seed, slot, occupied)
					occupied.append(position)
				var name := "%s-%02d%s" % [ARM_NAMES[arm], ARM_GROUP_COUNT + group + 1, ARM_MEMBER_SUFFIXES[slot]]
				var sector := Vector2i(floori(position.x / SECTOR_SIZE), floori(position.y / SECTOR_SIZE))
				var next_site := first_target + sites.size()
				if slot == 0 and group in REACH_BINARY_GROUPS:
					_append_binary(systems, sites, next_site, {"name": name, "seed": seed, "position": position, "sector": sector,
						"separation": lerpf(870.0, 1100.0, _sample(seed, 77)), "primary_mu": lerpf(5400.0, 6500.0, _sample(seed, 78)),
						"secondary_mu": lerpf(2550.0, 3500.0, _sample(seed, 79))})
				else:
					_append_single(systems, sites, next_site, sector, seed, name, position)
				var index := systems.size() - 1
				if slot == 1 and group in REACH_MOON_GROUPS:
					_append_outer_moon(systems, sites, index, first_target)
				elif slot == 2 and group in REACH_GIANT_GROUPS:
					_append_outer_giant(systems, sites, index, first_target)
				elif slot == 3 and group in REACH_COMET_GROUPS:
					_append_reach_comet(systems, sites, index, first_target)
	var owners := PackedInt32Array()
	owners.resize(sites.size())
	for index in range(systems.size()):
		for id: int in systems[index].targets:
			owners[id - first_target] = index
	for site: Dictionary in sites:
		site.make_read_only()
	return {"systems": systems, "sites": sites, "owners": owners}


static func _append_reach_comet(systems: Array[Dictionary], sites: Array[Dictionary], system_index: int,
		first_target: int) -> void:
	var system := systems[system_index].duplicate()
	var star := sites[int(system.star) - first_target]
	var seed: int = system.seed
	var eccentricity := lerpf(0.34, 0.42, _sample(seed, 81))
	var anomaly := TAU * _sample(seed, 82)
	var semimajor := lerpf(4600.0, 5700.0, _sample(seed, 83))
	var distance := semimajor * (1.0 - eccentricity * eccentricity) / (1.0 + eccentricity * cos(anomaly))
	var axis := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 84))
	var radius := lerpf(43.0, 68.0, _sample(seed, 85))
	var id := first_target + sites.size()
	sites.append({"name": "%s / комета" % system.name, "kind": "comet", "orbit_parent": int(system.star),
		"center": Vector3(star.center) + axis * distance,
		"orbital_elements": Vector3(eccentricity, rad_to_deg(anomaly), lerpf(24.0, 61.0, _sample(seed, 86))),
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 86.0, "seed": seed ^ 0x4AB613,
		"surface_color": Color("#58757c"), "accent": MINERAL_COLORS[2], "resource": "ice",
		"reserve": 120 + floori(_sample(seed, 87) * 10.0) * 12, "drill_seconds": lerpf(8.0, 13.0, _sample(seed, 88))})
	system.targets = system.targets + [id]
	system.mines = system.mines + [id]
	system.survey_sites = system.survey_sites + [id]
	system.description += " По вытянутой орбите движется ледяная комета."
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	systems[system_index] = system


static func _append_outer_moon(systems: Array[Dictionary], sites: Array[Dictionary], system_index: int,
		first_target: int) -> void:
	var system := systems[system_index].duplicate()
	var parent_id := int(system.targets[1])
	var parent := sites[parent_id - first_target]
	var seed: int = system.seed
	var radius := lerpf(40.0, 53.0, _sample(seed, 60))
	var orbital_radius := float(parent.gate_offset) + radius + 64.0
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 61))
	var id := first_target + sites.size()
	sites.append({
		"name": "%s I-а" % system.name, "kind": "moon", "system_index": system_index,
		"center": Vector3(parent.center) + ray * orbital_radius, "orbit_parent": parent_id,
		"orbital_elements": Vector3(0.012, 360.0 * _sample(seed, 62), 60.0 + 18.0 * _sample(seed, 63)),
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 78.0,
		"seed": seed ^ 0x4A1072, "surface_color": Color("#72808b"), "accent": MINERAL_COLORS[2],
		"resource": "ice", "reserve": 96 + floori(_sample(seed, 64) * 9.0) * 12,
		"drill_seconds": lerpf(8.0, 13.0, _sample(seed, 65)),
	})
	system.targets = system.targets + [id]
	system.mines = system.mines + [id]
	system.survey_sites = system.survey_sites + [id]
	system.description += " У планеты есть ледяная луна."
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	systems[system_index] = system


static func _append_streamed_moon(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var star_center: Vector3 = sites[0].center
	var planet := sites[1]
	var asteroid := sites[2]
	var seed: int = system.seed
	# Use the planet's apoapsis and the asteroid's periapsis in the existing conics.
	var planet_elements: Vector3 = planet.orbital_elements
	var asteroid_elements: Vector3 = asteroid.orbital_elements
	var planet_extent := (1.0 + planet_elements.x * cos(deg_to_rad(planet_elements.y))) / (1.0 - planet_elements.x)
	var asteroid_extent := (1.0 + asteroid_elements.x * cos(deg_to_rad(asteroid_elements.y))) / (1.0 + asteroid_elements.x)
	var planet_outer := star_center.distance_to(planet.center) * planet_extent
	var asteroid_inner := star_center.distance_to(asteroid.center) * asteroid_extent
	var planet_surface := float(planet.radius) * MOON_TERRAIN_ENVELOPE
	var asteroid_surface := float(asteroid.radius) * MOON_TERRAIN_ENVELOPE
	var gap := asteroid_inner - planet_outer - asteroid_surface
	var largest_moon := (gap - planet_surface - 2.0 * MOON_ORBIT_CLEARANCE) / (2.0 * MOON_TERRAIN_ENVELOPE)
	var radius := minf(lerpf(30.0, 45.0, _sample(seed, 91)), largest_moon)
	var moon_surface := radius * MOON_TERRAIN_ENVELOPE
	var inner := planet_surface + moon_surface + MOON_ORBIT_CLEARANCE
	var outer := gap - moon_surface - MOON_ORBIT_CLEARANCE
	# Keep the asteroid's approach gate outside the lunar band when space permits.
	var approach_limit := maxf(inner, outer - (float(asteroid.gate_offset) - asteroid_surface))
	var distance := lerpf(inner, minf(approach_limit, inner + 80.0), _sample(seed, 92))
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 93))
	var mineral := floori(_sample(seed, 94) * RESOURCES.size())
	sites.append({
		"name": "%s I-а" % system.name, "kind": "moon",
		"center": Vector3(planet.center) + ray * distance, "orbit_parent": int(system.targets[1]),
		"orbital_elements": Vector3(0.0, 360.0 * _sample(seed, 95), lerpf(18.0, 56.0, _sample(seed, 96))),
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 72.0,
		"seed": seed ^ 0x38E49F, "surface_color": Color("#667d8b").lerp(SURFACE_COLORS[mineral], 0.38),
		"accent": MINERAL_COLORS[mineral], "resource": RESOURCES[mineral],
		"reserve": 84 + floori(_sample(seed, 97) * 10.0) * 12,
		"drill_seconds": lerpf(8.0, 13.0, _sample(seed, 98)),
	})
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key] = system[key] + [id]
		system[key].make_read_only()
	system.description += " У планеты есть небольшой спутник."
	system.make_read_only()
	systems[0] = system


static func _append_streamed_gas_giant(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var seed: int = system.seed
	var radius := lerpf(410.0, 510.0, _sample(seed, 121))
	# A circular outer band stays beyond every old body's apoapsis and gate,
	# including its solid terrain envelope and the planet's existing moon.
	var distance := lerpf(3900.0, 4400.0, _sample(seed, 122))
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 123)).rotated(Vector3.RIGHT, 0.17)
	var palette := floori(_sample(seed, 124) * STREAMED_GAS_LOW.size())
	var low: Color = STREAMED_GAS_LOW[palette]
	var high: Color = STREAMED_GAS_HIGH[palette]
	var atmosphere := {"height": lerpf(100.0, 126.0, _sample(seed, 128)),
		"density": lerpf(1.28, 1.81, _sample(seed, 129)), "color": high.lerp(low, 0.22)}
	atmosphere.make_read_only()
	sites.append({
		"name": "%s II" % system.name, "kind": "gas", "seed": seed ^ 0x5AE13B,
		"center": Vector3(sites[0].center) + ray * distance, "orbit_parent": int(system.star),
		"orbital_elements": Vector3(0.0, 360.0 * _sample(seed, 125), lerpf(12.0, 34.0, _sample(seed, 126))),
		"radius": radius, "pad_offset": radius + 45.0, "gate_offset": radius + 185.0,
		"accent": atmosphere.color, "atmosphere": atmosphere,
		"gas_palette_low": low, "gas_palette_high": high, "rings": _sample(seed, 127) < 0.35,
	})
	system.gas_giant = id
	system.targets = system.targets + [id]
	system.survey_sites = system.survey_sites + [id]
	for key: String in ["targets", "survey_sites"]:
		system[key].make_read_only()
	system.description += " По внешней орбите движется газовый гигант; в верхней атмосфере можно собирать водород."
	system.make_read_only()
	systems[0] = system


static func _append_streamed_gas_moon(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var giant := sites[4]
	var seed: int = system.seed
	var radius := lerpf(36.0, 44.0, _sample(seed, 151))
	var gate := radius + 72.0
	var parent_edge := maxf(float(giant.gate_offset), float(giant.radius) * 2.3 if giant.rings else 0.0)
	# Do not add outward jitter: even the global worst radial combination
	# leaves over 20 m beyond the old asteroid gate at every orbital phase.
	# The fractional margin also absorbs float32 center-coordinate rounding.
	var distance := parent_edge + gate + 20.125
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 152)).rotated(Vector3.RIGHT, 0.21)
	sites.append({
		"name": "%s II-а" % system.name, "kind": "moon",
		"center": Vector3(giant.center) + ray * distance, "orbit_parent": int(system.gas_giant),
		"orbital_elements": Vector3(0.0, 360.0 * _sample(seed, 153), lerpf(18.0, 46.0, _sample(seed, 154))),
		"radius": radius, "pad_offset": radius, "gate_offset": gate,
		"seed": seed ^ 0x71A93D, "surface_color": Color("#87a8bf"),
		"accent": MINERAL_COLORS[2], "resource": "ice",
		"reserve": 96 + floori(_sample(seed, 155) * 9.0) * 12,
		"drill_seconds": lerpf(8.0, 12.0, _sample(seed, 156)),
	})
	system.gas_moon = id
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key] = system[key] + [id]
		system[key].make_read_only()
	system.description += " Вокруг газового гиганта обращается небольшая ледяная луна, доступная для добычи."
	system.make_read_only()
	systems[0] = system


static func _append_streamed_rocky_moon(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var giant := sites[4]
	var icy := sites[5]
	var seed: int = system.seed
	var radius := lerpf(16.0, 22.0, _sample(seed, 161))
	# These fixed families were checked against the complete inner orbital
	# envelopes. Two circular lunar bands remain disjoint at every phase.
	var distance := Vector3(icy.center).distance_to(giant.center) + float(icy.gate_offset) + 78.0 + 24.0
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 162)).rotated(Vector3.RIGHT, -0.31)
	sites.append({
		"name": "%s II-б" % system.name, "kind": "moon",
		"center": Vector3(giant.center) + ray * distance, "orbit_parent": int(system.gas_giant),
		"orbital_elements": Vector3(0.0, 360.0 * _sample(seed, 163), lerpf(-38.0, -18.0, _sample(seed, 164))),
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 56.0,
		"seed": seed ^ 0x53BA17, "surface_color": Color("#87796a"),
		"accent": MINERAL_COLORS[0], "resource": "ore", "reserve": 84 + floori(_sample(seed, 165) * 9.0) * 12,
		"drill_seconds": lerpf(8.0, 14.0, _sample(seed, 166)),
	})
	system.rocky_gas_moon = id
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key] = system[key] + [id]
		system[key].make_read_only()
	system.description += " Рядом с ледяной луной по отдельной внешней орбите обращается небольшой каменистый спутник."
	system.make_read_only()
	systems[0] = system


static func _append_red_family(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var seed: int = system.seed
	var primary: Vector3 = sites[0].center
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 181)).rotated(Vector3.RIGHT, 0.29)
	var center := primary + ray * 6500.0
	sites.append({"name": "%s B" % system.name, "kind": "star", "center": center,
		"orbit_parent": int(system.star), "orbital_elements": Vector3(0.0, 0.0, 24.0),
		"radius": 132.0, "star_clearance": 164.0, "pad_offset": 310.0, "gate_offset": 470.0,
		"mu": 2000.0, "stellar_heat": 0.70, "accent": Color("#ff9e80"), "spectral_class": "M V"})
	var planet_ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 182)).rotated(Vector3.RIGHT, -0.38)
	var radius := lerpf(72.0, 84.0, _sample(seed, 183))
	sites.append({"name": "%s B I" % system.name, "kind": "planet", "center": center + planet_ray * 1000.0,
		"orbit_parent": id, "orbital_elements": Vector3(0.0, 360.0 * _sample(seed, 184), -28.0),
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 95.0,
		"seed": seed ^ 0x2AF8D1, "surface_color": Color("#8f7767"), "accent": MINERAL_COLORS[0],
		"resource": "ore", "reserve": 180, "drill_seconds": 11.0})
	system.stars = [int(system.star), id]
	system.red_companion = id
	system.companion_planet = id + 1
	system.targets = system.targets + [id, id + 1]
	system.mines = system.mines + [id + 1]
	system.survey_sites = system.survey_sites + [id, id + 1]
	for key: String in ["stars", "targets", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.description += " Широкая красная звезда-спутник имеет собственную каменистую планету."
	system.make_read_only()
	systems[0] = system


static func _append_recursive_moon(systems: Array[Dictionary], sites: Array[Dictionary], id: int, port: int) -> void:
	var system := systems[0].duplicate()
	var planet := sites[4]
	var secondary := sites[3]
	var seed: int = system.seed
	var radial := (Vector3(planet.center) - Vector3(secondary.center)).normalized()
	var normal := radial.cross(radial.cross(Vector3.UP).rotated(radial, deg_to_rad(152.0))).normalized()
	var moon_seed := _recursive_moon_seed(seed, normal)
	# Circular and exactly retrograde to the host's -28 degree orbit. At 143 m
	# the satellite is inside 0.6 of the minimum Hill radius in these families.
	# This is an analytic restricted hierarchy, not an N-body stability solution.
	sites.append({"name": "%s-а" % planet.name, "kind": "moon",
		"center": Vector3(planet.center) + radial * 143.0, "orbit_parent": int(system.companion_planet),
		"orbital_elements": Vector3(0.0, 130.0, 152.0), "radius": 16.0,
		"pad_offset": 16.0, "gate_offset": 44.0,
		"seed": moon_seed, "surface_color": Color("#76838c"), "accent": MINERAL_COLORS[0],
		"resource": "ore", "reserve": 120, "drill_seconds": 9.0})
	system.recursive_moon = id
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key] = system[key] + [id]
	system.description += " У планеты красного компаньона есть малая ретроградная луна."
	if port >= 0:
		sites.append({"name": "Рудный двор %s" % system.name, "kind": "port", "port_class": "surface_pad",
			"ground_body": id, "ground_direction": Vector3.UP,
			"center": Vector3(sites[5].center) + Vector3.UP * 16.0,
			"radius": 12.0, "pad_offset": 0.0, "gate_offset": 66.0, "spin": 0.0, "angle": 0.0,
			"accent": PORT_COLORS[0], "specialty": "mining", "settlement_staff": Vector2i(18, 36)})
		system.settlement_port = port
		system.ports = [port]
		system.ports.make_read_only()
		system.targets = system.targets + [port]
		system.description += " На её полюсе действует добывающее поселение с портовыми службами."
	else:
		system.description += " Постоянного поселения на луне нет."
	for key: String in ["targets", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	systems[0] = system


static func _append_settlement(systems: Array[Dictionary], sites: Array[Dictionary], first: int, archetype: int) -> void:
	var system := systems[0].duplicate()
	var seed: int = system.seed
	var research := archetype == 1
	var profile := "research" if research else "industry"
	var accent: Color = PORT_COLORS[3 if research else 1]
	var radial := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 211))
	# These two previously empty systems have no outer giant/companion. A
	# circular 3000 m station band clears their complete old orbital envelopes.
	sites.append({"name": ("Обсерватория %s" if research else "Ремонтный круг %s") % system.name,
		"kind": "port", "center": Vector3(sites[0].center) + radial * 3000.0,
		"orbit_parent": int(system.star), "orbital_elements": Vector3(0.0, 0.0, 17.0),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0, "spin": -0.21 if research else 0.18,
		"angle": TAU * _sample(seed, 212), "accent": accent, "specialty": profile,
		"settlement_staff": Vector2i(36, 62) if research else Vector2i(140, 240)})
	system.ports = [first]
	system.targets = system.targets + [first]
	var census := {"population": "Орбитальный промышленный узел", "economy": "Производство оборудования и ремонт судов",
		"purpose": "Орбитальный ремонтный круг перерабатывает местное сырьё в оборудование. На рынке преобладает промышленное снабжение; ремонт стоит дешевле, чем на исследовательской станции."}
	if research:
		var moon := sites[3]
		var moon_id := int(system.targets[3])
		sites.append({"name": "Лунный институт %s" % system.name, "kind": "port", "port_class": "surface_hangar",
			"ground_body": moon_id, "ground_direction": Vector3.UP,
			"center": Vector3(moon.center) + Vector3.UP * float(moon.radius),
			"radius": 12.0, "pad_offset": 0.0, "gate_offset": 66.0, "spin": 0.0, "angle": 0.0,
			"accent": accent, "specialty": "research", "settlement_staff": Vector2i(24, 42)})
		system.ports.append(first + 1)
		system.targets.append(first + 1)
		census = {"population": "Орбитальная обсерватория и наземный лунный институт", "economy": "Исследования, приборостроение и медицина",
			"purpose": "Обсерватория связана с закрытым лунным институтом курьерскими рейсами. Грузовой шаттл доставляет компьютеры на поверхность, а оптические изделия — на орбиту. Оба порта ведут отдельные рынки и принимают приборные кассеты."}
	census.make_read_only()
	system.settlement_profile = census
	system.description += " " + str(census.purpose)
	for key: String in ["targets", "ports"]:
		system[key].make_read_only()
	system.make_read_only()
	systems[0] = system


static func _recursive_moon_seed(seed: int, orbit_normal: Vector3) -> int:
	# Preserve the normal terrain/spin pipeline while selecting a pole close
	# to the satellite's orbital normal. Its ground approach then misses the host.
	var random := RandomNumberGenerator.new()
	for attempt in range(128):
		var candidate := (seed ^ 0x62B4E1) + attempt * 7919
		random.seed = candidate ^ 0x5E4F9B2D
		random.randf_range(0.025, 0.052)
		var tilt := deg_to_rad(random.randf_range(6.0, 28.0))
		var azimuth := random.randf_range(0.0, TAU)
		var pole := Vector3(cos(azimuth) * sin(tilt), cos(tilt), sin(azimuth) * sin(tilt))
		if absf(pole.dot(orbit_normal)) > cos(deg_to_rad(20.0)):
			return candidate
	return seed ^ 0x62B4E1


static func _append_streamed_companion(systems: Array[Dictionary], sites: Array[Dictionary], id: int) -> void:
	var system := systems[0].duplicate()
	var primary: Vector3 = sites[0].center
	var seed: int = system.seed
	var distance := lerpf(3350.0, 3900.0, _sample(seed, 101))
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 102))
	var radius := lerpf(120.0, 146.0, _sample(seed, 103))
	# Use the companion's relative orbit about the primary as the reference frame.
	# The primary and the original planet and asteroid retain their trajectories.
	sites.append({
		"name": "%s B" % system.name, "kind": "star", "center": primary + ray * distance,
		"orbit_parent": int(system.star),
		"orbital_elements": Vector3(0.0, 0.0, lerpf(12.0, 36.0, _sample(seed, 105))),
		"radius": radius, "star_clearance": radius + 32.0, "pad_offset": 310.0, "gate_offset": 470.0,
		"mu": lerpf(950.0, 1420.0, _sample(seed, 106)), "stellar_heat": lerpf(0.64, 0.82, _sample(seed, 107)),
		"accent": Color("#ff8d71"), "cool_star": false, "spectral_class": "M V",
	})
	system.stars = [int(system.star), id]
	system.targets = system.targets + [id]
	system.stars.make_read_only()
	system.targets.make_read_only()
	system.description += " Вокруг главной звезды по широкой орбите движется красный карлик."
	system.make_read_only()
	systems[0] = system


static func _append_streamed_port(systems: Array[Dictionary], sites: Array[Dictionary], id: int,
		surface_id: int, port_order: int) -> void:
	var system := systems[0].duplicate()
	var primary: Vector3 = sites[0].center
	var seed: int = system.seed
	# Even at their worst orbital radii, the asteroid's gate and the new
	# station's gate are separated by at least 215 m.
	var distance := lerpf(2740.0, 3120.0, _sample(seed, 111))
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 112))
	var spin := lerpf(0.17, 0.28, _sample(seed, 113))
	if _sample(seed, 114) < 0.5:
		spin = -spin
	var profile := floori(_sample(seed, 115) * PORT_SPECIALTIES.size())
	sites.append({
		"name": "Пост %s" % system.name, "kind": "port", "center": primary + ray * distance,
		"orbit_parent": int(system.star),
		"orbital_elements": Vector3(0.0, 0.0, lerpf(7.0, 22.0, _sample(seed, 116))),
		"radius": 32.0, "pad_offset": 8.0, "gate_offset": 70.0,
		"spin": spin, "angle": TAU * _sample(seed, 117),
		"accent": PORT_COLORS[profile], "specialty": PORT_SPECIALTIES[profile],
	})
	system.ports = [id]
	system.arrival_port = id
	system.targets = system.targets + [id]
	system.description = "Обитаемая система. На внешней орбите работает перевалочный пост. Каменистая планета и астероид доступны для исследования."
	if surface_id >= 0:
		var planet := sites[1]
		var hangar := port_order % 3 == 0
		var pole := Vector3.UP if port_order % 2 == 0 else Vector3.DOWN
		var surface_profile := (profile + 1 + floori(_sample(seed, 118) * (PORT_SPECIALTIES.size() - 1))) % PORT_SPECIALTIES.size()
		sites.append({
			"name": ("%s · полярный ангар" if hangar else "%s · полярная площадка") % planet.name,
			"kind": "port", "port_class": "surface_hangar" if hangar else "surface_pad",
			"ground_body": int(system.targets[1]), "ground_direction": pole,
			# The terrain frame computes the final ground contact on the moving planet.
			"center": Vector3(planet.center) + pole * float(planet.radius),
			"radius": 12.0, "pad_offset": 0.0, "gate_offset": 66.0, "spin": 0.0, "angle": 0.0,
			"accent": PORT_COLORS[surface_profile], "specialty": PORT_SPECIALTIES[surface_profile],
		})
		system.ports.append(surface_id)
		system.targets.append(surface_id)
		system.description += " На планете действует полярный порт."
	system.ports.make_read_only()
	system.targets.make_read_only()
	system.make_read_only()
	systems[0] = system


static func _append_outer_giant(systems: Array[Dictionary], sites: Array[Dictionary], system_index: int,
		first_target: int) -> void:
	var system := systems[system_index].duplicate()
	var star_id := int(system.star)
	var star := sites[star_id - first_target]
	var seed: int = system.seed
	var radius := lerpf(416.0, 492.0, _sample(seed, 71))
	var orbital_radius := lerpf(3850.0, 4260.0, _sample(seed, 72))
	var ray := Vector3.BACK.rotated(Vector3.UP, TAU * _sample(seed, 73)).rotated(Vector3.RIGHT, 0.17)
	var id := first_target + sites.size()
	var atmosphere := {"height": lerpf(100.0, 126.0, _sample(seed, 74)),
		"density": lerpf(1.28, 1.81, _sample(seed, 75)), "color": Color("#efb488")}
	atmosphere.make_read_only()
	sites.append({
		"name": "%s II" % system.name, "kind": "gas", "system_index": system_index,
		"center": Vector3(star.center) + ray * orbital_radius, "orbit_parent": star_id,
		"orbital_elements": Vector3(0.035, 360.0 * _sample(seed, 76), 12.0),
		# The usual approach contact is the skimming point, at the same altitude as Amber.
		"radius": radius, "pad_offset": radius + 45.0, "gate_offset": radius + 160.0,
		"accent": atmosphere.color, "atmosphere": atmosphere,
	})
	system.targets = system.targets + [id]
	system.survey_sites = system.survey_sites + [id]
	system.gas_giant = id
	system.description += " В верхних слоях атмосферы газового гиганта доступен сбор водорода."
	system.targets.make_read_only()
	system.survey_sites.make_read_only()
	system.make_read_only()
	systems[system_index] = system


static func _arm_origin(frontier: Array[Dictionary], sector: Vector2i) -> Vector3:
	for system: Dictionary in frontier:
		if system.sector == sector:
			return system.position_3d
	return Vector3.ZERO


static func _arm_heading(arm: int, group: int) -> float:
	var base := Vector2(ARM_ROOTS[arm]).angle()
	var bend := (0.045 + float(arm) * 0.002) * float(group + 1)
	return base + bend + sin(float(group) * 0.47 + float(arm)) * 0.13


static func _arm_seed(arm: int, group: int, slot: int) -> int:
	return ((arm + 31) * 9473179 ^ (group + 101) * 29781251 ^ (slot + 1) * 10868519) & 0x7fffffff


static func _cluster_member(center: Vector3, heading: float, seed: int, slot: int,
		occupied: Array[Vector3]) -> Vector3:
	var bearing := heading + TAU * float(slot) / float(ARM_GROUP_SIZE - 1) + lerpf(-0.55, 0.55, _sample(seed, 0))
	var best := center
	var best_clearance := 0.0
	for attempt in range(16):
		var angle := bearing + float(attempt) * 2.39996322972865
		var distance := lerpf(2.2, 5.8, _sample(seed, attempt + 1))
		var position := center + Vector3(cos(angle) * distance, sin(angle) * distance, lerpf(-2.2, 2.2, _sample(seed, 19)))
		var clearance := INF
		for existing: Vector3 in occupied:
			var offset := existing - position
			clearance = minf(clearance, offset.x * offset.x + offset.y * offset.y)
		if clearance >= 2.25:
			return position
		if clearance > best_clearance:
			best_clearance = clearance
			best = position
	return best


static func _frontier_name(index: int) -> String:
	var suffixes := FRONTIER_SUFFIXES.size()
	var names_per_cycle := FRONTIER_PREFIXES.size() * suffixes
	var slot := index % names_per_cycle
	@warning_ignore("integer_division")
	var prefix := slot / suffixes
	var name := str(FRONTIER_PREFIXES[prefix]) + str(FRONTIER_SUFFIXES[slot % suffixes])
	@warning_ignore("integer_division")
	var cycle := index / names_per_cycle
	return name if cycle == 0 else "%s-%d" % [name, cycle + 1]


static func _append_single(systems: Array[Dictionary], sites: Array[Dictionary], star_id: int,
		sector: Vector2i, seed: int, name: String, position: Vector3) -> void:
	var planet_id := star_id + 1
	var asteroid_id := star_id + 2
	var star_color: Color = STELLAR_COLORS[floori(_sample(seed, 3) * STELLAR_COLORS.size())]
	var star_center := Vector3(
		lerpf(1660.0, 1960.0, _sample(seed, 4)), lerpf(150.0, 310.0, _sample(seed, 5)),
		lerpf(-1910.0, -1580.0, _sample(seed, 6)))
	var system := {
		"name": name, "position": Vector2(position.x, position.y), "position_3d": position,
		"sector": sector, "seed": seed, "accent": star_color,
		"description": "Необитаемая система. Каменистая планета и астероид доступны для исследования.",
		"arrival_port": -1, "arrival_target": star_id, "star": star_id,
		"targets": [star_id, planet_id, asteroid_id], "ports": [],
		"mines": [planet_id, asteroid_id], "survey_sites": [planet_id, asteroid_id],
		"stellar_heat": lerpf(0.85, 1.18, _sample(seed, 7)),
		"gravity_parameter": lerpf(7350.0, 8950.0, _sample(seed, 8)),
	}
	for key: String in ["targets", "ports", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	systems.append(system)
	sites.append({
		"name": name, "kind": "star", "center": star_center, "radius": 220.0,
		"pad_offset": 310.0, "gate_offset": 470.0, "accent": star_color,
	})
	sites.append(_body(name, star_center, seed, 10, true))
	sites.append(_body(name, star_center, seed, 30, false))


static func _append_binary(systems: Array[Dictionary], sites: Array[Dictionary], primary_id: int, entry := {}) -> void:
	# Keep the order of the original systems and their three sites stable for saves.
	var name: String = entry.get("name", "Элиора")
	var seed: int = entry.get("seed", 158397423)
	var position: Vector3 = entry.get("position", Vector3(2.2, 5.2, 0.4))
	var sector: Vector2i = entry.get("sector", Vector2i.ZERO)
	const BARYCENTER := Vector3(1800, 220, -1720)
	var separation: float = entry.get("separation", 960.0)
	var primary_mu: float = entry.get("primary_mu", 6000.0)
	var secondary_mu: float = entry.get("secondary_mu", 3000.0)
	var total_mu := primary_mu + secondary_mu
	var secondary_id := primary_id + 1
	var planet_id := secondary_id + 1
	var moon_id := planet_id + 1
	var primary_center := BARYCENTER - Vector3.RIGHT * (separation * secondary_mu / total_mu)
	var secondary_center := BARYCENTER + Vector3.RIGHT * (separation * primary_mu / total_mu)
	var planet_center := BARYCENTER + Vector3(-0.6, 0, 0.8) * 3350.0
	# The lunar orbit clears the approach gates of both solid bodies at every phase.
	var moon_center := planet_center + Vector3(0.8, 0, -0.6) * 380.0
	var system := {
		"name": name, "position": Vector2(position.x, position.y), "position_3d": position,
		"sector": sector, "seed": seed, "accent": STELLAR_COLORS[1],
		"description": "Необитаемая двойная система. Каменистая планета обращается вокруг обеих звёзд и имеет собственную луну.",
		"arrival_port": -1, "arrival_target": primary_id, "star": primary_id, "stars": [primary_id, secondary_id],
		"targets": [primary_id, secondary_id, planet_id, moon_id], "ports": [],
		"mines": [planet_id, moon_id], "survey_sites": [planet_id, moon_id],
		"stellar_heat": 1.08, "gravity_parameter": total_mu,
		"barycenter": BARYCENTER, "binary_separation": separation, "binary_inclination": 14.0,
	}
	for key: String in ["stars", "targets", "ports", "mines", "survey_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	systems.append(system)
	sites.append({
		"name": "%s A" % name, "kind": "star", "center": primary_center, "radius": 220.0,
		"pad_offset": 310.0, "gate_offset": 470.0, "accent": STELLAR_COLORS[1],
		"mu": primary_mu, "star_clearance": 250.0, "stellar_heat": 1.08, "cool_star": false,
	})
	sites.append({
		"name": "%s B" % name, "kind": "star", "center": secondary_center, "radius": 175.0,
		"pad_offset": 310.0, "gate_offset": 470.0, "accent": STELLAR_COLORS[2],
		"mu": secondary_mu, "star_clearance": 205.0, "stellar_heat": 0.82, "cool_star": true,
	})
	sites.append({
		"name": "%s I" % name, "kind": "planet", "center": planet_center, "radius": 150.0,
		"pad_offset": 150.0, "gate_offset": 245.0, "seed": seed + 1,
		"surface_color": Color("#657e8c"), "accent": Color("#92c5e1"), "resource": "ore",
		"reserve": 228, "drill_seconds": 11.0, "mu": 742.5, "orbit_inclination": 23.0,
	})
	sites.append({
		"name": "%s I-a" % name, "kind": "moon", "center": moon_center, "radius": 54.0,
		"pad_offset": 54.0, "gate_offset": 128.0, "seed": seed + 2,
		"surface_color": Color("#776e8a"), "accent": MINERAL_COLORS[1], "resource": "crystal",
		"reserve": 144, "drill_seconds": 12.0, "mu": 15.7464,
		"orbit_parent": planet_id, "orbit_inclination": -29.0,
	})


static func _system_position(sector: Vector2i, slot: int, seed: int) -> Vector3:
	var center := (Vector2(sector) + Vector2(0.5, 0.5)) * SECTOR_SIZE
	var spacing: Vector2 = SLOT_OFFSETS[slot]
	var jitter := Vector2(_sample(seed, 0) - 0.5, _sample(seed, 1) - 0.5) * 1.5
	var plane := center + spacing + jitter
	return Vector3(plane.x, plane.y, lerpf(-1.6, 1.6, _sample(seed, 2)))


static func _body(name: String, focus: Vector3, seed: int, salt: int, planet: bool) -> Dictionary:
	var bearing := TAU * _sample(seed, salt)
	var latitude := lerpf(-0.23, 0.23, _sample(seed, salt + 1))
	var ray := Vector3(cos(bearing) * cos(latitude), sin(latitude), sin(bearing) * cos(latitude))
	# Separated radial bands leave room for both surfaces and a safe stellar arrival at any phase.
	var distance := lerpf(970.0, 1150.0, _sample(seed, salt + 2)) if planet else lerpf(1850.0, 2050.0, _sample(seed, salt + 2))
	var radius := lerpf(115.0, 145.0, _sample(seed, salt + 3)) if planet else lerpf(45.0, 69.0, _sample(seed, salt + 3))
	var mineral := floori(_sample(seed, salt + 4) * RESOURCES.size())
	return {
		"name": "%s I" % name if planet else "%s / астероид" % name,
		"kind": "planet" if planet else "asteroid", "center": focus + ray * distance,
		"radius": radius, "pad_offset": radius, "gate_offset": radius + (95.0 if planet else 74.0),
		"seed": int(_sample(seed, salt + 5) * 1000000.0), "surface_color": SURFACE_COLORS[mineral],
		"accent": MINERAL_COLORS[mineral], "resource": RESOURCES[mineral],
		"reserve": 96 + floori(_sample(seed, salt + 6) * 15.0) * 12,
		"drill_seconds": lerpf(7.0, 15.0, _sample(seed, salt + 7)),
		"orbital_elements": Vector3(lerpf(0.02, 0.06, _sample(seed, salt + 8)),
			360.0 * _sample(seed, salt + 9), lerpf(7.0, 22.0, _sample(seed, salt + 10)) * (1.0 if planet else -1.0)),
	}


static func _sample(seed: int, salt: int) -> float:
	# Integer mixing makes every field reproducible without runtime RNG state.
	var mixed := (seed ^ (salt * 374761393)) & 0x7fffffff
	mixed = ((mixed ^ (mixed >> 16)) * 73244475) & 0x7fffffff
	mixed = ((mixed ^ (mixed >> 16)) * 73244475) & 0x7fffffff
	return float(mixed ^ (mixed >> 16)) / 2147483648.0

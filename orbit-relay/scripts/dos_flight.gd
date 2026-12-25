extends RefCounted
## Physical destinations for the named FFE systems. The historical parent tree
## drives the scene. The flight scale adds separation for visible hulls, gates
## and landing corridors. Archive measurements remain in their original units.
const Frames := preload("res://scripts/dos_orbit_frames.gd")
const Profile := preload("res://scripts/dos_system_profile.gd")
const Index := preload("res://scripts/dos_flight_index.gd")
const Solar := preload("res://scripts/solar_system.gd")
const SPECIALTIES := ["mining", "industry", "food", "research", "transit", "recycling"]
const STATION_COLORS := [Color("#8ccade"), Color("#e6bc89"), Color("#8ae2ba")]
const GAS_COLORS := [Color("#7db5d3"), Color("#cf9471"), Color("#dfc59c"), Color("#c37c69")]
const ROCK_COLORS := [Color("#967968"), Color("#8c879c"), Color("#99b9c9")]
const DEPOSITS := ["ore", "crystal", "ice"]
const SOLAR_MOONS := {
	27: {"name": "Амальтея", "key": "amalthea", "kind": "moon", "parent": 8, "radius": 12.0,
		"radius_km": 83.5, "color": Color("#a56d55"), "a_km": 181400.0, "period_days": 0.498179,
		"e": 0.0032, "scene_a": 314.0, "phase": 56.0},
	41: {"name": "Гиперион", "key": "hyperion", "kind": "moon", "parent": 13, "radius": 15.0,
		"radius_km": 135.0, "color": Color("#beaa8a"), "resource": "ice", "a_km": 1481100.0,
		"period_days": 21.27661, "e": 0.123, "scene_a": 2820.0, "phase": 104.0},
}
# Circular station tracks lie across the line of approach (+Z). Earth stations
# share the same plane and speed at 120 degree intervals, beyond lunar traffic.
const SOLAR_ORBITS := {2: 164.0, 5: 433.0, 16: 84.0, 19: 390.0, 28: 92.0, 39: 145.0}


static func owners(first_site: int) -> Dictionary:
	var lookup := {}
	for system: int in Index.all_systems:
		var bank: Array = Index.all_systems[system]
		for old: int in bank[3].values():
			lookup[old] = system
		for i in range(bank[2]):
			lookup[first_site + int(bank[1]) + i] = system
	return lookup


static func build(system_id: int, base: Dictionary, first_site: int, original: Callable) -> Dictionary:
	var bank: Array = Index.all_systems[system_id]
	var profile := Profile.read(bank[0])
	var solar: bool = profile.name == "Sol"
	var rows: Array = profile.rows
	var targets: Dictionary = bank[3].duplicate()
	var sites := {}
	var children := {}
	var first := first_site + int(bank[1])
	var next := first
	var parent_indices := {}
	var primary := int(targets.find_key(base.star))
	var system := base.duplicate()
	for key in ["targets", "ports", "mines", "survey_sites", "atmospheric_sites"]:
		system[key] = Array(base.get(key, [])).duplicate()
	system["stars"] = Array(base.get("stars", [base.star])).duplicate()
	var giant := int(base.get("gas_giant", -1))
	system["gas_giants"] = Array(base.get("gas_giants", [giant] if giant >= 0 else [])).duplicate()
	var orbital: Array[int] = []
	var ground: Array[int] = []
	for row: Dictionary in rows:
		if row.kind == "barycenter":
			continue
		var number := int(row.index)
		var parent := int(row.parent)
		# First reconstruct the pre-0.159 coordinates for save migration.
		# Frames.build replaces this provisional tree before publication.
		if number != primary and (parent < 1 or rows[parent - 1].kind == "barycenter"):
			parent = primary
		parent_indices[number] = parent
		if not children.has(parent):
			children[parent] = []
		children[parent].append(number)
		var site: Dictionary
		if targets.has(number):
			site = original.call(targets[number]).duplicate()
			site.name = row.name
		else:
			targets[number] = next
			system.targets.append(next)
			if row.kind in ["orbital_port", "surface_port"]:
				site = {"name": row.name, "kind": "port"}
				if row.kind == "orbital_port":
					orbital.append(next)
				else:
					ground.append(next)
			else:
				site = _body(row, int(profile.id), solar, int(base.star))
				system.survey_sites.append(next)
				if site.kind == "star":
					system.stars.append(next)
				elif site.kind == "gas":
					system.gas_giants.append(next)
				else:
					system.mines.append(next)
			next += 1
		if site.has("atmosphere") and not targets[number] in system.atmospheric_sites:
			system.atmospheric_sites.append(targets[number])
		site["dos_index"] = number
		site["dos_type"] = row.type_code
		site["dos_gravity"] = row.gravity_word
		site["dos_parent"] = row.parent
		site["dos_name"] = row.name_en
		if row.kind == "star" and not solar:
			site["dos_temperature_k"] = int(row.temperature_c) + 273
			site["accent"] = _stellar_color(site.dos_temperature_k)
		sites[targets[number]] = site
	assert(next == first + int(bank[2]))
	# Allocate orbital bands from leaves to root. Each moon's whole system
	# fits between its neighbours, including any station on that moon.
	var radii := {}
	var spans := {}
	for number in range(rows.size(), 0, -1):
		if not targets.has(number):
			continue
		var host: Dictionary = sites[targets[number]]
		if host.kind == "port":
			continue
		var envelope := float(host.radius) + 115.0
		if targets[number] < first_site and host.kind == "star":
			# Outside all prior planets, companion approaches and the
			# limited-time tracked arc of incoming asteroids.
			envelope = 7800.0
		var local_orbit := float(SOLAR_ORBITS.get(number, 0.0)) if solar else float(host.radius) + 143.0
		for child: int in children.get(number, []):
			if rows[child - 1].kind == "orbital_port":
				envelope = maxf(envelope, float(local_orbit) + 115.0)
				radii[child] = local_orbit
		for child: int in children.get(number, []):
			if sites[targets[child]].kind == "port" or targets[child] < first_site:
				continue
			var width := float(spans.get(child, 260.0))
			radii[child] = envelope + 75.0 + width
			envelope = float(radii[child]) + width
		spans[number] = envelope
	for row: Dictionary in rows:
		var number := int(row.index)
		if not targets.has(number) or targets[number] < first_site:
			continue
		var id := int(targets[number])
		var site: Dictionary = sites[id]
		var parent := int(parent_indices[number])
		var host_id := int(targets[parent])
		var host: Dictionary = sites[host_id]
		if site.kind == "port":
			var group: Array[int] = []
			for sibling: int in children[parent]:
				if rows[sibling - 1].kind == row.kind:
					group.append(sibling)
			_port(site, host_id, host, group.find(number), group.size(), float(radii.get(number, 0.0)), int(profile.id))
		elif not solar:
			var distance := float(radii[number])
			var angle := fposmod(number * 2.39996323 + int(profile.id) % 360, TAU)
			var ray := Vector3.RIGHT.rotated(Vector3.UP, angle).rotated(Vector3.RIGHT, 0.075)
			site.center = Vector3(host.center) + ray * distance
			site.orbit_parent = host_id
			site.orbital_elements = Vector3(0.0, fposmod(angle * 180.0 / PI, 360.0), 5.0 + number % 14)
	if profile.barycenters > 0:
		system["dos_frames"] = Frames.build(rows, targets, sites, spans)
	for key: int in sites:
		sites[key].make_read_only()
	system.ports.append_array(orbital)
	system.ports.append_array(ground)
	if not system.gas_giants.is_empty():
		system.gas_giant = system.gas_giants[0]
	system["dos_system"] = profile.id
	system["dos_name"] = profile.name
	if not solar:
		system.name = profile.name
		system.accent = sites[base.star].accent
		system.description = "Система %s · звёзд %d · целей %d · портов %d. Состав и названия из архива DOS дополнены объектами кампании." % [
			profile.name, system.stars.size(), system.targets.size(), system.ports.size()]
	else:
		system.description = "Солнце, восемь планет, пять карликовых планет, 27 спутников и комета Галлея. Из архива DOS добавлены 8 станций и 10 наземных портов. " + Solar.SCALE_NOTICE
	for key in ["targets", "ports", "mines", "stars", "gas_giants", "survey_sites", "atmospheric_sites"]:
		system[key].make_read_only()
	system.make_read_only()
	return {"system": system, "sites": sites, "by_row": targets}


static func _stellar_color(temperature: int) -> Color:
	if temperature < 2500:
		return Color("#ff8b67")
	if temperature < 4300:
		return Color("#ffb079")
	if temperature < 5200:
		return Color("#ffd299")
	if temperature < 6500:
		return Color("#fff1cc")
	if temperature < 8500:
		return Color("#f0f3ff")
	return Color("#bbd6ff")


static func _body(row: Dictionary, packed: int, solar: bool, primary: int) -> Dictionary:
	if solar:
		var moon: Dictionary = SOLAR_MOONS[row.index]
		var site := Solar._site(moon, int(row.index) + 40, primary)
		var naif := 505 if row.index == 27 else 607
		site.identity = {"name": row.name, "official_name": row.name_en,
			"designations": PackedStringArray(["JPL %d" % naif, "NAIF %d" % naif]),
			"source": "NASA/JPL · Horizons", "source_url": Solar.HORIZONS}
		return site
	var code := int(row.type_code)
	var seed := (packed ^ (int(row.index) * 7919)) & 0x7fffffff
	var site := {"name": row.name, "kind": row.kind, "seed": seed, "center": Vector3.ZERO}
	if row.kind == "star":
		var radius := clampf(135.0 + 25.0 * log(1.0 + float(row.mass_solar)), 115.0, 204.0)
		site.merge({"radius": radius, "mu": clampf(8500.0 * float(row.mass_solar), 440.0, 16500.0),
			"star_clearance": radius + 32.0, "stellar_heat": 0.8 if code <= 20 else 1.12,
			"cool_star": code <= 20, "pad_offset": 310.0, "gate_offset": 470.0})
	elif code >= 13:
		var radius := 195.0 + (code - 13) * 32.0
		var color: Color = GAS_COLORS[code - 13]
		site.kind = "gas"
		site.merge({"radius": radius, "accent": color, "pad_offset": radius + 45.0, "gate_offset": radius + 160.0,
			"atmosphere": {"height": 82.0, "density": 1.4, "color": color}})
	else:
		var radius := (48.0 if row.kind == "moon" else 85.0) + code * 3.0
		var mineral := 2 if code == 2 else 1 if code in [5, 6, 12] else 0
		var color: Color = ROCK_COLORS[mineral]
		if code in [9, 10, 11]:
			color = Color("#477da4")
		site.merge({"radius": radius, "pad_offset": radius, "gate_offset": radius + 95.0,
			"surface_color": color, "accent": color.lightened(0.2), "resource": DEPOSITS[mineral],
			"reserve": 180 + seed % 120, "drill_seconds": 9.0 + seed % 5})
		if code == 4 or code >= 6:
			var density := 0.18 if code == 4 else (1.7 if code == 12 else 1.0)
			site.atmosphere = {"height": 12.0 if code == 4 else 24.0, "density": density, "color": color.lightened(0.45)}
	return site


static func _port(site: Dictionary, host_id: int, host: Dictionary, index: int, count: int, radius: float, packed: int) -> void:
	var surface: bool = site.dos_type == 35
	var phase := TAU * float(index) / float(count) + float(host.dos_index) * 0.61
	var role := (packed + int(site.dos_index)) % SPECIALTIES.size()
	site.merge({"specialty": SPECIALTIES[role], "accent": STATION_COLORS[int(site.dos_type) % 3],
		"dos_sibling": index, "dos_siblings": count, "angle": phase, "spin": 0.0 if surface else 0.14,
		"radius": 12.0 if surface else 32.0, "pad_offset": 0.0 if surface else 8.0,
		"gate_offset": 66.0 if surface else 70.0})
	if surface:
		var direction := Vector3.RIGHT.rotated(Vector3.UP, phase).rotated(Vector3.FORWARD, 0.46)
		site.merge({"ground_body": host_id, "ground_direction": direction, "port_class": "surface_pad",
			"center": Vector3(host.center) + direction * float(host.radius)})
	else:
		var mu := (0.00010 if host.kind == "moon" else 0.00022) * pow(float(host.radius), 3.0)
		site.orbit_parent = host_id
		site.center = Vector3(host.center) + Vector3(cos(phase), sin(phase), 0.0) * radius
		site.astronomical_orbit = {"semimajor": radius, "eccentricity": 0.0, "inclination": 90.0,
			"ascending_node": 0.0, "argument_of_periapsis": 0.0, "mean_anomaly": rad_to_deg(phase),
			"period": TAU * sqrt(radius * radius * radius / mu)}

extends RefCounted
## Once all six cities are built, one survey ship visits the nearest unoccupied
## systems from the DOS body catalogue. Flight times and the itinerary depend
## only on the chart. The construction assessment uses current deposits.
const C := preload("res://scripts/sector_catalog.gd")
const Civ := preload("res://scripts/thargoid_civilization.gd")
const CRUISE_LY := 2.5
const SCANS_PER_SHIFT := 5
# One starter outpost and its transport, including smelting and fleet supplies.
const REQUIRED := {"ore": (Civ.COSTS[0][0] + 2) * 2, "ice": Civ.COSTS[0][1] + 1, "crystal": Civ.COSTS[0][2]}

static var _routes := {}


static func _itinerary(legacy: bool) -> Array[Dictionary]:
	if _routes.has(legacy):
		return _routes[legacy]
	var routes: Array[Dictionary] = []
	for system: int in C.DosFlight.Index.SYSTEMS:
		var origin := -1
		var distance := INF
		for base: int in C.THARGOID_SYSTEMS:
			var leg := C.jump_distance(base, system, legacy)
			if leg <= C.GENERATED_SCAN_RANGE and leg < distance:
				origin = base
				distance = leg
		if origin < 0 or not C.ports_for(system).is_empty():
			continue
		var bodies: Array[int] = []
		for site: int in C.mines_for(system):
			var body := C.site(site)
			if body.has("dos_index") and body.kind in ["planet", "moon"]:
				bodies.append(site)
		if bodies.is_empty():
			continue
		var travel := ceili(distance / CRUISE_LY)
		var survey := ceili(float(bodies.size()) / SCANS_PER_SHIFT)
		routes.append({"origin": origin, "system": system, "distance": distance, "bodies": bodies,
			"travel": travel, "survey": survey, "duration": travel * 2 + survey})
	routes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.system < b.system if a.distance == b.distance else a.distance < b.distance)
	_routes[legacy] = routes
	return routes


static func _assessment(sim: RefCounted, route: Dictionary) -> Dictionary:
	var deposits := {}
	for site: int in route.bodies:
		var body := C.site(site)
		var good: String = body.resource
		if not REQUIRED.has(good) or (good == "ore" and body.kind != "planet"):
			continue
		if sim._rig_fleet.active_at(site) or (sim.mining.phase != 0 and sim.mining.site_id == site):
			continue
		var units: int = sim.mining.reserve_at(site)
		if units < Civ.RESERVE + REQUIRED[good]:
			continue
		if not deposits.has(good) or units > deposits[good].units:
			deposits[good] = {"site": site, "units": units, "name": body.name}
	var missing: Array[String] = []
	for good: String in REQUIRED:
		if not deposits.has(good):
			missing.append(C.resource_name(good).to_lower())
	var target := int(deposits.ore.site) if missing.is_empty() else -1
	var known: bool = sim.system_known(route.system)
	var local: bool = route.system == sim.system_id
	var available: bool = target >= 0 and not sim._escape.active and not sim._departure_requested \
			and sim.jump_seconds_left <= 0.0 and sim.landed_site != target
	return {"system": route.system, "name": C.system(route.system).name,
		"sector": C.sector_coordinates(route.system, sim.legacy_galaxy()), "site": target,
		"deposits": deposits, "missing": missing, "known": known, "local": local, "available": available}


static func status(sim: RefCounted) -> Dictionary:
	var civ: Civ = sim.thargoids
	var reports: Array[Dictionary] = []
	var state := {"cities": civ.levels.count(Civ.MAX_LEVEL), "total": 0, "reports": reports,
		"phase": "building", "progress": 0, "remaining": 0.0}
	if civ._completed_at < 0:
		return state
	var elapsed := civ._clock - civ._completed_at
	var routes := _itinerary(sim.legacy_galaxy())
	state.total = routes.size()
	for route: Dictionary in routes:
		if elapsed >= route.duration:
			reports.append(_assessment(sim, route))
			elapsed -= route.duration
			continue
		state.phase = "outbound" if elapsed < route.travel else "survey" if elapsed < route.travel + route.survey else "return"
		state["origin"] = C.system(route.origin).name
		state["name"] = C.system(route.system).name
		state["distance"] = route.distance
		state.progress = floori(100.0 * elapsed / route.duration)
		state.remaining = (route.duration - elapsed) * Civ.SHIFT - fposmod(sim.orbit_time, Civ.SHIFT)
		return state
	state.phase = "done"
	state.progress = 100
	return state


static func act(sim: RefCounted, action: String, site: int) -> bool:
	# A tapped offer may have become stale after a drill changed the best site.
	for report: Dictionary in status(sim).reports:
		if not report.available or site != report.site:
			continue
		if action == "survey_signal":
			if report.known or not sim.cartography.mark_discovered(report.system, sim.orbit_time):
				return false
			sim._announce("thargoid_signal", "Система %s нанесена на карту. Цель разведки — %s." % [report.name, C.site(site).name])
			return true
		if action != "survey_route" or not report.known:
			return false
		if report.local:
			if not sim.select_target(site):
				return false
			sim._announce("thargoid_course", "Выбрана планета %s." % C.site(site).name)
			return true
		if not sim.plan_route(report.system):
			sim._announce("thargoid_range", "Нет пути по известным звёздам. Используйте дальний поиск и радиоскан.")
			return false
		return true
	return false

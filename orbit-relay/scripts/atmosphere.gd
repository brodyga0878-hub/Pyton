extends RefCounted
## Density, drag and heating in the reference frame of an atmospheric body.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Orbit = preload("res://scripts/orbit_ephemeris.gd")
const Terrain = preload("res://scripts/surface_terrain.gd")
const Families = preload("res://scripts/atmosphere_families.gd")

const SAFE_ENTRY_SPEED := 38.0
const NEAR_MARGIN := 90.0
const DRAG_COEFFICIENT := 0.004
const HEAT_REFERENCE_SPEED := 44.0
const HEAT_SCALE := 85.0
const MAX_HEAT_TARGET := 210.0
const HEAT_SAFE_TARGET := 65.0
const GAS_ROTATION := 0.005
# Gameplay heat-transfer classes, not measured atmospheric compositions or SI
# temperatures. Old authored and procedural profiles retain factor 1 exactly.
const THERMAL_CLASSES := {
	"venus": {"id": "dense_terrestrial", "heat_factor": 1.35, "differentiated": true},
	"earth": {"id": "temperate_terrestrial", "heat_factor": 1.0, "differentiated": true},
	"mars": {"id": "thin_terrestrial", "heat_factor": 0.72, "differentiated": true},
	"titan": {"id": "cold_satellite", "heat_factor": 0.85, "differentiated": true},
	"jupiter": {"id": "hydrogen_giant", "heat_factor": 1.2, "differentiated": true},
	"saturn": {"id": "hydrogen_giant", "heat_factor": 1.2, "differentiated": true},
	"uranus": {"id": "ice_giant", "heat_factor": 0.95, "differentiated": true},
	"neptune": {"id": "ice_giant", "heat_factor": 0.95, "differentiated": true},
}
const LEGACY_THERMAL := {"id": "legacy", "heat_factor": 1.0, "differentiated": false}
const STREAMED_GIANT_THERMAL := {"id": "streamed_hydrogen_giant", "heat_factor": 1.2, "differentiated": true}
const VACUUM_THERMAL := {"id": "vacuum", "heat_factor": 0.0, "differentiated": false}
const PROFILES := {
	Catalog.GAS_GIANT_ID: {"height": 100.0, "density": 1.75, "color": Color("#edb37e")},
	Catalog.TERRACE_ID: {"height": 46.0, "density": 1.0, "color": Color("#87bdff")},
	Catalog.HEATHER_PLANET: {"height": 38.0, "density": 1.18, "color": Color("#d9b77e")},
	Catalog.LIMIT_PLANET: {"height": 41.0, "density": 0.82, "color": Color("#9bcadf")},
}

static var _system_sites: Dictionary[int, int] = _build_system_sites()


static func profile(site: int) -> Dictionary:
	if PROFILES.has(site):
		return PROFILES[site]
	var family := Families.profile_for_site(site, Catalog.FIRST_STREAMED_RED_FAMILY_SITE)
	if not family.is_empty():
		return family
	return Catalog.site(site).get("atmosphere", {})


static func _density_from_layer(layer: Dictionary, altitude: float) -> float:
	if layer.is_empty() or not is_finite(altitude):
		return 0.0
	var depth := _depth(altitude, float(layer.height))
	var power := float(layer.get("density_power", 2.0))
	# Keep the exact old multiplication for every preexisting profile.
	return float(layer.density) * depth * depth if power == 2.0 else float(layer.density) * pow(depth, power)


static func density_at_altitude(site: int, nominal_altitude: float) -> float:
	return _density_from_layer(profile(site), nominal_altitude)


static func sample(sim: RefCounted, point: Vector3, velocity: Vector3) -> Dictionary:
	var site := _site_for_point(sim.system_id, point, 0.0, sim)
	if site < 0 or not point.is_finite() or not velocity.is_finite():
		return {
			"site": -1, "inside": false, "near": false, "density": 0.0, "altitude": -1.0,
			"relative_speed": 0.0, "vertical_speed": 0.0, "drift": Vector3.ZERO,
			"height": 0.0, "depth": 0.0, "color": Color.TRANSPARENT,
		}

	var center: Vector3 = sim.target_position(site)
	var radial := point - center
	var drift := air_drift(site, radial, sim.target_velocity(site))
	var relative := velocity - drift
	var layer := profile(site)
	var height: float = layer.height
	var altitude := radial.length() - float(Catalog.site(site).radius)
	var depth := _depth(altitude, height)
	return {
		"site": site, "inside": depth > 0.0, "near": altitude <= height + NEAR_MARGIN,
		"density": _density_from_layer(layer, altitude), "altitude": altitude,
		"relative_speed": relative.length(), "vertical_speed": radial.normalized().dot(relative),
		"drift": drift, "height": height, "depth": depth, "color": layer.color,
	}


static func drag(velocity: Vector3, drift: Vector3, density: float, delta: float) -> Vector3:
	if density <= 0.0 or delta <= 0.0 or not is_finite(density) or not is_finite(delta) \
			or not velocity.is_finite() or not drift.is_finite():
		return velocity
	var relative := velocity - drift
	# This is the exact quadratic-drag solution for constant density over a step.
	var divisor := 1.0 + DRAG_COEFFICIENT * density * relative.length() * delta
	return drift + relative / divisor


static func drag_at_epoch(system: int, point: Vector3, velocity: Vector3, epoch: float, delta: float) -> Vector3:
	if not point.is_finite() or not is_finite(epoch):
		return velocity
	var site := _site_for_point(system, point, epoch)
	if site < 0:
		return velocity
	var state := Orbit.sample(site, epoch)
	var radial := point - Vector3(state.position)
	var altitude := radial.length() - float(Catalog.site(site).radius)
	var layer := profile(site)
	return drag(velocity, air_drift(site, radial, state.velocity), _density_from_layer(layer, altitude), delta)


static func forecast_step_limit(system: int, point: Vector3, velocity: Vector3, epoch: float, maximum: float) -> float:
	if not point.is_finite() or not velocity.is_finite() or not is_finite(epoch) \
			or not is_finite(maximum) or maximum <= 0.0:
		return 0.0
	var limit := maximum
	for site: int in source_sites(system):
		var layer := profile(site)
		# Existing trajectories keep their exact integration policy. The new
		# nonuniform climates resolve at least 32 samples per shell crossing.
		if not layer.has("density_power"):
			continue
		var state := Orbit.sample(site, epoch)
		var radial := point - Vector3(state.position)
		var speed := velocity.distance_to(air_drift(site, radial, state.velocity))
		var height := float(layer.height)
		var boundary := float(Catalog.site(site).radius) + height
		# Include the relative travel during the proposed step: refinement must
		# begin before an outside segment enters the moving atmospheric shell.
		var boundary_speed := maxf(speed, velocity.distance_to(state.velocity))
		if radial.length() > boundary + boundary_speed * maximum:
			continue
		limit = minf(limit, maxf(1.0 / 240.0, height / (32.0 * maxf(speed, 0.001))))
	return limit


static func air_drift(site: int, radial: Vector3, orbital: Vector3) -> Vector3:
	# Solid bodies entrain the air above the rotating surface. Giant cloud belts
	# use a slower planetary rotation because there is no solid reference pad.
	var rotation := Vector3.UP.cross(radial) * GAS_ROTATION if Catalog.is_gas_giant(site) else Terrain.spin_velocity(site, radial)
	return orbital + rotation


static func thermal_profile(site: int) -> Dictionary:
	var layer := profile(site)
	if layer.is_empty():
		return VACUUM_THERMAL
	if layer.has("heat_factor"):
		return layer
	if Catalog.is_streamed_gas_giant(site):
		return STREAMED_GIANT_THERMAL
	var body := str(Catalog.site(site).get("astronomical_body", ""))
	return THERMAL_CLASSES.get(body, LEGACY_THERMAL)


static func heat_target(relative_speed: float, density: float, site := -1) -> float:
	if relative_speed <= 0.0 or density <= 0.0 or not is_finite(relative_speed) or not is_finite(density):
		return 0.0
	var ratio := relative_speed / HEAT_REFERENCE_SPEED
	var factor := float(thermal_profile(site).heat_factor) if site >= 0 else 1.0
	if factor <= 0.0:
		return 0.0
	return minf(MAX_HEAT_TARGET, HEAT_SCALE * density * ratio * ratio * ratio * factor)


static func safe_entry_speed(site: int, shield_factor := 1.0, density := -1.0) -> float:
	var layer := profile(site)
	if layer.is_empty() or not is_finite(shield_factor) or shield_factor <= 0.0 or not is_finite(density):
		return 0.0
	var thermal := thermal_profile(site)
	if not thermal.differentiated:
		return SAFE_ENTRY_SPEED
	var local_density := float(layer.density) if density == -1.0 else density
	if local_density < 0.0:
		return 0.0
	if local_density == 0.0 or MAX_HEAT_TARGET * shield_factor <= HEAT_SAFE_TARGET:
		return SAFE_ENTRY_SPEED
	var divisor := HEAT_SCALE * local_density * float(thermal.heat_factor) * shield_factor
	return minf(SAFE_ENTRY_SPEED, HEAT_REFERENCE_SPEED * pow(HEAT_SAFE_TARGET / divisor, 1.0 / 3.0))


static func entry_band(site: int, relative_speed: float, shield_factor := 1.0) -> Dictionary:
	# This solves only the equilibrium-heat envelope above the NOMINAL sphere.
	# It is not terrain clearance, a landing permit or a guarantee for a hot hull.
	var unavailable := {"available": false, "minimum_altitude": 0.0, "maximum_altitude": 0.0, "heat_limit": HEAT_SAFE_TARGET}
	var layer := profile(site)
	if layer.is_empty() or not is_finite(relative_speed) or relative_speed < 0.0 \
			or not is_finite(shield_factor) or shield_factor <= 0.0:
		return unavailable
	var height := float(layer.get("height", 0.0))
	var density := float(layer.get("density", 0.0))
	if not is_finite(height) or height <= 0.0 or not is_finite(density) or density <= 0.0:
		return unavailable
	var depth := 1.0
	if relative_speed > 0.0 and MAX_HEAT_TARGET * shield_factor > HEAT_SAFE_TARGET:
		var ratio := relative_speed / HEAT_REFERENCE_SPEED
		var surface_heat := HEAT_SCALE * density * ratio * ratio * ratio * float(thermal_profile(site).heat_factor) * shield_factor
		if surface_heat > HEAT_SAFE_TARGET:
			var power := float(layer.get("density_power", 2.0))
			depth = sqrt(HEAT_SAFE_TARGET / surface_heat) if power == 2.0 else pow(HEAT_SAFE_TARGET / surface_heat, 1.0 / power)
	return {"available": true, "minimum_altitude": height * (1.0 - depth), "maximum_altitude": height,
		"heat_limit": HEAT_SAFE_TARGET, "reference": "nominal_radius", "policy": "equilibrium_heat_only"}


static func entry_guidance(site: int, relative_speed: float, nominal_altitude: float, vertical_speed: float,
		current_heat: float, shield_factor := 1.0) -> Dictionary:
	var result := {"available": false, "action": "unavailable", "hint": "", "in_corridor": false,
		"reference": "nominal_radius", "shield_recommended": false, "projected_heat": current_heat}
	if profile(site).is_empty():
		result.action = "vacuum"
		return result
	for value: float in [relative_speed, nominal_altitude, vertical_speed, current_heat, shield_factor]:
		if not is_finite(value):
			return result
	if relative_speed < 0.0 or current_heat < 0.0 or current_heat > 100.0 or shield_factor <= 0.0:
		return result
	var band := entry_band(site, relative_speed, shield_factor)
	if not band.available:
		return result
	var layer := profile(site)
	var height := float(layer.height)
	var future_altitude := maxf(0.0, nominal_altitude + minf(vertical_speed, 0.0) * 5.0)
	# Five-second constant worst-depth estimate, including retained hull heat.
	# This advisory deliberately shares Flight's heating/cooling response rates.
	var target := heat_target(relative_speed, _density_from_layer(layer, future_altitude), site) * shield_factor
	var response := 0.90 if target > current_heat else 0.30
	var projected := lerpf(current_heat, target, 1.0 - exp(-response * 5.0))
	var shielded_band := entry_band(site, relative_speed, 0.52)
	var needs_shield := shield_factor >= 1.0 and nominal_altitude < float(band.minimum_altitude) \
		and nominal_altitude >= float(shielded_band.minimum_altitude)
	var boundary_eta := (nominal_altitude - float(band.minimum_altitude)) / -vertical_speed if vertical_speed < -0.001 else INF
	var descending_out := boundary_eta >= 0.0 and boundary_eta < 5.0
	var thermal_safe := nominal_altitude >= float(band.minimum_altitude) and current_heat < HEAT_SAFE_TARGET \
		and projected <= HEAT_SAFE_TARGET and not descending_out
	result.merge({"available": true, "band": band, "thermal_class": thermal_profile(site).id,
		"safe_speed": safe_entry_speed(site, shield_factor), "projected_heat": projected,
		"projection_seconds": 5.0, "shielded": shield_factor < 1.0, "shield_recommended": needs_shield,
		"in_corridor": thermal_safe and nominal_altitude <= height, "boundary_seconds": boundary_eta,
		"shielded_minimum_altitude": shielded_band.minimum_altitude,
		"policy": "thermal_advisory_not_terrain_clearance"}, true)
	if current_heat >= HEAT_SAFE_TARGET:
		result.action = "cool"
		result.hint = "Корпус горячий: выйдите выше плотного слоя и дождитесь охлаждения."
	elif nominal_altitude < 0.0 or descending_out:
		result.action = "climb"
		result.hint = "Прекратите снижение: скоро выйдете из теплового коридора."
	elif not thermal_safe:
		result.action = "slow"
		result.hint = "Снизьте скорость до %d м/с или поднимитесь выше %.1f м от условного радиуса." % [roundi(result.safe_speed), band.minimum_altitude]
	else:
		result.action = "hold"
		result.hint = "Тепловой коридор соблюдён. Контролируйте рельеф и вертикальную скорость." if nominal_altitude <= height \
			else "Перед входом проверьте скорость и температуру корпуса."
	if needs_shield:
		result.hint += " Установка теплозащиты в порту расширит коридор."
	if layer.has("label"):
		result.hint = str(layer.label) + " атмосфера. " + str(result.hint)
	return result


static func _depth(altitude: float, height: float) -> float:
	return clampf((height - altitude) / height, 0.0, 1.0)


static func _site_for_system(system: int) -> int:
	if Catalog.is_extended_system(system):
		return Catalog.gas_giant_for(system)
	return _system_sites.get(system, -1)


static func _site_for_point(system: int, point: Vector3, epoch: float, sim: RefCounted = null) -> int:
	var sources := source_sites(system)
	if sources.size() == 1:
		return sources[0]
	if not point.is_finite():
		return -1
	# A multi-planet system has no single global atmosphere. Compare shell
	# heights at the queried position, including the forecast's moving epoch.
	var nearest := -1
	var nearest_height := INF
	for site: int in sources:
		var layer := profile(site)
		var height := float(layer.get("height", 0.0))
		if height <= 0.0:
			continue
		var center: Vector3 = sim.target_position(site) if sim != null else Orbit.sample(site, epoch).position
		var normalized_height := (point.distance_to(center) - float(Catalog.site(site).radius)) / height
		if normalized_height < nearest_height:
			nearest = site
			nearest_height = normalized_height
	return nearest


static func source_sites(system: int) -> Array[int]:
	var sources: Array[int] = []
	if system == Catalog.SOLAR_SYSTEM:
		sources.assign(Catalog.system(system).get("atmospheric_sites", []))
		return sources
	var original := _site_for_system(system)
	if original >= 0:
		sources.append(original)
	if Catalog.is_extended_system(system):
		var planet := int(Catalog.system(system).get("companion_planet", -1))
		if not Families.profile_for_site(planet, Catalog.FIRST_STREAMED_RED_FAMILY_SITE).is_empty():
			sources.append(planet)
	return sources


static func _build_system_sites() -> Dictionary[int, int]:
	var sites: Dictionary[int, int] = {}
	for system in range(Catalog.SYSTEM_COUNT):
		var giant := Catalog.gas_giant_for(system)
		if giant >= 0:
			sites[system] = giant
	for site: int in PROFILES:
		sites[Catalog.system_of_site(site)] = site
	return sites

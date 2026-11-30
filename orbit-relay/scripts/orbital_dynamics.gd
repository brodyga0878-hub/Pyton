extends RefCounted
## Gravity acting on the ship in the current system's inertial frame.

const Catalog = preload("res://scripts/sector_catalog.gd")
const Orbit = preload("res://scripts/orbit_ephemeris.gd")

const GAS_FULL_GRAVITY_RADII := 2.4
const GAS_FIELD_RADII := 3.0
const MIN_SOURCE_RADIUS := 0.001
const MAX_CACHED_SYSTEMS := 8
const MIN_COAST_STEP := 1.0 / 240.0
const TRANSITION_COAST_STEP := 1.0 / 16.0
const LOCAL_ACCELERATION_QUANTUM := 0.000001
const LOCAL_COAST_STEP := 1.0 / 16.0


class Attractor:
	var site: int
	var radius: float
	var mu: float
	var localized: bool
	var smooth_curvature: bool

	func _init(site_id: int, source_radius: float, gravity: float, local_field := false, c2_field := false) -> void:
		site = site_id
		radius = source_radius
		mu = gravity
		localized = local_field
		smooth_curvature = c2_field


# Local flight and trajectory prediction share the sources for the system they sample.
static var _attractors: Dictionary[int, Array] = {}


static func gravity_parameter(site_id: int) -> float:
	return Orbit.body_gravity_parameter(site_id)


static func acceleration(sim: RefCounted, point: Vector3) -> Vector3:
	var system: int = sim.system_id
	if not Catalog.is_system_id(system):
		return Vector3.ZERO
	var total := Vector3.ZERO
	for source: Attractor in _sources_for(system):
		total += _source_acceleration(source, point, sim.target_position(source.site))
	return total


static func acceleration_at_epoch(system: int, point: Vector3, epoch: float, local := false) -> Vector3:
	if not Catalog.is_system_id(system):
		return Vector3.ZERO
	var total := Vector3.ZERO
	var strongest := Vector3.ZERO
	var strength := 0.0
	for source: Attractor in _sources_for(system):
		var center: Vector3 = Orbit.sample(source.site, epoch).position
		var pull := _source_acceleration(source, point, center)
		if local:
			var score := pull.length_squared()
			if score > strength:
				strongest = pull
				strength = score
		else:
			total += pull
	if local:
		return strongest.snapped(Vector3.ONE * LOCAL_ACCELERATION_QUANTUM)
	return total


static func _source_acceleration(source: Attractor, point: Vector3, center: Vector3) -> Vector3:
	var weight := 1.0
	if source.localized:
		# Retain the local well without perturbing legacy trajectories elsewhere.
		var relative_radius := point.distance_to(center) / source.radius
		if relative_radius >= GAS_FIELD_RADII:
			return Vector3.ZERO
		weight = field_weight(relative_radius, source.smooth_curvature)
	return point_acceleration(point, center, source.mu * weight, source.radius)


static func field_weight(relative_radius: float, smooth_curvature := false) -> float:
	if not smooth_curvature:
		return 1.0 - smoothstep(GAS_FULL_GRAVITY_RADII, GAS_FIELD_RADII, relative_radius)
	var t := clampf((relative_radius - GAS_FULL_GRAVITY_RADII) / (GAS_FIELD_RADII - GAS_FULL_GRAVITY_RADII), 0.0, 1.0)
	# New streamed giants join the old full well and zero field with continuous
	# first AND second derivatives. Old authored wells keep their exact taper.
	return 1.0 - t * t * t * (10.0 + t * (-15.0 + 6.0 * t))


static func coast_step_limit(system: int, point: Vector3, velocity: Vector3, epoch: float, maximum := 0.25) -> float:
	if not Catalog.is_system_id(system) or not point.is_finite() or not velocity.is_finite() \
			or not is_finite(epoch) or not is_finite(maximum) or maximum <= 0.0:
		return 0.0
	var limit := maximum
	for source: Attractor in _sources_for(system):
		if not source.localized:
			continue
		var state := Orbit.sample(source.site, epoch)
		var distance := point.distance_to(state.position)
		var speed := velocity.distance_to(state.velocity)
		# Include motion during the proposed step, so a fast pass cannot jump
		# straight over a moving transition shell before refinement starts.
		if distance > source.radius * GAS_FIELD_RADII + speed * maximum:
			continue
		var width := source.radius * (GAS_FIELD_RADII - GAS_FULL_GRAVITY_RADII)
		var crossing := width / (32.0 * maxf(speed, 0.001))
		limit = minf(limit, maxf(MIN_COAST_STEP, minf(TRANSITION_COAST_STEP, crossing)))
	return limit


static func point_acceleration(point: Vector3, center: Vector3, mu: float, min_radius: float) -> Vector3:
	var offset := center - point
	var radius := maxf(min_radius, MIN_SOURCE_RADIUS)
	# Outside the source the field is inverse square. Inside, the uniform-density
	# sphere solution stays finite and joins the exterior at the surface.
	var sampling_radius_squared := maxf(offset.length_squared(), radius * radius)
	return offset * (mu / (sampling_radius_squared * sqrt(sampling_radius_squared)))


static func _sources_for(system_id: int) -> Array[Attractor]:
	if _attractors.has(system_id):
		return _attractors[system_id]
	if _attractors.size() >= MAX_CACHED_SYSTEMS:
		_attractors.erase(_attractors.keys()[0])
	var sources: Array[Attractor] = []
	for star_id: int in Catalog.stars_for(system_id):
		sources.append(Attractor.new(star_id, Catalog.stellar_clearance(star_id), gravity_parameter(star_id)))
	for site_id: int in Catalog.targets_for(system_id):
		if Catalog.is_star(site_id):
			continue
		var mu := gravity_parameter(site_id)
		if mu > 0.0:
			sources.append(Attractor.new(site_id, Catalog.site(site_id).radius, mu, Catalog.is_gas_giant(site_id), Catalog.is_streamed_gas_giant(site_id)))
	_attractors[system_id] = sources
	return sources

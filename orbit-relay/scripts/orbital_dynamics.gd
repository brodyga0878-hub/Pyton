extends RefCounted
## Gravity acting on the ship in the current system's inertial frame.

const DosCoast := preload("res://scripts/ffe_systems/dos_coast.gd")
const DosForce := preload("res://scripts/ffe_systems/dos_force.gd")
const Catalog = preload("res://scripts/sector_catalog.gd")
const Orbit = preload("res://scripts/orbit_ephemeris.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")

const GAS_FULL_GRAVITY_RADII := 2.4
const GAS_FIELD_RADII := 3.0
const MIN_SOURCE_RADIUS := 0.001
const MAX_CACHED_SYSTEMS := 8
const MIN_COAST_STEP := 1.0 / 240.0
const TRANSITION_COAST_STEP := 1.0 / 16.0
const LOCAL_ACCELERATION_QUANTUM := 0.000001
const LOCAL_COAST_STEP := DosCoast.STEP


class Attractor:
	var site: int
	var radius: float
	var mu: float
	var localized: bool
	var smooth_curvature: bool
	var dos_force: DosForce
	var native_force: DosForce
	var dos_index := 0
	var mass_exponent := 0
	var parent := -1
	var fixed_center := Vector3.ZERO
	var frame_mu := 0.0
	var frame := {}
	var hill_factor := 0.0
	var depth := 0

	func _init(site_id: int, source_radius: float, gravity: float, local_field := false, c2_field := false) -> void:
		site = site_id
		radius = source_radius
		mu = gravity
		localized = local_field
		smooth_curvature = c2_field


class LocalField:
	var body := -1
	var force: DosForce
	var radius := INF
	var acceleration := Vector3.ZERO


# Local flight and trajectory prediction share the sources for the system they sample.
static var _attractors: Dictionary[int, Array] = {}


static func gravity_parameter(site_id: int) -> float:
	return Orbit.body_gravity_parameter(site_id)


static func acceleration(sim: RefCounted, point: Vector3, local := false) -> Vector3:
	var system: int = sim.system_id
	if not Catalog.is_system_id(system) or not point.is_finite():
		return Vector3.ZERO
	var sources := _sources_for(system)
	if local:
		var centers := PackedVector3Array()
		centers.resize(sources.size())
		for index in range(sources.size()):
			centers[index] = sim.target_position(sources[index].site)
		return _field_at(sources, point, centers, sim.orbit_time).acceleration
	var total := Vector3.ZERO
	for source: Attractor in sources:
		total += _source_acceleration(source, point, sim.target_position(source.site))
	return total


static func acceleration_at_epoch(system: int, point: Vector3, epoch: float, local := false) -> Vector3:
	if local:
		return local_field(system, point, epoch).acceleration
	if not Catalog.is_system_id(system):
		return Vector3.ZERO
	var total := Vector3.ZERO
	for source: Attractor in _sources_for(system):
		var center: Vector3 = Orbit.sample(source.site, epoch).position
		total += _source_acceleration(source, point, center)
	return total


static func local_field(system: int, point: Vector3, epoch: float,
		known_centers := PackedVector3Array(), slots := PackedInt32Array(), coast: DosCoast = null) -> LocalField:
	if not Catalog.is_system_id(system) or not point.is_finite() or not is_finite(epoch):
		return LocalField.new()
	var sources := _sources_for(system)
	var centers := PackedVector3Array()
	centers.resize(sources.size())
	for index in range(sources.size()):
		# The trajectory integrator already sampled the moving obstacles.
		var slot := slots[index] if index < slots.size() else -1
		centers[index] = (known_centers[slot] if slot >= 0 and slot < known_centers.size()
			else Orbit.sample(sources[index].site, epoch).position)
	return _field_at(sources, point, centers, epoch, coast)


static func _field_at(sources: Array[Attractor], point: Vector3, centers: PackedVector3Array, epoch: float,
		coast: DosCoast = null) -> LocalField:
	var field := LocalField.new()
	var chosen := -1
	var best := INF
	for index in range(sources.size()):
		var source := sources[index]
		if source.mu <= 0.0 or (chosen >= 0 and source.depth < sources[chosen].depth):
			continue
		var distance_sq := point.distance_squared_to(centers[index])
		var boundary := INF
		var score := distance_sq / source.mu
		if source.hill_factor > 0.0:
			# Instantaneous Hill sphere in the body's own parent frame. A moon
			# inside a larger planet's sphere wins even if its pull is weaker.
			var parent := centers[source.parent] if source.parent >= 0 else source.fixed_center
			if not source.frame.is_empty():
				parent = Orbit.frame_sample(source.frame, epoch).position
			boundary = centers[index].distance_to(parent) * source.hill_factor
			if not source.frame.is_empty():
				# A compressed orbit must still include the physical hull.
				boundary = minf(float(Catalog.site(source.site).dos_band),
					maxf(boundary, source.radius + 35.0))
			if source.localized:
				boundary = minf(boundary, source.radius * GAS_FIELD_RADII)
			if boundary <= 0.0 or distance_sq >= boundary * boundary:
				continue
			score = distance_sq / (boundary * boundary)
		# In an overlap prefer the deeper hierarchy, then the smaller
		# fractional radius. Unparented binary stars compete by direct pull.
		if chosen < 0 or source.depth > sources[chosen].depth or score < best:
			chosen = index
			best = score
			field.radius = boundary
	if chosen < 0:
		return field
	if coast != null and sources[chosen].native_force != null:
		# A solid surface remains attached to its physical contact frame,
		# even on small low-mass rocks in compressed planetary systems.
		var clearance := sources[chosen].radius * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
		if point.distance_to(centers[chosen]) > clearance:
			chosen = coast.choose(sources, centers, point, chosen, GAS_FIELD_RADII)
		var primary := sources[chosen]
		var distance := point.distance_to(centers[chosen])
		# F606 has no spherical switch radius. Respect the existing soft
		# interior and tapered fields of gas giants and distant binaries.
		field.radius = INF
		var tapered := primary.localized and distance > primary.radius * GAS_FULL_GRAVITY_RADII
		if primary.depth == 0 and not primary.frame.is_empty():
			tapered = tapered or distance > 0.35 * float(primary.frame.separation)
		if distance >= primary.radius and not tapered:
			field.force = primary.native_force
	field.body = sources[chosen].site
	var relative := (field.force.acceleration(point - centers[chosen], false) if field.force != null
		else _source_acceleration(sources[chosen], point, centers[chosen], true))
	field.acceleration = relative.snapped(Vector3.ONE * LOCAL_ACCELERATION_QUANTUM)
	# The ship is integrated in system coordinates. Restore the acceleration
	# of the selected translating origin and its ancestors exactly once.
	# A binary's unbounded stellar fallback must not impart a constant
	# barycentric acceleration to ships arbitrarily far from both stars.
	while chosen >= 0:
		var source := sources[chosen]
		if source.depth == 0 and source.frame.is_empty():
			break
		if source.frame_mu > 0.0:
			var parent := centers[source.parent] if source.parent >= 0 else source.fixed_center
			var weight := 1.0
			if not source.frame.is_empty():
				var state := Orbit.frame_sample(source.frame, epoch)
				parent = state.position
				field.acceleration += state.acceleration
				if source.depth == 0:
					# The main binary is also the fallback in interstellar space.
					# Suppress its frame acceleration away from either star.
					var distance := centers[chosen].distance_to(point) / float(source.frame.separation)
					weight = 1.0 - smoothstep(0.35, 0.65, distance)
			field.acceleration += point_acceleration(centers[chosen], parent, source.frame_mu, MIN_SOURCE_RADIUS) * weight
		chosen = source.parent
	return field


static func local_center_slots(system: int, ids: Array) -> PackedInt32Array:
	var slots := PackedInt32Array()
	for source: Attractor in _sources_for(system):
		slots.append(ids.find(source.site))
	return slots


static func uses_dos_force(system: int) -> bool:
	# The authored Solar System uses independent JPL-based distances and
	# periods. Its local force and pre-existing trajectories stay unchanged.
	return system != Catalog.SOLAR_SYSTEM and Catalog.has_dos_system(system)


static func _source_acceleration(source: Attractor, point: Vector3, center: Vector3, local := false) -> Vector3:
	var weight := 1.0
	if source.localized:
		# Retain the local well without perturbing legacy trajectories elsewhere.
		var relative_radius := point.distance_to(center) / source.radius
		if relative_radius >= GAS_FIELD_RADII:
			return Vector3.ZERO
		weight = field_weight(relative_radius, source.smooth_curvature)
	if local and source.dos_force != null and point.distance_squared_to(center) >= source.radius * source.radius:
		return source.dos_force.acceleration(point - center) * weight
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
	var system := Catalog.system(system_id)
	var indices := {}
	for index in range(sources.size()):
		indices[sources[index].site] = index
	for source: Attractor in sources:
		var site := Catalog.site(source.site)
		var word := int(site.get("dos_gravity", 0))
		source.dos_index = int(site.get("dos_index", 0))
		if source.dos_index > 0 and (word & 0x7fff) > 0:
			source.native_force = DosForce.new(word, source.mu)
			source.mass_exponent = DosForce.Numbers.s16(word >> 16)
			if uses_dos_force(system_id):
				source.dos_force = source.native_force
		source.frame_mu = Orbit.frame_gravity_parameter(source.site)
		var parent := Orbit.orbit_parent(source.site)
		source.frame = site.get("dos_frame", {})
		if not source.frame.is_empty():
			if source.site in source.frame.pair and source.frame.outer.is_empty():
				continue
			source.hill_factor = pow(source.mu / (3.0 * float(source.frame.mu)), 1.0 / 3.0)
			source.depth = 1 if source.frame.outer.is_empty() else 2
			continue
		if parent < 0 and not Catalog.is_star(source.site) and not system.has("barycenter"):
			parent = int(system.star)
		source.parent = indices.get(parent, -1)
		source.fixed_center = system.get("barycenter", Vector3.ZERO)
		if source.parent < 0 and Catalog.is_star(source.site):
			continue
		var primary_mu := sources[source.parent].mu if source.parent >= 0 else Orbit.gravity_parameter(system_id)
		if primary_mu > 0.0:
			source.hill_factor = pow(source.mu / (3.0 * primary_mu), 1.0 / 3.0)
			source.depth = 1
	for source: Attractor in sources:
		var parent := source.parent
		while parent >= 0:
			if not sources[parent].frame.is_empty():
				source.depth += sources[parent].depth
				break
			if sources[parent].hill_factor > 0.0:
				source.depth += 1
			parent = sources[parent].parent
	_attractors[system_id] = sources
	return sources

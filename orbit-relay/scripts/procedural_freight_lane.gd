extends RefCounted
## Samples the local freight lane from the current orbital and surface frames.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")

const CRUISE_MARGIN := 64.0
const ORBITAL_OFFSET := Vector3(26.0, 14.0, 62.0)
const ORBITAL_EXIT := 75.0
const GROUND_LATERAL := 11.0
const GROUND_HOLD := Ground.HANGAR_TOP + 30.0
const TIME_SAMPLE := 0.05
const TURN_SAMPLE := 0.012
const PHASE_EDGES := [0.0, 0.08, 0.27, 0.77, 0.92, 1.0]


static func sample(service: Dictionary, epoch: float) -> Dictionary:
	var origin := int(service.origin)
	var destination := int(service.destination)
	var descending := Catalog.is_streamed_port(origin)
	var orbital := origin if descending else destination
	var surface := destination if descending else origin
	var duration := float(service.transit_seconds)
	var underway := bool(service.in_transit)
	var phase := clampf(float(service.elapsed_seconds) / duration, 0.0, 1.0) if underway else 0.0
	var progress := phase if descending else 1.0 - phase
	var direction := 1.0 if descending else -1.0
	var route_rate := direction / duration if underway else 0.0
	var points := _waypoints(orbital, surface, epoch)
	var position := _at(points, progress)
	# Differentiate both motion along the lane and motion of the waypoints.
	var earlier := maxf(0.0, epoch - TIME_SAMPLE)
	var next := epoch + TIME_SAMPLE
	var before := _at(_waypoints(orbital, surface, earlier), progress - (epoch - earlier) * route_rate)
	var after := _at(_waypoints(orbital, surface, next), progress + TIME_SAMPLE * route_rate)
	var velocity := (after - before) / (next - earlier)
	var forward := direction * _at(points, progress - TURN_SAMPLE).direction_to(_at(points, progress + TURN_SAMPLE))
	if not underway and int(service.last_port) == origin:
		var turn := clampf(1.0 - float(service.departure_eta) / float(service.layover_seconds), 0.0, 1.0)
		var up := Vector3.UP.slide(forward)
		if up.length_squared() < 0.0001:
			up = Vector3.RIGHT.slide(forward)
		forward = (-forward).rotated(up.normalized(), PI * smoothstep(0.0, 1.0, turn))
	return {"position": position, "velocity": velocity, "forward": forward}


static func _waypoints(orbital: int, surface: int, epoch: float) -> PackedVector3Array:
	var system := Catalog.system_of_site(orbital)
	var star := Catalog.star_for(system)
	var star_center: Vector3 = Orbit.sample(star, epoch).position
	var station: Vector3 = Orbit.sample(orbital, epoch).position
	var radial := (station - star_center).slide(Vector3.UP).normalized()
	var orbital_hold := station + Vector3.BACK * float(Catalog.site(orbital).gate_offset) + ORBITAL_OFFSET
	var orbital_exit := orbital_hold + radial * ORBITAL_EXIT
	var berth: Vector3 = Orbit.sample(surface, epoch).position
	var basis := Ground.basis(surface, epoch)
	var side := basis.x * GROUND_LATERAL
	var surface_hold := berth + basis.z * GROUND_HOLD + side
	var surface_gate := berth + basis.z * float(Catalog.site(surface).gate_offset) + side
	# The pad's pole selects the side of the orbital plane. Only the last
	# segment comes down the rotating ground corridor, above the actual hatch.
	var hemisphere := signf(Ground.anchor_offset(surface, 0.0).y)
	var clearance_height := maxf(orbital_exit.y * hemisphere, surface_gate.y * hemisphere)
	for site: int in Catalog.targets_for(system):
		if site == orbital or site == surface:
			continue
		var center: Vector3 = Orbit.sample(site, epoch).position
		var radius := maxf(Catalog.stellar_clearance(site), Catalog.SCOOP_INNER) if site == star \
			else float(Catalog.site(site).radius) * Terrain.MAX_RADIUS_FACTOR + Terrain.CONTACT_CLEARANCE
		clearance_height = maxf(clearance_height, center.y * hemisphere + radius)
	var cruise_y := (clearance_height + CRUISE_MARGIN) * hemisphere
	var up_from_orbit := Vector3(orbital_exit.x, cruise_y, orbital_exit.z)
	var up_from_surface := Vector3(surface_gate.x, cruise_y, surface_gate.z)
	return PackedVector3Array([orbital_hold, orbital_exit, up_from_orbit, up_from_surface, surface_gate, surface_hold])


static func _at(points: PackedVector3Array, progress: float) -> Vector3:
	var phase := clampf(progress, 0.0, 1.0)
	for index in range(PHASE_EDGES.size() - 1):
		if phase <= PHASE_EDGES[index + 1]:
			var weight := smoothstep(PHASE_EDGES[index], PHASE_EDGES[index + 1], phase)
			return points[index].lerp(points[index + 1], weight)
	return points[points.size() - 1]

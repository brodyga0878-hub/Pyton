extends RefCounted
## Local berth geometry and its attachment to the moving terrain.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const FOUNDATION_DEPTH := 8.0
const DECK_HEIGHT := -1.6
const DECK_RADIUS := 12.0
const HANGAR_APERTURE := 4.4
const HANGAR_TOP := 6.0
const BERTH_CLEARANCE := 6.0
# A sphere of radius 14.43 bounds the 12 m deck and 8 m foundation.
const BERTH_SPACING := 30.0
# Approximate terrestrial cities and lunar/Martian landmarks, north/east.
# These are bearings for site selection in the scaled scene, not DOS coordinates.
const SOL_BEARINGS := {
	"earth": {
		"London": Vector2(51.5, -0.1), "Paris": Vector2(48.9, 2.4),
		"Tokyo": Vector2(35.7, 139.7), "New York": Vector2(40.7, -74.0),
		"New Moscow": Vector2(55.8, 37.6), "New San Francisco": Vector2(37.8, -122.4),
		"Sydney": Vector2(-33.9, 151.2),
	},
	"moon": {"Apollonius City": Vector2(4.5, 61.1)},
	"mars": {"Olympus Village": Vector2(18.7, -133.8), "Quenisset": Vector2(34.6, 40.1)},
}

static var _anchors: Dictionary[int, Transform3D] = {}


static func is_port(id: int) -> bool:
	return id == Catalog.GROUND_PAD or id == Catalog.GROUND_HANGAR or Catalog.is_procedural_surface_port(id)


static func is_hangar(id: int) -> bool:
	return id == Catalog.GROUND_HANGAR or (Catalog.is_procedural_surface_port(id) and Catalog.site(id).port_class == "surface_hangar")


static func body(id: int) -> int:
	return int(Catalog.site(id).get("ground_body", -1))


static func anchor_offset(id: int, epoch: float) -> Vector3:
	if not is_port(id):
		return Vector3.ZERO
	return Terrain.spin_basis(body(id), epoch) * _anchor(id).origin


static func basis(id: int, epoch: float) -> Basis:
	if not is_port(id):
		return Basis.IDENTITY
	return Terrain.spin_basis(body(id), epoch) * _anchor(id).basis


static func covers(id: int, relative: Vector3) -> bool:
	var ceiling := HANGAR_TOP if is_hangar(id) else DECK_HEIGHT
	return relative.z >= -FOUNDATION_DEPTH and relative.z <= ceiling \
		and Vector2(relative.x, relative.y).length_squared() < DECK_RADIUS * DECK_RADIUS


static func clear_landing_direction(id: int, direction: Vector3) -> Vector3:
	var anchor := _anchor(id)
	var host := body(id)
	if not covers(id, anchor.affine_inverse() * Terrain.contact(host, direction)):
		return direction
	for axis: Vector3 in [anchor.basis.x, -anchor.basis.x, anchor.basis.y, -anchor.basis.y]:
		var nearby := (anchor.origin + axis * (DECK_RADIUS + 7.0)).normalized()
		if Terrain.landable(host, nearby) and _clear_of_ports(host, nearby):
			return nearby
	return Vector3.BACK


static func clear_legacy_location(host: int, direction: Vector3) -> Vector3:
	for port: int in Catalog.ports_for(Catalog.system_of_site(host)):
		if Catalog.is_procedural_surface_port(port) and body(port) == host:
			var adjusted := clear_landing_direction(port, direction)
			if adjusted != direction:
				return adjusted
	return direction


static func _clear_of_ports(host: int, direction: Vector3) -> bool:
	var contact := Terrain.contact(host, direction)
	for port: int in Catalog.ports_for(Catalog.system_of_site(host)):
		if is_port(port) and body(port) == host and covers(port, _anchor(port).affine_inverse() * contact):
			return false
	return true


static func local_hull(id: int, relative: Vector3) -> bool:
	if not is_port(id) or not relative.is_finite() or relative.z < -FOUNDATION_DEPTH:
		return false
	var radius_squared := Vector2(relative.x, relative.y).length_squared()
	if radius_squared >= DECK_RADIUS * DECK_RADIUS:
		return false
	if relative.z < DECK_HEIGHT:
		return true
	return is_hangar(id) and relative.z <= HANGAR_TOP and radius_squared >= HANGAR_APERTURE * HANGAR_APERTURE


static func hull_entry(id: int, start: Vector3, end: Vector3) -> float:
	if local_hull(id, start):
		return 0.0
	var motion := end - start
	var cuts: Array[float] = [0.0, 1.0]
	if not is_zero_approx(motion.z):
		for plane: float in [DECK_HEIGHT, -FOUNDATION_DEPTH, HANGAR_TOP]:
			var time: float = (plane - start.z) / motion.z
			if time > 0.0 and time < 1.0:
				cuts.append(time)
	var ray := Vector2(motion.x, motion.y)
	var a := ray.length_squared()
	if a > 0.0:
		var from := Vector2(start.x, start.y)
		var b := ray.dot(from)
		for radius: float in [DECK_RADIUS, HANGAR_APERTURE]:
			var discriminant := b * b - a * (from.length_squared() - radius * radius)
			if discriminant >= 0.0:
				var root := sqrt(discriminant)
				for time: float in [(-b - root) / a, (-b + root) / a]:
					if time > 0.0 and time < 1.0:
						cuts.append(time)
	cuts.sort()
	for i in range(cuts.size() - 1):
		if local_hull(id, start + motion * ((cuts[i] + cuts[i + 1]) * 0.5)):
			return cuts[i]
	return 1.0 if local_hull(id, end) else -1.0


static func _anchor(id: int) -> Transform3D:
	if _anchors.has(id):
		return _anchors[id]
	var host := body(id)
	if Catalog.is_dos_site(id):
		_anchors[id] = _dos_anchor(id, host)
		return _anchors[id]
	var direction: Vector3 = Catalog.site(id).ground_direction.normalized()
	if Catalog.is_procedural_surface_port(id):
		# Near a rotation pole the moving approach has a small lateral speed.
		direction = Terrain.spin_axis(host) * signf(direction.y)
	var anchor := _terrain_anchor(host, direction)
	if Catalog.is_procedural_surface_port(id) and not _deck_clears_terrain(host, anchor):
		anchor = _terrain_anchor(host, -direction)
	_anchors[id] = anchor
	return anchor


static func _dos_anchor(id: int, host: int) -> Transform3D:
	# Place ports by stable ID, regardless of which one is selected first.
	# Legacy sites retain their original anchors. Keep the free-landing
	# approach at +Z clear for old pilots, rigs and the mining autopilot.
	var previous: Array[Transform3D] = []
	for other: int in Catalog.ports_for(Catalog.system_of_site(host)):
		if other < id and is_port(other) and body(other) == host:
			previous.append(_anchor(other))
	var aim := _preferred_direction(host, id)
	# At the playable scale two European city centres are less than one
	# deck radius apart. Split the needed clearance equally along their arc.
	if host == Catalog.SOLAR_EARTH and Catalog.site(id).dos_name in ["London", "Paris"]:
		var other := "Paris" if Catalog.site(id).dos_name == "London" else "London"
		var neighbour := _bearing(host, SOL_BEARINGS.earth[other])
		var half_angle := asin(BERTH_SPACING * 0.5 / float(Catalog.site(host).radius))
		aim = aim.rotated(neighbour.cross(aim).normalized(), half_angle - 0.5 * aim.angle_to(neighbour))
	var tangent := aim.cross(Vector3.UP if absf(aim.y) < 0.98 else Vector3.RIGHT).normalized()
	for ring in range(46):
		var angle := deg_to_rad(4.0 * ring)
		var count := 1 if ring == 0 else maxi(8, ceili(sin(angle) * 32.0))
		for step in range(count):
			var ray := aim * cos(angle) + tangent.rotated(aim, TAU * step / count) * sin(angle)
			var anchor := _terrain_anchor(host, ray.normalized())
			if anchor.basis.z.dot(ray) < 0.98 or anchor.origin.distance_to(Terrain.contact(host, Vector3.BACK)) < DECK_RADIUS + 8.0:
				continue
			if _clear_approach(anchor, previous) and _deck_clears_terrain(host, anchor):
				return anchor
	push_error("No clear landing site for DOS port %d" % id)
	return _terrain_anchor(host, aim)


static func _clear_approach(anchor: Transform3D, previous: Array[Transform3D]) -> bool:
	for other: Transform3D in previous:
		var separation := anchor.origin - other.origin
		if separation.length_squared() < BERTH_SPACING * BERTH_SPACING:
			return false
		# The outward approach axes must diverge as altitude increases.
		if separation.dot(anchor.basis.z) < 0.0 or separation.dot(other.basis.z) > 0.0:
			return false
	return true


static func _preferred_direction(host: int, id: int) -> Vector3:
	var port := Catalog.site(id)
	var locations: Dictionary = SOL_BEARINGS.get(Catalog.site(host).get("astronomical_body", ""), {})
	if not locations.has(port.dos_name):
		return Vector3(port.ground_direction).normalized()
	return _bearing(host, locations[port.dos_name])


static func _bearing(host: int, coordinates: Vector2) -> Vector3:
	var north := Terrain.spin_axis(host)
	var meridian := Vector3.BACK.slide(north).normalized()
	var latitude := deg_to_rad(coordinates.x)
	return (north * sin(latitude) + meridian.rotated(north, deg_to_rad(coordinates.y)) * cos(latitude)).normalized()


static func _terrain_anchor(host: int, direction: Vector3) -> Transform3D:
	var frame := Terrain.basis(host, direction)
	return Transform3D(frame, Terrain.point(host, direction) + frame.z * BERTH_CLEARANCE)


static func _deck_clears_terrain(host: int, anchor: Transform3D) -> bool:
	var base := anchor.origin - anchor.basis.z * BERTH_CLEARANCE
	for ring: float in [0.25, 0.5, 0.75, 1.0]:
		for step in range(32):
			var angle := TAU * float(step) / 32.0
			var tangent := anchor.basis.x * cos(angle) + anchor.basis.y * sin(angle)
			var at := base + tangent * (DECK_RADIUS * ring)
			var terrain := Terrain.point(host, at.normalized())
			if (terrain - anchor.origin).dot(anchor.basis.z) >= DECK_HEIGHT - 0.5:
				return false
	return true

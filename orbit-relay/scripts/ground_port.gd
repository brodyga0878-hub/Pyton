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
		if Terrain.landable(host, nearby) and not covers(id, anchor.affine_inverse() * Terrain.contact(host, nearby)):
			return nearby
	return Vector3.BACK


static func clear_legacy_location(host: int, direction: Vector3) -> Vector3:
	for port: int in Catalog.ports_for(Catalog.system_of_site(host)):
		if Catalog.is_procedural_surface_port(port) and body(port) == host:
			return clear_landing_direction(port, direction)
	return direction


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
	var direction: Vector3 = Catalog.site(id).ground_direction.normalized()
	if Catalog.is_procedural_surface_port(id):
		# Near a rotation pole the moving approach has a small lateral speed.
		direction = Terrain.spin_axis(host) * signf(direction.y)
	var anchor := _terrain_anchor(host, direction)
	if Catalog.is_procedural_surface_port(id) and not _deck_clears_terrain(host, anchor):
		anchor = _terrain_anchor(host, -direction)
	_anchors[id] = anchor
	return anchor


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

extends RefCounted
## Short surface walks expressed in the rotating body's local frame.

const Terrain := preload("res://scripts/surface_terrain.gd")
const WALK_SPEED := 4.0
const BOARD_RANGE := 8.0
const SHIP_CLEARANCE := 3.2
const TETHER_RANGE := 65.0
const MAX_SLOPE := 38.0

var direction := Vector3.ZERO
var heading := Vector3.ZERO


func active() -> bool:
	return direction != Vector3.ZERO


func exit_ship(site: int, landing: Vector3) -> bool:
	var ground := Terrain.point(site, landing)
	var basis := Terrain.basis(site, landing)
	for tangent: Vector3 in [basis.x, -basis.x, basis.y, -basis.y]:
		var candidate := (ground + tangent * 5.0).normalized()
		var distance := Terrain.point(site, candidate).distance_to(ground)
		if _walkable(site, candidate) and distance >= SHIP_CLEARANCE and distance <= BOARD_RANGE:
			direction = candidate
			heading = (-tangent).slide(Terrain.normal(site, direction)).normalized()
			return true
	return false


func clear() -> void:
	direction = Vector3.ZERO
	heading = Vector3.ZERO


func distance_from(site: int, anchor: Vector3) -> float:
	return Terrain.point(site, direction).distance_to(Terrain.point(site, anchor))


func walk(site: int, landing: Vector3, delta: float, input: Vector2, look: float, obstacle: Vector3, clearance: float) -> void:
	if not active() or not input.is_finite() or not is_finite(look) or not is_finite(delta) or delta <= 0.0:
		return
	var normal := Terrain.normal(site, direction)
	heading = heading.rotated(normal, clampf(look, -0.75, 0.75)).normalized()
	var axes := input.limit_length()
	if axes.is_zero_approx():
		return
	var ground := Terrain.point(site, direction)
	var right := heading.cross(normal).normalized()
	var candidate := (ground + (right * axes.x + heading * axes.y) * WALK_SPEED * minf(delta, 0.15)).normalized()
	var destination := Terrain.point(site, candidate)
	var ship_ground := Terrain.point(site, landing)
	var distance := destination.distance_to(ship_ground)
	if distance < SHIP_CLEARANCE or distance > TETHER_RANGE or not _walkable(site, candidate):
		return
	if obstacle != Vector3.ZERO and destination.distance_to(obstacle) < clearance \
			and destination.distance_to(obstacle) < ground.distance_to(obstacle):
		return
	direction = candidate
	heading = heading.slide(Terrain.normal(site, direction)).normalized()


func snapshot() -> Dictionary:
	return {"direction": _encode(direction), "heading": _encode(heading)} if active() else {}


func restore(raw: Variant, site: int, landing: Vector3) -> bool:
	if not raw is Dictionary:
		return false
	if raw.is_empty():
		clear()
		return true
	if site < 0 or raw.size() != 2 or not raw.has_all(["direction", "heading"]):
		return false
	var point := _decode(raw.direction)
	var facing := _decode(raw.heading)
	if point == Vector3.ZERO or facing == Vector3.ZERO or not _walkable(site, point) \
			or absf(facing.dot(Terrain.normal(site, point))) > 0.002:
		return false
	var distance := Terrain.point(site, point).distance_to(Terrain.point(site, landing))
	if distance < SHIP_CLEARANCE - 0.001 or distance > TETHER_RANGE + 0.001:
		return false
	direction = point
	heading = facing
	return true


static func _walkable(site: int, point: Vector3) -> bool:
	return Terrain.radius_at(site, point) > 0.0 and Terrain.normal(site, point).dot(point) >= cos(deg_to_rad(MAX_SLOPE))


static func _encode(value: Vector3) -> Array[float]:
	return [value.x, value.y, value.z]


static func _decode(raw: Variant) -> Vector3:
	if not raw is Array or raw.size() != 3:
		return Vector3.ZERO
	for value: Variant in raw:
		if not (value is int or value is float) or not is_finite(float(value)) or absf(float(value)) > 1.001:
			return Vector3.ZERO
	var result := Vector3(raw[0], raw[1], raw[2])
	return result if absf(result.length_squared() - 1.0) <= 0.001 else Vector3.ZERO

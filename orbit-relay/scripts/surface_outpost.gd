extends RefCounted
## One personal surface installation. Location stays in its body's rotating frame.
## The host gates proximity and ownership; cargo transactions use MiningRig's API.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Rig := preload("res://scripts/mining_rig.gd")

const EMPTY := 0
const BEACON := 1
const WAREHOUSE := 2
const CAPACITY := 96
const BEACON_COST := {"ore": 4, "circuits": 2}
const WAREHOUSE_COST := {"ore": 8, "circuits": 4}
const FOOTPRINT_RADIUS := 3.0
const MAX_FOUNDATION_DELTA := 1.5
const SAVE_VERSION := 1
const SAVE_FIELDS := ["version", "site", "direction", "stage", "cargo"]

var site := -1
var direction := Vector3.ZERO
var stage := EMPTY
var _stored: Dictionary[String, int] = {}


func active() -> bool:
	return stage != EMPTY


static func placement_status(body: int, patch: Vector3) -> Dictionary:
	return _placement_status(body, patch, Catalog.SITE_ID_LIMIT)


static func _placement_status(body: int, patch: Vector3, port_limit: int) -> Dictionary:
	var result := {"allowed": false, "reason": "Нужна твёрдая поверхность"}
	if not Catalog.is_site_id(body) or not Catalog.is_mine_site(body) or Catalog.is_flyby(body):
		return result
	if not _unit_direction(patch) or not Terrain.landable(body, patch):
		result.reason = "Выберите ровный участок"
		return result
	var origin := Terrain.point(body, patch)
	var axes := Terrain.basis(body, patch)
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var offset := (axes.x * cos(angle) + axes.y * sin(angle)) * FOOTPRINT_RADIUS
		var rim := (origin + offset).normalized()
		if not Terrain.landable(body, rim) \
			or absf((Terrain.point(body, rim) - origin).dot(axes.z)) > MAX_FOUNDATION_DELTA:
			result.reason = "Фундаменту нужна ровная площадка диаметром 6 м"
			return result
	for port: int in Catalog.ports_for(Catalog.system_of_site(body)):
		if port >= port_limit or not Ground.is_port(port) or Ground.body(port) != body:
			continue
		var foundation := Ground.anchor_offset(port, 0.0) - Ground.basis(port, 0.0).z * Ground.BERTH_CLEARANCE
		if origin.distance_to(foundation) <= Ground.DECK_RADIUS + FOOTPRINT_RADIUS + 1.0:
			result.reason = "Отойдите от существующей площадки порта"
			return result
	result.allowed = true
	result.reason = "Можно установить маяк"
	return result


func can_build_beacon(cargo: RefCounted, body: int, patch: Vector3) -> bool:
	return not active() and placement_status(body, patch).allowed and _has_materials(cargo, BEACON_COST)


func build_beacon(cargo: RefCounted, body: int, patch: Vector3) -> bool:
	if not can_build_beacon(cargo, body, patch) or not _consume(cargo, BEACON_COST):
		return false
	site = body
	direction = patch
	stage = BEACON
	return true


func can_build_warehouse(cargo: RefCounted) -> bool:
	return stage == BEACON and _has_materials(cargo, WAREHOUSE_COST)


func build_warehouse(cargo: RefCounted) -> bool:
	if not can_build_warehouse(cargo) or not _consume(cargo, WAREHOUSE_COST):
		return false
	stage = WAREHOUSE
	return true


func stock(good: String) -> int:
	return _stored.get(good, 0)


func stored_total() -> int:
	var total := 0
	for count: int in _stored.values():
		total += count
	return total


func free_capacity() -> int:
	return CAPACITY - stored_total() if stage == WAREHOUSE else 0


func store(cargo: RefCounted, good: String, count: int) -> bool:
	if stage != WAREHOUSE or good not in Economy.ALL_GOODS or count <= 0 or count > free_capacity() \
		or not _cargo_ready(cargo) or count > int(cargo.cargo_amount(good)):
		return false
	if not cargo.remove_cargo(good, count):
		return false
	_stored[good] = stock(good) + count
	return true


func withdraw(cargo: RefCounted, good: String, count: int) -> bool:
	if stage != WAREHOUSE or good not in Economy.ALL_GOODS or count <= 0 or count > stock(good) \
		or not _cargo_ready(cargo) or count > int(cargo.free_capacity()):
		return false
	if not cargo.insert_cargo(good, count):
		return false
	var remaining := stock(good) - count
	if remaining == 0:
		_stored.erase(good)
	else:
		_stored[good] = remaining
	return true


func local_transform() -> Transform3D:
	if not active():
		return Transform3D.IDENTITY
	return Transform3D(Terrain.basis(site, direction), Terrain.point(site, direction))


func status() -> Dictionary:
	return {"active": active(), "site": site, "direction": direction, "stage": stage,
		"label": "Склад" if stage == WAREHOUSE else ("Маяк" if stage == BEACON else "Нет базы"),
		"capacity": CAPACITY if stage == WAREHOUSE else 0, "stored": stored_total(),
		"cargo": _stored.duplicate(), "beacon_cost": BEACON_COST.duplicate(),
		"warehouse_cost": WAREHOUSE_COST.duplicate(), "footprint_radius": FOOTPRINT_RADIUS,
		"local_transform": local_transform()}


func snapshot() -> Dictionary:
	if not active():
		return {}
	return {"version": SAVE_VERSION, "site": site, "direction": [direction.x, direction.y, direction.z],
		"stage": stage, "cargo": _stored.duplicate()}


# Search outward on the original body. Every replacement must satisfy the
# current slope and foundation rules and leave the ship and installations clear.
static func _nearby_foundation(body: int, patch: Vector3, clear: Callable) -> Vector3:
	var axes := Basis.looking_at(-patch, Vector3.UP if absf(patch.y) < 0.95 else Vector3.RIGHT)
	var radius := Terrain.radius_at(body, patch)
	for ring in range(1, 21):
		var arc := minf(PI, ring * 2.0 / radius)
		for step in range(16):
			var angle := step * TAU / 16.0
			var tangent := axes.x * cos(angle) + axes.y * sin(angle)
			var candidate := (patch * cos(arc) + tangent * sin(arc)).normalized()
			if placement_status(body, candidate).allowed and (not clear.is_valid() or clear.call(body, Terrain.point(body, candidate))):
				return candidate
	return Vector3.ZERO


func restore(raw: Variant, site_limit := Catalog.SITE_ID_LIMIT, available := Callable(), clear := Callable()) -> bool:
	if not raw is Dictionary or site_limit <= 0 or site_limit > Catalog.SITE_ID_LIMIT:
		return false
	if raw.is_empty():
		site = -1
		direction = Vector3.ZERO
		stage = EMPTY
		_stored.clear()
		return true
	if raw.size() != SAVE_FIELDS.size() or not raw.has_all(SAVE_FIELDS) \
		or not _integer(raw.version, SAVE_VERSION, SAVE_VERSION) \
		or not _integer(raw.site, 0, site_limit - 1) or not _integer(raw.stage, BEACON, WAREHOUSE):
		return false
	if not raw.direction is Array or raw.direction.size() != 3:
		return false
	for coordinate: Variant in raw.direction:
		if not _number(coordinate, -1.0, 1.0):
			return false
	var restored_site := int(raw.site)
	var restored_direction := Vector3(raw.direction[0], raw.direction[1], raw.direction[2])
	if available.is_valid() and not available.call(restored_site):
		return false
	if not placement_status(restored_site, restored_direction).allowed:
		# Never repair invalid saves. Only move a base if the old location
		# becomes legal when the new DOS landing facilities are excluded.
		if site_limit != Catalog.FIRST_DOS_SITE or not _placement_status(restored_site, restored_direction, site_limit).allowed:
			return false
		restored_direction = _nearby_foundation(restored_site, restored_direction, clear)
		if restored_direction == Vector3.ZERO:
			return false
	if not raw.cargo is Dictionary or raw.cargo.size() > Economy.ALL_GOODS.size():
		return false
	var restored_cargo: Dictionary[String, int] = {}
	var total := 0
	for good: Variant in raw.cargo:
		if not good is String or good not in Economy.ALL_GOODS or not _integer(raw.cargo[good], 1, CAPACITY):
			return false
		var count := int(raw.cargo[good])
		total += count
		if total > CAPACITY:
			return false
		restored_cargo[good] = count
	if int(raw.stage) == BEACON and not restored_cargo.is_empty():
		return false
	site = restored_site
	direction = restored_direction
	stage = int(raw.stage)
	_stored = restored_cargo
	return true


static func _cargo_ready(cargo: RefCounted) -> bool:
	return cargo != null and cargo.has_method("cargo_amount") and cargo.has_method("free_capacity") \
		and cargo.has_method("insert_cargo") and cargo.has_method("remove_cargo") and cargo.get("phase") == Rig.STOWED


static func _has_materials(cargo: RefCounted, cost: Dictionary) -> bool:
	if not _cargo_ready(cargo):
		return false
	for good: String in cost:
		if int(cargo.cargo_amount(good)) < int(cost[good]):
			return false
	return true


static func _consume(cargo: RefCounted, cost: Dictionary) -> bool:
	if not _has_materials(cargo, cost):
		return false
	var removed: Array[String] = []
	for good: String in cost:
		if not cargo.remove_cargo(good, int(cost[good])):
			# Every successful removal freed exactly the room needed for its refund.
			for previous: String in removed:
				cargo.insert_cargo(previous, int(cost[previous]))
			return false
		removed.append(good)
	return true


static func _unit_direction(value: Vector3) -> bool:
	return value.is_finite() and absf(value.length_squared() - 1.0) <= 0.00001


static func _number(value: Variant, minimum: float, maximum: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) \
		and float(value) >= minimum and float(value) <= maximum


static func _integer(value: Variant, minimum: int, maximum: int) -> bool:
	return _number(value, minimum, maximum) and float(value) == floorf(float(value))

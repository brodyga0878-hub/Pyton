extends SceneTree

const Outpost := preload("res://scripts/surface_outpost.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Mining := preload("res://scripts/mining_rig.gd")
const BODY := Catalog.GROUND_BODY

var _checks := 0
var _failures: Array[String] = []
var _patch := Vector3.ZERO


class RefusingCargo extends RefCounted:
	var phase := Mining.STOWED
	var goods := {"ore": 12, "circuits": 6}
	var refuse_removal := "circuits"
	var refuse_insert := false

	func cargo_amount(good: String) -> int:
		return goods.get(good, 0)

	func free_capacity() -> int:
		return 24 - cargo_amount("ore") - cargo_amount("circuits")

	func remove_cargo(good: String, count: int) -> bool:
		if good == refuse_removal or count <= 0 or count > cargo_amount(good):
			return false
		goods[good] -= count
		return true

	func insert_cargo(good: String, count: int) -> bool:
		if refuse_insert or count <= 0 or count > free_capacity():
			return false
		goods[good] = cargo_amount(good) + count
		return true


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_patch = _find_patch(BODY)
	if _expect(not _patch.is_zero_approx(), "A real rotating landable body has a valid six-metre outpost footprint"):
		_test_building()
		_test_rollback()
		_test_storage()
		_test_coordinates()
		_test_save()
	_test_invalid_placement()
	print("Surface outpost backend: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _test_building() -> void:
	var base := Outpost.new()
	var cargo := _materials()
	_expect(not base.active() and base.snapshot().is_empty() and base.stage == Outpost.EMPTY
		and base.free_capacity() == 0 and not base.build_warehouse(cargo),
		"Empty outposts have no storage and cannot skip the beacon")
	var before := cargo.snapshot()
	_expect(base.can_build_beacon(cargo, BODY, _patch) and cargo.snapshot() == before and not base.active(),
		"Build eligibility is read-only")
	_expect(base.build_beacon(cargo, BODY, _patch) and base.active() and base.site == BODY
		and base.direction == _patch and base.stage == Outpost.BEACON
		and cargo.cargo_amount("ore") == 8 and cargo.cargo_amount("circuits") == 4,
		"The first actual construction consumes exactly ore4/circuits2 and anchors one beacon")
	before = cargo.snapshot()
	_expect(not base.build_beacon(cargo, BODY, _patch) and cargo.snapshot() == before
		and not base.store(cargo, "ore", 1) and base.stored_total() == 0,
		"A beacon cannot be duplicated or used as a warehouse")
	_expect(base.can_build_warehouse(cargo) and base.build_warehouse(cargo)
		and base.stage == Outpost.WAREHOUSE and cargo.cargo_amount("ore") == 0
		and cargo.cargo_amount("circuits") == 0 and base.free_capacity() == 96,
		"Upgrading consumes exactly ore8/circuits4 and unlocks96 independent cargo slots")
	before = cargo.snapshot()
	_expect(not base.build_warehouse(cargo) and cargo.snapshot() == before,
		"Completed warehouse construction cannot charge a second time")
	var poor := Mining.new()
	poor.insert_cargo("ore", 4)
	var empty := Outpost.new()
	before = poor.snapshot()
	_expect(not empty.build_beacon(poor, BODY, _patch) and poor.snapshot() == before and not empty.active(),
		"Insufficient circuits cannot consume the available ore")
	var busy := _materials()
	busy.phase = Mining.DRILLING
	before = busy.snapshot()
	_expect(not empty.build_beacon(busy, BODY, _patch) and busy.snapshot() == before,
		"A deployed ship rig cannot simultaneously supply construction cargo")
	_expect(not empty.build_beacon(null, BODY, _patch), "Missing cargo is rejected safely")


func _test_rollback() -> void:
	var base := Outpost.new()
	var cargo := RefusingCargo.new()
	var before := cargo.goods.duplicate()
	_expect(not base.build_beacon(cargo, BODY, _patch) and cargo.goods == before and not base.active(),
		"If the second debit refuses, the first construction debit is refunded")
	cargo.refuse_removal = ""
	_expect(base.build_beacon(cargo, BODY, _patch), "Prepare a real stage1 transaction with the refusing cargo adapter")
	cargo.refuse_removal = "circuits"
	before = cargo.goods.duplicate()
	var saved := base.snapshot()
	_expect(not base.build_warehouse(cargo) and cargo.goods == before and base.snapshot() == saved,
		"Failed upgrade refunds prior debits and preserves the exact base state")
	cargo.refuse_removal = ""
	_expect(base.build_warehouse(cargo), "Prepare a completed warehouse for refused transfer checks")
	cargo.goods = {"ore": 6, "circuits": 0}
	cargo.refuse_removal = "ore"
	before = cargo.goods.duplicate()
	_expect(not base.store(cargo, "ore", 3) and cargo.goods == before and base.stock("ore") == 0,
		"Refused ship removal cannot fabricate warehouse stock")
	cargo.refuse_removal = ""
	_expect(base.store(cargo, "ore", 3), "Prepare warehouse stock through an actual successful transfer")
	cargo.refuse_insert = true
	before = cargo.goods.duplicate()
	saved = base.snapshot()
	_expect(not base.withdraw(cargo, "ore", 2) and cargo.goods == before and base.snapshot() == saved,
		"Refused ship insertion cannot remove warehouse stock")


func _test_storage() -> void:
	var pair := _warehouse()
	var base: Outpost = pair.base
	var cargo: Mining = pair.cargo
	cargo.cargo_capacity = 128
	cargo.insert_cargo("ore", 80)
	cargo.insert_cargo("medical", 17)
	_expect(base.store(cargo, "ore", 80) and base.store(cargo, "medical", 16)
		and base.stored_total() == 96 and base.free_capacity() == 0
		and base.stock("ore") == 80 and base.stock("medical") == 16,
		"Warehouse capacity96 is shared across independently held goods")
	var saved := base.snapshot()
	var ship := cargo.snapshot()
	_expect(not base.store(cargo, "medical", 1) and base.snapshot() == saved and cargo.snapshot() == ship,
		"A full warehouse refuses a transfer without a partial debit")
	for good: String in ["unknown", "", "hydrogen"]:
		_expect(not base.store(cargo, good, 1) and not base.withdraw(cargo, good, 1),
			"Unknown or unavailable good '%s' cannot move in either direction" % good)
	for count: int in [0, -1, 97]:
		_expect(not base.store(cargo, "ore", count) and not base.withdraw(cargo, "ore", count),
			"Invalid or unavailable quantity%d has no partial effect" % count)
	_expect(base.snapshot() == saved and cargo.snapshot() == ship,
		"All refused transfer attempts preserve both complete inventories")
	_expect(base.withdraw(cargo, "medical", 16) and base.stock("medical") == 0
		and not base.snapshot().cargo.has("medical") and cargo.cargo_amount("medical") == 17,
		"Withdrawing the last units removes only that sparse stock record")
	var full := Mining.new()
	full.insert_cargo("ore", full.free_capacity())
	saved = base.snapshot()
	ship = full.snapshot()
	_expect(not base.withdraw(full, "ore", 1) and base.snapshot() == saved and full.snapshot() == ship,
		"Full ship cargo cannot silently overflow or consume warehouse stock")
	cargo.phase = Mining.DEPLOYING
	_expect(not base.withdraw(cargo, "ore", 1) and not base.store(cargo, "medical", 1),
		"Warehouse transfer also respects the ship rig's stowed phase")


func _test_coordinates() -> void:
	var pair := _warehouse()
	var base: Outpost = pair.base
	var anchor := base.local_transform()
	_expect(anchor.origin == Terrain.point(BODY, _patch)
		and anchor.basis.z.dot(Terrain.normal(BODY, _patch)) > 0.99999
		and anchor.origin.distance_to(Terrain.contact(BODY, _patch)) > 3.9,
		"The outpost rests on actual terrain with normal-aligned z-up, without the ship's4m floating clearance")
	for epoch: float in [0.0, 1234.0, 1000000.0]:
		var spin := Terrain.spin_basis(BODY, epoch)
		var center: Vector3 = Orbit.sample(BODY, epoch).position
		var world := Transform3D(spin, center) * anchor
		var back := spin.transposed() * (world.origin - center)
		_expect(back.distance_to(anchor.origin) < 0.001 and world.basis.z.dot(spin * anchor.basis.z) > 0.99999,
			"Epoch%.0f keeps the same body-local foundation through orbital motion and surface rotation" % epoch)
	for index in range(8):
		var angle := TAU * float(index) / 8.0
		var rim := (anchor.origin + (anchor.basis.x * cos(angle) + anchor.basis.y * sin(angle)) * Outpost.FOOTPRINT_RADIUS).normalized()
		_expect(Terrain.landable(BODY, rim)
			and absf((Terrain.point(BODY, rim) - anchor.origin).dot(anchor.basis.z)) <= Outpost.MAX_FOUNDATION_DELTA,
			"Foundation edge%d fits the supported terrain footprint" % index)


func _test_save() -> void:
	var pair := _warehouse()
	var base: Outpost = pair.base
	var cargo: Mining = pair.cargo
	cargo.insert_cargo("ice", 7)
	base.store(cargo, "ice", 7)
	var saved := base.snapshot()
	var cold := Outpost.new()
	_expect(cold.restore(_json(saved)) and cold.snapshot() == saved,
		"A JSON cold load preserves stage, exact body-local anchor and stored cargo")
	var snapshot := base.snapshot()
	snapshot.cargo.ice = 99
	snapshot.direction[0] = 99
	var status := base.status()
	status.cargo.ice = 99
	status.beacon_cost.ore = 99
	_expect(base.snapshot() == saved and Outpost.BEACON_COST.ore == 4,
		"Snapshots, runtime status and quoted construction costs cannot mutate live base state")
	_expect(not base.restore(saved, BODY) and base.snapshot() == saved,
		"Restore respects the host save's earlier site boundary atomically")
	_expect(not base.restore(saved, Catalog.SITE_ID_LIMIT, func(_site: int) -> bool: return false)
		and base.snapshot() == saved, "Host availability can reject a hidden or inaccessible site atomically")
	var malformed: Array = [null, [], 7, "outpost"]
	for field: String in Outpost.SAVE_FIELDS:
		var absent := saved.duplicate(true)
		absent.erase(field)
		malformed.append(absent)
	var extra := saved.duplicate(true)
	extra.extra = true
	malformed.append(extra)
	for value: Variant in [0, 2, true, 1.5, "1", NAN, INF]:
		var changed := saved.duplicate(true)
		changed.version = value
		malformed.append(changed)
	for value: Variant in [-1, 0, 3, true, 1.5, "2", NAN, INF]:
		var changed := saved.duplicate(true)
		changed.stage = value
		malformed.append(changed)
	for value: Variant in [-1, 0, Catalog.SITE_ID_LIMIT, true, 12.5, "12", NAN, INF]:
		var changed := saved.duplicate(true)
		changed.site = value
		malformed.append(changed)
	for value: Variant in [[], [0, 0], [0, 0, 0], [1, 1, 1], [0, 0, 0.5], [2, 0, 0],
		[NAN, 0, 1], [0, INF, 1], [true, 0, 1], ["0", 0, 1], "north"]:
		var changed := saved.duplicate(true)
		changed.direction = value
		malformed.append(changed)
	for value: Variant in [{"unknown": 1}, {"ice": -1}, {"ice": 0}, {"ice": 97},
		{"ice": true}, {"ice": 1.5}, {"ice": NAN}, {"ice": INF}, {"ice": "7"},
		{"ice": 96, "ore": 1}, {12: 1}, [], null]:
		var changed := saved.duplicate(true)
		changed.cargo = value
		malformed.append(changed)
	var loaded_beacon := saved.duplicate(true)
	loaded_beacon.stage = Outpost.BEACON
	malformed.append(loaded_beacon)
	for index in range(malformed.size()):
		_expect(not base.restore(malformed[index]) and base.snapshot() == saved,
			"Malformed save%d fails without changing the existing base or inventory" % index)
	var beacon := Outpost.new()
	var materials := _materials()
	beacon.build_beacon(materials, BODY, _patch)
	_expect(cold.restore(_json(beacon.snapshot())) and cold.stage == Outpost.BEACON and cold.stored_total() == 0,
		"A legitimate intermediate beacon stage also cold-loads")
	_expect(cold.restore({}) and not cold.active() and cold.site == -1 and cold.direction == Vector3.ZERO
		and cold.snapshot().is_empty(), "The legacy optional blank resets to no outpost")


func _test_invalid_placement() -> void:
	for body: int in [-1, 0, Catalog.STAR_ID, Catalog.GAS_GIANT_ID, Catalog.SITE_ID_LIMIT]:
		_expect(not Outpost.placement_status(body, Vector3.BACK).allowed,
			"Site%d cannot host a personal surface installation" % body)
	for direction: Vector3 in [Vector3.ZERO, Vector3(0, 0, 0.5), Vector3(0, 0, 2), Vector3(NAN, 0, 1)]:
		_expect(not Outpost.placement_status(BODY, direction).allowed, "Invalid direction cannot locate a foundation")
	for port: int in Catalog.ports_for(Catalog.system_of_site(BODY)):
		if Ground.is_port(port) and Ground.body(port) == BODY:
			var foundation := Ground.anchor_offset(port, 0.0) - Ground.basis(port, 0.0).z * Ground.BERTH_CLEARANCE
			_expect(not Outpost.placement_status(BODY, foundation.normalized()).allowed,
				"An existing port%d foundation cannot be built over" % port)
	var empty := Outpost.new()
	var materials := _materials()
	var before := materials.snapshot()
	_expect(not empty.build_beacon(materials, Catalog.STAR_ID, Vector3.BACK)
		and empty.snapshot().is_empty() and materials.snapshot() == before,
		"Invalid physical placement does not charge construction materials")


func _materials() -> Mining:
	var cargo := Mining.new()
	cargo.insert_cargo("ore", 12)
	cargo.insert_cargo("circuits", 6)
	return cargo


func _warehouse() -> Dictionary:
	var base := Outpost.new()
	var cargo := _materials()
	_expect(base.build_beacon(cargo, BODY, _patch) and base.build_warehouse(cargo),
		"Prepare a real two-stage outpost using the public cargo actions")
	return {"base": base, "cargo": cargo}


func _find_patch(body: int) -> Vector3:
	for index in range(96):
		var angle := TAU * float(index) / 96.0
		var point := Vector3(cos(angle), sin(angle) * 0.4, -0.75).normalized()
		if Outpost.placement_status(body, point).allowed:
			return point
	return Vector3.ZERO


func _json(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value))


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

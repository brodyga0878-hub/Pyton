extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Start := preload("res://scripts/deep_expedition.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Links := preload("res://scripts/deep_space_links.gd")
const Streamed := preload("res://scripts/streamed_galaxy.gd")
const STEP := 1.0 / 60.0
const OUTER := Vector2i(-2514, -4693)
const ISLAND := Vector2i(-2516, -4885)
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_scan_limits()
	_index()
	_multi_leg()
	_cross_and_refuel()
	_extreme()
	_receipts()
	print("Deep survey and crossings: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _scan_limits() -> void:
	var pilot := Flight.new()
	var local := pilot.galaxy_scan_status()
	var previous := pilot.snapshot()
	var scan := pilot.deep_scan_status()
	_check(scan.allowed and scan.range == 16.0 and scan.unseen_count == 3 and scan.exits.is_empty(),
		"Home scan is a bounded outer shell, not a local bridge")
	_check(previous == pilot.snapshot() and scan == pilot.deep_scan_status(), "Opening the chart does not discover stars")
	var reserve := pilot.ship.active_jump_fuel()
	_check(pilot.scan_deep_space() and pilot.ship.active_jump_fuel() == reserve, "Charting does not pay for a jump")
	for id: int in scan.targets:
		var distance := Catalog.jump_distance(pilot.system_id, id)
		_check(distance > 10.5 and distance <= 16.0 and pilot.system_known(id)
			and not Catalog.is_astronomical_system(id), "Discover only genuine new campaign contacts")
	_check(pilot.galaxy_scan_status() == local and pilot.scan_galaxy(), "Normal scanner remains separate")
	var next := pilot.deep_scan_status()
	_check(next.targets != scan.targets and not next.targets.any(func(id: int) -> bool: return id in scan.targets),
		"Subsequent search advances to other signals")
	var loaded := Flight.new()
	_check(loaded.restore(pilot.snapshot()) and loaded.deep_scan_status() == next, "Discovery order persists after reload")
	var old := pilot.snapshot()
	old.galaxy_layout = 1
	_check(loaded.restore(old) and not loaded.deep_scan_status().allowed and not loaded.scan_deep_space(),
		"Legacy voyages cannot acquire incompatible exits")
	_check(loaded.cartography.deep_contacts(Catalog.SOLAR_SYSTEM).targets.is_empty()
		and pilot.cartography.deep_contacts(Catalog.SOLAR_SYSTEM).targets.is_empty(), "No survey on astronomical records")


func _index() -> void:
	_check(FileAccess.get_sha256(Links.PATH) == "61e51953733777c81133b843ddfbe53e83867d15805ebdd4df419c76a90bd091",
		"Reviewed galaxy link table is present")
	_check(Links.neighbors(Vector2i(-5913, 0)).is_empty() and not Links.connects(OUTER, OUTER), "No invalid sector or self-link")
	var starter := Start.create()
	var origin := starter.system_id
	var scan := starter.deep_scan_status()
	var first := _anchor(Vector2i(33, 716))
	var second := _anchor(Vector2i(33, 719))
	_check(scan.exits == [first, second] and scan.anchor == origin, "Both expedition crossings in sector order")
	_check(Catalog.deep_exits(origin, true).is_empty() and not Catalog.is_deep_link(origin, second, true),
		"No link shortcuts on the old grid")
	_check(not starter.plan_jump(second) and not starter.plan_route(second) and not starter.system_known(second),
		"Knowing an address outside the game cannot authorize a jump")
	_check(not Catalog.is_deep_link(first, second) and Catalog.jump_cost(first, second) > 100, "No arbitrary remote shortcuts")
	for target: int in scan.exits:
		var price := Catalog.jump_cost(origin, target)
		_check(Catalog.is_deep_link(origin, target) and Catalog.is_deep_link(target, origin)
			and Catalog.deep_exits(target).has(origin), "Each marked crossing has an inverse")
		var choices := Catalog.jump_candidates(origin, price, true)
		_check(choices.count(target) == 1 and not Catalog.jump_candidates(origin, price - 1, true).has(target),
			"Candidate threshold is exact and local queries do not duplicate exits")
		_check(not Catalog.generated_systems_near(origin, 10.5, true).has(target), "A bridge does not change ordinary radio range")
	var inner := Vector2i(-330, 916)
	var systems := Streamed.sector_ordinals(inner)
	var adjacent := Catalog.SYSTEM_COUNT + systems[1]
	var alt := starter.cartography.deep_contacts(adjacent)
	_check(alt.anchor == _anchor(inner) and alt.targets[0] == alt.anchor and alt.exits.size() == 1
		and not Catalog.is_deep_link(adjacent, alt.exits[0]), "A neighbor can chart the crossing but must first reach its endpoint")


func _multi_leg() -> void:
	var pilot := Start.create()
	pilot.scan_deep_space()
	var center := pilot.system_id
	var ids := Catalog.deep_exits(center)
	var from := ids[0]
	var to := ids[1]
	_place(pilot, from)
	var preview := pilot.route_preview(to)
	if not _check(preview.available and preview.path == [from, center, to] and preview.legs.size() == 2,
			"Planning between two islands requires the connecting star"):
		return
	_check(pilot.plan_route(to) and pilot.jump_target == center and pilot.planned_route().goal == to,
		"The itinerary can be armed with a refueling leg")
	var restored := Flight.new()
	_check(restored.restore(pilot.snapshot()) and restored.planned_route() == pilot.planned_route(), "Restore a multi-bridge plan")


func _cross_and_refuel() -> void:
	var pilot := Start.create()
	var home := pilot.system_id
	var target := _anchor(Vector2i(33, 719))
	if not _check(pilot.scan_deep_space() and pilot.plan_route(target), "Find and select the farther expedition bridge"):
		return
	var initial := pilot.ship.jump_fuel
	var cost := pilot.jump_tariff(home, target)
	_check(cost == 85 and pilot.jump_status(target).ok, "Reachable from the expedition start at ordinary load")
	_check(pilot.start_jump() and not pilot.scan_deep_space() and pilot.cancel_jump()
		and pilot.ship.jump_fuel == initial, "Cancel before payment, no post-commit survey")
	if not _check(pilot.start_jump() and _advance(pilot, func() -> bool: return pilot.jump_progress_status().is_transit, 5.0),
			"Normal controls initiate and commit bridge flight"):
		return
	var receipt := pilot.snapshot()
	_check(receipt.jump_transit.pricing == Flight.BRIDGE_PRICING and pilot.ship.jump_fuel == initial - cost,
		"One debit and a dedicated transit receipt")
	var path := "user://bridge-transit.zip"
	var transfer := Session.new().export_report(receipt, path)
	var cold := Flight.new()
	if not _check(transfer.ok and Import.load_report(path, cold.restore) == OK and cold.snapshot() == receipt,
			"Cold start from an actual diagnostics ZIP"):
		return
	var diagnostic := Session._galaxy_summary(cold)
	_check(diagnostic.destination.bridge and diagnostic.destination.jump_fare == cost
		and target in diagnostic.current.known_bridge_exits, "Report identifies a paid bridge flight")
	_check(not cold.cancel_jump() and _advance(cold, func() -> bool: return cold.system_id == target, 4.0)
		and cold.ship.jump_fuel == initial - cost, "Jump completes without a second debit")
	_check(cold.plan_route(home) and not cold.jump_status(home).ok and not cold.start_jump(),
		"Return journey is planned but a low tank cannot launch")
	if not _refuel(cold, home):
		return
	_check(cold.start_jump() and _advance(cold, func() -> bool: return cold.system_id == home, 6.0),
		"Return from the isolated system using collected hydrogen")
	_check(cold.ship.hull > 0 and Flight.new().restore(cold.snapshot()), "Round trip leaves a playable ship and restorable state")


func _refuel(pilot: Flight, goal: int) -> bool:
	var star := Catalog.star_for(pilot.system_id)
	pilot.select_target(star)
	pilot.set_autopilot(true)
	if not _check(_advance(pilot, func() -> bool: return not pilot.autopilot, 160.0) and pilot.scoop_action(),
			"Enter a moving collector pass after the crossing"):
		return false
	if not _check(_advance(pilot, func() -> bool: return pilot.mining.cargo_amount("hydrogen") >= 8, 45.0),
			"Collect eight canisters on a safe pass"):
		print(pilot.scoop_status())
		return false
	if pilot.scooping:
		pilot.scoop_action()
	if not _check(pilot.fuel_transfer("jump"), "Pump collected hydrogen into the jump reserve"):
		return false
	var outgoing := (pilot.position - pilot.target_position(star)).normalized()
	pilot.yaw = atan2(-outgoing.x, -outgoing.z)
	pilot.pitch = asin(clampf(outgoing.y, -1.0, 1.0))
	pilot.change_throttle(0.18)
	return _check(_advance(pilot, func() -> bool: return pilot.jump_status(goal).ok, 28.0), "Leave the stellar exclusion zone")


func _extreme() -> void:
	var pilot := Flight.new()
	var origin := _anchor(OUTER)
	var to := _anchor(ISLAND)
	_place(pilot, origin)
	var before := pilot.orbit_time
	var span := Catalog.jump_distance(origin, to)
	if not _check(span > 1536.0 and Catalog.is_deep_link(origin, to) and pilot.scan_deep_space() and pilot.plan_route(to),
			"Longest bridge is accessible without a galaxy-size radius scan"):
		return
	var duration := pilot.jump_travel_seconds(origin, to)
	_check(pilot.planned_route().path == [origin, to] and pilot.planned_route().fuel == Links.MAX_FARE
		and duration > 6100 and Catalog.jump_cost(origin, to, false, false) > 10000,
		"Long crossing saves fuel but still advances real simulated time")
	if not _check(pilot.start_jump() and _advance(pilot, func() -> bool: return pilot.jump_progress_status().is_transit, 5.0),
			"Commit longest crossing"):
		return
	var state := pilot.snapshot()
	var saved := Flight.new()
	_check(saved.restore(state) and _advance(saved, func() -> bool: return saved.system_id == to, 4.0)
		and saved.orbit_time >= before + duration and saved.ship.jump_fuel == 6.0
		and Flight.new().restore(saved.snapshot()), "Save and complete the longest crossing with calendar updates")


func _receipts() -> void:
	var pilot := Start.create()
	var destination := _anchor(Vector2i(33, 716))
	pilot.scan_deep_space()
	if not _check(pilot.plan_jump(destination) and pilot.start_jump()
			and _advance(pilot, func() -> bool: return pilot.jump_progress_status().is_transit, 5.0), "Create payment fixture"):
		return
	var state := pilot.snapshot()
	var other := Flight.new()
	var control := other.snapshot()
	for key in ["pricing", "fare", "duration"]:
		var corrupt := state.duplicate(true)
		corrupt.jump_transit[key] += 1
		_check(not other.restore(corrupt) and other.snapshot() == control, "Reject altered bridge receipt %s transactionally" % key)
	var former := state.duplicate(true)
	former.jump_transit.pricing = Flight.MASS_JUMP_PRICING
	var old_price := Catalog.jump_cost(pilot.system_id, destination, false, false)
	former.jump_transit.fare = old_price
	former.ship.jump_fuel = 100.0 - old_price
	_check(old_price != state.jump_transit.fare and other.restore(former) and other.jump_progress_status().fare == old_price,
		"A normal jump paid before bridges existed keeps its original price")
	var diag := Session._galaxy_summary(other)
	_check(diag.destination.bridge_available and not diag.destination.bridge and diag.destination.jump_fare == old_price,
		"Reports distinguish an old ordinary receipt from a newly available bridge")
	var forged := state.duplicate(true)
	forged.galaxy_layout = 1
	_check(not other.restore(forged), "Legacy layout cannot claim a bridge discount")


func _anchor(cell: Vector2i) -> int:
	return Catalog.SYSTEM_COUNT + Streamed.sector_ordinals(cell)[0]


func _place(pilot: Flight, id: int) -> void:
	pilot._port_account.leave()
	pilot.system_id = id
	pilot.docked = -1
	pilot.cartography.mark_discovered(id, pilot.orbit_time)
	pilot.target = Catalog.star_for(id)
	pilot.position = pilot.target_position(pilot.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	pilot.velocity = pilot.target_velocity(pilot.target)


func _advance(pilot: Flight, condition: Callable, maximum: float) -> bool:
	for frame in range(ceili(maximum / STEP)):
		if condition.call():
			return true
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return condition.call()


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(label)
	return condition

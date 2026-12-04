extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Mounts := preload("res://scripts/hull_outfitting.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const COURIER := "outline"
const TUG := "reverse"
const HEAVY := "whale"

var checks := 0
var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_test_specifications()
	_test_reserve_and_yard()
	_test_save_migration()
	print("Hull loadouts: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures:
		printerr(failure)
	quit(int(not failures.is_empty()))


func _test_specifications() -> void:
	_expect(Ship.hull_ids().size() == 45 and Mounts.MOUNTS.size() == 45,
		"All 45 flyable models have explicit hardpoints")
	_expect(Ship.turret_mounts_for(COURIER) == 0 and Ship.turret_mounts_for(TUG) == Mounts.LOWER
		and Ship.turret_mounts_for("chisel") == Mounts.UPPER and Ship.turret_mounts_for(HEAVY) == Mounts.BOTH,
		"Light courier, tug, interceptor and heavy hulls have independent turret layouts")
	_expect(not Ship.mounts_module_for(COURIER, "mining_laser") and not Ship.mounts_module_for(HEAVY, "mining_laser")
		and Ship.mounts_module_for("granule", "mining_laser") and Ship.mounts_module_for(HEAVY, "cargo_tractor"),
		"Utility hardpoints are independent of turret count and cargo role")
	for id: String in Ship.hull_ids():
		var ship := Ship.new()
		if id != Ship.STARTER_HULL:
			ship.swap_hull(id)
		_expect(Mounts.MOUNTS.has(id) and ship.turret_mounts() == Ship.turret_mounts_for(id),
			"Resolve the actual hull hardpoints: " + id)
		for module: String in Ship.UTILITY_FIT_MODULES:
			var pre_state := ship.snapshot()
			var quote := ship.service_offer(module, 0, 1000)
			var allowed := Ship.mounts_module_for(id, module)
			var paid := ship.buy(module, 0, 1000)
			_expect(quote.compatible == allowed and quote.allowed == allowed and (paid > 0) == allowed
				and bool(ship.get(module)) == allowed and (allowed or ship.snapshot() == pre_state),
				"Commerce and installation agree for %s on %s" % [module, id])


func _test_reserve_and_yard() -> void:
	var pilot := Flight.new()
	pilot.credits = 14000
	for module: String in Ship.UTILITY_FIT_MODULES:
		if not _expect(pilot.service_action(module), "Install the original compatible module through port service: " + module):
			return
	var offer := pilot.shipyard_catalog_offer(COURIER)
	if not _expect(offer.purchase_ok and offer.stores_modules == Ship.UTILITY_FIT_MODULES
			and pilot.shipyard_action("catalog_purchase", COURIER),
			"The real yard quote declares each module to be stowed, then buys the restricted hull"):
		return
	var frozen := pilot.snapshot()
	_expect(frozen.ship.fittings_reserve == Ship.UTILITY_FIT_MODULES and pilot.shipyard_storage().size() == 1,
		"Purchased hull and all previously paid modules persist independently")
	for module: String in Ship.UTILITY_FIT_MODULES:
		var quote := pilot.service_offer(module)
		_expect(quote.stored and not quote.compatible and not pilot.service_action(module) and pilot.snapshot() == frozen,
			"The courier cannot install the reserved hardware: " + module)
	var cold := Flight.new()
	if not _expect(cold.restore(JSON.parse_string(JSON.stringify(frozen))) and cold.ship.hull_id == COURIER
			and cold.shipyard_action("switch", cold.shipyard_storage()[0].id),
			"A cold save preserves the rack and lets the pilot return to a compatible stored hull"):
		return
	var funds := cold.credits
	for module: String in Ship.UTILITY_FIT_MODULES:
		_expect(cold.service_offer(module).cost == 0 and cold.service_action(module) and bool(cold.ship.get(module))
			and not cold.service_action(module) and cold.credits == funds,
			"Reinstall previously owned hardware once without a second purchase: " + module)
	_expect(cold.service_action("remove_mining_laser") and not cold.ship.mining_laser
		and not cold.service_action("remove_mining_laser") and cold.service_offer("mining_laser").stored,
		"Manual stow moves a single item from its mount into reserve")
	var in_port := cold.snapshot()
	_expect(Fixture.depart(cold) and not cold.service_action("mining_laser")
		and not cold.service_action("remove_fragment_collector") and cold.ship.fragment_collector,
		"The player cannot mount or unmount equipment outside the active port")
	_expect(in_port.ship.fittings_reserve == ["mining_laser"], "Manual stow identifies the reserved item")


func _test_save_migration() -> void:
	var old := Flight.new()
	old.credits = 10000
	if not _expect(old.shipyard_action("catalog_purchase", COURIER), "Build a realistic saved courier berth"):
		return
	var previous := old.snapshot()
	previous.schema = 77
	previous.ship.mining_laser = true
	previous.ship.fragment_collector = true
	previous.ship.cargo_tractor = true
	var migrated := Flight.new()
	if not _expect(migrated.restore(previous) and migrated.ship.hull_id == COURIER and migrated.credits == old.credits,
			"Upgrade a v0.136 save with active equipment on the old universal mounts"):
		return
	var new_state := migrated.snapshot()
	_expect(new_state.schema == Flight.SAVE_SCHEMA and new_state.ship.fittings_reserve == Ship.UTILITY_FIT_MODULES
		and not migrated.ship.mining_laser and not migrated.ship.fragment_collector and not migrated.ship.cargo_tractor,
		"All previously owned hardware remains in reserve after migrating to restricted mounts")
	var invalid := new_state.duplicate(true)
	invalid.ship.mining_laser = true
	_expect(not migrated.restore(invalid) and migrated.snapshot() == new_state,
		"Reject duplicate mounted and reserved hardware without changing the live ship")
	invalid = new_state.duplicate(true)
	invalid.ship.erase("fittings_reserve")
	invalid.ship.mining_laser = true
	_expect(not migrated.restore(invalid) and migrated.snapshot() == new_state,
		"Reject a current save claiming a mount the hull cannot accept")
	invalid = new_state.duplicate(true)
	invalid.ship.fittings_reserve = ["cargo_tractor", "cargo_tractor"]
	_expect(not migrated.restore(invalid) and migrated.snapshot() == new_state,
		"Reject duplicate storage entries without altering current state")


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition

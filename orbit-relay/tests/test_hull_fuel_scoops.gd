extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Ship := preload("res://scripts/ship_systems.gd")
const Mounts := preload("res://scripts/hull_outfitting.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const MODULE := "hydrogen_scoop"
const RESTRICTED := ["isthmus", "sandpiper", "caisson", "glint", "chisel", "spark", "fin", "bank"]

var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_test_profiles()
	_test_services_and_yard()
	_test_restore()
	_test_paid_migration()
	print("Hull fuel scoop fittings: %d checks, %d failures" % [checks, failures.size()])
	for message: String in failures:
		printerr(message)
	quit(int(not failures.is_empty()))

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	return ok

func _test_profiles() -> void:
	expect(Mounts.SCOOPS.size() == Ship.hull_ids().size() and Mounts.SCOOPS.size() == 45,
		"All45 playable hulls have an explicit original fuel-intake profile")
	expect(not Ship.mounts_module_for("missing-hull", MODULE), "An unknown hull cannot claim an intake connection")
	var count := 0
	for id: String in Ship.hull_ids():
		var compatible := id not in RESTRICTED
		count += int(compatible)
		var ship := Ship.new()
		if id != Ship.STARTER_HULL:
			ship.swap_hull(id)
		expect(Mounts.SCOOPS.has(id) and Mounts.scoop_supported(id) == compatible
			and Ship.mounts_module_for(id, MODULE) == compatible and ship.hydrogen_scoop == compatible,
			"The actual hull enforces its advertised fuel connection: " + id)
		var quote := ship.service_offer(MODULE, 0, 0)
		if compatible:
			var mass := ship.flight_mass(0)
			expect(ship.store_fitting(MODULE) and not ship.store_fitting(MODULE)
				and ship.flight_mass(0) == mass, "Stowing the compatible scoop preserves ownership and carried hardware mass: " + id)
			quote = ship.service_offer(MODULE, 0, 0)
			expect(quote.compatible and quote.stored and quote.allowed and quote.cost == 0
				and ship.install_reserved_fitting(MODULE) and not ship.install_reserved_fitting(MODULE)
				and ship.flight_mass(0) == mass, "Previously owned intake hardware installs once without another payment: " + id)
		else:
			var before := ship.snapshot()
			expect(quote.stored and not quote.compatible and not quote.allowed and not quote.reason.is_empty()
				and ship.buy(MODULE, 0, 100000) == 0 and not ship.install_reserved_fitting(MODULE)
				and ship.snapshot() == before, "An unsupported local hull retains its inherited scoop but cannot install it: " + id)
		var cold := Ship.new()
		expect(cold.restore(ship.snapshot()) and cold.snapshot() == ship.snapshot(), "The exact mounted/reserved state cold-loads for " + id)
	expect(count == 37 and RESTRICTED.size() == 8 and Mounts.scoop_supported(Ship.STARTER_HULL)
		and Mounts.scoop_supported(Ship.UTILITY_HULL) and Mounts.scoop_supported(Ship.SCOUT_HULL),
		"Starter, all core expedition ships and working utility hulls retain their original intake")

func _test_services_and_yard() -> void:
	var f := Flight.new()
	f.credits = 50000
	if not expect(f.service_action("fuel_pump") and f.set_fuel_pump_mode("jump"), "The independent pump is fitted through its existing port service"):
		return
	var fuel := f.ship.fuel
	var jump := f.ship.jump_fuel
	var offer := f.shipyard_catalog_offer("bank")
	if not expect(offer.purchase_ok and MODULE in offer.stores_modules and f.shipyard_action("catalog_purchase", "bank"),
		"The normal shipyard predicts and stores an incompatible scoop when buying a local landing craft"):
		return
	var current := f.snapshot()
	var quote := f.service_offer(MODULE)
	var status := f.fuel_equipment_status()
	expect(not quote.compatible and quote.stored and not quote.installed and not quote.allowed
		and not status.scoop and not status.scoop_compatible and status.scoop_stored and status.can_sell_scoop,
		"Normal outfitting and fuel status consistently expose the reserve on an incompatible purchased hull")
	expect(not f.service_action(MODULE) and not f.service_action("remove_" + MODULE) and f.snapshot() == current,
		"Neither fitting action on an unsupported hull changes money, fuel or equipment")
	expect(f.ship.fuel == fuel and f.ship.jump_fuel == jump and f.ship.fuel_pump and f.ship.pump_mode == "jump",
		"Moving the scoop to reserve preserves both tanks and the independent installed pump")
	var cold := Flight.new()
	if not expect(cold.restore(JSON.parse_string(JSON.stringify(current))) and cold.ship.hull_id == "bank"
		and cold.fuel_equipment_status().scoop_stored, "A real whole-flight save preserves the purchased hull and its stored scoop"):
		return
	var mass := cold.ship.flight_mass(0)
	var credits := cold.credits
	expect(cold.remove_fuel_module(MODULE) and not cold.remove_fuel_module(MODULE)
		and cold.credits == credits + Ship.SCOOP_RESALE and not cold.fuel_equipment_status().scoop_stored
		and is_equal_approx(cold.ship.flight_mass(0), mass - Ship.SCOOP_MASS),
		"Selling the reserved scoop pays once and removes its carried mass only at actual disposal")
	if not expect(cold.shipyard_action("switch", cold.shipyard_storage()[0].id), "The normal hangar can reactivate the compatible starter hull"):
		return
	credits = cold.credits
	expect(cold.service_action(MODULE) and cold.credits == credits - Ship.SCOOP_COST
		and cold.service_action("remove_" + MODULE), "A replacement can be purchased and then manually stored by normal service actions")
	credits = cold.credits
	expect(cold.service_offer(MODULE).cost == 0 and cold.service_action(MODULE)
		and cold.credits == credits and not cold.service_action(MODULE), "Installing that owned replacement from reserve is free and idempotent")
	var maxed := cold.snapshot()
	cold.credits = 1000000000
	var blocked := cold.snapshot()
	expect(not cold.remove_fuel_module(MODULE) and cold.snapshot() == blocked,
		"A resale that would overflow the saveable balance changes neither inventory nor money")
	expect(cold.restore(maxed) and Fixture.depart(cold), "The normal departure route still works after refitting")
	var airborne := cold.snapshot()
	expect(not cold.service_action("remove_" + MODULE) and not cold.remove_fuel_module(MODULE)
		and cold.snapshot() == airborne, "Equipment cannot be stored or resold while airborne")

func _test_restore() -> void:
	var ship := Ship.new()
	ship.swap_hull("bank")
	var current := ship.snapshot()
	var invalid := current.duplicate(true)
	invalid.hydrogen_scoop = true
	expect(not ship.restore(invalid) and ship.snapshot() == current, "Current saves reject a duplicated mounted and reserved scoop atomically")
	invalid = current.duplicate(true)
	invalid.erase("fittings_reserve")
	invalid.hydrogen_scoop = true
	expect(not ship.restore(invalid) and ship.snapshot() == current, "Current saves reject mounted scoop hardware without a compatible intake")
	var old := invalid.duplicate(true)
	var legacy_mass := Ship.new()
	legacy_mass.swap_hull("bank")
	legacy_mass.remove_fuel_module(MODULE)
	legacy_mass.hydrogen_scoop = true
	var expected_mass := legacy_mass.flight_mass(0)
	var migrated := Ship.new()
	expect(migrated.restore(old, false, false, false, false, false, false, false, false, null, false, true, true, true, false)
		and not migrated.hydrogen_scoop and migrated.snapshot().fittings_reserve == [MODULE]
		and migrated.flight_mass(0) == expected_mass and migrated.fuel == float(old.fuel) and migrated.jump_fuel == float(old.jump_fuel),
		"Schema78 migration stows previously fitted scoop hardware without changing either tank, carried mass or tariff inputs")
	expect(not migrated.restore(current, false, false, false, false, false, false, false, false, null, false, true, true, true, false),
		"An old schema cannot inject a scoop into a reserve format it did not yet support")
	invalid = current.duplicate(true)
	invalid.fittings_reserve = [MODULE, MODULE]
	expect(not migrated.restore(invalid), "Duplicate reserve entries cannot create a second scoop")


func _test_paid_migration() -> void:
	# Exact signed0.137 assets emitted and accepted this unedited old ticket.
	var state: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://tests/fixtures/fuel-scoop-v78-bank-paid-transit.json"))
	expect(int(state.schema) == 78 and state.ship.hull_id == "bank" and state.ship.hydrogen_scoop
		and state.jump_transit.fare == 21 and state.ship.jump_fuel == 79.0,
		"The fixture contains a real old installed scoop and an already paid schema78 flight")
	var f := Flight.new()
	if not expect(f.restore(state), "A real old paid Bank flight upgrades through the normal complete restore path"):
		return
	var upgraded := f.snapshot()
	expect(not f.ship.hydrogen_scoop and upgraded.ship.fittings_reserve == [MODULE]
		and upgraded.jump_transit.fare == state.jump_transit.fare and f.ship.jump_fuel == 79.0
		and f.credits == int(state.credits), "Migration keeps the exact paid fare, reserve ownership and pilot balance")
	var cold := Flight.new()
	if not expect(cold.restore(JSON.parse_string(JSON.stringify(upgraded))) and cold.ship.jump_fuel == 79.0,
		"A second current-schema cold load preserves that same paid ticket without another debit"):
		return
	var invalid := upgraded.duplicate(true)
	invalid.ship.hydrogen_scoop = true
	expect(not f.restore(invalid) and f.snapshot() == upgraded,
		"A current whole-flight save cannot duplicate the migrated scoop in both mount and reserve")
	expect(cold.toggle_time_pause() and not cold.time_paused, "The normal pause control resumes the old paid transition")
	for tick in range(300):
		if cold.system_id == 1:
			break
		cold.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	expect(cold.system_id == 1 and cold.ship.jump_fuel == 79.0 and cold.ship.hull == float(state.ship.hull)
		and cold.ship.snapshot().fittings_reserve == [MODULE]
		and is_equal_approx(cold.orbit_time, float(state.orbit_time) + float(state.jump_transit.duration)),
		"The actual upgraded transition arrives at Velar on the original epoch with no second fare and the scoop safely carried")

extends SceneTree
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Law := preload("res://scripts/law_network.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Departure := preload("res://scripts/courier_departure.gd")
const Npc := preload("res://scripts/npc_loadout.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	_test_customs()
	_test_piracy()
	_test_rank()
	_test_raiders()
	print("DOS enforcement and encounters: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func _test_customs() -> void:
	var network := Law.new()
	network.record(1, "traffic", 1)
	var old := network.snapshot()
	for entry: Dictionary in old.records:
		for key: String in Law.CRIMES:
			if key not in Law.LEGACY_CRIMES:
				entry.counts.erase(key)
	_check(network.restore(old, 2.0, 0, 0, false) and network.status(1, 2).counts.traffic == 1, "Legacy human records migrate")
	var invalid := old.duplicate(true)
	invalid.records[1].counts["permit"] = 1
	_check(not network.restore(invalid, 2.0, 0, 0, false), "Reject a mixed record")
	for key: String in ["permit", "mining"]:
		_check(network.record(0, key, 3.0) and not network.record(0, key, 3.1), "One report per contact · " + key)
	var flight := Flight.new()
	_check(Fixture.depart(flight) and flight.mining.insert_cargo("rubbish", 1), "Launch with refuse")
	_check(flight.jettison_cargo("rubbish") and flight.law_status().counts.dumping == 1 and flight.local_cargo_pods().size() == 1, "Dumping produces a real pod and a fine")
	var miner := Flight.new()
	miner.start_solar_voyage()
	miner.target = Catalog.SOLAR_EARTH
	miner._arrive()
	_check(miner.mine_action() and miner.law_status().counts.mining == 1, "Mining at a settled body enters the case file")

func _test_piracy() -> void:
	var f := Flight.new()
	_check(Fixture.depart(f), "Fly to local trader")
	f._advance_background_clock(38.0)
	var seen := false
	for contact: Dictionary in f.traffic_contacts():
		var cargo: Dictionary = contact.get("freight", {})
		if not cargo.get("in_transit", false) or cargo.amount <= 0:
			continue
		seen = true
		f.position = contact.position + Vector3.UP * 30
		_check(f.comms_action("plunder", contact.id) and f.law_status().wanted >= Law.ARREST, "Piracy reported to authorities")
		_check(not f.comms_action("plunder", contact.id) and f.mining.cargo_amount(cargo.good) == 1, "No repeated seizure under pursuit")
		var cold := Flight.new()
		_check(cold.restore(f.snapshot()) and cold.law_status().counts.piracy == 1, "Restore recorded crime")
		for shipment: Dictionary in cold.freight.services(cold.system_id, cold.orbit_time):
			if shipment.id == contact.id:
				_check(shipment.amount == cargo.amount - 1, "Transfer deducted from the moving shipment")
		break
	_check(seen, "A loaded civilian ship is actually present")

func _test_rank() -> void:
	var flight := Flight.new()
	flight.orbit_time = 86400.0
	_check(not flight.operation_action("courier", "accept"), "Unqualified pilot cannot force the day-two order")
	flight.career.note_ambient_victory(0, 0, 0, 0)
	_check(flight.operation_action("courier", "accept"), "Rank one qualifies on day two")
	var departure := Departure.sample(flight, 10, 13, 0.0)
	_check(departure.phase == "launch" and departure.position == flight.dock_hatch_position(10), "Spawn at advertised hatch")
	for edge in [Departure.EXIT, Departure.EXIT + Departure.TRANSFER]:
		var before := Departure.sample(flight, 10, 13, edge - 0.0001)
		var after := Departure.sample(flight, 10, 13, edge + 0.0001)
		_check(before.position.distance_to(after.position) < 0.02 and before.velocity.distance_to(after.velocity) < 0.05, "Continuous transfer at %s" % edge)

func _test_raiders() -> void:
	var f := Flight.new()
	f.start_solar_voyage()
	var withdrew := false
	for cycle in range(4):
		for role: String in Npc.MODELS:
			var ship := Npc.plan(f.system_id, cycle, role)
			var spec := Npc.Fit.ship(ship.model)
			var mass := int(spec.mass) + int(ship.drive_mass) + int(ship.cargo) + int(ship.fuel_initial)
			for item: int in ship.equipment:
				mass += int(Npc.Fit.equipment(item).mass)
			_check(mass == ship.mass and mass <= int(spec.mass) + int(spec.capacity), "Role-specific tonnage budget")
		f.orbit_time = cycle * 132.0 + 41.0
		var raider := f.ambient.status(f)
		if not _check(raider.has("outfit") and raider.phase == "attack", "Live raider fitted"):
			continue
		f.orbit_time += 17.0
		var later := f.ambient.status(f)
		_check(later.outfit.fuel < raider.outfit.fuel and later.outfit.model == raider.outfit.model, "Deplete reserve over the shift")
		withdrew = withdrew or later.phase == "retreat"
	_check(withdrew, "At least one ship withdraws early as fuel falls")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok

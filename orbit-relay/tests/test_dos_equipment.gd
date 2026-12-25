extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Equipment := preload("res://scripts/dos_equipment.gd")
const Fit := preload("res://scripts/dos_outfitting.gd")
const Combat := preload("res://scripts/combat_systems.gd")
const Ordnance := preload("res://scripts/combat_ordnance.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Session := preload("res://scripts/session_io.gd")
const OPEN := Vector3(2400, 8100, 8000)
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_catalog()
	_equipment()
	_guns()
	_legacy()
	_missiles()
	_mines()
	_assist()
	_hold()
	_escape()
	_defence()
	_strike()
	_jammer()
	print("DOS equipment expansion: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func expect(value: bool, label: String) -> bool:
	checks += 1
	if not value:
		printerr("FAIL ", label)
		failures += 1
	return value


func _ship(model := 38) -> Flight:
	var flight := Flight.new()
	flight.credits = 9000000
	expect(flight.apply_dos_ship(model), "select DOS hull %d" % model)
	return flight


func _install(flight: Flight, id: int) -> bool:
	var quote := flight.dos_item_offer(id)
	var before := flight.credits
	return expect(quote.allowed and flight.shipyard_action("dos_item", str(id)) and before - flight.credits == quote.cost,
		"yard action and price %d/%d (%s)" % [flight.ship.dos_model, id, quote.reason])


func _zip(flight: Flight) -> Flight:
	var copy := Flight.new()
	var result := Session.new().export_report(flight.snapshot(), "user://dos-equipment.zip")
	expect(result.ok and result.includes_flight_state and Import.load_report(result.path, copy.restore) == OK,
		"actual ZIP export and restored flight")
	return copy


func _catalog() -> void:
	var flight := _ship(62)
	for id in 66:
		var categories := int(Fit.drive_for_item(id) > 0) + int(id in Fit.SERVICES) + int(id in Fit.WEAPONS) \
			+ int(id in Fit.UPGRADES) + int(id in Combat.AUXILIARY) + int(id in Combat.MISSION_KIT) \
			+ int(id in Ordnance.DOS_ROUNDS) + int(id == Combat.ALIEN_LASER) + int(id in [9, 13])
		var quote := flight.dos_item_offer(id)
		expect(categories == 1 and (quote.allowed or not quote.reason.is_empty()), "one rule per DOS item %d" % id)
	for id: int in [7, 8, 9, 13, 50, 59, 61, 62, 63, 64, 65]:
		var credits := flight.credits
		expect(not flight.shipyard_action("dos_item", str(id)) and credits == flight.credits,
			"no restricted equipment sold on Panther %d" % id)
	for id: int in Combat.MISSION_KIT:
		expect(flight.set_story_equipment(id, true) and flight.has_story_equipment(id)
			and not flight.dos_item_offer(id).allowed, "mission compartment %d" % id)
	expect(not flight.set_story_equipment(13, true), "reserved equipment cannot enter a save")
	var kit := Combat.new()
	expect(kit.restore(JSON.parse_string(JSON.stringify(flight.combat.snapshot())), 0.0, flight.system_id,
		false, false, 8) and kit.mission_kit == flight.combat.mission_kit, "mission kit survives save")
	var shuttle := _ship(15)
	expect(not shuttle.dos_item_offer(42).allowed and not shuttle.dos_item_offer(1).allowed,
		"zero free mass and no launcher on interplanetary shuttle")


func _equipment() -> void:
	var flight := _ship(68)
	expect(not flight.shipyard_action("dos_item", "59"), "fighter requires launch bay")
	var mass := flight.dos_free_mass(68, 9)
	for id: int in [50, 59, 11, 17, 19, 20, 42]:
		_install(flight, id)
		mass -= int(Fit.equipment(id).mass)
		expect(flight.dos_free_mass(68, 9) == mass, "actual fitted mass %d" % id)
	expect(not flight.shipyard_action("dos_item", "50") and not flight.apply_dos_ship(62), "no orphan fighter")
	for id: int in flight.combat.auxiliary:
		expect(flight.combat.damage_module() == Combat.AUXILIARY[id] and not flight.combat.auxiliary_ready(id)
			and not flight.shipyard_action("dos_item", str(id)), "independent failure %d" % id)
	var copy := _zip(flight)
	expect(copy.combat.failures() == flight.combat.failures() and copy.combat.auxiliary == flight.combat.auxiliary,
		"ZIP keeps complete damage list")
	for id: int in flight.combat.auxiliary:
		expect(copy.service_action("combat_repair") and copy.combat.auxiliary_ready(id), "repair one item %d" % id)
	for invalid: Array in [[59], [13], [50, 59, 59], [19.25], ["50"], [8]]:
		var bad := copy.snapshot()
		bad.combat.auxiliary = invalid
		expect(not Flight.new().restore(bad), "reject invalid fitting " + str(invalid))
	var stolen := _ship(62).snapshot()
	stolen.combat.auxiliary = [50, 59]
	expect(not Flight.new().restore(stolen), "no unauthorized launch bay in save")
	_install(copy, 59)
	_install(copy, 50)
	expect(copy.apply_dos_ship(62), "exchange allowed after stowing fighter")
	expect(not copy.shipyard_swap(Flight.ShipSystems.STARTER_HULL), "keep DOS fittings out of campaign hulls")


func _missiles() -> void:
	var flight := _ship(62)
	expect(not flight.shipyard_action("dos_item", "4") and flight.service_action("combat_launcher"), "install launch frame first")
	var mass := flight.dos_free_mass(62, 9)
	for id: int in [0, 1, 2, 3, 4, 5, 6, 4]:
		_install(flight, id)
		mass -= 1
		expect(flight.dos_free_mass(62, 9) == mass, "one tonne per rail")
	expect(not flight.shipyard_action("dos_item", "1") and not flight.service_action("combat_missile_thargoid"),
		"no overflow or alternate purchase")
	var copy := _zip(flight)
	expect(copy.combat.ordnance.slots == flight.combat.ordnance.slots and copy.select_missile_slot(6)
		and copy.combat.ordnance.selected == "mv2", "eight mixed rails, selection after ZIP")
	expect(copy.service_action("combat_unload_missile") and copy.dos_free_mass(62, 9) == mass + 1,
		"return restores one tonne")
	var combat := Combat.new()
	combat.dos_gun = 65
	combat.ordnance.fitted = true
	expect(combat.ordnance.resize_rack(10), "ten rails")
	for i in 10:
		expect(combat.ordnance.load_round("thargoid"), "alien rail %d" % i)
	expect(not combat.ordnance.load_round("thargoid") and combat.dos_denial(52).is_empty() and not combat.dos_denial(62).is_empty(),
		"alien armament hull restriction")
	var cold := Combat.new()
	expect(cold.restore(combat.snapshot(), 0.0, 0, false, false, 10)
		and cold.profile().name == "Thargoid Laser" and cold.ordnance.loaded_count() == 10, "ten alien rails and laser")
	expect(cold.damage_module() == "pulse" and not cold.fire_denial(0.0).is_empty(), "alien laser can fail")
	for kind: String in ["nn500", "mv1", "mv2", "thargoid"]:
		var rack := Ordnance.new()
		rack.fitted = true
		expect(rack.load_round(kind) and rack.launch(OPEN, Basis.IDENTITY, 0, "test", 0.0)
			and absf(Vector3(rack.missile.velocity).length() - Ordnance.PROFILES[kind].speed) < 0.001,
			"physical flight profile " + kind)


func _raid(flight: Flight) -> Dictionary:
	Fixture.launch(flight)
	flight._advance_background_clock(40.5 - flight.orbit_time)
	var raid := flight.ambient_status()
	flight.position = raid.position + Vector3(0, -38, 100)
	flight.velocity = Vector3.ZERO
	flight.yaw = 0.0
	flight.roll = 0.0
	return raid


func _mines() -> void:
	for id: int in [0, 1]:
		var flight := _ship()
		expect(flight.service_action("combat_launcher"), "minelayer frame")
		_install(flight, id)
		var raid := _raid(flight)
		flight.position = raid.position + Vector3(0, 0, -15)
		if not expect(flight.launch_missile("") and flight.combat.ordnance.missile.velocity.is_zero_approx(), "drop without lock"):
			continue
		var copy := _zip(flight)
		if not expect(not copy.combat.ordnance.missile.is_empty(), "deployed mine persists"):
			continue
		copy._advance_player_missile(0.1)
		expect(not copy.combat.ordnance.missile.is_empty(), "safe before arming")
		copy._advance_background_clock(1.05)
		copy._advance_player_missile(1.05)
		expect(copy.combat.ordnance.missile.is_empty(), "proximity trigger")
		expect((copy.ambient_status().hull < raid.hull) == (id == 1), "only XB74 deals damage")


func _assist() -> void:
	var flight := _ship(68)
	for id: int in [11, 20, 50, 59]:
		_install(flight, id)
	var raid := _raid(flight)
	flight.yaw = PI
	Equipment.auto_lock(flight)
	expect(flight.combat_lock_id().is_empty(), "ignore targets outside the reticle")
	flight.yaw = 0.0
	flight.pitch = asin(flight.position.direction_to(raid.position).y)
	flight.update(0.01, Vector2.ZERO, 0.0, false, false)
	expect(flight.combat_lock_id() == raid.id and flight.scanner_status([]).range == 2100.0, "auto-lock and extended range")
	var fighter := Equipment.wing_contact(flight)
	expect(not fighter.is_empty() and flight.traffic_contacts().any(func(row: Dictionary) -> bool: return row.id == "stowmaster"),
		"fighter appears in formation")
	flight._advance_background_clock(1.5)
	Equipment.advance_wing(flight, 1.5)
	expect(flight.ambient_status().hull < raid.hull and not flight.combat_beams().is_empty(), "fighter fires and deals damage")
	flight.combat.damage_module()
	flight.combat.damage_module()
	flight.combat.damage_module()
	expect(Equipment.wing_contact(flight).is_empty() and flight.scanner_status([]).range == 1400.0,
		"damage recalls fighter and limits range")


func _hold() -> void:
	var flight := _ship()
	_install(flight, 19)
	Fixture.launch(flight)
	for good: String in ["livestock", "slaves"]:
		expect(flight.mining.insert_cargo(good, 3), "load " + good)
	flight._advance_background_clock(Equipment.LIFE_INTERVAL)
	expect(flight.mining.cargo_amount("livestock") == 3 and flight.mining.cargo_amount("slaves") == 3, "protected cargo")
	flight.combat.damage_module()
	flight._advance_background_clock(2.0 * Equipment.LIFE_INTERVAL)
	expect(flight.mining.cargo_amount("livestock") == 1 and flight.mining.cargo_amount("slaves") == 1
		and flight.mining.cargo_amount("fertilizer") == 2 and flight.mining.cargo_amount("meat") == 2, "F1034 both conversions")
	flight.combat.repair_next()
	flight._advance_background_clock(Equipment.LIFE_INTERVAL)
	expect(flight.mining.cargo_amount("livestock") == 1, "repair stops loss")


func _escape() -> void:
	var flight := _ship()
	_install(flight, 42)
	Fixture.launch(flight)
	flight.ship.hull = 1.0
	expect(flight.eject_escape_pod() and flight.escape_status().active and not flight.escape_status().can_signal
		and not flight.combat.auxiliary_ready(42), "single use automatic rescue beacon")
	var copy := _zip(flight)
	expect(copy.escape_status().active and not copy.escape_status().can_signal, "rescue persists")


	var carrier := _ship(68)
	_install(carrier, 50)
	_install(carrier, 59)
	Fixture.launch(carrier)
	carrier.ship.hull = 1.0
	expect(carrier.eject_escape_pod() and carrier.escape_status().model == 16 and carrier.escape_status().waiting,
		"StowMaster Fighter emergency launch")
	var rescued := _zip(carrier)
	expect(rescued.escape_status().model == 16, "fighter after reload")
	var before := rescued.credits
	rescued.update(13.0, Vector2.ZERO, 0.0, false, false)
	expect(rescued.credits == before and not rescued.escape_status().active, "fighter rescue without a tug fee")


func _defence() -> void:
	var flight := _ship()
	_install(flight, 17)
	_install(flight, 23)
	Fixture.launch(flight)
	flight.position = OPEN
	for i in 2:
		flight.combat.incoming_shot(OPEN + Vector3.UP * 65.0, OPEN, flight.system_id, flight.orbit_time)
	expect(not flight.combat.projectile_status().is_empty(), "incoming")
	flight._advance_combat_projectile(OPEN, 0.1)
	expect(flight.combat.projectile_status().is_empty() and not flight.combat.ecm_denial(OPEN, flight.orbit_time).is_empty(),
		"automatic ECM engagement")


func _strike() -> void:
	var pilot := _ship()
	for i in 7:
		expect(pilot.career.note_patrol_accept(0, 0, true) and pilot.career.note_patrol_report(0), "qualify for fleet orders")
	expect(not pilot.career_dispatch_action("strike") and not pilot.has_story_equipment(9), "no strike before launcher")
	expect(pilot.service_action("combat_launcher") and pilot.career_dispatch_action("strike") and pilot.has_story_equipment(9),
		"issue one sealed round on acceptance")
	var copy := _zip(pilot)
	var order: Dictionary = copy.career_status().order
	if not expect(order.active and copy.has_story_equipment(9) and copy.career_follow(), "loaded after ZIP"):
		return
	var site := int(order.site)
	expect(Fixture.launch(copy), "launch with order")
	var center := copy.target_position(site)
	copy.position = center + Vector3.BACK * (float(Flight.Catalog.site(site).radius) + 35.0)
	copy.velocity = copy.target_velocity(site)
	copy.yaw = 0.0
	copy.pitch = 0.0
	copy.roll = 0.0
	expect(not copy.career_dispatch_action("strike") and copy.has_story_equipment(9), "unsafe distance")
	copy.position += Vector3.BACK * 65.0
	copy.combat.damage_module()
	expect(not copy.career_dispatch_action("strike") and copy.has_story_equipment(9), "broken launcher")
	copy.combat.repair_next()
	expect(copy.career_dispatch_action("strike") and not copy.has_story_equipment(9)
		and not copy.career_dispatch_action("strike"), "one shot, one objective")
	var landed := _zip(copy)
	var balance := landed.credits
	landed.select_target(0)
	landed.set_autopilot(true)
	for frame in range(2900):
		if landed.docked == 0:
			break
		landed.update(0.05, Vector2.ZERO, 0.0, false, false)
	expect(landed.career_dispatch_action("strike") and landed.credits == balance + int(order.reward)
		and not landed.career_status().order.active, "report and receive payment")
	pilot._advance_background_clock(float(order.deadline))
	pilot._advance_mission_deadlines()
	expect(not pilot.has_story_equipment(9), "expired round returned")


func _jammer() -> void:
	var pilot := _ship()
	expect(not pilot.dos_item_offer(60).allowed, "special supplier required")
	pilot.docked = 10
	pilot.system_id = Flight.Catalog.system_of_site(10)
	var before := pilot.credits
	if not _install(pilot, 60):
		return
	_install(pilot, 60)
	expect(pilot.credits <= before, "no arbitrage on raw inverted sell price")
	_install(pilot, 60)
	Fixture.launch(pilot)
	pilot.position = OPEN
	for i in 2:
		pilot.combat.incoming_shot(OPEN + Vector3.BACK * 160.0, OPEN, pilot.system_id, pilot.orbit_time)
	pilot.position += Vector3.UP * 30.0
	pilot._advance_background_clock(0.2)
	pilot._advance_combat_projectile(OPEN, 0.2)
	expect(pilot.combat.projectile_status().velocity.y == 0.0, "jammer interrupts guidance")
	pilot.combat.damage_module()
	pilot._advance_background_clock(0.2)
	pilot._advance_combat_projectile(pilot.position, 0.2)
	expect(pilot.combat.projectile_status().velocity.y > 0.0, "guidance recovers after failure")


func _guns() -> void:
	for model in range(15, 72):
		var spec := Fit.ship(model)
		if not spec.regular and model not in [46, 52]:
			continue
		var mask := Flight.ShipSystems.dos_mounts_for(model)
		var count := 0
		for slot: String in Flight.TurretBatteries.SLOTS:
			count += int((mask & int(Flight.TurretBatteries.SLOTS[slot])) != 0)
		expect(count == maxi(0, spec.guns - 1), "DOS weapon count %d" % model)
	var flight := _ship(62)
	var mass := flight.dos_free_mass(62, 9)
	for slot: String in Combat.HARDPOINTS:
		var action := "dos_mount_" + slot
		expect(flight.shipyard_action(action, "38") and not flight.shipyard_action(action, "19")
			and not flight.service_action("combat_turret_%s_focus" % slot), "exclusive DOS slot " + slot)
		mass -= 20
		expect(flight.dos_free_mass(62, 9) == mass, "each gun has mass " + slot)
		flight.combat.fire_mounted(slot, 0.0)
	expect(not flight.apply_dos_ship(56), "no turrets on Imperial Courier")
	var copy := _zip(flight)
	for slot: String in Combat.HARDPOINTS:
		expect(copy.combat_equipment_status().turrets[slot].heat == 13.0
			and copy.combat.damage_module() == slot and not copy.shipyard_action("dos_mount_" + slot, "38"),
			"independent heat and faults " + slot)
	var repaired := _zip(copy)
	for slot: String in Combat.HARDPOINTS:
		expect(repaired.service_action("combat_repair") and repaired.shipyard_action("dos_mount_" + slot, "38"),
			"repair and sell " + slot)
	expect(repaired.apply_dos_ship(56) and not repaired.shipyard_action("dos_mount_upper", "38"), "bare Imperial Courier")
	var cobra := _ship()
	expect(cobra.shipyard_action("dos_mount_aft", "33") and not cobra.shipyard_action("dos_mount_upper", "33"),
		"Cobra has fixed aft mount")
	var raid := _raid(cobra)
	var basis := cobra.attitude()
	cobra.position = raid.position - basis.z * 102.0
	var muzzle := cobra.position + basis * Flight.ShipSystems.aft_muzzle_for(cobra.ship.hull_id)
	var pose := Transform3D(Basis.looking_at(basis.z, basis.y), muzzle)
	expect(cobra.select_combat_contact(raid.id) and cobra.combat_status(pose, "aft").name == Fit.equipment(33).name
		and cobra.fire_action(pose, "aft") and cobra.ambient_status().hull < raid.hull
		and cobra.combat.heat == 0.0 and cobra.combat.dos_mounts.aft.heat == 9.0,
		"live fixed aft laser from Cobra with separate heat")
	var fabricated := cobra.snapshot()
	fabricated.combat.dos_mounts.upper = fabricated.combat.dos_mounts.aft
	expect(not Flight.new().restore(fabricated), "forged upper gun on Cobra")


func _legacy() -> void:
	var pilot := _ship(19)
	_install(pilot, 27)
	_install(pilot, 21)
	expect(pilot.dos_free_mass(19, 10) == 0 and pilot.service_action("combat_launcher")
		and not pilot.service_action("combat_missile_dart"), "new load obeys combined mass")
	var old := pilot.snapshot()
	old.combat.ordnance.slots[0] = "dart"
	old.combat.ordnance.selected_slot = 0
	expect(not Flight.new().restore(old), "forged rocket does not match stated excess")
	old.erase("dos_excess")
	var migrated := Flight.new()
	if expect(migrated.restore(old) and migrated.dos_free_mass(19, 10) == -1, "preserve old 0.159 rocket"):
		var reloaded := _zip(migrated)
		expect(reloaded.service_action("combat_unload_missile") and reloaded.dos_free_mass(19, 10) == 0
			and not reloaded.service_action("combat_missile_dart"), "legacy excess expires on unloading")
	var legacy := _ship().snapshot()
	legacy.erase("dos_excess")
	legacy.turret_batteries.reserve.pulse -= 1
	legacy.turret_batteries.fitted.upper = {"weapon":"pulse", "heat":0.0, "ready_at":0.0}
	var cobra := Flight.new()
	expect(cobra.restore(legacy) and cobra.combat_equipment_status().turrets.aft.compatible
		and not cobra.combat_equipment_status().turrets.upper.compatible
		and cobra.snapshot().turret_batteries.reserve.pulse == 2, "stow old Cobra rotating turret in reserve")

extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Civilian := preload("res://scripts/civilian_traffic.gd")
const Patrol := preload("res://scripts/patrol_encounter.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const STEP := Fixture.STEP
const OPEN := Vector3(2500, 4800, 7500)
const SAVE := "user://civic-loadouts.json"
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	_test_independent_roles()
	_test_shield_and_migration()
	_test_early_rescue()
	for path: String in [SAVE, SAVE + ".previous"]:
		if FileAccess.file_exists(path): DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("Independent civic loadouts: %d checks, %d failures" % [checks, failures.size()])
	for failure: String in failures: printerr(failure)
	quit(0 if failures.is_empty() else 1)

func _test_independent_roles() -> void:
	var formations := {}
	for system: int in [Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM]:
		var pilot := _flight_to_raid(system)
		if not check(pilot != null, "Buy normal equipment and make a real paid jump into independent system %d" % system): continue
		var target := pilot.ambient_status()
		var screened := system == Catalog.FRINGE_SYSTEM
		var role := Civilian.SCREENED if screened else Civilian.FLANKER
		check(target.variant == role and pilot.patrol.phase == Patrol.IDLE and not pilot.convoy_status().active,
			"The varied actor participates in ordinary traffic without accepting either combat mission")
		var trader := _contact(pilot, "trader")
		var escort := _contact(pilot, "patrol")
		formations[system] = Vector3(escort.position).distance_to(trader.position)
		check(escort.formation == ("screen" if screened else "flank") and target.formation == escort.formation
			and Vector3(target.velocity).length() > 0.1, "Raider and escort share a real distinct coordinated flight formation")
		var epoch := pilot.orbit_time
		pilot.orbit_time = epoch - 0.02
		var before: Vector3 = pilot.ambient_status().position
		pilot.orbit_time = epoch + 0.02
		var after: Vector3 = pilot.ambient_status().position
		pilot.orbit_time = epoch
		check(((after - before) / 0.04).distance_to(target.velocity) < 0.12,
			"The formation's reported velocity agrees with actual movement instead of teleporting an extra offset")
		var health: float = pilot.ship.hull + pilot.combat.shield
		if not check(_until(pilot, func() -> bool: return pilot.ship.hull + pilot.combat.shield < health, 4.0),
			"The unassigned pilot receives an actual equipped hostile shot in its current system"): continue
		var damage := 8.0 if screened else 4.0
		check(is_equal_approx(health - pilot.ship.hull - pilot.combat.shield, damage),
			"Heavy and rapid emitters apply their different actual damage to player defenses")
		var remaining: float = pilot.ambient.snapshot().next_attack - pilot.orbit_time
		check(absf(remaining - (3.4 if screened else 1.8)) < 0.025,
			"Each emitter has its own measurable reload clock")
		check(_contact(pilot, "trader").hull == (91.0 if screened else 95.0),
			"The same equipped weapon independently changes real damage to the civilian transport")
		var cold := Flight.new()
		var written := Session.save_state(pilot.snapshot(), SAVE)
		var resumed := cold.restore(Session.load_state(SAVE))
		if not check(written == OK and resumed
			and _same_raid(cold.ambient.snapshot(), pilot.ambient.snapshot()) and cold.ambient_status().variant == role,
			"Full disk restart preserves this system's loadout, accumulated damage and long or short reload"): continue
		if not check(_until(cold, func() -> bool: return not cold.combat.projectile_status().is_empty(), 4.0),
			"A subsequent real hostile salvo creates the role's guided projectile"): continue
		check(bool(cold.combat.projectile_status().hardened) == screened,
			"The guided warhead carries the role's real equipment protection flag")
		var stopped := cold.use_ecm()
		check(stopped != screened and cold.combat.projectile_status().is_empty() != screened,
			"Purchased basic ECM stops the light projectile but cannot defeat the protected heavy warhead")
		var missile_test := _flight_to_raid(system)
		if not check(missile_test != null, "Prepare a separate physical targeting run for the reaction equipment"): continue
		target = missile_test.ambient_status()
		missile_test.position = target.position + Vector3.BACK * 179.0
		missile_test.velocity = target.velocity
		_aim(missile_test, target.position)
		check(missile_test.select_combat_contact(target.id) and missile_test.launch_missile(target.id)
			and bool(missile_test.ambient_status().missile_defence) != screened,
			"The flanker detects a real missile at 179 m while the short-range screened defender does not")
	check(formations.has(Catalog.VELAR_SYSTEM) and formations.has(Catalog.FRINGE_SYSTEM)
		and float(formations[Catalog.VELAR_SYSTEM]) > float(formations[Catalog.FRINGE_SYSTEM]) + 25.0,
		"Separate systems present visibly different wide cover and tight screening formations")

func _test_shield_and_migration() -> void:
	var pilot := _flight_to_raid(Catalog.FRINGE_SYSTEM)
	if not check(pilot != null, "Reach the independent protected raid through normal travel"): return
	var target := pilot.ambient_status()
	_aim(pilot, target.position)
	if not check(target.shield == 24.0 and pilot.select_combat_contact(target.id) and pilot.fire_action()
		and pilot.ambient_status().shield == 0.0 and pilot.ambient_status().hull == 100.0,
		"The civilian raider's real shield consumes the first player pulse before any hull damage"): return
	var cold := Flight.new()
	check(Session.save_state(pilot.snapshot(), SAVE) == OK and cold.restore(Session.load_state(SAVE))
		and cold.ambient_status().shield == 0.0 and cold.ambient_status().hull == 100.0,
		"Cold reload cannot refill the independently depleted enemy shield")
	_until(cold, func() -> bool: return cold.combat.fire_denial(cold.orbit_time).is_empty(), 1.0)
	_aim(cold, cold.ambient_status().position)
	check(cold.fire_action() and cold.ambient_status().hull == 76.0,
		"A following ordinary pulse damages the exposed hull without a duplicate absorption")
	var legacy := _flight_to_raid(Catalog.VELAR_SYSTEM)
	if not check(legacy != null, "Reach an old-format active-raid checkpoint after ordinary travel"): return
	var old := legacy.snapshot()
	old.schema = 73
	var upgraded := Flight.new()
	if not check(upgraded.restore(old) and upgraded.ambient_status().name == "Рейдер «Галс»"
		and not upgraded.ambient_status().has("variant") and upgraded.ambient.snapshot().has("legacy_raids"),
		"Upgrading an old active cycle preserves its original actor, formation and equipment"): return
	var migrated := upgraded.snapshot()
	var again := Flight.new()
	check(Session.save_state(migrated, SAVE) == OK and again.restore(Session.load_state(SAVE))
		and again.ambient.snapshot().legacy_raids == migrated.ambient.legacy_raids
		and not again.ambient_status().has("variant"), "The active legacy-cycle marker survives the first new-schema disk restart")
	var current := Civilian._cycle(again.system_id, again.orbit_time)
	again.position = OPEN
	again.velocity = Vector3.ZERO
	again.change_throttle(-1.0)
	var next_raid := float(current + 1) * Civilian.PERIOD + float(again.system_id) * Civilian.SECTOR_OFFSET + 40.3
	again.update(next_raid - again.orbit_time, Vector2.ZERO, 0.0, false, false)
	check(again.ambient_status().variant == Civilian.FLANKER,
		"Only the following independent cycle gains the new loadout after an old encounter finishes")
	var next_cold := Flight.new()
	check(Session.save_state(again.snapshot(), SAVE) == OK and next_cold.restore(Session.load_state(SAVE))
		and next_cold.ambient_status().variant == Civilian.FLANKER
		and next_cold.ambient.snapshot().legacy_raids == migrated.ambient.legacy_raids,
		"A rolled-over legacy marker remains loadable and cannot reset the following cycle back to an old actor")
	var forged := migrated.duplicate(true)
	forged.schema = 73
	check(not Flight.new().restore(forged), "An older schema cannot inject the new migration control map")
	var state := upgraded.ambient.snapshot()
	var guard := Civilian.new()
	check(guard.restore(state, upgraded.orbit_time), "Prepare a valid loaded legacy-cycle marker")
	for key: String in ["0", "01", "99"]:
		var bad := state.duplicate(true)
		bad.legacy_raids[key] = 1
		var baseline := guard.snapshot()
		check(not guard.restore(bad, upgraded.orbit_time) and guard.snapshot() == baseline,
			"A forged marker for an unsupported or noncanonical system is rejected atomically")
	var future := state.duplicate(true)
	future.legacy_raids["1"] = current + 1
	check(not guard.restore(future, upgraded.orbit_time), "Future cycles cannot be selected by a persisted legacy marker")
	var old_defeat := float(Catalog.FRINGE_SYSTEM) * Civilian.SECTOR_OFFSET + Civilian.PERIOD + 40.3
	var historic := {"raider_damage": {"2": {"cycle": 1, "damage": 100.0, "defeated": old_defeat}},
		"engaged_system": -1, "engaged_cycle": -1, "next_attack": 0.0}
	for phase: float in [80.0, Civilian.PERIOD + 10.0]:
		var loaded_at := float(Catalog.FRINGE_SYSTEM) * Civilian.SECTOR_OFFSET + Civilian.PERIOD + phase
		var past := Civilian.new()
		check(past.restore(historic, loaded_at, true, false) and past.snapshot().legacy_raids["2"] == 1,
			"A completed classic victory remains valid after its retreat or after the next cycle begins")
		check(Civilian.new().restore(past.snapshot(), loaded_at),
			"Reloading the migrated completed record never reinterprets its old 100-hull target as a 124-point shielded target")
	var zero := Flight.new()
	var zero_raw := zero.snapshot()
	zero_raw.schema = 73
	var zero_cold := Flight.new()
	check(zero_cold.restore(zero_raw) and not zero_cold.ambient.snapshot().has("legacy_raids"),
		"The unchanged initial cycle requires no migration marker or expanded save shape")

func _test_early_rescue() -> void:
	for system: int in [Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM]:
		var pilot := _flight_to_raid(system)
		if not check(pilot != null, "Reach a separate varied raid to verify rescue and formation release"): continue
		var remaining := 6 if system == Catalog.FRINGE_SYSTEM else 5
		for shot in range(remaining):
			var target := pilot.ambient_status()
			_aim(pilot, target.position)
			var escort := _contact(pilot, "patrol")
			var epoch := pilot.orbit_time
			if not check(pilot.fire_action(), "The player pulse hits the actual selected varied hostile"): break
			if not pilot.ambient_status().hostile:
				var after := _contact(pilot, "patrol")
				check(Vector3(after.position).distance_to(escort.position) < 0.005
					and Vector3(after.velocity).distance_to(escort.velocity) < 0.01 and pilot.orbit_time == epoch,
					"Early rescue releases the formation at its exact current pose and velocity")
				var cold := Flight.new()
				check(Session.save_state(pilot.snapshot(), SAVE) == OK and cold.restore(Session.load_state(SAVE))
					and not cold.ambient_status().hostile,
					"The defeated varied actor, including a 124-point shielded target, stays defeated after disk reload")
				break
			_until(pilot, func() -> bool: return pilot.combat.fire_denial(pilot.orbit_time).is_empty(), 1.0)
		check(not pilot.ambient_status().hostile, "The independent rescue finishes through normal player combat")

func _flight_to_raid(system: int) -> Flight:
	var pilot := Flight.new()
	pilot.credits = 4000
	if not pilot.service_action("combat_shield") or not pilot.service_action("combat_launcher") \
		or not pilot.service_action("combat_missile_dart") or not pilot.service_action("combat_ecm") \
		or not pilot.plan_jump(system) or not Fixture.depart(pilot): return null
	_aim(pilot, pilot.position + Vector3.BACK)
	pilot.change_throttle(0.18)
	if not _until(pilot, func() -> bool: return pilot.jump_status(system).ok, 25.0) or not pilot.start_jump() \
		or not _until(pilot, func() -> bool: return pilot.system_id == system, 8.0): return null
	pilot.change_throttle(-1.0)
	pilot.position = OPEN
	pilot.velocity = Vector3.ZERO
	var cycle := maxi(1, Civilian._cycle(system, pilot.orbit_time) + 1)
	var epoch := float(cycle) * Civilian.PERIOD + float(system) * Civilian.SECTOR_OFFSET + 40.3
	pilot.update(epoch - pilot.orbit_time, Vector2.ZERO, 0.0, false, false)
	var target := pilot.ambient_status()
	if not target.hostile: return null
	pilot.position = target.position + Vector3.UP * 100.0
	pilot.velocity = target.velocity
	_tick(pilot)
	return pilot if pilot.ambient_status().danger else null

func _contact(pilot: Flight, role: String) -> Dictionary:
	for contact: Dictionary in pilot.traffic_contacts():
		if contact.get("ambient", false) and contact.role == role: return contact
	return {}

func _same_raid(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["engaged_system", "engaged_cycle", "raider_damage", "legacy_raids"]:
		if a.get(key) != b.get(key): return false
	if absf(float(a.next_attack) - float(b.next_attack)) > 1e-9: return false
	var x: Dictionary = a.get("escort_support", {})
	var y: Dictionary = b.get("escort_support", {})
	return x.get("system") == y.get("system") and x.get("cycle") == y.get("cycle") \
		and absf(float(x.get("ready_at", 0.0)) - float(y.get("ready_at", 0.0))) <= 1e-9

func _aim(pilot: Flight, point: Vector3) -> void:
	var direction := pilot.position.direction_to(point)
	pilot.yaw = atan2(-direction.x, -direction.z)
	pilot.pitch = asin(direction.y)

func _tick(pilot: Flight) -> void:
	pilot.update(STEP, Vector2.ZERO, 0.0, false, false)

func _until(pilot: Flight, reached: Callable, seconds: float) -> bool:
	for _frame in range(ceili(seconds / STEP)):
		if reached.call(): return true
		_tick(pilot)
	return reached.call()

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok: failures.append(label)
	return ok

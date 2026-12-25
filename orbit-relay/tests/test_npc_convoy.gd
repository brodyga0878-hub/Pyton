extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Text := preload("res://scripts/flight_text.gd")
const Sol := Traffic.Catalog.SOLAR_SYSTEM
var checks := 0
var failures := 0

func _initialize() -> void:
	_plans()
	_all_ports()
	_player_intervention()
	_diversion()
	_escort_intercept()
	_legacy()
	print("NPC convoy tactics: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))


func _plans() -> void:
	var counts := {}
	var targets := {}
	var moves := {}
	for shift in range(160):
		var plan := Traffic._new_encounter(Sol, shift, [])
		counts[plan.reason] = int(counts.get(plan.reason, 0)) + 1
		var loaded := plan.sample("trader", 40.0)
		var trader := plan.sample("trader", plan.leave)
		var raider := plan.sample("raider", plan.leave)
		var hull := Traffic.Npc.Fit.ship(Traffic.Npc.plan(Sol, shift, "raider").model)
		var mass: int = Traffic.Npc.plan(Sol, shift, "raider").mass
		_expect(raider.cargo + mass <= hull.mass + hull.capacity and raider.cargo >= 0, "Cargo fits the attacker's actual hull")
		if plan.reason == "lost":
			_expect(trader.hull == 0.0 and trader.cargo == 0, "A destroyed hold does not deliver its cargo")
		else:
			_expect(loaded.cargo == trader.cargo + raider.cargo and (raider.cargo > 0) == (plan.reason == "loot"), "Conservation on transfer")
		var aim_ok := true
		var struck := 0.0
		for volley: Dictionary in plan.volleys:
			var source := plan.sample(volley.from, volley.time)
			var victim := plan.sample(volley.to, volley.time)
			var beam: Vector3 = victim.position - source.position
			if beam.length() > Traffic.Convoy.MAX_RANGE or Vector3(source.forward).dot(beam.normalized()) <= 0.5 or volley.time > plan.leave:
				aim_ok = false
			if volley.to == "trader":
				struck += float(volley.damage)
			targets[volley.to] = true
		_expect(aim_ok, "Range, facing and fuel checks")
		_expect(is_equal_approx(trader.hull, clampf(100.0 + loaded.shield - struck, 0.0, 100.0)), "Shields absorb fire before the hull")
		for role: String in Traffic.Convoy.ROLES:
			var at := plan.sample(role, 44.25)
			moves[at.mode] = true
			var before := plan.sample(role, 44.245)
			var after := plan.sample(role, 44.255)
			var speed: Vector3 = (after.position - before.position) / 0.01
			_expect(speed.distance_to(at.velocity) < 0.04, "Interpolate position and its derivative together")
	_expect(counts.size() >= 4 and counts.has("fuel") and counts.has("loot") and counts.has("lost"), "Different outcomes from actual fittings and approach")
	_expect(targets.size() == 3 and moves.size() >= 3, "The escort and the transport can both become targets")
	print("Sol · first 160 encounters ", counts)


func _all_ports() -> void:
	var sim := Flight.new()
	var orbits := 0
	var ground := 0
	for system: int in Traffic.Catalog.DosFlight.Index.all_systems:
		if not Traffic._historical_lane(system) or Traffic.Catalog.ports_for(system).is_empty():
			continue
		sim.system_id = system
		sim.cartography.mark_discovered(system, 0.0)
		sim.orbit_time = 46.5
		var port := Traffic._anchor(sim)
		if not _expect(port >= 0, "Every charted non-pirate port system has a lane %d" % system):
			continue
		if Traffic.Ground.is_port(port): ground += 1
		else: orbits += 1
		var ships := sim.ambient.contacts(sim)
		_expect(ships.size() == 3 and ships.all(func(row: Dictionary) -> bool:
			return row.has("tactic") and row.position.is_finite() and row.velocity.is_finite()), "Live local formation %d" % system)
		_expect(sim.ambient.snapshot().size() == 4, "Inspecting routes creates no saved histories")
	_expect(orbits > 0 and ground > 0, "Both rotating and orbital lanes")
	print("Convoy anchors · orbital %d · surface %d" % [orbits, ground])


func _player_intervention() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim._advance_world_calendar(2.0 * Traffic.PERIOD + 43.5)
	var enemy := sim.ambient.status(sim)
	sim.position = enemy.position + Vector3.UP * 74.0
	var before := Traffic._by_role(sim.ambient.contacts(sim), "trader")
	var hit := sim.ambient.missile_hit(sim, enemy.id, 76.0 + enemy.shield)
	var rescued := Traffic._by_role(sim.ambient.contacts(sim), "trader")
	_expect(hit.event == "ambient_fire" and sim.ambient.status(sim).phase == "retreat", "Damaged raider decides to flee")
	_expect(before.position.is_equal_approx(rescued.position) and before.velocity.is_equal_approx(rescued.velocity), "No teleport or speed jump when saved")
	var cold := Flight.new()
	var file := "user://convoy.zip"
	if not _expect(Session.new().export_report(sim.snapshot(), file).ok and Import.load_report(file, cold.restore) == OK, "Restore tactical withdrawal from actual ZIP"):
		return
	cold._advance_world_calendar(14.0)
	var safe := Traffic._by_role(cold.ambient.contacts(cold), "trader")
	var stolen := Traffic._by_role(Traffic.new().contacts(cold), "trader")
	_expect(safe.hull > stolen.hull and safe.outfit.cargo == stolen.outfit.cargo + 4 and stolen.tactic == "loot", "Intervention prevents the later transfer")
	var ordinary := Traffic.new().contacts(cold)
	var attack := Traffic._by_role(ordinary, "raider")
	_expect(attack.outfit.cargo == 4 and is_equal_approx(attack.outfit.mass, Traffic.Npc.current(Sol, 2, "raider", 57.5).mass + 4), "Weight really moved to pirate hold")
	_expect(cold.ambient.contacts(cold) == cold.ambient.contacts(cold), "Rendering is idempotent")
	cold._advance_world_calendar(4.0 * Traffic.PERIOD)
	var late := cold.ambient.contacts(cold)
	_expect(Traffic._by_role(late, "trader").is_empty() and Traffic._by_role(late, "patrol").tactic == "lost", "Offscreen loss on a later sortie")
	var watch := Traffic._by_role(late, "patrol")
	cold.position = watch.position + Vector3.UP * 120.0
	Text.set_language(0)
	_expect(cold.comms_action("report", watch.id) and cold.comms_status(watch.id).receipt.contains("Транспорт уничтожен"), "Real radio reports the loss")
	Text.set_language(1)
	_expect(cold.comms_action("report", watch.id) and cold.comms_status(watch.id).receipt.contains("Transport destroyed"), "English radio")
	Text.set_language(0)


func _diversion() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim._advance_world_calendar(Traffic.PERIOD + 40.125)
	sim.position = sim.ambient.status(sim).position + Vector3.UP * 74.0
	_expect(sim.ambient.step(sim, 0.1).get("event") == "ambient_engaged", "Pilot draws attention")
	sim._advance_world_calendar(Traffic.FIRST_ATTACK_DELAY)
	sim.position = sim.ambient.status(sim).position + Vector3.UP * 74.0
	var result := sim.ambient.step(sim, 0.1)
	if not _expect(result.get("event") == "ambient_enemy_hit", "Raider fires on the pilot"):
		return
	var snap := sim.ambient.snapshot()
	var plan := sim.ambient._encounter(Sol, 1)
	_expect(plan.volleys != Traffic._new_encounter(Sol, 1, []).volleys, "Switching targets suppresses fire on the convoy")
	var loaded := Traffic.new()
	_expect(loaded.restore(JSON.parse_string(JSON.stringify(snap)), sim.orbit_time) and loaded._encounter(Sol, 1).volleys == plan.volleys, "Regenerate the identical decisions after a cold read")
	var key := str(Sol)
	var baseline := loaded.snapshot()
	for bad: Variant in [[43.125, 43.125], [41], [99], [], ["43"]]:
		var broken := sim.ambient.snapshot()
		broken.sorties[key].divert = bad
		_expect(not loaded.restore(broken, sim.orbit_time) and loaded.snapshot() == baseline, "Reject forged salvo history atomically")
	var attack := sim.ambient.status(sim)
	var damage := sim.ambient.missile_hit(sim, attack.id, 106.0 + attack.shield)
	_expect(damage.get("event") == "ambient_victory" and loaded.restore(sim.ambient.snapshot(), sim.orbit_time) and not loaded.status(sim).hostile, "No resurrection after the pilot destroys the raider")


func _escort_intercept() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim._advance_world_calendar(42.375)
	var first := sim.ambient.status(sim)
	var hit := sim.ambient.missile_hit(sim, first.id, 65.0 + first.shield)
	_expect(hit.get("ok", false) and sim.ambient.status(sim).phase == "attack", "A non-critical hit does not trigger an immediate escape")
	sim._advance_world_calendar(2.0)
	var fleeing := sim.ambient.status(sim)
	_expect(fleeing.phase == "retreat" and fleeing.hull < 35.0, "An autonomous escort volley tips the fight")
	sim._advance_world_calendar(2.0 / 3.0)
	var allies := Traffic._by_role(sim.ambient.contacts(sim), "trader")
	var final := sim.ambient.missile_hit(sim, first.id, 120.0)
	_expect(final.get("event") == "ambient_victory" and allies == Traffic._by_role(sim.ambient.contacts(sim), "trader"), "A hit on the fleeing ship does not restart the escape manoeuvre")
	var copy := Traffic.new()
	_expect(copy.restore(JSON.parse_string(JSON.stringify(sim.ambient.snapshot())), sim.orbit_time) and not copy.status(sim).hostile, "Reload a fractional-time defeat")
	var invalid := sim.ambient.snapshot()
	invalid.raider_damage[str(Sol)].impact = 46.0
	_expect(not copy.restore(invalid, sim.orbit_time), "A future steering decision cannot be imported")


func _legacy() -> void:
	var traffic := Traffic.new()
	var saved := traffic.snapshot()
	saved.raider_damage[str(Sol)] = {"cycle":0, "damage":24.0, "defeated":-1.0}
	_expect(traffic.restore(saved, 44.0) and not traffic._autonomous(Sol, 0) and traffic._autonomous(Sol, 1), "Existing 0.160 battle stays on its original route for a single cycle")
	saved.raider_damage.clear()
	for i in range(50):
		if Traffic.Npc.plan(Sol, i, "raider").missiles > 0:
			saved["sorties"] = {str(Sol):{"cycle":i, "spent":1, "withdraw":-1.0}}
			_expect(traffic.restore(saved, i * Traffic.PERIOD + 44.0) and not traffic._autonomous(Sol, i), "An earlier salvo needs no retroactive targeting history")
			break


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		if failures < 10: printerr(label)
		failures += 1
	return condition

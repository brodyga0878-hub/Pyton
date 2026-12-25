extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Npc := Traffic.Npc
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	var aim := Npc.intercept(Vector3.ZERO, Vector3.RIGHT * 80, Vector3.UP * 30, 50.0, 3.0)
	_check(aim.is_equal_approx(Vector3(80, 60, 0)), "Lead a transverse target")
	_check(Npc.intercept(Vector3.ZERO, Vector3.RIGHT * 80, Vector3.RIGHT * 50, 50.0, 3.0) == Vector3.INF, "No solution")
	_check(Npc.intercept(Vector3.ZERO, Vector3.RIGHT * 80, Vector3.LEFT * 50, 50.0, 3.0).is_equal_approx(Vector3.RIGHT * 40), "Closing head on")
	_check(Npc.intercept(Vector3.ZERO, Vector3.RIGHT * 80, Vector3.ZERO, 50.0, 1.0) == Vector3.INF, "Expired before impact")
	var cases := []
	for cycle in range(600):
		var fit := Npc.plan(Flight.Catalog.SOLAR_SYSTEM, cycle, "raider")
		if fit.leave < 52.0 or fit.missiles > 1 or fit.missile_type in cases:
			continue
		cases.append(fit.missile_type)
		_encounter(cycle, fit)
		if cases.size() == 4:
			break
	_check(cases.size() == 4, "Unarmed rails, KL760, LV111 and NN500")
	print("NPC tactics: %d checks, %d failures" % [checks, failures])
	quit(int(failures != 0))

func _encounter(cycle: int, fit: Dictionary) -> void:
	var f := Flight.new()
	f.start_solar_voyage()
	f._advance_world_calendar(cycle * Traffic.PERIOD + 40.1)
	var raider := f.ambient.status(f)
	f.position = raider.position + Vector3.UP * 74
	f.velocity = Vector3.RIGHT * 4
	_check(f.ambient.step(f, 0.1).get("event") == "ambient_engaged", "Sight raider")
	var shot := {}
	for volley in range(2):
		f._advance_world_calendar(f.ambient._next_attack - f.orbit_time)
		f.position = f.ambient.status(f).position + Vector3.UP * 74
		shot = f.ambient.step(f, 0.1)
		if shot.get("event") == "ambient_support_hit":
			f._advance_world_calendar(f.ambient._next_attack - f.orbit_time)
			f.position = f.ambient.status(f).position + Vector3.UP * 74
			shot = f.ambient.step(f, 0.1)
		if not _check(shot.get("missile_type") == fit.missile_type, "Class from the equipped rail " + str(shot)):
			return
		f._apply_ambient_result(shot)
	_check(f.combat.projectile_status().is_empty() == (fit.missiles == 0), "Actual launch depends on racks")
	if fit.missiles > 0:
		var projectile := f.combat.projectile_status()
		_check(projectile.get("hardened") == (fit.missile_type >= 3), "ECM resistance from missile type")
		_check(projectile.get("velocity", Vector3.ZERO).x > 0.0, "Aimed ahead")
		_check(f.ambient.status(f).outfit.missiles == 0, "A fired missile leaves its rack")
		f.ambient.interrupt()
		_check(f.ambient.status(f).outfit.missiles == 0, "No refill on disengagement")
		var file := "user://sortie.zip"
		var reloaded := Flight.new()
		_check(Session.new().export_report(f.snapshot(), file).ok and Import.load_report(file, reloaded.restore) == OK
			and reloaded.ambient.status(reloaded).outfit.missiles == 0, "Reload spent rail and airborne missile")
		var invalid := f.ambient.snapshot()
		invalid.sorties[str(f.system_id)].spent = 2
		_check(not Traffic.new().restore(invalid, f.orbit_time), "Reject impossible salvo")
		f.combat._projectile.clear()
		_check(not f.ambient.launch(f, shot), "Cannot fire an empty rail")
	var hit := f.ambient.missile_hit(f, raider.id, 76.0 + raider.get("shield", 0.0))
	_check(hit.event == "ambient_fire" and f.ambient.status(f).phase == "retreat" and not f.ambient.in_danger(f), "Wounded raider withdraws alive")
	var stored := f.ambient.snapshot()
	var cold := Traffic.new()
	_check(cold.restore(JSON.parse_string(JSON.stringify(stored)), f.orbit_time) and cold.status(f).phase == "retreat", "Retreat survives save")
	f.orbit_time += Traffic.PERIOD
	_check(cold.status(f).outfit.missiles == Npc.plan(f.system_id, cycle + 1, "raider").missiles, "Next sortie gets its own load")

func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok

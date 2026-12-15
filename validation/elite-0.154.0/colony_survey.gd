extends SceneTree
## Pass -- /absolute/path/colony-day.json. The two branches share a real
## opening flight to Miackce and differ only by a sequence of dock deliveries.
## A third, uninvolved pilot stays at home as an independent control.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Start := preload("res://scripts/thargoid_voyage.gd")
const Civ := preload("res://scripts/thargoid_civilization.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const STEP := 1.0 / 60.0
const ROUNDS := 288
const BERTH := C.FIRST_THARGOID_SITE
const STAGES := ["outpost", "shipyard", "city"]
const CHECKPOINTS := [3, 24, 72, 144, 288]
var checks := 0
var errors: Array[String] = []
var report := {}
var prefix := []
var initial := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0].get_extension().to_lower() != "json":
		printerr("Supply -- /absolute/path/colony-day.json")
		quit(2)
		return
	_run()
	_check(report.has("comparison"), "The survey must reach the final comparison")
	report.checks = checks
	report.errors = errors
	var file := FileAccess.open(args[0], FileAccess.WRITE)
	if not file:
		printerr("Cannot write ", args[0])
		quit(2)
		return
	file.store_string(JSON.stringify(report, "  ", true, true) + "\n")
	file.close()
	print("Colony comparison ", JSON.stringify(report.get("comparison", {})))
	for problem: String in errors:
		printerr(problem)
	print("Colony survey: %d checks, %d failures." % [checks, errors.size()])
	quit(int(not errors.is_empty()))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		errors.append(label)
	return ok


func _run() -> void:
	report = {"version": ProjectSettings.get_setting("application/config/version"), "schema": Flight.SAVE_SCHEMA,
		"rounds": ROUNDS, "step_seconds": Civ.SHIFT, "duration": ROUNDS * Civ.SHIFT,
		"scope": "Desktop Godot. Identical Quwaack flight, docked pilot with or without crystal deliveries. " +
			"World calendar at every five-minute boundary. Separate no-flight control and live ZIP continuations."}
	var f := Start.create()
	if not _check(f != null and report.version == "0.154.0" and Flight.SAVE_SCHEMA == 92
			and f.orbit_time == 0.0 and f.system_id == Start.QUWAACK, "Fresh Quwaack start"):
		return
	initial = f.thargoids.stock.duplicate()
	report.starting_stock = initial
	prefix.append(_measure(f, 0))
	if not _outbound(f):
		return
	var bytes := Session._state_bytes(f.snapshot())
	var aid := Flight.new()
	if not _check(not bytes.is_empty() and aid.restore(Session._parse_save(bytes))
			and aid.snapshot() == f.snapshot(), "Duplicate the actual arrival without changing the pilot"):
		return
	report.autonomous = _study(f, false)
	if not errors.is_empty():
		return
	report.assisted = _study(aid, true)
	if not errors.is_empty():
		return
	_compare_runs()


func _fly(f: Flight, target: int) -> bool:
	if not f.select_target(target):
		return false
	f.set_autopilot(true)
	for tick in range(60 * 200):
		if not f.autopilot:
			return true
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _outbound(f: Flight) -> bool:
	var moon := -1
	for site: int in C.mines_for(Start.QUWAACK):
		if C.site(site).kind == "moon" and C.site(site).resource == "crystal":
			moon = site
	if not _check(moon >= 0 and f.scan_galaxy() and f.system_known(Start.MIACKCE)
			and _fly(f, moon) and f.landed_site == moon and f.mine_action(), "Land and deploy the rig at Quwaack"):
		return false
	var reserve := f.mining.reserve_at(moon)
	f.update(25.0, Vector2.ZERO, 0.0, false, false)
	if not _check(f.mine_action(), "Recall the rig"):
		return false
	f.update(5.0, Vector2.ZERO, 0.0, false, false)
	var cargo := f.mining.cargo_amount("crystal")
	if not _check(cargo > 0 and reserve - f.mining.reserve_at(moon) == cargo and f.dock_action()
			and f.plan_jump(Start.MIACKCE), "Real cargo depletion, launch and destination selection"):
		return false
	var fuel := f.ship.active_jump_fuel()
	var fare := f.jump_tariff(f.system_id, Start.MIACKCE)
	f.change_throttle(0.18)
	for tick in range(60 * 30):
		if f.jump_status(Start.MIACKCE).ok:
			break
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _check(f.start_jump(), "Begin the jump to Miackce"):
		return false
	for tick in range(60 * 15):
		if f.system_id == Start.MIACKCE:
			break
		f.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _check(f.system_id == Start.MIACKCE and fare > 0 and f.ship.active_jump_fuel() == fuel - fare
			and f.orbit_time < Civ.SHIFT and not f.station_operational(BERTH), "Reach Miackce before construction"):
		return false
	for step in [1, 2]:
		_tick(f, step)
		prefix.append(_measure(f, step))
	if not _check(f.station_operational(BERTH) and _fly(f, BERTH) and f.docked == BERTH
			and f.orbit_time < 3.0 * Civ.SHIFT and f.station_services_available()
			and f.mining.cargo_amount("crystal") == cargo, "Dock at the new outpost before the third shift"):
		return false
	report.flight = {"moon": C.site(moon).name, "mine": moon, "reserve_before": reserve,
		"reserve_after": f.mining.reserve_at(moon), "crystals": cargo, "jump_fuel_spent": fare,
		"berth": BERTH, "arrival_seconds": f.orbit_time, "hull": f.ship.hull, "credits": f.credits}
	return true


func _tick(f: Flight, step: int) -> void:
	f._advance_world_calendar(step * Civ.SHIFT - f.orbit_time)
	if f.docked >= 0:
		f._hold_docked_pose()


func _measure(f: Flight, step: int) -> Dictionary:
	var civ := f.thargoids
	var totals := {"ore": 0, "ice": 0, "crystal": 0}
	for key: String in civ.mined:
		var id := int(key)
		var site := C.site(id)
		var remaining := f.mining.reserve_at(id)
		_check(remaining >= Civ.RESERVE and int(site.reserve) - remaining == civ.mined[key],
			"Depletion differs from actual deposit %d at step %d" % [id, step])
		totals[site.resource] += civ.mined[key]
	var population := 0
	var upgrades := 0
	for i in range(civ.levels.size()):
		var tier: int = civ.levels[i]
		var residents: int = civ.population[i]
		_check(residents >= 0 and residents <= Civ.CAPACITY[tier] and (tier == 0) == (residents == 0),
			"Population beyond capacity at colony %d, step %d" % [i, step])
		population += residents
		upgrades += tier
	_check(f.orbit_time == step * Civ.SHIFT and civ.snapshot().clock == step
			and civ.fleet == Civ.STARTING_CRAFT + upgrades, "Clock and fleet at step %d" % step)
	return {"shift": step, "levels": civ.levels.duplicate(), "residents": civ.population.duplicate(),
		"population": population, "fleet": civ.fleet, "trust": civ.trust, "budget": civ.budget,
		"mined": totals, "stock": civ.stock.duplicate()}


func _reopen(f: Flight, assisted: bool, step: int, observations: Array) -> Flight:
	var bytes := Session._state_bytes(f.snapshot())
	var json := Flight.new()
	var zip := Flight.new()
	var path := "user://colony-survey-%s-%d.zip" % ["aid" if assisted else "auto", step]
	var result := Session.new().export_report(f.snapshot(), path)
	if not _check(not bytes.is_empty() and json.restore(Session._parse_save(bytes))
			and result.ok and result.flight_state_source == "live"
			and Import.load_report(path, zip.restore) == OK and f.snapshot() == zip.snapshot()
			and f.snapshot() == json.snapshot() and f.thargoid_status() == zip.thargoid_status(),
			"Reopen both JSON and ZIP at shift %d" % step):
		return null
	observations.append({"shift": step, "json_bytes": bytes.size(), "zip_bytes": FileAccess.get_file_as_bytes(path).size(),
		"sha256": JSON.stringify(f.snapshot(), "", true, true).sha256_text()})
	return zip


func _study(f: Flight, assisted: bool) -> Dictionary:
	var count := f.mining.cargo_amount("crystal") if assisted else 0
	var wallet := f.credits
	var budget := f.thargoids.budget
	var tariff := f.repair_unit_price()
	for n in range(count):
		if not _check(f.thargoid_action("deliver", BERTH) and f.thargoids.trust == n + 1
				and f.mining.cargo_amount("crystal") == count - n - 1, "Consume exactly one crystal per delivery"):
			return {}
	var paid := f.credits - wallet
	if not _check(paid == count * Civ.PRICES.crystal and budget - f.thargoids.budget == paid
			and (not assisted or not f.thargoid_action("deliver", BERTH)), "Pilot payments and faction debit match"):
		return {}
	var result := {"deliveries": count, "paid": paid, "repair_before": tariff, "repair_after": f.repair_unit_price(),
		"timeline": prefix.duplicate(true), "checkpoints": [], "continued_shifts": 0}
	var mirror: Flight
	for step in range(3, ROUNDS + 1):
		_tick(f, step)
		result.timeline.append(_measure(f, step))
		if mirror != null:
			_tick(mirror, step)
			_check(mirror.thargoids.snapshot() == f.thargoids.snapshot() and mirror.thargoid_status() == f.thargoid_status()
					and mirror.mining.snapshot() == f.mining.snapshot() and mirror.credits == f.credits,
					"ZIP continuation differs at shift %d" % step)
			result.continued_shifts += 1
		if step in CHECKPOINTS:
			mirror = _reopen(f, assisted, step, result.checkpoints)
		if not errors.is_empty():
			return {}
	result.final = result.timeline[-1]
	result.deposits = _deposits(f)
	result.colonies = _milestones(f, result.timeline)
	result.balance = _balance(result.final, count)
	return result


func _deposits(f: Flight) -> Array:
	var result := []
	for key: String in f.thargoids.mined:
		var id := int(key)
		var site := C.site(id)
		result.append({"id": id, "system": C.system(C.system_of_site(id)).name, "site": site.name,
			"resource": site.resource, "initial": site.reserve, "drawn": f.thargoids.mined[key],
			"remaining": f.mining.reserve_at(id)})
	return result


func _milestones(f: Flight, timeline: Array) -> Array:
	var colonies := []
	for i in range(C.THARGOID_SYSTEMS.size()):
		var system: int = C.THARGOID_SYSTEMS[i]
		var port := C.FIRST_THARGOID_SITE + i
		var row := {"system": system, "name": C.system(system).name, "port": port,
			"population": f.thargoids.population[i], "outpost": 0, "shipyard": 0, "city": 0}
		var last := 0
		for point: Dictionary in timeline:
			var tier: int = point.levels[i]
			if tier == last:
				continue
			_check(tier == last + 1, "Skipped or reversed construction at " + str(row.name))
			row[STAGES[tier - 1]] = point.shift
			last = tier
		row["outpost_to_shipyard"] = row.shipyard - row.outpost if row.shipyard else null
		row["shipyard_to_city"] = row.city - row.shipyard if row.city else null
		colonies.append(row)
	return colonies


func _balance(final: Dictionary, delivered: int) -> Dictionary:
	var used := {"alloys": 0, "ice": 0, "crystal": 0}
	for level: int in final.levels:
		for phase in range(level):
			used.alloys += Civ.COSTS[phase][0] + 2
			used.ice += Civ.COSTS[phase][1] + 1
			used.crystal += Civ.COSTS[phase][2]
	var smelted := int(final.stock.alloys) + int(used.alloys) - int(initial.alloys)
	_check(smelted >= 0 and initial.ore + final.mined.ore == final.stock.ore + smelted * 2,
		"Ore converted into alloys without unexplained production")
	_check(initial.ice + final.mined.ice == final.stock.ice + used.ice,
		"Ice balance including fleet and settlements")
	_check(initial.crystal + final.mined.crystal + delivered == final.stock.crystal + used.crystal,
		"Crystal balance including pilot deliveries")
	return {"alloys_produced": smelted, "ore_converted": smelted * 2, "construction": used}


func _compare_runs() -> void:
	var home := Flight.new()
	var base: Dictionary = report.autonomous
	var aid: Dictionary = report.assisted
	var first_difference := -1
	for step in range(ROUNDS + 1):
		if step > 0:
			_tick(home, step)
		_check(_measure(home, step) == base.timeline[step], "Uninvolved home pilot differs at shift %d" % step)
		if first_difference < 0 and base.timeline[step].levels != aid.timeline[step].levels:
			first_difference = step
		if not errors.is_empty():
			return
	var shifts := {}
	for run: String in ["autonomous", "assisted"]:
		var points: Array = report[run].timeline
		var city := -1
		var full := -1
		for point: Dictionary in points:
			if city < 0 and point.levels.count(Civ.MAX_LEVEL) == C.THARGOID_SYSTEMS.size():
				city = point.shift
			if full < 0 and point.population == C.THARGOID_SYSTEMS.size() * Civ.CAPACITY[Civ.MAX_LEVEL]:
				full = point.shift
		shifts[run] = {"all_cities": city, "full_population": full, "population": points[-1].population,
			"fleet": points[-1].fleet, "mined": points[-1].mined}
	report.comparison = {"results": shifts, "first_different_building_shift": first_difference,
		"home_control_matches": ROUNDS + 1, "continued_shifts_checked": base.continued_shifts + aid.continued_shifts,
		"zip_json_pairs": base.checkpoints.size() + aid.checkpoints.size()}

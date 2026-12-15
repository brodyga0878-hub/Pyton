extends SceneTree
## -- /absolute/Elite-0.154.0-Thargoids.zip /absolute/diplomacy-day-apk.json
## Start from a public save, not a synthetic state. Every run shares the
## same arrival and the same twelve paid deliveries to Miackce.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Civ := preload("res://scripts/thargoid_civilization.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Treaties := preload("res://scripts/thargoid_diplomacy.gd")
const Economy := preload("res://scripts/port_economy.gd")
const PILOT_HASH := "2c3a7fd54c076e833383b21aa15755e5d2a632aa1f646714499fced4bde3e3bf"
const BERTH := C.FIRST_THARGOID_SITE
const RUNS := ["control", "talks", "escort"]
const FENCES := Treaties.FENCES
const PARTNER := 1
const GUARD_PRICE := Treaties.COST
const GUARD_SHIFTS := Treaties.TERM
const HIRES := 3
const SHIFTS := 288
const CHECKPOINTS := [0, 7, 24, 72, 144, 288]
const CARGO := Treaties.LOAD
var checks := 0
var errors: Array[String] = []
var report := {}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1].get_extension().to_lower() != "json":
		printerr("Supply -- /absolute/Elite-0.154.0-Thargoids.zip /absolute/diplomacy-day-apk.json")
		quit(2)
		return
	_run(args[0])
	_check(report.has("comparison"), "The survey must reach the final comparison")
	report.checks = checks
	report.errors = errors
	var file := FileAccess.open(args[1], FileAccess.WRITE)
	if not file:
		printerr("Cannot write ", args[1])
		quit(2)
		return
	file.store_string(JSON.stringify(report, "", true, true) + "\n")
	file.close()
	print("Diplomacy comparison ", JSON.stringify(report.get("comparison", {})))
	for problem: String in errors:
		printerr(problem)
	print("Diplomacy survey: %d checks, %d failures." % [checks, errors.size()])
	quit(int(not errors.is_empty()))


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		errors.append(label)
	return ok


func _digest(data: PackedByteArray) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(data)
	return ctx.finish().hex_encode()


func _run(path: String) -> void:
	report = {"version": ProjectSettings.get_setting("application/config/version"), "schema": Flight.SAVE_SCHEMA,
		"rounds": SHIFTS, "step_seconds": Civ.SHIFT, "duration": SHIFTS * Civ.SHIFT, "partner": PARTNER,
		"guard_shifts": GUARD_SHIFTS, "guard_price": GUARD_PRICE, "shipment_units": CARGO,
		"scope": "Desktop Godot, 24 game hours per run after docking. All three pilots deliver 12 crystals. " +
			"The second and third buy one crystal for the same talks. Only the third hires guards " +
			"for the first eligible loaded voyages after the previous contract expires."}
	var f := Flight.new()
	if not _check(report.version == "0.155.0" and Flight.SAVE_SCHEMA == 93, "Game version and schema") \
			or not _check(FileAccess.get_sha256(path) == PILOT_HASH and Import.load_report(path, f.restore) == OK,
				"Import the published 0.154.0 Thargoids archive") \
			or not _check(f.target == BERTH and f.docked < 0 and not f.autopilot and f.mining.cargo_amount("crystal") == 12,
				"Approach with 12 crystals"):
		return
	var before := f.orbit_time
	f.set_autopilot(true)
	for tick in range(60 * 200):
		if not f.autopilot:
			break
		f.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if not _check(f.docked == BERTH and f.station_services_available() and f.ship.hull == 100.0,
			"Autopilot docked with full hull"):
		return
	var wallet := f.credits
	var budget := f.thargoids.budget
	for n in range(12):
		if not _check(f.thargoid_action("deliver", BERTH) and f.thargoids.trust == n + 1
				and f.mining.cargo_amount("crystal") == 11 - n, "Deliver one crystal to the hive"):
			return
	var paid := f.credits - wallet
	if not _check(paid == 12 * Civ.PRICES.crystal and paid == budget - f.thargoids.budget, "Customer and pilot balances"):
		return
	var common := Session._state_bytes(f.snapshot())
	var info: Dictionary = f.diplomacy_status()
	report.flight = {"pilot_zip_sha256": PILOT_HASH, "state_sha256": _digest(common),
		"start": before, "arrival": f.orbit_time, "port": BERTH, "deliveries": 12, "paid": paid,
		"trust": f.thargoids.trust, "credits": f.credits, "budget": f.thargoids.budget, "hull": f.ship.hull}
	report.factions = []
	report.interventions = {}
	for i in range(2):
		var system: int = FENCES[i]
		var port := Havens.port_for(system)
		report.factions.append({"id": i, "name": info.rows[i].name, "fence": port,
			"origin": C.site(Treaties.HUMAN[i]).name, "hive": C.site(BERTH).name,
			"goods": [Treaties.EXPORT[i], Treaties.RETURN[i]],
			"goods_names": [Economy.good_name(Treaties.EXPORT[i]), Economy.good_name(Treaties.RETURN[i])],
			"system": C.system(system).name, "port": C.site(port).name})
	for key: String in RUNS:
		var pilot := Flight.new()
		if not _check(pilot.restore(Session._parse_save(common)) and pilot.snapshot() == f.snapshot(),
				"Exact common starting state for " + key):
			return
		report[key] = _study(pilot, key)
		if not errors.is_empty():
			return
	_compare_runs()


func _talk(f: Flight) -> int:
	var quote := f.market_quote("crystal", "buy", 1)
	var before := f.credits
	if not _check(quote.ok and quote.cost > 0 and f.market_trade("crystal", "buy", 1)
			and f.credits == before - quote.cost and f.mining.cargo_amount("crystal") == 1
			and f.market.stock(BERTH, "crystal") == quote.stock - 1, "Market purchase before negotiations"):
		return -1
	if not _check(f.diplomacy_action("talk", PARTNER) and f.mining.cargo_amount("crystal") == 0
			and f.diplomacy.talks(PARTNER) == 1 and f.credits == before - quote.cost,
			"One meeting in exchange for one crystal"):
		return -1
	return int(quote.cost)


func _hire(f: Flight) -> bool:
	var before := f.credits
	return _check(f.diplomacy_action("guard", PARTNER) and before - f.credits == GUARD_PRICE
		and f.diplomacy_status().rows[PARTNER].guarded == GUARD_SHIFTS, "Guard contract price and duration")


func _tick(f: Flight) -> void:
	f._advance_world_calendar(Civ.SHIFT)
	f._hold_docked_pose()


func _loot(f: Flight, i: int) -> Dictionary:
	return f.piracy.loot.get(str(report.factions[i].fence), {}).duplicate()


func _sum(stock: Dictionary) -> int:
	var total := 0
	for quantity: int in stock.values():
		total += quantity
	return total


func _sample(f: Flight, step: int, spent: int, earlier: Array, loot: Array) -> Array:
	var result := []
	var status: Dictionary = f.diplomacy_status()
	var point := " at step %d" % step
	_check(absf(f.orbit_time - report.flight.arrival - Civ.SHIFT * step) < 0.00001
			and f.docked == BERTH and f.ship.hull == report.flight.hull, "Clock and docking position" + point)
	_check(f.credits == report.flight.credits - spent and f.mining.cargo_amount("crystal") == 0
			and f.thargoids.trust == report.flight.trust, "Pilot ledger" + point)
	for i in range(2):
		var entry: Dictionary = status.rows[i]
		var held := _loot(f, i)
		var stock := _sum(held)
		var settled := int(entry.delivered) + int(entry.lost) + int(entry.robbed)
		_check(entry.id == i and entry.score >= -100 and entry.score <= 100 and not str(entry.phase).is_empty(),
			"Valid diplomacy status" + point)
		_check(entry.cargo in [0, CARGO] and (entry.sent - settled) * CARGO == entry.cargo, "Cargo accounting" + point)
		if not earlier.is_empty() and entry.robbed > earlier[i].robbed:
			var good: String = report.factions[i].goods[(settled - 1) % 2]
			loot[i][good] = int(loot[i].get(good, 0)) + CARGO
		_check(stock == entry.robbed * CARGO and held == loot[i], "Loot by commodity in " + str(report.factions[i].system) + point)
		_check(entry.guarded >= 0 and entry.guarded <= GUARD_SHIFTS, "Guard duration" + point)
		var row := {"fenced": stock}
		for field: String in ["phase", "score", "sent", "delivered", "robbed", "lost", "cargo", "wars", "wins", "guarded"]:
			row[field] = entry[field]
		if not earlier.is_empty():
			for field: String in ["sent", "delivered", "robbed", "lost", "wars"]:
				_check(row[field] >= earlier[i][field], "Nondecreasing " + field + point)
		result.append(row)
	return result


func _reopen(f: Flight, key: String, step: int, checkpoints: Array) -> Flight:
	var bytes := Session._state_bytes(f.snapshot())
	var json := Flight.new()
	var zip := Flight.new()
	var path := "user://diplomacy-%s-%d.zip" % [key, step]
	var result := Session.new().export_report(f.snapshot(), path)
	if not _check(not bytes.is_empty() and json.restore(Session._parse_save(bytes))
			and result.ok and result.flight_state_source == "live"
			and Import.load_report(path, zip.restore) == OK and f.snapshot() == zip.snapshot()
			and f.snapshot() == json.snapshot() and f.diplomacy_status() == zip.diplomacy_status(),
			"Reopen both JSON and ZIP in %s at shift %d" % [key, step]):
		return null
	checkpoints.append({"shift": step, "json_bytes": bytes.size(), "zip_bytes": FileAccess.get_file_as_bytes(path).size(),
		"state_sha256": _digest(bytes)})
	return zip


# Fork an observed crisis without changing the continuous control pilot.
func _intervene(f: Flight, step: int, row: Dictionary) -> void:
	var state := f.snapshot()
	var pilot := Flight.new()
	if not _check(pilot.restore(Session._parse_save(Session._state_bytes(state)))
			and pilot.snapshot() == state, "Copy the observed crisis"):
		return
	var before := pilot.diplomacy.contested(BERTH + PARTNER)
	var cost := _talk(pilot)
	var after: Dictionary = pilot.diplomacy_status().rows[PARTNER]
	if not _check(cost > 0 and before and not pilot.diplomacy.contested(BERTH + PARTNER)
			and after.phase == "Перемирие" and after.wars == row.wars and after.sent == row.sent,
			"Mediation relieves the actual contested port without retroactive flights"):
		return
	var response := {"shift": step, "phase": row.phase, "before": row.score, "after": after.score,
		"cost": cost, "new_phase": after.phase, "dispatch_after": -1}
	for age in range(1, 25):
		_tick(pilot)
		var resumed: Dictionary = pilot.diplomacy_status().rows[PARTNER]
		if resumed.sent > row.sent:
			response.dispatch_after = age
			break
	_check(f.snapshot() == state, "The crisis fork cannot affect the control voyage")
	report.interventions[row.phase] = response


func _study(f: Flight, key: String) -> Dictionary:
	var price := _talk(f) if key != "control" else 0
	if price < 0:
		return {}
	var run := {"talk_cost": price, "contracts": [], "timeline": [], "checkpoints": [], "continued_shifts": 0}
	var mirror: Flight
	var previous := []
	var expected_loot := [{}, {}]
	for step in range(SHIFTS + 1):
		if step > 0:
			_tick(f)
			_tick(mirror)
		if key == "escort" and run.contracts.size() < HIRES and step < SHIFTS:
			var partner: Dictionary = f.diplomacy_status().rows[PARTNER]
			if partner.cargo > 0 and partner.can_guard:
				if not _hire(f) or (mirror != null and not _hire(mirror)):
					return {}
				run.contracts.append(step)
		var spent: int = price + GUARD_PRICE * run.contracts.size()
		var rows := _sample(f, step, spent, previous, expected_loot)
		run.timeline.append(rows)
		var phase: String = rows[PARTNER].phase
		if key == "control" and phase in ["Война", "Блокада"] and not report.interventions.has(phase):
			_intervene(f, step, rows[PARTNER])
		previous = rows
		if mirror != null:
			_check(mirror.diplomacy_status() == f.diplomacy_status() and mirror.diplomacy.snapshot() == f.diplomacy.snapshot()
					and mirror.piracy.snapshot() == f.piracy.snapshot() and mirror.market.snapshot() == f.market.snapshot()
					and mirror.thargoids.snapshot() == f.thargoids.snapshot() and mirror.credits == f.credits,
					"ZIP continuation differs in %s at step %d" % [key, step])
			run.continued_shifts += 1
		if step in CHECKPOINTS:
			mirror = _reopen(f, key, step, run.checkpoints)
		if not errors.is_empty():
			return {}
	run.credits = f.credits
	run.loot = [_loot(f, 0), _loot(f, 1)]
	run.final = previous
	run.guard_cost = run.contracts.size() * GUARD_PRICE
	return run


func _compare_runs() -> void:
	var result := {"outcomes": {}, "zip_json_pairs": 0, "continued_shifts_checked": 0}
	var first_guard: int = report.escort.contracts.front() if not report.escort.contracts.is_empty() else -1
	_check(first_guard > 0 and report.talks.talk_cost == report.escort.talk_cost, "Same negotiations before the first hire")
	for step in range(first_guard):
		_check(report.talks.timeline[step] == report.escort.timeline[step], "Same political history before guard")
	for key: String in RUNS:
		var run: Dictionary = report[key]
		result.zip_json_pairs += run.checkpoints.size()
		result.continued_shifts_checked += run.continued_shifts
		var totals := {"pilot_credits": run.credits, "input_cost": run.talk_cost + run.guard_cost,
			"sent": 0, "delivered": 0, "robbed": 0, "lost": 0, "wars": 0, "fenced": 0, "cargo": 0}
		for row: Dictionary in run.final:
			for field: String in ["sent", "delivered", "robbed", "lost", "wars", "fenced", "cargo"]:
				totals[field] += row[field]
		result.outcomes[key] = totals
	# A contract protects the next twelve arrival ticks. For an unbiased
	# comparison, use precisely the same calendar windows in all three runs.
	var windows := []
	for step in range(1, SHIFTS + 1):
		if report.escort.timeline[step - 1][PARTNER].guarded > 0:
			windows.append(step)
	_check(windows.size() == report.escort.contracts.size() * GUARD_SHIFTS, "Full guard terms")
	result.guarded_shifts = windows.size()
	result.during_guard = {}
	for key: String in RUNS:
		var traffic := {"delivered": 0, "robbed": 0, "lost": 0}
		for step: int in windows:
			for field: String in traffic:
				traffic[field] += report[key].timeline[step][PARTNER][field] - report[key].timeline[step - 1][PARTNER][field]
		result.during_guard[key] = traffic
	report.comparison = result

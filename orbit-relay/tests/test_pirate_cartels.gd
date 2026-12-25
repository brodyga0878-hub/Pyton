extends SceneTree
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const R := preload("res://scripts/pirate_cartels.gd")
const S := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const MARS := 1764891747
const TARGET := 1764890562
const ORIGIN := 1764890600
const STEP := 300.0
var checks := 0
var failures := 0


func _initialize() -> void:
	_choices()
	_pass()
	_long_voyage()
	print("Pirate cartels: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok


func _dock(sim: Flight, port: int) -> void:
	sim.cancel_route()
	sim.system_id = C.system_of_site(port)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.planned_target = -1
	sim.target = port
	sim._dock()


func _start() -> Flight:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	sim.apply_dos_ship(38)
	_dock(sim, MARS)
	_check(sim.roster.act(sim, "watch"), "Watch the origin of the stolen goods")
	return sim


func _run(sim: Flight, ticks: int) -> void:
	sim._advance_world_calendar(ticks * STEP)
	sim._hold_docked_pose()


func _choices() -> void:
	var sim := _start()
	_run(sim, R.REST)
	var ring := sim.piracy.cartels
	var target := R.PORTS.find(TARGET)
	var source := R.PORTS.find(ORIGIN)
	if not _check(ring.raid.get("source") == source and ring.raid.get("target") == target, "Competition for real loot at Wolf 359"):
		return
	_check(sim.piracy.cash[str(ORIGIN)] == sim.piracy.FLOAT_CASH - R.RAID_COST and sim.piracy.risk(R._region(target)) == 88, "Launch spends local funds and increases exposure")
	var before := sim.snapshot()
	var file := S.new().export_report(before, "user://cartels.zip")
	var patrol := Flight.new()
	if not _check(file.ok and Import.load_report(file.path, patrol.restore) == OK and patrol.piracy.cartels.snapshot() == ring.snapshot(), "Restored warning from ZIP"):
		return
	var raider := Flight.new()
	_check(raider.restore(before), "Fork from the same warning")
	for field: String in ["money","target","clan","timing","funds","roll"]:
		var bad := before.duplicate(true)
		match field:
			"money": bad.cartels.ledger.tribute = 100
			"target": bad.cartels.raid.target = source
			"clan": bad.cartels.owners[0] = 4
			"timing": bad.cartels.raid.start = 7
			"funds": bad.cartels.ledger.assists = 3
			"roll": bad.cartels.raid.side = 2
		_check(not sim.restore(bad) and sim.snapshot() == before, "Reject damaged record atomically " + field)
	_check(not ring.act(sim, "ring_attack") and not ring.act(sim,"ring_pass"), "Can't purchase favours from legal port")
	_check(patrol.piracy.cartels.act(patrol,"ring_patrol") and not patrol.piracy.cartels.act(patrol,"ring_patrol") and patrol.credits == sim.credits - R.AID, "One police payment")
	_check(patrol.piracy.risk(R._region(target)) == 4, "Guard changes commercial risk")
	_run(patrol, 2)
	_check(patrol.piracy.cartels.ledger.stopped == 1 and patrol.piracy.cartels.owners == R.HOMES and Flight.new().restore(patrol.snapshot()), "Guard breaks up attack")
	_dock(raider, ORIGIN)
	var gang := raider.piracy.cartels
	_check(gang.act(raider,"ring_attack") and not gang.act(raider,"ring_attack") and not gang.act(raider,"ring_patrol"), "One intervention at attacker's base")
	_check(Flight.new().restore(raider.snapshot()), "Support survives reload")
	_run(raider, 2)
	_check(gang.owners[target] == R.HOMES[source] and gang.ledger.victories == 1 and gang.ledger.tribute == 260 and gang.ledger.stolen == 4, "Control, money and loot change hands")
	_check(raider.piracy.cash[str(ORIGIN)] == raider.piracy.FLOAT_CASH - R.RAID_COST + 260 and R._stock(raider, source) == 4, "Cash and inventory reach attacker")
	_check(Flight.new().restore(raider.snapshot()), "Occupation persists")
	raider.underworld.enforce(raider, R._region(target))
	_run(raider, 1)
	_check(gang.owners[target] == R.HOMES[target] and gang.expiry[target] == 0, "Police restore local control")
	_run(sim, 2)
	_check(ring.ledger.victories == 0 and ring.ledger.stopped == 0 and ring.raid.is_empty(), "Same raid without support repelled")
	# Sealed manifests are outside both ledgers.
	var courier := Flight.new()
	_check(courier.restore(before), "Courier branch")
	_dock(courier, TARGET)
	courier.market.change_stock(MARS, "grain", -courier.market.stock(MARS, "grain"))
	if _check(courier.underworld.act(courier, "take_job"), "Reserve cargo before raid"):
		var lot := courier.underworld.job.duplicate()
		_dock(courier, ORIGIN)
		_check(courier.piracy.cartels.act(courier,"ring_attack"), "Support opposition after reserving cargo")
		_run(courier, 2)
		_check(courier.piracy.cartels.ledger.victories == 1 and courier.underworld.job == lot and courier.mining.contraband_tonnes == lot.quantity, "Raiding a warehouse cannot steal from a departed courier")


func _pass() -> void:
	var sim := _start()
	_dock(sim, ORIGIN)
	var cash := sim.credits
	var ring := sim.piracy.cartels
	sim.credits = R.PASS - 1
	_check(not ring.act(sim, "ring_pass"), "No credit for favours")
	sim.credits = cash
	_check(ring.act(sim,"ring_pass") and not ring.act(sim,"ring_pass") and cash - sim.credits == R.PASS and sim.piracy.cash[str(ORIGIN)] == sim.piracy.FLOAT_CASH + R.PASS, "Single debit goes to pirate base")
	_check(sim.pirate_truce(0) and ring.pass_valid(949792,0) and not ring.pass_valid(906896,0), "Allied bases honour permit")
	_run(sim, 1)
	var next := Flight.new()
	_check(next.restore(sim.snapshot()) and next.pirate_truce(2), "Pass from shift zero survives")
	_run(next, 5)
	_check(next.piracy.cartels.permit.is_empty() and not next.pirate_truce(12), "Pass expires on schedule")


func _long_voyage() -> void:
	var fast := _start()
	var split := _start()
	_run(fast, 60)
	for i in 60:
		_run(split, 1)
		var fresh := Flight.new()
		if not _check(fresh.restore(split.snapshot()), "Resume shift %d" % (i + 1)):
			return
		split = fresh
	_check(fast.piracy.cartels.ledger.victories > 0, "Autonomous takeover without player")
	_check(fast.piracy.cartels.snapshot() == split.piracy.cartels.snapshot() and fast.piracy.snapshot() == split.piracy.snapshot() and fast.underworld.snapshot() == split.underworld.snapshot(), "Same outcomes with individual reloads")

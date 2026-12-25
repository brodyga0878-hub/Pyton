extends SceneTree
## Controlled dock arrivals in two DOS systems, with real fence and buyer ledgers.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const U := preload("res://scripts/underworld.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PORT := 1764890562
const MARS := 1764891747
const SHIFT := U.SHIFT
var checks := 0
var failures := 0


func _initialize() -> void:
	_delivery()
	_seizure()
	_shipping()
	_incoming()
	print("Pirate logistics: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok


func _run(sim: Flight, seconds: float) -> void:
	sim._advance_world_calendar(seconds)
	if sim.docked >= 0:
		sim._hold_docked_pose()


func _arrive(sim: Flight, port: int) -> void:
	sim.cancel_route()
	sim.system_id = C.system_of_site(port)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.planned_target = -1
	sim.target = port
	sim._dock()


func _base(shift := 0, quantity := 7) -> Flight:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	_arrive(sim, MARS)
	if shift > 0:
		_run(sim, shift * SHIFT)
	sim.supply_network.activate(C.SOLAR_SYSTEM)
	for port: int in C.ports_for(C.SOLAR_SYSTEM):
		if C.is_dos_site(port):
			sim.market.change_stock(port, "medical", -sim.market.stock(port, "medical"))
	_arrive(sim, PORT)
	_check(sim.mining.insert_cargo("medical", quantity), "Ordinary cargo fits")
	for i in quantity:
		_check(sim.piracy_action("sell", "medical"), "Sell to port fence")
	return sim


func _delivery() -> void:
	var sim := _base()
	var capacity := sim.mining.free_capacity()
	var cash := sim.credits
	var key := str(PORT)
	if not _check(sim.underworld.act(sim, "take_job"), "A shortage in Sol attracts a courier"):
		return
	var lot: Dictionary = sim.underworld.job
	var q := int(lot.quantity)
	_check(q == 4 and sim.mining.free_capacity() == capacity - q and sim.piracy.loot[key].medical == 7 - q, "Only one physical copy")
	_check(not sim.underworld.act(sim, "take_job") and not sim.underworld.act(sim, "deliver_job"), "Neither repeat nor remote settlement")
	_check(sim.underworld.act(sim, "return_job") and sim.credits == cash and sim.piracy.loot[key].medical == 7 and sim.mining.free_capacity() == capacity, "Return releases space and no pay")
	_check(sim.underworld.act(sim, "take_job") and sim.underworld.job == lot, "Can take the returned lot")
	var data := sim.snapshot()
	var bad := data.duplicate(true)
	bad.underworld.job.quantity = 5
	_check(not sim.restore(bad) and data == sim.snapshot(), "Reject overweight job atomically")
	bad = data.duplicate(true)
	bad.underworld.job.target = PORT
	_check(not sim.restore(bad) and data == sim.snapshot(), "No self dealings")
	var archive := Session.new().export_report(data, "user://courier.zip")
	var reader := ZIPReader.new()
	if _check(archive.ok and reader.open(archive.path) == OK, "Read diagnostics"):
		var report: Dictionary = JSON.parse_string(reader.read_file("report.json").get_string_from_utf8())
		reader.close()
		_check(report.get("living_world", {}).get("sealed_tonnes", 0) == q, "Sealed tonnage in report")
	var next := Flight.new()
	if not _check(archive.ok and Import.load_report(archive.path, next.restore) == OK, "Courier ZIP import"):
		return
	_check(next.mining.free_capacity() == capacity - q and next.underworld.job == lot, "Sealed cargo stays on board")
	_arrive(next, lot.target)
	if not _check(not next.underworld.job.is_empty(), "Clear customs for this departure"):
		print(lot)
		return
	var funds := next.supply_network.available_cash(lot.target)
	var stock := next.market.stock(lot.target, lot.good)
	var balance := next.credits
	var ledger := int(next.piracy.cash[key])
	var value := U._lot_price(lot)
	_check(next.underworld.act(next, "deliver_job"), "Local buyer pays")
	_check(next.credits == balance + floori(0.65 * value) and next.piracy.cash[key] - ledger + next.credits - balance == value
		and funds - next.supply_network.available_cash(lot.target) == value, "Customer financed both shares")
	_check(next.market.stock(lot.target, lot.good) == stock + q and next.mining.free_capacity() == capacity
		and not next.underworld.act(next, "deliver_job"), "Unload only once")
	_check(Flight.new().restore(next.snapshot()), "Restore after delivery")


func _seizure() -> void:
	var sim := _base()
	if not _check(sim.underworld.act(sim, "take_job"), "Courier blockade scenario"):
		return
	var lot: Dictionary = sim.underworld.job
	var count := sim.underworld.enforce(sim, sim.system_id)
	_check(count == 3 and sim.underworld.closed(PORT) and not sim.piracy_action("sell", "medical"), "Seize store but leave departing courier")
	_arrive(sim, lot.target)
	_check(sim.underworld.job.is_empty() and sim.mining.contraband_tonnes == 0 and not sim.underworld.act(sim, "deliver_job")
		and sim.law_status().debt > 0 and sim.underworld.bases[str(PORT)].seized == 7, "Confiscation and local smuggling fine")
	_check(Flight.new().restore(sim.snapshot()), "Restore after inspection")


func _shipping() -> void:
	var sim := _base(0, 9)
	var key := str(PORT)
	_run(sim, SHIFT)
	if not _check(sim.underworld.routes.has(key), "NPC dispatches reserved stock"):
		return
	var lot: Dictionary = sim.underworld.routes[key]
	var ledger := int(sim.piracy.cash[key])
	_check(ledger < sim.piracy.FLOAT_CASH and sim.piracy.loot[key].medical + lot.quantity == 9, "No payment until unloading")
	var other := Flight.new()
	if not _check(other.restore(sim.snapshot()), "Recover NPC shipment in transit"):
		return
	_run(sim, (lot.due - 1) * SHIFT)
	var row: Dictionary = sim.underworld.bases[key]
	_check(row.sold == lot.quantity and row.revenue == U._lot_price(lot) and row.revenue == sim.piracy.cash[key] - ledger + row.cut, "Autonomous sale in the other system")
	_check(Flight.new().restore(sim.snapshot()), "Restore after sale")
	_arrive(other, MARS)
	other.underworld._selected = PORT
	_check(other.underworld.act(other, "report_base") and not other.underworld.act(other, "report_base"), "One tip in a lawful port")
	_run(other, SHIFT)
	row = other.underworld.bases[key]
	_check(row.seized == 12 and row.arrivals == 8 and row.sold == 0 and other.underworld.closed(PORT)
		and U._count(other.piracy.loot.get(key, {})) + row.seized == 9 + row.arrivals
		and not other.underworld.routes.has(key), "Raid interrupts dispatch and removes goods once")
	_arrive(other, PORT)
	_check(other.mining.insert_cargo("medical", 1) and not other.piracy_action("sell", "medical"), "Closed fence")
	_run(other, 2 * SHIFT)
	_check(not other.underworld.closed(PORT) and other.piracy_action("sell", "medical"), "Trading resumes")


func _incoming() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	_arrive(sim, MARS)
	var group := sim.underworld
	_check(group.record_loot(sim, C.SOLAR_SYSTEM, "ore", 3, 0.0) == 3, "Raider takes physical loot")
	var lot: Dictionary = group.inbound.values()[0]
	var key := str(lot.port)
	_check(Flight.new().restore(sim.snapshot()), "Restore inbound loot")
	_run(sim, SHIFT * lot.due)
	_check(group.bases[key].arrivals >= 3 and sim.piracy.loot.get(key, {}).get("ore", 0) >= 3, "Raider reaches warehouse, cargo offered to pilot")
	var second := Flight.new()
	if not _check(second.restore(sim.snapshot()), "Load warehouse with goods"):
		return
	_run(sim, SHIFT * 12)
	for i in 48:
		_run(second, SHIFT * 0.25)
	_check(sim.underworld.snapshot() == second.underworld.snapshot() and sim.piracy.snapshot() == second.piracy.snapshot(), "Fast forward and split watch agree")

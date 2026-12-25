extends SceneTree
# Standard ship, fixed training funds, manual opening in Lave. The first
# order is selected by the regular freight market, including its ambush roll.
const Flight := preload("res://scripts/flight_sim.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
var folder := ""


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not _fleet() or not _bank():
		printerr("Company practice flight failed")
		quit(1)
		return
	quit(0)


func _run(sim: Flight, shifts: int) -> void:
	sim._advance_world_calendar(300.0 * shifts)
	sim._hold_docked_pose()


func _start(loan: bool) -> Flight:
	var sim := Lave.create()
	sim.credits = 5000
	if not sim.director.act(sim, "trade_open") or not sim.company.act(sim, "co_open"):
		return null
	if loan:
		if not sim.company.act(sim, "co_loan"):
			return null
	else:
		for i in 4:
			if not sim.company.act(sim, "co_fund"):
				return null
	for action: String in ["co_buy","co_hire","co_auto"]:
		if not sim.company.act(sim, action):
			return null
	_run(sim, 1)
	return sim


func _save(sim: Flight, label: String) -> Flight:
	var path := folder.path_join("Elite-0.163.0-" + label + ".zip")
	var out := Session.new().export_report(sim.snapshot(), path)
	var next := Flight.new()
	if not out.ok or out.flight_state_source != "live" or Import.load_report(path, next.restore) != OK:
		return null
	if next.company.snapshot() != sim.company.snapshot() or next.credits != sim.credits or next.market.snapshot() != sim.market.snapshot() \
			or next.supply_network.snapshot() != sim.supply_network.snapshot():
		return null
	print(label, " · ", next.credits, " кр. · ", next.company.status(next).text, " · ", next.company.fleet_status(next).text)
	return next


func _fleet() -> bool:
	var start := _start(false)
	if start == null:
		return false
	var pilot := _save(start, "Fleet")
	if pilot == null:
		return false
	var lot: Dictionary = pilot.company._selected().lot
	if lot.is_empty() or lot.good != "rations" or lot.quantity != 6 or lot.sale != 289 or pilot.company._book.cash != 750:
		return false
	print("Партия · ", lot)
	var wallet := pilot.credits
	_run(pilot, 2)
	if pilot.company._book.cash != 1039 or pilot.company._book.runs != 1 or pilot.credits != wallet:
		return false
	print(pilot.company._book.log.front())
	return pilot.company.act(pilot, "co_withdraw") and pilot.credits == wallet + 500 and pilot.company._book.cash == 539 \
		and Flight.new().restore(pilot.snapshot())


func _bank() -> bool:
	var start := _start(true)
	if start == null:
		return false
	_run(start, 47)
	var pilot := _save(start, "Bank")
	if pilot == null or pilot.company._book.debt != 1081 or pilot.company._book.cash != 0:
		return false
	var wallet := pilot.credits
	for action: String in ["co_fund","co_fund","co_fund","co_repay","co_repay"]:
		if not pilot.company.act(pilot, action):
			return false
	_run(pilot, 6)
	var rescued := pilot.company.snapshot()
	print("После погашения · ", pilot.company.status(pilot).text)
	if rescued.debt != 0 or rescued.failed != 0 or rescued.ships.size() != 1 or rescued.cash != 419 or pilot.credits != wallet - 1500:
		return false
	_run(start, 6)
	var failed := start.company.snapshot()
	print("Без спасения · списано ", failed.bad, " кр. Изъято бортов · ", failed.seized)
	if failed.failed != 1 or failed.seized != 1 or start.credits != wallet or not failed.ships.is_empty() or not Flight.new().restore(start.snapshot()):
		return false
	_run(start, 6)
	return start.company.act(start, "co_restart") and start.company._book.cash == 500 and start.credits == wallet - 500 \
		and Flight.new().restore(start.snapshot()) and Flight.new().restore(pilot.snapshot())

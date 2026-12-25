extends SceneTree
const Flight := preload("res://scripts/flight_sim.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const C := preload("res://scripts/sector_catalog.gd")
const E := preload("res://scripts/port_economy.gd")
const Co := preload("res://scripts/company.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PORT := 1764891308
const SHIFT := E.SUPPLY_INTERVAL
var checks := 0
var failures := 0


func _initialize() -> void:
	_registration()
	_booking()
	_debt()
	_bankruptcy()
	_losses("robbed")
	_losses("lost")
	_split()
	print("Trading company: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok


func _run(sim: Flight, shifts: int) -> void:
	sim._advance_world_calendar(shifts * SHIFT)
	sim._hold_docked_pose()


func _act(sim: Flight, id: String) -> bool:
	return _check(sim.company.act(sim, "co_" + id), "Command " + id)


func _registration() -> void:
	var sim := Lave.create()
	var co := sim.company
	_check(co.snapshot().is_empty() and not co.act(sim, "co_open"), "No free registration")
	sim.credits = 12000
	var prior := sim.snapshot()
	_act(sim, "open")
	_check(sim.credits == 11500 and co._book.cash == 500 and not co.act(sim, "co_open"), "Founder contribution once")
	_check(not co.act(sim, "co_buy") and not co.act(sim, "co_hire"), "Insufficient balance")
	for i in 16:
		_act(sim, "fund")
	var people := {}
	for i in 3:
		if i == 1:
			_act(sim, "model")
		_act(sim, "buy")
		var ship := co._selected()
		_check(ship.model == (29 if i == 0 else 38) and not co.act(sim, "co_buy"), "Distinct converted trading hulls")
		_check(not co.act(sim, "co_auto") and not co.act(sim, "co_send"), "No pilotless ships")
		for n in i:
			_act(sim, "candidate")
		_act(sim, "hire")
		var who := Co._name(ship, i+1)
		_check(not people.has(who) and co.fleet_status(sim).text.contains(who) and not co.act(sim, "co_hire"), "Individual captain")
		people[who] = true
		_act(sim, "slot")
	_check(co._book.ships.size() == 3 and co._slot == 0 and not co.act(sim, "co_buy"), "Three slots, no overwrite")
	var copy := Flight.new()
	_check(copy.restore(sim.snapshot()) and copy.company.snapshot() == co.snapshot(), "Roster restore")
	var money := int(co._book.cash)
	_act(sim, "sell")
	_check(co._book.cash == money + 730 and co._book.sales == 1 and not co.act(sim, "co_sell"), "Sell back once at a discount")
	_check(Flight.new().restore(sim.snapshot()), "Sale and regional ledger agree")
	_check(sim.restore(prior) and sim.company.snapshot().is_empty(), "Unincorporated pilot restored")
	sim._launch()
	_check(not sim.company.act(sim, "co_open"), "Registration at an office only")


func _company(loan := false) -> Flight:
	var sim := Lave.create()
	sim.credits = 5000
	_check(sim.director.act(sim, "trade_open"), "Paid market connection to Diso")
	_act(sim, "open")
	if loan:
		_act(sim, "loan")
	else:
		for i in 4:
			_act(sim, "fund")
	_act(sim, "buy")
	_act(sim, "hire")
	return sim


func _booking() -> void:
	var sim := _company()
	var co := sim.company
	var initial := int(co._book.cash)
	var wallet := sim.credits
	var origin := sim.docked
	var held := sim.market.stock(origin, "rations")
	var firm := sim.supply_network.available_cash(origin)
	if not _act(sim, "send"):
		return
	var lot: Dictionary = co._selected().lot
	var destination := int(lot.destination)
	_check(co.busy(origin) and co.busy(destination) and not co.act(sim, "co_send") and not co.act(sim, "co_sell"), "Both berths committed")
	_check(lot.quantity <= 6 and sim.market.stock(origin, lot.good) == held - lot.quantity, "Capped shipment is removed from station")
	_check(sim.supply_network.available_cash(origin) == firm + lot.purchase and sim.supply_network.available_cash(destination) == 6000 - lot.sale, "Seller paid, buyer funds frozen")
	_check(co._book.cash == initial - lot.purchase - lot.wage - lot.cost and sim.credits == wallet, "Only the company pays")
	var data := sim.snapshot()
	var archive := Session.new().export_report(data, "user://company.zip")
	var copy := Flight.new()
	if not _check(archive.ok and Import.load_report(archive.path, copy.restore) == OK and copy.company.snapshot() == co.snapshot(), "Report restores active ship"):
		return
	for field in ["cash","paid","debt","funds","draws","office","serial","model","captain","quantity","wage","destination","sale","due","source"]:
		var corrupt := data.duplicate(true)
		var b: Dictionary = corrupt.company
		var ship: Dictionary = b.ships["0"]
		match field:
			"serial","model","captain": ship[field] = 100
			"quantity","wage","sale": ship.lot[field] = 0
			"due": ship.lot.due += 1
			"source": ship.lot.source = destination
			"destination": ship.lot.destination = origin
			"office": b.office = 0
			_: b[field] += 1
		_check(not sim.restore(corrupt) and data == sim.snapshot(), "Atomic rejection " + field)
	_run(sim, 1)
	_check(sim.piracy.routes.is_empty() and co._book.cash == copy.company._book.cash, "No double booking against free traders")
	_run(sim, 1)
	_run(copy, 2)
	_check(copy.company.snapshot() == sim.company.snapshot() and copy.market.snapshot() == sim.market.snapshot(), "Reload handles the same raid and settlement")
	_check(co._book.runs == 1 and co._book.cash == initial + lot.sale - lot.purchase - lot.cost - lot.wage and not co.busy(origin), "Exactly one sale and one wage")
	var paid := co.snapshot()
	co.advance(sim, 2)
	_check(co.snapshot() == paid, "Repeated shifts cannot trigger double payouts")
	_act(sim, "withdraw")
	_check(sim.credits == wallet + 500 and paid.cash == co._book.cash + 500 and Flight.new().restore(sim.snapshot()), "Transfer profits once")


func _debt() -> void:
	var sim := Lave.create()
	sim.credits = 900
	_act(sim, "open")
	var co := sim.company
	_act(sim, "loan")
	_check(co._book.cash == 2900 and co._book.debt == 2520 and co._bank() == Co.RESERVE - Co.LOAN, "Separate loan reserve")
	_check(not co.act(sim, "co_loan") and not co.act(sim, "co_withdraw"), "No stacking or cashing out a business loan")
	_act(sim, "repay")
	_check(co._book.debt == 1890 and co._bank() == Co.RESERVE - Co.LOAN + 630, "Voluntary part-payment")
	_run(sim, Co.TERM)
	_check(co._book.cash == 380 and co._book.debt == 0 and co._bank() == Co.RESERVE + 120 and not co.act(sim, "co_repay"), "Automatic final payment")
	_act(sim, "withdraw")
	_check(co._book.cash == 0 and sim.credits == 780 and not co.act(sim, "co_withdraw") and Flight.new().restore(sim.snapshot()), "Interest cannot be withdrawn twice")


func _bankruptcy() -> void:
	var sim := _company(true)
	var wallet := sim.credits
	_act(sim, "auto")
	_run(sim, Co.TERM)
	var co := sim.company
	_check(co._book.debt > 0 and co._book.cash == 0 and co._book.ships.size() == 1, "Overdue obligations")
	_check(not co.act(sim, "co_send") and not co.act(sim, "co_loan"), "Loan default suspends orders")
	var rescued := Flight.new()
	if not _check(rescued.restore(sim.snapshot()), "Restore grace period"):
		return
	for i in 3:
		_act(rescued, "fund")
	_act(rescued, "repay")
	_act(rescued, "repay")
	_run(rescued, Co.GRACE)
	_check(rescued.company._book.ships.size() == 1 and rescued.company._book.debt == 0 and rescued.company._book.cash == 419, "Rescue the company")
	_run(sim, Co.GRACE - 1)
	_check(co._book.ships.size() == 1, "Give the full grace period")
	_run(sim, 1)
	_check(co._book.failed == 1 and co._book.ships.is_empty() and co._book.seized == 1 and co._book.bad == 595 and not co.act(sim, "co_restart"), "Write off shortfall after seizing the hull")
	_check(sim.credits == wallet and Flight.new().restore(sim.snapshot()), "Personal funds protected")
	_run(sim, Co.RESTART)
	_act(sim, "restart")
	_check(co._book.cash == 500 and co._book.debt == 0 and co._book.ships.is_empty() and sim.credits == wallet - 500 and Flight.new().restore(sim.snapshot()), "Clean restart without recreating old hull")


func _losses(kind: String) -> void:
	# Select the departure time from the actual approach roll. The cargo
	# and shortage are the only controlled conditions in the market.
	var sim := Lave.create()
	sim.credits = 12000
	var site := C.system_of_site(PORT)
	var ticket := {"source":sim.docked,"destination":PORT,"good":"medical"}
	for shift in 1500:
		if sim.piracy._raid(ticket, sim.orbit_time + 2 * SHIFT) == kind:
			break
		_run(sim, 1)
	sim.cartography.mark_discovered(site, sim.orbit_time)
	sim.supply_network.activate(site)
	_act(sim, "open")
	for i in 5:
		_act(sim, "fund")
	_act(sim, "buy")
	_act(sim, "hire")
	for good: String in E.LOCAL_GOODS:
		sim.market.change_stock(sim.docked, good, E.MAX_STOCK if good == "medical" else -sim.market.stock(sim.docked, good))
	sim.market.change_stock(PORT, "medical", -sim.market.stock(PORT, "medical"))
	if not _act(sim, "send"):
		return
	var co := sim.company
	var lot: Dictionary = co._selected().lot
	_check(lot.good == "medical" and lot.destination == PORT, "Real trade against Riedquat")
	var paid := int(co._book.cash)
	# Isolate the manifest transfer from other raids. During the two
	# calendar shifts a different freighter can deliver to the same base.
	var copy := Flight.new()
	if not _check(copy.restore(sim.snapshot()), "Reload before " + kind):
		return
	var count := int(copy.piracy.loot.get(str(PORT), {}).get("medical", 0))
	var money := copy.supply_network.available_cash(PORT)
	copy.company.advance(copy, lot.due)
	var received := int(copy.piracy.loot.get(str(PORT), {}).get("medical", 0)) - count
	_check(copy.supply_network.available_cash(PORT) == money + lot.sale, "Release escrow once")
	_run(sim, 2)
	_check(co._book.cash == paid and co._book.runs == 0 and copy.company.snapshot() == co.snapshot(), "Isolated arrival matches full simulation")
	if kind == "robbed":
		_check(co._book.robbed == 1 and co._book.ships.size() == 1 and received == int(lot.quantity), "Robbery reaches pirate store and captain survives")
	else:
		_check(co._book.losses == 1 and co._book.ships.is_empty() and received == 0, "Loss destroys ship, captain and cargo")
	_check(Flight.new().restore(sim.snapshot()), "Restore after " + kind)


func _split() -> void:
	var fast := _company()
	_act(fast, "auto")
	var split := Flight.new()
	if not _check(split.restore(fast.snapshot()), "Standing order saved"):
		return
	_run(fast, 36)
	for i in 36:
		_run(split, 1)
	_check(fast.company.snapshot() == split.company.snapshot() and fast.supply_network.snapshot() == split.supply_network.snapshot()
		and fast.piracy.snapshot() == split.piracy.snapshot(), "Time acceleration preserves market and company")

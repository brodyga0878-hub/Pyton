extends SceneTree
# Controlled station arrivals and seeded shortages. Every lot passes through
# the real purchase, sealed hold, restoration, customs and payment handlers.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const E := preload("res://scripts/port_economy.gd")
const H := preload("res://scripts/pirate_ports.gd")
const U := preload("res://scripts/underworld.gd")
var checks := 0
var failures := []
var context := ""
var rows := []


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(context + " " + label)
		printerr(context, " ", label)
	return ok


func _dock(sim: Flight, site: int) -> void:
	sim.cancel_route()
	sim.system_id = C.system_of_site(site)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = site
	sim.planned_target = -1
	sim._dock()


func _initialize() -> void:
	for system: int in H.PORTS:
		var port := H.port_for(system)
		var client := C.SOLAR_SYSTEM if C.jump_distance(system, C.SOLAR_SYSTEM, false) <= 36.0 else C.LAVE_SYSTEM
		var row := {"system":C.system(system).name,"port":C.site(port).name,"address":port,"buyer_system":C.system(client).name,
			"sold":[],"seized":[],"earnings":0}
		for good: String in E.LOCAL_GOODS:
			for tick in range(4):
				context = row.system + " / " + good + " / " + str(tick)
				_trial(port, client, good, row, tick)
			_check(row.sold.count(good) == 3 and row.seized.count(good) == 1, "One inspection per four departure times")
		_check(row.sold.size() + row.seized.size() == E.LOCAL_GOODS.size() * 4, "All goods handled")
		rows.append(row)
		print(row.system, " · ", row.sold.size(), " delivered · ", row.seized.size(), " seized · ", row.earnings)
	var summary := {"verified":failures.is_empty(),"checks":checks,"failures":failures,"departure_shifts":[0,1,2,3],"havens":rows}
	var file := FileAccess.open(OS.get_cmdline_user_args()[0].path_join("haven_matrix.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "  ", true) + "\n")
	file.close()
	print(checks, " checks, ", failures.size(), " failures.")
	quit(int(not failures.is_empty()))


func _trial(port: int, client: int, good: String, row: Dictionary, tick: int) -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	sim.apply_dos_ship(38)
	_dock(sim, port)
	if tick > 0:
		sim._advance_world_calendar(tick * E.SUPPLY_INTERVAL)
		sim._hold_docked_pose()
	sim.cartography.mark_discovered(client, sim.orbit_time)
	sim.supply_network.activate(client)
	for target: int in C.ports_for(client):
		if C.is_dos_site(target):
			sim.market.change_stock(target, good, -sim.market.stock(target, good))
	var capacity := sim.mining.free_capacity()
	if not _check(sim.station_services_available() and sim.mining.insert_cargo(good, 1) and sim.piracy_action("sell", good), "Local sale"):
		return
	var before := sim.credits
	if not _check(sim.underworld.act(sim, "take_job") and sim.mining.free_capacity() == capacity - 1, "Tonnage"):
		return
	var lot: Dictionary = sim.underworld.job
	var copy := Flight.new()
	if not _check(copy.restore(sim.snapshot()) and copy.underworld.job == lot, "Cargo restore"):
		return
	_check(lot.good == good and lot.quantity == 1 and C.system_of_site(lot.target) == client, "Buyer")
	_check(sim.underworld.act(sim, "return_job") and sim.credits == before and not sim.underworld.act(sim, "return_job"), "Cancel once")
	_check(sim.piracy_action("buy", good) and sim.mining.cargo_amount(good) == 1 and sim.credits < 50000, "Repurchase without arbitrage")
	var money := copy.supply_network.available_cash(lot.target)
	var held := copy.market.stock(lot.target, good)
	_dock(copy, lot.target)
	var balance := copy.credits
	if copy.underworld.job.is_empty():
		_check(copy.law_status().debt > 0 and copy.underworld.bases[str(port)].seized == 1, "Fine")
		_check(copy.supply_network.available_cash(lot.target) == money and copy.market.stock(lot.target, good) == held, "No sale")
		row.seized.append(good)
	else:
		var payment := U._lot_price(lot)
		if not _check(copy.underworld.act(copy, "deliver_job") and copy.credits == balance + floori(payment * 0.65), "Payment"):
			return
		_check(copy.supply_network.available_cash(lot.target) == money - payment and copy.market.stock(lot.target, good) == held + 1, "Buyer ledgers")
		row.sold.append(good)
		row.earnings += copy.credits - balance
	_check(copy.mining.free_capacity() == capacity and not copy.underworld.act(copy, "deliver_job"), "Free hold and no double pay")
	_check(Flight.new().restore(copy.snapshot()), "Settlement restore")

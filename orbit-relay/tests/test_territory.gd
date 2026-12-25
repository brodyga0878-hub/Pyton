extends SceneTree

const Fixture := preload("res://tests/flight_fixture.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const SYS := C.TERRITORY_SYSTEMS[0]
const PORT := C.FIRST_TERRITORY_SITE
var checks := 0
var failures := 0


func _initialize() -> void:
	var sim := Lave.create()
	sim.credits = 5000
	for i in 4:
		var region: int = C.TERRITORY_SYSTEMS[i]
		_check(C.system_of_site(PORT + i) == region and C.ports_for(region).has(PORT + i)
			and not sim.station_operational(PORT + i) and sim.factions.owner(region) == -1, "Reserved orbit %d" % i)
	_check(sim.territory.snapshot().is_empty() and not sim.snapshot().has("territory"), "Dormant programme is optional")
	_check(sim.territory.act(sim, "charter") and not sim.territory.act(sim, "charter"), "A single charter")
	for i in range(1,9):
		_run(sim, 1)
		var data := sim.territory.snapshot()
		var row: Dictionary = data.rows[0]
		_check(sim.system_known(SYS) and sim.station_operational(PORT) == (i >= 4)
			and sim.territory.upgraded(PORT) == (i >= 6), "Survey, assembly and commissioning %d" % i)
		if i == 2:
			_check(data.accounts[0].spent > 60 and row.depart == 2 and row.open == 0, "Paid construction ship in transit")
		if i == 7:
			_check(row.made > 0 and sim.market_profile(PORT).get("upgraded", false), "New line produces real stock")
		var cold := Flight.new()
		if _check(cold.restore(Session._parse_save(Session._state_bytes(sim.snapshot()))) and cold.territory.snapshot() == data,
				"Encoded save %d" % i):
			sim = cold
	_check(sim.territory.control(SYS).round == 1 and sim.customs_status(SYS).authority == 0, "New war, old customs")
	_branches(sim)
	_integrity(sim)
	_stock_and_law(sim)
	_autonomy()
	print("Territorial campaigns: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _branches(sim: Flight) -> void:
	var snap := sim.snapshot()
	for action: String in ["", "support_defence", "support_assault"]:
		var ship := Flight.new()
		_check(ship.restore(snap), "Cold start " + action)
		if not action.is_empty():
			_check(ship.territory.act(ship, action) and not ship.territory.act(ship, "support_assault")
				and ship.credits == 4880, "Pay once " + action)
		_run(ship, 1)
		var cold := Flight.new()
		_check(cold.restore(ship.snapshot()) and not cold.territory.act(cold, action), "No double enlistment after save")
		_run(cold, 2)
		var owner := 0 if action == "support_defence" else 1
		var law := cold.customs_status(SYS)
		_check(cold.territory.control(SYS).stage == "peace" and cold.factions.owner(SYS) == owner
			and law.authority == owner and law.medical_allowance == (-1 if owner == 0 else 4)
			and cold.market_profile(PORT).get("upgraded", false), "Government, tariffs and line after " + action)
		_check(not cold.territory.act(cold, "support_defence") and Flight.new().restore(cold.snapshot()), "Ceasefire")
	var patrol := Flight.new()
	_check(patrol.restore(snap) and patrol.territory.act(patrol, "territory_route") and patrol.jump_target == SYS,
		"Normal course selection to the orbit at Quessed")
	var poor := Flight.new()
	poor.restore(snap)
	poor.credits = 119
	_check(not poor.territory.act(poor, "support_assault") and poor.credits == 119, "No overdraft")


func _integrity(sim: Flight) -> void:
	var snap := sim.snapshot()
	_check(sim.territory.valid_network(sim.supply_network) and not sim.territory.valid_network(Flight.SupplyNetwork.new()),
		"An active expedition needs both supporting markets")
	for field in ["captures", "round", "side", "attack", "plant", "open", "pressure", "account", "date"]:
		var bad := snap.duplicate(true)
		match field:
			"account": bad.territory.accounts[0].funds += 1
			"date": bad.territory.tick -= 1
			"open": bad.territory.rows[0].open = 3
			_: bad.territory.rows[0][field] = 4
		_check(not sim.restore(bad) and sim.snapshot() == snap, "Reject corrupt " + field)


func _autonomy() -> void:
	var sim := Lave.create()
	sim.credits = 5000
	_check(sim.director.act(sim, "trade_open"), "Open trade without a charter")
	_run(sim, 10)
	_check(sim.station_operational(PORT), "Two working markets start construction independently")
	var direct := Flight.new()
	_check(direct.restore(sim.snapshot()), "Cold economy")
	_run(direct, 288)
	for tick in 288:
		_run(sim, 1)
	_check(direct.territory.snapshot() == sim.territory.snapshot() and direct.market.snapshot() == sim.market.snapshot(),
		"One day, all markets and campaigns match")
	for i in 4:
		var station := PORT + i
		var ship := Flight.new()
		_check(ship.restore(sim.snapshot()) and ship.station_operational(station) and ship.territory.upgraded(station),
			"Autonomous plant %d" % i)
		_check(_fly(ship, i), "Launch at Lave, jump, navigate and dock at " + C.site(station).name)
		var dock := ship.snapshot()
		_check(ship.station_services_available() and ship.local_ports().has(station) and Flight.new().restore(dock),
			"Commissioned port, services and save %d" % i)
		dock.erase("territory")
		_check(not Flight.new().restore(dock), "Missing station history at occupied berth")


func _run(sim: Flight, shifts: int) -> void:
	sim._advance_world_calendar(300.0 * shifts)
	sim._hold_docked_pose()


func _check(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		printerr(label)
	return condition

func _fly(ship: Flight, index: int) -> bool:
	for i in index:
		if not ship.territory.act(ship, "territory_next"):
			return false
	if not ship.territory.act(ship, "territory_route") or not Fixture.depart(ship):
		return false
	var destination: int = C.TERRITORY_SYSTEMS[index]
	ship.change_throttle(0.18)
	for step in 1800:
		if ship.jump_status(destination).ok:
			break
		ship.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not ship.start_jump():
		return false
	for step in 360:
		ship.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
		if ship.jump_seconds_left <= 0.0:
			break
	if ship.system_id != destination or not ship.territory.act(ship, "territory_route"):
		return false
	for step in 9600:
		if not ship.autopilot:
			break
		ship.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return ship.docked == PORT + index


func _stock_and_law(sim: Flight) -> void:
	var pilot := Flight.new()
	_check(pilot.restore(sim.snapshot()) and pilot.mining.insert_cargo("biosamples", 1) and _fly(pilot, 0),
		"Bring controlled cargo to Quessed")
	var fined := pilot.snapshot()
	_check(pilot.customs_status().debt == 145 and pilot.customs_status().notice.port == PORT
		and Flight.new().restore(fined), "The current customs office issues a valid citation")
	if not fined.customs.notice.is_empty():
		fined.customs.notice.epoch = 30
		_check(not Flight.new().restore(fined), "Reject a fine at an unbuilt port")
	_run(pilot, 3)
	_check(pilot.customs_status().authority == 1 and pilot.customs_status().debt == 0
		and pilot.customs_status().total_debt == 145 and Flight.new().restore(pilot.snapshot()),
		"The new government cannot collect its predecessor's fines")
	var stock := Lave.create()
	stock.territory.act(stock, "charter")
	var hub: int = C.ports_for(C.LAVE_SYSTEM)[0]
	var quantity := stock.market.stock(hub, "alloys")
	_check(stock.market.change_stock(hub, "alloys", 3 - quantity), "Deplete building materials")
	var before := stock.snapshot()
	_check(not stock.territory._requisition(stock, 0, Flight.Territory.HULL, 60) and before == stock.snapshot(),
		"Stockout leaves other goods and cash unchanged")

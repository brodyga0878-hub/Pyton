extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Director := preload("res://scripts/trade_director.gd")
const Plan := preload("res://scripts/interstellar_plan.gd")
const Network := preload("res://scripts/supply_network.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const PORT := 1764891747
var checks := 0
var failures := 0


func _initialize() -> void:
	_investment()
	_connections()
	_councils()
	_escorts()
	print("Trade director: %d checks, %d failures." % [checks, failures])
	quit(int(failures > 0))


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1


func _docked() -> Flight:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.target = PORT
	pilot._dock()
	pilot.credits = 50000
	return pilot


func _run(pilot: Flight, seconds: float) -> void:
	pilot._advance_world_calendar(seconds)
	pilot._hold_docked_pose()


func _investment() -> void:
	var pilot := _docked()
	var initial := pilot.snapshot()
	_check(pilot.director.status(pilot).actions.size() >= 1 and initial == pilot.snapshot(), "Preview is read-only")
	pilot.credits = 239
	_check(not pilot.director.act(pilot, "invest") and pilot.director.snapshot().is_empty(), "Cash required")
	pilot.credits = 50000
	var machines := pilot.market.stock(PORT, "machinery")
	var alloys := pilot.market.stock(PORT, "alloys")
	_check(pilot.director.act(pilot, "invest") and pilot.credits == 49760, "Pay once")
	_check(pilot.market.stock(PORT, "machinery") == machines - 1 and pilot.market.stock(PORT, "alloys") == alloys - 2, "Warehouses fund construction")
	_check(not pilot.director.act(pilot, "invest") and not pilot.director.act(pilot, "collect_trade"), "No duplicate shares or early income")
	_check(Flight.new().restore(pilot.snapshot()), "Round zero build can be saved")
	_run(pilot, 1800)
	var ledger := pilot.director.snapshot()
	var plant: Dictionary = ledger.plants[str(PORT)]
	_check(plant.extra > 0 and plant.earned == plant.extra * 2 and plant.paid == 0, "Income measures actual additional output")
	_check(ledger.councils[str(C.SOLAR_SYSTEM)].port != -1 and ledger.plants.size() >= 2, "A second enterprise independently expands")
	var funds := pilot.supply_network.available_cash(PORT)
	_check(pilot.director.act(pilot, "collect_trade") and pilot.credits == 49760 + plant.earned, "Collect in home port")
	_check(pilot.supply_network.available_cash(PORT) + plant.earned == funds and not pilot.director.act(pilot, "collect_trade"), "Dividend is debited exactly once")
	var base := pilot.snapshot()
	var imported := Flight.new()
	_check(imported.restore(JSON.parse_string(JSON.stringify(base, "", true, true))), "JSON restores")
	for field: String in ["paid", "earned", "extra", "share", "upgrades"]:
		var bad := base.duplicate(true)
		bad.trade_director.plants[str(PORT)][field] = 1000000
		_check(not pilot.restore(bad) and base == pilot.snapshot(), "Atomic rejection of malformed %s" % field)
	var report := Session.new().export_report(base, "user://trade162.zip")
	var cold := Flight.new()
	_check(report.ok and Import.load_report(report.path, cold.restore) == OK and cold.director.snapshot() == pilot.director.snapshot(), "ZIP preserves rights")
	_run(pilot, 7200)
	for step in range(24):
		_run(cold, 300)
	_check(cold.director.snapshot() == pilot.director.snapshot() and cold.supply_network.snapshot() == pilot.supply_network.snapshot(), "After ZIP, step and catch-up agree")
	_check(Flight.new().restore(pilot.snapshot()), "Long shift resave")


func _connections() -> void:
	var pilot := Lave.create()
	pilot.credits = 74
	var neighbor := pilot.director.partner(pilot)
	_check(neighbor == C.LAVE_SYSTEM + 1 and not pilot.director.act(pilot, "trade_open"), "Diso is closest and registration requires money")
	pilot.credits = 1000
	_check(pilot.director.act(pilot, "trade_open") and pilot.credits == 925 and pilot.system_known(neighbor), "Registration and fee")
	_check(pilot.director.partner(pilot) != neighbor and pilot.piracy.routes.is_empty(), "No double registration or instant flight")
	_run(pilot, 300)
	_check(pilot.piracy.routes.size() == 1 and pilot.piracy.routes[0].good == "rations" and pilot.piracy.routes[0].profit > 0, "Paid merchant flight to Diso")
	_check(Flight.new().restore(pilot.snapshot()), "Remote trade and escrow survive")
	_check(pilot.director.act(pilot, "trade_cycle") and not pilot.director.act(pilot, "invest") and pilot.director.act(pilot, "trade_home"), "Remote views cannot spend")
	_run(pilot, 3300)
	_check(pilot.director.snapshot().councils.size() == 2 and Flight.new().restore(pilot.snapshot()), "Two autonomous economies survive")


func _councils() -> void:
	var shortage := {"medical":5, "machinery":5}
	_check(Director._priority(shortage, 1) == "machinery" and Director._priority(shortage, 2) == "medical", "Different allegiances respond differently")
	var sell := {"port":C.dos_target(C.LAVE_SYSTEM, 3), "cash":6000, "risk":0, "incoming":{},
		"stock":{"ore":20, "alloys":20}, "targets":{"ore":10, "alloys":10}, "bids":{"ore":9, "alloys":9}, "asks":{"ore":10, "alloys":10}}
	var buy := sell.duplicate(true)
	buy.port = C.dos_target(C.LAVE_SYSTEM + 1, 3)
	buy.stock = {"ore":0, "alloys":0}
	buy.bids = {"ore":30, "alloys":28}
	var normal := Plan.choose([sell, buy], false, 1, 600)
	buy["priority"] = "alloys"
	var urgent := Plan.choose([sell, buy], false, 1, 600)
	_check(normal.size() == 1 and urgent.size() == 1 and normal[0].good == "ore" and urgent[0].good == "alloys", "Policy changes the manifest")
	buy.bids.alloys = 10
	_check(Plan.choose([sell, buy], false, 1, 600)[0].good == "ore", "No unprofitable priority trade")


func _escorts() -> void:
	var pilot := Lave.create()
	var system := C.LAVE_SYSTEM + 2
	var destination := C.dos_target(system, 3)
	pilot.cartography.mark_discovered(system, 0)
	pilot.supply_network.activate(system)
	pilot.market.change_stock(pilot.docked, "medical", Network.Economy.MAX_STOCK)
	pilot.market.change_stock(destination, "medical", -pilot.market.stock(destination, "medical"))
	_run(pilot, 300)
	var region := pilot.supply_network._region(destination)
	region.rounds = 6
	var offer := Network._offer(pilot.market, region, destination, pilot.market_profile(destination))
	pilot.piracy.account_for(offer)
	var offers: Array[Dictionary] = [offer]
	var shortage := {}
	for good: String in offer.stock:
		shortage[good] = 0
	var funds: int = offer.cash
	var local: int = region.households
	pilot.director.review(pilot, system, region, offers, shortage)
	_check(pilot.piracy.guards.get(str(system)) == 3 and offer.pirate_risk == 4, "Council protects exposed route")
	pilot.director.review(pilot, system, region, offers, shortage)
	_check(offer.cash + 150 == funds and region.households == local + 150, "One real payment per guard")

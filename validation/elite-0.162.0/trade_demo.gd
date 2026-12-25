extends SceneTree
## Controlled starting funds and dock. The market, factories, freight, stock,
## cash, clock and subsequent interactions use normal flight operations.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const MARS_HIGH := 1764891747
const FUNDS := 50000
var folder := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Provide an absolute destination directory after --")
		quit(2)
		return
	folder = args[0]
	var trade := _trade()
	var factory := _factory()
	quit(0 if trade and factory else 1)


func _run(sim: Flight, seconds: float) -> void:
	sim._advance_world_calendar(seconds)
	sim._hold_docked_pose()


func _save(sim: Flight, label: String) -> Flight:
	var path := folder.path_join("Elite-0.162.0-" + label + ".zip")
	var result := Session.new().export_report(sim.snapshot(), path)
	var pilot := Flight.new()
	if not result.ok or result.flight_state_source != "live" or Import.load_report(path, pilot.restore) != OK:
		printerr("Export/import failed ", label)
		return null
	if pilot.docked != sim.docked or pilot.credits != sim.credits or pilot.ship.dos_model != sim.ship.dos_model \
			or pilot.director.snapshot() != sim.director.snapshot() or pilot.supply_network.snapshot() != sim.supply_network.snapshot() \
			or pilot.piracy.snapshot() != sim.piracy.snapshot():
		printerr("Restored ledger mismatch ", label)
		return null
	print(label, " · ", pilot.target_name(pilot.docked), " · ", pilot.ship.active_name(), " · ", pilot.credits, " кр.")
	return pilot


func _trade() -> bool:
	var start := Lave.create()
	start.credits = FUNDS
	if not start.director.act(start, "trade_open"):
		return false
	_run(start, 300.0)
	var pilot := _save(start, "Trade")
	if not pilot or pilot.piracy.routes.size() != 1:
		return false
	var lot: Dictionary = pilot.piracy.routes.front()
	if lot.source != pilot.docked or Catalog.system_of_site(lot.destination) != Catalog.LAVE_SYSTEM + 1 \
			or lot.good != "rations" or lot.quantity != 8 or lot.turns != 2 or lot.profit != 76 or pilot.piracy.escrow != lot.sale:
		return false
	print("Lave → Diso · ", lot.quantity, " т · ", lot.purchase, " + ", lot.cost, " + ", lot.profit, " = ", lot.sale, " кр.")
	_run(pilot, 600.0)
	print("Через две смены · ", pilot.piracy.history.front())
	return pilot.piracy.total == 1 and Flight.new().restore(pilot.snapshot())


func _factory() -> bool:
	var start := Flight.new()
	start.start_solar_voyage()
	start.target = MARS_HIGH
	start._dock()
	start.credits = FUNDS
	if not start.director.act(start, "invest"):
		return false
	_run(start, 1800.0)
	var pilot := _save(start, "Factory")
	if not pilot:
		return false
	var ledger := pilot.director.snapshot()
	var plant: Dictionary = ledger.plants[str(MARS_HIGH)]
	var board: Dictionary = ledger.councils[str(Catalog.SOLAR_SYSTEM)]
	print("Дополнительный выпуск · ", plant.extra, " т · доход ", plant.earned, " кр. · решение совета · ", Catalog.site(board.port).name)
	if plant.extra != 10 or plant.earned != 20 or plant.paid != 0 or board.port == MARS_HIGH:
		return false
	var cash := pilot.supply_network.available_cash(MARS_HIGH)
	if not pilot.director.act(pilot, "collect_trade") or pilot.director.act(pilot, "collect_trade"):
		return false
	print("После выплаты · ", pilot.credits, " кр.")
	return pilot.credits == FUNDS - 240 + 20 and cash - pilot.supply_network.available_cash(MARS_HIGH) == 20 \
		and Flight.new().restore(pilot.snapshot())

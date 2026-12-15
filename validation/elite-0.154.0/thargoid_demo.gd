extends SceneTree
## Run with --script /absolute/path/thargoid_demo.gd -- /output/Elite-0.154.0-Thargoids.zip
## Start the actual Quwaack voyage and use only flight controls to reach
## Miackce. A separate imported copy tests what happens after pressing Auto.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Start := preload("res://scripts/thargoid_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const QUWAACK := Start.QUWAACK
const MIACKCE := Start.MIACKCE
const STEP := 1.0 / 60.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or args[0].get_extension().to_lower() != "zip":
		printerr("Supply the destination ZIP path after --")
		quit(1)
		return
	var port := -1
	for colony: Dictionary in Catalog.thargoid_colonies():
		if colony.system == MIACKCE:
			port = colony.port
	var pilot := Start.create()
	if pilot == null:
		printerr("No Quwaack voyage")
		quit(1)
		return
	if port < 0 or not Flight.new().restore(pilot.snapshot()) or not _load(pilot):
		_failed(pilot, "surface")
		return
	var units := pilot.mining.cargo_amount("crystal")
	print("Mined ", units, " crystals at ", pilot.target_name(pilot.landed_site))
	if not _jump(pilot) or pilot.thargoid_level(port) < 1 or not pilot.select_target(port):
		_failed(pilot, "jump")
		return
	print("Target ", pilot.target_name(port), " at ", pilot.orbit_time, " s · ", pilot.ship.hull, "% hull")
	var result := Session.new().export_report(pilot.snapshot(), args[0])
	if not result.ok or result.flight_state_source != "live":
		_failed(pilot, "export")
		return
	var resumed := Flight.new()
	if Import.load_report(args[0], resumed.restore) != OK or resumed.system_id != MIACKCE or resumed.target != port \
			or resumed.docked >= 0 or resumed.autopilot or resumed.mining.cargo_amount("crystal") != units:
		_failed(resumed, "import")
		return
	resumed.set_autopilot(true)
	for tick in range(60 * 200):
		if not resumed.autopilot:
			break
		resumed.update(STEP, Vector2.ZERO, 0.0, false, false)
	if resumed.docked != port or not resumed.station_services_available() or resumed.ship.hull != pilot.ship.hull:
		_failed(resumed, "docking")
		return
	print("Docked · ", resumed.orbit_time, " s · ", resumed.ship.hull, "% hull · ", resumed.ship.fuel, " units fuel")
	if not resumed.thargoid_action("deliver", port) or resumed.mining.cargo_amount("crystal") != units - 1:
		_failed(resumed, "colony delivery")
		return
	print(resumed.status_message)
	if not resumed.market_trade("crystal", "sell", 1) or not resumed.dock_action():
		_failed(resumed, "trade or launch clearance")
		return
	for tick in range(60 * 15):
		if resumed.docked < 0:
			print("After import, docking, sale and departure · ", resumed.credits, " cr.")
			quit(0)
			return
		resumed.update(STEP, Vector2.ZERO, 0.0, false, false)
	_failed(resumed, "departure")


func _load(pilot: Flight) -> bool:
	if not pilot.scan_galaxy() or not pilot.system_known(MIACKCE):
		return false
	var moon := -1
	for site: int in Catalog.mines_for(QUWAACK):
		if Catalog.site(site).kind == "moon":
			moon = site
	if moon < 0 or not pilot.select_target(moon):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 200):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if pilot.landed_site != moon or not pilot.mine_action():
		return false
	pilot.update(25.0, Vector2.ZERO, 0.0, false, false)
	if not pilot.mine_action():
		return false
	pilot.update(5.0, Vector2.ZERO, 0.0, false, false)
	return pilot.mining.cargo_amount("crystal") > 0


func _jump(pilot: Flight) -> bool:
	# Wait safely on the surface until the second production shift ends.
	pilot.update(600.0 - pilot.orbit_time, Vector2.ZERO, 0.0, false, false)
	if not pilot.plan_jump(MIACKCE) or not pilot.dock_action():
		return false
	pilot.change_throttle(0.18)
	for tick in range(60 * 30):
		if pilot.jump_status(MIACKCE).ok:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not pilot.start_jump():
		return false
	for tick in range(60 * 15):
		if pilot.system_id == MIACKCE:
			return true
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _failed(pilot: Flight, stage: String) -> void:
	printerr(stage, " failed · ", pilot.system_id, " · ", pilot.status_message, " · epoch ", pilot.orbit_time, " · hull ", pilot.ship.hull, " · fuel ", pilot.ship.fuel, " · landed ", pilot.landed_site)
	quit(1)

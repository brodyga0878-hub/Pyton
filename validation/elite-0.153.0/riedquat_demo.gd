extends SceneTree
## A disposable, earned flight. Uses ordinary trade, launch, jump, navigation,
## docking, archive export and import without placing the pilot by hand.
const Start := preload("res://scripts/lave_voyage.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const RIEDQUAT := 949736
const STEP := 1.0 / 60.0


func _initialize() -> void:
	var pilot := Start.create()
	var path := OS.get_cmdline_user_args()[0]
	if not _fly(pilot):
		printerr("No flight · ", pilot.system_id, " · ", pilot.docked, " · ", pilot.status_message, " · ", pilot.ship.hull)
		quit(1)
		return
	print("Port · ", pilot.docked, " · Hull ", pilot.ship.hull, " · Cargo ", pilot.mining.cargo_amount("rations"), " · ", pilot.credits, " cr.")
	var io := Session.new()
	var result := io.export_report(pilot.snapshot(), path)
	if not result.ok or result.flight_state_source != "live":
		quit(2)
		return
	var restored := Flight.new()
	if Import.load_report(path, restored.restore) != OK or restored.docked != Havens.port_for(RIEDQUAT) or not _launch(restored):
		quit(3)
		return
	restored.change_throttle(0.10)
	for tick in range(900):
		restored.update(STEP, Vector2.ZERO, 0.0, false, false)
		var demand := restored.pirate_demand()
		if not demand.is_empty():
			print("Incoming · ", demand, " · ", snappedf((tick + 1) * STEP, 0.01), " s after launch")
			for choice: Dictionary in restored.comms_status().actions:
				if choice.has("pirate_id") and restored.comms_action(choice.id) and restored.mining.cargo_amount("rations") == 0:
					print("Radio verified · ", restored.status_message)
					quit(0)
					return
			break
	printerr("Radio unavailable · ", restored.ambient_status())
	quit(4)


func _launch(pilot: Flight) -> bool:
	if not pilot.dock_action():
		return false
	for i in range(900):
		if pilot.docked < 0:
			return true
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return false


func _fly(pilot: Flight) -> bool:
	if not pilot.market_trade("rations", "buy", 2) or not pilot.scan_galaxy() or not pilot.plan_jump(RIEDQUAT) or not _launch(pilot):
		return false
	pilot.change_throttle(0.18)
	for i in range(1500):
		if pilot.jump_status(RIEDQUAT).ok:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not pilot.start_jump():
		return false
	for i in range(1200):
		if pilot.system_id == RIEDQUAT:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	var port := Havens.port_for(RIEDQUAT)
	if pilot.system_id != RIEDQUAT or not pilot.select_target(port):
		return false
	pilot.set_autopilot(true)
	for i in range(60 * 200):
		if not pilot.autopilot:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	return pilot.docked == port and pilot.mining.cargo_amount("rations") == 2

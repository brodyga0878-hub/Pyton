extends SceneTree
## Load the public Riedquat pilot, then leave the controls idle under fire.
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const STEP := 1.0 / 60.0
const PORT := "1764891308"
var history := []


func _initialize() -> void:
	var pilot := Flight.new()
	var args := OS.get_cmdline_user_args()
	if Import.load_report(args[0], pilot.restore) != OK or not pilot.dock_action():
		quit(1)
		return
	for i in range(900):
		if pilot.docked < 0:
			break
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	pilot.change_throttle(0.10)
	var seen := {}
	var rescued := false
	for i in range(60 * 190):
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		var stage := ""
		if not pilot.pirate_demand().is_empty():
			stage = "demand"
			pilot.change_throttle(-1.0)
		elif pilot.escape_status().active:
			stage = "capsule"
		elif pilot.docked >= 0:
			stage = "rescued"
		elif pilot.ship.hull < 100:
			stage = "breach"
		if stage.is_empty() or seen.has(stage):
			continue
		seen[stage] = true
		var resumed := Flight.new()
		var result := Session.new().export_report(pilot.snapshot(), "user://current.zip")
		var valid: bool = result.ok and result.flight_state_source == "live" and Import.load_report(result.path, resumed.restore) == OK
		var entry := {"stage": stage, "time": snappedf((i + 1) * STEP, 0.01), "hull": pilot.ship.hull,
			"cargo": pilot.mining.cargo_amount("rations"), "loot": pilot.piracy.loot.get(PORT, {}).get("rations", 0), "credits": pilot.credits,
			"docked": pilot.docked, "archive": valid and resumed.piracy.snapshot() == pilot.piracy.snapshot() and resumed.mining.ore_hold == pilot.mining.ore_hold}
		history.append(entry)
		print(entry)
		if not entry.archive:
			quit(2)
			return
		pilot = resumed
		if stage == "capsule" and not pilot.request_rescue():
			quit(3)
			return
		if stage == "rescued":
			rescued = true
			break
	if not rescued or not seen.has("breach") or not seen.has("demand") or not seen.has("capsule") or pilot.mining.ore_hold != 0:
		printerr("Final state · ", pilot.status_message, " · ", pilot.ship.hull, " · ", pilot.ambient_status())
		quit(4)
		return
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(history, "\t") + "\n")
	f.close()
	quit(0)

extends SceneTree
# Timed before the transfer of control in Wolf 359. Both branches start from the exported ship.
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")


func _initialize() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	var path := folder.path_join("Elite-0.163.0-Raid.zip")
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	sim.apply_dos_ship(38)
	sim.target = 1764891747
	sim._dock()
	sim.roster.act(sim, "watch")
	sim._advance_world_calendar(300.0 * 30)
	sim._hold_docked_pose()
	var report := Session.new().export_report(sim.snapshot(), path)
	if not report.ok or report.flight_state_source != "live" or sim.piracy.cartels.raid.is_empty():
		quit(1)
		return
	print(sim.piracy.cartels.status(sim).text)
	quit(0 if _branch(path, false) and _branch(path, true) else 1)


func _branch(path: String, patrol: bool) -> bool:
	var sim := Flight.new()
	if Import.load_report(path, sim.restore) != OK:
		return false
	var rings := sim.piracy.cartels
	var target: int = rings.raid.target
	var owner: int = rings.owners[target]
	var before: Dictionary = rings.ledger.duplicate()
	if patrol and (not rings.act(sim, "ring_patrol") or rings.act(sim, "ring_patrol")):
		return false
	sim._advance_world_calendar(600.0)
	sim._hold_docked_pose()
	print("С дозором" if patrol else "Без вмешательства", " · ", rings.news, " · ", sim.credits, " кр.")
	return rings.raid.is_empty() and rings.ledger.stopped == before.stopped + int(patrol) \
		and rings.ledger.victories == before.victories + int(not patrol) and (rings.owners[target] == owner) == patrol \
		and sim.credits == (49910 if patrol else 50000) and Flight.new().restore(sim.snapshot())

extends SceneTree
## Start the pilot at the League port; all cargo, the outbreak of war,
## relief, ceasefire and eventual return deliveries follow actual clocks.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const D := preload("res://scripts/thargoid_diplomacy.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		quit(2)
		return
	if not _scenario(args[0].path_join("Elite-0.163.0-Hive.zip")):
		printerr("Hive relief checks failed")
		quit(1)
		return
	quit(0)


func _run(sim: Flight, shifts: int) -> void:
	sim._advance_world_calendar(300.0 * shifts)
	sim._hold_docked_pose()


func _scenario(path: String) -> bool:
	var start := Flight.new()
	start.credits = 5000
	start.system_id = C.VELAR_SYSTEM
	start.target = D.HUMAN[1]
	start.frame.reset_on_arrival()
	start._dock()
	_run(start, 11)
	if not start.market_trade("medical", "buy", 1) or not start.market_trade("alloys", "buy", 1):
		return false
	var archive := Session.new().export_report(start.snapshot(), path)
	var pilot := Flight.new()
	if not archive.ok or archive.flight_state_source != "live" or Import.load_report(path, pilot.restore) != OK:
		return false
	var status := pilot.hive_council.status(pilot)
	print("Улей · ", pilot.target_name(pilot.docked), " · ", pilot.credits, " кр. · ", status.text)
	if pilot.diplomacy_status().rows[1].phase != "Война" or not pilot.hive_council.act(pilot, "hive_aid"):
		return false
	if pilot.diplomacy_status().rows[1].phase != "Перемирие" or pilot.hive_council.act(pilot, "hive_shield"):
		return false
	var elapsed := 0
	while elapsed < 50 and not pilot.hive_council.status(pilot).actions.back().enabled:
		_run(pilot, 1)
		elapsed += 1
	var copy := Flight.new()
	if not copy.restore(pilot.snapshot()) or not copy.hive_council.act(copy, "hive_claim") or copy.hive_council.act(copy, "hive_claim"):
		return false
	print("Перемирие · после ", elapsed * 5, " игровых минут · ", copy.mining.cargo_amount("sterile_kits"), " т стерильных наборов")
	var alternate := Flight.new()
	if Import.load_report(path, alternate.restore) != OK or not alternate.hive_council.act(alternate, "hive_shield"):
		return false
	_run(alternate, 4)
	print("Другой выбор · ", alternate.diplomacy_status().rows[1].phase, " · ", alternate.hive_council.status(alternate).lines[0])
	return alternate.hive_council.protecting(1, 15) and copy.mining.cargo_amount("sterile_kits") == 2 \
		and Flight.new().restore(copy.snapshot()) and Flight.new().restore(alternate.snapshot())

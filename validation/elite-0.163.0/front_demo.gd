extends SceneTree
## The two outcomes are played from separate imports of the actual exported ZIP.
const Flight := preload("res://scripts/flight_sim.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const SYSTEM := C.TERRITORY_SYSTEMS[0]


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Provide an absolute destination directory after --")
		quit(2)
		return
	var path := args[0].path_join("Elite-0.163.0-Front.zip")
	var sim := Lave.create()
	sim.credits = 5000
	if not sim.territory.act(sim, "charter"):
		quit(1)
		return
	sim._advance_world_calendar(2400.0)
	sim._hold_docked_pose()
	var result := Session.new().export_report(sim.snapshot(), path)
	if not result.ok or result.flight_state_source != "live":
		quit(1)
		return
	print(sim.territory.status(sim).title, " · ", sim.territory.status(sim).text)
	quit(0 if _branch(path, false) and _branch(path, true) else 1)


func _branch(path: String, defend: bool) -> bool:
	var pilot := Flight.new()
	if Import.load_report(path, pilot.restore) != OK or pilot.territory.control(SYSTEM).get("round") != 1 \
			or pilot.customs_status(SYSTEM).authority != 0 or pilot.credits != 5000:
		return false
	if defend and (not pilot.territory.act(pilot, "support_defence") or pilot.territory.act(pilot, "support_assault")):
		return false
	pilot._advance_world_calendar(900.0)
	pilot._hold_docked_pose()
	var law := pilot.customs_status(SYSTEM)
	print("С обороной" if defend else "Без помощи", " · через 15 мин · ", law.authority_name,
		" · ", pilot.credits, " кр. · лимит медикаментов ", law.medical_allowance)
	return law.authority == (0 if defend else 1) and pilot.credits == (4880 if defend else 5000) \
		and pilot.territory.control(SYSTEM).stage == "peace" and Flight.new().restore(pilot.snapshot())

extends SceneTree
## Both branch points start with the actual theft of eight tonnes. The pilot
## can report the stolen cargo at Mars High or carry part of it from Wolf 359.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const MARS := 1764891747
const BASE := 1764890562
const WOLF := 906896
var folder := ""


func _initialize() -> void:
	folder = OS.get_cmdline_user_args()[0]
	if DirAccess.make_dir_recursive_absolute(folder) != OK or not _branches():
		printerr("Could not verify pirate base and police choices")
		quit(1)
		return
	quit(0)


func _save(sim: Flight, label: String) -> Flight:
	var path := folder.path_join("Elite-0.162.0-" + label + ".zip")
	var archive := Session.new().export_report(sim.snapshot(), path)
	var next := Flight.new()
	if not archive.ok or archive.flight_state_source != "live" or Import.load_report(path, next.restore) != OK:
		return null
	if next.underworld.snapshot() != sim.underworld.snapshot() or next.roster.snapshot() != sim.roster.snapshot() or next.piracy.snapshot() != sim.piracy.snapshot():
		return null
	print(label, " · ", next.target_name(next.docked), " · ", next.ship.active_name(), " · ", next.credits, " кр.")
	return next


func _run(sim: Flight, duration: float) -> void:
	sim._advance_world_calendar(duration)
	sim._hold_docked_pose()


func _select(sim: Flight) -> bool:
	for i in 6:
		if sim.underworld._current(sim) == BASE:
			print("Выбор базы · ", i)
			return true
		sim.underworld.act(sim, "next_base")
	return false


func _dock(sim: Flight, site: int) -> void:
	sim.cancel_route()
	sim.system_id = Catalog.system_of_site(site)
	sim.cartography.mark_discovered(sim.system_id, sim.orbit_time)
	sim.frame.reset_on_arrival()
	sim.target = site
	sim.planned_target = -1
	sim._dock()

func _jump(sim: Flight, goal: int) -> bool:
	if sim.jump_target != goal:
		return false
	if sim.docked >= 0:
		sim._launch()
		sim.position = sim.target_gate(Catalog.star_for(sim.system_id))
		sim.velocity = Vector3.ZERO
	var fuel := sim.ship.active_jump_fuel()
	var fare := sim.jump_tariff(sim.system_id, goal)
	if not sim.start_jump():
		printerr(sim.status_message)
		return false
	for step in range(300):
		sim.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if sim.jump_seconds_left <= 0.0:
			break
	print("Jump · ", Catalog.system(sim.system_id).name, " · ", fuel, " → ", sim.ship.active_jump_fuel())
	return sim.system_id == goal and sim.ship.active_jump_fuel() == fuel - fare


func _branches() -> bool:
	var start := Flight.new()
	start.start_solar_voyage()
	start.credits = 50000
	start.apply_dos_ship(38)
	_dock(start, MARS)
	if not start.roster.act(start, "watch"):
		return false
	_run(start, 600.0)
	var key := str(BASE)
	if start.underworld.bases.get(key, {}).get("arrivals") != 8:
		return false
	var police := _save(start, "Patrol")
	if not police or not _select(police) or not police.underworld.act(police, "report_base"):
		return false
	_run(police, 300.0)
	var row: Dictionary = police.underworld.bases[key]
	print("Рейд · ", row)
	if row.seized != 8 or row.closed != 2 or not Flight.new().restore(police.snapshot()):
		return false
	if not _select(start) or not start.underworld.act(start, "plot_base") or not _jump(start, WOLF):
		return false
	_dock(start, BASE)
	var pilot := _save(start, "Haven")
	if not pilot:
		return false
	print("База · ", pilot.underworld.status(pilot))
	if not pilot.underworld.act(pilot, "take_job") or not pilot.underworld.act(pilot, "plot_job"):
		return false
	var lot: Dictionary = pilot.underworld.job
	if lot.target != MARS or lot.quantity != 4 or lot.good != "rations" or not _jump(pilot, Catalog.SOLAR_SYSTEM):
		return false
	_dock(pilot, MARS)
	var before := pilot.credits
	if not pilot.underworld.act(pilot, "deliver_job"):
		return false
	print("Получено · ", pilot.credits - before, " кр. Остаток на складе · ", pilot.piracy.loot.get(key, {}))
	return pilot.credits > before and not pilot.underworld.act(pilot, "deliver_job") and Flight.new().restore(pilot.snapshot())

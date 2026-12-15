extends SceneTree
## -- /output/directory /output/report.json
## Arrival fixture on shift 84, eco drive and automatic pump with eight canisters.
## The cities, survey reports and live stocks come from the normal world clock.
## Reload the ZIP before touching the board. No position edits after loading.
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Board := preload("res://scripts/expansion_board.gd")
const STEP := 1.0 / 60.0
const PREFIX := "Elite-0.156.0"
var _archive: String
var _image: String
var _pilot := Flight.new()
var _board := Board.new()
var _checks := 0
var _errors: Array[String] = []
var _report := {}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or args[1].get_extension() != "json":
		printerr("Supply -- /output/directory /output/report.json")
		quit(2)
		return
	_archive = args[0].path_join(PREFIX + "-Scouts.zip")
	_image = args[0].path_join(PREFIX + "-scouts.png")
	_report = {"version": ProjectSettings.get_setting("application/config/version"), "schema": Flight.SAVE_SCHEMA,
		"scope": "Desktop Godot. Vehoeth arrival fixture on shift 84 with eco drive, automatic pump and eight hydrogen canisters, imported demo ZIP, live chart, paid jump, autopilot landing, extraction, liftoff, return, docking and ore sale at 60 physics steps/s."}
	root.add_child(_board)
	_board.thargoid_requested.connect(_receive)
	if _check("Elite-" + str(_report.version) == PREFIX and Flight.SAVE_SCHEMA == 93, "Game version") and _prepare():
		if await _accept():
			_travel()
	_board.queue_free()
	await process_frame
	_report["checks"] = _checks
	_report["failures"] = _errors
	var out := FileAccess.open(args[1], FileAccess.WRITE)
	if not out:
		quit(3)
		return
	out.store_string(JSON.stringify(_report, "  ", true, true) + "\n")
	out.close()
	for error: String in _errors:
		printerr(error)
	print("Vehoeth survey: %d checks, %d failures." % [_checks, _errors.size()])
	quit(int(not _errors.is_empty()))


func _prepare() -> bool:
	var start := Flight.new()
	start._advance_world_calendar(84 * Flight.Thargoids.SHIFT)
	start._port_account.leave()
	start.docked = -1
	start.system_id = C.THARGOID_SYSTEMS[5]
	start.cartography.mark_discovered(start.system_id, start.orbit_time)
	start.target = C.star_for(start.system_id)
	start.position = start.target_position(start.target) + Vector3.BACK * (C.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	start.velocity = start.target_velocity(start.target)
	start.ship.eco_upgraded = true
	start.ship.fuel_pump = true
	if not _check(start.ship.set_pump_mode("reaction") and start.mining.insert_cargo(Flight.Economy.HYDROGEN, 8), "Arrival loadout"):
		return false
	var archive := Session.new().export_report(start.snapshot(), _archive)
	if not _check(archive.ok and archive.flight_state_source == "live"
			and Import.load_file(_archive, _pilot.restore).error == OK, "Live archive and cold import"):
		return false
	_report["sample_sha256"] = FileAccess.get_sha256(_archive)
	_report["start"] = _state()
	var survey := _pilot.thargoid_survey_status()
	if not _check(survey.phase == "survey" and survey.progress == 50 and survey.origin == "Vehoeth"
			and survey.name == "Electra" and survey.reports.size() == 1, "The second reconnaissance flight is halfway through"):
		return false
	var first: Dictionary = survey.reports[0]
	_report["next_system"] = survey.name
	_report["next_report_in"] = survey.remaining
	_report["offer"] = first
	return _check(first.available and first.name == "Pleione" and not first.known and C.site(first.site).name == "Pleione 3c",
		"The pilot has a fresh report and no prior discovery")


func _accept() -> bool:
	_board.open(_pilot)
	await _settle()
	_board._thargoid_tab.pressed.emit()
	await _settle()
	if not _check(_board._survey_rows.size() == 1, "The survey row is present"):
		return false
	var pane := _board._thargoid_report
	var button: Button = _board._survey_rows[0].button
	pane.scroll_vertical = roundi(_board._survey.get_global_rect().position.y - pane.get_global_rect().position.y - 5)
	_board._thargoid_scroll.scroll_vertical = int(_board._thargoid_scroll.get_v_scroll_bar().max_value)
	await _settle()
	if not _check(button.text == "Принять сигнал" and pane.get_global_rect().encloses(button.get_global_rect()),
			"Fully visible signal button"):
		return false
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		if not _check(root.get_texture().get_image().save_png(_image) == OK, "Save the survey frame"):
			return false
		_report["screenshot_sha256"] = FileAccess.get_sha256(_image)
	button.pressed.emit()
	await _settle()
	var first: Dictionary = _report.offer
	if not _check(_pilot.system_known(first.system) and _pilot.jump_target == -1 and button.text == "Курс к системе"
			and _pilot.credits == _report.start.credits and _pilot.ship.fuel == _report.start.fuel,
			"The signal reveals Pleione without paying for or launching a jump"):
		return false
	button.pressed.emit()
	_board.close()
	return _check(_pilot.jump_target == first.system and _pilot.jump_seconds_left <= 0.0, "One known jump to Pleione")


func _receive(action: String, site: int) -> void:
	_check(_pilot.thargoid_action(action, site), action)
	_board.refresh(_pilot.status_message)


func _settle() -> void:
	for frame in range(4):
		await process_frame


func _travel() -> void:
	var first: Dictionary = _report.offer
	var initial := _pilot.ship.active_jump_fuel()
	var fare := _pilot.jump_tariff(_pilot.system_id, first.system)
	_report["fare"] = fare
	_report["light_years"] = C.jump_distance(_pilot.system_id, first.system)
	if not _check(fare > 0 and _pilot.start_jump(), "The jump command is available"):
		return
	for t in range(60 * 20):
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		if _pilot.system_id == first.system:
			break
	_report["arrival"] = _state()
	if not _check(_pilot.system_id == first.system and _pilot.ship.active_jump_fuel() == initial - fare
			and _pilot.thargoid_action("survey_route", first.site) and _pilot.target == first.site, "Paid leg and local selection"):
		return
	_pilot.set_autopilot(true)
	for t in range(60 * 250):
		if not _pilot.autopilot:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_report["landing"] = _state()
	if not _check(_pilot.landed_site == first.site and _pilot.ship.hull == 100.0 and _pilot.ship.fuel > 0.0
			and Flight.new().restore(_pilot.snapshot()), "Safe landing and restore"):
		return
	var initial_stock := _pilot.mining.reserve_at(first.site)
	if not _check(_pilot.mine_action(), "Deploy the rig"):
		return
	for t in range(60 * 30):
		if _pilot.mining.phase == Flight.MiningRig.READY:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	if not _check(_pilot.mine_action(), "Recall the rig"):
		return
	for t in range(60 * 10):
		if _pilot.mining.phase == Flight.MiningRig.STOWED:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_report["extraction"] = _state()
	_check(_pilot.mining.cargo_amount("ore") > 0 and _pilot.mining.cargo_amount("ore") == initial_stock - _pilot.mining.reserve_at(first.site),
		"Extracted ore balances actual supply")
	_check(_pilot.select_target(C.star_for(_pilot.system_id)) and _pilot.dock_action() and _pilot.landed_site < 0
		and Flight.new().restore(_pilot.snapshot()), "Launch with cargo and restore")
	_report["liftoff"] = _state()
	_return_home()


func _return_home() -> void:
	var home: int = C.THARGOID_SYSTEMS[5]
	var port := C.FIRST_THARGOID_SITE + 5
	var initial := _pilot.ship.active_jump_fuel()
	if not _check(_pilot.thargoid_action("route", port) and _pilot.jump_target == home, "Plot the return with ore"):
		return
	_pilot.change_throttle(0.18)
	for tick in range(60 * 30):
		if _pilot.jump_status(home).ok:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	var fare := _pilot.jump_tariff(_pilot.system_id, home)
	_report["return_fare"] = fare
	if not _check(_pilot.start_jump(), "Leave the planet and charge the return jump"):
		return
	for t in range(60 * 20):
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		if _pilot.system_id == home:
			break
	if not _check(_pilot.system_id == home and _pilot.ship.active_jump_fuel() == initial - fare
			and _pilot.thargoid_action("route", port) and _pilot.target == port, "Return to the port with the ore"):
		return
	_pilot.set_autopilot(true)
	for t in range(60 * 200):
		if not _pilot.autopilot:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	_report["docked"] = _state()
	if not _check(_pilot.docked == port and _pilot.ship.fuel > 0.0 and _pilot.ship.hull == 100
			and _pilot.mining.cargo_amount("ore") == _report.extraction.ore, "Return with a safe fuel reserve and intact cargo"):
		return
	var count := _pilot.mining.cargo_amount("ore")
	var quote := _pilot.market_quote("ore", "sell", count)
	var before := _pilot.credits
	_check(quote.ok and _pilot.market_trade("ore", "sell", count) and _pilot.credits == before + quote.cost
		and _pilot.mining.cargo_amount("ore") == 0 and _pilot.market.stock(port, "ore") == quote.stock + count
		and Flight.new().restore(_pilot.snapshot()), "The full sale reaches the market and survives a reload")
	_report["sold"] = _state()


func _state() -> Dictionary:
	return {"system": C.system(_pilot.system_id).name, "epoch": _pilot.orbit_time, "credits": _pilot.credits,
		"ore": _pilot.mining.cargo_amount("ore"), "fuel": _pilot.ship.fuel, "hull": _pilot.ship.hull,
		"jump_fuel": _pilot.ship.active_jump_fuel(), "hydrogen": _pilot.mining.cargo_amount(Flight.Economy.HYDROGEN),
		"landed": _pilot.landed_site, "target": _pilot.target_name(_pilot.target)}


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_errors.append(label)
	return condition

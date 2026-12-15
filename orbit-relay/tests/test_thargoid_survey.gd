extends SceneTree
## The expedition follows the game clock. A separate arrival fixture at its
## departure star exercises the normal paid jump and approach to Pleione 3c.
const Board := preload("res://scripts/expansion_board.gd")
const C := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Galaxy := preload("res://scripts/galaxy_map.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Session := preload("res://scripts/session_io.gd")
const SHIFT := Flight.Thargoids.SHIFT
const STEP := 1.0 / 60.0
const PLEIONE := 410811145
const WORLD := 1764891677
const ARCHIVE := "user://test-survey-checkpoint.zip"

var _checks := 0
var _errors: Array[String] = []
var _view := SubViewport.new()
var _board := Board.new()
var _pilot: Flight


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_timeline()
	_deposits()
	root.add_child(_view)
	_view.add_child(_board)
	_board.thargoid_requested.connect(_receive)
	for size: Vector2i in [Vector2i(854, 480), Vector2i(1280, 720), Vector2i(1544, 720)]:
		_view.size = size
		await _screen()
	_view.queue_free()
	await process_frame
	if FileAccess.file_exists(ARCHIVE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ARCHIVE))
	for message in _errors:
		printerr(message)
	print("Thargoid survey: %d checks, %d failures." % [_checks, _errors.size()])
	quit(int(not _errors.is_empty()))


func _timeline() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(71 * SHIFT - 1.0)
	var status := pilot.thargoid_survey_status()
	_check(status.phase == "building" and status.cities == 5 and not pilot.thargoid_action("survey_signal", WORLD),
		"All six cities must exist before surveying")
	pilot._advance_world_calendar(1.0)
	status = pilot.thargoid_survey_status()
	_check(status.phase == "outbound" and status.name == "Pleione" and status.origin == "Vehoeth"
		and status.total == 3 and status.progress == 0 and status.remaining == 7 * SHIFT, "First flight follows the nearest DOS system")
	pilot._advance_world_calendar(2 * SHIFT + 63.0)
	pilot._hold_docked_pose()
	status = pilot.thargoid_survey_status()
	_check(status.phase == "survey" and status.remaining == 5 * SHIFT - 63.0, "In-progress scan uses the actual shift boundary")
	var copy := Flight.new()
	var report := Session.new().export_report(pilot.snapshot(), ARCHIVE)
	if not _check(report.ok and report.flight_state_source == "live" and Import.load_file(ARCHIVE, copy.restore).error == OK
			and copy.thargoid_survey_status() == status, "ZIP retains an unfinished sortie"):
		return
	pilot._advance_world_calendar(status.remaining - 1.0)
	status = pilot.thargoid_survey_status()
	_check(status.phase == "return" and status.remaining == 1.0 and status.reports.is_empty()
		and not pilot.thargoid_action("survey_signal", WORLD), "No intelligence before return")
	pilot._advance_world_calendar(1.0)
	status = pilot.thargoid_survey_status()
	if not _check(status.reports.size() == 1 and status.name == "Electra" and not pilot.system_known(PLEIONE),
			"The first report leaves discovery to the pilot"):
		return
	_check(status.reports[0].site == WORLD and not pilot.thargoid_action("survey_route", WORLD)
		and not pilot.thargoid_action("survey_signal", 1764891538), "No route to unknown planets or unverified coordinates")
	pilot._advance_world_calendar(12 * SHIFT)
	status = pilot.thargoid_survey_status()
	_check(status.reports.size() == 2 and status.name == "Alcyone", "Electra takes longer to scan")
	for step in range(11):
		pilot._advance_world_calendar(SHIFT)
	copy._advance_world_calendar(101 * SHIFT - copy.orbit_time)
	var prior := pilot.snapshot()
	status = pilot.thargoid_survey_status()
	_check(status == copy.thargoid_survey_status() and status.phase == "done" and status.progress == 100
		and pilot.snapshot() == prior and pilot.thargoids.fleet == 21, "Replayed calendar agrees with a skip and reading preserves the world")
	if not _check(status.reports.size() == 3, "Three unoccupied systems, excluding the existing port at Polaris"):
		return
	_check(status.reports[1].deposits.ore.name == "Electra 1" and status.reports[2].site < 0
		and status.reports[2].missing == ["лёд", "кристаллы"] and not pilot.thargoid_action("survey_signal", 1764891530),
		"Ore alone at Alcyone is not enough")
	for row: Dictionary in status.reports:
		_check(C.system(row.system).name == C.sector_reference(row.system).name and C.ports_for(row.system).is_empty()
			and row.sector == C.sector_coordinates(row.system) and not pilot.thargoids.controls(row.system)
			and not pilot.system_known(row.system), "Original DOS name and real chart coordinates without annexation")
		for good: String in row.deposits:
			var item: Dictionary = row.deposits[good]
			_check(C.is_dos_site(item.site) and C.is_mine_site(item.site) and item.site in C.targets_for(row.system)
				and item.name == C.site(item.site).dos_name and item.units == pilot.mining.reserve_at(item.site),
				"Flight target and deposit agree with the live system")
	copy.cartography.legacy_layout = true
	_check(copy.thargoid_survey_status().reports.is_empty() and not copy.thargoid_action("survey_signal", WORLD),
		"Older chart geometry cannot inherit current coordinates")


func _deposits() -> void:
	var pilot := Flight.new()
	pilot._advance_world_calendar(101 * SHIFT)
	var row: Dictionary = pilot.thargoid_survey_status().reports[0]
	_check(row.site == WORLD and row.deposits.ore.units == 299 and row.deposits.ice.units == 293
		and row.deposits.crystal.units == 287, "The richest rocky planet and two supporting deposits")
	pilot._rig_fleet.current().site_id = WORLD
	row = pilot.thargoid_survey_status().reports[0]
	_check(row.deposits.ore.name == "Pleione 3d" and not pilot.thargoid_action("survey_signal", WORLD),
		"A working drill prevents a stale signal and promotes the next planet")
	pilot._rig_fleet.current().site_id = -1
	pilot.mining.extract_remote(WORLD, 80)
	row = pilot.thargoid_survey_status().reports[0]
	_check(row.deposits.ore.name == "Pleione 3d", "The assessment tracks actual depletion")
	pilot.mining.extract_remote(row.deposits.ice.site, 267)
	row = pilot.thargoid_survey_status().reports[0]
	_check(not row.available and row.missing == ["лёд"] and not pilot.thargoid_action("survey_signal", 1764891678),
		"Three units of ice must remain above the protected reserve")


func _receive(action: String, site: int) -> void:
	var ok := _pilot.thargoid_action(action, site)
	_check(ok, "Board dispatches a valid request · " + action)
	_board.refresh(_pilot.status_message)


func _screen() -> void:
	_pilot = Flight.new()
	_pilot._advance_world_calendar(101 * SHIFT)
	_pilot._port_account.leave()
	_pilot.docked = -1
	_pilot.system_id = C.THARGOID_SYSTEMS[5]
	_pilot.cartography.mark_discovered(_pilot.system_id, _pilot.orbit_time)
	_pilot.target = C.star_for(_pilot.system_id)
	_pilot.position = _pilot.target_position(_pilot.target) + Vector3.BACK * (C.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	_pilot.velocity = _pilot.target_velocity(_pilot.target)
	_pilot.ship.eco_upgraded = true
	_pilot.ship.fuel_pump = true
	_pilot.ship.set_pump_mode("reaction")
	_pilot.mining.insert_cargo(Flight.Economy.HYDROGEN, 8)
	var before := _pilot.snapshot()
	_board.open(_pilot)
	await _settle()
	await _tap(_board._thargoid_tab)
	if not _check(_board._survey_rows.size() == 3 and _pilot.snapshot() == before and not _pilot.system_known(PLEIONE),
			"Opening the board alone cannot accept a signal"):
		return
	var pane := _board._thargoid_report
	var row := _board._survey_rows[0]
	var button: Button = row.button
	var area := pane.get_global_rect()
	_check(_view.get_visible_rect().encloses(area) and "Pleione 3c" in row.result.text
		and "32, 31" in row.target.text and "299" in row.result.text and "3 / 3" in _board._survey_phase.text
		and not _board._survey_rows[2].button.visible, "Left-hand report uses the screened planet and omits the rejected action")
	for item: Dictionary in _board._survey_rows:
		for node: Control in [item.result, item.target, item.button]:
			var rect := node.get_global_rect()
			_check(not node.visible or (rect.position.x >= area.position.x and rect.end.x <= area.end.x),
				"Intelligence stays inside its column")
	var previous := _pilot.known_systems().size()
	_scroll(pane, button)
	await _settle()
	var center := button.get_global_rect().get_center()
	_touch(center, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.position = center - Vector2(0, 85)
	drag.relative = Vector2(0, -85)
	_view.push_input(drag, true)
	_touch(drag.position, false)
	await _settle()
	_check(not _pilot.system_known(PLEIONE) and pane.scroll_vertical > 0, "Dragging the offer only scrolls the report")
	_scroll(pane, button)
	await _settle()
	await _tap(button)
	_check(_pilot.system_known(PLEIONE) and _pilot.known_systems().size() == previous + 1 and _pilot.jump_target == -1
		and _pilot.credits == before.credits and _pilot.thargoids.trust == 0 and _pilot.cartography.observation_time(WORLD) < 0
		and button.text == "Курс к системе", "A signal only reveals the chosen system")
	var after := _pilot.snapshot()
	var loaded := Flight.new()
	_check(not _pilot.thargoid_action("survey_signal", WORLD) and _pilot.snapshot() == after and loaded.restore(after)
		and loaded.system_known(PLEIONE) and loaded.thargoid_survey_status() == _pilot.thargoid_survey_status(),
		"Repeated acceptance has no effects and the chart survives a save")
	_scroll(pane, button)
	await _settle()
	await _tap(button)
	_check(_pilot.jump_target == PLEIONE and _pilot.jump_seconds_left <= 0.0, "Separate route action plans the leg without launching")
	_board.close()
	var galaxy := Galaxy.new()
	_view.add_child(galaxy)
	galaxy.open(_pilot)
	await _settle()
	galaxy._toggle_directory()
	galaxy._campaign_search.text = "Pleione"
	galaxy._campaign_search.text_changed.emit("Pleione")
	await _settle()
	_check(galaxy._listed_systems() == [PLEIONE] and galaxy._system_buttons.has(PLEIONE), "The coordinates are searchable in the real chart")
	galaxy.close()
	galaxy.queue_free()
	await _settle()
	if _view.size.x == 1280:
		_fly()


func _fly() -> void:
	var initial := _pilot.ship.active_jump_fuel()
	var cost := _pilot.jump_tariff(_pilot.system_id, PLEIONE)
	if not _check(cost > 0 and _pilot.start_jump() and not _pilot.thargoid_action("survey_route", WORLD),
			"Drive charges and rejects route changes while travelling"):
		return
	for t in range(60 * 20):
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
		if _pilot.system_id == PLEIONE:
			break
	if not _check(_pilot.system_id == PLEIONE and _pilot.ship.active_jump_fuel() == initial - cost
			and _pilot.thargoid_action("survey_route", WORLD) and _pilot.target == WORLD, "Normal paid arrival and local selection"):
		return
	_pilot.set_autopilot(true)
	for t in range(60 * 250):
		if not _pilot.autopilot:
			break
		_pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	var state := _pilot.snapshot()
	var copy := Flight.new()
	if not _check(_pilot.landed_site == WORLD and _pilot.ship.hull == 100.0 and _pilot.ship.fuel > 0.0 and copy.restore(state),
			"The recommended planet is reachable and supports a saved landing"):
		return
	var before := copy.snapshot()
	state.velocity[0] += 0.001
	_check(not copy.restore(state) and copy.snapshot() == before, "A forged velocity still fails atomically on a distant rotating planet")
	var archive := Session.new().export_report(before, ARCHIVE)
	_check(archive.ok and archive.flight_state_source == "live" and Import.load_file(ARCHIVE, copy.restore).error == OK
		and copy.velocity == _pilot.velocity and copy.dock_action() and copy.landed_site < 0 and copy.ship.hull == 100.0,
		"The pilot resumes from a ZIP on the rotating surface and can lift off")


func _scroll(pane: ScrollContainer, button: Button) -> void:
	pane.scroll_vertical += roundi(button.get_global_rect().get_center().y - pane.get_global_rect().get_center().y)


func _settle() -> void:
	for frame in range(3):
		await process_frame


func _tap(button: Button) -> void:
	_check(button.is_visible_in_tree() and not button.disabled and button.size.y >= 44
		and _view.get_visible_rect().encloses(button.get_global_rect()), "Reachable touch control · " + button.text)
	var center := button.get_global_rect().get_center()
	_touch(center, true)
	_touch(center, false)
	await _settle()


func _touch(point: Vector2, down: bool) -> void:
	var tap := InputEventScreenTouch.new()
	tap.index = 3
	tap.position = point
	tap.pressed = down
	_view.push_input(tap, true)


func _check(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_errors.append("%s · %s" % [_view.size, message])
	return condition

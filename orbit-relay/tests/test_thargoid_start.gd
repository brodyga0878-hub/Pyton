extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const Start := preload("res://scripts/thargoid_voyage.gd")
const Startup := preload("res://voyage_start.tscn")

var _checks := 0
var _failures: Array[String] = []
var _view: SubViewport


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	if _expect(not FileAccess.file_exists(Session.SAVE_PATH) and not FileAccess.file_exists(Session.BACKUP_PATH),
			"Use a clean isolated directory for autoload and backup tests"):
		await _menu()
		_crystals_and_jump()
	for failure in _failures:
		printerr(failure)
	print("Thargoid start: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _menu() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(854, 480)
	_view.own_world_3d = true
	root.add_child(_view)
	var game := Startup.instantiate()
	_view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	await process_frame
	await process_frame
	var menu: CanvasLayer = game._voyages
	var start: Button = menu._actions.new_thargoid
	_expect(start.text == "Рейс к таргоидам" and not start.disabled, "Thargoid start appears in the main menu")
	_layout(menu)
	await _tap(start)
	_expect(menu._pending_action == "new_thargoid" and "Радиоскан" in menu._prompt.text
		and "кристалл" in menu._prompt.text and "Miackce" in menu._prompt.text and "Улей" in menu._prompt.text
		and "10 игровых минут" in menu._prompt.text and not game._flight_active
		and not FileAccess.file_exists(Session.SAVE_PATH),
		"First run explains the radio scan, mining and docking before making a save")
	menu.handle_back()
	_expect(not game._flight_active and menu._pending_action.is_empty(), "Back cancels the proposed flight")
	await _tap(menu._actions.new)
	game.flight.credits = 825
	game._handle_action("voyages")
	var before := FileAccess.get_file_as_bytes(Session.SAVE_PATH)
	for size: Vector2i in [Vector2i(1543, 720), Vector2i(1024, 600), Vector2i(800, 450), Vector2i(854, 480)]:
		_view.size = size
		await process_frame
		await process_frame
		_layout(menu)
		await _tap(start)
		var screen := _view.get_visible_rect()
		_expect(menu._actions.new_lave.disabled and menu._actions.new_deep.disabled
			and "автосохранение" in menu._prompt.text and screen.encloses(menu._prompt.get_global_rect())
			and screen.encloses(menu._accept.get_global_rect()) and screen.encloses(menu._cancel.get_global_rect()),
			"Warning and both choices fit the landscape display %s" % size)
		await _tap(menu._cancel)
		_expect(game.flight.credits == 825 and before == FileAccess.get_file_as_bytes(Session.SAVE_PATH),
			"Cancellation preserves the live pilot and the saved flight")
	await _tap(start)
	await _tap(menu._accept)
	var previous := Flight.new()
	var saved := Flight.new()
	_expect(previous.restore(Session.load_single_state(Session.BACKUP_PATH))
		and previous.credits == 825 and previous.system_id == Catalog.HOME_SYSTEM,
		"The outgoing commander can be recovered after switching")
	_expect(game._flight_active and not menu.is_open() and game._hud._input_enabled
		and game.flight.system_id == Start.QUWAACK and saved.restore(Session.load_single_state(Session.SAVE_PATH))
		and saved.system_id == Start.QUWAACK and saved.position.is_equal_approx(game.flight.position),
		"Confirmation opens the cockpit and saves a playable expedition")
	_view.queue_free()
	await process_frame


func _layout(menu: CanvasLayer) -> void:
	var screen := _view.get_visible_rect()
	var previous: Array[Rect2] = []
	for action in ["continue", "new", "new_deep", "new_lave", "new_solar", "new_thargoid", "import", "recover", "delete"]:
		var button: Button = menu._actions[action]
		var rect := button.get_global_rect()
		_expect(button.is_visible_in_tree() and screen.encloses(rect) and rect.size.y >= 44
			and not previous.any(func(other: Rect2) -> bool: return other.intersects(rect)),
			"Visible, separate touch target for %s on %s" % [action, screen.size])
		previous.append(rect)


func _tap(button: Button) -> void:
	await process_frame
	var point := button.get_global_rect().get_center()
	for down in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 3
		touch.position = point
		touch.pressed = down
		_view.push_input(touch, true)
	await process_frame
	await process_frame


func _crystals_and_jump() -> void:
	var pilot := Start.create()
	if not _expect(pilot != null and pilot.system_id == Start.QUWAACK and pilot.docked < 0
			and pilot.target == Catalog.star_for(Start.QUWAACK) and not pilot.legacy_galaxy()
			and pilot.position.distance_to(pilot.target_position(pilot.target)) > Catalog.SCOOP_OUTER
			and pilot.orbit_time == 0.0 and pilot.ship.fuel == pilot.ship.capacity()
			and pilot.ship.jump_fuel == pilot.ship.jump_capacity() and pilot.mining.ore_hold == 0,
			"The pilot starts clear of Quwaack with full tanks, no cargo and a fresh clock"):
		return
	if not _expect(not pilot.system_known(Start.MIACKCE) and pilot.scan_galaxy()
			and pilot.system_known(Start.MIACKCE) and pilot.route_preview(Start.MIACKCE).available,
			"One ordinary radio scan reveals a reachable Miackce"):
		return
	var moon := -1
	for site: int in Catalog.mines_for(Start.QUWAACK):
		if Catalog.site(site).kind == "moon" and Catalog.site(site).resource == "crystal":
			moon = site
	if not _expect(moon >= 0 and Catalog.site(moon).name == "Quwaack I-а" and pilot.select_target(moon),
			"The advertised moon is a selectable crystal deposit"):
		return
	pilot.set_autopilot(true)
	for tick in range(60 * 200):
		if not pilot.autopilot:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.landed_site == moon and pilot.mine_action(), "Autopilot lands and the drill deploys"):
		return
	pilot.update(25.0, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.mine_action(), "The pilot can recover the mining module"):
		return
	pilot.update(5.0, Vector2.ZERO, 0.0, false, false)
	var resumed := Flight.new()
	_expect(pilot.mining.cargo_amount("crystal") > 0 and resumed.restore(pilot.snapshot())
		and resumed.landed_site == moon and resumed.mining.cargo_amount("crystal") == pilot.mining.cargo_amount("crystal")
		and resumed.plan_jump(Start.MIACKCE) and resumed.dock_action(),
		"After loading on the surface, crystals remain aboard and take-off still works")


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

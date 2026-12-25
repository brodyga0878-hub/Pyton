extends SceneTree
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Lave := preload("res://scripts/lave_voyage.gd")
const MARS := 1764891747
var viewport := SubViewport.new()
var checks := 0
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1
	return ok


func _settle() -> void:
	for i in 3:
		await process_frame


func _tap(button: Button, cancel := false) -> void:
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 4
		event.pressed = pressed
		event.canceled = not pressed and cancel
		event.position = button.get_global_rect().get_center()
		viewport.push_input(event, true)
		if pressed:
			var move := InputEventScreenDrag.new()
			move.index = 4
			move.position = event.position + Vector2.ONE
			viewport.push_input(move, true)
	await _settle()


func _command(panel: CanvasLayer, id: String, cancel := false) -> void:
	var key: Variant = panel._commands.find_key(id)
	if _check(key != null, "Command available " + id):
		await _tap(panel._buttons[key], cancel)


func _run() -> void:
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var game := Game.instantiate()
	game.show_voyage_menu_on_launch = false
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.set_level(0)
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.target = MARS
	pilot._dock()
	pilot.credits = 5000
	game._activate_voyage(pilot, "")
	game._handle_action("journal")
	await _settle()
	var panel: CanvasLayer = game._world
	_check(game._journal.is_open() and game._journal._world_button.get_global_rect().end.x <= 854, "Journal entry fits phone")
	await _tap(game._journal._world_button)
	if not _check(panel.is_open() and not game._journal.is_open() and game._overlay_open(), "Journal to world with one touch"):
		quit(1)
		return
	for page: String in panel.PAGES:
		await _tap(panel._buttons["tab_" + page])
		_check(panel.page == page and not panel._title.text.is_empty() and not panel._detail.text.is_empty(), "Populated tab " + page)
		_check(panel._layout.size.x <= 854 and panel._layout.size.y <= 480, "Layout " + page + " " + str(panel._layout.size))
		for button: Button in panel._buttons.values():
			if button.visible:
				var rect := button.get_global_rect()
				_check(rect.size.y >= 46 and rect.end.x <= 854 and rect.end.y <= 480, "Touch target " + button.text + " " + str(rect))
	await _tap(panel._buttons.tab_guild)
	await _command(panel, "join", true)
	_check(pilot.guild.status(pilot).stage == "join", "Cancelled touch ignored")
	await _command(panel, "join")
	_check(pilot.guild.status(pilot).stage == "board", "Guild membership")
	await _tap(panel._buttons.tab_business)
	await _command(panel, "invest")
	_check(pilot.credits == 5000 and panel._result.visible, "Confirm paid actions")
	await _command(panel, "invest")
	_check(pilot.credits == 4760, "One debit")
	await _tap(panel._buttons.tab_bases)
	var site: String = panel._title.text
	await _command(panel, "next_base")
	_check(panel._title.text != site, "Next port")
	await _tap(panel._buttons.tab_law)
	await _command(panel, "police")
	_check(game._comms.is_open() and not panel.is_open(), "Police communications")
	game._close_comms()
	var other := Lave.create()
	other.credits = 5000
	game._activate_voyage(other, "")
	game._open_world()
	await _settle()
	await _tap(panel._buttons.tab_business)
	await _command(panel, "trade_open")
	await _command(panel, "trade_open")
	_check(other.credits == 4925, "Buy link")
	game._close_world()
	other._advance_world_calendar(300.0)
	other._hold_docked_pose()
	game._open_world()
	await _settle()
	await _tap(panel._buttons.tab_haul)
	_check(panel._detail.text.contains("×8") and panel._log.text.contains("380"), "Real freight and escrow")
	var ship := int(other.piracy.routes[0].ship)
	var captain := other.piracy.captain(ship)
	_check(panel._detail.text.contains(captain.name) and panel._detail.text.contains("76 кр."), "Captain and delivery economics")
	await _command(panel, "crew")
	_check(panel._ship == ship and panel._title.text.contains(captain.registration), "Select captain from current shipment")
	await _command(panel, "previous_ship")
	_check(panel._ship == 24, "Wrap around carrier register")
	await _command(panel, "next_ship")
	_check(panel._ship == 1, "Back to first ship")
	await _command(panel, "trips")
	_check(panel._ship == 0 and panel._log.text.contains("380"), "Back to real shipment")
	await _command(panel, "hire")
	await _command(panel, "hire")
	_check(other.credits == 4775 and other.piracy.guards.has(str(other.system_id)), "Pay once for protection of this system")
	await _tap(panel._buttons.strategy)
	for page: String in ["territory", "cartels", "fleet", "hive", "company"]:
		await _tap(panel._buttons["tab_" + page])
		_check(panel.page == page and not panel._title.text.is_empty(), "Strategy page " + page)
	await _command(panel, "co_open")
	_check(other.credits == 4775, "Confirm incorporation")
	await _command(panel, "co_open")
	_check(other.credits == 4275 and other.company.snapshot().cash == 500, "Move capital once")
	await _tap(panel._buttons.tab_territory)
	await _command(panel, "charter")
	_check(not other.territory.snapshot().is_empty(), "Launch construction")
	await _tap(panel._buttons.strategy)
	_check(panel.page == "haul", "Restore previous tab")
	await _tap(panel._buttons.close)
	_check(not game._overlay_open(), "Return to flight")
	viewport.queue_free()
	await _settle()
	print("World panel: %d checks, %d failures." % [checks, failures])
	quit(1 if failures else 0)

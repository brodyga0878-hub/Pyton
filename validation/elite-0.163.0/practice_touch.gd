extends SceneTree
# Validate the actual practice ZIPs with release and drag events sent
# through the main scene. Headless checks do not emulate the Android driver.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const DEMOS := {"Front":"territory", "Fleet":"fleet", "Raid":"cartels", "Hive":"hive", "Bank":"company", "Supply":"market"}
var view := SubViewport.new()
var checks := 0
var touches := 0
var failures := []
var context := ""
var panel: CanvasLayer


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		printerr(context, " ", label)
		failures.append(context + " " + label)
	return ok


func _settle() -> void:
	for i in 3:
		await process_frame


func _tap(control: Button) -> void:
	if not _check(control.is_visible_in_tree() and not control.disabled and Rect2(Vector2.ZERO, view.size).encloses(control.get_global_rect()),
			"Available %s %s" % [control.text, control.get_global_rect()]):
		return
	touches += 1
	for pressed: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 4
		event.pressed = pressed
		event.position = control.get_global_rect().get_center()
		view.push_input(event, true)
		if pressed:
			var move := InputEventScreenDrag.new()
			move.index = 4
			move.position = event.position + Vector2.ONE
			view.push_input(move, true)
	await _settle()


func _command(id: String) -> void:
	var key: Variant = panel._commands.find_key(id)
	if _check(key != null, "Command " + id):
		await _tap(panel._buttons[key])


func _run() -> void:
	var folder := OS.get_cmdline_user_args()[0]
	root.add_child(view)
	var game := Game.instantiate()
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._audio.set_level(0)
	panel = game._world
	for size: Vector2i in [Vector2i(854,480), Vector2i(1544,720)]:
		view.size = size
		await _settle()
		for mode: int in [Settings.DOS_HUD, Settings.HD_HUD]:
			game.presentation.hud_mode = mode
			game._apply_presentation()
			for demo: String in DEMOS:
				context = "%s / %d / %s" % [size, mode, demo]
				var pilot := Flight.new()
				if not _check(Import.load_report(folder.path_join("Elite-0.163.0-" + demo + ".zip"), pilot.restore) == OK, "Import ZIP"):
					continue
				game._activate_voyage(pilot, "")
				if demo == "Supply":
					game._update_display(1.0)
					await _settle()
					await _tap(game._hud._actions["market"])
					var market: CanvasLayer = game._market
					await _tap(market._next_group)
					await _tap(market._next_group)
					await _tap(market._goods_buttons["power_cells"])
					await _tap(market._sell_max_button)
					_check(market._quantity == 8 and pilot.mining.cargo_amount("power_cells") == 8, "Select power cells")
					var account := pilot.credits
					await _tap(market._sell_button)
					_check(pilot.mining.cargo_amount("power_cells") == 0 and pilot.credits == account + 626, "Diso delivery")
					game._close_market()
					_check(not game._overlay_open() and Flight.new().restore(pilot.snapshot()), "Market return")
					continue
				game._handle_action("journal")
				await _settle()
				await _tap(game._journal._world_button)
				if not _check(panel.is_open() and not game._journal.is_open(), "World opens"):
					continue
				if not panel.STRATEGY.has(panel.page):
					await _tap(panel._buttons.strategy)
				await _tap(panel._buttons["tab_" + str(DEMOS[demo])])
				_check(panel.page == DEMOS[demo] and panel._layout.size.x <= size.x and panel._layout.size.y <= size.y, "Content extends past viewport")
				_check(panel._scroll.size.y > 100 and panel._scroll.size.x >= 410, "Readable card")
				var before := pilot.credits
				var orders := {"Front":"support_defence", "Raid":"ring_patrol", "Fleet":"co_auto", "Hive":"hive_aid", "Bank":"co_fund"}
				var order: String = orders[demo]
				var unchanged := pilot.snapshot().duplicate(true)
				await _command(order)
				_check(unchanged == pilot.snapshot(), "Nothing charged or dispatched before confirmation")
				await _tap(panel._buttons.strategy)
				await _tap(panel._buttons.strategy)
				_check(panel.page == DEMOS[demo], "Return to strategy page")
				await _command(order)
				_check(unchanged == pilot.snapshot(), "Stale confirmation cleared")
				await _command(order)
				match demo:
					"Front":
						_check(pilot.credits == before - 120 and pilot.territory._rows[0].side == 1, "Back defence once")
					"Fleet":
						var ship := pilot.company._selected()
						_check(pilot.credits == before and not ship.auto and ship.lot.quantity == 6, "Keep active haul")
					"Raid":
						_check(pilot.credits == before - 90 and pilot.piracy.cartels.raid.side == 2, "Request patrol once")
					"Hive":
						_check(pilot.mining.cargo_amount("medical") == 0 and pilot.diplomacy_status().rows[1].phase == "Перемирие", "Ceasefire")
					"Bank":
						_check(pilot.credits == before - 500 and pilot.company._book.cash == 500, "Credit firm once")
						for id: String in ["co_fund","co_fund","co_repay","co_repay"]:
							await _command(id)
							await _command(id)
						_check(pilot.company._book.debt == 0 and pilot.company._book.cash == 419 and pilot.credits == before - 1500, "Rescue from default")
				await _tap(panel._buttons.close)
				_check(not game._overlay_open() and Flight.new().restore(pilot.snapshot()), "Return to flight and save")
	view.queue_free()
	await _settle()
	var summary := {"checks":checks,"touches":touches,"failures":failures,"verified":failures.is_empty(),
		"settings":["DOS","HD"],"widths":[854,1544],"demos":DEMOS.keys(), "physical_device":false}
	print(JSON.stringify(summary))
	var file := FileAccess.open(folder.path_join("practice_touch.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(summary, "  ", true) + "\n")
	file.close()
	quit(int(not failures.is_empty()))

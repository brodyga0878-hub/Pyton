extends SceneTree
# Validate the actual practice ZIPs with release/drag/cancel events sent
# through the main scene. Headless checks do not emulate the Android driver.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const DEMOS := {"Guild":"guild","Haven":"bases","Patrol":"law","Factory":"business","Trade":"haul"}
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
				if not _check(Import.load_report(folder.path_join("Elite-0.162.0-" + demo + ".zip"), pilot.restore) == OK, "Import ZIP"):
					continue
				game._activate_voyage(pilot, "")
				game._handle_action("journal")
				await _settle()
				await _tap(game._journal._world_button)
				if not _check(panel.is_open() and not game._journal.is_open(), "World opens"):
					continue
				await _tap(panel._buttons["tab_" + str(DEMOS[demo])])
				_check(panel.page == DEMOS[demo] and panel._layout.size.x <= size.x and panel._layout.size.y <= size.y, "Content extends past viewport")
				_check(panel._scroll.size.y > 100 and panel._scroll.size.x >= 410, "Readable card")
				var before := pilot.credits
				match demo:
					"Guild":
						_check(panel._detail.text.contains("RC-578") and panel._detail.text.contains("825"), "Correct target")
						await _command("cancel")
						_check(pilot.guild.hunting(), "Confirm first")
						await _tap(panel._buttons.tab_pilots)
						await _tap(panel._buttons.tab_guild)
						await _command("cancel")
						_check(pilot.guild.hunting(), "Old confirmation cleared")
					"Trade":
						_check(panel._detail.text.contains("Susanne Camus") and panel._log.text.contains("380"), "Crew and sale")
						await _command("crew")
						_check(panel._title.text.contains("QZ-977"), "Captain register")
						await _command("trips")
						await _command("hire")
						_check(pilot.credits == before, "No premature charge")
						await _command("hire")
						_check(pilot.credits == before - 150 and pilot.piracy_status().guard_left == 12, "Guard contract")
					"Patrol":
						_check(panel._title.text.contains("Wolf 359"), "Nearest pirate base")
						await _command("report_base")
						await _command("report_base")
						_check(pilot.underworld.bases["1764890562"].tip == 1, "Police received tip")
					"Haven":
						var free := pilot.mining.free_capacity()
						await _command("take_job")
						_check(pilot.underworld.job.is_empty(), "No premature assignment")
						await _command("take_job")
						_check(pilot.mining.free_capacity() == free - 4, "Cargo occupies four tonnes")
						await _command("return_job")
						await _command("return_job")
						_check(pilot.mining.free_capacity() == free and pilot.credits == before, "Return goods safely")
					"Factory":
						await _command("collect_trade")
						_check(pilot.credits == before + 20, "Paid exactly once")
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

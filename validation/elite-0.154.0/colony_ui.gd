extends SceneTree
## Run with --script /absolute/path/colony_ui.gd -- /output/directory.
## The simulation develops the first colony before a disposable pilot
## is docked there with three units of the requested commodity.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Board := preload("res://scripts/expansion_board.gd")


func _initialize() -> void:
	_capture.call_deferred()


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Supply the output directory after --")
		quit(1)
		return
	var pilot := Flight.new()
	pilot._advance_world_calendar(600.0)
	pilot._port_account.leave()
	pilot.system_id = Catalog.THARGOID_SYSTEMS[0]
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.target = Catalog.FIRST_THARGOID_SITE
	if not pilot.station_operational(pilot.target):
		printerr("The first colony has not opened")
		quit(1)
		return
	pilot._dock()
	var colony: Dictionary = pilot.thargoid_status().colonies[0]
	if colony.port != pilot.docked or not pilot.mining.insert_cargo(colony.good, 3):
		printerr("Could not stage the docked pilot's cargo")
		quit(1)
		return
	var board := Board.new()
	root.add_child(board)
	board.thargoid_requested.connect(func(action: String, port: int) -> void:
		if pilot.thargoid_action(action, port):
			board.refresh(pilot.status_message))
	board.open(pilot)
	await _settle()
	board._thargoid_tab.pressed.emit()
	await _settle()
	var deliver: Button = board._thargoid_rows[0].deliver
	if deliver.disabled or not deliver.is_visible_in_tree():
		printerr("No delivery available in the active port")
		quit(1)
		return
	var original := pilot.credits
	deliver.pressed.emit()
	await _settle()
	board._thargoid_confirm.pressed.emit()
	await _settle()
	if pilot.credits != original + colony.reward or pilot.mining.cargo_amount(colony.good) != 2:
		printerr("Delivery did not settle")
		quit(1)
		return
	await RenderingServer.frame_post_draw
	var path := args[0].path_join("Elite-0.154.0-colony.png")
	var error := root.get_texture().get_image().save_png(path)
	if error != OK:
		printerr(error_string(error))
	else:
		print(path, " · ", board._thargoid_message.text)
	board.queue_free()
	await process_frame
	quit(int(error != OK))


func _settle() -> void:
	for frame in range(3):
		await process_frame

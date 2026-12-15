extends SceneTree
## Run from the project or the APK asset pack with isolated user data.
## The initial port and cargo are fixtures. The departure, ambush, combat
## lock, radio exchange and all visible controls come from the game.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Camera := preload("res://scripts/flight_camera.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Link := preload("res://scripts/flight_comms_view.gd")
const RIEDQUAT := 949736


func _initialize() -> void:
	_capture.call_deferred()


func _depart(pilot: Flight) -> bool:
	pilot._port_account.leave()
	pilot.system_id = RIEDQUAT
	pilot.cartography.mark_discovered(RIEDQUAT, pilot.orbit_time)
	pilot.target = Havens.port_for(RIEDQUAT)
	pilot._dock()
	if not pilot.mining.insert_cargo("medical", 5) or not pilot.dock_action():
		return false
	for tick in range(60 * 15):
		if pilot.docked < 0:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if pilot.docked >= 0 or not pilot.select_target(Catalog.star_for(RIEDQUAT)):
		return false
	pilot.change_throttle(0.10)
	for tick in range(60 * 10):
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		if not pilot.pirate_demand().is_empty():
			return pilot.ambient_status().danger
	return false


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or DirAccess.make_dir_recursive_absolute(args[0]) != OK:
		printerr("Supply the output directory after --")
		quit(1)
		return
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._comms.set_process(false)
	game.presentation.change("hud_mode", Settings.COMPACT_HUD)
	game.presentation.change("quality", 2)
	game._apply_presentation()
	var pilot := Flight.new()
	game.flight = pilot
	if not _depart(pilot):
		printerr("No live ambush on departure from Riedquat")
		quit(1)
		return
	var offer := pilot.pirate_demand()
	var warning := pilot.status_message
	if not pilot.select_combat_contact(offer.id):
		printerr("The pirate cannot be selected")
		quit(1)
		return
	game._update_display(1.0)
	game._hud.notify(warning)
	if not await _frame(args[0], "encounter"):
		quit(1)
		return
	# Pan the same in-game orbital camera back toward the port and planet.
	game._select_camera_view(Camera.Mode.ORBIT)
	game._update_display(0.5)
	game._view.drag_orbit_camera(Vector2(424, -30))
	game._update_display(0.5)
	game._handle_action("comms")
	var panel: Link = game._comms
	panel._process(Link.CONNECT_TIME + 0.25)
	game._update_display(0.0)
	await process_frame
	await process_frame
	var transfer: Button
	for command: Dictionary in pilot.comms_status(panel.contact_id()).actions:
		if command.get("pirate_id", "") == offer.id:
			transfer = panel._buttons.get(command.id)
	if not panel.is_open() or panel.contact_id() != offer.id or not is_instance_valid(transfer) \
			or transfer.disabled or not transfer.is_visible_in_tree() or not panel._scroll.get_global_rect().encloses(transfer.get_global_rect()) \
			or pilot.mining.cargo_amount(offer.good) != 5:
		printerr("The live demand is missing, clipped or already settled")
		quit(1)
		return
	print(offer.id, " · ", panel._summary.text, " · ", transfer.text)
	var ok := await _frame(args[0], "radio")
	game.queue_free()
	await process_frame
	quit(int(not ok))


func _frame(output: String, suffix: String) -> bool:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var path := output.path_join("Elite-0.153.0-pirate-%s.png" % suffix)
	var error := root.get_texture().get_image().save_png(path)
	if error != OK:
		printerr(error_string(error))
	else:
		print(path)
	return error == OK

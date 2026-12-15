extends SceneTree
## Run with --script /absolute/path/piracy_ui.gd -- /output/directory.
## This disposable pilot earns money by flying the London courier job.
## The scenario then places the pilot at Lomas Orbiter in Wolf 359.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Market := preload("res://scripts/port_market.gd")
const Pirates := preload("res://scripts/pirate_ports.gd")
const WOLF_359 := 906896
const SYSTEMS := [Catalog.LAVE_SYSTEM, 949735, 949738, 949736, WOLF_359, Catalog.SOLAR_SYSTEM]


func _initialize() -> void:
	_capture.call_deferred()


func _fly(pilot: Flight, target: int) -> bool:
	if pilot.docked >= 0:
		if not pilot.dock_action():
			return false
		for tick in range(60 * 15):
			if pilot.docked < 0:
				break
			pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	if pilot.docked >= 0 or not pilot.select_target(target):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 150):
		if not pilot.autopilot:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
	return pilot.docked == target


func _capture() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Supply the output directory after --")
		quit(1)
		return
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	if not _fly(pilot, Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)):
		printerr("Could not dock at London")
		quit(1)
		return
	var job := pilot.courier_offer()
	if job.is_empty() or not pilot.accept_courier(job.id) or not _fly(pilot, job.stops[0]) or not pilot.contract_action():
		printerr("Could not deliver the courier contract")
		quit(1)
		return
	for system: int in SYSTEMS:
		pilot.cartography.mark_discovered(system, pilot.orbit_time)
		pilot.supply_network.activate(system)
	pilot._port_account.leave()
	pilot.system_id = WOLF_359
	pilot.target = Pirates.port_for(WOLF_359)
	pilot._dock()
	var status: Dictionary
	for shift in range(1, 51):
		var previous := pilot.orbit_time
		pilot.orbit_time += 300.0
		pilot._advance_market_clock(previous)
		if shift < 20:
			continue
		status = pilot.piracy_status()
		if status.available and status.haven and not status.history.is_empty() and not status.routes.is_empty() \
				and status.loot.any(func(item: Dictionary) -> bool: return item.can_buy and item.stock > 1):
			print("Active terminal after ", shift, " shifts")
			break
	pilot._hold_docked_pose()
	if not status.available or not status.haven or status.loot.is_empty():
		printerr("No warehouse activity in Wolf 359")
		quit(1)
		return
	var panel := Market.new()
	root.add_child(panel)
	panel.piracy_requested.connect(func(action: String, good: String) -> void:
		pilot.piracy_action(action, good)
		panel.show_trade_receipt(pilot.status_message)
		panel.refresh())
	panel.open(pilot)
	await process_frame
	for tab: Button in [panel._freight_tab, panel._piracy_tab]:
		if not tab.is_visible_in_tree() or tab.disabled:
			printerr("Unavailable tab ", tab.text)
			quit(1)
			return
		tab.pressed.emit()
		await process_frame
		await process_frame
	for index in range(status.loot.size()):
		var item: Dictionary = status.loot[index]
		if item.can_buy and item.stock > 1:
			var before := pilot.credits
			panel._piracy_rows[index].buy.pressed.emit()
			await process_frame
			panel._piracy_confirm.pressed.emit()
			if pilot.credits != before - item.buy or pilot.mining.cargo_amount(item.good) < 1:
				printerr("Purchase did not settle")
				quit(1)
				return
			print(panel._piracy_message.text)
			break
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var path := args[0].path_join("Elite-0.153.0-piracy.png")
	var error := root.get_texture().get_image().save_png(path)
	if error != OK:
		printerr(error_string(error))
	else:
		print(path, " · ", panel._freight_count.text, " · ", panel._piracy_totals.text)
	panel.queue_free()
	await process_frame
	quit(int(error != OK))

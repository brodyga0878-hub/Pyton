extends SceneTree
## Run with --script /absolute/path/economy_ui.gd -- /output/directory.
## This uses only resources shipped in the game and a disposable pilot.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Market := preload("res://scripts/port_market.gd")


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
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	if not _fly(pilot, london):
		printerr("Could not dock at London")
		quit(1)
		return
	# Earn the starting capital through London's orbital delivery.
	var job := pilot.courier_offer()
	if job.is_empty() or not pilot.accept_courier(job.id) or not _fly(pilot, job.stops[0]) or not pilot.contract_action():
		printerr("Could not deliver the courier contract")
		quit(1)
		return
	var capital := pilot.credits
	if not pilot.market_trade("ice", "buy", 2) or not _fly(pilot, london):
		printerr("Could not return with the ice")
		quit(1)
		return
	pilot._advance_world_calendar(600.0)
	pilot._hold_docked_pose()
	var sale := pilot.market_quote("ice", "sell", 2)
	var before := pilot.credits
	var panel := Market.new()
	root.add_child(panel)
	panel.trade_requested.connect(func(good: String, side: String, quantity: int, hidden: bool) -> void:
		if pilot.market_trade(good, side, quantity, hidden):
			panel.show_trade_receipt(pilot.status_message)
		panel.refresh())
	panel.open(pilot)
	await process_frame
	await process_frame
	panel._goods_buttons["ice"].pressed.emit()
	panel._plus_button.pressed.emit()
	panel._sell_button.pressed.emit()
	if not sale.ok or pilot.credits != before + sale.cost or pilot.mining.cargo_amount("ice") != 0:
		printerr("Ice sale failed")
		quit(1)
		return
	print("Courier reward ", capital, ", bought for ", capital - before, ", sold for ", sale.cost, ", balance ", pilot.credits)
	for tab: Button in [panel._freight_tab, panel._supply_tab]:
		if not tab.is_visible_in_tree() or tab.disabled:
			printerr("Unavailable tab ", tab.text)
			quit(1)
			return
		tab.pressed.emit()
		await process_frame
		await process_frame
	await RenderingServer.frame_post_draw
	if not panel._supply_list.is_visible_in_tree() or panel._supply_production.text.is_empty() \
			or not panel._supply_receipt.is_visible_in_tree() or panel._supply_receipt.text != pilot.status_message:
		printerr("The supply panel did not show a production report")
		quit(1)
		return
	var path := args[0].path_join("Elite-0.152.0-economy.png")
	var error := root.get_texture().get_image().save_png(path)
	if error != OK:
		printerr(error_string(error))
	else:
		print(path, " · ", panel._freight_count.text, " · ", panel._supply_production.text)
	panel.queue_free()
	await process_frame
	quit(int(error != OK))

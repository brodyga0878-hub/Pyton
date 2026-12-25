extends SceneTree
# Render the real interface while replaying the published training saves.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Import := preload("res://scripts/voyage_import.gd")
var prefix := ""


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	prefix = OS.get_cmdline_user_args()[0].path_join("Elite-0.163.0-")
	for name: String in ["Front", "Fleet", "Raid", "Hive", "Bank", "Supply"]:
		if OS.get_cmdline_user_args().size() > 1 and not name in OS.get_cmdline_user_args():
			continue
		var pilot := Flight.new()
		if Import.load_report(prefix + name + ".zip", pilot.restore) != OK:
			quit(1)
			return
		game._activate_voyage(pilot, "")
		game._update_display(4.0)
		await process_frame
		if name == "Supply":
			game._handle_action("market")
			var market: Variant = game._market
			market._next_group.pressed.emit()
			market._next_group.pressed.emit()
			market._goods_buttons["power_cells"].pressed.emit()
			market._sell_max_button.pressed.emit()
			await _frame("supply")
			game._close_market()
			continue
		game._handle_action("journal")
		await process_frame
		if name == "Front":
			await _frame("journal")
		game._journal._world_button.pressed.emit()
		var panel: Variant = game._world
		if name == "Front":
			await _frame("overview")
		if not panel.STRATEGY.has(panel.page):
			panel._buttons.strategy.pressed.emit()
		var tabs := {"Front":"territory", "Fleet":"fleet", "Raid":"cartels", "Hive":"hive", "Bank":"company"}
		panel._buttons["tab_" + tabs[name]].pressed.emit()
		await _frame(name.to_lower())
		panel._buttons.close.pressed.emit()
		await process_frame
	game.queue_free()
	await process_frame
	quit(0)


func _frame(key: String) -> void:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(prefix + key + ".png") != OK:
		quit(2)
	print("Captured ", key, " ", frame.get_size())

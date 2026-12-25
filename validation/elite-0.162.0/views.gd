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
	prefix = OS.get_cmdline_user_args()[0].path_join("Elite-0.162.0-")
	for name: String in ["Patrol", "Guild", "Trade", "Factory", "Haven"]:
		var pilot := Flight.new()
		if Import.load_report(prefix + name + ".zip", pilot.restore) != OK:
			quit(1)
			return
		game._activate_voyage(pilot, "")
		game._update_display(4.0)
		await process_frame
		game._handle_action("journal")
		await process_frame
		if name == "Patrol":
			await _frame("journal")
		game._journal._world_button.pressed.emit()
		var panel: Variant = game._world
		match name:
			"Patrol":
				panel._buttons.tab_pilots.pressed.emit()
				await _frame("pilots")
				panel._buttons.tab_law.pressed.emit()
				for i in 6:
					if pilot.underworld._current(pilot) == 1764890562:
						break
					panel._buttons[panel._commands.find_key("next_base")].pressed.emit()
				await _frame("police")
			"Guild":
				panel._buttons.tab_guild.pressed.emit()
				await _frame("guild")
			"Trade":
				panel._buttons.tab_haul.pressed.emit()
				await _frame("trade")
				panel._buttons[panel._commands.find_key("crew")].pressed.emit()
				await _frame("captain")
			"Factory":
				panel._buttons.tab_business.pressed.emit()
				await _frame("factory")
			"Haven":
				panel._buttons.tab_bases.pressed.emit()
				await _frame("haven")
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

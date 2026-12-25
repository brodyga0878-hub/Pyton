extends SceneTree
# Launch from the distributed ZIPs and use the real operations buttons.
const Settings := preload("res://scripts/display_settings.gd")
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
	prefix = OS.get_cmdline_user_args()[0].path_join("Elite-0.161.0-")
	var demos := ["Wiccan", "Junior", "Werner", "Convoy"]
	if OS.get_cmdline_user_args().size() > 1:
		demos = ["Convoy"]
	for name: String in demos:
		var pilot := Flight.new()
		if Import.load_report(prefix + name + ".zip", pilot.restore) != OK:
			quit(1)
			return
		if name == "Convoy":
			game._activate_voyage(pilot, "Рейс продолжен.")
			game._update_display(4.1)
			await _frame("convoy")
			for mode: int in [Settings.DOS_HUD, Settings.HD_HUD]:
				game.presentation.hud_mode = mode
				game._apply_presentation()
				game._update_display(0.0)
				await _frame("dos" if mode == Settings.DOS_HUD else "hd")
			var contacts := pilot.ambient.contacts(pilot)
			for ship: Dictionary in contacts:
				if ship.role == "trader":
					if not pilot.comms_action("report", ship.id):
						quit(3)
						return
					game._open_comms(ship.id)
					await _frame("radio")
					break
			continue
		game.flight = pilot
		game._update_display(0.0)
		await process_frame
		game._open_operations()
		var panel: Variant = game._operations_panel
		match name:
			"Wiccan":
				panel._buttons.tab_race.pressed.emit()
				await _frame("race")
				panel._buttons.enter.pressed.emit()
				await _frame("start")
			"Junior":
				panel._buttons.tab_dos.pressed.emit()
				await _frame("contracts")
				panel._buttons.accept.pressed.emit()
				panel._buttons.original.pressed.emit()
				await _frame("letter")
			"Werner":
				panel._buttons.tab_turner.pressed.emit()
				panel._buttons.flowers.pressed.emit()
				await _frame("agent")
		game._close_operations()
	quit(0)


func _frame(key: String) -> void:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(prefix + key + ".png") != OK:
		quit(2)
	print("Captured ", key, " ", frame.get_size())

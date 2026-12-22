extends SceneTree
# Automated UI captures with a fresh pilot and a stopped simulation clock.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Services := preload("res://scripts/port_services.gd")
var prefix := ""

func _initialize() -> void:
	_start.call_deferred()

func _start() -> void:
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	prefix = OS.get_cmdline_user_args()[0].path_join("Elite-0.159.0-")
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.target = Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	pilot._dock()
	game.flight = pilot
	game._update_display(0.0)
	await process_frame
	game._market.open(pilot)
	game._market._historical_goods.pressed.emit()
	await _frame("market")
	game._market._change_group(3)
	game._market._select_good("battle_weapons")
	await _frame("goods")
	game._market.close()
	game._services.open(pilot)
	game._services._yard_toggle.pressed.emit()
	game._services._yard_tabs[Services.YardPage.DOS].pressed.emit()
	await _frame("ships")
	game._services.close()
	game._operations_panel.open(pilot)
	game._operations_panel._buttons.tab_turner.pressed.emit()
	await _frame("turner")
	game._operations_panel._buttons.tab_courier.pressed.emit()
	await _frame("courier")
	quit(0)

func _frame(key: String) -> void:
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(prefix + key + ".png") != OK:
		quit(2)
	print("Captured ", key, " ", frame.get_size())

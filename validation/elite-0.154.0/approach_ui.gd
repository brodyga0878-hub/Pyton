extends SceneTree
## Capture the actual final approach and normal HUD at 60 physics ticks/s.
## The exported ZIP must be in the output directory before running this probe.
const Game := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Settings := preload("res://scripts/display_settings.gd")
const Import := preload("res://scripts/voyage_import.gd")
const C := preload("res://scripts/sector_catalog.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var output := OS.get_cmdline_user_args()[0]
	var pilot := Flight.new()
	if Import.load_report(output.path_join("Elite-0.154.0-Thargoids.zip"), pilot.restore) != OK:
		quit(1)
		return
	var game := Game.instantiate()
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.presentation.change("hud_mode", Settings.COMPACT_HUD)
	game.presentation.change("quality", 2)
	game._apply_presentation()
	game.flight = pilot
	pilot.set_autopilot(true)
	var checkpoints := [240, 150, 100, 75, 58, 38]
	for tick in range(60 * 200):
		if not pilot.autopilot:
			break
		pilot.update(1.0 / 60.0, Vector2.ZERO, 0.0, false, false)
		var d := pilot.position.distance_to(pilot.target_position(C.FIRST_THARGOID_SITE))
		if tick % 25 == 0 or d < 265.0:
			game._update_display(1.0 / 60.0 if d < 265.0 else 25.0 / 60.0)
		if checkpoints.is_empty() or d > float(checkpoints[0]):
			continue
		var point := int(checkpoints.pop_front())
		await process_frame
		await process_frame
		await RenderingServer.frame_post_draw
		var path := output.path_join("Elite-0.154.0-approach-%d.png" % point)
		var result := root.get_texture().get_image().save_png(path)
		if result != OK:
			quit(2)
			return
		print("Saved ", path, " at ", d, " m, ", pilot.ship.hull, "% hull")
	if pilot.docked != C.FIRST_THARGOID_SITE or pilot.ship.hull != 100.0:
		quit(3)
		return
	quit(0)

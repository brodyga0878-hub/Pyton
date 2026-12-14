extends SceneTree
## Capture the two new screens using the game's own controls and graphics renderer.
const GalaxyMap := preload("res://scripts/galaxy_map.gd")
const Expedition := preload("res://scripts/deep_expedition.gd")
const Flight := preload("res://scripts/flight_sim.gd")


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var map := GalaxyMap.new()
	root.add_child(map)
	var pilot := Expedition.create()
	map.deep_scan_requested.connect(func() -> void: pilot.scan_deep_space())
	map.open(pilot)
	await process_frame
	await process_frame
	map._scan_deep_space()
	await process_frame
	map._next_deep_result()
	await _save("bridges")
	map.close()
	var solar := Flight.new()
	solar.start_solar_voyage()
	map.open(solar)
	await process_frame
	map._toggle_dossier()
	map._set_dossier_page(GalaxyMap.DossierPage.ARCHIVE)
	await process_frame
	await process_frame
	await process_frame
	var y := map._dossier_dos.get_global_rect().position.y - map._dossier_scroll.get_global_rect().position.y
	map._dossier_scroll.scroll_vertical = roundi(y)
	await _save("dossier")
	map.queue_free()
	await process_frame
	quit(0)


func _save(suffix: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var filename := "Elite-0.150.0-%s.png" % suffix
	var code := root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(filename))
	if code != OK:
		push_error(error_string(code))
		quit(1)

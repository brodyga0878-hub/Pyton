extends SceneTree
## Capture the real chart, filtering and selection from the project or APK.
## A disposable pilot starts near Earth, then a second at Gateway.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const LocalMap := preload("res://scripts/sector_map.gd")


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	if OS.get_cmdline_user_args().size() != 1:
		printerr("Supply the output directory after --")
		quit(1)
		return
	var map := LocalMap.new()
	root.add_child(map)
	var sol := Flight.new()
	sol.start_solar_voyage()
	map.open(sol)
	await process_frame
	await process_frame
	map._ports_filter.pressed.emit()
	map._solar_search.text = "Земля"
	map._solar_search.text_changed.emit(map._solar_search.text)
	await process_frame
	await process_frame
	if map._solar_matches.size() != 10 or not await _select(map, Catalog.dos_target(sol.system_id, 6), "sol"):
		quit(1)
		return
	map.close()
	var gateway := Flight.new()
	gateway._port_account.leave()
	gateway.docked = -1
	gateway.system_id = Catalog.GATEWAY_SYSTEM
	gateway.cartography.mark_discovered(gateway.system_id, 0.0)
	gateway.target = Catalog.star_for(gateway.system_id)
	gateway.position = gateway.target_position(gateway.target) + Vector3.BACK * (Catalog.SCOOP_OUTER + Flight.ARRIVAL_OFFSET)
	gateway.velocity = gateway.target_velocity(gateway.target)
	map.open(gateway)
	await process_frame
	await process_frame
	map._solar_search.text = "Sarajevo"
	map._solar_search.text_changed.emit(map._solar_search.text)
	await process_frame
	await process_frame
	if map._solar_matches.size() != 2 or not await _select(map, Catalog.dos_target(gateway.system_id, 23), "gateway"):
		quit(1)
		return
	map.queue_free()
	await process_frame
	quit(0)


func _select(map: LocalMap, target: int, suffix: String) -> bool:
	if not target in map._solar_matches:
		return false
	map._site_buttons[target].pressed.emit()
	if suffix == "sol":
		map._vicinity_button.pressed.emit()
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	if map._candidate != target or map._select_button.disabled:
		return false
	var name := "Elite-0.151.0-%s.png" % suffix
	var code := root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0].path_join(name))
	if code != OK:
		printerr(error_string(code))
	return code == OK

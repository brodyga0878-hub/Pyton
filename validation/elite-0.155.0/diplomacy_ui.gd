extends SceneTree
## -- /output/directory containing both Elite-0.155.0-{Contact,Phiandze}.zip
## Show the public mission save, import the crisis save, then use the
## confirmation dialog to mediate a ceasefire with the League.

const Flight := preload("res://scripts/flight_sim.gd")
const Import := preload("res://scripts/voyage_import.gd")
const Board := preload("res://scripts/expansion_board.gd")
var output := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		printerr("Supply the directory containing the Contact and Phiandze ZIPs")
		quit(1)
		return
	output = args[0]
	var pilot := Flight.new()
	if Import.load_file(output.path_join("Elite-0.155.0-Contact.zip"), pilot.restore).error != OK \
			or pilot.diplomacy_status().contact.stage != 2 or pilot.diplomacy.first_partner >= 0:
		printerr("Expected the pilot to be ready to choose a faction")
		quit(2)
		return
	var board := Board.new()
	root.add_child(board)
	board.diplomacy_requested.connect(func(action: String, faction: int) -> void:
		if pilot.diplomacy_action(action, faction):
			board.refresh(pilot.status_message))
	board.open(pilot)
	await _settle()
	board._thargoid_tab.pressed.emit()
	await _settle()
	board._diplomacy_tab.pressed.emit()
	if not await _save("contact"):
		quit(3)
		return
	if Import.load_file(output.path_join("Elite-0.155.0-Phiandze.zip"), pilot.restore).error != OK:
		printerr("Cannot open the crisis save")
		quit(4)
		return
	board.refresh()
	if pilot.diplomacy_status().rows[1].phase != "Война" or not await _save("war"):
		printerr("Expected the conflict with the League")
		quit(4)
		return
	var panel := board._diplomacy
	var crystals := pilot.mining.cargo_amount("crystal")
	panel.rows[1].talk.pressed.emit()
	await _settle()
	panel._confirm.pressed.emit()
	if pilot.diplomacy_status().rows[1].phase != "Перемирие" or pilot.diplomacy.first_partner != 1 \
			or pilot.mining.cargo_amount("crystal") != crystals - 1 or not await _save("truce"):
		printerr("Mediation failed")
		quit(5)
		return
	board.queue_free()
	await process_frame
	quit(0)


func _settle() -> void:
	for frame in range(5):
		await process_frame


func _save(label: String) -> bool:
	await _settle()
	await RenderingServer.frame_post_draw
	var path := output.path_join("Elite-0.155.0-%s.png" % label)
	var error := root.get_texture().get_image().save_png(path)
	print(path, " · ", error_string(error))
	return error == OK

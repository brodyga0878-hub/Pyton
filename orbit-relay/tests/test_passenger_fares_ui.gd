extends SceneTree

var _checks := 0
var _failures: Array[String] = []


class PortGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for layout in [0, 1]:
		await _play_layout(layout)
	for failure: String in _failures:
		printerr(failure)
	print("Passenger fare terms interface: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _play_layout(layout: int) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(854, 480)
	view.own_world_3d = true
	root.add_child(view)
	var game := PortGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game.presentation.layout = layout
	game._apply_presentation()
	game._hud.set_input_enabled(true)
	game._update_display(0.0)
	await process_frame
	_tap(view, game._hud._actions["market"])
	await process_frame
	_tap(view, game._market._passenger_tab)
	await process_frame
	await _choose_fare(view, game, layout)
	view.queue_free()
	await process_frame


func _choose_fare(view: SubViewport, game: PortGame, layout: int) -> void:
	var panel := game._market
	var pilot := game.flight
	var row: Dictionary = panel._passenger_offer_rows[0]
	var accept: Button = row.accept
	var choices: Dictionary = panel._passenger_advance_buttons
	if not _expect(panel._passenger_page.visible and _on_screen(view, accept) and not accept.disabled
		and choices.keys() == [25, 50, 100, 0] and choices[25].button_pressed
		and choices.values().all(func(button: Button) -> bool: return _on_screen(view, button) and button.size.y >= 44.0),
		"The compact board starts at 25 percent and exposes four full-height choices in layout %d" % layout):
		return
	var default_offer: Dictionary = pilot.passenger_board(false, 25)[0]
	_expect(_amounts_match(row, default_offer), "The offer shows both initial payment and the amount due at destination")
	for percentage in [50, 100]:
		_tap(view, choices[percentage])
		await process_frame
		var locked: Dictionary = pilot.passenger_board(false, percentage)[0]
		_expect(choices[percentage].button_pressed and accept.disabled and row.reason.is_visible_in_tree()
			and str(locked.reason) == row.reason.text and str(locked.required_reputation) in panel._passenger_advance_hint.text
			and _on_screen(view, panel._passenger_advance_hint) and _amounts_match(row, locked),
			"A locked advance keeps the quote visible and explains the reputation threshold for %d percent" % percentage)
	_tap(view, choices[0])
	await process_frame
	var no_advance: Dictionary = pilot.passenger_board(false, 0)[0]
	if not _expect(choices[0].button_pressed and not accept.disabled and _amounts_match(row, no_advance) and no_advance.advance == 0,
		"Zero advance quotes the entire fare at arrival"):
		return
	var press := accept.get_global_rect().get_center()
	_touch(view, press, true, 3)
	_tap(view, choices[25], 4)
	await process_frame
	_touch(view, press, false, 3)
	_expect(not pilot.passenger_status().active and choices[25].button_pressed,
		"Changing advance with a second finger invalidates an already-pressed offer")
	var percentage := 50 if layout == 0 else 100
	var reputation := 2 if layout == 0 else 6
	var passenger_save := pilot.passengers.snapshot()
	passenger_save.reputation = reputation
	if not _expect(pilot.passengers.restore(passenger_save, pilot.orbit_time), "Prepare the earned reputation at its exact threshold"):
		return
	panel.refresh()
	_tap(view, choices[percentage])
	await process_frame
	var earned: Dictionary = pilot.passenger_board(false, percentage)[0]
	var wallet := pilot.credits
	if not _expect(not accept.disabled and _amounts_match(row, earned) and not row.reason.visible,
		"The chosen fare becomes bookable at its displayed threshold"):
		return
	_tap(view, accept)
	await process_frame
	var booked := pilot.passenger_status()
	if not _expect(booked.active and booked.advance_percent == percentage and booked.advance == earned.advance
		and booked.destination == earned.destination and pilot.credits == wallet + int(earned.advance)
		and "Аванс %d%% · %d кр." % [percentage, int(earned.advance)] in panel._passenger_payment.text
		and not panel._passenger_advance_panel.visible and _on_screen(view, panel._passenger_discharge_button),
		"The real touch signal locks the displayed percentage and pays the exact quoted advance"):
		return
	_tap(view, panel._passenger_discharge_button)
	await process_frame
	_expect(not pilot.passenger_status().active and pilot.credits == wallet and panel._passenger_advance_panel.visible,
		"Origin cancellation uses the existing settlement action and returns exactly the locked advance")


static func _amounts_match(row: Dictionary, offer: Dictionary) -> bool:
	return "Аванс %d кр." % int(offer.advance) in row.payment.text \
		and "При высадке %d кр." % (int(offer.fare) - int(offer.advance)) in row.payment.text


static func _on_screen(view: SubViewport, control: Control) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(control.get_global_rect())


static func _tap(view: SubViewport, button: Button, index := 3) -> void:
	var position := button.get_global_rect().get_center()
	_touch(view, position, true, index)
	_touch(view, position, false, index)


static func _touch(view: SubViewport, position: Vector2, down: bool, index: int) -> void:
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = position
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

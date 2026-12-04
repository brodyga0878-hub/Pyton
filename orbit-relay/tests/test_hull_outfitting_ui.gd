extends SceneTree

const Services := preload("res://scripts/port_services.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const MODULE := "mining_laser"

var checks := 0
var failures: Array[String] = []


class OutfittingGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_fit_choices(Vector2i(854, 480), true)
	await _test_fit_choices(Vector2i(1544, 720), false)
	for failure: String in failures:
		printerr(failure)
	print("Hull outfitting interface: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_fit_choices(size: Vector2i, check_hold: bool) -> void:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	root.add_child(view)
	var game := OutfittingGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game._hud.set_input_enabled(true)
	var pilot := game.flight
	pilot.credits = 120000
	game._update_display(0.0)
	await process_frame
	_tap(view, game._hud._actions["services"])
	await process_frame
	var panel := game._services
	_tap(view, panel._mining_toggle)
	await process_frame
	var module: Button = panel._action_buttons[MODULE]
	if _expect(_inside(view, module) and not module.disabled and module.text.begins_with("Установить"),
			"A compatible hull offers a working mining-laser button at %s" % size):
		var price := int(pilot.service_offer(MODULE).cost)
		var balance: int = pilot.credits
		_tap(view, module)
		await process_frame
		_expect(pilot.service_offer(MODULE).installed and pilot.credits == balance - price and module.text == "Снять в резерв",
			"A real purchase equips the laser and changes the visible action")
		if check_hold:
			var held := module.get_global_rect().get_center()
			_touch(view, held, true)
			_expect(pilot.service_action("remove_" + MODULE), "Model applies an independent removal while a touch is held")
			panel.refresh()
			await process_frame
			_touch(view, module.get_global_rect().get_center(), false)
			_expect(pilot.service_offer(MODULE).stored and not pilot.service_offer(MODULE).installed,
				"A held press is cancelled instead of invoking the new inverse action on release")
		else:
			_tap(view, module)
			await process_frame
			_expect(pilot.service_offer(MODULE).stored and not pilot.service_offer(MODULE).installed,
				"The normal touch action stores the module without loss")
		_expect(_inside(view, module) and module.text == "Установить из резерва" and not module.disabled,
			"A stored compatible module can be installed from the same row")
		_tap(view, module)
		await process_frame
		_expect(pilot.service_offer(MODULE).installed and pilot.credits == balance - price,
			"Reinstalling a previously bought module is free")
		await _test_yard_and_blocked_mount(view, game, panel)
	view.queue_free()
	await process_frame


func _test_yard_and_blocked_mount(view: SubViewport, game: OutfittingGame, panel: Services) -> void:
	var pilot := game.flight
	var destination := ""
	for id: String in Ships.hull_ids():
		var offer := pilot.shipyard_catalog_offer(id)
		if offer.purchase_ok and not Ships.mounts_module_for(id, MODULE):
			destination = id
			break
	if not _expect(not destination.is_empty(), "The local yard has a hull with a different fitting layout"):
		return
	_tap(view, panel._yard_toggle)
	await process_frame
	_tap(view, panel._yard_tabs[Services.YardPage.CATALOG])
	await process_frame
	var found := false
	for _page in range(15):
		for button: Button in panel._yard_catalog_rows:
			if button.get_meta("hull") == destination:
				_tap(view, button)
				await process_frame
				found = true
				break
		if found or panel._yard_catalog_next.disabled:
			break
		_tap(view, panel._yard_catalog_next)
		await process_frame
	if not _expect(found and panel._yard_catalog_id == destination and _inside(view, panel._yard_catalog_purchase),
			"The selected hull and its order stay reachable at %s" % view.size):
		return
	_expect("Турел" in panel._yard_catalog_stats.text and "горный лазер" not in panel._yard_catalog_stats.text,
		"The catalogue visibly reports turret fit and permitted fittings")
	_expect("в резерв" in panel._yard_catalog_details.text.to_lower() and "лазер" in panel._yard_catalog_details.text.to_lower(),
		"The order preview identifies the actual module moved to reserve")
	_tap(view, panel._yard_catalog_purchase)
	await process_frame
	_expect(pilot.ship.hull_id == destination and pilot.service_offer(MODULE).stored and not pilot.service_offer(MODULE).installed,
		"The displayed purchase transfers the incompatible module to reserve")
	_tap(view, panel._mining_toggle)
	await process_frame
	var button: Button = panel._action_buttons[MODULE]
	_expect(_inside(view, button) and button.disabled and button.text == "Нет крепления"
		and "в резерве" in panel._mount_details[MODULE].text.to_lower(),
		"The service row explains why the module cannot be used on this hull")
	var before := pilot.snapshot()
	_tap(view, button)
	await process_frame
	_expect(pilot.snapshot() == before, "Tapping a denied module mutates neither cargo nor credits nor fittings")


func _inside(view: SubViewport, button: Button) -> bool:
	return button.is_visible_in_tree() and button.get_global_rect().size.y >= 44 \
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(button.get_global_rect())


func _tap(view: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(view, point, true)
	_touch(view, point, false)


func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var input := InputEventScreenTouch.new()
	input.index = 9
	input.position = point
	input.pressed = down
	view.push_input(input, true)


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition

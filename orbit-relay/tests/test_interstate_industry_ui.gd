extends SceneTree

const Market := preload("res://scripts/port_market.gd")
const Sector := preload("res://scripts/sector_catalog.gd")

var _checks := 0
var _failures: Array[String] = []


class PortGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


class PortFixture extends "res://scripts/flight_sim.gd":
	var shipment := {"visible": true, "phase": "open", "source": 0, "destination": 10,
		"source_name": "Гелион · Маяк-7", "destination_name": "Велар · Перевал",
		"quantity": 8, "owned_ore": 0, "gross": 480, "duty": 24, "net": 456,
		"treasury": 4800, "ore": 0, "power": 12, "circuits": 6, "produced": 0,
		"eta": -1.0, "factory_phase": "inactive", "reason": ""}
	var actions: Array[String] = []

	func interstate_industry_status() -> Dictionary:
		var status := shipment.duplicate()
		var in_transit: bool = shipment.phase == "in_transit"
		status["can_accept"] = shipment.phase == "open" and docked == int(shipment.source)
		status["can_route"] = in_transit and docked != int(shipment.destination)
		status["can_deliver"] = in_transit and docked == int(shipment.destination) and int(shipment.owned_ore) >= int(shipment.quantity)
		return status

	func record_action(action: String) -> void:
		actions.append(action)
		match action:
			"accept": shipment.phase = "in_transit"
			"deliver":
				shipment.phase = "settled"
				shipment.factory_phase = "producing"
				shipment.eta = 90.0
				shipment.treasury = 4344


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_view(Vector2i(854, 480))
	await _test_view(Vector2i(1280, 720))
	await _test_real_market(0)
	await _test_real_market(1)
	for message: String in _failures:
		printerr(message)
	print("Interstate industry touch exchange: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_view(size: Vector2i) -> void:
	var viewport := SubViewport.new()
	viewport.size = size
	root.add_child(viewport)
	var panel := Market.new()
	viewport.add_child(panel)
	var pilot := PortFixture.new()
	panel.interstate_industry_requested.connect(pilot.record_action)
	panel.open(pilot)
	await process_frame
	_expect(panel._market_page.visible and _inside(viewport, panel._industry_tab),
		"The ordinary market remains the default and the interstate tab is reachable at %s" % size)
	_tap(viewport, panel._industry_tab)
	await process_frame
	var accept: Button = panel._industry_buttons["accept"]
	_expect(panel._industry_page.visible and not panel._market_page.visible and _inside(viewport, accept),
		"A true touch opens a compact market order with a reachable confirmation")
	_expect("Гелион" in panel._industry_route.text and "Велар" in panel._industry_route.text
		and "456" in panel._industry_payment.text and "24" in panel._industry_payment.text
		and "4800" in panel._industry_treasury.text, "The route, net payout, duty and public treasury are visible separately")
	var held := accept.get_global_rect().get_center()
	_touch(viewport, held, true)
	pilot.shipment.duty = 26
	pilot.shipment.net = 454
	_touch(viewport, held, false)
	_expect(pilot.actions.is_empty() and "454" in panel._industry_payment.text,
		"A touch that began before the quote changed only refreshes the terms")
	await process_frame
	_tap(viewport, accept)
	await process_frame
	var route: Button = panel._industry_buttons["route"]
	_expect(pilot.actions == ["accept"] and _inside(viewport, route) and not accept.is_visible_in_tree(),
		"Accept emits once, then hides acceptance and exposes the next route action")
	_tap(viewport, route)
	_expect(pilot.actions == ["accept", "route"], "A real route touch emits only its selected action")
	pilot.docked = int(pilot.shipment.destination)
	pilot.system_id = Sector.system_of_site(pilot.docked)
	panel.refresh()
	await process_frame
	var deliver: Button = panel._industry_buttons["deliver"]
	_expect(_inside(viewport, deliver) and deliver.disabled and not route.is_visible_in_tree(),
		"At the correct port the delivery is visible yet blocked while ore is missing")
	pilot.shipment.owned_ore = 8
	panel.refresh()
	await process_frame
	_tap(viewport, deliver)
	await process_frame
	_expect(pilot.actions == ["accept", "route", "deliver"] and "1:30" in panel._industry_factory.text
		and "4344" in panel._industry_treasury.text and not deliver.is_visible_in_tree(),
		"The completed order updates visible factory time and treasury without a repeat delivery")
	_tap(viewport, panel._market_tab)
	await process_frame
	_expect(panel._market_page.visible and not panel._industry_page.visible, "A touch returns from orders to ordinary trading")
	panel.close()
	viewport.queue_free()
	await process_frame


func _test_real_market(layout: int) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := PortGame.new()
	game.show_voyage_menu_on_launch = true
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game.presentation.layout = layout
	game._apply_presentation()
	game._hud.set_input_enabled(true)
	game._update_display(0.0)
	await process_frame
	var market_button: Button = game._hud._actions["market"]
	var contract_button: Button = game._hud._actions["contract"]
	_expect(_inside(viewport, market_button) and _inside(viewport, contract_button) \
		and not market_button.get_global_rect().intersects(contract_button.get_global_rect()),
		"Compact docked controls remain visible and separate for touch layout %s" % layout)
	_tap(viewport, market_button)
	await process_frame
	var panel := game._market
	_expect(panel.is_open() and _inside(viewport, panel._industry_tab),
		"The production Main opens the new tab from the current port for touch layout %s" % layout)
	_tap(viewport, panel._industry_tab)
	await process_frame
	_tap(viewport, panel._industry_buttons["accept"])
	await process_frame
	var accepted := game.flight.interstate_industry_status()
	_expect(accepted.phase == "in_transit" and accepted.factory_phase == "waiting_ore" and panel._industry_page.visible,
		"The real accept action records the purchase order and leaves the exchange available for loading ore")
	_tap(viewport, panel._industry_buttons["route"])
	await process_frame
	_expect(game.flight.jump_target == Sector.VELAR_SYSTEM and not panel.is_open(),
		"The real route action plans the Velar jump and returns to the flight console")
	viewport.queue_free()
	await process_frame


static func _inside(viewport: SubViewport, button: Button) -> bool:
	return button.is_visible_in_tree() and button.get_global_rect().size.y >= 44.0 \
		and Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(button.get_global_rect())


static func _tap(viewport: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(viewport, point, true)
	_touch(viewport, point, false)


static func _touch(viewport: SubViewport, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 8
	event.pressed = down
	event.position = point
	viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

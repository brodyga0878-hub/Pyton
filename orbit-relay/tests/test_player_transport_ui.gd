extends SceneTree

const Services := preload("res://scripts/port_services.gd")
var checks := 0
var failures: Array[String] = []


class FleetGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_transport(Vector2i(854, 480))
	await _test_transport(Vector2i(1544, 720))
	for failure: String in failures:
		printerr(failure)
	print("Player transport interface: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_transport(size: Vector2i) -> void:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	root.add_child(view)
	var game := FleetGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	if not _expect(game.flight != null and game._voyages != null and game._hud != null,
			"The real game and fleet backend initialize successfully"):
		view.queue_free()
		await process_frame
		return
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
	_tap(view, panel._yard_toggle)
	await process_frame
	_tap(view, panel._yard_tabs[Services.YardPage.TRANSPORT])
	await process_frame
	_expect(panel._transport.is_visible_in_tree() and panel._transport_dispatch.disabled
		and "ангаре" in panel._transport_notice.text,
		"The real fleet tab explains that an owned parked hull is required at %s" % size)
	if not _expect(pilot.shipyard_action("catalog_purchase", "surveyor"),
			"A normal ship purchase parks the player's previous hull for its first transport"):
		view.queue_free()
		await process_frame
		return
	panel.refresh()
	await process_frame
	_expect(not panel._transport_ship_id.is_empty() and panel._transport_good == "ore"
		and panel._transport_destination >= 0 and panel._transport_destination != pilot.docked,
		"The fleet form selects a real owned hull, a local sale port and legal ore")
	await _reveal(panel, panel._transport_more)
	_tap(view, panel._transport_more)
	await process_frame
	_expect(panel._transport_quantity == 2 and panel._transport_quantity <= panel._transport_limit,
		"Touch increases the manifest within the actual stock and hull limit")
	await _reveal(panel, panel._transport_max)
	_tap(view, panel._transport_max)
	await process_frame
	_expect(panel._transport_quantity == panel._transport_limit and panel._transport_max.disabled,
		"Maximum cargo is bounded by the current transaction quote")
	while panel._transport_quantity > 2:
		_tap(view, panel._transport_less)
		await process_frame
	var id := panel._transport_ship_id
	var destination := panel._transport_destination
	var good := panel._transport_good
	var quantity := panel._transport_quantity
	var quote: Dictionary = pilot.player_transport_quote(id, destination, good, quantity)
	_expect(quote.allowed and "капитан" in panel._transport_finances.text.to_lower()
		and "топливо" in panel._transport_finances.text.to_lower(),
		"The visible order has a real quote with separately shown captain and fuel costs")
	await _reveal(panel, panel._transport_dispatch)
	_expect(_inside(view, panel, panel._transport_dispatch), "The explicit dispatch is a fully visible thumb target")
	if size.x < 900:
		var before := pilot.snapshot()
		var offset: int = panel._transport_scroll.scroll_vertical
		var start := panel._transport_dispatch.get_global_rect().get_center()
		_touch(view, start, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 9
		drag.position = start + Vector2(0, 70)
		drag.relative = Vector2(0, 70)
		view.push_input(drag, true)
		_touch(view, drag.position, false)
		await process_frame
		_expect(offset > panel._transport_scroll.scroll_vertical and pilot.snapshot() == before,
			"A narrow-screen finger swipe scrolls the order form without dispatching the held button")
		await _reveal(panel, panel._transport_dispatch)
	var balance: int = pilot.credits
	var origin: int = pilot.docked
	var stock: int = pilot.market.stock(origin, good)
	var held := panel._transport_dispatch.get_global_rect().get_center()
	_touch(view, held, true)
	pilot.credits = 0
	panel.refresh()
	await process_frame
	_touch(view, panel._transport_dispatch.get_global_rect().get_center(), false)
	_expect(pilot.market.stock(origin, good) == stock and not _active_order(pilot),
		"A dispatch held across a changed credit quote cannot create an order or remove stock")
	pilot.credits = balance
	panel.refresh()
	await process_frame
	await _reveal(panel, panel._transport_dispatch)
	_tap(view, panel._transport_dispatch)
	await process_frame
	var order := _last_order(pilot)
	if not _expect(not order.is_empty() and order.phase == "booked" and order.good == good
			and order.quantity == quantity and order.destination == destination
			and pilot.credits == balance - int(quote.cost) and pilot.market.stock(origin, good) == stock - quantity,
			"Main's real dispatch binding books the selected route, debits its quote and buys actual port stock"):
		view.queue_free()
		await process_frame
		return
	_expect(panel._transport_cancel.visible and "капитан" in panel._transport_orders_label.text.to_lower()
		and pilot.target_name(destination) in panel._transport_orders_label.text,
		"The flight receipt names the captain, actual destination and cancellable predeparture order")
	await _reveal(panel, panel._transport_cancel)
	_tap(view, panel._transport_cancel)
	await process_frame
	_expect(not _active_order(pilot) and _last_order(pilot).phase == "cancelled"
		and pilot.credits == balance and pilot.market.stock(origin, good) == stock
		and "Возврат" in panel._transport_orders_label.text,
		"Cancellation touch releases the hull, restores its exact funds and stock, and shows the refund receipt")
	await _reveal(panel, panel._transport_dispatch)
	_tap(view, panel._transport_dispatch)
	await process_frame
	_expect(_active_order(pilot), "The same owned hull can be dispatched after its cancelled order")
	_tap(view, panel._close_button)
	await process_frame
	var returned := false
	var saw_return := false
	for _tick in range(1200):
		pilot.update(0.5, Vector2.ZERO, 0.0, false, false)
		order = _last_order(pilot)
		saw_return = saw_return or order.get("phase", "") == "returning"
		if order.get("phase", "") == "completed":
			returned = true
			break
	_expect(returned and saw_return and int(order.get("revenue", 0)) > 0,
		"The actual simulation sells the cargo and flies the player's hull back to its original yard")
	game._update_display(0.0)
	_tap(view, game._hud._actions["services"])
	await process_frame
	_tap(view, panel._yard_toggle)
	await process_frame
	_tap(view, panel._yard_tabs[Services.YardPage.TRANSPORT])
	await process_frame
	_expect("Рейс завершён" in panel._transport_orders_label.text and "получено" in panel._transport_orders_label.text,
		"Reopening services shows the completed trip's actual financial receipt")
	view.queue_free()
	await process_frame


func _last_order(pilot: RefCounted) -> Dictionary:
	var orders: Array = pilot.player_transport_status().get("orders", [])
	return orders.back() if not orders.is_empty() else {}


func _active_order(pilot: RefCounted) -> bool:
	return bool(_last_order(pilot).get("busy", false))


func _reveal(panel: Services, control: Control) -> void:
	panel._transport_scroll.ensure_control_visible(control)
	await process_frame
	await process_frame


func _inside(view: SubViewport, panel: Services, button: Button) -> bool:
	var rect := button.get_global_rect()
	return button.is_visible_in_tree() and rect.size.y >= 44 \
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(rect) \
		and panel._transport_scroll.get_global_rect().intersection(rect).size.y >= 44


func _tap(view: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(view, point, true)
	_touch(view, point, false)


func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition

extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Market := preload("res://scripts/port_market.gd")
const Fixture := preload("res://tests/flight_fixture.gd")

var _checks := 0
var _failures: Array[String] = []
var _view: SubViewport
var _panel: Market
var _trades := 0


class SamplePilot extends Flight:
	var report: Dictionary = {}

	func supply_status() -> Dictionary:
		return report


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	root.add_child(_view)
	_panel = Market.new()
	_view.add_child(_panel)
	_panel.trade_requested.connect(func(_good: String, _side: String, _quantity: int, _hidden: bool) -> void: _trades += 1)
	for size: Vector2i in [Vector2i(854, 480), Vector2i(1280, 720)]:
		_view.size = size
		await _visit()
	await _real_port()
	_view.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Port supply UI: %d checks, %d failures." % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _visit() -> void:
	var pilot := SamplePilot.new()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	var paris := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 7)
	var data := {
		"available": true, "port": pilot.docked, "cash": 2472, "households": 95000, "rounds": 7, "next_in": 76.1,
		"production": "Не хватает сырья", "mined": 140, "made": 19, "consumed": 23, "unmet": 4,
		"shipments": 42, "profit": 324, "orders": [], "routes": [], "history": [],
	}
	for good: String in ["sterile_kits", "computers", "ore", "filters", "grain", "medical", "crystal", "circuits"]:
		data.orders.append({"good": good, "stock": 2, "target": 16, "incoming": 5, "price": 84})
	for i in range(5):
		data.routes.append({"source": paris, "destination": london, "good": "grain", "quantity": 12,
			"eta": 12.5 + i, "cost": 22, "profit": 57})
		data.history.append("Поставка зерна · %d" % (i + 1))
	pilot.report = data
	_panel.open(pilot)
	await _settle()
	await _tap(_panel._freight_tab)
	_expect(not _panel._supply_tab.is_visible_in_tree(), "Legacy ports keep their existing controls")
	_panel.close()
	pilot.start_solar_voyage()
	pilot.docked = london
	data.port = london
	_panel.open(pilot)
	await _settle()
	await _tap(_panel._freight_tab)
	_expect(_shown(_panel._supply_tab) and _shown(_panel._ledger_tab) and not _panel._supply_list.visible,
		"Freight opens with both tabs and no extra panel")
	await _tap(_panel._supply_tab)
	_expect(_shown(_panel._freight_scroll) and _shown(_panel._close_button) and _shown(_panel._ledger_tab)
		and _panel._supply_list.is_visible_in_tree() and not _panel._freight_list.visible
		and _panel._supply_tab.button_pressed, "The economy keeps close and ledger reachable")
	_expect("7" in _panel._freight_count.text and "1:17" in _panel._freight_count.text
		and "2472" in _panel._supply_cash.text and "95000" in _panel._supply_households.text
		and _panel._supply_production.text == data.production and "140" in _panel._supply_totals.text
		and "19" in _panel._supply_totals.text and "23" in _panel._supply_demand.text and "4" in _panel._supply_demand.text
		and "42" in _panel._supply_shipments.text and "324" in _panel._supply_shipments.text,
		"Port production and demand, public funds, shipment totals and ETA have independent values")
	if not _expect(_panel._supply_order_rows.size() == data.orders.size()
			and _panel._supply_route_rows.size() == data.routes.size(), "All goods and active transports have rows"):
		return
	var order := _panel._supply_order_rows[0]
	_expect(order.title.text == "Стерильные наборы" and order.values[0].text == "2" and order.values[1].text == "16"
		and order.values[2].text == "5" and order.values[3].text == "84" and _shown(order.button)
		and order.button.get_global_rect().encloses(order.title.get_global_rect()),
		"Stock, target, incoming and quote are aligned on a reachable product button")
	var route := _panel._supply_route_rows[0]
	_expect("№7 Париж" in route.path.text and "№6 Лондон" in route.path.text and "Зерно" in route.cargo.text
		and "12 ед." in route.cargo.text and "0:13" in route.cargo.text and "22" in route.result.text
		and "57" in route.result.text and _panel._supply_history.text == "\n".join(data.history),
		"Named endpoints, cargo, costs, profit and event log reflect this system")
	var scroll := _panel._freight_scroll
	for i in range(12):
		_drag_up(order.button.get_global_rect().get_center() if i == 0 else scroll.get_global_rect().get_center())
	await _settle()
	_expect(scroll.scroll_vertical > 0 and _panel._supply_list.is_visible_in_tree()
		and scroll.get_global_rect().encloses(_panel._supply_history.get_global_rect()),
		"Swiping a good scrolls to the end of the log without opening a quote")
	await _tap(_panel._ledger_tab)
	_expect(_panel._ledger_list.is_visible_in_tree() and not _panel._supply_list.visible
		and _panel._development_button.text == "Фракции" and scroll.scroll_vertical == 0, "Ledger resets the shared scroll")
	await _tap(_panel._development_button)
	_expect(_panel._development_list.is_visible_in_tree(), "The existing faction report remains accessible")
	await _tap(_panel._supply_tab)
	await _tap(order.button)
	_expect(_panel._market_page.is_visible_in_tree() and _panel._selected_good == "sterile_kits" and _panel._quantity == 1
		and _panel._goods_buttons["sterile_kits"].button_pressed and _trades == 0, "A tap opens the product without a trade")
	await _tap(_panel._freight_tab)
	data.orders.clear()
	data.routes.clear()
	data.history.clear()
	_panel.refresh()
	await _settle()
	_expect(_panel._supply_empty.is_visible_in_tree() and _panel._supply_idle.is_visible_in_tree()
		and not order.button.is_visible_in_tree() and not route.row.is_visible_in_tree()
		and "нет событий" in _panel._supply_history.text, "Completed deliveries and orders leave no stale entries")
	await _tap(_panel._supply_tab)
	_expect(_panel._freight_list.is_visible_in_tree(), "A second tap returns to ordinary freight")
	await _tap(_panel._supply_tab)
	data.available = false
	_panel.refresh()
	await _settle()
	_expect(not _panel._supply_tab.visible and not _panel._supply_list.visible and _panel._freight_list.is_visible_in_tree(),
		"No report falls back to regular freight")
	_panel.close()


func _real_port() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	var london := Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	if not _expect(_dock(pilot, london), "Dock in London using the real autopilot"):
		return
	var courier := pilot.courier_offer()
	if not _expect(not courier.is_empty() and pilot.accept_courier(courier.id) and Fixture.depart(pilot)
			and _dock(pilot, courier.stops[0]) and pilot.contract_action(), "Earn capital by delivering the orbital shipment"):
		return
	if not _expect(pilot.market_trade("ice", "buy", 2) and Fixture.depart(pilot) and _dock(pilot, london),
			"Return to London with ice bought in orbit"):
		return
	pilot._advance_world_calendar(600.0)
	var report := pilot.supply_status()
	var before := pilot.snapshot()
	var credits := pilot.credits
	var quote := pilot.market_quote("ice", "sell", 2)
	_panel.trade_requested.connect(func(good: String, side: String, quantity: int, hidden: bool) -> void:
		if pilot.market_trade(good, side, quantity, hidden):
			_panel.show_trade_receipt(pilot.status_message)
		_panel.refresh())
	_panel.open(pilot)
	await _settle()
	await _tap(_panel._freight_tab)
	await _tap(_panel._supply_tab)
	if not _expect(report.available and report.port == london and report.rounds == 2 and _panel._supply_list.is_visible_in_tree()
			and _panel._supply_production.text == report.production and pilot.snapshot() == before,
			"Opening the live market after two shifts does not alter the economy"):
		return
	var ice: Button
	for row: Dictionary in _panel._supply_order_rows:
		if row.button.visible and row.good == "ice":
			ice = row.button
	if not _expect(ice != null, "London requests a new supply of ice"):
		return
	if report.routes.any(func(route: Dictionary) -> bool: return route.destination == london):
		_expect(_panel._supply_route_rows[0].path.text.ends_with("№6 Лондон"), "Inbound cargo is listed first")
	await _tap(ice)
	_expect(_panel._selected_good == "ice" and pilot.credits == credits and _trades == 0,
		"Inspecting a local shortage does not submit an order")
	await _tap(_panel._plus_button)
	await _tap(_panel._sell_button)
	var receipt := pilot.status_message
	await _tap(_panel._freight_tab)
	var settled := pilot.supply_status()
	_expect(_trades == 1 and quote.ok and pilot.credits == credits + quote.cost and settled.cash == report.cash - quote.cost
		and pilot.mining.cargo_amount("ice") == 0 and _panel._supply_receipt.is_visible_in_tree()
		and _panel._supply_receipt.text == receipt and "%d кр." % settled.cash in _panel._supply_cash.text,
		"The same sale updates the warehouse, port and player accounts and shows its actual receipt")
	_panel.close()
	_panel.open(pilot)
	await _settle()
	await _tap(_panel._freight_tab)
	await _tap(_panel._supply_tab)
	_expect(not _panel._supply_receipt.visible and _panel._supply_receipt.text.is_empty(), "A new visit cannot show a stale receipt")
	_panel.close()


func _dock(pilot: Flight, target: int) -> bool:
	if not pilot.select_target(target):
		return false
	pilot.set_autopilot(true)
	for tick in range(60 * 150):
		if not pilot.autopilot:
			break
		pilot.update(Fixture.STEP, Vector2.ZERO, 0.0, false, false)
	return pilot.docked == target


func _settle() -> void:
	await process_frame
	await process_frame


func _shown(control: Control) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(_view.size)).encloses(control.get_global_rect())


func _tap(button: Button) -> void:
	_expect(_shown(button) and button.size.y >= 44, "Reachable touch control · " + button.text)
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)
	await _settle()


func _drag_up(point: Vector2) -> void:
	_touch(point, true)
	var movement := InputEventScreenDrag.new()
	movement.index = 4
	movement.position = point - Vector2(0, 108)
	_view.push_input(movement, true)
	_touch(movement.position, false)


func _touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.position = point
	event.pressed = down
	_view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append("%s · %s" % [_view.size, message])
	return condition

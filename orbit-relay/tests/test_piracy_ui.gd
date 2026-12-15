extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Market := preload("res://scripts/port_market.gd")
const Pirates := preload("res://scripts/pirate_ports.gd")

var _view: SubViewport
var _market: Market
var _pilot: SamplePilot
var _orders: Array[String] = []
var _checks := 0
var _errors: Array[String] = []


class SamplePilot extends Flight:
	var report: Dictionary = {
		"available": true, "haven": false, "base_name": "", "risk": 41, "total": 132,
		"robbed": 18, "lost": 3, "fleet": 7, "capacity": 9, "delay": 2,
		"guards": false, "price": 149, "guard_left": 0, "can_hire": true,
		"routes": ["Торговый рейс №1"], "history": ["Возвращение корабля"], "loot": [],
	}

	func piracy_status() -> Dictionary:
		return report


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	root.add_child(_view)
	_market = Market.new()
	_view.add_child(_market)
	_market.piracy_requested.connect(_receive)
	for size: Vector2i in [Vector2i(854, 480), Vector2i(1280, 720)]:
		_view.size = size
		_pilot = SamplePilot.new()
		_orders.clear()
		await _guard_screen()
		await _haven_screen()
	_market.piracy_requested.disconnect(_receive)
	await _hire_in_london()
	_view.queue_free()
	await process_frame
	for error in _errors:
		printerr(error)
	print("Freight risks UI: %d checks, %d failures." % [_checks, _errors.size()])
	quit(int(not _errors.is_empty()))


func _receive(action: String, good: String) -> void:
	_orders.append(action + "/" + good)
	if action == "hire":
		_pilot.report.guards = true
		_pilot.report.can_hire = false
		_pilot.report.guard_left = 12
		_market.show_trade_receipt("Охрана нанята")
	else:
		_market.show_trade_receipt("Сделка недоступна")


func _hire_in_london() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.target = Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	pilot._dock()
	pilot.credits = 300
	_market.piracy_requested.connect(func(action: String, good: String) -> void:
		pilot.piracy_action(action, good)
		_market.show_trade_receipt(pilot.status_message))
	var status := pilot.piracy_status()
	var before := pilot.credits
	if not _expect(status.available and status.can_hire and not status.haven, "Real London port offers guards"):
		return
	_market.open(pilot)
	await _settle()
	await _tap(_market._freight_tab)
	await _tap(_market._piracy_tab)
	await _tap(_market._piracy_hire)
	_expect(pilot.credits == before and not pilot.piracy_status().guards, "Preview has no effect on a real pilot")
	await _tap(_market._piracy_confirm)
	var hired := pilot.piracy_status()
	_expect(pilot.credits == before - status.price and hired.guards and hired.guard_left == 12 and not hired.can_hire
		and _market._piracy_message.text == pilot.status_message and not _market._piracy_hire.visible,
		"A real purchase deducts one premium and activates the reported twelve shifts")
	_market.close()


func _open(port: int) -> void:
	_market.close()
	_pilot.docked = port
	_pilot.system_id = Catalog.system_of_site(port)
	_pilot.cartography.mark_discovered(_pilot.system_id, 0)
	_pilot._port_account.anchor(port, _pilot.orbit_time)
	_market.open(_pilot)
	await _settle()
	await _tap(_market._freight_tab)


func _guard_screen() -> void:
	await _open(_pilot.docked)
	_expect(not _market._piracy_tab.is_visible_in_tree(), "Legacy market does not get a risks tab")
	_pilot.credits = 170
	await _open(Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6))
	_expect(_shown(_market._supply_tab) and _shown(_market._ledger_tab), "Economy and ledger remain accessible")
	await _tap(_market._piracy_tab)
	_expect(_shown(_market._close_button) and _shown(_market._freight_scroll) and _market._piracy_tab.button_pressed
		and not _market._piracy_loot.is_visible_in_tree(), "Ordinary port has no pirate dealer")
	_expect("41" in _market._freight_count.text and "132" in _market._piracy_totals.text and "18" in _market._piracy_totals.text
		and "3" in _market._piracy_totals.text and "7" in _market._piracy_fleet.text and "9" in _market._piracy_fleet.text
		and "2" in _market._piracy_fleet.text and _pilot.report.routes[0] in _market._piracy_routes.text
		and _pilot.report.history[0] in _market._piracy_history.text, "Numbers and lists come from live report fields")
	await _tap(_market._piracy_hire)
	_expect(_orders.is_empty() and "149" in _market._piracy_message.text and "12" in _market._piracy_message.text,
		"First tap quotes the price and duration without spending")
	var point := _market._piracy_confirm.get_global_rect().get_center()
	_touch(point, true)
	var swipe := InputEventScreenDrag.new()
	swipe.index = 4
	swipe.position = point + Vector2(18, 0)
	_view.push_input(swipe, true)
	_touch(swipe.position, false)
	_expect(_orders.is_empty() and not _market._piracy_pending.is_empty(), "A small swipe inside confirm is not a tap")
	await _tap(_market._piracy_cancel)
	_expect(_orders.is_empty() and not _market._piracy_bar.visible, "Cancellation dismisses the quote")
	await _tap(_market._piracy_hire)
	_pilot.report.price = 158
	await _tap(_market._piracy_confirm)
	_expect(_orders.is_empty() and "изменились" in _market._piracy_message.text, "A new price invalidates the advertised amount")
	await _tap(_market._piracy_hire)
	_market.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(_market._piracy_pending.is_empty() and not _market._piracy_confirm.is_visible_in_tree(), "Backgrounding cancels approval")
	await _tap(_market._piracy_hire)
	await _tap(_market._piracy_confirm)
	_market._piracy_confirm.pressed.emit()
	_expect(_orders == ["hire/"] and "12" in _market._piracy_rules.text and not _market._piracy_hire.visible
		and _market._piracy_message.text == "Охрана нанята", "Single guard request, remaining shifts and receipt")
	_pilot.report.guards = false
	_pilot.report.can_hire = true
	_pilot.report.base_name = "База"
	_market.refresh()
	_expect(not _market._piracy_hire.visible and not _market._piracy_loot.visible and "База" in _market._piracy_title.text,
		"Other ports in a pirate system never offer guards or stolen cargo")
	await _tap(_market._ledger_tab)
	_expect(_market._ledger_list.is_visible_in_tree() and not _market._piracy_bar.visible, "Ledger hides prompts and receipts")
	await _tap(_market._piracy_tab)
	await _tap(_market._supply_tab)
	_expect(_market._supply_list.is_visible_in_tree() and not _market._piracy_list.visible, "Supply and risk panels are exclusive")


func _haven_screen() -> void:
	var report := _pilot.report
	report.haven = true
	report.base_name = Catalog.site(Pirates.port_for(949736)).name
	for good: String in ["ice", "grain", "medical", "crystal", "machinery", "circuits", "ore", "alloys", "scrap", "power_cells"]:
		report.loot.append({"good": good, "stock": 6, "buy": 21, "sell": 12, "can_buy": true, "can_sell": true})
	report.loot[1].sell = 0
	await _open(Pirates.port_for(949736))
	await _tap(_market._piracy_tab)
	if not _expect(not _market._piracy_hire.visible and _market._piracy_loot.is_visible_in_tree()
			and _market._piracy_rows.size() == 10, "A real haven exposes a scrollable dealer and no guards"):
		return
	var item := _market._piracy_rows[0]
	_expect("Лёд" in item.title.text and "6" in item.title.text and "21" in item.buy.text and "12" in item.sell.text
		and _market._piracy_rows[1].sell.disabled and _shown(item.buy) and _shown(item.sell), "Stock, prices and unavailable side")
	var scroll := _market._freight_scroll
	var point: Vector2 = item.buy.get_global_rect().get_center()
	_touch(point, true)
	var swipe := InputEventScreenDrag.new()
	swipe.index = 4
	swipe.position = point - Vector2(0, 95)
	_view.push_input(swipe, true)
	_touch(point, false)
	await _settle()
	_expect(scroll.scroll_vertical > 0 and _market._piracy_pending.is_empty(), "A swipe across a price never selects a deal")
	scroll.scroll_vertical = 0
	await _settle()
	_touch(point, true)
	report.loot[0].stock -= 1
	_market.refresh()
	_touch(point, false)
	_expect(_market._piracy_pending.is_empty(), "Inventory change invalidates a held touch")
	await _tap(item.buy)
	await _tap(_market._ledger_tab)
	_market._piracy_confirm.pressed.emit()
	_expect(_orders == ["hire/"] and _market._piracy_pending.is_empty(), "Leaving the tab abandons pending purchase")
	await _tap(_market._piracy_tab)
	await _tap(item.buy)
	report.loot[0].can_buy = false
	await _tap(_market._piracy_confirm)
	_expect(item.buy.disabled and _orders == ["hire/"], "A stale purchase is blocked when funds run out")
	report.loot[0].can_buy = true
	_market.refresh()
	await _settle()
	for button: Button in [item.buy, item.sell]:
		await _tap(button)
		_expect("Лёд" in _market._piracy_message.text and "×1" in _market._piracy_message.text,
			"Confirmation identifies one unit of the selected product")
		await _tap(_market._piracy_confirm)
		_expect(_shown(_market._piracy_message) and _market._piracy_message.text == "Сделка недоступна",
			"The actual action response is visible outside the scroll")
	_expect(_orders == ["hire/", "buy/ice", "sell/ice"], "Transaction sides have distinct requests")
	report.loot.clear()
	_market.refresh()
	_expect(_market._piracy_empty.is_visible_in_tree() and not item.row.visible, "An empty warehouse has no stale transactions")
	report.available = false
	_market.refresh()
	_expect(not _market._piracy_tab.visible and not _market._piracy_bar.visible and _market._freight_list.is_visible_in_tree(),
		"Disabling the service restores ordinary freight")
	_market.close()


func _settle() -> void:
	await process_frame
	await process_frame


func _shown(item: Control) -> bool:
	var screen := Rect2(Vector2.ZERO, Vector2(_view.size))
	return item.is_visible_in_tree() and screen.encloses(item.get_global_rect())


func _tap(button: Button) -> void:
	_expect(_shown(button) and button.size.y >= 44 and not button.disabled, "Touchable · " + button.text)
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)
	await _settle()


func _touch(point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 4
	event.position = point
	event.pressed = down
	_view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_errors.append("%s · %s" % [_view.size, message])
	return condition

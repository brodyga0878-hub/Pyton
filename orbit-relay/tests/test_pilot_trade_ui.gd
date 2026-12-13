extends SceneTree

const Sector := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Tender := preload("res://scripts/pilot_power_tender.gd")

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
	print("Pilot tender and receipt interface: %d checks, %d failures" % [_checks, _failures.size()])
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
	game.flight._advance_world_calendar(300.0)
	_set_power_stock(game.flight, 6)
	game.flight.credits = 700
	game._flight_active = true
	game._voyages.close()
	game.presentation.layout = layout
	game._apply_presentation()
	game._hud.set_input_enabled(true)
	game._update_display(0.0)
	await process_frame
	await _sign_and_route(view, game)
	if game.flight.pilot_power_tender_status().phase == "in_transit":
		await _unload_and_review(view, game)
	view.queue_free()
	await process_frame


func _sign_and_route(view: SubViewport, game: PortGame) -> void:
	var panel := game._market
	var pilot := game.flight
	_tap(view, game._hud._actions["market"])
	await process_frame
	_tap(view, panel._industry_tab)
	await process_frame
	if not _expect(panel._industry_page.visible and _on_screen(view, panel._power_tab), "The docked exchange exposes both industrial orders"):
		return
	_tap(view, panel._power_tab)
	await process_frame
	var accept: Button = panel._power_buttons["accept"]
	if not _expect(panel._power_page.visible and not panel._industry_page.visible and _on_screen(view, accept) and not accept.disabled
		and "Маяк-7" in panel._power_route.text and "Створ" in panel._power_route.text
		and "%d кр." % Tender.NET in panel._power_payment.text
		and _on_screen(view, panel._power_market) and "Закупка партии" in panel._power_market.text
		and "после закупки %d кр." % int(pilot.pilot_power_tender_status().estimated_margin) in panel._power_market.text,
		"The compact power tender shows the two ports, net payout and live pickup quote"):
		return
	var press := accept.get_global_rect().get_center()
	_touch(view, press, true)
	_set_power_stock(pilot, Economy.MAX_STOCK)
	panel.refresh()
	_set_power_stock(pilot, 6)
	panel.refresh()
	await process_frame
	_touch(view, press, false)
	_expect(pilot.pilot_power_tender_status().phase != "in_transit", "A stale touch cannot accept after eligibility changes")
	_tap(view, accept)
	await process_frame
	var accepted := pilot.pilot_power_tender_status()
	if not _expect(accepted.phase == "in_transit" and accepted.reserved == Tender.GROSS and "осталось" in panel._power_notice.text
		and _on_screen(view, panel._power_buttons["cancel"]), "The real touch action reserves the contract and exposes its deadline"):
		return
	if not _expect(pilot.market_trade(Tender.GOOD, "buy", Tender.LOT), "The pilot buys the four cells through the normal market"):
		return
	panel.refresh()
	await process_frame
	var route: Button = panel._power_buttons["route"]
	if not _expect(_on_screen(view, route) and "Створ" in panel._power_target.text, "With cargo loaded the tender points to the buyer"):
		return
	_tap(view, route)
	await process_frame
	_expect(pilot.jump_target == Sector.VELAR_SYSTEM and not panel.is_open(), "The tender plans the normal jump and returns to flight")


func _unload_and_review(view: SubViewport, game: PortGame) -> void:
	var panel := game._market
	var pilot := game.flight
	var dock := pilot.snapshot()
	var berth := pilot.docking_position(Tender.DESTINATION)
	dock.system_id = Sector.VELAR_SYSTEM
	dock.target = Tender.DESTINATION
	dock.docked = Tender.DESTINATION
	dock.jump_target = -1
	dock.jump_route = []
	dock.position = [berth.x, berth.y, berth.z]
	if not _expect(pilot.restore(dock) and pilot.station_services_available(), "Load the accepted shipment at the destination berth"):
		return
	game._update_display(0.0)
	await process_frame
	_tap(view, game._hud._actions["market"])
	await process_frame
	_tap(view, panel._industry_tab)
	await process_frame
	_tap(view, panel._power_tab)
	await process_frame
	var deliver: Button = panel._power_buttons["deliver"]
	if not _expect(_on_screen(view, deliver) and not deliver.disabled, "The delivery button fits the actual compact destination exchange"):
		return
	var wallet := pilot.credits
	_tap(view, deliver)
	await process_frame
	_expect(pilot.pilot_power_tender_status().phase == "settled" and pilot.credits == wallet + Tender.NET
		and not deliver.visible, "A touch unloads and pays the tender once")
	_tap(view, panel._freight_tab)
	await process_frame
	_tap(view, panel._ledger_tab)
	await process_frame
	if not _expect(panel._ledger_list.visible and panel._ledger_rows.size() >= 2 and _on_screen(view, panel._ledger_copy),
		"The live freight list opens a compact ledger with real pilot and autonomous receipts"):
		return
	_tap(view, panel._ledger_buttons["pilot"])
	await process_frame
	var row: Dictionary = panel._ledger_rows[0]
	_expect(row.panel.visible and not panel._ledger_rows[1].panel.visible and "Энергоячейки" in row.title.text
		and "пошлина %d кр." % Tender.DUTY in row.payment.text
		and "перевозчику %d кр." % Tender.NET in row.payment.text,
		"Pilot filtering retains the exact gross, duty and net from the completed tender")
	_tap(view, panel._ledger_copy)
	await process_frame
	var native := DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD)
	var clipboard_ok := DisplayServer.clipboard_get() == pilot.industrial_ledger_csv("pilot") if native else "недоступен" in panel._ledger_message.text
	_expect(panel._ledger_message.visible and clipboard_ok, "CSV copies the filtered receipts or reports an unavailable clipboard")
	_tap(view, panel._ledger_buttons["npc"])
	await process_frame
	_expect("Руда" in row.title.text and "Энергоячейки" not in row.title.text and not panel._ledger_message.visible,
		"Switching filters shows the autonomous receipt and clears the old clipboard result")
	_tap(view, panel._ledger_tab)
	await process_frame
	_expect(panel._freight_list.visible and not panel._ledger_list.visible, "The ordinary ship list stays reachable")


static func _set_power_stock(pilot: RefCounted, stock: int) -> void:
	pilot.market.change_stock(Tender.DESTINATION, Tender.GOOD, stock - pilot.market.stock(Tender.DESTINATION, Tender.GOOD))


static func _on_screen(view: SubViewport, control: Control) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(control.get_global_rect())


static func _tap(view: SubViewport, button: Button) -> void:
	var position := button.get_global_rect().get_center()
	_touch(view, position, true)
	_touch(view, position, false)


static func _touch(view: SubViewport, position: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = position
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

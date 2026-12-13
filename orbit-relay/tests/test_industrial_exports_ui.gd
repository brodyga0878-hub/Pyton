extends SceneTree

const Sector := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Export := preload("res://scripts/industrial_exports.gd")
const EXPORT_ID := "freighter-velar-circuits"
const FACTORY_PORT := Export.SOURCE
const BUYER_PORT := Export.DESTINATION

var _checks := 0
var _failures: Array[String] = []


class PortGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_port(FACTORY_PORT, 0)
	await _test_port(BUYER_PORT, 1)
	for message: String in _failures:
		printerr(message)
	print("Industrial export exchange: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_port(port: int, layout: int) -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := PortGame.new()
	game.show_voyage_menu_on_launch = true
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var pilot := game.flight
	var state := pilot.snapshot()
	var berth := pilot.docking_position(port)
	state.system_id = Sector.system_of_site(port)
	state.target = port
	state.docked = port
	state.position = [berth.x, berth.y, berth.z]
	if _expect(pilot.restore(state) and pilot.station_services_available(), "Start at a real export terminal"):
		await _exercise_port(viewport, game, port, layout)
	viewport.queue_free()
	await process_frame


func _exercise_port(viewport: SubViewport, game: PortGame, port: int, layout: int) -> void:
	var pilot := game.flight
	pilot._advance_world_calendar(310.0)
	game._flight_active = true
	game._voyages.close()
	game.presentation.layout = layout
	game._apply_presentation()
	game._hud.set_input_enabled(true)
	game._update_display(0.0)
	await process_frame
	var market_button: Button = game._hud._actions["market"]
	if not _expect(_on_screen(viewport, market_button), "The docked exchange is reachable in layout %d" % layout):
		return
	_tap(viewport, market_button)
	await process_frame
	var panel := game._market
	if not _expect(panel.is_open() and _on_screen(viewport, panel._freight_tab), "The real market exposes the supply tab"):
		return
	_tap(viewport, panel._freight_tab)
	await process_frame
	var offered := _export_service(pilot, port)
	if not _expect(panel._freight_page.is_visible_in_tree() and not panel._freight_rows.is_empty() and not offered.is_empty(),
		"The active factory's export appears in the actual supply list at its terminal"):
		return
	var row: Dictionary = panel._freight_rows[0]
	_expect(row.name.text == offered.name and "Створ" in row.route.text and "Перевал" in row.route.text
		and "партия %d ед." % Export.LOT in row.cargo.text and "Ждёт выпуска" == row.state.text
		and not row.eta.is_visible_in_tree(), "A waiting export is first, names both ports and never displays a fictitious ETA")
	_expect(_on_screen(viewport, row.accounts) and _on_screen(viewport, row.delivered)
		and panel._freight_scroll.get_global_rect().encloses(row.accounts.get_global_rect())
		and "закупка %d кр. · продажа %d кр." % [int(offered.export.quote_cost), int(offered.export.quote_sale)] in row.delivered.text,
		"The market quotes and stock fit on the compact screen before the voyage")
	var departing := _first_departure(pilot, port)
	if not _expect(not departing.is_empty(), "The new cargo follows actual ore deliveries and production on the calendar"):
		return
	panel.refresh()
	await process_frame
	var quote: Dictionary = departing.export
	var reserved := int(quote.reserved)
	_expect(row.icon.is_visible_in_tree() and "Микросхемы" in row.cargo.text and "%d ед. на борту" % Export.LOT in row.cargo.text
		and row.eta.is_visible_in_tree() and "Прибытие через" in row.eta.text and row.progress.is_visible_in_tree(),
		"A real loaded voyage shows the commodity icon, cargo, progress and remaining time")
	_expect("Закупка %d кр." % int(quote.loaded_cost) in row.delivered.text and "Зарезервировано %d кр." % reserved in row.delivered.text
		and "Оплачено" not in row.delivered.text and "Доступно покупателю %d кр." % int(quote.buyer_available) in row.accounts.text
		and _on_screen(viewport, row.accounts), "The invoice distinguishes a reserved payment from an actual payment")
	if port == BUYER_PORT:
		await _exercise_unloading(viewport, game, row, departing)
	else:
		_expect(panel._freight_rows.any(func(candidate: Dictionary) -> bool:
			return not candidate.accounts.is_visible_in_tree() and candidate.eta.is_visible_in_tree()),
			"Regular freighters keep their ordinary progress information without the export ledger")
	_tap(viewport, panel._market_tab)
	await process_frame
	_expect(panel._market_page.is_visible_in_tree() and not panel._freight_page.is_visible_in_tree(),
		"A touch returns from export details to the ordinary market")


func _exercise_unloading(viewport: SubViewport, game: PortGame, row: Dictionary, departing: Dictionary) -> void:
	var pilot := game.flight
	var panel := game._market
	var reserved := int(departing.export.reserved)
	var stock := pilot.market.stock(BUYER_PORT, "circuits")
	pilot.market.change_stock(BUYER_PORT, "circuits", Economy.MAX_STOCK - stock)
	pilot._advance_world_calendar(float(departing.arrival_eta) + 0.01)
	panel.refresh()
	await process_frame
	var held := _export_service(pilot, BUYER_PORT)
	if not _expect(not held.is_empty() and held.export.phase == "holding" and int(held.amount) == Export.LOT and int(held.export.paid) == 0
		and row.state.text == "Ждёт разгрузки" and not row.eta.is_visible_in_tree() and not row.progress.is_visible_in_tree()
		and "Зарезервировано %d кр." % reserved in row.delivered.text and str(held.export.reason) in row.delivered.text
		and _on_screen(viewport, row.accounts),
		"A full destination leaves the cargo and reservation visible with a hold reason and no fabricated arrival time"):
		return
	pilot.credits = 1200
	if not _expect(pilot.market_trade("circuits", "buy", Export.LOT), "An ordinary market purchase makes room for the delayed export"):
		return
	pilot._advance_world_calendar(0.1)
	panel.refresh()
	await process_frame
	var delivered := _export_service(pilot, BUYER_PORT)
	_expect(not delivered.is_empty() and int(delivered.amount) == 0 and int(delivered.export.paid) == reserved and int(delivered.last_delivered) == Export.LOT
		and "Разгружено %d ед." % Export.LOT in row.delivered.text and "Оплачено %d кр." % reserved in row.delivered.text
		and "Цена партии" in row.delivered.text
		and "Зарезервировано" not in row.delivered.text and _on_screen(viewport, row.delivered),
		"The mirror-layout market shows the original payment only after an actual unloading")


static func _first_departure(pilot: RefCounted, port: int) -> Dictionary:
	for _step in range(120):
		var service := _export_service(pilot, port)
		if int(service.get("amount", 0)) > 0 and bool(service.in_transit):
			return service
		pilot._advance_world_calendar(5.0)
	return {}


static func _export_service(pilot: RefCounted, port: int) -> Dictionary:
	for service: Dictionary in pilot.freight_status(port):
		if service.id == EXPORT_ID:
			return service
	return {}


static func _on_screen(viewport: SubViewport, control: Control) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(control.get_global_rect())


static func _tap(viewport: SubViewport, control: Button) -> void:
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 4
		event.pressed = down
		event.position = control.get_global_rect().get_center()
		viewport.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

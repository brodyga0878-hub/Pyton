extends SceneTree

const Sector := preload("res://scripts/sector_catalog.gd")
const Services := preload("res://scripts/port_services.gd")
const FACTORY_PORT := 10
const POWER := "power_cells"
const CHIPS := "circuits"

var _checks := 0
var _failures: Array[String] = []


class PortGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for layout in [0, 1]:
		await _visit_factory(layout)
	for failure: String in _failures:
		printerr(failure)
	print("Industrial trade interface: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _visit_factory(layout: int) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(854, 480)
	view.own_world_3d = true
	root.add_child(view)
	var game := PortGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var pilot := game.flight
	var state := pilot.snapshot()
	var berth := pilot.docking_position(FACTORY_PORT)
	state.system_id = Sector.system_of_site(FACTORY_PORT)
	state.target = FACTORY_PORT
	state.docked = FACTORY_PORT
	state.position = [berth.x, berth.y, berth.z]
	if _expect(pilot.restore(state) and pilot.station_services_available(), "Start at a real factory terminal"):
		game._flight_active = true
		game._voyages.close()
		game.presentation.layout = layout
		game._apply_presentation()
		game._hud.set_input_enabled(true)
		game._update_display(0.0)
		await process_frame
		await _visit_trade_board(view, game)
	view.queue_free()
	await process_frame


func _visit_trade_board(view: SubViewport, game: PortGame) -> void:
	var pilot := game.flight
	pilot._advance_world_calendar(250.0)
	_tap(view, game._hud._actions["market"])
	await process_frame
	var market := game._market
	if not _expect(market.is_open() and _visible(view, market._freight_tab), "The docked exchange exposes supplies by touch"):
		return
	_tap(view, market._freight_tab)
	await process_frame
	var power_offer := _shipment(pilot, POWER)
	var chips_offer := _shipment(pilot, CHIPS)
	if not _expect(market._freight_page.is_visible_in_tree() and market._freight_rows.size() >= 2
		and not chips_offer.is_empty() and not power_offer.is_empty(),
		"The factory's supply board features both industrial directions"):
		return
	var chip_row: Dictionary = market._freight_rows[0]
	var power_row: Dictionary = market._freight_rows[1]
	_expect(chip_row.name.text == chips_offer.name and "Перевал" in chip_row.route.text
		and power_row.name.text == power_offer.name and "Маяк-7" in power_row.route.text
		and "Створ" in power_row.route.text and "Энергоячейки" in power_row.cargo.text,
		"The shared rows name both actual routes and the imported commodity")
	var bank_before: Dictionary = pilot.state_finance_status()
	_expect(power_row.state.text == "Ждёт спроса" and not power_row.eta.is_visible_in_tree()
		and "Зарезервировано" not in power_row.delivered.text and "Оплачено" not in power_row.delivered.text
		and int(bank_before.treasuries[1].customs_income) == 0,
		"An idle run shows demand status and no fictional payment, reservation or treasury income")
	var stock := pilot.market.stock(FACTORY_PORT, POWER)
	if not _expect(pilot.market.change_stock(FACTORY_PORT, POWER, -stock), "Create a shortage in the actual port market"):
		return
	var loaded := _advance_until(pilot, POWER, "loaded")
	if not _expect(not loaded.is_empty(), "The actual energy route loads after the shortage, got %s" % pilot.industrial_power_status()):
		return
	market.refresh()
	await process_frame
	# The second row can extend below the fold on a phone. Scroll using the same touch handler as gameplay.
	for _swipe in range(3):
		_swipe_up(view, market._freight_scroll.get_global_rect())
	await process_frame
	_expect(market._freight_scroll.get_global_rect().encloses(power_row.delivered.get_global_rect()),
		"The lower carrier receipt is reachable by scrolling the compact trade board (%s in %s, scrolled %d)" % [
			power_row.delivered.get_global_rect(), market._freight_scroll.get_global_rect(), market._freight_scroll.scroll_vertical])
	if not _expect(int(loaded.export.reserved_duty) > 0
		and "В резерве учтена пошлина %d кр." % int(loaded.export.reserved_duty) in power_row.delivered.text
		and "Оплачено" not in power_row.delivered.text and int(pilot.state_finance_status().treasuries[1].customs_income) == 0,
		"A real loaded energy ship shows its frozen duty in the reserve before arrival"):
		return
	var paid := _advance_until(pilot, POWER, "paid")
	market.refresh()
	await process_frame
	if not _expect(not paid.is_empty() and int(paid.export.last_duty) == int(loaded.export.reserved_duty)
		and "Оплачено %d кр." % int(paid.export.last_payment) in power_row.delivered.text
		and "перевозчику %d кр. · пошлина %d кр." % [int(paid.export.last_net), int(paid.export.last_duty)] in power_row.delivered.text
		and int(pilot.state_finance_status().treasuries[1].customs_income) == int(paid.export.duties_paid),
		"The delivered energy shipment shows the actual settlement and credits Velar"):
		return
	var chips := _advance_until(pilot, CHIPS, "paid")
	if not _expect(not chips.is_empty() and int(chips.export.last_duty) > 0, "The powered factory supplies a duty-bearing return cargo"):
		return
	_tap(view, market._close_button)
	await process_frame
	_tap(view, game._hud._actions["services"])
	await process_frame
	var panel := game._services
	if not _expect(panel.is_open() and _visible(view, panel._bank_toggle), "The bank shortcut remains reachable from port services"):
		return
	_tap(view, panel._bank_toggle)
	await process_frame
	var finance := pilot.state_finance_status()
	var current_power := _shipment(pilot, POWER)
	_expect(panel._station_page == Services.StationPage.BANK and _visible(view, panel._bank_borrow)
		and int(finance.treasuries[0].customs_income) == int(chips.export.duties_paid)
		and int(finance.treasuries[1].customs_income) == int(current_power.export.duties_paid),
		"Both sovereign treasuries receive their cargo duties and the bank action stays usable")
	for authority in range(finance.treasuries.size()):
		var treasury: Dictionary = finance.treasuries[authority]
		var label: Label = panel._bank_treasuries[authority]
		_expect(_visible(view, label) and str(treasury.name) in label.text and "казна %d кр." % int(treasury.balance) in label.text
			and "Ввозные пошлины %d кр." % int(treasury.customs_income) in label.text,
			"Authority %d shows the exact balance and customs income within the compact bank panel" % authority)


static func _advance_until(pilot: RefCounted, good: String, phase: String) -> Dictionary:
	for _step in range(120):
		var service := _shipment(pilot, good)
		if not service.is_empty() and ((phase == "loaded" and int(service.amount) > 0) \
			or (phase == "paid" and int(service.export.last_payment) > 0)):
			return service
		pilot._advance_world_calendar(5.0)
	return {}


static func _shipment(pilot: RefCounted, good: String) -> Dictionary:
	for service: Dictionary in pilot.freight_status(FACTORY_PORT):
		if service.good == good and service.has("export"):
			return service
	return {}


static func _visible(view: SubViewport, control: Control) -> bool:
	return control.is_visible_in_tree() and view.get_visible_rect().encloses(control.get_global_rect())


static func _swipe_up(view: SubViewport, area: Rect2) -> void:
	var point := area.get_center()
	_touch(view, point, true)
	var movement := InputEventScreenDrag.new()
	movement.index = 9
	movement.position = point - Vector2(0, 100)
	view.push_input(movement, true)
	_touch(view, movement.position, false)


static func _tap(view: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(view, point, true)
	_touch(view, point, false)


static func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

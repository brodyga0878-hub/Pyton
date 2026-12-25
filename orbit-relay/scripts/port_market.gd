extends CanvasLayer

signal trade_requested(good: String, side: String, quantity: int, hidden: bool)
signal piracy_requested(action: String, good: String)
signal courier_requested(route_id: String)
signal courier_delivery_requested()
signal passenger_requested(action: String, destination: int)
signal passenger_booking_requested(destination: int, premium: bool, advance_percent: int)
signal interstate_industry_requested(action: String)
signal pilot_power_tender_requested(action: String)
signal dismissed()

const Economy := preload("res://scripts/port_economy.gd")
const Freight := preload("res://scripts/npc_freight.gd")
const Sector := preload("res://scripts/sector_catalog.gd")
const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")
const AMBER := Color("f3c991")
const BORDER := Color("365561")
const PANEL := Color("0d1d28")
const ACCENTS := {
	"ore": Color("d8ad72"), "crystal": Color("bba5f2"), "ice": Color("9ad8ff"),
	"circuits": Color("84dacf"), "medical": Color("edaac0"),
	Economy.HYDROGEN: Color("b5e597"),
}
const GROUP_ACCENTS := [MINT, Color("d9d096"), Color("e1a26f"), Color("a4acfa"), Color("edaaac"), Color("98b9a8")]
const INTERSTELLAR_PHASES := {
	"waiting": "Стоянка", "departure": "Отход от порта",
	"hyperspace": "Гиперпереход", "arrival": "Заход в порт",
}
const EXPORT_PHASES := {
	"waiting_output": "Ждёт выпуска", "waiting_stock": "Ждёт товар", "waiting_market": "Ждёт выгодную цену",
	"waiting_demand": "Ждёт спроса",
	"waiting_capacity": "Ждёт места на складе", "waiting_funds": "Ждёт средств",
	"scheduled": "Готовится к вылету", "holding": "Ждёт разгрузки", "closed": "Рейсы приостановлены",
}
const INDUSTRY_ORDER_PHASES := {
	"open": "Заказ открыт", "in_transit": "Заказ принят", "settled": "Партия доставлена",
}
const POWER_TENDER_PHASES := {
	"open": "Заказ открыт", "in_transit": "Заказ принят", "settled": "Партия доставлена",
	"cancelled": "Заказ отменён", "expired": "Срок истёк", "closed": "Закупки завершены",
}
const LEDGER_FILTERS := {"": "Все", "pilot": "Пилот", "npc": "Другие перевозчики"}
const INDUSTRY_FACTORY_PHASES := {
	"inactive": "Ожидает первый заказ", "waiting_ore": "Не хватает руды", "producing": "Выпускает микросхемы",
	"waiting_power": "Не хватает энергоячеек", "output_full": "Склад продукции заполнен",
	"clock_limit": "Достигнут предел календаря",
}
const INDUSTRY_CARRIER_PHASES := {
	"waiting_stock": "Ждёт руду в портах снабжения", "waiting_capacity": "Ждёт места на складе завода",
	"waiting_budget": "Ждёт финансирования", "holding": "Ждёт разгрузки", "closed": "Поставки приостановлены",
}
const PASSENGER_OFFER_COUNT := 3
const PASSENGER_ADVANCE_OPTIONS := [25, 50, 100, 0]

var _sim: RefCounted
var _insets: MarginContainer
var _station: Label
var _balance: Label
var _hold: Label
var _market_tab: Button
var _courier_tab: Button
var _passenger_tab: Button
var _freight_tab: Button
var _contact_tab: Button
var _industry_tab: Button
var _close_button: Button
var _market_page: HBoxContainer
var _courier_page: HBoxContainer
var _passenger_page: HBoxContainer
var _freight_page: VBoxContainer
var _industry_page: HBoxContainer
var _power_page: HBoxContainer
var _power_tab: Button
var _ore_tab: Button
var _power_mode := false
var _power_route: Label
var _power_manifest: Label
var _power_payment: Label
var _power_notice: Label
var _power_market: Label
var _power_budget: Label
var _power_target: Label
var _power_buttons: Dictionary[String, Button] = {}
var _power_quotes: Dictionary[String, Array] = {}
var _industry_route: Label
var _industry_manifest: Label
var _industry_payment: Label
var _industry_notice: Label
var _industry_factory: Label
var _industry_warehouse: Label
var _industry_treasury: Label
var _industry_carrier: Label
var _industry_buttons: Dictionary[String, Button] = {}
var _industry_quotes: Dictionary[String, Array] = {}
var _freight_scroll: ScrollContainer
var _freight_list: VBoxContainer
var _freight_count: Label
var _freight_title: Label
var _freight_note: Label
var _freight_empty: PanelContainer
var _freight_empty_label: Label
var _freight_rows: Array[Dictionary] = []
var _supply_tab: Button
var _supply_mode := false
var _supply_list: HBoxContainer
var _supply_cash: Label
var _supply_production: Label
var _supply_totals: Label
var _supply_demand: Label
var _supply_receipt: Label
var _supply_orders: VBoxContainer
var _supply_order_rows: Array[Dictionary] = []
var _supply_empty: Label
var _supply_households: Label
var _supply_shipments: Label
var _supply_routes: VBoxContainer
var _supply_route_rows: Array[Dictionary] = []
var _supply_idle: Label
var _supply_history: Label
var _piracy_tab: Button
var _piracy_mode := false
var _piracy_list: HBoxContainer
var _piracy_title: Label
var _piracy_rules: Label
var _piracy_hire: Button
var _piracy_loot: VBoxContainer
var _piracy_empty: Label
var _piracy_rows: Array[Dictionary] = []
var _piracy_totals: Label
var _piracy_fleet: Label
var _piracy_routes: Label
var _piracy_history: Label
var _piracy_bar: HBoxContainer
var _piracy_message: Label
var _piracy_confirm: Button
var _piracy_confirm_origin := Vector2.ZERO
var _piracy_cancel: Button
var _piracy_quotes: Dictionary[Button, Dictionary] = {}
var _piracy_pending: Dictionary = {}
var _scroll_drag := -1
var _drag_scroll: ScrollContainer
var _scroll_drag_origin := Vector2.ZERO
var _scroll_drag_at := 0
var _scroll_swiped := false
var _ledger_tab: Button
var _ledger_list: VBoxContainer
var _ledger_filters: HBoxContainer
var _ledger_buttons: Dictionary[String, Button] = {}
var _ledger_copy: Button
var _ledger_message: Label
var _ledger_empty: Label
var _ledger_rows: Array[Dictionary] = []
var _ledger_mode := false
var _ledger_filter := ""
var _development_button: Button
var _development_list: VBoxContainer
var _development_rows: Array[Dictionary] = []
var _development_investment: Label
var _development_stations: Label
var _development_mode := false
var _goods_buttons: Dictionary[String, Button] = {}
var _goods_labels: Dictionary[String, Array] = {}
var _medical_name: Label
var _group_name: Label
var _historical_goods: Button
var _move_fuel: Button
var _historical := false
var _previous_group: Button
var _next_group: Button
var _market_profile: Label
var _trade_receipt: Label
var _product_use: Label
var _goods_names: Dictionary[String, Label] = {}
var _customs_rule: Label
var _selection_icon: CommodityIcon
var _selection_title: Label
var _quantity_label: Label
var _minus_button: Button
var _plus_button: Button
var _buy_max_button: Button
var _sell_max_button: Button
var _buy_button: Button
var _sell_button: Button
var _buy_hint: Label
var _sell_hint: Label
var _route_rows: Array[PanelContainer] = []
var _route_names: Array[Label] = []
var _route_steps: Array[Label] = []
var _courier_title: Label
var _courier_cargo: Label
var _courier_time: Label
var _courier_reward: Label
var _courier_hint: Label
var _courier_button: Button
var _passenger_offer_rows: Array[Dictionary] = []
var _passenger_offer_panel: Control
var _passenger_scroll: ScrollContainer
var _passenger_manifest_panel: Control
var _passenger_class: Button
var _passenger_more: Button
var _passenger_select: Button
var _passenger_advance_panel: VBoxContainer
var _passenger_advance_buttons: Dictionary[int, Button] = {}
var _passenger_advance_hint: Label
var _passenger_advance := 25
var _premium_offers := false
var _compact_passengers := false
var _passenger_empty: Label
var _passenger_manifest: Label
var _passenger_route: Label
var _passenger_time: Label
var _passenger_payment: Label
var _passenger_reason: Label
var _passenger_ledger: Label
var _passenger_discharge_button: Button
var _passenger_repay_button: Button
var _touches: Dictionary[int, Button] = {}
var _buttons: Array[Button] = []
var _selected_good := "ore"
var _quantity := 1
var _group := 0
var _hidden_market := false


func build() -> void:
	if is_instance_valid(_insets):
		return
	layer = 9
	var backdrop := ColorRect.new()
	backdrop.color = Color("07121b")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_insets = MarginContainer.new()
	add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := _column(_insets, 12)
	var header := _row(page, 17)
	_label(header, "Биржа", 34, TEXT)
	_station = _label(header, "", 20, MINT)
	_station.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance = _label(header, "", 17, TEXT)
	_hold = _label(header, "", 17, MUTED)
	_close_button = _button(header, "Закрыть", 48.0)
	_close_button.custom_minimum_size.x = 126.0
	_close_button.pressed.connect(func() -> void: dismissed.emit())
	var tabs := _row(page, 8)
	_market_tab = _button(tabs, "Рынок", 44.0)
	_courier_tab = _button(tabs, "Рейсы", 44.0)
	_passenger_tab = _button(tabs, "Пассажиры", 44.0)
	_freight_tab = _button(tabs, "Снабжение", 44.0)
	_industry_tab = _button(tabs, "Поставки", 44.0)
	_contact_tab = _button(tabs, "Контакты", 44.0)
	for tab in [_market_tab, _courier_tab, _passenger_tab, _freight_tab, _industry_tab, _contact_tab]:
		tab.toggle_mode = true
		tab.custom_minimum_size.x = 145.0
	_market_tab.pressed.connect(_show_courier.bind(false))
	_courier_tab.pressed.connect(_show_courier.bind(true))
	_passenger_tab.pressed.connect(_show_page.bind("passenger"))
	_freight_tab.pressed.connect(_show_page.bind("freight"))
	_industry_tab.pressed.connect(_show_page.bind("industry"))
	_contact_tab.pressed.connect(_show_page.bind("contact"))
	_market_page = _row(page, 16)
	_courier_page = _row(page, 16)
	_passenger_page = _row(page, 16)
	_freight_page = _column(page, 10)
	_industry_page = _row(page, 12)
	_power_page = _row(page, 12)
	for body in [_market_page, _courier_page, _passenger_page, _freight_page, _industry_page, _power_page]:
		body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_build_market()
	_build_courier()
	_build_passengers()
	_build_freight()
	_build_industry()
	_build_power_tender()
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func open(sim: RefCounted) -> void:
	if sim == null or not Sector.is_port(sim.docked):
		return
	build()
	_sim = sim
	_freight_scroll.scroll_vertical = 0
	_passenger_scroll.scroll_vertical = 0
	_power_mode = false
	_supply_mode = false
	_piracy_mode = false
	_ledger_mode = false
	_development_mode = false
	_ledger_filter = ""
	_ledger_message.hide()
	_selected_good = "ore"
	_quantity = 1
	_group = 0
	_historical = false
	_premium_offers = false
	_passenger_advance = 25
	_supply_receipt.text = ""
	_supply_receipt.hide()
	show_trade_receipt("")
	show()
	_show_courier(false)


func close() -> void:
	_touches.clear()
	_clear_piracy_prompt()
	_piracy_quotes.clear()
	_industry_quotes.clear()
	_power_quotes.clear()
	_reset_scroll_drag()
	_sim = null
	hide()


func is_open() -> bool:
	return _sim != null and visible


func show_trade_receipt(message: String) -> void:
	if _piracy_mode and _freight_page.visible:
		_clear_piracy_prompt(message)
		return
	_trade_receipt.text = message
	_trade_receipt.visible = not message.is_empty()
	# Keep the latest receipt for this visit when switching from a quote
	# back to supply. Never infer a transaction from an order or a price.
	if not message.is_empty() and _sim != null and Sector.is_dos_site(_sim.docked):
		_supply_receipt.text = message
		_supply_receipt.show()


func refresh() -> void:
	if not is_open():
		return
	if not Sector.is_port(_sim.docked):
		dismissed.emit()
		return
	_station.text = _sim.target_name(_sim.docked)
	_balance.text = "Баланс %d кр." % int(_sim.credits)
	_hold.text = "Трюм %d / %d ед." % [int(_sim.mining.ore_hold), int(_sim.mining.cargo_capacity)]
	_contact_tab.visible = not _sim.market_contact().is_empty()
	var industry := _industry_status()
	var ore_visible := bool(industry.get("visible", not industry.is_empty()))
	var power := _power_status()
	_power_tab.visible = bool(power.get("visible", not power.is_empty()))
	_ore_tab.visible = ore_visible
	_industry_tab.visible = ore_visible or _power_tab.visible
	if _industry_page.visible or _power_page.visible:
		if not _industry_tab.visible:
			_show_page("market")
			return
		_power_mode = _power_tab.visible and (_power_mode or not ore_visible)
		_industry_page.visible = not _power_mode
		_power_page.visible = _power_mode
		if _power_mode:
			_refresh_power_tender(power)
		else:
			_refresh_industry(industry)
	elif _freight_page.visible:
		_refresh_freight_page()
	elif _passenger_page.visible:
		_refresh_passengers()
	elif _courier_page.visible:
		_refresh_courier()
	else:
		_refresh_market()


func _build_market() -> void:
	var table := _card(_market_page, 590.0, true)
	var groups := _row(table, 8)
	_previous_group = _button(groups, "‹", 42.0)
	_previous_group.custom_minimum_size.x = 52.0
	_previous_group.pressed.connect(_change_group.bind(-1))
	_group_name = _label(groups, "", 18, TEXT)
	_group_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_group_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_next_group = _button(groups, "›", 42.0)
	_next_group.custom_minimum_size.x = 52.0
	_next_group.pressed.connect(_change_group.bind(1))
	_historical_goods = _button(groups, "Рынок DOS", 42.0)
	_historical_goods.pressed.connect(_toggle_historical)
	var table_header := _row(table, 10)
	var caption := _label(table_header, "Товар", 17, MUTED)
	caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for heading: String in ["На рынке", "В трюме", "Покупка", "Продажа"]:
		_table_cell(table_header, heading, 15, MUTED)
	for value in Economy.ALL_GOODS:
		var good := str(value)
		var button := _button(table, "", 49.0)
		button.toggle_mode = true
		button.size_flags_vertical = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_select_good.bind(good))
		_goods_buttons[good] = button
		var cells := _row(button, 10)
		cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cells.offset_left = 12.0
		cells.offset_right = -4.0
		var icon := _commodity_icon(cells, 34.0)
		icon.select(good, _good_accent(good))
		var name := _label(cells, Economy.good_name(good), 18, TEXT)
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_goods_names[good] = name
		if good == "medical":
			_medical_name = name
		_goods_labels[good] = [
			_table_cell(cells, "", 19, TEXT), _table_cell(cells, "", 19, TEXT),
			_table_cell(cells, "", 19, AMBER), _table_cell(cells, "", 19, MINT),
		]
	_market_profile = _label(table, "", 14, MUTED)
	_market_profile.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trade_receipt = _label(table, "", 15, MINT)
	_trade_receipt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Constrain the first wrap before a hidden receipt is remeasured.
	_trade_receipt.custom_minimum_size.x = 520.0
	_trade_receipt.hide()

	var order := _card(_market_page, 377.0, false)
	var selected := _row(order, 12)
	_selection_icon = _commodity_icon(selected, 42.0)
	_selection_title = _label(selected, "", 24, TEXT)
	_selection_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selection_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_product_use = _label(order, "", 15, MUTED)
	_product_use.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_customs_rule = _label(order, "", 16, AMBER)
	_customs_rule.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_customs_rule.hide()
	_move_fuel = _button(order, "", 42.0)
	_move_fuel.pressed.connect(_transfer_drive)
	_move_fuel.hide()
	_spacer(order)
	_label(order, "Количество", 16, MUTED)
	var quantity := _row(order, 8)
	_minus_button = _button(quantity, "−", 54.0)
	_minus_button.custom_minimum_size.x = 64.0
	_minus_button.pressed.connect(_change_quantity.bind(-1))
	_quantity_label = _label(quantity, "", 26, TEXT)
	_quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_quantity_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_plus_button = _button(quantity, "+", 54.0)
	_plus_button.custom_minimum_size.x = 64.0
	_plus_button.pressed.connect(_change_quantity.bind(1))
	var limits := _row(order, 8)
	_buy_max_button = _button(limits, "Макс. покупки", 44.0)
	_buy_max_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_buy_max_button.pressed.connect(_max_quantity.bind("buy"))
	_sell_max_button = _button(limits, "Макс. продажи", 44.0)
	_sell_max_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sell_max_button.pressed.connect(_max_quantity.bind("sell"))
	_buy_button = _button(order, "Купить", 54.0, true)
	_buy_button.pressed.connect(_trade.bind("buy"))
	_buy_hint = _label(order, "", 15, AMBER)
	_buy_hint.custom_minimum_size.y = 21.0
	_buy_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sell_button = _button(order, "Продать", 54.0, true)
	_sell_button.pressed.connect(_trade.bind("sell"))
	_sell_hint = _label(order, "", 15, AMBER)
	_sell_hint.custom_minimum_size.y = 21.0
	_sell_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _build_courier() -> void:
	var itinerary := _card(_courier_page, 560.0, true)
	_label(itinerary, "Маршрут", 28, TEXT)
	for index in range(4):
		var stop := PanelContainer.new()
		stop.custom_minimum_size.y = 76.0
		stop.size_flags_vertical = Control.SIZE_EXPAND_FILL
		itinerary.add_child(stop)
		var detail := _column(stop, 2)
		var name := _label(detail, "", 22, TEXT)
		var step := _label(detail, "", 16, MUTED)
		_route_rows.append(stop)
		_route_names.append(name)
		_route_steps.append(step)
	var assignment := _card(_courier_page, 402.0, false)
	_courier_title = _label(assignment, "", 28, TEXT)
	_courier_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_courier_cargo = _label(assignment, "", 19, MUTED)
	_courier_cargo.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_courier_time = _label(assignment, "", 18, MUTED)
	_spacer(assignment)
	_courier_reward = _label(assignment, "", 24, MINT)
	_courier_hint = _label(assignment, "", 17, MUTED)
	_courier_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_courier_hint.custom_minimum_size.y = 51.0
	_courier_button = _button(assignment, "Взять рейс", 55.0, true)
	_courier_button.pressed.connect(_accept_courier)


func _show_courier(show_courier: bool) -> void:
	# Preserve this entry point for the existing market/courier integration.
	_show_page("courier" if show_courier else "market")


func _show_page(page: String) -> void:
	_touches.clear()
	_clear_piracy_prompt()
	_reset_scroll_drag()
	show_trade_receipt("")
	_hidden_market = page == "contact"
	_market_page.visible = page == "market" or _hidden_market
	_courier_page.visible = page == "courier"
	_passenger_page.visible = page == "passenger"
	_freight_page.visible = page == "freight"
	_industry_page.visible = page == "industry" and not _power_mode
	_power_page.visible = page == "industry" and _power_mode
	_market_tab.set_pressed_no_signal(page == "market")
	_contact_tab.set_pressed_no_signal(_hidden_market)
	_courier_tab.set_pressed_no_signal(page == "courier")
	_passenger_tab.set_pressed_no_signal(page == "passenger")
	_freight_tab.set_pressed_no_signal(page == "freight")
	_industry_tab.set_pressed_no_signal(page == "industry")
	_update_insets()
	refresh()


func _build_passengers() -> void:
	var offers := _card(_passenger_page, 530.0, true)
	_passenger_offer_panel = offers.get_parent() as Control
	var heading := _row(offers, 8)
	var title := _label(heading, "Рейсы из порта", 28, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_passenger_more = _button(heading, "", 44.0)
	_passenger_more.pressed.connect(_cycle_advance)
	_passenger_class = _button(heading, "Премиум", 42.0)
	_passenger_class.pressed.connect(_switch_passenger_class)
	_passenger_scroll = ScrollContainer.new()
	_passenger_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_passenger_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	offers.add_child(_passenger_scroll)
	var offer_list := _column(_passenger_scroll, 5)
	offer_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_passenger_empty = _label(offer_list, "Из этого порта пока нет пассажирских рейсов.", 18, MUTED)
	_passenger_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for index in range(PASSENGER_OFFER_COUNT):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style(Color("112631"), BORDER, 9, 12))
		card.size_flags_vertical = Control.SIZE_EXPAND_FILL
		offer_list.add_child(card)
		var row := _row(card, 16)
		var detail := _column(row, 2)
		detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		detail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var route := _label(detail, "", 22, TEXT)
		route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var terms := _label(detail, "", 16, MUTED)
		var payment := _label(detail, "", 16, MINT)
		payment.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var reason := _industry_line(detail, 15, AMBER)
		var accept := _button(row, "Принять", 48.0, true)
		accept.custom_minimum_size.x = 126.0
		accept.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		accept.pressed.connect(_accept_passenger.bind(index))
		_passenger_offer_rows.append({
			"card": card, "route": route, "terms": terms, "payment": payment, "reason": reason,
			"accept": accept, "destination": -1, "quote": [],
		})

	var manifest := _card(_passenger_page, 414.0, false)
	_passenger_manifest_panel = manifest.get_parent() as Control
	var selector := _row(manifest, 4)
	_passenger_manifest = _label(selector, "", 28, TEXT)
	_passenger_manifest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_passenger_select = _button(selector, "", 44.0)
	_passenger_select.pressed.connect(_cycle_booking)
	_passenger_advance_panel = _column(manifest, 5)
	_label(_passenger_advance_panel, "Доля аванса", 17, MUTED)
	var percentages := _row(_passenger_advance_panel, 5)
	for percentage: int in PASSENGER_ADVANCE_OPTIONS:
		var choice := _button(percentages, "%d%%" % percentage, 44.0)
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		choice.toggle_mode = true
		choice.pressed.connect(_select_passenger_advance.bind(percentage))
		_passenger_advance_buttons[percentage] = choice
	_passenger_advance_hint = _industry_line(_passenger_advance_panel, 16, MUTED)
	_passenger_route = _label(manifest, "", 20, TEXT)
	_passenger_time = _label(manifest, "", 21, MINT)
	_passenger_payment = _label(manifest, "", 17, MUTED)
	for line in [_passenger_manifest, _passenger_route, _passenger_payment]:
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_spacer(manifest)
	_passenger_reason = _label(manifest, "", 17, MUTED)
	_passenger_reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passenger_ledger = _label(manifest, "", 17, MUTED)
	_passenger_ledger.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_passenger_discharge_button = _button(manifest, "Высадить", 52.0, true)
	_passenger_discharge_button.pressed.connect(_settle_passengers.bind("discharge"))
	_passenger_repay_button = _button(manifest, "Погасить долг", 52.0, true)
	_passenger_repay_button.pressed.connect(_settle_passengers.bind("repay"))


func _refresh_passengers() -> void:
	var status: Dictionary = _sim.passenger_status()
	var compact_manifest := _compact_passengers and bool(status.active)
	_passenger_class.visible = status.premium_cabin and status.free_seats >= 3
	_passenger_more.visible = status.active and status.free_seats > 0 and status.debt == 0
	_passenger_more.text = "Аванс %d%%" % _passenger_advance
	_passenger_select.visible = status.groups.size() > 1
	_passenger_select.text = "Рейс %d/%d  ›" % [status.selected + 1, status.groups.size()]
	_premium_offers = _premium_offers and _passenger_class.visible
	_passenger_class.text = "Обычные" if _premium_offers else "Премиум"
	var offers := _available_passenger_offers()
	_hold.text = "Места %d / %d" % [int(status.capacity) - int(status.free_seats), int(status.capacity)]
	_passenger_empty.visible = offers.is_empty()
	_passenger_empty.text = "Сначала завершите текущий рейс." if compact_manifest else "Из этого порта пока нет пассажирских рейсов."
	_passenger_advance_panel.visible = not status.active and not offers.is_empty()
	var threshold := int(offers[0].get("required_reputation", -20)) if not offers.is_empty() else -20
	_passenger_advance_hint.visible = threshold > -20
	_passenger_advance_hint.text = "Требуется репутация %d" % threshold
	for percentage: int in _passenger_advance_buttons:
		_passenger_advance_buttons[percentage].set_pressed_no_signal(percentage == _passenger_advance)
	for index in range(_passenger_offer_rows.size()):
		var widgets := _passenger_offer_rows[index]
		widgets.card.visible = index < offers.size()
		widgets.destination = -1
		var quote := _passenger_quote(offers[index]) if index < offers.size() else []
		if widgets.quote != quote:
			_clear_button_touches(widgets.accept)
			widgets.quote = quote
		if index >= offers.size():
			continue
		var offer := offers[index]
		widgets.destination = int(offer.destination)
		var interstellar: bool = Sector.system_of_site(widgets.destination) != _sim.system_id
		widgets.route.text = _freight_port_name(widgets.destination, interstellar)
		var kind := "Премиум · " if bool(offer.premium) else ""
		widgets.terms.text = "%s%s · %s" % [kind, _passenger_count(int(offer.seats)), _eta(float(offer.duration))]
		widgets.payment.text = "Аванс %d кр. · При высадке %d кр." % [int(offer.advance), int(offer.fare) - int(offer.advance)]
		widgets.accept.disabled = not bool(offer.available)
		widgets.reason.text = str(offer.get("reason", ""))
		widgets.reason.visible = widgets.accept.disabled and not widgets.reason.text.is_empty()
	_passenger_manifest.text = "На борту · %s" % _passenger_count(int(status.seats)) if status.active else "Свободных мест · %d" % int(status.free_seats)
	if status.premium:
		_passenger_manifest.text = "Премиум · " + _passenger_manifest.text
	if compact_manifest:
		_passenger_manifest.text = "%s · %s" % ["Премиум" if status.premium else "На борту", _passenger_count(int(status.seats))]
	if status.groups.size() > 1:
		_passenger_manifest.text = _passenger_count(int(status.group_seats))
	if int(status.rescue_seats) > 0:
		_passenger_manifest.text += " · Ива Севрина на борту"
	_passenger_route.visible = status.active
	_passenger_time.visible = status.active
	_passenger_payment.visible = status.active
	if status.active:
		var origin := int(status.origin)
		var destination := int(status.destination)
		var interstellar := Sector.system_of_site(origin) != Sector.system_of_site(destination)
		_passenger_route.text = "%s\n→ %s" % [_freight_port_name(origin, interstellar), _freight_port_name(destination, interstellar)]
		_passenger_time.text = "Срок истёк" if status.overdue else "До срока %s" % _eta(float(status.remaining))
		_passenger_time.add_theme_color_override("font_color", AMBER if status.overdue else MINT)
		var advance := int(status.advance)
		var remainder := int(status.fare) - advance
		_passenger_payment.text = "К возврату %d кр. аванса" % advance if status.overdue \
			else "Аванс %d%% · %d кр.\nПри высадке %d кр." % [int(status.advance_percent), advance, remainder]
		if compact_manifest:
			_passenger_route.tooltip_text = _passenger_route.text
			_passenger_route.text = "%s → %s" % [_sim.target_name(origin), _sim.target_name(destination)]
	_passenger_reason.text = str(status.reason)
	if status.canceling and int(status.advance) > 0:
		_passenger_reason.text += "\nПри отмене потребуется вернуть аванс."
	_passenger_ledger.text = "Репутация %d · Выполнено %d · Просрочено %d" % [int(status.reputation), int(status.completed), int(status.late)]
	var debt := int(status.debt)
	_passenger_reason.visible = (status.active or debt > 0) and not _passenger_reason.text.is_empty()
	if debt > 0:
		_passenger_ledger.text += "\nДолг по авансу %d кр." % debt
	_passenger_ledger.visible = not compact_manifest
	if compact_manifest and debt > 0:
		_passenger_reason.text = "Долг по авансам · %d кр." % debt
	elif compact_manifest and status.canceling:
		_passenger_reason.text = "Возврат аванса · %d кр." % int(status.advance)
		_passenger_reason.visible = int(status.advance) > 0
	elif compact_manifest and status.can_discharge and not status.canceling and not status.overdue:
		_passenger_reason.hide()
	_passenger_discharge_button.visible = status.active
	_passenger_discharge_button.disabled = not status.can_discharge
	_passenger_discharge_button.text = "Отменить рейс" if status.canceling else "Высадить пассажиров"
	_passenger_repay_button.visible = debt > 0
	_passenger_repay_button.disabled = not status.can_repay
	var payment := mini(debt, int(_sim.credits))
	_passenger_repay_button.text = "Внести %d кр." % payment if payment > 0 and payment < debt else "Погасить долг"


func _cycle_booking() -> void:
	if is_open() and _passenger_page.visible and _sim.passengers.select_next():
		_touches.clear()
		_refresh_passengers()


func _cycle_advance() -> void:
	if is_open() and _passenger_page.visible and _passenger_more.visible:
		_touches.clear()
		_passenger_advance = PASSENGER_ADVANCE_OPTIONS[(PASSENGER_ADVANCE_OPTIONS.find(_passenger_advance) + 1) % PASSENGER_ADVANCE_OPTIONS.size()]
		_refresh_passengers()


func _switch_passenger_class() -> void:
	if is_open() and _passenger_page.visible and _passenger_class.visible:
		_touches.clear()
		_reset_scroll_drag()
		_passenger_scroll.scroll_vertical = 0
		_premium_offers = not _premium_offers
		_refresh_passengers()


func _select_passenger_advance(percentage: int) -> void:
	if not is_open() or not _passenger_page.visible or not _passenger_advance_panel.visible or percentage not in PASSENGER_ADVANCE_OPTIONS:
		return
	_touches.clear()
	_reset_scroll_drag()
	_passenger_scroll.scroll_vertical = 0
	_passenger_advance = percentage
	_refresh_passengers()


static func _passenger_quote(offer: Dictionary) -> Array:
	return [offer.destination, offer.premium, offer.get("advance_percent", 25), offer.available, offer.advance,
		offer.fare, offer.seats, offer.duration]


func _available_passenger_offers() -> Array[Dictionary]:
	var offers: Array[Dictionary] = _sim.passenger_board(_premium_offers, _passenger_advance)
	var status: Dictionary = _sim.passenger_status()
	if _compact_passengers and status.active and status.free_seats <= 0:
		offers.clear()
	elif status.active:
		offers = offers.filter(func(offer: Dictionary) -> bool:
			return not _sim.passengers.reserved(_sim.docked, offer.destination))
	return offers


func _accept_passenger(index: int) -> void:
	if not is_open() or not _passenger_page.visible:
		return
	var row := _passenger_offer_rows[index]
	var offers := _available_passenger_offers()
	if not row.card.visible or row.accept.disabled or index >= offers.size() or row.quote != _passenger_quote(offers[index]):
		_refresh_passengers()
		return
	var offer := offers[index]
	_touches.clear()
	passenger_booking_requested.emit(int(offer.destination), bool(offer.premium), int(offer.get("advance_percent", 25)))


func _settle_passengers(action: String) -> void:
	if not is_open() or not _passenger_page.visible:
		return
	var button := _passenger_discharge_button if action == "discharge" else _passenger_repay_button
	if button.visible and not button.disabled:
		_touches.clear()
		passenger_requested.emit(action, -1)


static func _passenger_count(seats: int) -> String:
	return "1 пассажир" if seats == 1 else "%d пассажира" % seats


func _build_freight() -> void:
	var header := _row(_freight_page, 12)
	_freight_title = _label(header, "Грузовые корабли порта", 26, TEXT)
	_freight_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freight_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_freight_count = _label(header, "", 18, MINT)
	_supply_tab = _button(header, "Экономика", 44.0)
	_supply_tab.toggle_mode = true
	_supply_tab.pressed.connect(_switch_supply)
	_supply_tab.hide()
	_piracy_tab = _button(header, "Риски", 44.0)
	_piracy_tab.toggle_mode = true
	_piracy_tab.pressed.connect(_switch_piracy)
	_piracy_tab.hide()
	_ledger_tab = _button(header, "Реестр", 44.0)
	_ledger_tab.pressed.connect(_switch_ledger)
	_freight_note = _label(_freight_page, "Груз списывается при отправлении и поступает на склад по прибытии. Пока биржа открыта, время приостановлено.", 16, MUTED)
	_freight_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ledger_filters = _row(_freight_page, 8)
	for kind: String in LEDGER_FILTERS:
		var button := _button(_ledger_filters, str(LEDGER_FILTERS[kind]), 44.0)
		button.toggle_mode = true
		button.pressed.connect(_select_ledger_filter.bind(kind))
		_ledger_buttons[kind] = button
	_development_button = _button(_ledger_filters, "Экономика", 44.0)
	_development_button.toggle_mode = true
	_development_button.pressed.connect(_switch_development)
	var filter_space := Control.new()
	filter_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_filters.add_child(filter_space)
	_ledger_copy = _button(_ledger_filters, "Копировать CSV", 44.0)
	_ledger_copy.pressed.connect(_copy_ledger)
	_ledger_message = _label(_freight_page, "", 15, AMBER)
	_ledger_message.hide()
	# Keep confirmation outside the list. Repeated taps on a price or a
	# swipe along the list cannot also approve the purchase.
	_piracy_bar = _row(_freight_page, 10)
	_piracy_message = _industry_line(_piracy_bar, 17, AMBER)
	_piracy_message.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_piracy_confirm = _button(_piracy_bar, "Подтвердить", 46, true)
	_piracy_confirm.pressed.connect(_confirm_piracy)
	_piracy_cancel = _button(_piracy_bar, "Отмена", 46)
	_piracy_cancel.pressed.connect(_clear_piracy_prompt)
	_piracy_bar.hide()
	_freight_scroll = ScrollContainer.new()
	_freight_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_freight_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_freight_page.add_child(_freight_scroll)
	var lists := _column(_freight_scroll, 0)
	lists.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freight_list = _column(lists, 10)
	_freight_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_freight_empty = PanelContainer.new()
	_freight_empty.add_theme_stylebox_override("panel", _style(PANEL, BORDER, 12, 20))
	_freight_empty.custom_minimum_size.y = 180.0
	_freight_list.add_child(_freight_empty)
	var empty_content := _column(_freight_empty, 10)
	_label(empty_content, "У этого порта пока нет регулярных грузовых рейсов", 24, TEXT)
	_freight_empty_label = _label(empty_content, "Доступные товары и цены — на вкладке «Рынок».", 19, MUTED)
	_freight_empty_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ledger_list = _column(lists, 8)
	_ledger_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ledger_empty = _label(_ledger_list, "В реестре ещё нет накладных.", 20, MUTED)
	_build_development(lists)
	_build_supply(lists)
	_build_piracy(lists)


func _build_piracy(lists: VBoxContainer) -> void:
	_piracy_list = _row(lists, 10)
	_piracy_list.hide()
	var local := _card(_piracy_list, 0, true)
	local.get_parent().size_flags_stretch_ratio = 1.18
	_piracy_title = _industry_line(local, 20, TEXT)
	_piracy_rules = _industry_line(local, 16, MUTED)
	_piracy_hire = _button(local, "", 46, true)
	_piracy_hire.pressed.connect(_ask_piracy.bind(_piracy_hire))
	_piracy_loot = _column(local, 7)
	_piracy_empty = _industry_line(_piracy_loot, 16, MUTED)
	_piracy_empty.text = "Склад пока пуст."
	local.add_child(HSeparator.new())
	_label(local, "Происшествия в сети", 19, TEXT)
	_piracy_history = _industry_line(local, 16, MUTED)
	var network := _card(_piracy_list, 0, true)
	_label(network, "Торговый флот", 20, TEXT)
	_piracy_fleet = _industry_line(network, 17, MINT)
	_piracy_totals = _industry_line(network, 16, MUTED)
	network.add_child(HSeparator.new())
	_label(network, "Межзвёздные рейсы", 19, TEXT)
	_piracy_routes = _industry_line(network, 16, TEXT)


func _add_piracy_row() -> void:
	var row := _row(_piracy_loot, 6)
	var item := {"row": row, "icon": _commodity_icon(row, 26), "title": _industry_line(row, 16, TEXT)}
	item.title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side: String in ["buy", "sell"]:
		var button := _button(row, "", 46, side == "buy")
		button.add_theme_font_size_override("font_size", 15)
		button.custom_minimum_size.x = 114
		button.pressed.connect(_ask_piracy.bind(button))
		item[side] = button
	_piracy_rows.append(item)


func _switch_piracy() -> void:
	if not is_open() or not _freight_page.visible or not _piracy_tab.visible:
		return
	_piracy_mode = not _piracy_mode
	_supply_mode = false
	_ledger_mode = false
	_reset_ledger_view()


func _clear_piracy_prompt(message := "") -> void:
	_piracy_pending = {}
	if not is_instance_valid(_piracy_bar):
		return
	_clear_button_touches(_piracy_confirm)
	_clear_button_touches(_piracy_cancel)
	_piracy_bar.visible = not message.is_empty()
	_piracy_message.text = message
	_piracy_confirm.hide()
	_piracy_cancel.hide()


func _piracy_quote(button: Button, action: String, good: String, price: int, stock: int, allowed: bool) -> void:
	var offer := {"port": _sim.docked, "action": action, "good": good, "price": price, "stock": stock}
	if not allowed or _piracy_quotes.get(button, {}) != offer:
		_clear_button_touches(button)
	button.disabled = not allowed
	if allowed:
		_piracy_quotes[button] = offer
	else:
		_piracy_quotes.erase(button)


func _ask_piracy(button: Button) -> void:
	if not is_open() or not button.is_visible_in_tree() or button.disabled or not _piracy_pending.is_empty() \
			or not _piracy_quotes.has(button) or _scroll_drag >= 0:
		return
	_touches.clear()
	_piracy_pending = _piracy_quotes[button]
	var offer := _piracy_pending
	var description := "Нанять охрану на 12 смен"
	if offer.action != "hire":
		description = "%s «%s» ×1" % ["Купить" if offer.action == "buy" else "Продать", Economy.good_name(offer.good)]
	_piracy_message.text = "%s за %d кр.?" % [description, offer.price]
	_piracy_confirm.show()
	_piracy_cancel.show()
	_piracy_bar.show()


func _confirm_piracy() -> void:
	if not is_open() or not _piracy_bar.is_visible_in_tree() or _piracy_pending.is_empty() or _scroll_drag >= 0:
		return
	# A touch can span a refresh, a shortage or a change of orbiting port.
	# Revalidate the displayed price and stock before sending a single order.
	_refresh_freight_page()
	if _piracy_pending.is_empty():
		return
	var offer := _piracy_pending
	_touches.clear()
	_clear_piracy_prompt()
	piracy_requested.emit(offer.action, offer.good)
	refresh()


static func _shift_count(count: int) -> String:
	var unit := "смен"
	if count % 100 not in [11, 12, 13, 14]:
		if count % 10 == 1:
			unit = "смену"
		elif count % 10 in [2, 3, 4]:
			unit = "смены"
	return "%d %s" % [count, unit]


func _refresh_piracy(status: Dictionary) -> void:
	_freight_title.text = "Безопасность рейсов"
	_freight_count.text = "Риск · %d / 100" % status.risk
	_piracy_fleet.text = "Корабли · %d из %d" % [status.fleet, status.capacity]
	if status.delay > 0:
		_piracy_fleet.text += " · Замена через %s" % _shift_count(status.delay)
	_piracy_totals.text = "Завершено рейсов · %d\nОграблено · %d   Потеряно кораблей · %d" % [status.total, status.robbed, status.lost]
	_piracy_routes.text = "Сейчас нет рейсов." if status.routes.is_empty() else "\n\n".join(status.routes)
	_piracy_history.text = "Пока нет происшествий." if status.history.is_empty() else "\n".join(status.history)
	var pirate_system: bool = status.haven or not status.base_name.is_empty()
	_piracy_hire.visible = not pirate_system and not status.guards
	_piracy_hire.text = "Охрана на 12 смен · %d кр." % status.price
	_piracy_quote(_piracy_hire, "hire", "", status.price, 0, _piracy_hire.visible and status.can_hire)
	if status.get("blockade", false):
		_piracy_title.text = "Скупщик закрыт"
		_piracy_rules.text = "Дозор опечатал склад. Срок блокады указан в журнале на вкладке «Полиция»."
	elif status.haven:
		_piracy_title.text = "Скупщик краденого"
		_piracy_rules.text = "Налёты и ваши продажи пополняют склад пиратов. Покупки уменьшают запас. Цены в кр. за 1 ед."
	elif pirate_system:
		_piracy_title.text = "Пиратская база · %s" % status.base_name
		_piracy_rules.text = "В этой системе нельзя нанять охрану. Скупщик принимает товары на базе."
	else:
		_piracy_title.text = "Охрана системы"
		_piracy_rules.text = "Охрана действует ещё %s." % _shift_count(status.guard_left) if status.guards else \
			"Охрана снижает риск нападения на грузовые рейсы в этой системе."
		if _piracy_hire.visible and not status.can_hire:
			_piracy_rules.text += " Недостаточно кредитов." if _sim.credits < status.price else " Наём пока недоступен."
	_piracy_loot.visible = status.haven
	var goods: Array = status.loot if status.haven else []
	_piracy_empty.visible = goods.is_empty()
	while _piracy_rows.size() < goods.size():
		_add_piracy_row()
	for i in range(_piracy_rows.size()):
		var item := _piracy_rows[i]
		item.row.visible = i < goods.size()
		if not item.row.visible:
			for button: Button in [item.buy, item.sell]:
				_clear_button_touches(button)
				_piracy_quotes.erase(button)
			continue
		var lot: Dictionary = goods[i]
		item.icon.select(lot.good, _good_accent(lot.good))
		item.title.text = "%s ×%d" % [Economy.good_name(lot.good), lot.stock]
		for side: String in ["buy", "sell"]:
			var price: int = lot[side]
			var button: Button = item[side]
			button.text = "%s · %s" % ["Купить" if side == "buy" else "Продать", str(price) if price > 0 else "—"]
			_piracy_quote(button, side, lot.good, price, lot.stock, price > 0 and lot["can_" + side])
	if not _piracy_pending.is_empty() and not _piracy_pending in _piracy_quotes.values():
		_clear_piracy_prompt("Условия изменились. Проверьте цену и выберите действие заново.")


func _build_supply(lists: VBoxContainer) -> void:
	# Both panels share the existing touch scroll. The left side is always
	# local to this port, while transport and household figures are system-wide.
	_supply_list = _row(lists, 10)
	_supply_list.hide()
	var local := _card(_supply_list, 0.0, true)
	local.add_theme_constant_override("separation", 4)
	local.get_parent().size_flags_stretch_ratio = 1.18
	_supply_cash = _industry_line(local, 20, TEXT)
	_supply_production = _industry_line(local, 17, MINT)
	_supply_totals = _industry_line(local, 16, MUTED)
	_supply_demand = _industry_line(local, 16, MUTED)
	_supply_receipt = _industry_line(local, 16, AMBER)
	_supply_receipt.hide()
	local.add_child(HSeparator.new())
	_label(local, "Закупки порта", 19, TEXT)
	var heading := _row(local, 5)
	_label(heading, "Товар", 15, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for title: String in ["Склад", "Цель", "В пути", "Кр./ед."]:
		_table_cell(heading, title, 15, MUTED).custom_minimum_size.x = 53.0
	_supply_orders = _column(local, 6)
	_supply_empty = _industry_line(_supply_orders, 16, MUTED)
	_supply_empty.text = "Сейчас порту не нужны поставки."
	var system := _card(_supply_list, 0.0, true)
	_label(system, "Перевозки в системе", 20, TEXT)
	_supply_households = _industry_line(system, 16, MUTED)
	_supply_shipments = _industry_line(system, 17, MINT)
	_supply_routes = _column(system, 10)
	_supply_idle = _industry_line(_supply_routes, 16, MUTED)
	_supply_idle.text = "Сейчас в пути нет грузов."
	local.add_child(HSeparator.new())
	_label(local, "Последние события в системе", 19, TEXT)
	_supply_history = _industry_line(local, 16, MUTED)


func _add_supply_order() -> void:
	var button := _button(_supply_orders, "", 50.0)
	button.pressed.connect(_inspect_supply_good.bind(_supply_order_rows.size()))
	var cells := _row(button, 5)
	cells.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cells.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cells.offset_left = 7.0
	var icon := _commodity_icon(cells, 26.0)
	var title := _industry_line(cells, 16, TEXT)
	title.add_theme_constant_override("line_spacing", 0)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var values: Array[Label] = []
	for tint: Color in [TEXT, MUTED, TEXT, MINT]:
		var cell := _table_cell(cells, "", 17, tint)
		cell.custom_minimum_size.x = 53.0
		values.append(cell)
	_supply_order_rows.append({"button": button, "icon": icon, "title": title, "values": values})


func _add_supply_route() -> void:
	var row := _column(_supply_routes, 3)
	row.add_child(HSeparator.new())
	_supply_route_rows.append({"row": row, "path": _industry_line(row, 17, TEXT),
		"cargo": _industry_line(row, 16, AMBER), "result": _industry_line(row, 16, MUTED)})


func _switch_supply() -> void:
	if not is_open() or not _freight_page.visible or not _supply_tab.visible:
		return
	_supply_mode = not _supply_mode
	_piracy_mode = false
	_ledger_mode = false
	_reset_ledger_view()


func _inspect_supply_good(index: int) -> void:
	if not is_open() or not _supply_list.is_visible_in_tree() or not _supply_order_rows[index].button.visible:
		return
	var good: String = _supply_order_rows[index].good
	if not _goods_buttons.has(good):
		return
	_historical = false
	_group = Economy.GOODS.find(good) / Economy.GROUP_SIZE
	_selected_good = good
	_quantity = 1
	_show_page("market")


func _refresh_supply(status: Dictionary) -> void:
	_freight_title.text = "Экономика порта"
	_freight_count.text = "Смен · %d   Следующая через %s" % [status.rounds, _eta(status.next_in)]
	_supply_cash.text = "На счету порта · %d кр." % status.cash
	_supply_production.text = status.production
	_supply_totals.text = "Всего добыто %d ед. · Выпущено %d ед." % [status.mined, status.made]
	_supply_demand.text = "За смену потреблено %d ед. · Не хватило %d ед." % [status.consumed, status.unmet]
	_supply_demand.add_theme_color_override("font_color", AMBER if status.unmet > 0 else MUTED)
	_supply_households.text = "Бюджет жителей системы · %d кр." % status.households
	_supply_shipments.text = "Доставок %d · Чистая прибыль %d кр." % [status.shipments, status.profit]
	_supply_history.text = "Пока нет событий." if status.history.is_empty() else "\n".join(status.history)
	var orders: Array = status.orders
	_supply_empty.visible = orders.is_empty()
	while _supply_order_rows.size() < orders.size():
		_add_supply_order()
	for index in range(_supply_order_rows.size()):
		var widget := _supply_order_rows[index]
		widget.button.visible = index < orders.size()
		if index >= orders.size():
			continue
		var order: Dictionary = orders[index]
		if widget.get("good", "") != order.good:
			_clear_button_touches(widget.button)
		widget.good = order.good
		widget.icon.select(order.good, _good_accent(order.good))
		widget.title.text = Economy.good_name(order.good)
		widget.button.tooltip_text = "Открыть на рынке · %s" % widget.title.text
		widget.values[0].text = str(order.stock)
		widget.values[0].add_theme_color_override("font_color", AMBER if order.stock + order.incoming < order.target else TEXT)
		widget.values[1].text = str(order.target)
		widget.values[2].text = str(order.incoming)
		widget.values[3].text = str(order.price)
	# Prioritise cargo that explains the local incoming column, without
	# changing the dispatch order in the simulation's report.
	var routes: Array[Dictionary] = []
	var others: Array[Dictionary] = []
	for route: Dictionary in status.routes:
		if route.destination == status.port:
			routes.append(route)
		else:
			others.append(route)
	routes.append_array(others)
	_supply_idle.visible = routes.is_empty()
	while _supply_route_rows.size() < routes.size():
		_add_supply_route()
	for index in range(_supply_route_rows.size()):
		var widget := _supply_route_rows[index]
		widget.row.visible = index < routes.size()
		if index >= routes.size():
			continue
		var route: Dictionary = routes[index]
		var source := Sector.site(route.source)
		var destination := Sector.site(route.destination)
		widget.path.text = "№%d %s → №%d %s" % [source.dos_index, source.name, destination.dos_index, destination.name]
		widget.path.add_theme_color_override("font_color", MINT if route.destination == status.port else TEXT)
		widget.cargo.text = "%s · %d ед. · прибытие через %s" % [Economy.good_name(route.good), route.quantity, _eta(route.eta)]
		widget.result.text = "Расходы %d кр. · Прибыль %d кр." % [route.cost, route.profit]


func _build_development(lists: VBoxContainer) -> void:
	_development_list = _column(lists, 10)
	_development_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sides := _row(_development_list, 10)
	for good: String in ["ore", "circuits"]:
		var card := _card(sides, 0.0, true)
		var heading := _row(card, 8)
		_commodity_icon(heading, 28.0).select(good, _good_accent(good))
		var title := _industry_line(heading, 20, TEXT)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_development_rows.append({"title": title, "policy": _industry_line(card, 17, AMBER),
			"balance": _industry_line(card, 17, MINT), "work": _industry_line(card, 16, MUTED)})
	var stations := _card(_development_list, 0.0, true)
	_development_investment = _industry_line(stations, 18, TEXT)
	_development_stations = _industry_line(stations, 16, MUTED)


func _switch_development() -> void:
	if not is_open() or not _freight_page.visible or not _ledger_mode or not _development_button.visible:
		return
	_development_mode = not _development_mode
	_reset_ledger_view()


func _refresh_development() -> void:
	var report: Dictionary = _sim.industrial_development_status()
	var treasuries: Array = _sim.state_finance_status().treasuries
	_freight_title.text = "Экономика фракций"
	_freight_count.text = "Смен завершено · %d" % int(report.rounds)
	if is_finite(float(report.next_at)):
		_freight_count.text += "   Следующая через %s" % _eta(float(report.next_at) - _sim.orbit_time)
	for button: Button in _ledger_buttons.values():
		button.set_pressed_no_signal(false)
	for id in range(_development_rows.size()):
		var row := _development_rows[id]
		var account: Dictionary = treasuries[id]
		row.title.text = str(account.name)
		row.policy.text = str(report.mine_label if id == 0 else report.factory_label)
		row.balance.text = "Казна · %d кр.\nДоход промышленности · %d кр." % [
			int(account.balance), int(account.industrial_income)]
	_development_rows[0].work.text = "Добыто руды · %d ед. за %d кр.\nМастерские использовали %d микросхем на сумму %d кр." % [
		int(report.mined), int(report.mine_cost), int(report.consumed), int(report.retail_sales)]
	_development_rows[1].work.text = "Выпущено микросхем · %d ед.\nПродано приборов · %d ед.\nВыручка от приборов · %d кр." % [
		int(_industry_status().get("produced", 0)), int(report.local_sales), int(report.device_revenue)]
	var stations: Array = report.get("upgrades", [])
	_development_investment.text = "Модернизация станций · %d" % stations.size()
	if report.has("investment_cost"):
		_development_investment.text += "   Вложено %d кр." % (stations.size() * int(report.investment_cost))
	var details := PackedStringArray()
	for station: Dictionary in stations:
		var owner: Dictionary = treasuries[int(station.owner)]
		details.append("«%s» · %s · %s" % [_sim.target_name(int(station.port)), owner.name, _sim.calendar_stamp(float(station.epoch))])
	_development_stations.text = "Станции пока не модернизированы." if details.is_empty() else "\n".join(details)


func _add_freight_row() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, BORDER, 11, 15))
	panel.custom_minimum_size.y = 152.0
	_freight_list.add_child(panel)
	var content := _column(panel, 6)
	var header := _row(content, 14)
	var name := _label(header, "", 22, TEXT)
	name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var state := _label(header, "", 17, MINT)
	var route := _label(content, "", 19, MUTED)
	route.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var manifest := _row(content, 10)
	var icon := _commodity_icon(manifest, 30.0)
	var cargo := _label(manifest, "", 19, TEXT)
	cargo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eta := _label(manifest, "", 18, AMBER)
	var progress := ProgressBar.new()
	progress.min_value = 0.0
	progress.max_value = 1.0
	progress.show_percentage = false
	progress.custom_minimum_size.y = 5.0
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	progress.add_theme_stylebox_override("background", _style(Color("172e3a"), Color("172e3a"), 2, 0))
	progress.add_theme_stylebox_override("fill", _style(Color("70bfb0"), Color("70bfb0"), 2, 0))
	content.add_child(progress)
	var delivered := _label(content, "", 15, MUTED)
	delivered.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var accounts := _label(content, "", 15, MUTED)
	accounts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	accounts.hide()
	_freight_rows.append({"panel": panel, "name": name, "state": state, "route": route, "icon": icon, "cargo": cargo,
		"eta": eta, "progress": progress, "delivered": delivered, "accounts": accounts})


func _refresh_freight_page() -> void:
	var piracy: Dictionary = {}
	if Sector.is_dos_site(_sim.docked) and _sim.has_method("piracy_status"):
		piracy = _sim.piracy_status()
	_piracy_tab.visible = piracy.get("available", false)
	if _piracy_mode and not _piracy_tab.visible:
		_clear_piracy_prompt()
		_piracy_mode = false
	_piracy_tab.set_pressed_no_signal(_piracy_mode)
	_piracy_list.visible = _piracy_mode
	var supply: Dictionary = {}
	if Sector.is_dos_site(_sim.docked) and _sim.has_method("supply_status"):
		supply = _sim.supply_status()
	_supply_tab.visible = supply.get("available", false) and supply.get("port", -1) == _sim.docked
	_supply_mode = _supply_mode and _supply_tab.visible
	_supply_tab.set_pressed_no_signal(_supply_mode)
	_supply_list.visible = _supply_mode
	_ledger_tab.visible = _sim.has_method("industrial_ledger_status")
	_ledger_mode = _ledger_mode and _ledger_tab.visible
	_ledger_tab.text = "К рейсам" if _ledger_mode else "Реестр"
	_freight_title.text = "Торговый реестр" if _ledger_mode else "Грузовые корабли порта"
	_freight_list.visible = not _ledger_mode and not _supply_mode and not _piracy_mode
	_freight_note.visible = _freight_list.visible
	_ledger_filters.visible = _ledger_mode
	_development_button.visible = _sim.has_method("industrial_development_status") and _sim.has_method("state_finance_status")
	_development_button.text = "Фракции" if _supply_tab.visible else "Экономика"
	_development_mode = _ledger_mode and _development_button.visible and _development_mode
	_development_button.set_pressed_no_signal(_development_mode)
	_development_list.visible = _development_mode
	_ledger_list.visible = _ledger_mode and not _development_mode
	_ledger_copy.visible = not _development_mode
	if _piracy_mode:
		_refresh_piracy(piracy)
	elif _supply_mode:
		_refresh_supply(supply)
	elif _development_mode:
		_refresh_development()
	elif _ledger_mode:
		_refresh_ledger()
	else:
		_ledger_message.hide()
		_refresh_freight()


func _switch_ledger() -> void:
	if not is_open() or not _freight_page.visible or not _ledger_tab.visible:
		return
	_supply_mode = false
	_piracy_mode = false
	_ledger_mode = not _ledger_mode
	_reset_ledger_view()


func _select_ledger_filter(kind: String) -> void:
	if not is_open() or not _freight_page.visible or not _ledger_mode or not _ledger_buttons.has(kind):
		return
	_ledger_filter = kind
	_development_mode = false
	_reset_ledger_view()


func _reset_ledger_view() -> void:
	_touches.clear()
	_clear_piracy_prompt()
	_reset_scroll_drag()
	_freight_scroll.scroll_vertical = 0
	_ledger_message.hide()
	_refresh_freight_page()


func _add_ledger_row() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(PANEL, BORDER, 9, 12))
	_ledger_list.add_child(panel)
	var content := _column(panel, 5)
	var heading := _row(content, 10)
	var title := _label(heading, "", 19, TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var date := _label(heading, "", 15, MUTED)
	var route := _industry_line(content, 16, MUTED)
	var payment := _industry_line(content, 16, MINT)
	_ledger_rows.append({"panel": panel, "title": title, "date": date, "route": route, "payment": payment})


func _refresh_ledger() -> void:
	var status: Dictionary = _sim.industrial_ledger_status(_ledger_filter)
	var rows: Array = status.get("rows", [])
	_freight_count.text = "%d · Оборот %d кр. · Пошлины %d кр." % [rows.size(), int(status.get("gross", 0)), int(status.get("duty", 0))]
	_ledger_empty.visible = rows.is_empty()
	_ledger_copy.disabled = rows.is_empty() or not _sim.has_method("industrial_ledger_csv")
	for kind: String in _ledger_buttons:
		_ledger_buttons[kind].set_pressed_no_signal(kind == _ledger_filter)
	while _ledger_rows.size() < rows.size():
		_add_ledger_row()
	for index in range(_ledger_rows.size()):
		var widgets := _ledger_rows[index]
		widgets.panel.visible = index < rows.size()
		if index >= rows.size():
			continue
		var receipt: Dictionary = rows[index]
		widgets.title.text = "%s · %d ед. · %s" % [
			Economy.good_name(str(receipt.get("good", ""))), int(receipt.get("lot", 0)), str(receipt.get("actor_name", ""))]
		widgets.date.text = str(receipt.get("stamp", ""))
		widgets.route.text = "%s → %s" % [str(receipt.get("source_name", "")), str(receipt.get("destination_name", ""))]
		widgets.payment.text = "Оплата %d кр. · пошлина %d кр. · перевозчику %d кр." % [
			int(receipt.get("gross", 0)), int(receipt.get("duty", 0)), int(receipt.get("net", 0))]


func _copy_ledger() -> void:
	if not is_open() or not _freight_page.visible or not _ledger_mode or _development_mode or _ledger_copy.disabled:
		return
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(_sim.industrial_ledger_csv(_ledger_filter))
		_ledger_message.text = "CSV скопирован."
	else:
		_ledger_message.text = "Буфер обмена недоступен."
	_ledger_message.show()


func _refresh_freight() -> void:
	var port := int(_sim.docked)
	var statuses: Array[Dictionary] = []
	var local: Array[Dictionary] = []
	for service: Dictionary in _sim.freight_status(port):
		if service.has("export") or service.id == Freight.LUNAR_ROUTE_ID:
			statuses.append(service)
		else:
			local.append(service)
	statuses.append_array(local)
	_freight_count.text = "%d корабля" % statuses.size() if statuses.size() in [2, 3, 4] else "%d корабль" % statuses.size() if statuses.size() == 1 else "%d кораблей" % statuses.size()
	_freight_empty.visible = statuses.is_empty()
	while _freight_rows.size() < statuses.size():
		_add_freight_row()
	for i in range(_freight_rows.size()):
		var widgets: Dictionary = _freight_rows[i]
		widgets.panel.visible = i < statuses.size()
		if i >= statuses.size():
			continue
		var status: Dictionary = statuses[i]
		var travelling := bool(status.in_transit)
		var interstellar := bool(status.get("interstellar", false))
		widgets.name.text = str(status.name)
		var phase_label := "В пути" if travelling else "Стоянка"
		if interstellar:
			phase_label = str(INTERSTELLAR_PHASES.get(str(status.get("visual_phase", "")), phase_label))
		if status.id == Freight.LUNAR_ROUTE_ID:
			var direction := "В этот порт" if int(status.destination) == port else "Из этого порта"
			phase_label = "%s · %s" % [direction, phase_label]
		widgets.state.text = phase_label
		widgets.state.add_theme_color_override("font_color", MINT if travelling else AMBER)
		widgets.route.text = "%s  →  %s" % [_freight_port_name(int(status.origin), interstellar), _freight_port_name(int(status.destination), interstellar)]
		var good := str(status.good)
		var amount := int(status.amount)
		widgets.icon.visible = amount > 0
		widgets.icon.select(good, ACCENTS.get(good, MUTED))
		widgets.cargo.text = "%s · %d ед. на борту" % [Economy.good_name(good), amount] if amount > 0 else "На борту нет груза"
		widgets.eta.text = "Прибытие через %s" % _eta(float(status.arrival_eta)) if travelling else "Вылет %s · прибытие %s" % [_eta(float(status.departure_eta)), _eta(float(status.arrival_eta))]
		widgets.eta.show()
		widgets.progress.value = clampf(float(status.progress), 0.0, 1.0)
		widgets.progress.visible = travelling
		var export: Dictionary = status.get("export", {})
		widgets.accounts.visible = not export.is_empty()
		if not export.is_empty():
			_refresh_export_freight(widgets, status, export)
			continue
		var last_port := int(status.last_port)
		var last_good := str(status.last_good)
		var last_delivered := int(status.last_delivered)
		var where: String = "здесь" if last_port == int(_sim.docked) else _freight_port_name(last_port, interstellar) if last_port >= 0 else ""
		if last_port < 0:
			widgets.delivered.text = "Первое прибытие ещё впереди."
		elif last_good.is_empty():
			widgets.delivered.text = "В последнем прибытии груз не разгружался."
		elif last_delivered > 0:
			widgets.delivered.text = "Последняя разгрузка (%s): +%d ед. · %s" % [where, last_delivered, Economy.good_name(last_good)]
		else:
			widgets.delivered.text = "Последняя разгрузка (%s): склад заполнен, груз остался на борту." % where


func _refresh_export_freight(widgets: Dictionary, service: Dictionary, export: Dictionary) -> void:
	var phase := str(export.phase)
	widgets.state.text = str(EXPORT_PHASES.get(phase, widgets.state.text))
	widgets.eta.visible = phase in ["in_transit", "scheduled"]
	widgets.progress.visible = phase == "in_transit"
	if phase == "scheduled":
		widgets.eta.text = "Вылет через %s" % _eta(float(service.departure_eta))
	widgets.icon.show()
	var carrying := int(service.amount) > 0
	if not carrying:
		widgets.cargo.text = "%s · партия %d ед." % [Economy.good_name(str(service.good)), int(export.lot)]
	var details := PackedStringArray()
	if carrying:
		details.append("Закупка %d кр. · Зарезервировано %d кр." % [int(export.loaded_cost), int(export.reserved)])
		var duty := int(export.get("reserved_duty", 0))
		if duty > 0:
			details.append("В резерве учтена пошлина %d кр." % duty)
	elif int(service.last_delivered) > 0:
		details.append("Разгружено %d ед. · Оплачено %d кр." % [int(service.last_delivered), int(export.last_payment)])
		var duty := int(export.get("last_duty", 0))
		if duty > 0:
			var net := int(export.get("last_net", int(export.last_payment) - duty))
			details.append("Из оплаты · перевозчику %d кр. · пошлина %d кр." % [net, duty])
	if not carrying and int(export.quote_cost) > 0 and int(export.quote_sale) > 0:
		var price := "Цена партии · закупка %d кр. · продажа %d кр." % [int(export.quote_cost), int(export.quote_sale)]
		var duty_estimate := int(export.get("quote_duty", 0))
		if duty_estimate > 0:
			price += " · в т. ч. пошлина %d кр." % duty_estimate
		price += " · маржа %d кр." % (int(export.quote_sale) - duty_estimate - int(export.quote_cost))
		details.append(price)
	var reason := str(export.get("reason", ""))
	if not reason.is_empty():
		details.append(reason)
	widgets.delivered.text = "\n".join(details)
	widgets.accounts.text = "%s %d ед. · %s %d ед. · Доступно покупателю %d кр." % [
		_sim.target_name(int(service.origin)), int(export.source_stock), _sim.target_name(int(service.destination)),
		int(export.destination_stock), int(export.buyer_available)]


func _freight_port_name(port: int, interstellar: bool) -> String:
	var name: String = _sim.target_name(port)
	if not interstellar:
		return name
	var system := Sector.system_of_site(port)
	return "%s · %s" % [Sector.system(system).name, name] if system >= 0 else name


static func _eta(seconds: float) -> String:
	var total := maxi(0, ceili(seconds))
	return "%d:%02d" % [total / 60, total % 60]


func _build_industry() -> void:
	var order := _card(_industry_page, 290.0, true)
	var heading := _row(order, 10)
	_label(heading, "Заказ пилота", 23, TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_tab = _button(heading, "Энергоячейки", 44.0)
	_power_tab.pressed.connect(_switch_industry_mode.bind(true))
	_industry_route = _industry_line(order, 16, MUTED)
	var shipment := _row(order, 8)
	_commodity_icon(shipment, 30.0).select("ore", _good_accent("ore"))
	_industry_manifest = _industry_line(shipment, 17, TEXT)
	_industry_manifest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_industry_payment = _industry_line(order, 16, MINT)
	_industry_notice = _industry_line(order, 16, MUTED)
	_spacer(order)
	var actions := _row(order, 8)
	for action: String in ["accept", "route", "deliver"]:
		var caption: String = {"accept": "Принять заказ", "route": "К порту сбыта", "deliver": "Сдать руду"}[action]
		var button := _button(actions, caption, 48.0, true)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_request_industry_action.bind(action))
		_industry_buttons[action] = button
	var factory := _card(_industry_page, 270.0, true)
	_label(factory, "Завод Велара", 23, TEXT)
	_industry_factory = _industry_line(factory, 18, TEXT)
	_industry_warehouse = _industry_line(factory, 16, MUTED)
	_industry_treasury = _industry_line(factory, 17, MINT)
	_industry_carrier = _industry_line(factory, 16, TEXT)


func _build_power_tender() -> void:
	var order := _card(_power_page, 350.0, true)
	order.add_theme_constant_override("separation", 6)
	var heading := _row(order, 10)
	_label(heading, "Заказ на энергоячейки", 22, TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ore_tab = _button(heading, "Руда", 44.0)
	_ore_tab.pressed.connect(_switch_industry_mode.bind(false))
	_power_route = _industry_line(order, 16, MUTED)
	var shipment := _row(order, 8)
	_commodity_icon(shipment, 30.0).select("power_cells", _good_accent("power_cells"))
	_power_manifest = _industry_line(shipment, 17, TEXT)
	_power_manifest.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_power_payment = _industry_line(order, 16, MINT)
	_power_notice = _industry_line(order, 16, MUTED)
	_spacer(order)
	var actions := _row(order, 8)
	var captions := {"accept": "Принять заказ", "route": "К порту", "deliver": "Сдать груз", "cancel": "Отказаться"}
	for action: String in captions:
		var button := _button(actions, str(captions[action]), 48.0, action != "cancel")
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(_request_power_tender_action.bind(action))
		_power_buttons[action] = button
	var market := _card(_power_page, 270.0, true)
	market.add_theme_constant_override("separation", 6)
	_label(market, "Снабжение завода", 23, TEXT)
	_power_market = _industry_line(market, 17, TEXT)
	_power_budget = _industry_line(market, 16, MINT)
	_power_target = _industry_line(market, 16, MUTED)


func _switch_industry_mode(power: bool) -> void:
	if is_open() and (_industry_page.visible or _power_page.visible):
		_power_mode = power
		_show_page("industry")


static func _industry_line(parent: Container, font: int, tint: Color) -> Label:
	var label := _label(parent, "", font, tint)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


func _industry_status() -> Dictionary:
	return _sim.interstate_industry_status() if _sim != null and _sim.has_method("interstate_industry_status") else {}


func _power_status() -> Dictionary:
	return _sim.pilot_power_tender_status() if _sim != null and _sim.has_method("pilot_power_tender_status") else {}


func _refresh_power_tender(status: Dictionary) -> void:
	var phase := str(status.get("phase", "open"))
	var active := phase == "in_transit"
	var target := str(status.get("target_name", ""))
	var net := int(status.get("net", 0))
	var source_cost := int(status.get("source_cost", 0))
	_power_route.text = "%s → %s" % [str(status.get("source_name", "")), str(status.get("destination_name", ""))]
	_power_manifest.text = "Партия %d ед. · в трюме %d" % [int(status.get("lot", 0)), int(status.get("owned_power", 0))]
	_power_payment.text = "К получению %d кр.\nСумма %d кр. · пошлина %d кр." % [net, int(status.get("gross", 0)), int(status.get("duty", 0))]
	_power_notice.text = str(POWER_TENDER_PHASES.get(phase, "Заказ"))
	if active:
		_power_notice.text += " · осталось %s" % _eta(float(status.get("eta", 0.0)))
	var reason := str(status.get("reason", ""))
	if not reason.is_empty():
		_power_notice.text += "\n" + reason
	_power_market.text = "У поставщика %d ед.\nНа заводе %d ед." % [int(status.get("source_stock", 0)), int(status.get("factory_power", 0))]
	if source_cost > 0:
		_power_market.text += "\nЗакупка партии %d кр. · после закупки %d кр." % [source_cost, net - source_cost]
	_power_budget.text = "Бюджет покупателя %d кр.\nЗарезервировано %d кр." % [int(status.get("buyer_balance", 0)), int(status.get("reserved", 0))]
	_power_target.visible = active and not target.is_empty()
	_power_target.text = "Курс · %s" % target
	for action: String in _power_buttons:
		var button := _power_buttons[action]
		var quote := _power_quote(status, action)
		_update_order_quote(_power_quotes, action, quote, button)
		button.disabled = not bool(quote[0])
		match action:
			"accept": button.visible = not active
			"route": button.visible = active and bool(quote[0])
			"deliver": button.visible = active and int(_sim.docked) == int(status.get("destination", -1))
			"cancel": button.visible = active


func _power_quote(status: Dictionary, action: String) -> Array:
	return [bool(status.get("can_" + action, false)), int(_sim.docked), status.get("phase", ""),
		status.get("id", 0), status.get("target", -1), status.get("deadline", -1.0), status.get("buyer_available", 0),
		status.get("reserved", 0), status.get("lot", 0), status.get("gross", 0), status.get("duty", 0), status.get("owned_power", 0)]


func _request_power_tender_action(action: String) -> void:
	if not is_open() or not _power_page.visible or not _power_buttons.has(action):
		return
	var status := _power_status()
	var quote := _power_quote(status, action)
	if not bool(status.get("visible", not status.is_empty())) or not bool(quote[0]) or _power_quotes.get(action, []) != quote:
		refresh()
		return
	pilot_power_tender_requested.emit(action)
	refresh()


func _update_order_quote(quotes: Dictionary[String, Array], action: String, quote: Array, button: Button) -> void:
	if quotes.get(action, []) == quote:
		return
	_clear_button_touches(button)
	quotes[action] = quote


func _clear_button_touches(button: Button) -> void:
	for finger: int in _touches.keys():
		if _touches[finger] == button:
			_touches.erase(finger)


func _refresh_industry(status: Dictionary) -> void:
	var phase := str(status.get("phase", "open"))
	var source := str(status.get("source_name", "Гелион"))
	var destination := str(status.get("destination_name", "Велар"))
	var quantity := int(status.get("quantity", 0))
	_industry_route.text = "%s → %s" % [source, destination]
	_industry_manifest.text = "Руда · %d ед. · в трюме %d" % [quantity, int(status.get("owned_ore", 0))]
	_industry_payment.text = "К получению %d кр.\nСумма %d кр. · пошлина %d кр." % [
		int(status.get("net", 0)), int(status.get("gross", 0)), int(status.get("duty", 0))]
	var reason := str(status.get("reason", ""))
	_industry_notice.text = str(INDUSTRY_ORDER_PHASES.get(phase, "Заказ"))
	if not reason.is_empty():
		_industry_notice.text += "\n" + reason
	var eta := float(status.get("eta", -1.0))
	var factory_phase := str(status.get("factory_phase", "inactive"))
	_industry_factory.text = str(INDUSTRY_FACTORY_PHASES.get(factory_phase, status.get("factory_reason", "Производство")))
	if eta > 0.0:
		_industry_factory.text += " · %s" % _eta(eta)
	_industry_warehouse.text = "Руда у завода %d ед.\nЭнергоячейки в порту %d ед.\nМикросхемы в порту %d ед. · выпущено %d ед." % [
		int(status.get("ore", 0)), int(status.get("power", 0)), int(status.get("circuits", 0)), int(status.get("produced", 0))]
	_industry_treasury.text = "Казна Веларской лиги · %d кр." % int(status.get("treasury", 0))
	_refresh_industry_carrier(status.get("npc", {}))
	for action: String in _industry_buttons:
		var button := _industry_buttons[action]
		var quote := _industry_quote(status, action)
		_update_order_quote(_industry_quotes, action, quote, button)
		var available := bool(quote[0])
		button.disabled = not available
		match action:
			"accept": button.visible = phase == "open" or available
			"route": button.visible = phase == "in_transit" and available
			"deliver": button.visible = phase == "in_transit" and int(_sim.docked) == int(status.get("destination", -1))


func _refresh_industry_carrier(carrier: Dictionary) -> void:
	var phase := str(carrier.get("phase", "inactive"))
	_industry_carrier.visible = phase != "inactive"
	if not _industry_carrier.visible:
		return
	var name := str(carrier.get("name", "Грузовик"))
	var loaded := int(carrier.get("loaded", 0))
	var eta := float(carrier.get("eta", -1.0))
	var reason := str(carrier.get("reason", INDUSTRY_CARRIER_PHASES.get(phase, "")))
	if loaded > 0:
		var source := str(carrier.get("source_name", ""))
		_industry_carrier.text = "%s · руда %d ед." % [name, loaded]
		if not source.is_empty():
			_industry_carrier.text += "\n" + source
		if phase == "in_transit" and eta > 0.0:
			_industry_carrier.text += " · %s" % _eta(eta)
	elif int(carrier.get("completed", 0)) > 0:
		_industry_carrier.text = "%s · рейсов выполнено %d" % [name, int(carrier.completed)]
	else:
		_industry_carrier.text = name
	if phase == "scheduled" and eta > 0.0:
		reason = "Отправление через %s" % _eta(eta)
	if not reason.is_empty():
		_industry_carrier.text += "\n" + reason


func _industry_quote(status: Dictionary, action: String) -> Array:
	var quote := [bool(status.get("can_" + action, false)), int(_sim.docked), status.get("phase", ""),
		status.get("id", 0), status.get("source", -1), status.get("destination", -1)]
	if action in ["accept", "deliver"]:
		quote.append_array([status.get("quantity", 0), status.get("gross", 0), status.get("duty", 0), status.get("net", 0)])
	if action == "deliver":
		quote.append(status.get("owned_ore", 0))
	return quote


func _request_industry_action(action: String) -> void:
	if not is_open() or not _industry_page.visible or not _industry_buttons.has(action):
		return
	var status := _industry_status()
	var quote := _industry_quote(status, action)
	if not bool(status.get("visible", not status.is_empty())) or not bool(quote[0]) or _industry_quotes.get(action, []) != quote:
		refresh()
		return
	interstate_industry_requested.emit(action)
	refresh()


func _toggle_historical() -> void:
	if not is_open() or _hidden_market or not Sector.is_dos_site(_sim.docked):
		return
	_touches.clear()
	_historical = not _historical
	_group = 0
	_quantity = 1
	_selected_good = "water" if _historical else "ore"
	show_trade_receipt("")
	refresh()


func _transfer_drive() -> void:
	if is_open() and _move_fuel.is_visible_in_tree() and _sim.can_transfer_drive_cargo(_selected_good, _quantity):
		_touches.clear()
		trade_requested.emit(_selected_good, "transfer", _quantity, false)
		refresh()


func _refresh_market() -> void:
	var contact: Dictionary = _sim.market_contact()
	var displayed: Array = contact.get("goods", []) if _hidden_market else Economy.goods_for_group(_group)
	_historical_goods.visible = not _hidden_market and Sector.is_dos_site(_sim.docked)
	var original := _historical and _historical_goods.visible
	_historical_goods.text = "Обычный рынок" if original else "Рынок DOS"
	if original:
		displayed = Economy.DosTrade.ITEMS.slice(_group * Economy.GROUP_SIZE, (_group + 1) * Economy.GROUP_SIZE)
	if displayed.is_empty():
		_show_page("market")
		return
	if _selected_good not in displayed:
		_selected_good = displayed[0]
		_quantity = 1
	_group_name.text = str(contact.name) if _hidden_market else "%s · %d/%d" % [Economy.GROUPS[_group], _group + 1, Economy.GROUPS.size()]
	if original:
		_group_name.text = "DOS · %d/%d" % [_group + 1, Economy.GROUPS.size()]
	_previous_group.visible = not _hidden_market
	_next_group.visible = not _hidden_market
	_previous_group.disabled = _group == 0
	_next_group.disabled = _group == Economy.GROUPS.size() - 1
	var local: Dictionary = _sim.market_profile(int(_sim.docked))
	_market_profile.text = "Отдельный склад. Сделки могут сорваться при проверке." if _hidden_market else \
		"%s · склад и спрос меняют цену · риск %d" % [local.get("label", "Порт"), int(local.get("risk", 0))]
	# Eight shared cargo IDs have different positions in the two lists.
	var first := _market_profile.get_index() - _goods_buttons.size()
	for i in range(displayed.size()):
		var button: Button = _goods_buttons[displayed[i]]
		if button.get_index() != first + i:
			button.get_parent().move_child(button, first + i)
	for good: String in _goods_buttons:
		_goods_buttons[good].visible = good in displayed
		if good not in displayed:
			continue
		var buy: Dictionary = _sim.market_quote(good, "buy", 1, _hidden_market)
		var sell: Dictionary = _sim.market_quote(good, "sell", 1, _hidden_market)
		_goods_names[good].text = Economy.DosTrade.title(good) if original else Economy.good_name(good)
		var labels := _goods_labels[good]
		labels[0].text = str(buy.stock) if buy.listed else "—"
		labels[1].text = str(buy.owned)
		labels[2].text = "%d кр." % int(buy.unit) if buy.listed else "—"
		labels[3].text = "%d кр." % int(sell.unit) if sell.listed else "—"
		_goods_names[good].add_theme_color_override("font_color", AMBER if int(buy.allowance) >= 0 else TEXT)
		_goods_buttons[good].tooltip_text = "Лимит: %d ед. · в трюме %d" % [buy.allowance, buy.owned] if int(buy.allowance) >= 0 else ""
		_goods_buttons[good].set_pressed_no_signal(good == _selected_good)
	var capacity := mini(int(_sim.mining.cargo_capacity), Economy.MAX_HIDDEN_STOCK) if _hidden_market else int(_sim.mining.cargo_capacity)
	_quantity = clampi(_quantity, 1, capacity)
	var buy: Dictionary = _sim.market_quote(_selected_good, "buy", _quantity, _hidden_market)
	var sell: Dictionary = _sim.market_quote(_selected_good, "sell", _quantity, _hidden_market)
	_selection_icon.select(_selected_good, _good_accent(_selected_good))
	_selection_title.text = Economy.DosTrade.title(_selected_good) if original else Economy.good_name(_selected_good)
	_product_use.text = Economy.DosTrade.note(buy.dos) if original else Economy.good_use(_selected_good)
	_move_fuel.visible = original and _selected_good in ["military_fuel", "radioactives"] and _sim.ship.military_drive
	if _move_fuel.visible:
		_move_fuel.text = ("В бак · по 1 ед." if _sim.ship.dos_model >= 15 else "В бак · по 10 ед.") if _selected_good == "military_fuel" else "Из привода в трюм"
		_move_fuel.disabled = not _sim.can_transfer_drive_cargo(_selected_good, _quantity)
	_product_use.visible = not _product_use.text.is_empty()
	_refresh_customs(buy, sell)
	_quantity_label.text = "%d ед." % _quantity
	_minus_button.disabled = _quantity <= 1
	_plus_button.disabled = _quantity >= capacity
	_buy_max_button.disabled = _limit("buy") < 1
	_sell_max_button.disabled = _limit("sell") < 1
	_quote(_buy_button, _buy_hint, "Принять за плату" if buy.cost < 0 else "Купить", buy)
	_quote(_sell_button, _sell_hint, "Сдать на утилизацию" if sell.cost < 0 else "Продать", sell)


func _refresh_customs(buy: Dictionary, sell: Dictionary) -> void:
	if _hidden_market:
		_customs_rule.visible = true
		_customs_rule.add_theme_color_override("font_color", AMBER)
		_customs_rule.text = "Риск срыва · покупка %d%%, продажа %d%%. Излишек могут изъять и оштрафовать." % [buy.risk, sell.risk]
		return
	if (_selected_good != "medical" or _historical) and int(buy.allowance) >= 0:
		_customs_rule.visible = true
		_customs_rule.add_theme_color_override("font_color", AMBER)
		_customs_rule.text = "Ввоз запрещён." if buy.allowance == 0 else "Лимит на борту · %d ед. В трюме %d ед." % [buy.allowance, buy.owned]
		return
	var customs: Dictionary = _sim.customs_status()
	var authority := int(customs.get("authority", -1))
	var allowance := int(customs.get("medical_allowance", -1))
	var aboard := int(customs.get("medical_aboard", 0))
	var restricted := authority >= 0 and allowance >= 0
	var medicine_selected := _selected_good == "medical"
	var authority_name := str(customs.get("authority_name", ""))
	_medical_name.add_theme_color_override("font_color", AMBER if restricted else TEXT)
	_goods_buttons["medical"].tooltip_text = "Лимит медикаментов · %d ед. В трюме %d ед." % [allowance, aboard] if restricted else ""
	_customs_rule.visible = restricted or (authority >= 0 and medicine_selected)
	_customs_rule.add_theme_color_override("font_color", AMBER if restricted else MUTED)
	if restricted:
		_customs_rule.text = "%s допускает до %d ед. медикаментов для личного пользования.\nВ трюме %d ед." % [authority_name, allowance, aboard]
	else:
		_customs_rule.text = "%s · свободная торговля медикаментами." % authority_name if _customs_rule.visible else ""


func _refresh_courier() -> void:
	var offer: Dictionary = _sim.courier_offer()
	var progress: Dictionary = _sim.contract_itinerary()
	var active: bool = _sim.contract_stage == 1 and not progress.is_empty()
	var route := progress if active or offer.is_empty() else offer
	var known := not route.is_empty()
	var completed := known and bool(route.get("completed", false))
	var expired := known and bool(route.get("expired", false))
	var duration := float(route.get("duration", 0.0))
	var delivery_here: bool = active and duration > 0.0 and _sim.docked == _sim.contract_destination
	var leg := int(route.get("leg", -1)) if active else -1
	var destinations: Array = route.stops if known else []
	var stops: Array = [route.origin] + destinations if known else []
	var intermediate := active and leg + 1 < destinations.size()
	var shared_deadline := duration > 0.0 and destinations.size() > 1
	var origin_system := Sector.system_of_site(int(route.origin)) if known else -1
	var interstellar := duration > 0.0 and destinations.any(func(site: int) -> bool: return Sector.system_of_site(site) != origin_system)
	for index in range(_route_rows.size()):
		var row := _route_rows[index]
		row.visible = index < stops.size()
		if not row.visible:
			continue
		var current := index == leg + 1 and active
		var visited := completed or (active and index <= leg)
		row.add_theme_stylebox_override("panel", _style(Color("153b41") if current else Color("112631"), MINT if current else BORDER, 9, 12))
		_route_names[index].text = _freight_port_name(int(stops[index]), interstellar)
		var step := "Отправление" if index == 0 else "Финиш" if index == stops.size() - 1 else "Остановка %d" % index
		if current:
			step += " · Следующая цель"
		elif visited:
			step += " · Пройдено"
		_route_steps[index].text = step
		_route_steps[index].add_theme_color_override("font_color", MINT if current else MUTED)
	_courier_title.text = str(route.title) if known else "Нет рейсов из этого порта"
	_courier_cargo.text = "Груз · %s" % str(route.cargo) if known else ""
	_courier_reward.text = "%s %d кр." % ["Выплачено" if completed else "Оплата", int(route.reward)] if known else ""
	if expired:
		_courier_reward.text = "Без выплаты"
	_courier_time.visible = duration > 0.0 and not completed
	if _courier_time.visible:
		var remaining := ceili(float(route.get("remaining", 0.0)))
		if expired:
			_courier_time.text = "Срок истёк"
		elif active:
			_courier_time.text = "Осталось · %d с" % remaining
		else:
			_courier_time.text = "%s · %d с" % ["Общий срок рейса" if shared_deadline else "На доставку", ceili(duration)]
		_courier_time.add_theme_color_override("font_color", AMBER if expired or (active and remaining <= 60) else MUTED)
	_courier_button.disabled = _sim.contract_stage == 1 or offer.is_empty() or not offer.get("allowed", false)
	_courier_button.text = "Рейс принят" if active else "Взять рейс"
	if delivery_here:
		_courier_button.text = "Отметить прибытие" if intermediate else "Сдать груз"
		_courier_button.disabled = not _can_deliver_courier(route)
		_courier_hint.text = "После отметки летите в порт «%s». Срок рейса сохраняется." % _sim.target_name(int(destinations[leg + 1])) if intermediate \
			else "Оплата после сдачи груза."
	elif active and duration > 0.0:
		_courier_hint.text = ("Отметьте прибытие в порту «%s»." if intermediate else "Передайте груз в порту «%s».") % _sim.target_name(_sim.contract_destination)
	elif active:
		_courier_hint.text = "Этап %d из %d. Отметьте прибытие на панели полёта." % [leg + 1, stops.size() - 1]
	elif _sim.contract_stage == 1:
		_courier_hint.text = "Сначала завершите текущую доставку."
	elif not str(offer.get("access_hint", "")).is_empty():
		_courier_hint.text = str(offer.access_hint)
	elif progress.get("completed", false) and float(progress.get("duration", 0.0)) > 0.0 and int(progress.stops.back()) == int(_sim.docked):
		_courier_hint.text = "Доставка принята. Выплачено %d кр." % int(progress.reward)
	elif known and not completed and not expired:
		_courier_hint.text = "Оплата после последней остановки."
	else:
		_courier_hint.text = ""


func _quote(button: Button, hint: Label, verb: String, quote: Dictionary) -> void:
	button.disabled = not quote.ok
	button.text = "%s · %d кр." % [verb, absi(int(quote.cost))] if quote.listed else verb
	hint.text = str(quote.reason) if button.disabled else ""


func _limit(side: String) -> int:
	return int(_sim.market_limit(_selected_good, side, _hidden_market))


func _change_group(step: int) -> void:
	if not is_open() or _hidden_market or not _market_page.visible:
		return
	_touches.clear()
	_group = clampi(_group + step, 0, Economy.GROUPS.size() - 1)
	refresh()


func _select_good(good: String) -> void:
	if is_open() and _goods_buttons.has(good):
		_touches.clear()
		_selected_good = good
		_quantity = 1
		refresh()


func _change_quantity(step: int) -> void:
	if is_open():
		_touches.clear()
		_quantity += step
		refresh()


func _max_quantity(side: String) -> void:
	if is_open():
		_touches.clear()
		_quantity = maxi(1, _limit(side))
		refresh()


func _trade(side: String) -> void:
	if is_open() and _sim.market_quote(_selected_good, side, _quantity, _hidden_market).ok:
		_touches.clear()
		trade_requested.emit(_selected_good, side, _quantity, _hidden_market)


static func _good_accent(good: String) -> Color:
	match good:
		"water": return Color("57c4ff")
		"oxygen": return Color("abddff")
		"military_fuel", "grain", "precious", "radioactives": return Color("ffd16e")
		"meat", "battle_weapons", "hand_weapons": return Color("f27362")
		"synthetic_meat": return Color("ce7499")
		"nerve_gas", "fertilizer": return Color("adf067")
		"gems", "alien_artefacts": return Color("b497ff")
		"skins", "liquor", "farm_machinery": return Color("f8ac65")
	var group := clampi(Economy.GOODS.find(good) / Economy.GROUP_SIZE, 0, GROUP_ACCENTS.size() - 1)
	return ACCENTS.get(good, GROUP_ACCENTS[group])


func _accept_courier() -> void:
	if not is_open() or _courier_button.disabled:
		return
	if _sim.contract_stage == 1:
		if _can_deliver_courier(_sim.contract_itinerary()):
			_touches.clear()
			courier_delivery_requested.emit()
		return
	var offer: Dictionary = _sim.courier_offer()
	if offer.get("allowed", false):
		_touches.clear()
		courier_requested.emit(str(offer.id))


func _can_deliver_courier(progress: Dictionary) -> bool:
	return float(progress.get("duration", 0.0)) > 0.0 and not bool(progress.get("expired", false)) \
		and _sim.docked == _sim.contract_destination and _sim.station_services_available()


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenTouch:
		if event.index == _scroll_drag and (not event.pressed or event.canceled):
			if _scroll_swiped:
				_touches.erase(event.index)
			_reset_scroll_drag()
		elif event.pressed and not event.canceled and _scroll_drag < 0:
			var scroll := _shown_scroll()
			if scroll != null and scroll.get_global_rect().has_point(event.position):
				_scroll_drag = event.index
				_drag_scroll = scroll
				_scroll_drag_origin = event.position
				_scroll_drag_at = scroll.scroll_vertical
		var button: Button = _touches.get(event.index)
		_touches.erase(event.index)
		if not event.canceled:
			if event.pressed:
				for hit in _buttons:
					if _hit(hit, event.position) and hit not in _touches.values():
						_touches[event.index] = hit
						if hit == _piracy_confirm:
							_piracy_confirm_origin = event.position
						break
			elif button != null and _hit(button, event.position):
				button.pressed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if event.index == _scroll_drag and _drag_scroll != null:
			var distance: float = event.position.y - _scroll_drag_origin.y
			if _scroll_swiped or absf(distance) >= 8.0:
				_scroll_swiped = true
				_drag_scroll.scroll_vertical = _scroll_drag_at - roundi(distance)
				_touches.erase(event.index)
			get_viewport().set_input_as_handled()
			return
		var button: Button = _touches.get(event.index)
		if button != null and (not _hit(button, event.position) or \
				(button == _piracy_confirm and _piracy_confirm_origin.distance_to(event.position) >= 8.0)):
			_touches.erase(event.index)
		get_viewport().set_input_as_handled()


func _shown_scroll() -> ScrollContainer:
	if _freight_page.visible:
		return _freight_scroll
	return _passenger_scroll if _passenger_page.visible else null


func _reset_scroll_drag() -> void:
	_scroll_drag = -1
	_drag_scroll = null
	_scroll_swiped = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touches.clear()
		_clear_piracy_prompt()
		_reset_scroll_drag()


func _update_insets() -> void:
	var insets := Vector4(24, 20, 24, 20)
	if OS.has_feature("android"):
		var window := Vector2(DisplayServer.window_get_size())
		var safe_area := DisplayServer.get_display_safe_area()
		if window.x > 0.0 and window.y > 0.0 and safe_area.has_area():
			var scale := get_viewport().get_visible_rect().size / window
			insets.x += maxf(0.0, safe_area.position.x * scale.x)
			insets.y += maxf(0.0, safe_area.position.y * scale.y)
			insets.z += maxf(0.0, (window.x - safe_area.end.x) * scale.x)
			insets.w += maxf(0.0, (window.y - safe_area.end.y) * scale.y)
	# The six-row market ticket has a minimum layout. Keep both columns
	# reachable in small embedded viewports without scaling other pages.
	var viewport_size := get_viewport().get_visible_rect().size
	var available := viewport_size.x - insets.x - insets.z
	var height := viewport_size.y - insets.y - insets.w
	var zoom := 1.0
	if _market_page.visible and available > 0.0 and height > 0.0:
		# Reserve space for the unscaled hit targets above the order form.
		zoom = clampf(minf(available / 1090.0, (height - 92.0) / 588.0), 0.1, 1.0)
	_insets.scale = Vector2.ONE * zoom
	_insets.offset_right = floorf(viewport_size.x / zoom) - viewport_size.x
	_insets.offset_bottom = floorf(viewport_size.y / zoom) - viewport_size.y
	insets /= zoom
	_insets.add_theme_constant_override("margin_left", ceili(insets.x))
	_insets.add_theme_constant_override("margin_top", ceili(insets.y))
	_insets.add_theme_constant_override("margin_right", ceili(insets.z))
	_insets.add_theme_constant_override("margin_bottom", ceili(insets.w))
	var compact := available < 990.0
	_compact_passengers = compact or height < 500.0
	_station.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
	for button: Button in [_market_tab, _courier_tab, _passenger_tab, _freight_tab, _industry_tab, _contact_tab]:
		button.custom_minimum_size = Vector2(112.0 if compact else 145.0, ceilf(44.0 / zoom))
	_close_button.custom_minimum_size.y = ceilf(48.0 / zoom)
	_passenger_offer_panel.custom_minimum_size.x = 380.0 if compact else 530.0
	_passenger_manifest_panel.custom_minimum_size.x = 322.0 if compact else 414.0
	_passenger_offer_panel.get_child(0).add_theme_constant_override("separation", 5 if _compact_passengers else 9)
	_passenger_manifest_panel.get_child(0).add_theme_constant_override("separation", 5 if _compact_passengers else 9)
	_passenger_manifest.add_theme_font_size_override("font_size", 21 if _compact_passengers else 28)
	_passenger_route.add_theme_font_size_override("font_size", 17 if _compact_passengers else 20)
	for row: Dictionary in _passenger_offer_rows:
		row.accept.custom_minimum_size.x = 98.0 if compact else 126.0
		row.terms.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
		row.route.add_theme_font_size_override("font_size", 17 if _compact_passengers else 22)
		for label: Label in [row.terms, row.payment, row.reason]:
			label.add_theme_font_size_override("font_size", 14 if _compact_passengers else 16)
		row.card.add_theme_stylebox_override("panel", _style(Color("112631"), BORDER, 9, 8 if _compact_passengers else 12))
	if is_open() and _passenger_page.visible:
		_refresh_passengers()


func _button(parent: Container, caption: String, height: float, accent := false) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.y = height
	button.focus_mode = Control.FOCUS_NONE
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _style(Color("184847") if accent else Color("112631"), Color("4e8b82") if accent else BORDER, 8, 10))
	button.add_theme_stylebox_override("hover", _style(Color("205058"), MINT, 8, 10))
	button.add_theme_stylebox_override("pressed", _style(Color("24534f"), MINT, 8, 10))
	button.add_theme_stylebox_override("disabled", _style(Color("14242d"), BORDER, 8, 10))
	parent.add_child(button)
	_buttons.append(button)
	return button


func _hit(button: Button, screen_position: Vector2) -> bool:
	if not button.is_visible_in_tree() or button.disabled or not button.get_global_rect().has_point(screen_position):
		return false
	var scroll := _shown_scroll()
	return scroll == null or not scroll.is_ancestor_of(button) or scroll.get_global_rect().has_point(screen_position)


static func _label(parent: Container, caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


static func _table_cell(parent: Container, caption: String, font_size: int, tint: Color) -> Label:
	var label := _label(parent, caption, font_size, tint)
	label.custom_minimum_size.x = 84.0
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


static func _card(parent: Container, width: float, expand: bool) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	if expand:
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(PANEL, BORDER, 12, 16))
	parent.add_child(panel)
	return _column(panel, 9)


static func _commodity_icon(parent: Container, diameter: float) -> CommodityIcon:
	var icon := CommodityIcon.new()
	icon.custom_minimum_size = Vector2.ONE * diameter
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(icon)
	return icon


static func _column(parent: Container, spacing: int) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", spacing)
	parent.add_child(box)
	return box


static func _row(parent: Control, spacing: int) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", spacing)
	parent.add_child(box)
	return box


static func _spacer(parent: Container) -> void:
	var space := Control.new()
	space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(space)


static func _style(fill: Color, border: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_right = padding
	style.content_margin_top = padding * 0.75
	style.content_margin_bottom = padding * 0.75
	return style


class CommodityIcon extends Control:
	## A shared drawing grid keeps the three icon sizes recognizable by silhouette.

	const GRID := 36.0
	const INK := Color("08141d")
	const METAL := Color("dbc18e")

	var _commodity := ""
	var _accent := Color.WHITE
	var _tile := StyleBoxFlat.new()

	func select(commodity: String, accent: Color) -> void:
		if _commodity == commodity and _accent == accent:
			return
		_commodity = commodity
		_accent = accent
		_tile.bg_color = Color("091720")
		_tile.border_color = accent.lerp(Color("253946"), 0.64)
		_tile.set_border_width_all(1)
		_tile.set_corner_radius_all(7)
		queue_redraw()

	func _draw() -> void:
		var scale_vector := Vector2.ONE * (minf(size.x, size.y) / GRID)
		draw_set_transform((size - scale_vector * GRID) * 0.5, 0.0, scale_vector)
		draw_style_box(_tile, Rect2(0, 0, GRID, GRID))
		match _commodity:
			"ore", "minerals", "precious": _draw_ore()
			"crystal", "gems": _draw_crystal()
			"ice": _draw_ice()
			"circuits", "computers", "robotics": _draw_circuits()
			"medical": _draw_medical()
			Economy.HYDROGEN, "oxygen", "military_fuel": _draw_hydrogen()
			"water": _draw_water()
			"grain", "fertilizer": _draw_crop()
			"fruit": _draw_fruit()
			"meat", "synthetic_meat": _draw_meat()
			"battle_weapons", "hand_weapons": _draw_weapon()
			"radioactives", "nerve_gas": _draw_hazard()
			_: _draw_freight_box()

	func _draw_water() -> void:
		_facet([Vector2(18, 4), Vector2(26, 16), Vector2(28, 21), Vector2(26, 27),
			Vector2(21, 31), Vector2(14, 31), Vector2(9, 27), Vector2(8, 20)], _accent)
		_edge([Vector2(12, 20), Vector2(12, 24), Vector2(15, 27)], Color("e4faff"), 2.2)
		_edge([Vector2(20, 28), Vector2(24, 25), Vector2(25, 21)], _accent.darkened(0.35), 2)

	func _draw_crop() -> void:
		draw_line(Vector2(17, 31), Vector2(20, 7), METAL, 1.8, true)
		for y in [12, 18, 24]:
			var x := 20.0 - float(y - 12) / 6.0
			for dx in [-1, 1]:
				_facet([Vector2(x, y + 4), Vector2(x + dx * 6, y + 1), Vector2(x + dx * 9, y - 5),
					Vector2(x + dx * 3, y - 3)], _accent if dx == 1 else _accent.lightened(0.32))
		draw_circle(Vector2(20.5, 6), 2.5, METAL, true, -1.0, true)

	func _draw_fruit() -> void:
		draw_circle(Vector2(15, 20), 9, Color("f86944"), true, -1.0, true)
		draw_circle(Vector2(22, 20), 9, Color("f88843"), true, -1.0, true)
		_facet([Vector2(18, 12), Vector2(21, 5), Vector2(30, 5), Vector2(25, 10)], Color("a1f680"))
		_edge([Vector2(18, 13), Vector2(14, 6)], METAL, 2.0)
		_edge([Vector2(10, 20), Vector2(11, 17), Vector2(14, 15)], Color("ffe6aa"), 2.0)

	func _draw_meat() -> void:
		_facet([Vector2(6, 18), Vector2(12, 9), Vector2(21, 6), Vector2(28, 9),
			Vector2(31, 16), Vector2(28, 22), Vector2(13, 30), Vector2(5, 26)], Color("ffc5a4"))
		_facet([Vector2(8, 19), Vector2(14, 11), Vector2(23, 9), Vector2(28, 15),
			Vector2(25, 21), Vector2(12, 27), Vector2(8, 24)], _accent)
		draw_circle(Vector2(20, 16), 3.8, Color("ffe3bc"), true, -1.0, true)
		draw_circle(Vector2(20, 16), 1.8, _accent.darkened(0.36), true, -1.0, true)
		if _commodity == "synthetic_meat":
			for x in [9, 14, 19]:
				draw_line(Vector2(x, 23), Vector2(x + 4, 17), INK, 1.6, true)

	func _draw_weapon() -> void:
		if _commodity == "battle_weapons":
			for x in [12, 23]:
				_facet([Vector2(x, 4), Vector2(x + 4, 12), Vector2(x + 4, 25), Vector2(x - 4, 25), Vector2(x - 4, 12)], _accent)
				draw_rect(Rect2(x - 3, 26, 6, 4), METAL)
				draw_line(Vector2(x, 12), Vector2(x, 20), _accent.lightened(0.55), 1.5)
		else:
			_facet([Vector2(5, 12), Vector2(28, 12), Vector2(28, 18), Vector2(15, 18),
				Vector2(12, 28), Vector2(5, 28), Vector2(8, 18), Vector2(5, 18)], _accent)
			_edge([Vector2(15, 23), Vector2(20, 23), Vector2(20, 18)], METAL, 1.5)
			draw_rect(Rect2(28, 13, 4, 4), METAL)

	func _draw_hazard() -> void:
		draw_circle(Vector2(18, 18), 13, _accent.darkened(0.75), true, -1.0, true)
		for i in range(3):
			var angle := TAU * float(i) / 3.0
			draw_arc(Vector2(18, 18), 9, angle - 1.05, angle, 15, _accent, 7.0, true)
		draw_circle(Vector2(18, 18), 3.4, _accent, true, -1.0, true)

	func _draw_freight_box() -> void:
		draw_rect(Rect2(7, 10, 22, 17), _accent.darkened(0.48))
		draw_rect(Rect2(7, 10, 22, 17), _accent, false, 1.2)
		draw_rect(Rect2(14, 10, 8, 9), _accent)
		draw_line(Vector2(10, 23), Vector2(16, 23), _accent.lightened(0.3), 1.5)

	func _draw_ore() -> void:
		_facet([Vector2(4, 24), Vector2(8, 16), Vector2(14, 13), Vector2(19, 7), Vector2(27, 9),
			Vector2(32, 16), Vector2(30, 25), Vector2(24, 30), Vector2(13, 30), Vector2(6, 28)], _accent.darkened(0.17))
		_facet([Vector2(8, 16), Vector2(14, 13), Vector2(19, 7), Vector2(27, 9),
			Vector2(24, 15), Vector2(16, 19), Vector2(11, 19)], _accent.lightened(0.27))
		_facet([Vector2(24, 15), Vector2(27, 9), Vector2(32, 16), Vector2(30, 25),
			Vector2(24, 30), Vector2(21, 23)], _accent.darkened(0.44))
		_facet([Vector2(4, 24), Vector2(11, 19), Vector2(16, 19), Vector2(21, 23),
			Vector2(24, 30), Vector2(13, 30), Vector2(6, 28)], _accent.darkened(0.27))
		_edge([Vector2(8, 23), Vector2(14, 25), Vector2(19, 21), Vector2(22, 21), Vector2(26, 17)],
			Color("ffe5a3"), 1.25)
		_edge([Vector2(13, 16), Vector2(17, 14), Vector2(20, 14)], Color("fff0c2"))
		draw_circle(Vector2(10.5, 26), 0.9, Color("ffdb91"), true, -1.0, true)

	func _draw_crystal() -> void:
		_facet([Vector2(5, 20), Vector2(9, 12), Vector2(15, 15), Vector2(19, 27),
			Vector2(15, 31), Vector2(9, 28)], _accent.darkened(0.19))
		_facet([Vector2(9, 12), Vector2(13, 19), Vector2(15, 31), Vector2(9, 28)], _accent.lightened(0.18))
		_facet([Vector2(14, 23), Vector2(18, 10), Vector2(26, 4), Vector2(31, 10),
			Vector2(29, 22), Vector2(23, 30), Vector2(17, 32)], _accent)
		_facet([Vector2(18, 10), Vector2(26, 4), Vector2(23, 15), Vector2(14, 23)], _accent.lightened(0.46))
		_facet([Vector2(26, 4), Vector2(31, 10), Vector2(29, 22), Vector2(23, 30),
			Vector2(17, 32), Vector2(23, 15)], _accent.darkened(0.24))
		_edge([Vector2(26, 6), Vector2(23, 15), Vector2(17, 29)], Color("ebdfff"))
		_edge([Vector2(8, 20), Vector2(11, 24), Vector2(12, 27)], _accent.lightened(0.18))

	func _draw_ice() -> void:
		_facet([Vector2(5, 12), Vector2(18, 5), Vector2(31, 12), Vector2(31, 25),
			Vector2(18, 32), Vector2(5, 25)], Color("439bc2"))
		_facet([Vector2(5, 12), Vector2(18, 5), Vector2(31, 12), Vector2(18, 19)], _accent.lightened(0.48))
		_facet([Vector2(5, 12), Vector2(18, 19), Vector2(18, 32), Vector2(5, 25)], _accent)
		_facet([Vector2(18, 19), Vector2(31, 12), Vector2(31, 25), Vector2(18, 32)], Color("4286b8"))
		_facet([Vector2(8, 17), Vector2(14, 20), Vector2(16, 27), Vector2(10, 24)], Color("74c5f0"))
		_edge([Vector2(5, 12), Vector2(18, 19), Vector2(31, 12)], Color("e4f8ff"), 1.35)
		_edge([Vector2(18, 19), Vector2(18, 30)], Color("b7ebff"))
		_edge([Vector2(22, 18), Vector2(25, 20), Vector2(25, 24), Vector2(29, 25)], Color("a0e0fa"))

	func _draw_circuits() -> void:
		for offset: float in [11.0, 16.0, 21.0, 26.0]:
			draw_line(Vector2(offset, 4.5), Vector2(offset, 31.5), METAL, 1.6, true)
			draw_line(Vector2(4.5, offset), Vector2(31.5, offset), METAL, 1.6, true)
		_facet([Vector2(10, 7), Vector2(27, 7), Vector2(29, 10), Vector2(29, 26),
			Vector2(26, 29), Vector2(10, 29), Vector2(7, 26), Vector2(7, 10)], _accent.darkened(0.30))
		_edge([Vector2(8, 25), Vector2(8, 11), Vector2(11, 8), Vector2(26, 8)], _accent.lightened(0.26))
		draw_rect(Rect2(13, 13, 10, 10), Color("194653"))
		draw_rect(Rect2(15, 15, 6, 6), _accent.lightened(0.19))
		_edge([Vector2(10, 18), Vector2(13, 18)], _accent)
		_edge([Vector2(18, 23), Vector2(18, 27), Vector2(24, 27)], _accent)
		_edge([Vector2(22, 15), Vector2(25, 15), Vector2(25, 11)], _accent)
		draw_circle(Vector2(24, 24), 1.1, METAL, true, -1.0, true)

	func _draw_medical() -> void:
		var hinge := _accent.darkened(0.48)
		_edge([Vector2(12, 13), Vector2(12, 8), Vector2(15, 6.5), Vector2(21, 6.5),
			Vector2(24, 8), Vector2(24, 13)], _accent.lightened(0.48), 2.0)
		_facet([Vector2(5, 15), Vector2(8, 12), Vector2(28, 12), Vector2(31, 15), Vector2(31, 26),
			Vector2(28, 30), Vector2(8, 30), Vector2(5, 26)], _accent)
		_edge([Vector2(6, 15), Vector2(9, 13), Vector2(27, 13), Vector2(30, 15)], _accent.lightened(0.60))
		_edge([Vector2(8, 26), Vector2(10, 28), Vector2(26, 28), Vector2(28, 26)], hinge, 1.5)
		draw_rect(Rect2(7.5, 19, 2, 4.5), hinge)
		draw_rect(Rect2(26.5, 19, 2, 4.5), hinge)
		draw_rect(Rect2(13, 15, 10, 11), Color("673347"))
		draw_rect(Rect2(17, 16.5, 2, 8), Color("fff1f4"))
		draw_rect(Rect2(14.5, 19.5, 7, 2), Color("fff1f4"))

	func _draw_hydrogen() -> void:
		draw_rect(Rect2(14, 4, 8, 5.5), Color("dce6ca"))
		_facet([Vector2(11, 12), Vector2(14, 9), Vector2(22, 9), Vector2(26, 12),
			Vector2(26, 28), Vector2(23, 32), Vector2(14, 32), Vector2(11, 28)], _accent)
		_facet([Vector2(22, 9), Vector2(26, 12), Vector2(26, 28), Vector2(23, 32), Vector2(22, 28)], _accent.darkened(0.40))
		_edge([Vector2(12.5, 13), Vector2(14.5, 11), Vector2(20, 11)], _accent.lightened(0.55))
		draw_rect(Rect2(13, 15, 9, 9), INK)
		match _commodity:
			"oxygen": draw_arc(Vector2(17.5, 19.5), 3.0, 0, TAU, 15, Color.WHITE, 1.35, true)
			"military_fuel": _edge([Vector2(14, 22), Vector2(14, 16), Vector2(17, 20), Vector2(21, 16), Vector2(21, 22)], METAL, 1.35)
			_: _edge([Vector2(15.5, 16.5), Vector2(15.5, 22), Vector2(15.5, 19),
				Vector2(20, 19), Vector2(20, 22), Vector2(20, 16.5)], Color("eaffd3"), 1.15)
		draw_line(Vector2(12, 27.5), Vector2(25, 27.5), Color("3e634e"), 2.0, true)
		_edge([Vector2(14, 30), Vector2(22, 30)], _accent.lightened(0.25))

	func _facet(points: Array[Vector2], tint: Color) -> void:
		var colors := PackedColorArray()
		for point in points:
			var shade := clampf((point.y - 5.0) / 26.0, 0.0, 1.0)
			colors.append(tint.lightened(0.12).lerp(tint.lerp(INK, 0.19), shade))
		draw_polygon(PackedVector2Array(points), colors)

	func _edge(points: Array[Vector2], color: Color, width := 1.05) -> void:
		draw_polyline(PackedVector2Array(points), color, width, true)

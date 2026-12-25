extends CanvasLayer

signal service_requested(action: String)
signal transfer_requested(destination: String)
signal jettison_requested(good: String)
signal cargo_pod_requested(action: String)
signal crew_requested(action: String, member: int)
signal crew_contract_requested(member: int, weekly: int)
signal ship_exchange_requested(hull: String)
signal ship_yard_requested(action: String, id: String)
signal player_transport_requested(id: String, destination: int, good: String, quantity: int)
signal customs_payment_requested()
signal law_radio_requested()
signal fuel_module_removed(module: String)
signal pump_mode_requested(mode: String)
signal drive_selected(drive: String)
signal weapon_selected(weapon: String)
signal missile_selected(slot: int)
signal dismissed()

const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")
const AMBER := Color("ffd396")
const BORDER := Color("365561")
const ShipSystems := preload("res://scripts/ship_systems.gd")
const Crew := preload("res://scripts/crew.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Factions := preload("res://scripts/faction_fronts.gd")
const EQUIPMENT_SERVICES := ["hydrogen_scoop", "fuel_pump", "range_drive", "surface_processor"]
const MOUNT_ROW_DESCRIPTIONS := {
	"mining_laser": "Откалывает сырьё от астероидов в полёте",
	"fragment_collector": "Подбирает контейнеры и обломки при близком подходе",
	"cargo_tractor": "Захватывает груз и обломки с расстояния за счёт реактивного топлива",
	"hydrogen_scoop": "Собирает водород в канистры у звёзд и газовых гигантов",
}
const MOUNT_SHORT_NAMES := {"mining_laser": "горный лазер", "fragment_collector": "сборщик", "cargo_tractor": "тяговый луч", "hydrogen_scoop": "сборщик водорода"}
const MILITARY_SERVICES := ["military_drive", "military_refuel", "military_waste"]
const DEFENSE_SERVICES := ["combat_shield", "combat_ecm", "combat_focus", "combat_repair", "combat_energy_pulse", "combat_maintenance", "combat_auto_repair"]
const EXPEDITION_SERVICES := ["buy_rig", "sell_rig", "passenger_cabin", "premium_cabin"]
const NAVIGATION_SERVICES := ["navigation_computer", "missile_telemetry", "radar_mapper", "hyperspace_analyzer", "jump_repair", "cloud_analyzer", "survey_scanner"]
const ORDNANCE_SERVICES := ["combat_launcher", "combat_missile_dart", "combat_missile_lance", "combat_ecm_advanced", "combat_decoy"]
const FLIGHT_EQUIPMENT_BUTTON_HEIGHT := 46.0
const CombatOrdnance := preload("res://scripts/combat_ordnance.gd")
const DosEquipment := preload("res://scripts/dos_equipment.gd")
const FUEL_MODULES := {"hydrogen_scoop": "scoop", "fuel_pump": "pump"}
const PUMP_MODES := {"off": "Выкл.", "reaction": "В реактивный", "jump": "В прыжковый"}
const DRIVE_LABELS := {"standard": ShipSystems.STANDARD_DRIVE_NAME, "range": ShipSystems.RANGE_DRIVE_NAME,
	"military": ShipSystems.MILITARY_DRIVE_NAME}
const WEAPON_LABELS := {"pulse": "Каскад", "focus": "Нить"}
const TURRET_POSITIONS := {"upper": "Верхняя турель", "lower": "Нижняя турель", "aft": "Кормовое орудие"}
const YARD_OFFER_SLOTS := 2
const STORED_HULLS_PER_PAGE := 2
const CATALOG_HULLS_PER_PAGE := 3
const YARD_CATALOG_ROLES := {
	"": "Все классы", "shuttle": "Шаттлы", "courier": "Курьеры", "interceptor": "Перехватчики",
	"atmospheric": "Атмосферные", "explorer": "Разведчики", "engineering": "Рабочие",
	"freighter": "Грузовые", "heavy": "Тяжёлые", "carrier": "Носители",
}

enum StationPage { SERVICES, CREW, YARD, CUSTOMS, MINING, BERTH, BANK }
enum EquipmentPage { FLIGHT, DEFENSE, NAVIGATION, ORDNANCE, MILITARY, RIGS }
enum DefensePage { EQUIPMENT, TURRETS }
enum YardPage { OFFERS, HANGAR, CATALOG, TRANSPORT, DOS }
const DosFit := preload("res://scripts/dos_outfitting.gd")
var _dos_yard: VBoxContainer
var _dos_controls: Array[Button] = []
var _dos_mode := 0
var _dos_positions: Array[int] = [38, 2, 0]
var _dos_title: Label
var _dos_detail: Label
var _dos_apply: Button
var _dos_slot_button: Button
var _dos_slot := "nose"
const DOS_SLOTS := {"nose":"Нос", "aft":"Корма", "upper":"Верхняя турель", "lower":"Нижняя турель"}
var _dos_signature := {}

var _sim: RefCounted
var _insets: MarginContainer
var _title: Label
var _port_details: HBoxContainer
var _station: Label
var _balance: Label
var _bank_toggle: Button
var _bank: VBoxContainer
var _bank_lender: Label
var _bank_terms: Label
var _bank_due: Label
var _bank_treasury_row: HBoxContainer
var _bank_treasuries: Array[Label] = []
var _bank_borrow: Button
var _bank_repay: Button
var _bank_payoff: Button
var _deposit_toggle: Button
var _deposit_view := false
var _deposit_buttons: Dictionary[String, Button] = {}
var _bank_quotes: Dictionary[String, Dictionary] = {}
var _gauges: HBoxContainer
var _fuel: Label
var _fuel_level: ProgressBar
var _jump_fuel: Label
var _jump_fuel_level: ProgressBar
var _hull: Label
var _hull_level: ProgressBar
var _tariff: Label
var _jump_tariff: Label
var _repair_tariff: Label
var _cargo_detail: Label
var _services: VBoxContainer
var _crew: VBoxContainer
var _crew_toggle: Button
var _crew_summary: Label
var _crew_payroll: Label
var _crew_empty: Label
var _crew_next: Button
var _crew_page := 0
var _crew_ask := {}
var _crew_candidate_rows: Array[Dictionary] = []
var _crew_member_rows: Array[Dictionary] = []
var _crew_buttons: Array[Button] = []
var _yard: VBoxContainer
var _yard_toggle: Button
var _yard_page := YardPage.OFFERS
var _yard_tabs: Dictionary[int, Button] = {}
var _yard_offers: VBoxContainer
var _yard_rows: Array[Dictionary] = []
var _yard_stock_hint: Label
var _yard_catalog: VBoxContainer
var _yard_catalog_filter: Button
var _yard_catalog_rows: Array[Button] = []
var _yard_catalog_prev: Button
var _yard_catalog_next: Button
var _yard_catalog_position: Label
var _yard_catalog_title: Label
var _yard_catalog_stats: Label
var _yard_catalog_details: Label
var _yard_catalog_reason: Label
var _yard_catalog_purchase: Button
var _yard_catalog_exchange: Button
var _yard_catalog_models: Array[Dictionary] = []
var _yard_catalog_filter_index := 0
var _yard_catalog_page := 0
var _yard_catalog_id := ""
var _yard_catalog_signature: Array = []
var _yard_hangar: VBoxContainer
var _yard_stored_browse: VBoxContainer
var _yard_stored_rows: Array[Dictionary] = []
var _yard_stored_empty: Label
var _yard_stored_status: Label
var _yard_stored_pager: HBoxContainer
var _yard_stored_prev: Button
var _yard_stored_next: Button
var _yard_stored_position: Label
var _yard_stored_page := 0
var _transport: VBoxContainer
var _transport_scroll: ScrollContainer
var _transport_notice: Label
var _transport_ship_button: Button
var _transport_destination_button: Button
var _transport_good_button: Button
var _transport_quantity_label: Label
var _transport_less: Button
var _transport_more: Button
var _transport_max: Button
var _transport_finances: Label
var _transport_dispatch: Button
var _transport_cancel: Button
var _transport_orders_label: Label
var _transport_ships: Array = []
var _transport_destinations: Array = []
var _transport_goods: Array = []
var _transport_ship_id := ""
var _transport_destination := -1
var _transport_good := "ore"
var _transport_quantity := 1
var _transport_limit := 0
var _transport_signature: Array = []
var _transport_cancel_order_id := -1
var _yard_sale: VBoxContainer
var _yard_sale_summary: Label
var _yard_sale_confirm: Button
var _yard_sale_cancel: Button
var _yard_sale_id := ""
var _customs: VBoxContainer
var _customs_toggle: Button
var _customs_office: Label
var _customs_law: Label
var _customs_fine: Label
var _customs_pay: Button
var _customs_receipt_title: Label
var _customs_receipt: Label
var _customs_other_debts: Label
var _custody_summary: Label
var _law_radio: Button
var _custody_row: Control
var _berth: VBoxContainer
var _berth_toggle: Button
var _berth_rates: Label
var _berth_due: Label
var _berth_pay: Button
var _berth_defer: Button
var _berth_receipt: Label
var _berth_other_debts: Label
var _civic_summary: Label
var _civic_receipt: Label
var _civic_donate: Button
var _equipment: VBoxContainer
var _equipment_tabs: Dictionary[int, Button] = {}
var _equipment_page := EquipmentPage.FLIGHT
var _rig_equipment: VBoxContainer
var _rig_equipment_status: Label
var _mining: VBoxContainer
var _mining_section: VBoxContainer
var _mining_scroll: ScrollContainer
var _mining_toggle: Button
var _mount_details: Dictionary[String, Label] = {}
var _mount_quotes: Dictionary[String, Dictionary] = {}
var _defense: VBoxContainer
var _defense_scroll: ScrollContainer
var _defense_equipment: VBoxContainer
var _defense_turrets: VBoxContainer
var _defense_page := DefensePage.EQUIPMENT
var _defense_tabs: Dictionary[int, Button] = {}
var _turret_rows: Dictionary[String, Dictionary] = {}
var _turret_buttons: Dictionary[String, Button] = {}
var _turret_quotes: Dictionary[String, Dictionary] = {}
var _weapon_summary: Label
var _module_condition: Label
var _weapon_buttons: Dictionary[String, Button] = {}
var _navigation: VBoxContainer
var _autopilot_button: Button
var _ordnance: VBoxContainer
var _rack_summary: Label
var _missile_buttons: Array[Button] = []
var _fuel_remove_buttons: Dictionary[String, Button] = {}
var _fuel_sale_quotes: Dictionary[String, Dictionary] = {}
var _drive_summary: Label
var _drive_buttons: Dictionary[String, Button] = {}
var _military: VBoxContainer
var _military_summary: Label
var _military_select: Button
var _station_page := StationPage.SERVICES
var _transfers: VBoxContainer
var _hydrogen: Label
var _pump_controls: VBoxContainer
var _pump_buttons: Dictionary[String, Button] = {}
var _close_button: Button
var _action_buttons: Dictionary[String, Button] = {}
var _transfer_buttons: Dictionary[String, Button] = {}
var _transfer_labels: Dictionary[String, Label] = {}
var _discard_row: PanelContainer
var _discard_choice: Button
var _discard_detail: Label
var _discard_button: Button
var _cargo_pod_row: PanelContainer
var _cargo_pod_detail: Label
var _cargo_pod_track: Button
var _cargo_pod_collect: Button
var _cargo_options: Array[Dictionary] = []
var _cargo_index := 0
var _discard_pending_good := ""
var _fuel_only := false
var _touches: Dictionary[int, Button] = {}
var _scroll_gestures: Dictionary[int, Dictionary] = {}


func build() -> void:
	if is_instance_valid(_insets):
		return
	layer = 9
	var shade := ColorRect.new()
	shade.color = Color(0.012, 0.026, 0.04, 0.86)
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_insets = MarginContainer.new()
	add_child(_insets)
	_insets.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_insets.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 748.0
	panel.add_theme_stylebox_override("panel", _style(Color("0d1d28"), BORDER, 16, 22))
	center.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	panel.add_child(content)

	var header := HBoxContainer.new()
	content.add_child(header)
	_title = _label(header, "Портовые службы", 30, TEXT)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_toggle = _button(header)
	_crew_toggle.pressed.connect(_toggle_station_page.bind(StationPage.CREW))
	_yard_toggle = _button(header)
	_yard_toggle.pressed.connect(_toggle_station_page.bind(StationPage.YARD))
	_customs_toggle = _button(header)
	_customs_toggle.pressed.connect(_toggle_station_page.bind(StationPage.CUSTOMS))
	_berth_toggle = _button(header)
	_berth_toggle.pressed.connect(_toggle_station_page.bind(StationPage.BERTH))
	_mining_toggle = _button(header)
	_mining_toggle.pressed.connect(_toggle_station_page.bind(StationPage.MINING))
	_close_button = _button(header)
	_close_button.text = "Закрыть"
	_close_button.pressed.connect(func() -> void: dismissed.emit())
	for button: Button in [_crew_toggle, _yard_toggle, _customs_toggle, _berth_toggle, _mining_toggle, _close_button]:
		button.custom_minimum_size.x = 104.0

	_port_details = HBoxContainer.new()
	content.add_child(_port_details)
	_station = _label(_port_details, "", 20, MINT)
	_station.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_balance = _label(_port_details, "", 20, TEXT)
	_bank_toggle = _button(_port_details)
	_bank_toggle.custom_minimum_size = Vector2(108.0, 44.0)
	_bank_toggle.text = "Банк"
	_bank_toggle.pressed.connect(_toggle_station_page.bind(StationPage.BANK))

	_gauges = HBoxContainer.new()
	_gauges.add_theme_constant_override("separation", 22)
	content.add_child(_gauges)
	var fuel_meter := _add_meter(_gauges, "Тяга", Color("398c82"), MINT)
	_fuel = fuel_meter[0]
	_fuel_level = fuel_meter[1]
	var jump_meter := _add_meter(_gauges, "Прыжки", Color("396c89"), Color("9edcff"))
	_jump_fuel = jump_meter[0]
	_jump_fuel_level = jump_meter[1]
	var hull_meter := _add_meter(_gauges, "Корпус", Color("947251"), AMBER)
	_hull = hull_meter[0]
	_hull_level = hull_meter[1]

	_services = VBoxContainer.new()
	_services.add_theme_constant_override("separation", 8)
	content.add_child(_services)
	_tariff = _add_service("refuel", "Заправка реактивного бака", "")
	_jump_tariff = _add_service("jump_refuel", "Заправка прыжкового запаса", "")
	_repair_tariff = _add_service("repair", "Ремонт корпуса", "")
	_add_service("tank", "Увеличенные баки", "Ёмкость каждого бака 150 ед.")
	_add_service("eco", "Экономичный привод", "Расход реактивного топлива ниже на 30%")
	_cargo_detail = _add_service("cargo", "Расширение трюма", "")
	_add_service("heat_shield", "Теплозащита", "Тепловая нагрузка в атмосфере ниже на %d%%" % ShipSystems.HEAT_SHIELD_REDUCTION)
	_build_crew(content)
	_build_yard(content)
	_build_customs(content)
	_build_berth(content)
	_build_bank(content)
	_equipment = VBoxContainer.new()
	_equipment.add_theme_constant_override("separation", 8)
	content.add_child(_equipment)
	var equipment_tabs := HBoxContainer.new()
	equipment_tabs.add_theme_constant_override("separation", 8)
	_equipment.add_child(equipment_tabs)
	_add_equipment_tab(equipment_tabs, "Добыча и полёт", EquipmentPage.FLIGHT)
	_add_equipment_tab(equipment_tabs, "Оборона", EquipmentPage.DEFENSE)
	_add_equipment_tab(equipment_tabs, "Навигация", EquipmentPage.NAVIGATION)
	_add_equipment_tab(equipment_tabs, "Боезапас", EquipmentPage.ORDNANCE)
	_add_equipment_tab(equipment_tabs, "Военный привод", EquipmentPage.MILITARY)
	_add_equipment_tab(equipment_tabs, "Экспедиция", EquipmentPage.RIGS)
	_mining = VBoxContainer.new()
	_mining.add_theme_constant_override("separation", 4)
	_mining_section = VBoxContainer.new()
	_mining_section.add_theme_constant_override("separation", 6)
	_equipment.add_child(_mining_section)
	_mining_scroll = _add_equipment_scroll(_mining_section, _mining)
	for module: String in ShipSystems.FIT_MODULES:
		if module == "hydrogen_scoop":
			continue
		var title := str(ShipSystems.MOUNT_MODULE_NAMES[module])
		_mount_details[module] = _add_service(module, title.left(1).to_upper() + title.substr(1),
			MOUNT_ROW_DESCRIPTIONS[module], _mining)
	_add_service("surface_processor", "Медлаборатория", "После посадки перерабатывает 2 ед. льда и 1 ед. зерна в 2 ед. медикаментов", _mining)
	_add_fuel_module("hydrogen_scoop", "Сборщик водорода", "Наполняет канистры у звёзд и газовых гигантов")
	_add_fuel_module("fuel_pump", "Топливный насос", "Переливает канистры в выбранный бак")
	_build_drive_selection()
	_build_rig_equipment()
	_military = VBoxContainer.new()
	_military.add_theme_constant_override("separation", 8)
	_equipment.add_child(_military)
	var military_controls := HBoxContainer.new()
	_military.add_child(military_controls)
	_military_summary = _label(military_controls, "", 17, MINT)
	_military_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_military_select = _button(military_controls)
	_military_select.pressed.connect(_request_drive_selection.bind(ShipSystems.DRIVE_MILITARY))
	_add_service("military_drive", "Привод «Арсенал»", "Военный бак и герметичная ёмкость отходов", _military)
	_add_service("military_refuel", "Военное топливо", "Порт пополняет отдельный запас по доступным средствам", _military)
	_add_service("military_waste", "Радиоактивные отходы", "Порт принимает содержимое герметичной ёмкости", _military)
	_build_defense()
	_build_navigation()
	_build_ordnance()
	_transfers = VBoxContainer.new()
	_transfers.add_theme_constant_override("separation", 8)
	content.add_child(_transfers)
	_hydrogen = _label(_transfers, "", 19, TEXT)
	_build_pump_controls()
	_add_transfer("reaction", "В реактивный бак")
	_add_transfer("jump", "В прыжковый запас")
	_build_discard_row()
	_build_cargo_pod_row()
	_transfers.hide()
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func open(sim: RefCounted, fuel_only := false) -> void:
	if sim == null or (not fuel_only and not sim.station_services_available()):
		return
	build()
	_sim = sim
	_fuel_only = fuel_only
	_station_page = StationPage.SERVICES
	_equipment_page = EquipmentPage.FLIGHT
	_defense_page = DefensePage.EQUIPMENT
	_sync_defense_page()
	_mining_scroll.scroll_vertical = 0
	_defense_scroll.scroll_vertical = 0
	_transport_scroll.scroll_vertical = 0
	_yard_page = YardPage.OFFERS
	_yard_stored_page = 0
	_yard_sale_id = ""
	_transport_ship_id = ""
	_transport_destination = -1
	_transport_good = "ore"
	_transport_quantity = 1
	_transport_signature.clear()
	_transport_cancel_order_id = -1
	_bank_quotes.clear()
	_deposit_view = false
	_yard_catalog_models = _sim.shipyard_catalog_entries()
	_yard_catalog_filter_index = 0
	_yard_catalog_page = 0
	_yard_catalog_id = ""
	_yard_catalog_signature.clear()
	_cargo_index = 0
	_discard_pending_good = ""
	_touches.clear()
	_show_page()
	show()
	refresh()


func refresh() -> void:
	if not is_open():
		return
	if not _fuel_only and not _sim.station_services_available():
		dismissed.emit()
		return
	var capacity: float = _sim.ship.capacity()
	var fuel: float = _sim.ship.fuel
	var jump_capacity: float = _sim.ship.jump_capacity()
	var jump_fuel: float = _sim.ship.jump_fuel
	var hull: float = _sim.ship.hull
	_fuel_level.max_value = capacity
	_fuel_level.value = fuel
	_fuel.text = "%s / %d ед." % [_decimal(fuel), roundi(capacity)]
	_jump_fuel_level.max_value = jump_capacity
	_jump_fuel_level.value = jump_fuel
	_jump_fuel.text = "%s / %d ед." % [_decimal(jump_fuel), roundi(jump_capacity)]
	_hull_level.value = hull
	_hull.text = "%s%%" % _decimal(hull)
	if _fuel_only:
		_refresh_transfers()
	else:
		_station.text = _sim.target_name(_sim.docked)
		_balance.text = "Баланс %d кр." % _sim.credits
		if _station_page == StationPage.BANK and not _bank_available():
			_station_page = StationPage.SERVICES
			_show_page()
		match _station_page:
			StationPage.CREW: _refresh_crew()
			StationPage.YARD: _refresh_yard()
			StationPage.CUSTOMS: _refresh_customs()
			StationPage.BERTH: _refresh_berth()
			StationPage.BANK: _refresh_bank()
			StationPage.MINING:
				match _equipment_page:
					EquipmentPage.FLIGHT: _refresh_flight_equipment()
					EquipmentPage.DEFENSE: _refresh_defense()
					EquipmentPage.NAVIGATION: _refresh_navigation()
					EquipmentPage.ORDNANCE: _refresh_ordnance()
					EquipmentPage.MILITARY: _refresh_military()
					EquipmentPage.RIGS: _refresh_rig_equipment()
			_: _refresh_services()


func _refresh_services() -> void:
	_tariff.text = "Тариф порта · %d кр. за ед." % _sim.refuel_unit_price()
	_jump_tariff.text = _tariff.text
	_repair_tariff.text = "Тариф порта · %d кр. за 1%%" % _sim.repair_unit_price()
	var profile := ShipSystems.profile(_sim.ship.hull_id)
	if _sim.ship.cargo_upgraded:
		_cargo_detail.text = "Ёмкость %d ед." % int(profile.expanded_cargo)
	else:
		_cargo_detail.text = "Ёмкость %d → %d ед." % [int(profile.cargo), int(profile.expanded_cargo)]
	_refresh_service_buttons(_action_buttons.keys().filter(func(action: String) -> bool:
		return action not in EQUIPMENT_SERVICES and action not in ShipSystems.FIT_MODULES \
			and action not in DEFENSE_SERVICES and action not in NAVIGATION_SERVICES \
			and action not in ORDNANCE_SERVICES and action not in MILITARY_SERVICES and action not in EXPEDITION_SERVICES))


func _build_rig_equipment() -> void:
	_rig_equipment = VBoxContainer.new()
	_rig_equipment.add_theme_constant_override("separation", 8)
	_equipment.add_child(_rig_equipment)
	_rig_equipment_status = _label(_rig_equipment, "", 18, MINT)
	_add_service("buy_rig", "Запасной автономный бур", "До трёх буров у одного пилота", _rig_equipment)
	_add_service("sell_rig", "Продать запасной бур", "Выберите свободный бур в журнале", _rig_equipment)
	_add_service("passenger_cabin", "Расширенная каюта", "4 места · Тихий порт и Иней", _rig_equipment)
	_add_service("premium_cabin", "Салон дальних рейсов", "Премиум-рейсы · Тихий порт и Иней", _rig_equipment)


func _refresh_rig_equipment() -> void:
	var fleet: Array = _sim.rig_fleet_status()
	var labels := PackedStringArray()
	for row: Dictionary in fleet:
		labels.append(row.name + (" ◀" if row.selected else ""))
	_rig_equipment_status.text = " · ".join(labels)
	_refresh_service_buttons(EXPEDITION_SERVICES)
	_service_row("passenger_cabin").visible = not _sim.ship.passenger_cabin
	_service_row("premium_cabin").visible = _sim.ship.passenger_cabin
	var buy: Button = _action_buttons["buy_rig"]
	var sell: Button = _action_buttons["sell_rig"]
	buy.text = "Все места заняты" if fleet.size() >= 3 else (
		"Купить · %d кр." % _sim.service_offer("buy_rig").cost if not buy.disabled else buy.text)
	sell.text = "Выберите свободный бур" if sell.disabled else "Продать · +%d кр." % _sim.service_offer("sell_rig").cost


func _refresh_flight_equipment() -> void:
	_refresh_service_buttons(EQUIPMENT_SERVICES)
	for module: String in ShipSystems.FIT_MODULES:
		_refresh_mount_button(module)
	var status: Dictionary = _sim.fuel_equipment_status()
	for module: String in _fuel_remove_buttons:
		var key: String = FUEL_MODULES[module]
		var button := _fuel_remove_buttons[module]
		var quote := _fuel_sale_quote(module, status)
		if quote != _fuel_sale_quotes.get(module, {}):
			_cancel_button_touch(button)
			_fuel_sale_quotes[module] = quote
		button.visible = quote.owned
		button.disabled = not quote.allowed
		button.text = "%s · +%d кр." % ["Продать" if module == "hydrogen_scoop" else "Снять", quote.refund]
	var drive: Dictionary = _sim.jump_drive_status()
	_drive_summary.text = "«%s» · груз %d / %d · бак %d ед." % [
		drive.name, int(drive.load), int(drive.capacity), roundi(float(drive.jump_capacity)),
	]
	for id: String in _drive_buttons:
		var button := _drive_buttons[id]
		var selected: bool = drive.id == id
		button.set_pressed_no_signal(selected)
		button.disabled = selected or not drive.can_select or not _sim.ship.drive_available(id)
		button.tooltip_text = "Привод активен" if selected else "Выбрать привод для следующего вылета"
		if id == "range" and not drive.have_range:
			button.tooltip_text = "Сначала установите привод дальнего хода"
		elif id == ShipSystems.DRIVE_MILITARY and not drive.have_military:
			button.tooltip_text = "Привод можно приобрести во вкладке «Военный привод»"


func _mount_quote(module: String) -> Dictionary:
	var offer: Dictionary = _sim.service_offer(module)
	var installed := bool(offer.installed)
	var action := "remove_" + module if installed else module
	var selected: Dictionary = _sim.service_offer(action) if installed else offer
	return {"hull": str(_sim.ship.hull_id), "action": action, "installed": installed,
		"stored": bool(offer.get("stored", false)), "compatible": bool(offer.get("compatible", true)),
		"allowed": bool(selected.allowed), "cost": int(selected.cost), "reason": str(selected.get("reason", ""))}


func _refresh_mount_button(module: String) -> void:
	var quote := _mount_quote(module)
	var button := _action_buttons[module]
	if quote != _mount_quotes.get(module, {}):
		for finger: int in _touches.keys():
			if _touches[finger] == button:
				_touches.erase(finger)
		button.disabled = true
		_mount_quotes[module] = quote
	button.disabled = not quote.allowed
	button.tooltip_text = quote.reason
	var details := _mount_details[module]
	details.text = MOUNT_ROW_DESCRIPTIONS[module]
	if quote.installed:
		button.text = "Снять в резерв"
	elif not quote.compatible:
		button.text = "Нет крепления"
		details.text = "Модуль в резерве · этому корпусу не подходит" if quote.stored and not quote.reason.is_empty() else quote.reason
	elif quote.stored:
		button.text = "Установить из резерва"
		details.text = "Модуль в резерве · установка бесплатна"
	elif quote.allowed:
		button.text = "Установить · %d кр." % quote.cost
	else:
		button.text = "%d кр. · не хватает средств" % quote.cost
	if button.disabled and quote.compatible and not quote.reason.is_empty():
		details.text = quote.reason


func _refresh_military() -> void:
	_refresh_service_buttons(MILITARY_SERVICES)
	var drive: Dictionary = _sim.jump_drive_status()
	_military_summary.text = "Топливо %d/%d · Отходы %d/%d ед." % [
		int(drive.military_fuel), int(drive.military_capacity), int(drive.military_waste), int(drive.waste_capacity)]
	_military_select.disabled = _sim.ship.dos_model >= 0 or not drive.have_military or drive.id == ShipSystems.DRIVE_MILITARY
	_military_select.text = "Активен" if drive.id == ShipSystems.DRIVE_MILITARY else "Выбрать «Арсенал»"
	if _sim.ship.dos_model >= 0:
		_military_select.text = "Активен" if drive.id == ShipSystems.DRIVE_MILITARY else "Верфь → DOS"
	for action: String in ["military_refuel", "military_waste"]:
		var button := _action_buttons[action]
		var offer: Dictionary = _sim.service_offer(action)
		if not drive.have_military:
			button.text = "Сначала установите привод"
		elif action == "military_refuel" and drive.military_fuel >= drive.military_capacity:
			button.text = "Бак полон"
		elif action == "military_waste" and int(drive.military_waste) == 0:
			button.text = "Отходов нет"
		elif offer.allowed:
			button.text = "%s %d ед. · %d кр." % [
				"Заправить" if action == "military_refuel" else "Сдать", int(offer.units), int(offer.cost)]
		else:
			button.text = "Недостаточно средств"


func _refresh_defense() -> void:
	_refresh_service_buttons(DEFENSE_SERVICES)
	var status: Dictionary = _sim.combat_equipment_status()
	_weapon_summary.text = "Курсовой лазер · «%s»" % status.name
	match status.damaged:
		"focus": _module_condition.text = "Повреждён лазер «Нить»"
		"ecm": _module_condition.text = "Повреждён модуль помех"
		_: _module_condition.text = "Восстанавливает повреждённое оборудование"
	if not status.damaged.is_empty():
		var names: PackedStringArray = []
		for fault: String in status.failures:
			names.append(preload("res://scripts/combat_systems.gd").FAULT_NAMES[fault])
		_module_condition.text = "Очередь ремонта · " + ", ".join(names)
	if status.damaged.is_empty():
		_action_buttons["combat_repair"].text = "Модули исправны"
	for id: String in _weapon_buttons:
		var button := _weapon_buttons[id]
		if id == "pulse":
			button.text = DosFit.equipment(_sim.combat.dos_gun).name if _sim.combat.dos_gun >= 0 else WEAPON_LABELS["pulse"]
		var selected: bool = status.weapon == id
		button.set_pressed_no_signal(selected)
		button.disabled = selected or not status.station or (id == "focus" and (not status.focus_owned or id in status.failures))
		button.add_theme_color_override("font_disabled_color", MINT if selected else MUTED)
	_refresh_turrets(status.get("turrets", {}))
	_sync_defense_page()


func _turret_quote(action: String, position: String) -> Dictionary:
	var offer: Dictionary = _sim.service_offer(action)
	var state: Dictionary = _sim.combat_equipment_status().get("turrets", {}).get(position, {})
	return {"hull": str(_sim.ship.hull_id), "weapon": str(state.get("weapon", "")),
		"allowed": bool(offer.allowed),
		"compatible": bool(offer.get("compatible", state.get("compatible", false))),
		"installed": bool(offer.installed), "stored": bool(offer.get("stored", false)),
		"cost": int(offer.cost), "reason": str(offer.get("reason", ""))}


func _refresh_turrets(turrets: Dictionary) -> void:
	for position: String in _turret_rows:
		var row := _turret_rows[position]
		var state: Dictionary = turrets.get(position, {})
		var compatible := bool(state.get("compatible", false))
		var weapon := str(state.get("weapon", ""))
		var name := str(state.get("name", WEAPON_LABELS.get(weapon, "Пусто")))
		row.title.text = "%s · %s" % [TURRET_POSITIONS[position], name if not weapon.is_empty() else "пусто"]
		row.detail.text = "Орудие не установлено. Выберите модуль." if weapon.is_empty() else ""
		if not compatible:
			row.detail.text = "У этого корпуса нет кормового крепления." if position == "aft" else "У этого корпуса нет крепления для этой турели."
		elif position == "aft":
			row.detail.text = "Фиксированное орудие стреляет назад." + (" Выберите модуль." if weapon.is_empty() else "")
		if compatible and float(state.get("heat", 0.0)) > 0.5:
			row.detail.text += (" · " if not row.detail.text.is_empty() else "") + "Нагрев · %.0f%%" % float(state.heat)
		if weapon == "dos":
			row.detail.text = "Для замены или продажи откройте «Верфь → DOS → Оснащение»."
		row.choices.visible = weapon != "dos" and (compatible or position != "aft")
		for kind: String in ["pulse", "focus", "remove"]:
			var action := "combat_turret_%s_%s" % [position, kind]
			var button := _turret_buttons[action]
			var quote := _turret_quote(action, position)
			if quote != _turret_quotes.get(action, {}):
				_cancel_button_touch(button)
				_turret_quotes[action] = quote
			button.disabled = not quote.allowed
			button.tooltip_text = quote.reason
			if kind == "remove":
				button.text = "В резерв"
			elif weapon == kind:
				button.text = "%s · %s" % [WEAPON_LABELS[kind], "установлен" if kind == "pulse" else "установлена"]
			elif quote.stored:
				button.text = "%s · из резерва" % WEAPON_LABELS[kind]
			elif quote.cost > 0:
				button.text = "%s · %d кр." % [WEAPON_LABELS[kind], quote.cost]
			else:
				button.text = str(WEAPON_LABELS[kind])
			if compatible and weapon.is_empty() and not quote.allowed and not quote.reason.is_empty() and kind == "pulse":
				row.detail.text = quote.reason
		row.detail.visible = not row.detail.text.is_empty()


func _request_turret_service(action: String, position: String) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING \
			or _equipment_page != EquipmentPage.DEFENSE or _defense_page != DefensePage.TURRETS:
		return
	var quote := _turret_quote(action, position)
	if quote != _turret_quotes.get(action, {}) or not quote.allowed:
		_refresh_defense()
		return
	_touches.clear()
	_scroll_gestures.clear()
	service_requested.emit(action)


func _refresh_navigation() -> void:
	var equipment: Dictionary = _sim.autopilot_equipment_status()
	_autopilot_button.disabled = not equipment.available
	_autopilot_button.text = "Снять в отсек" if equipment.installed else "Установить"
	_refresh_service_buttons(NAVIGATION_SERVICES)
	_service_row("cloud_analyzer").visible = not _sim.ship.cloud_analyzer
	_service_row("survey_scanner").visible = _sim.ship.cloud_analyzer
	var computer: Dictionary = _sim.navigation_computer_status()
	_action_buttons["navigation_computer"].text = "Снять в отсек" if computer.installed else "Установить"
	var telemetry: Dictionary = _sim.missile_telemetry_status()
	_action_buttons["missile_telemetry"].text = "Снять в отсек" if telemetry.installed else "Установить"
	var repair: Button = _action_buttons["jump_repair"]
	repair.text = "Перезапустить" if not repair.disabled else "Привод исправен"


func _refresh_ordnance() -> void:
	_refresh_service_buttons(ORDNANCE_SERVICES)
	var status: Dictionary = _sim.combat_equipment_status()
	var ecm: Dictionary = _sim.service_offer("combat_ecm_advanced")
	if ecm.has("reason"):
		_action_buttons["combat_ecm_advanced"].text = "Нужен базовый РЭБ"
	var rail_count: int = status.missile_slots.size()
	var rails: GridContainer = _missile_buttons[0].get_parent()
	rails.columns = 5 if rail_count > 8 else 4
	_rack_summary.text = "Ракеты %d / %d · Ложные цели %d / %d" % [
		int(status.missile_loaded), rail_count, int(status.decoy_count), CombatOrdnance.DECOY_CAPACITY]
	var unload: Dictionary = _sim.service_offer("combat_unload_missile")
	var unload_button: Button = _action_buttons["combat_unload_missile"]
	unload_button.disabled = not unload.allowed
	unload_button.text = "Сдать · +%d кр." % int(unload.cost) if unload.cost > 0 else "Выберите ракету"
	unload_button.tooltip_text = "Для выплаты нужен запас по балансу" if status.station and unload.cost > 0 and not unload.allowed else ""
	for index in range(_missile_buttons.size()):
		var button := _missile_buttons[index]
		button.visible = index < rail_count
		if not button.visible:
			continue
		var kind: String = status.missile_slots[index]
		var selected := index == int(status.missile_slot)
		button.text = "%d · %s" % [index + 1, CombatOrdnance.PROFILES.get(kind, {}).get("name", "Пусто")]
		button.set_pressed_no_signal(selected)
		button.disabled = selected or not status.station or kind.is_empty()
		button.add_theme_color_override("font_disabled_color", MINT if selected else MUTED)
	for action: String in ["combat_missile_dart", "combat_missile_lance", "combat_decoy"]:
		var button: Button = _action_buttons[action]
		var offer: Dictionary = _sim.service_offer(action)
		if offer.installed:
			button.text = "Нужна пусковая" if action != "combat_decoy" and not status.launcher_fitted else "Все места заняты"
		elif offer.allowed:
			button.text = "Купить · %d кр." % int(offer.cost)


func _refresh_service_buttons(actions: Array) -> void:
	for action: String in actions:
		var offer: Dictionary = _sim.service_offer(action)
		var button := _action_buttons[action]
		button.disabled = not offer.allowed
		if offer.installed:
			button.text = "Установлено"
		elif not bool(offer.get("stock", true)):
			button.text = "Нет в этом порту"
		elif action in ["refuel", "jump_refuel"] and offer.cost == 0:
			button.text = "Бак полон"
		elif action == "repair" and offer.cost == 0:
			button.text = "Корпус цел"
		elif button.disabled:
			button.text = "%d кр. · не хватает средств" % offer.cost
		else:
			var verb := "Установить"
			match action:
				"refuel", "jump_refuel": verb = "Заправить"
				"repair", "combat_repair": verb = "Починить"
			button.text = "%s · %d кр." % [verb, offer.cost]


func _show_page() -> void:
	var crew_open := not _fuel_only and _station_page == StationPage.CREW
	var yard_open := not _fuel_only and _station_page == StationPage.YARD
	var customs_open := not _fuel_only and _station_page == StationPage.CUSTOMS
	var berth_open := not _fuel_only and _station_page == StationPage.BERTH
	var bank_open := not _fuel_only and _station_page == StationPage.BANK
	var mining_open := not _fuel_only and _station_page == StationPage.MINING
	_title.text = "Портовые службы"
	if _fuel_only:
		_title.text = "Топливо"
	elif crew_open:
		_title.text = "Экипаж"
	elif yard_open:
		_title.text = "Верфь"
	elif customs_open:
		_title.text = "Таможня"
	elif berth_open:
		_title.text = "Портовый счёт"
	elif bank_open:
		_title.text = "Банк"
	elif mining_open:
		_title.text = "Оснащение корабля"
	_crew_toggle.text = "Сервис" if crew_open else "Экипаж"
	_crew_toggle.visible = not _fuel_only
	_yard_toggle.text = "Сервис" if yard_open else "Верфь"
	_yard_toggle.visible = not _fuel_only and _sim.shipyard_available()
	_customs_toggle.text = "Сервис" if customs_open else "Таможня"
	_customs_toggle.visible = not _fuel_only
	_berth_toggle.text = "Сервис" if berth_open else "Сборы"
	_berth_toggle.visible = not _fuel_only
	_mining_toggle.text = "Сервис" if mining_open else "Оснащение"
	_mining_toggle.visible = not _fuel_only
	_port_details.visible = not _fuel_only
	_bank_toggle.visible = not _fuel_only and (bank_open or _station_page == StationPage.SERVICES) and _bank_available()
	_bank_toggle.text = "К службам" if bank_open else "Банк"
	_gauges.visible = not (crew_open or yard_open or customs_open or berth_open or bank_open or mining_open)
	_services.visible = not _fuel_only and _station_page == StationPage.SERVICES
	_crew.visible = crew_open
	_yard.visible = yard_open
	_customs.visible = customs_open
	_berth.visible = berth_open
	_bank.visible = bank_open
	_equipment.visible = mining_open
	_mining_section.visible = _equipment_page == EquipmentPage.FLIGHT
	_mining_scroll.visible = _equipment_page == EquipmentPage.FLIGHT
	_mining.visible = _equipment_page == EquipmentPage.FLIGHT
	_defense.visible = _equipment_page == EquipmentPage.DEFENSE
	_navigation.visible = _equipment_page == EquipmentPage.NAVIGATION
	_ordnance.visible = _equipment_page == EquipmentPage.ORDNANCE
	_military.visible = _equipment_page == EquipmentPage.MILITARY
	_rig_equipment.visible = _equipment_page == EquipmentPage.RIGS
	for page: int in _equipment_tabs:
		var tab := _equipment_tabs[page]
		var selected := page == _equipment_page
		tab.set_pressed_no_signal(selected)
		tab.disabled = selected
	_transfers.visible = _fuel_only


func _toggle_station_page(page: StationPage) -> void:
	if not is_open() or _fuel_only:
		return
	if page == StationPage.YARD and not _sim.shipyard_available():
		return
	if page == StationPage.BANK and _station_page != page and not _bank_available():
		return
	_station_page = StationPage.SERVICES if _station_page == page else page
	_yard_sale_id = ""
	_touches.clear()
	_show_page()
	refresh()


func _build_crew(parent: VBoxContainer) -> void:
	_crew = VBoxContainer.new()
	_crew.add_theme_constant_override("separation", 12)
	parent.add_child(_crew)
	var overview := HBoxContainer.new()
	_crew.add_child(overview)
	_crew_summary = _label(overview, "", 21, TEXT)
	_crew_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_crew_payroll = _label(overview, "", 17, MUTED)
	_crew_next = _button(overview)
	_crew_next.custom_minimum_size.y = 44
	_crew_next.pressed.connect(_turn_crew_page)
	_crew_buttons.append(_crew_next)
	var panels := HBoxContainer.new()
	panels.add_theme_constant_override("separation", 12)
	_crew.add_child(panels)
	var candidates := _crew_column(panels, "Кандидаты в порту")
	var members := _crew_column(panels, "На борту")
	_crew_empty = _label(members, "На борту пока только пилот.", 17, MUTED)
	_crew_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for index in range(Crew.CAPACITY):
		var candidate := _crew_card(candidates)
		candidate.terms = _button(candidate.actions)
		candidate.terms.pressed.connect(_crew_interview.bind(index))
		_crew_buttons.append(candidate.terms)
		candidate.hire = _button(candidate.actions)
		candidate.hire.pressed.connect(_request_crew.bind("hire", index))
		_crew_buttons.append(candidate.hire)
		_crew_candidate_rows.append(candidate)

		var member := _crew_card(members)
		member.pay = _button(member.actions)
		member.pay.pressed.connect(_request_crew.bind("pay", index))
		member.dismiss = _button(member.actions)
		member.dismiss.text = "Уволить"
		member.dismiss.pressed.connect(_request_crew.bind("dismiss", index))
		_crew_buttons.append_array([member.pay, member.dismiss])
		_crew_member_rows.append(member)
	_crew.hide()


func _crew_column(parent: HBoxContainer, title: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = 338.0
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_theme_constant_override("separation", 8)
	parent.add_child(column)
	_label(column, title, 20, TEXT)
	return column


func _crew_card(parent: VBoxContainer) -> Dictionary:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("112631"), Color("263f4b"), 9, 10))
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 5)
	panel.add_child(content)
	var title := _label(content, "", 20, TEXT)
	var role := _label(content, "", 16, MINT)
	role.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var detail := _label(content, "", 15, MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	content.add_child(actions)
	return {"panel": panel, "title": title, "role": role, "detail": detail, "actions": actions, "id": -1}


func _crew_page_size() -> int:
	return 1 if get_viewport().get_visible_rect().size.y < 600.0 else Crew.CAPACITY


func _turn_crew_page() -> void:
	if not is_open() or _station_page != StationPage.CREW:
		return
	var count := maxi(_sim.crew_candidates().size(), _sim.crew_status().count)
	_crew_page = (_crew_page + 1) % maxi(1, ceili(float(count) / _crew_page_size()))
	_touches.clear()
	_refresh_crew()


func _crew_interview(index: int) -> void:
	var row := _crew_candidate_rows[index]
	if not is_open() or _station_page != StationPage.CREW or row.id < 0 or row.terms.disabled:
		return
	var options: Array = Crew.interview(row.id, 0).terms.duplicate()
	if row.id < Crew.WATCH_BASE:
		options.push_front(0)
	var pos := options.find(row.weekly)
	_crew_ask[row.id] = options[(pos + 1) % options.size()]
	_touches.clear()
	_refresh_crew()


func _refresh_crew() -> void:
	var status: Dictionary = _sim.crew_status()
	var candidates: Array = _sim.crew_candidates()
	var members: Array = status.members
	var pages := maxi(1, ceili(float(maxi(candidates.size(), members.size())) / _crew_page_size()))
	_crew_page = mini(_crew_page, pages - 1)
	_crew_summary.add_theme_font_size_override("font_size", 16 if _crew_page_size() == 1 else 21)
	_crew_payroll.add_theme_font_size_override("font_size", 14 if _crew_page_size() == 1 else 17)
	_crew_next.visible = pages > 1
	_crew_next.text = "Вахта %d/%d  ›" % [_crew_page + 1, pages]
	var offset := _crew_page_size() * _crew_page
	candidates = candidates.slice(offset, offset + _crew_page_size())
	var total := members.size()
	_crew_summary.text = "Места %d / %d" % [status.count, status.capacity]
	if _sim.ship.crew_required() > 0:
		_crew_summary.text += " · нужно %d" % _sim.ship.crew_required()
	var arrears := int(status.arrears)
	if arrears > 0:
		_crew_payroll.text = "Задолженность %d кр." % arrears
	elif not members.is_empty():
		_crew_payroll.text = "Следующая выплата через %s" % _crew_eta(float(status.next_due))
	_crew_payroll.visible = not members.is_empty()
	_crew_payroll.add_theme_color_override("font_color", AMBER if arrears > 0 else MUTED)
	_crew_empty.visible = members.is_empty()
	var aboard: Array[int] = []
	for member: Dictionary in members:
		aboard.append(int(member.id))
	members = members.slice(offset, offset + _crew_page_size())
	for index in range(_crew_candidate_rows.size()):
		var row := _crew_candidate_rows[index]
		row.panel.visible = index < candidates.size()
		row.id = -1
		if not row.panel.visible:
			continue
		var candidate: Dictionary = candidates[index]
		row.id = int(candidate.id)
		var asked: int = _crew_ask.get(row.id, int(Crew.interview(row.id, 0).asking) if row.id >= Crew.WATCH_BASE else 0)
		var proposal := Crew.interview(row.id, asked)
		row.weekly = asked
		row.terms.text = "Договор" if asked == 0 else "%d кр./нед." % asked
		row.terms.disabled = row.id in aboard or total >= int(status.capacity)
		if asked != 0:
			candidate = proposal
		row.title.text = str(candidate.name)
		row.title.clip_text = true
		row.role.text = _crew_role(str(candidate.role))
		row.detail.text = "Жалованье %d кр. каждые 4:00" % int(candidate.wage)
		if asked != 0:
			row.detail.text = "Согласен на %d кр. в неделю" % asked if proposal.accepted else "Отказ · минимум %d кр. в неделю" % int(proposal.minimum)
		row.hire.disabled = row.terms.disabled or candidate.fee > _sim.credits or (asked != 0 and not proposal.accepted)
		if row.id in aboard:
			row.hire.text = "Уже на борту"
		elif total >= int(status.capacity):
			row.hire.text = "Нет места"
		elif asked != 0 and not proposal.accepted:
			row.hire.text = "Отказ"
		elif int(candidate.fee) > int(_sim.credits):
			row.hire.text = "Нужно %d кр." % int(candidate.fee)
		else:
			row.hire.text = "Нанять · %d кр." % int(candidate.fee)
	for index in range(_crew_member_rows.size()):
		var row := _crew_member_rows[index]
		row.panel.visible = index < members.size()
		row.id = -1
		if not row.panel.visible:
			continue
		var member: Dictionary = members[index]
		var debt := int(member.get("arrears", member.get("debt", 0)))
		row.id = int(member.id)
		row.title.text = str(member.name)
		row.title.clip_text = true
		row.role.text = _crew_role(str(member.role))
		row.role.add_theme_color_override("font_color", AMBER if debt > 0 else MINT)
		row.detail.text = "Жалованье %d кр. через %s" % [int(member.wage), _crew_eta(float(member.next_due))]
		if member.weekly:
			row.detail.text = "%d кр./нед. · до выплаты %s" % [member.wage, _crew_eta(member.next_due)]
		if debt > 0:
			row.detail.text += "\nДолг %d кр. · Не на вахте" % debt
		row.pay.visible = debt > 0
		var payment := mini(debt, int(_sim.credits))
		row.pay.disabled = not bool(member.get("can_pay", payment > 0))
		row.pay.text = "Внести %d кр." % payment if payment > 0 else "Погасить долг"
		row.dismiss.disabled = not bool(member.get("can_dismiss", debt == 0))
		row.dismiss.tooltip_text = "Сначала погасите долг" if debt > 0 else ""


func _request_crew(action: String, index: int) -> void:
	if not is_open() or _station_page != StationPage.CREW:
		return
	var row := _crew_candidate_rows[index] if action == "hire" else _crew_member_rows[index]
	var button: Button = row[action]
	if row.id >= 0 and button.is_visible_in_tree() and not button.disabled:
		_touches.clear()
		if action == "hire" and row.weekly > 0:
			crew_contract_requested.emit(row.id, row.weekly)
		else:
			crew_requested.emit(action, int(row.id))


func _crew_eta(due: float) -> String:
	var seconds := ceili(maxf(0.0, due - float(_sim.orbit_time)))
	if seconds >= 86400:
		return "%d сут. %d ч." % [floori(seconds / 86400.0), floori((seconds % 86400) / 3600.0)]
	return "%d:%02d" % [floori(seconds / 60.0), seconds % 60]


static func _crew_role(role: String) -> String:
	if role == "watch":
		return "Вахта · обслуживание крупного корабля"
	if role == "engineer":
		return "Механик · ремонт дешевле на 1 кр. за 1% корпуса"
	return "Штурман · зарядка прыжка за 2,2 с"


func _build_yard(parent: VBoxContainer) -> void:
	_yard = VBoxContainer.new()
	_yard.add_theme_constant_override("separation", 12)
	parent.add_child(_yard)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_yard.add_child(tabs)
	var yard_labels := {YardPage.OFFERS: "В продаже", YardPage.CATALOG: "Каталог", YardPage.HANGAR: "Ангар", YardPage.TRANSPORT: "Рейсы", YardPage.DOS: "DOS"}
	for page: YardPage in yard_labels:
		var tab := _button(tabs)
		tab.text = yard_labels[page]
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.toggle_mode = true
		tab.pressed.connect(_select_yard_page.bind(page))
		_yard_tabs[page] = tab
	_yard_offers = VBoxContainer.new()
	_yard_offers.add_theme_constant_override("separation", 8)
	_yard.add_child(_yard_offers)
	var hulls := HBoxContainer.new()
	hulls.add_theme_constant_override("separation", 12)
	_yard_offers.add_child(hulls)
	for _slot in range(YARD_OFFER_SLOTS):
		_yard_rows.append(_yard_card(hulls))
	_yard_stock_hint = _label(_yard_offers, "", 16, MINT)
	var terms := _label(_yard_offers,
		"При покупке старый корпус остаётся в ангаре этого порта. Оборудование, топливо, экипаж, пассажиры и груз переходят на выбранный корабль.",
		16, MUTED)
	terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_build_dos_yard()
	_build_yard_catalog()
	_build_yard_hangar()
	_build_player_transport()
	_yard.hide()


func _yard_card(parent: HBoxContainer) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 338.0
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(Color("112631"), Color("263f4b"), 9, 14))
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var title := _label(content, "", 24, TEXT)
	var description := _label(content, "", 16, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var hold := _label(content, "", 17, MINT)
	hold.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var crew := _label(content, "", 17, TEXT)
	crew.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var mobility := _label(content, "", 16, MUTED)
	mobility.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cost := _label(content, "", 17, TEXT)
	cost.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var reason := _label(content, "", 16, AMBER)
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var exchange := _button(content)
	var purchase := _button(content)
	var row := {"id": "", "quote": [], "panel": panel, "title": title, "description": description,
		"hold": hold, "crew": crew, "mobility": mobility, "cost": cost, "reason": reason,
		"exchange": exchange, "purchase": purchase}
	exchange.pressed.connect(func() -> void: _request_yard_exchange(str(row.id)))
	purchase.pressed.connect(func() -> void: _request_yard_purchase(str(row.id)))
	panel.hide()
	return row


func _refresh_yard() -> void:
	_yard_offers.visible = _yard_page == YardPage.OFFERS
	_dos_yard.visible = _yard_page == YardPage.DOS
	_yard_catalog.visible = _yard_page == YardPage.CATALOG
	_yard_hangar.visible = _yard_page == YardPage.HANGAR
	_transport.visible = _yard_page == YardPage.TRANSPORT
	for page: int in _yard_tabs:
		var tab := _yard_tabs[page]
		tab.set_pressed_no_signal(page == _yard_page)
		tab.disabled = page == _yard_page
	match _yard_page:
		YardPage.OFFERS: _refresh_yard_offers()
		YardPage.DOS: _refresh_dos_yard()
		YardPage.CATALOG: _refresh_yard_catalog()
		YardPage.HANGAR: _refresh_yard_hangar()
		YardPage.TRANSPORT: _refresh_player_transport()


func _select_yard_page(page: YardPage) -> void:
	if not _yard_actions_available() or page == _yard_page:
		return
	_yard_page = page
	_yard_sale_id = ""
	_touches.clear()
	_scroll_gestures.clear()
	_refresh_yard()


func _refresh_yard_offers() -> void:
	var offers: Array[Dictionary] = _sim.shipyard_offers()
	_yard_stock_hint.text = "Обновление предложения · %s." % _sim.calendar_stamp(float(_sim.shipyard_restock_time()))
	for slot in range(_yard_rows.size()):
		var row := _yard_rows[slot]
		var offer := offers[slot] if slot < offers.size() else {}
		var signature := _yard_catalog_quote_signature(offer)
		if row.quote != signature:
			for finger: int in _touches.keys():
				if _touches[finger] == row.exchange or _touches[finger] == row.purchase:
					_touches.erase(finger)
			# Disabling also cancels a mouse or keyboard press on a rebound button.
			row.exchange.disabled = true
			row.purchase.disabled = true
			row.id = str(offer.get("id", ""))
			row.quote = signature
		row.panel.visible = not offer.is_empty()
		if not offer.is_empty():
			_update_yard_card(row, offer)


func _update_yard_card(row: Dictionary, offer: Dictionary) -> void:
	row.title.text = str(offer.name)
	row.description.text = str(offer.description)
	row.crew.text = "Специалисты для выхода · %d" % int(offer.crew_required)
	var positive: Vector3 = offer.thrust_positive
	var negative: Vector3 = offer.thrust_negative
	row.mobility.text = "Масса %d т · крен %d°/с\nТяга, кН · вперёд/назад %d/%d\nВлево/вправо %d/%d · вверх/вниз %d/%d" % [
		roundi(float(offer.dry_mass)), roundi(rad_to_deg(float(offer.roll_rate))),
		roundi(negative.z), roundi(positive.z), roundi(negative.x), roundi(positive.x),
		roundi(positive.y), roundi(negative.y),
	]
	row.hold.text = "Трюм %d ед. · с расширением %d" % [int(offer.cargo), int(offer.expanded_cargo)]
	if _sim.ship.cargo_upgraded:
		row.hold.text = "Трюм %d ед. с установленным расширением" % int(offer.cargo_capacity)
	row.hold.text += " · Ракетных мест %d" % int(offer.missile_rails)
	row.crew.text += " · " + _turret_fit_line(str(offer.id), true)
	row.hold.tooltip_text = _hull_mounts_line(str(offer.id))
	var installed := bool(offer.installed)
	var net := int(offer.net_cost)
	row.cost.text = "Цена %d кр." % int(offer.price)
	if not installed:
		row.cost.text += " · Зачёт %d кр." % int(offer.trade_in)
	var exchange_reason := "" if installed or offer.available else str(offer.reason)
	var purchase_reason := "" if installed or offer.purchase_ok else str(offer.purchase_reason)
	var reserve := _yard_reserve_note(offer) if offer.available or offer.purchase_ok else ""
	_update_yard_reason(row.reason, exchange_reason, purchase_reason, "Обмен", "Покупка", reserve)
	row.exchange.disabled = installed or not bool(offer.available)
	row.purchase.visible = not installed or bool(offer.purchase_ok)
	row.purchase.disabled = not bool(offer.purchase_ok)
	row.purchase.text = "Купить за %d кр." % int(offer.purchase_cost)
	if installed:
		row.exchange.text = "Ваш корабль"
	elif net >= 0:
		row.exchange.text = "Обменять · доплата %d кр." % net
	else:
		row.exchange.text = "Обменять · к получению %d кр." % -net


func _request_yard_exchange(id: String) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.OFFERS:
		return
	for row: Dictionary in _yard_rows:
		if row.id == id and row.exchange.is_visible_in_tree() and not row.exchange.disabled:
			if row.quote != _yard_catalog_quote_signature(_sim.shipyard_offer(id)):
				_refresh_yard_offers()
				return
			_touches.clear()
			ship_exchange_requested.emit(id)
			return


func _request_yard_purchase(id: String) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.OFFERS:
		return
	for row: Dictionary in _yard_rows:
		if row.id == id and row.purchase.is_visible_in_tree() and not row.purchase.disabled:
			if row.quote != _yard_catalog_quote_signature(_sim.shipyard_offer(id)):
				_refresh_yard_offers()
				return
			_touches.clear()
			ship_yard_requested.emit("purchase", id)
			return


func _build_dos_yard() -> void:
	_dos_yard = VBoxContainer.new()
	_dos_yard.add_theme_constant_override("separation", 6)
	_yard.add_child(_dos_yard)
	var modes := HBoxContainer.new()
	_dos_yard.add_child(modes)
	for title: String in ["Корабли · 57", "Приводы", "Оснащение · 66"]:
		var tab := _catalog_button(modes, title)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tab.pressed.connect(_dos_change.bind(_dos_controls.size(), 0))
		_dos_controls.append(tab)
	var nav := HBoxContainer.new()
	_dos_yard.add_child(nav)
	for direction: int in [-5, -1, 0, 1, 5]:
		if direction == 0:
			_dos_title = _label(nav, "", 18, MINT)
			_dos_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_dos_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_dos_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			continue
		var button := _catalog_button(nav, "%+d" % direction)
		button.custom_minimum_size.x = 52.0
		button.pressed.connect(_dos_change.bind(-1, direction))
		_dos_controls.append(button)
	_dos_detail = _label(_dos_yard, "", 16, MUTED)
	_dos_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	_dos_yard.add_child(actions)
	_dos_slot_button = _catalog_button(actions, "")
	_dos_slot_button.pressed.connect(_cycle_dos_slot)
	_dos_controls.append(_dos_slot_button)
	_dos_apply = _catalog_button(actions, "")
	_dos_apply.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dos_apply.pressed.connect(_dos_submit)
	_dos_controls.append(_dos_apply)
	_dos_yard.hide()


func _dos_change(mode: int, step: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.DOS:
		return
	if mode >= 0:
		_dos_mode = mode
	var low: int = [15, 1, 0][_dos_mode]
	var count: int = [57, 13, 66][_dos_mode]
	_dos_positions[_dos_mode] = low + posmod(_dos_positions[_dos_mode] - low + step, count)
	_touches.clear()
	_refresh_dos_yard()


func _dos_quote() -> Dictionary:
	var id := _dos_positions[_dos_mode]
	match _dos_mode:
		0: return _sim.dos_yard_offer(id)
		1: return _sim.dos_drive_offer(id)
	return _sim.dos_item_offer(id, _dos_slot if _dos_slot_button.visible else "nose")


func _cycle_dos_slot() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.DOS or not _dos_slot_button.visible:
		return
	var count := int(DosFit.ship(_sim.ship.dos_model).get("guns", 0))
	if count < 2:
		return
	var ids := DOS_SLOTS.keys()
	_dos_slot = ids[(ids.find(_dos_slot) + 1) % count]
	_touches.clear()
	_refresh_dos_yard()


func _refresh_dos_yard() -> void:
	for i in range(3):
		_dos_controls[i].disabled = _dos_mode == i
	var id := _dos_positions[_dos_mode]
	var model: int = _sim.ship.dos_model
	var guns := int(DosFit.ship(model).get("guns", 0))
	if DOS_SLOTS.keys().find(_dos_slot) >= guns or _dos_mode != 2:
		_dos_slot = "nose"
	_dos_slot_button.visible = guns > 1 and _dos_mode == 2 and (id in DosFit.WEAPONS or id == 65)
	_dos_slot_button.text = "%s ›" % DOS_SLOTS[_dos_slot]
	var onboard := "Выберите корабль DOS"
	if model >= 0:
		var room: int = _sim.dos_free_mass(model, _sim.ship.dos_drive)
		var remaining := "свободно %d т" % room if room >= 0 else "перегруз %d т" % -room
		onboard = "%s · %s · %s" % [_sim.ship.active_name(), _sim.ship.drive_name(), remaining]
	var action := "Установить"
	if _dos_mode == 0:
		var spec := DosFit.ship(id)
		_dos_title.text = "%02d/57 · %s" % [id - 14, spec.name]
		var power := DosFit.drive(spec.drive)
		var unit := str(power.get("name", "Особый привод"))
		if spec.fixed:
			unit += " · встроен"
		if spec.drive == 1:
			unit += " · без прыжков"
		_dos_detail.text = "%d т · отсеки %d т · экипаж с пилотом %d · орудия %d · ракеты %d\n%s\n%s" % [
			spec.mass, spec.capacity, spec.crew, spec.guns, spec.missiles, unit, onboard]
		action = "Обменять корабль"
	elif _dos_mode == 1:
		var drive := DosFit.drive(id)
		_dos_title.text = "%02d/13 · %s" % [id, drive.name]
		var span := "без прыжков" if id == 1 else ("военное топливо" if id >= 10 else "водород")
		if id > 1 and DosFit.accepts(model, id):
			span += " · до %.2f св. г." % (DosFit.maximum(model, id) / 100.0)
		_dos_detail.text = "%d т · %s\n%s" % [drive.mass, span, onboard]
		action = "Заменить привод"
	else:
		var item := DosFit.equipment(id)
		_dos_title.text = "%02d/66 · %s" % [id + 1, item.name]
		var use: String = DosEquipment.DESCRIPTION.get(id, "поставки на верфи" if item.stock else "специальное оснащение")
		_dos_detail.text = "%d т · %s\n%s" % [item.mass, use, onboard]
		if id in CombatOrdnance.DOS_ROUNDS or id in [2, 3]:
			action = "Зарядить"
		if id in [10, 16, 24] and _sim.service_offer(DosFit.SERVICES[id]).installed:
			action = "Снять в резерв"
	_dos_signature = _dos_quote()
	if _dos_signature.get("sale", false):
		action = "Продать"
	elif _dos_mode == 2 and (id in DosFit.WEAPONS or id == 65) and _dos_signature.get("current", -1) >= 0:
		action = "Заменить орудие"
	var price := int(_dos_signature.cost)
	_dos_apply.disabled = not _dos_signature.allowed
	var cost := "%d кр." % price if price >= 0 else "доплата вам %d кр." % -price
	_dos_apply.text = "%s · %s" % [action, cost]
	if _dos_apply.disabled:
		_dos_apply.text = str(_dos_signature.reason)
		if _dos_mode == 0 and DosFit.ship(id).regular and model != id:
			_dos_apply.text += " · %s" % cost
	_dos_apply.tooltip_text = _dos_apply.text


func _dos_submit() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.DOS:
		return
	var current := _dos_quote()
	if not current.allowed or current != _dos_signature:
		_refresh_dos_yard()
		return
	_touches.clear()
	var action: String = ["dos_exchange", "dos_drive", "dos_item"][_dos_mode]
	if _dos_slot_button.visible and _dos_slot != "nose":
		action = "dos_mount_" + _dos_slot
	ship_yard_requested.emit(action, str(_dos_positions[_dos_mode]))


func _build_yard_catalog() -> void:
	_yard_catalog = VBoxContainer.new()
	_yard_catalog.add_theme_constant_override("separation", 8)
	_yard.add_child(_yard_catalog)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 12)
	_yard_catalog.add_child(columns)
	var browser := VBoxContainer.new()
	browser.custom_minimum_size.x = 258.0
	browser.add_theme_constant_override("separation", 4)
	columns.add_child(browser)
	_yard_catalog_filter = _catalog_button(browser, "Все классы")
	_yard_catalog_filter.tooltip_text = "Выбрать следующий класс кораблей"
	_yard_catalog_filter.pressed.connect(_cycle_yard_catalog_role)
	for slot in range(CATALOG_HULLS_PER_PAGE):
		var row := _catalog_button(browser, "")
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.toggle_mode = true
		row.pressed.connect(_select_yard_catalog_model.bind(slot))
		_yard_catalog_rows.append(row)
	var pager := HBoxContainer.new()
	browser.add_child(pager)
	_yard_catalog_prev = _catalog_button(pager, "Назад")
	_yard_catalog_prev.pressed.connect(_turn_yard_catalog_page.bind(-1))
	_yard_catalog_position = _label(pager, "", 15, MUTED)
	_yard_catalog_position.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_yard_catalog_position.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_yard_catalog_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_catalog_next = _catalog_button(pager, "Далее")
	_yard_catalog_next.pressed.connect(_turn_yard_catalog_page.bind(1))

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(Color("112631"), Color("263f4b"), 9, 10))
	columns.add_child(panel)
	var details := VBoxContainer.new()
	details.add_theme_constant_override("separation", 5)
	panel.add_child(details)
	_yard_catalog_title = _label(details, "", 22, TEXT)
	_yard_catalog_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_yard_catalog_stats = _label(details, "", 16, MINT)
	_yard_catalog_details = _label(details, "", 16, MUTED)
	_yard_catalog_reason = _label(details, "", 15, AMBER)
	for label: Label in [_yard_catalog_stats, _yard_catalog_details, _yard_catalog_reason]:
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	details.add_child(actions)
	_yard_catalog_exchange = _catalog_button(actions, "Обменять")
	_yard_catalog_exchange.pressed.connect(_request_yard_catalog_action.bind("catalog_exchange"))
	_yard_catalog_purchase = _catalog_button(actions, "Купить")
	_yard_catalog_purchase.pressed.connect(_request_yard_catalog_action.bind("catalog_purchase"))
	for button: Button in [_yard_catalog_exchange, _yard_catalog_purchase]:
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_yard_catalog.hide()


static func _catalog_button(parent: Container, title: String) -> Button:
	var button := _button(parent)
	button.custom_minimum_size.y = 44.0
	button.add_theme_font_size_override("font_size", 15)
	button.text = title
	return button


func _refresh_yard_catalog() -> void:
	var role: String = YARD_CATALOG_ROLES.keys()[_yard_catalog_filter_index]
	var records := _yard_catalog_models.filter(func(model: Dictionary) -> bool: return role.is_empty() or model.role == role)
	var pages := maxi(1, ceili(float(records.size()) / CATALOG_HULLS_PER_PAGE))
	_yard_catalog_page = clampi(_yard_catalog_page, 0, pages - 1)
	var first := _yard_catalog_page * CATALOG_HULLS_PER_PAGE
	var visible_models := records.slice(first, first + CATALOG_HULLS_PER_PAGE)
	if visible_models.is_empty():
		_yard_catalog_id = ""
	elif visible_models.all(func(model: Dictionary) -> bool: return model.id != _yard_catalog_id):
		_yard_catalog_id = str(visible_models[0].id)
	_yard_catalog_filter.text = "%s · %d" % [YARD_CATALOG_ROLES[role], records.size()]
	_yard_catalog_position.text = "%d / %d" % [_yard_catalog_page + 1, pages]
	_yard_catalog_prev.disabled = _yard_catalog_page == 0
	_yard_catalog_next.disabled = _yard_catalog_page == pages - 1
	for slot in range(_yard_catalog_rows.size()):
		var button := _yard_catalog_rows[slot]
		button.visible = slot < visible_models.size()
		var model: Dictionary = visible_models[slot] if button.visible else {}
		button.text = str(model.get("name", ""))
		button.tooltip_text = button.text
		button.set_meta("hull", str(model.get("id", "")))
		button.set_pressed_no_signal(button.visible and model.id == _yard_catalog_id)
	_refresh_yard_catalog_quote()


func _refresh_yard_catalog_quote() -> void:
	var offer: Dictionary = _sim.shipyard_catalog_offer(_yard_catalog_id)
	var signature := _yard_catalog_quote_signature(offer)
	if signature != _yard_catalog_signature:
		_touches.clear()
		_yard_catalog_purchase.disabled = true
		_yard_catalog_exchange.disabled = true
		_yard_catalog_signature = signature
	if offer.is_empty():
		_yard_catalog_title.text = "В этом классе пока нет кораблей."
		for element: Control in [_yard_catalog_stats, _yard_catalog_details, _yard_catalog_reason, _yard_catalog_purchase, _yard_catalog_exchange]:
			element.hide()
		return
	_yard_catalog_title.text = str(offer.name)
	_yard_catalog_stats.show()
	var mechanics := "Трюм %d ед. · масса %d т · ракетных мест %d\nСпециалистов %d · крен %d°/с · вперёд %d кН" % [
		int(offer.cargo_capacity), roundi(float(offer.dry_mass)), int(offer.missile_rails), int(offer.crew_required),
		roundi(rad_to_deg(float(offer.roll_rate))), roundi(float(offer.thrust_negative.z)),
	]
	var hull_id := str(offer.id)
	var compact := get_viewport().get_visible_rect().size.x < 900.0
	_yard_catalog_stats.tooltip_text = mechanics + "\n" + _hull_mounts_line(hull_id)
	if compact:
		_yard_catalog_stats.text = "Трюм %d · %d т · ракеты %d · специалисты %d\n%s" % [int(offer.cargo_capacity),
			roundi(float(offer.dry_mass)), int(offer.missile_rails), int(offer.crew_required), _hull_mounts_line(hull_id, true)]
	else:
		_yard_catalog_stats.text = _yard_catalog_stats.tooltip_text
	_yard_catalog_details.show()
	var description := str(offer.description)
	_yard_catalog_details.tooltip_text = description
	_yard_catalog_details.text = description.get_slice(". ", 0).trim_suffix(".") + "." if compact else description
	var reserve := _yard_reserve_note(offer, compact) if offer.available or offer.purchase_ok else ""
	if not reserve.is_empty():
		_yard_catalog_details.text += "\n" + reserve
		_yard_catalog_details.tooltip_text += "\n" + _yard_reserve_note(offer)
	elif offer.stocked:
		_yard_catalog_details.text += "\nВ наличии на этой верфи"
	elif _sim.docked == int(offer.supplier):
		_yard_catalog_details.text += "\nЦена заказа включает доставку"
	_update_yard_reason(_yard_catalog_reason, "" if offer.available else str(offer.reason),
		"" if offer.purchase_ok else str(offer.purchase_reason), "Обмен", "Покупка")
	_yard_catalog_purchase.visible = not bool(offer.installed)
	_yard_catalog_purchase.disabled = not bool(offer.purchase_ok)
	_yard_catalog_purchase.text = "Купить · %d кр." % int(offer.purchase_cost)
	_yard_catalog_exchange.visible = not bool(offer.installed)
	_yard_catalog_exchange.disabled = not bool(offer.available)
	var net := int(offer.net_cost)
	_yard_catalog_exchange.text = "Обмен · %d кр." % net if net >= 0 else "Получить %d кр." % -net


static func _yard_catalog_quote_signature(offer: Dictionary) -> Array:
	if offer.is_empty():
		return []
	return [offer.id, offer.get("stocked", false), offer.net_cost, offer.purchase_cost, offer.available, offer.purchase_ok,
		offer.reason, offer.purchase_reason, offer.get("stores_modules", []), offer.get("stores_turrets", [])]


static func _turret_fit_line(hull_id: String, compact := false) -> String:
	var mounts := ShipSystems.gun_mounts_for(hull_id)
	var turrets := ""
	match mounts & 3:
		1: turrets = "Турель сверху" if compact else "Турель верхняя"
		2: turrets = "Турель снизу" if compact else "Турель нижняя"
		3: turrets = "Турели обе" if compact else "Турели верхняя и нижняя"
	if (mounts & ShipSystems.AFT_MOUNT) != 0:
		var aft := "Кормовое орудие" if turrets.is_empty() else ("кормовое" if compact else "кормовое орудие")
		return aft if turrets.is_empty() else turrets + " · " + aft
	return turrets if not turrets.is_empty() else "Турелей нет"


static func _hull_mounts_line(hull_id: String, compact := false) -> String:
	var modules := PackedStringArray()
	for module: String in ShipSystems.FIT_MODULES:
		if ShipSystems.mounts_module_for(hull_id, module):
			modules.append(MOUNT_SHORT_NAMES[module])
	var mounts := "добычных креплений нет" if modules.is_empty() else ", ".join(modules)
	return "%s · %s" % [_turret_fit_line(hull_id, compact), mounts]


static func _yard_reserve_note(offer: Dictionary, compact := false) -> String:
	var modules := PackedStringArray()
	for module: String in offer.get("stores_modules", []):
		modules.append(str(ShipSystems.MOUNT_MODULE_NAMES.get(module, module)))
	var turrets: Array = offer.get("stores_turrets", [])
	if compact and modules.is_empty() and not turrets.is_empty():
		return "Орудия в резерв: %d" % turrets.size()
	if modules.size() + turrets.size() > 3:
		return "В резерв перейдут: модулей — %d, орудий — %d" % [modules.size(), turrets.size()]
	for title: String in turrets:
		modules.append(title)
	return "" if modules.is_empty() else "При смене в резерв · %s" % ", ".join(modules)


func _cycle_yard_catalog_role() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.CATALOG:
		return
	_yard_catalog_filter_index = (_yard_catalog_filter_index + 1) % YARD_CATALOG_ROLES.size()
	_yard_catalog_page = 0
	_touches.clear()
	_refresh_yard_catalog()


func _turn_yard_catalog_page(direction: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.CATALOG:
		return
	_yard_catalog_page += direction
	_touches.clear()
	_refresh_yard_catalog()


func _select_yard_catalog_model(slot: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.CATALOG or not _yard_catalog_rows[slot].visible:
		return
	_yard_catalog_id = str(_yard_catalog_rows[slot].get_meta("hull"))
	_touches.clear()
	_refresh_yard_catalog()


func _request_yard_catalog_action(action: String) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.CATALOG:
		return
	var offer: Dictionary = _sim.shipyard_catalog_offer(_yard_catalog_id)
	if offer.is_empty() or _yard_catalog_quote_signature(offer) != _yard_catalog_signature:
		_refresh_yard_catalog_quote()
		return
	if (action == "catalog_purchase" and offer.purchase_ok) or (action == "catalog_exchange" and offer.available):
		_touches.clear()
		ship_yard_requested.emit(action, _yard_catalog_id)


func _build_player_transport() -> void:
	_transport = VBoxContainer.new()
	_yard.add_child(_transport)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	_transport_scroll = _add_equipment_scroll(_transport, body)
	_transport_notice = _label(body, "", 16, MUTED)
	_transport_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var route := HBoxContainer.new()
	route.add_theme_constant_override("separation", 8)
	body.add_child(route)
	_transport_ship_button = _transport_button(route, "Борт")
	_transport_destination_button = _transport_button(route, "Порт сбыта")
	_transport_ship_button.pressed.connect(_cycle_player_transport.bind("ship"))
	_transport_destination_button.pressed.connect(_cycle_player_transport.bind("destination"))
	var manifest := HBoxContainer.new()
	manifest.add_theme_constant_override("separation", 8)
	body.add_child(manifest)
	_transport_good_button = _transport_button(manifest, "Товар")
	_transport_good_button.pressed.connect(_cycle_player_transport.bind("good"))
	_transport_less = _transport_button(manifest, "−")
	_transport_less.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_transport_less.custom_minimum_size.x = 52
	_transport_less.pressed.connect(_change_player_transport_quantity.bind(-1))
	_transport_quantity_label = _label(manifest, "1 ед.", 17, TEXT)
	_transport_quantity_label.custom_minimum_size.x = 60
	_transport_quantity_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_transport_quantity_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_transport_more = _transport_button(manifest, "+")
	_transport_more.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_transport_more.custom_minimum_size.x = 52
	_transport_more.pressed.connect(_change_player_transport_quantity.bind(1))
	_transport_max = _transport_button(manifest, "Макс.")
	_transport_max.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_transport_max.custom_minimum_size.x = 82
	_transport_max.pressed.connect(_change_player_transport_quantity.bind(0))
	_transport_finances = _label(body, "", 16, MINT)
	_transport_finances.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	_transport_dispatch = _transport_button(actions, "Нанять капитана и отправить")
	_transport_dispatch.pressed.connect(_request_player_transport)
	_transport_cancel = _transport_button(actions, "Отменить рейс")
	_transport_cancel.pressed.connect(_cancel_player_transport)
	_transport_orders_label = _label(body, "", 16, TEXT)
	_transport_orders_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_transport.hide()


func _transport_button(parent: Container, title: String) -> Button:
	var button := _button(parent)
	button.text = title
	button.custom_minimum_size.y = 46
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.add_theme_font_size_override("font_size", 16)
	return button


func _refresh_player_transport() -> void:
	var status: Dictionary = _sim.player_transport_status()
	_transport_ships = status.get("ships", [])
	_transport_destinations = status.get("destinations", [])
	_transport_goods = status.get("goods", [])
	var ship: Dictionary = {}
	for candidate: Dictionary in _transport_ships:
		if str(candidate.id) == _transport_ship_id:
			ship = candidate
			break
	if ship.is_empty() and not _transport_ships.is_empty():
		ship = _transport_ships[0]
		for candidate: Dictionary in _transport_ships:
			if bool(candidate.get("available", false)):
				ship = candidate
				break
	_transport_ship_id = str(ship.get("id", ""))
	var destination: Dictionary = {}
	for candidate: Dictionary in _transport_destinations:
		if int(candidate.id) == _transport_destination:
			destination = candidate
			break
	if destination.is_empty() and not _transport_destinations.is_empty():
		destination = _transport_destinations[0]
	_transport_destination = int(destination.get("id", -1))
	if _transport_good not in _transport_goods:
		_transport_good = str(_transport_goods[0]) if not _transport_goods.is_empty() else "ore"
	var quote: Dictionary = _sim.player_transport_quote(_transport_ship_id, _transport_destination, _transport_good, _transport_quantity)
	_transport_limit = maxi(0, int(quote.get("limit", 0)))
	var quantity := clampi(_transport_quantity, 1, maxi(1, _transport_limit))
	if quantity != _transport_quantity:
		_transport_quantity = quantity
		quote = _sim.player_transport_quote(_transport_ship_id, _transport_destination, _transport_good, _transport_quantity)
	var signature := _player_transport_quote_signature(quote)
	if signature != _transport_signature:
		_cancel_button_touch(_transport_dispatch)
		_transport_signature = signature
	_transport_ship_button.text = "Борт %s: %s" % [_transport_ship_id.trim_prefix("hangar-"), str(ship.get("name", "нет свободного"))] if not ship.is_empty() else "Борт: нет свободного"
	_transport_ship_button.tooltip_text = str(ship.get("reason", ""))
	_transport_destination_button.text = "Сбыт: %s" % str(destination.get("name", "нет местного порта"))
	_transport_destination_button.tooltip_text = _transport_destination_button.text
	_transport_good_button.text = "Груз: %s" % Economy.good_name(_transport_good)
	_transport_quantity_label.text = "%d ед." % _transport_quantity
	_transport_ship_button.disabled = _transport_ships.size() < 2
	_transport_destination_button.disabled = _transport_destinations.size() < 2
	_transport_good_button.disabled = _transport_goods.size() < 2
	_transport_less.disabled = _transport_quantity <= 1
	_transport_more.disabled = _transport_quantity >= _transport_limit
	_transport_max.disabled = _transport_quantity >= _transport_limit
	_transport_notice.text = "Капитан доставит груз и вернёт борт на верфь. Рейс идёт после закрытия служб."
	if _transport_ships.is_empty():
		_transport_notice.text = "Нужен собственный корабль в ангаре этого порта. При покупке нового корпуса прежний остаётся на хранении."
	var cost := int(quote.get("cost", 0))
	_transport_finances.text = "Расходы: груз %d · топливо %d · капитан %d = %d кр.\nОценка продажи %d кр. · итог %+d кр. · рейс %s" % [
		int(quote.get("goods_cost", 0)), int(quote.get("fuel_cost", 0)), int(quote.get("captain_fee", quote.get("wages", 0))), cost,
		int(quote.get("revenue", 0)), int(quote.get("profit", 0)), _player_transport_eta(float(quote.get("duration", 0.0)))]
	if not bool(quote.get("allowed", false)):
		_transport_finances.text += "\n" + str(quote.get("reason", "Нет доступного рейса"))
	_transport_dispatch.disabled = not bool(quote.get("allowed", false))
	_transport_dispatch.text = "Нанять и отправить · %d кр." % cost
	_transport_dispatch.tooltip_text = "Капитан закупит груз со склада порта и выполнит один местный рейс с возвратом."
	var orders: Array = status.get("orders", [])
	_transport_orders_label.text = _player_transport_order_text(orders)
	_transport_orders_label.visible = not orders.is_empty()
	var cancellable: Dictionary = {}
	for order: Dictionary in orders:
		if bool(order.get("can_cancel", false)):
			cancellable = order
			break
	var cancel_id := int(cancellable.get("order_id", -1))
	if cancel_id != _transport_cancel_order_id:
		_cancel_button_touch(_transport_cancel)
		_transport_cancel_order_id = cancel_id
	_transport_cancel.visible = not cancellable.is_empty()
	_transport_cancel.disabled = not _transport_cancel.visible


func _player_transport_quote_signature(quote: Dictionary) -> Array:
	return [_transport_ship_id, _transport_destination, _transport_good, _transport_quantity,
		quote.get("allowed", false), quote.get("reason", ""), quote.get("limit", 0), quote.get("cost", 0),
		quote.get("goods_cost", 0), quote.get("fuel_cost", 0), quote.get("captain_fee", quote.get("wages", 0)),
		quote.get("revenue", 0), quote.get("profit", 0)]


func _cycle_player_transport(field: String) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.TRANSPORT:
		return
	_touches.clear()
	_scroll_gestures.clear()
	match field:
		"ship":
			for index in range(_transport_ships.size()):
				if str(_transport_ships[index].id) == _transport_ship_id:
					_transport_ship_id = str(_transport_ships[(index + 1) % _transport_ships.size()].id)
					break
		"destination":
			for index in range(_transport_destinations.size()):
				if int(_transport_destinations[index].id) == _transport_destination:
					_transport_destination = int(_transport_destinations[(index + 1) % _transport_destinations.size()].id)
					break
		"good":
			if not _transport_goods.is_empty():
				_transport_good = str(_transport_goods[(_transport_goods.find(_transport_good) + 1) % _transport_goods.size()])
	_refresh_player_transport()


func _change_player_transport_quantity(delta: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.TRANSPORT:
		return
	_touches.clear()
	_transport_quantity = _transport_limit if delta == 0 else clampi(_transport_quantity + delta, 1, maxi(1, _transport_limit))
	_refresh_player_transport()


func _request_player_transport() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.TRANSPORT:
		return
	var quote: Dictionary = _sim.player_transport_quote(_transport_ship_id, _transport_destination, _transport_good, _transport_quantity)
	if not bool(quote.get("allowed", false)) or _player_transport_quote_signature(quote) != _transport_signature:
		_refresh_player_transport()
		return
	_touches.clear()
	_scroll_gestures.clear()
	player_transport_requested.emit(_transport_ship_id, _transport_destination, _transport_good, _transport_quantity)
	if is_open() and _yard_page == YardPage.TRANSPORT:
		_transport_scroll.ensure_control_visible.call_deferred(_transport_orders_label)


func _cancel_player_transport() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.TRANSPORT:
		return
	var status: Dictionary = _sim.player_transport_status()
	for order: Dictionary in status.get("orders", []):
		if bool(order.get("can_cancel", false)) and int(order.get("order_id", -1)) == _transport_cancel_order_id:
			_touches.clear()
			service_requested.emit("player_transport_cancel")
			return


func _player_transport_order_text(orders: Array) -> String:
	var entries := PackedStringArray()
	var phases := {"booked": "Готовится к вылету", "transit": "Доставляет груз", "waiting": "Ожидает разгрузки",
		"returning": "Возвращается", "completed": "Рейс завершён", "cancelled": "Рейс отменён", "idle": "Нет рейса"}
	for order: Dictionary in orders:
		var origin := int(order.get("origin", -1))
		var destination := int(order.get("destination", -1))
		var phase := str(order.get("phase", "idle"))
		var text := "%s · %s · экипаж %d\n%s → %s → %s\n%s ×%d · на борту %d · до этапа %s\nРасходы %d кр. · получено %d кр. · итог %+d кр." % [
			str(phases.get(phase, phase)), str(order.get("captain_name", "Наёмный капитан")), int(order.get("crew_count", 1)), _sim.target_name(origin), _sim.target_name(destination), _sim.target_name(origin),
			Economy.good_name(str(order.get("good", "ore"))), int(order.get("quantity", 0)), int(order.get("cargo_remaining", 0)),
			_player_transport_eta(float(order.get("eta", 0.0))), int(order.get("cost", 0)), int(order.get("revenue", 0)), int(order.get("profit", 0))]
		if phase == "cancelled":
			text += "\nВозврат %d кр. · зачислено %d кр." % [int(order.get("cost", 0)), int(order.get("paid_out", 0))]
		if int(order.get("pending_credit", 0)) > 0:
			text += "\nОжидает зачисления: %d кр. Освободите место в балансе." % int(order.pending_credit)
		entries.append(text)
	return "\n\n".join(entries)


static func _player_transport_eta(seconds: float) -> String:
	var value := ceili(maxf(0.0, seconds))
	return "%d:%02d" % [value / 60, value % 60]


func _build_yard_hangar() -> void:
	_yard_hangar = VBoxContainer.new()
	_yard_hangar.add_theme_constant_override("separation", 9)
	_yard.add_child(_yard_hangar)
	_yard_stored_browse = VBoxContainer.new()
	_yard_stored_browse.add_theme_constant_override("separation", 9)
	_yard_hangar.add_child(_yard_stored_browse)
	_yard_stored_status = _label(_yard_stored_browse, "", 17, MINT)
	var hulls := HBoxContainer.new()
	hulls.add_theme_constant_override("separation", 12)
	_yard_stored_browse.add_child(hulls)
	for slot in range(STORED_HULLS_PER_PAGE):
		_yard_stored_rows.append(_yard_storage_card(hulls, slot))
	_yard_stored_empty = _label(_yard_stored_browse, "В ангаре пусто.", 18, MUTED)
	_yard_stored_pager = HBoxContainer.new()
	_yard_stored_browse.add_child(_yard_stored_pager)
	_yard_stored_prev = _button(_yard_stored_pager)
	_yard_stored_prev.text = "Назад"
	_yard_stored_prev.custom_minimum_size.x = 130.0
	_yard_stored_prev.pressed.connect(_turn_yard_storage_page.bind(-1))
	_yard_stored_position = _label(_yard_stored_pager, "", 16, MUTED)
	_yard_stored_position.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_stored_position.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_yard_stored_position.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_yard_stored_next = _button(_yard_stored_pager)
	_yard_stored_next.text = "Далее"
	_yard_stored_next.custom_minimum_size.x = 130.0
	_yard_stored_next.pressed.connect(_turn_yard_storage_page.bind(1))
	_yard_sale = VBoxContainer.new()
	_yard_sale.add_theme_constant_override("separation", 12)
	_yard_hangar.add_child(_yard_sale)
	_yard_sale_summary = _label(_yard_sale, "", 20, TEXT)
	_yard_sale_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var decision := HBoxContainer.new()
	decision.add_theme_constant_override("separation", 12)
	_yard_sale.add_child(decision)
	_yard_sale_cancel = _button(decision)
	_yard_sale_cancel.text = "Отмена"
	_yard_sale_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_sale_cancel.pressed.connect(_cancel_yard_sale)
	_yard_sale_confirm = _button(decision)
	_yard_sale_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_yard_sale_confirm.pressed.connect(_confirm_yard_sale)
	_yard_sale.hide()


func _yard_storage_card(parent: HBoxContainer, slot: int) -> Dictionary:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 338.0
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", _style(Color("112631"), Color("263f4b"), 9, 14))
	parent.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 8)
	panel.add_child(content)
	var title := _label(content, "", 23, TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var location := _label(content, "", 17, MINT)
	location.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var condition := _label(content, "", 17, TEXT)
	var reason := _label(content, "", 16, AMBER)
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var switch := _button(content)
	switch.text = "Пересесть"
	switch.pressed.connect(_request_yard_switch.bind(slot))
	var sell := _button(content)
	sell.pressed.connect(_prepare_yard_sale.bind(slot))
	return {"id": "", "modules": [], "panel": panel, "title": title, "location": location, "condition": condition,
		"reason": reason, "switch": switch, "sell": sell}


func _refresh_yard_hangar() -> void:
	var stored: Array[Dictionary] = _sim.shipyard_storage()
	var sale := _yard_record(stored, _yard_sale_id)
	if sale.is_empty() or not bool(sale.can_sell):
		_yard_sale_id = ""
	var confirming := not _yard_sale_id.is_empty()
	_yard_sale.visible = confirming
	_yard_stored_browse.visible = not confirming
	if confirming:
		_yard_sale_summary.text = "Продать %s? Порт · %s" % [sale.name, _sim.target_name(int(sale.port))]
		_yard_sale_confirm.text = "Продать за %d кр." % int(sale.sell_price)
		return
	var pages := maxi(1, ceili(float(stored.size()) / STORED_HULLS_PER_PAGE))
	_yard_stored_page = clampi(_yard_stored_page, 0, pages - 1)
	_yard_stored_status.text = "На хранении · %d из %d" % [stored.size(), _sim.shipyard_storage_limit()]
	_yard_stored_empty.visible = stored.is_empty()
	_yard_stored_pager.visible = pages > 1
	_yard_stored_position.text = "%d / %d" % [_yard_stored_page + 1, pages]
	_yard_stored_prev.disabled = _yard_stored_page == 0
	_yard_stored_next.disabled = _yard_stored_page == pages - 1
	for slot in range(_yard_stored_rows.size()):
		var index := _yard_stored_page * STORED_HULLS_PER_PAGE + slot
		var row := _yard_stored_rows[slot]
		var record := stored[index] if index < stored.size() else {}
		var id := str(record.get("id", ""))
		var modules: Array = record.get("stores_modules", [])
		var turrets: Array = record.get("stores_turrets", [])
		if row.id != id or row.modules != modules or row.get("turrets", []) != turrets:
			_touches.clear()
		row.id = id
		row.modules = modules
		row["turrets"] = turrets
		row.panel.visible = not id.is_empty()
		if id.is_empty():
			continue
		row.title.text = str(record.name)
		row.location.text = "Порт · %s" % _sim.target_name(int(record.port))
		row.condition.text = "Состояние корпуса %.0f%% · Ракетных мест %d" % [float(record.condition), int(record.missile_rails)]
		row.condition.tooltip_text = _hull_mounts_line(str(record.hull))
		row.switch.disabled = not bool(record.can_switch)
		row.sell.disabled = not bool(record.can_sell)
		row.sell.text = "Продать · %d кр." % int(record.sell_price)
		var reserve := _yard_reserve_note(record) if record.can_switch else ""
		_update_yard_reason(row.reason, str(record.switch_reason), str(record.sell_reason), "Пересадка", "Продажа", reserve)


func _update_yard_reason(label: Label, first: String, second: String, first_action: String, second_action: String,
		preview := "") -> void:
	if first.is_empty() or second.is_empty() or first == second:
		label.text = first if not first.is_empty() else second
	else:
		label.text = "%s: %s\n%s: %s" % [first_action, first, second_action, second]
	if not preview.is_empty():
		label.text += ("\n" if not label.text.is_empty() else "") + preview
	label.visible = not label.text.is_empty()


func _yard_record(stored: Array[Dictionary], id: String) -> Dictionary:
	for record: Dictionary in stored:
		if record.id == id:
			return record
	return {}


func _yard_actions_available() -> bool:
	return is_open() and _station_page == StationPage.YARD and _sim.shipyard_available()


func _turn_yard_storage_page(direction: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.HANGAR or not _yard_sale_id.is_empty():
		return
	_yard_stored_page += direction
	_touches.clear()
	_refresh_yard_hangar()


func _request_yard_switch(slot: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.HANGAR or not _yard_sale_id.is_empty():
		return
	var row := _yard_stored_rows[slot]
	if row.switch.is_visible_in_tree() and not row.switch.disabled:
		_touches.clear()
		ship_yard_requested.emit("switch", str(row.id))


func _prepare_yard_sale(slot: int) -> void:
	if not _yard_actions_available() or _yard_page != YardPage.HANGAR or not _yard_sale_id.is_empty():
		return
	var row := _yard_stored_rows[slot]
	if row.sell.is_visible_in_tree() and not row.sell.disabled:
		_yard_sale_id = str(row.id)
		_touches.clear()
		_refresh_yard_hangar()


func _cancel_yard_sale() -> void:
	_yard_sale_id = ""
	_touches.clear()
	_refresh_yard_hangar()


func _confirm_yard_sale() -> void:
	if not _yard_actions_available() or _yard_page != YardPage.HANGAR or _yard_sale_id.is_empty():
		return
	var id := _yard_sale_id
	_cancel_yard_sale()
	ship_yard_requested.emit("sell", id)


func _build_customs(parent: VBoxContainer) -> void:
	_customs = VBoxContainer.new()
	_customs.add_theme_constant_override("separation", 10)
	parent.add_child(_customs)
	_customs_office = _label(_customs, "", 22, MINT)
	_customs_office.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_customs_law = _label(_customs, "", 17, TEXT)
	_customs_law.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settlement := _add_row(_customs, "Местный штраф", "")
	_customs_fine = settlement[0]
	_customs_pay = settlement[1]
	_customs_pay.pressed.connect(_request_customs_payment)
	var police := _add_row(_customs, "Служба порядка", "")
	_custody_summary = police[0]
	_law_radio = police[1]
	_custody_row = police[2]
	_law_radio.text = "Вызвать дозор"
	_law_radio.pressed.connect(func() -> void:
		if is_open() and _station_page == StationPage.CUSTOMS:
			_touches.clear()
			law_radio_requested.emit())
	_customs.add_child(HSeparator.new())
	_customs_receipt_title = _label(_customs, "Журнал изъятий", 19, TEXT)
	_customs_receipt = _label(_customs, "", 16, MUTED)
	_customs_receipt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_customs.add_child(HSeparator.new())
	_label(_customs, "Долги в других юрисдикциях", 19, TEXT)
	_customs_other_debts = _label(_customs, "", 16, MUTED)
	_customs_other_debts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_customs.hide()


func _refresh_customs() -> void:
	var status: Dictionary = _sim.customs_status()
	var police: Dictionary = _sim.law_status()
	_custody_row.visible = bool(police.detained) or int(police.wanted) > 0 or int(police.debt) > 0
	_custody_summary.text = "Розыск %d · взыскания %d кр.%s" % [int(police.wanted), int(police.debt),
		" · задержан" if police.detained else ""]
	var authority := int(status.authority)
	_customs_office.text = str(status.authority_name)
	var allowance := int(status.medical_allowance)
	var law := "Лимит ввоза %d ед." % allowance if allowance >= 0 else "Свободный ввоз"
	_customs_law.text = "Медикаменты на борту: %d ед. · %s" % [int(status.medical_aboard), law]
	var debt := int(status.debt)
	var payment := mini(debt, int(_sim.credits))
	_customs_fine.text = "К оплате %d кр." % debt if debt > 0 else "Задолженности нет"
	_customs_fine.add_theme_color_override("font_color", AMBER if debt > 0 else MUTED)
	_customs_pay.disabled = not status.can_pay
	_customs_pay.text = "Внести %d кр." % payment if payment < debt else "Оплатить %d кр." % payment
	if _customs_pay.disabled:
		_customs_pay.text = "Оплата недоступна" if not status.available else "Нет средств" if debt > 0 else "Платёж не требуется"
	var receipt: Dictionary = status.notice
	_customs_receipt_title.text = "Журнал изъятий" if receipt.is_empty() else "Последнее изъятие · всего %d" % int(status.violations)
	_customs_receipt.text = "В журнале нет изъятий."
	if not receipt.is_empty():
		_customs_receipt.text = "%s · %s · %s\n%s · изъято %d ед. · штраф %d кр." % [
			_sim.target_name(int(receipt.port)), Factions.faction_name(int(receipt.authority)),
			_customs_clock(float(receipt.epoch)), Economy.good_name(str(receipt.good)), int(receipt.quantity), int(receipt.fine),
		]
	var foreign := PackedStringArray()
	for row: Dictionary in status.debts:
		if int(row.authority) != authority:
			foreign.append("%s · %d кр." % [row.name, int(row.amount)])
	_customs_other_debts.text = "\n".join(foreign) if not foreign.is_empty() else "Задолженности нет."
	if not foreign.is_empty() and debt > 0:
		_customs_other_debts.text += "\nВсего по всем юрисдикциям: %d кр." % int(status.total_debt)


static func _customs_clock(epoch: float) -> String:
	var seconds := floori(epoch)
	var hour := floori(seconds / 3600.0)
	var clock := "%02d:%02d:%02d" % [hour % 24, floori(seconds / 60.0) % 60, seconds % 60]
	return "День %d · %s" % [floori(hour / 24.0) + 1, clock] if hour >= 24 else clock


func _request_customs_payment() -> void:
	if is_open() and not _fuel_only and _station_page == StationPage.CUSTOMS and _sim.customs_status().can_pay:
		_touches.clear()
		customs_payment_requested.emit()


func _build_berth(parent: VBoxContainer) -> void:
	_berth = VBoxContainer.new()
	_berth.add_theme_constant_override("separation", 8)
	parent.add_child(_berth)
	_berth_rates = _label(_berth, "", 19, MINT)
	_berth_rates.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var settlement := _add_row(_berth, "Счёт этого порта", "")
	_berth_due = settlement[0]
	_berth_pay = settlement[1]
	_berth_pay.pressed.connect(_request_berth_action.bind("berth_pay"))
	_berth_defer = _button(_berth)
	_berth_defer.text = "Запросить выход в долг"
	_berth_defer.pressed.connect(_request_berth_action.bind("berth_defer"))
	_berth_receipt = _label(_berth, "", 16, MUTED)
	_berth_other_debts = _label(_berth, "", 16, AMBER)
	_berth_other_debts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_berth.add_child(HSeparator.new())
	var donation := _add_row(_berth, "Фонд помощи экипажам", "")
	_civic_summary = donation[0]
	_civic_donate = donation[1]
	_civic_donate.pressed.connect(_request_berth_action.bind("civic_donate"))
	_civic_receipt = _label(_berth, "", 16, MUTED)
	_berth.hide()


func _refresh_berth() -> void:
	var account: Dictionary = _sim.port_account_status()
	var rate := int(account.per_day)
	_berth_rates.text = "Швартовка и стоянка бесплатны."
	if rate > 0:
		_berth_rates.text = "Вход %d кр. · Стоянка %d кр. за сутки\nСледующий счёт %s" % [
			int(account.entry), rate, _sim.calendar_stamp(float(account.next_bill))]
	var debt := int(account.debt)
	_berth_due.text = "Задолженности нет."
	if debt > 0:
		var clearance := "Выход разрешён в долг" if account.overdue and account.cleared else "Выход закрыт" if account.overdue else "Отсрочка до %s" % _sim.calendar_stamp(float(account.due))
		_berth_due.text = "%d кр. к оплате · %s" % [debt, clearance]
	var payment := mini(debt, int(_sim.credits))
	_berth_pay.disabled = not account.can_pay
	_berth_pay.text = "Внести %d кр." % payment if payment < debt else "Оплатить %d кр." % payment
	if payment == 0:
		_berth_pay.text = "Нет средств" if debt > 0 else "Оплата не нужна"
	_berth_defer.visible = account.can_defer
	var receipt: Dictionary = account.receipt
	_berth_receipt.text = ""
	if not receipt.is_empty():
		var kind: String = {"entry": "Вход", "parking": "Стоянка", "payment": "Погашение счёта"}[receipt.kind]
		_berth_receipt.text = "Квитанция · %s · %s · начислено %d кр., внесено %d кр." % [
			_sim.calendar_stamp(float(receipt.at)), kind, int(receipt.total), int(receipt.paid)]
	_berth_receipt.visible = not receipt.is_empty()
	var foreign := PackedStringArray()
	for row: Dictionary in account.other_debts:
		foreign.append("%s %d кр." % [_sim.target_name(int(row.port)), int(row.debt)])
	_berth_other_debts.text = "Счета других портов оплачиваются на месте. %s" % " · ".join(foreign)
	_berth_other_debts.visible = not foreign.is_empty()
	var civic: Dictionary = _sim.civic_status()
	_civic_summary.text = "Гражданская репутация %d / %d · Допуск к специальным курьерским рейсам" % [int(civic.score), int(civic.maximum)]
	_civic_donate.text = "Пожертвовать %d кр. · +%d" % [int(civic.cost), int(civic.raise_by)] if int(civic.raise_by) > 0 else "Высшая репутация"
	_civic_donate.disabled = not civic.can_donate
	var contribution: Dictionary = civic.receipt
	_civic_receipt.text = ""
	if not contribution.is_empty():
		_civic_receipt.text = "Всего передано %d кр. · Последний взнос: %s, %s" % [int(civic.donated),
			_sim.target_name(int(contribution.port)), _sim.calendar_stamp(float(contribution.at))]
	_civic_receipt.visible = not contribution.is_empty()


func _request_berth_action(action: String) -> void:
	if is_open() and not _fuel_only and _station_page == StationPage.BERTH:
		_touches.clear()
		service_requested.emit(action)


func _build_bank(parent: VBoxContainer) -> void:
	_bank = VBoxContainer.new()
	_bank.add_theme_constant_override("separation", 8)
	parent.add_child(_bank)
	var heading := HBoxContainer.new()
	_bank.add_child(heading)
	_bank_lender = _label(heading, "", 19, MINT)
	_bank_lender.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_deposit_toggle = _button(heading)
	_deposit_toggle.custom_minimum_size = Vector2(180, 44)
	_deposit_toggle.pressed.connect(_switch_bank_product)
	_bank_terms = _label(_bank, "", 18, TEXT)
	_bank_terms.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bank_due = _label(_bank, "", 17, MUTED)
	_bank_due.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var actions := HBoxContainer.new()
	_bank.add_child(actions)
	_bank_borrow = _button(actions)
	_bank_repay = _button(actions)
	_bank_payoff = _button(actions)
	_bank_payoff.pressed.connect(_request_bank.bind("bank_payoff"))
	for action: String in ["bank_deposit_small", "bank_deposit_large", "bank_withdraw"]:
		var button := _button(actions)
		_deposit_buttons[action] = button
		button.pressed.connect(_request_bank.bind(action))
	for button: Button in actions.get_children():
		button.custom_minimum_size.y = 48.0
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bank_borrow.pressed.connect(_request_bank.bind("bank_borrow"))
	_bank_repay.pressed.connect(_request_bank.bind("bank_repay"))
	_bank_treasury_row = HBoxContainer.new()
	_bank_treasury_row.add_theme_constant_override("separation", 16)
	_bank.add_child(_bank_treasury_row)
	for authority in range(2):
		var readout := _label(_bank_treasury_row, "", 16, MUTED)
		readout.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_bank_treasuries.append(readout)
	_bank.hide()


func _bank_status() -> Dictionary:
	return _sim.state_finance_status() if _sim != null and _sim.has_method("state_finance_status") else {}


func _bank_available() -> bool:
	return bool(_bank_status().get("available", false))


func _switch_bank_product() -> void:
	if not is_open() or _station_page != StationPage.BANK or _fuel_only:
		return
	_touches.clear()
	_bank_quotes.clear()
	_deposit_view = not _deposit_view
	_refresh_bank()


func _refresh_deposit(status: Dictionary) -> void:
	var account: Dictionary = status.deposit
	var active := bool(account.active)
	var reason := ""
	var any_allowed := false
	for action: String in _deposit_buttons:
		var button := _deposit_buttons[action]
		button.visible = (action == "bank_withdraw") == active
		if not button.visible:
			continue
		var quote := _bank_quote(action, status)
		if active:
			var verb := "Получить" if account.mature else "Снять досрочно"
			button.text = "%s %d кр." % [verb, int(quote.amount)]
		else:
			button.text = "Внести %d → %d кр." % [int(quote.amount), int(quote.total)]
		any_allowed = any_allowed or bool(quote.allowed)
		if not quote.allowed and reason.is_empty():
			reason = str(quote.reason)
		_set_bank_quote(action, button, quote)
	if active:
		_bank_terms.text = "Вклад %d кр. · Зарезервировано %d кр. · %s" % [int(account.principal),
			int(account.reserved), _sim.calendar_stamp(float(account.due))]
		_bank_due.text = "Срок прошёл. Проценты начислены один раз." if account.mature else "Досрочно возвращается только сумма вклада."
	else:
		_bank_terms.text = "Вклад на %d игровых мин. · Доход %d%% · Получено процентов %d кр." % [
			ceili(float(account.duration) / 60.0), int(account.percent), int(account.interest_paid)]
		_bank_due.text = "При досрочном снятии проценты сгорают."
	if any_allowed:
		reason = ""
	if not reason.is_empty():
		_bank_due.text = reason
	_bank_due.add_theme_color_override("font_color", MUTED if reason.is_empty() else AMBER)


func _refresh_bank() -> void:
	var status := _bank_status()
	var borrow := _bank_quote("bank_borrow", status)
	var repay := _bank_quote("bank_repay", status)
	var payoff := _bank_quote("bank_payoff", status)
	var deposit: Dictionary = status.get("deposit", {})
	_deposit_toggle.visible = not deposit.is_empty()
	_deposit_toggle.text = "Кредит" if _deposit_view else ("Вклад готов" if deposit.get("mature", false) else "Вклад")
	if not _deposit_view and deposit.get("active", false) and not deposit.mature:
		_deposit_toggle.text = "Мой вклад"
	_bank_lender.text = str(status.get("bank_name", "Расчётный банк"))
	_bank_lender.text += " · Резерв %d кр." % int(status.get("bank_reserve", 0))
	if bool(status.get("loan_active", false)):
		_bank_terms.text = "Остаток к оплате %d кр. · Получено %d кр. · Проценты %d кр." % [
			int(status.get("remaining", 0)), int(status.get("principal", 0)), int(status.get("interest", 0))]
		var due := float(status.get("due", -1.0))
		_bank_due.text = "Вернуть до %s" % _sim.calendar_stamp(due) if due >= 0.0 else ""
		if bool(status.get("overdue", false)):
			_bank_due.text += " · Просрочен"
	else:
		var principal := int(borrow.principal)
		_bank_terms.text = "Кредит %d кр. · Проценты %d кр. · К возврату %d кр." % [
			principal, int(borrow.interest), int(borrow.total)]
		_bank_due.text = "Срок %d игровых мин." % ceili(float(status.get("duration", 900.0)) / 60.0)
		if not borrow.allowed and not str(borrow.reason).is_empty():
			_bank_due.text += " · " + str(borrow.reason)
	_bank_due.add_theme_color_override("font_color", AMBER if bool(status.get("overdue", false)) else MUTED)
	_bank_borrow.visible = not _deposit_view and not bool(status.get("loan_active", false))
	_bank_repay.visible = not _deposit_view and bool(status.get("loan_active", false))
	_bank_payoff.visible = _bank_repay.visible and int(status.remaining) > int(repay.amount) and payoff.allowed
	_bank_payoff.text = "Погасить всё · %d кр." % int(payoff.amount)
	_set_bank_quote("bank_payoff", _bank_payoff, payoff)
	_bank_borrow.text = "Получить %d кр." % int(borrow.principal)
	_bank_repay.text = "Внести %d кр." % int(repay.amount) if int(repay.amount) > 0 else "Нет средств для оплаты"
	_set_bank_quote("bank_borrow", _bank_borrow, borrow)
	_set_bank_quote("bank_repay", _bank_repay, repay)
	if _deposit_view:
		_refresh_deposit(status)
	else:
		for button: Button in _deposit_buttons.values():
			button.hide()
	var treasuries: Array = status.get("treasuries", [])
	_bank_treasury_row.visible = treasuries.size() == _bank_treasuries.size()
	if _bank_treasury_row.visible:
		for authority in range(treasuries.size()):
			var treasury: Dictionary = treasuries[authority]
			_bank_treasuries[authority].text = "%s · казна %d кр.\nВвозные пошлины %d кр." % [
				str(treasury.name), int(treasury.balance), int(treasury.get("customs_income", 0))]


func _bank_quote(action: String, status: Dictionary) -> Dictionary:
	var available := bool(status.get("available", false))
	var offer: Dictionary = _sim.service_offer(action) if available else {}
	var amount := int(offer.get("cost", 0))
	var principal := int(offer.get("principal", amount))
	var interest := int(offer.get("interest", ceili(principal * float(status.get("interest_percent", 0)) / 100.0)))
	return {"port": int(_sim.docked), "allowed": available and bool(offer.get("allowed", false)),
		"amount": amount, "principal": principal, "interest": interest, "total": int(offer.get("total", principal + interest)),
		"reason": str(offer.get("reason", "")),
		"opened_at": float(status.get("opened_at", -1.0)), "remaining": int(status.get("remaining", 0)),
		"deposit_opened": float(offer.get("opened_at", -1.0)) if _deposit_buttons.has(action) else -1.0}


func _set_bank_quote(action: String, button: Button, quote: Dictionary) -> void:
	if _bank_quotes.get(action, {}) != quote:
		_cancel_button_touch(button)
		_bank_quotes[action] = quote
	button.disabled = not quote.allowed
	button.tooltip_text = str(quote.reason)


func _request_bank(action: String) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.BANK:
		return
	if _deposit_view != _deposit_buttons.has(action):
		return
	var quote := _bank_quote(action, _bank_status())
	if not quote.allowed or quote != _bank_quotes.get(action, {}):
		_refresh_bank()
		return
	_touches.clear()
	service_requested.emit(action)


func _refresh_transfers() -> void:
	var hold: RefCounted = _sim.mining
	_hydrogen.text = "Канистры водорода: %d · до %d ед. топлива из каждой" % [
		hold.cargo_amount("hydrogen"), ShipSystems.HYDROGEN_UNITS_PER_CANISTER,
	]
	var equipment: Dictionary = _sim.fuel_equipment_status()
	_pump_controls.visible = equipment.pump
	if equipment.pump:
		for mode: String in _pump_buttons:
			var button := _pump_buttons[mode]
			var selected: bool = mode == equipment.mode
			button.set_pressed_no_signal(selected)
			button.disabled = selected or not equipment.can_set_mode
			button.add_theme_color_override("font_disabled_color", MINT if selected else MUTED)
	for destination: String in _transfer_buttons:
		var offer: Dictionary = _sim.fuel_transfer_offer(destination)
		var button := _transfer_buttons[destination]
		button.disabled = not offer.ok
		_transfer_labels[destination].text = "%d кан. из трюма · +%s ед. топлива" % [
			offer.canisters, _decimal(offer.added),
		] if offer.ok else str(offer.reason)
	_cargo_options.assign(_sim.fuel_cargo_options())
	_refresh_cargo_pod()
	_discard_row.visible = not _cargo_options.is_empty()
	if not _discard_row.visible:
		return
	_cargo_index = posmod(_cargo_index, _cargo_options.size())
	var selected := _cargo_options[_cargo_index]
	_discard_choice.text = "%s  ›" % selected.name if _cargo_options.size() > 1 else str(selected.name)
	_discard_choice.disabled = _cargo_options.size() == 1
	var armed: bool = _discard_pending_good == selected.good
	_discard_detail.text = "Будет выброшена 1 ед. из %d." % selected.quantity if armed else "%d ед. выбранного товара" % selected.quantity
	_discard_button.text = "Подтвердить выброс" if armed else "Сбросить 1 ед."
	var offer: Dictionary = _sim.jettison_status(str(selected.good))
	_discard_button.disabled = not offer.ok
	if not offer.ok:
		_discard_detail.text = str(offer.reason)


func _refresh_cargo_pod() -> void:
	var status: Dictionary = _sim.cargo_pod_status()
	_cargo_pod_row.visible = status.active
	if not status.active:
		return
	_cargo_pod_detail.text = "%s · %.0f м · %.1f м/с" % [status.name, status.distance, status.relative_speed]
	if not status.reason.is_empty():
		_cargo_pod_detail.text += "\n" + status.reason
	_cargo_pod_track.text = "Следующая метка" if status.tracking and status.count > 1 else "Показать метку"
	_cargo_pod_track.disabled = not status.targetable
	_cargo_pod_collect.text = "Притянуть" if status.get("method") == "tractor" else "Подобрать"
	_cargo_pod_collect.disabled = not status.collectible


func close() -> void:
	_touches.clear()
	_scroll_gestures.clear()
	_sim = null
	hide()


func is_open() -> bool:
	return _sim != null and visible


func _request_service(action: String) -> void:
	var page := StationPage.SERVICES
	if action in MILITARY_SERVICES:
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.MILITARY:
			return
	elif action in NAVIGATION_SERVICES:
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.NAVIGATION:
			return
	elif action in ORDNANCE_SERVICES or action == "combat_unload_missile":
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.ORDNANCE:
			return
	elif action in EQUIPMENT_SERVICES or action in ShipSystems.FIT_MODULES:
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.FLIGHT:
			return
	elif action in DEFENSE_SERVICES:
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.DEFENSE or _defense_page != DefensePage.EQUIPMENT:
			return
	elif action in EXPEDITION_SERVICES:
		page = StationPage.MINING
		if _equipment_page != EquipmentPage.RIGS:
			return
	if not is_open() or _fuel_only or _station_page != page:
		return
	if action in ShipSystems.FIT_MODULES:
		var quote := _mount_quote(action)
		if quote != _mount_quotes.get(action, {}) or not quote.allowed:
			_refresh_mount_button(action)
			return
		action = str(quote.action)
	elif not _sim.service_offer(action).allowed:
		return
	# A purchase can change the price shown for another service.
	_touches.clear()
	service_requested.emit(action)


func _request_fuel_module_removal(module: String) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING or _equipment_page != EquipmentPage.FLIGHT:
		return
	var status: Dictionary = _sim.fuel_equipment_status()
	var quote := _fuel_sale_quote(module, status)
	if quote != _fuel_sale_quotes.get(module, {}) or not quote.allowed:
		_refresh_flight_equipment()
		return
	if quote.allowed:
		_touches.clear()
		fuel_module_removed.emit(module)


func _fuel_sale_quote(module: String, status: Dictionary) -> Dictionary:
	var key: String = FUEL_MODULES[module]
	var stored := bool(status.get("scoop_stored", false)) if module == "hydrogen_scoop" else false
	var owned := bool(status[key]) or stored
	var allowed := bool(status.station) and owned
	if module == "hydrogen_scoop":
		allowed = allowed and bool(status.get("can_sell_scoop", allowed))
	return {"hull": str(_sim.ship.hull_id), "installed": bool(status[key]), "stored": stored,
		"owned": owned, "allowed": allowed, "refund": int(status[key + "_resale"])}


func _request_pump_mode(mode: String) -> void:
	if not is_open() or not _fuel_only:
		return
	var status: Dictionary = _sim.fuel_equipment_status()
	if status.pump and status.can_set_mode and status.mode != mode:
		_touches.clear()
		pump_mode_requested.emit(mode)


func _request_drive_selection(drive: String) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING \
			or _equipment_page not in [EquipmentPage.FLIGHT, EquipmentPage.MILITARY]:
		return
	var status: Dictionary = _sim.jump_drive_status()
	if status.can_select and status.id != drive and _sim.ship.drive_available(drive):
		_touches.clear()
		drive_selected.emit(drive)


func _request_weapon_selection(weapon: String) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING \
			or _equipment_page != EquipmentPage.DEFENSE or _defense_page != DefensePage.EQUIPMENT:
		return
	var status: Dictionary = _sim.combat_equipment_status()
	var usable: bool = weapon == "pulse" or (weapon == "focus" and status.focus_owned and weapon not in status.failures)
	if status.station and status.weapon != weapon and usable:
		_touches.clear()
		weapon_selected.emit(weapon)


func _request_autopilot_equipment() -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING or _equipment_page != EquipmentPage.NAVIGATION:
		return
	if _sim.autopilot_equipment_status().available:
		_touches.clear()
		service_requested.emit("autopilot")


func _request_transfer(destination: String) -> void:
	if is_open() and _fuel_only and _sim.fuel_transfer_offer(destination).ok:
		_touches.clear()
		_discard_pending_good = ""
		transfer_requested.emit(destination)


func _cycle_discard() -> void:
	if is_open() and _fuel_only and _discard_row.visible:
		_cargo_index += 1
		_discard_pending_good = ""
		_touches.clear()
		refresh()


func _confirm_discard() -> void:
	if not is_open() or not _fuel_only or not _discard_row.visible:
		return
	var good: String = _cargo_options[_cargo_index].good
	_touches.clear()
	if _discard_pending_good == good:
		_discard_pending_good = ""
		jettison_requested.emit(good)
	else:
		_discard_pending_good = good
		refresh()


func _build_discard_row() -> void:
	var row := _add_row(_transfers, "Выбросить груз", "")
	_discard_detail = row[0]
	_discard_button = row[1]
	_discard_button.pressed.connect(_confirm_discard)
	_discard_row = row[2]
	var actions: HBoxContainer = _discard_button.get_parent()
	_discard_choice = _button(actions)
	_discard_choice.custom_minimum_size.x = 140.0
	_discard_choice.add_theme_font_size_override("font_size", 16)
	_discard_choice.tooltip_text = "Выбрать следующий товар"
	_discard_choice.pressed.connect(_cycle_discard)
	actions.move_child(_discard_choice, _discard_button.get_index())
	_discard_button.custom_minimum_size.x = 192.0


func _build_cargo_pod_row() -> void:
	var row := _add_row(_transfers, "Грузовой контейнер", "")
	_cargo_pod_detail = row[0]
	_cargo_pod_collect = row[1]
	_cargo_pod_collect.text = "Подобрать"
	_cargo_pod_collect.custom_minimum_size.x = 144.0
	_cargo_pod_collect.pressed.connect(_request_cargo_pod.bind("collect"))
	_cargo_pod_row = row[2]
	var actions: HBoxContainer = _cargo_pod_collect.get_parent()
	_cargo_pod_track = _button(actions)
	_cargo_pod_track.custom_minimum_size.x = 170.0
	_cargo_pod_track.text = "Показать метку"
	_cargo_pod_track.pressed.connect(_request_cargo_pod.bind("track"))
	actions.move_child(_cargo_pod_track, _cargo_pod_collect.get_index())


func _request_cargo_pod(action: String) -> void:
	if is_open() and _fuel_only and _cargo_pod_row.visible:
		_touches.clear()
		cargo_pod_requested.emit(action)


func _add_meter(parent: HBoxContainer, title: String, fill: Color, border: Color) -> Array[Control]:
	var column := VBoxContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(column)
	var caption := HBoxContainer.new()
	column.add_child(caption)
	_label(caption, title, 17, MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var value := _label(caption, "", 17, TEXT)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.step = 0.0
	bar.custom_minimum_size.y = 10.0
	bar.add_theme_stylebox_override("background", _style(Color("07121b"), BORDER, 5, 0))
	bar.add_theme_stylebox_override("fill", _style(fill, border, 5, 0))
	column.add_child(bar)
	return [value, bar]


func _add_service(action: String, title: String, detail: String, parent: VBoxContainer = null) -> Label:
	var row := _add_row(_services if parent == null else parent, title, detail)
	var button: Button = row[1]
	if parent != null and parent == _mining:
		button.custom_minimum_size.y = FLIGHT_EQUIPMENT_BUTTON_HEIGHT
	button.pressed.connect(_request_service.bind(action))
	_action_buttons[action] = button
	return row[0]


func _service_row(action: String) -> Control:
	return _action_buttons[action].get_parent().get_parent() as Control


func _add_fuel_module(module: String, title: String, detail: String) -> void:
	var description := _add_service(module, title, detail, _mining)
	if module == "hydrogen_scoop":
		_mount_details[module] = description
	var install := _action_buttons[module]
	var row := install.get_parent() as HBoxContainer
	install.custom_minimum_size.x = 216.0
	var remove := _button(row)
	remove.custom_minimum_size.x = 156.0
	remove.custom_minimum_size.y = FLIGHT_EQUIPMENT_BUTTON_HEIGHT
	remove.add_theme_stylebox_override("normal", _style(Color("392b24"), AMBER, 7, 12))
	remove.add_theme_stylebox_override("hover", _style(Color("4d392c"), AMBER, 7, 12))
	remove.add_theme_stylebox_override("pressed", _style(Color("2c211c"), AMBER, 7, 12))
	remove.pressed.connect(_request_fuel_module_removal.bind(module))
	row.move_child(remove, install.get_index())
	remove.hide()
	_fuel_remove_buttons[module] = remove


func _build_drive_selection() -> void:
	_add_service("range_drive", "Привод «%s»" % ShipSystems.RANGE_DRIVE_NAME,
		"Дальний ход с меньшим расходом и временем переходов", _mining)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_mining.add_child(row)
	_mining.remove_child(row)
	_mining_section.add_child(row)
	_mining_section.move_child(row, 0)
	_drive_summary = _label(row, "", 17, MINT)
	_drive_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_drive_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for id: String in DRIVE_LABELS:
		var button := _button(row)
		button.custom_minimum_size.y = FLIGHT_EQUIPMENT_BUTTON_HEIGHT
		button.text = DRIVE_LABELS[id]
		button.toggle_mode = true
		button.pressed.connect(_request_drive_selection.bind(id))
		_drive_buttons[id] = button


func _add_equipment_tab(parent: HBoxContainer, label: String, page: EquipmentPage) -> void:
	var button := _button(parent)
	button.text = label
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.add_theme_color_override("font_disabled_color", MINT)
	button.pressed.connect(_select_equipment_page.bind(page))
	_equipment_tabs[page] = button


func _select_equipment_page(page: EquipmentPage) -> void:
	if not is_open() or _station_page != StationPage.MINING or _equipment_page == page:
		return
	_equipment_page = page
	_touches.clear()
	_show_page()
	refresh()


func _build_defense() -> void:
	_defense = VBoxContainer.new()
	_defense.add_theme_constant_override("separation", 8)
	_equipment.add_child(_defense)
	var tabs := HBoxContainer.new()
	_defense.add_child(tabs)
	for page: int in [DefensePage.EQUIPMENT, DefensePage.TURRETS]:
		var tab := _button(tabs)
		tab.text = "Оборудование" if page == DefensePage.EQUIPMENT else "Орудия"
		tab.custom_minimum_size = Vector2(150, 44)
		tab.toggle_mode = true
		tab.pressed.connect(_select_defense_page.bind(page))
		_defense_tabs[page] = tab
	var body := VBoxContainer.new()
	_defense_scroll = _add_equipment_scroll(_defense, body)
	_defense_equipment = VBoxContainer.new()
	_defense_equipment.add_theme_constant_override("separation", 8)
	body.add_child(_defense_equipment)
	_add_service("combat_shield", "Генератор щита", "Поглощает урон, пока есть заряд", _defense_equipment)
	_add_service("combat_ecm", "Модуль помех", "Срывает наведение входящих ракет", _defense_equipment)
	_add_service("combat_focus", "Лазер «Нить»", "Курсовой лазер: дальше стреляет и быстрее нагревается", _defense_equipment)
	_module_condition = _add_service("combat_repair", "Ремонт модулей", "", _defense_equipment)
	_add_service("combat_energy_pulse", "Импульсная ячейка", "Один защитный импульс по враждебным кораблям в зоне действия", _defense_equipment)
	_add_service("combat_maintenance", "Обслужить привод", "Восстанавливает ресурс после перелётов и повреждений", _defense_equipment)
	_add_service("combat_auto_repair", "Авторемонт", "Чинит отключённый модуль в спокойном полёте", _defense_equipment)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_defense_equipment.add_child(row)
	_weapon_summary = _label(row, "", 17, MINT)
	_weapon_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weapon_summary.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	for id: String in WEAPON_LABELS:
		var button := _button(row)
		button.text = WEAPON_LABELS[id]
		button.toggle_mode = true
		button.pressed.connect(_request_weapon_selection.bind(id))
		_weapon_buttons[id] = button
	_defense_turrets = VBoxContainer.new()
	_defense_turrets.add_theme_constant_override("separation", 8)
	body.add_child(_defense_turrets)
	_label(_defense_turrets, "Каждое орудие оснащается отдельно.", 15, MUTED)
	for position: String in TURRET_POSITIONS:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _style(Color("112631"), BORDER, 8, 8))
		_defense_turrets.add_child(panel)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 5)
		panel.add_child(column)
		var title := _label(column, TURRET_POSITIONS[position], 19, TEXT)
		var detail := _label(column, "", 15, MUTED)
		detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var choices := HBoxContainer.new()
		choices.add_theme_constant_override("separation", 8)
		column.add_child(choices)
		_turret_rows[position] = {"title": title, "detail": detail, "panel": panel, "choices": choices}
		for kind: String in ["pulse", "focus", "remove"]:
			var action := "combat_turret_%s_%s" % [position, kind]
			var button := _button(choices)
			button.custom_minimum_size = Vector2(176, 46)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.add_theme_font_size_override("font_size", 15)
			button.pressed.connect(_request_turret_service.bind(action, position))
			_turret_buttons[action] = button
	_sync_defense_page()


func _add_equipment_scroll(parent: VBoxContainer, body: VBoxContainer) -> ScrollContainer:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(scroll)
	scroll.add_child(body)
	return scroll


func _select_defense_page(page: DefensePage) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING or _equipment_page != EquipmentPage.DEFENSE:
		return
	_touches.clear()
	_scroll_gestures.clear()
	_defense_page = page
	_defense_scroll.scroll_vertical = 0
	_sync_defense_page()
	_refresh_defense()


func _sync_defense_page() -> void:
	if not is_instance_valid(_defense_equipment):
		return
	_defense_equipment.visible = _defense_page == DefensePage.EQUIPMENT
	_defense_turrets.visible = _defense_page == DefensePage.TURRETS
	for page: int in _defense_tabs:
		_defense_tabs[page].set_pressed_no_signal(page == _defense_page)
		_defense_tabs[page].disabled = page == _defense_page


func _build_navigation() -> void:
	_navigation = VBoxContainer.new()
	_equipment.add_child(_navigation)
	var row := _add_row(_navigation, "Бортовой автопилот", "Ведёт к цели, управляет стыковкой и посадкой")
	_autopilot_button = row[1]
	_autopilot_button.pressed.connect(_request_autopilot_equipment)
	_add_service("navigation_computer", "Навигационный компьютер", "Список целей и пеленг", _navigation)
	_add_service("missile_telemetry", "Ракетная телеметрия", "Камера выпущенной ракеты, пока она в полёте", _navigation)
	_add_service("radar_mapper", "Радар-картограф", "Досье выбранного корабля на бортовом сканере", _navigation)
	_add_service("hyperspace_analyzer", "Анализатор следов", "Читает назначение и время перехода", _navigation)
	_add_service("cloud_analyzer", "Облачный спектрометр", "Измеряет слои атмосферы у цели. Установка в Створе и на Инее", _navigation)
	_add_service("survey_scanner", "Орбитальный сканер", "+180 м к замеру · Створ и Иней", _navigation)
	_add_service("jump_repair", "Ремонт гиперпривода", "Восстанавливает привод после аварийного перехода", _navigation)


func _build_ordnance() -> void:
	_ordnance = VBoxContainer.new()
	_ordnance.add_theme_constant_override("separation", 8)
	_equipment.add_child(_ordnance)
	var supplies := HBoxContainer.new()
	supplies.add_theme_constant_override("separation", 8)
	_ordnance.add_child(supplies)
	var missiles := VBoxContainer.new()
	missiles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	supplies.add_child(missiles)
	var defense := VBoxContainer.new()
	defense.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	supplies.add_child(defense)
	_add_service("combat_launcher", "Ракетная пусковая", "Число направляющих зависит от корпуса", missiles)
	_add_service("combat_missile_dart", "Ракета «Дротик»", "Быстрый манёвр по захваченной цели", missiles)
	_add_service("combat_missile_lance", "Ракета «Копьё»", "Тяжёлая ракета с большей дальностью", missiles)
	_add_service("combat_ecm_advanced", "Усиленные помехи", "Модернизация базового модуля", defense)
	_add_service("combat_decoy", "Ложная цель", "Уводит наведённую ракету в сторону", defense)
	_add_service("combat_unload_missile", "Возврат ракеты", "Порт принимает выбранную ракету за половину цены покупки", defense)
	_rack_summary = _label(_ordnance, "", 17, MINT)
	var rails := GridContainer.new()
	rails.columns = 4
	rails.add_theme_constant_override("h_separation", 8)
	rails.add_theme_constant_override("v_separation", 8)
	_ordnance.add_child(rails)
	for index in range(CombatOrdnance.MAX_SLOT_COUNT):
		var button := _button(rails)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.pressed.connect(_request_missile_selection.bind(index))
		_missile_buttons.append(button)


func _request_missile_selection(slot: int) -> void:
	if not is_open() or _fuel_only or _station_page != StationPage.MINING or _equipment_page != EquipmentPage.ORDNANCE:
		return
	var button: Button = _missile_buttons[slot]
	if button.is_visible_in_tree() and not button.disabled:
		_touches.clear()
		missile_selected.emit(slot)


func _build_pump_controls() -> void:
	_pump_controls = VBoxContainer.new()
	_pump_controls.add_theme_constant_override("separation", 5)
	_transfers.add_child(_pump_controls)
	_label(_pump_controls, "Автоперекачка", 17, MINT)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_pump_controls.add_child(row)
	for mode: String in PUMP_MODES:
		var button := _button(row)
		button.text = PUMP_MODES[mode]
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.pressed.connect(_request_pump_mode.bind(mode))
		_pump_buttons[mode] = button
	_pump_controls.hide()


func _add_transfer(destination: String, title: String) -> void:
	var row := _add_row(_transfers, title, "")
	var button: Button = row[1]
	button.text = "Перелить"
	button.pressed.connect(_request_transfer.bind(destination))
	_transfer_buttons[destination] = button
	_transfer_labels[destination] = row[0]


func _add_row(parent: VBoxContainer, title: String, detail: String) -> Array[Control]:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _style(Color("112631"), Color("263f4b"), 9, 6))
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	panel.add_child(row)
	var copy := VBoxContainer.new()
	copy.add_theme_constant_override("separation", 1)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(copy)
	_label(copy, title, 20, TEXT)
	var description := _label(copy, detail, 15, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var button := _button(row)
	button.custom_minimum_size.x = 268.0
	return [description, button, panel]


func _input(event: InputEvent) -> void:
	if not is_open():
		return
	if event is InputEventScreenTouch:
		var button: Button = _touches.get(event.index)
		_touches.erase(event.index)
		_scroll_gestures.erase(event.index)
		if not event.canceled:
			if event.pressed:
				var scroll := _scroll_at(event.position)
				if scroll != null:
					_scroll_gestures[event.index] = {"scroll": scroll, "start": event.position, "value": scroll.scroll_vertical}
				var hit := _button_at(event.position)
				if hit != null and hit not in _touches.values():
					_touches[event.index] = hit
			elif button != null and _button_touchable_at(button, event.position):
				button.pressed.emit()
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if _scroll_gestures.has(event.index):
			var gesture: Dictionary = _scroll_gestures[event.index]
			if Vector2(gesture.start).distance_to(event.position) > 8.0:
				_touches.erase(event.index)
				var scroll: ScrollContainer = gesture.scroll
				scroll.scroll_vertical = int(gesture.value) + roundi(Vector2(gesture.start).y - event.position.y)
		var button: Button = _touches.get(event.index)
		if button != null and not _button_touchable_at(button, event.position):
			_touches.erase(event.index)
		get_viewport().set_input_as_handled()


func _button_at(point: Vector2) -> Button:
	if _close_button.get_global_rect().has_point(point):
		return _close_button
	if _crew_toggle.is_visible_in_tree() and _crew_toggle.get_global_rect().has_point(point):
		return _crew_toggle
	if _yard_toggle.is_visible_in_tree() and _yard_toggle.get_global_rect().has_point(point):
		return _yard_toggle
	if _customs_toggle.is_visible_in_tree() and _customs_toggle.get_global_rect().has_point(point):
		return _customs_toggle
	if _berth_toggle.is_visible_in_tree() and _berth_toggle.get_global_rect().has_point(point):
		return _berth_toggle
	if _mining_toggle.is_visible_in_tree() and _mining_toggle.get_global_rect().has_point(point):
		return _mining_toggle
	if _button_touchable_at(_bank_toggle, point):
		return _bank_toggle
	var buttons: Array = _action_buttons.values() + [_military_select]
	if _fuel_only:
		buttons = _transfer_buttons.values() + _pump_buttons.values() + [_discard_choice, _discard_button, _cargo_pod_track, _cargo_pod_collect]
	elif _station_page == StationPage.CREW:
		buttons = _crew_buttons
	elif _station_page == StationPage.YARD:
		buttons = _yard_tabs.values()
		if _yard_page == YardPage.OFFERS:
			for row: Dictionary in _yard_rows:
				buttons.append_array([row.exchange, row.purchase])
		elif _yard_page == YardPage.DOS:
			buttons.append_array(_dos_controls)
		elif _yard_page == YardPage.CATALOG:
			buttons.append_array(_yard_catalog_rows)
			buttons.append_array([_yard_catalog_filter, _yard_catalog_prev, _yard_catalog_next,
				_yard_catalog_purchase, _yard_catalog_exchange])
		elif _yard_page == YardPage.TRANSPORT:
			buttons.append_array([_transport_ship_button, _transport_destination_button, _transport_good_button,
				_transport_less, _transport_more, _transport_max, _transport_dispatch, _transport_cancel])
		elif _yard_sale_id.is_empty():
			buttons.append_array([_yard_stored_prev, _yard_stored_next])
			for row: Dictionary in _yard_stored_rows:
				buttons.append_array([row.switch, row.sell])
		else:
			buttons.append_array([_yard_sale_cancel, _yard_sale_confirm])
	elif _station_page == StationPage.CUSTOMS:
		buttons = [_customs_pay, _law_radio]
	elif _station_page == StationPage.BERTH:
		buttons = [_berth_pay, _berth_defer, _civic_donate]
	elif _station_page == StationPage.BANK:
		buttons = [_bank_borrow, _bank_repay, _bank_payoff, _deposit_toggle]
		buttons.append_array(_deposit_buttons.values())
	elif _station_page == StationPage.MINING:
		buttons += _equipment_tabs.values()
		match _equipment_page:
			EquipmentPage.FLIGHT: buttons += _fuel_remove_buttons.values() + _drive_buttons.values()
			EquipmentPage.DEFENSE: buttons += _weapon_buttons.values() + _defense_tabs.values() + _turret_buttons.values()
			EquipmentPage.NAVIGATION: buttons.append(_autopilot_button)
			EquipmentPage.ORDNANCE: buttons += _missile_buttons
	for button: Button in buttons:
		if _button_touchable_at(button, point):
			return button
	return null


func _button_touchable_at(button: Button, point: Vector2) -> bool:
	if button.disabled or not button.is_visible_in_tree() or not button.get_global_rect().has_point(point):
		return false
	for scroll: ScrollContainer in [_mining_scroll, _defense_scroll, _transport_scroll]:
		if scroll.is_ancestor_of(button):
			var exposed := scroll.get_global_rect().intersection(button.get_global_rect())
			return exposed.size.y >= 44.0 and exposed.has_point(point)
	return true


func _scroll_at(point: Vector2) -> ScrollContainer:
	for scroll: ScrollContainer in [_mining_scroll, _defense_scroll, _transport_scroll]:
		if scroll.is_visible_in_tree() and scroll.get_global_rect().has_point(point):
			return scroll
	return null


func _cancel_button_touch(button: Button) -> void:
	for finger: int in _touches.keys():
		if _touches[finger] == button:
			_touches.erase(finger)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_touches.clear()
		_scroll_gestures.clear()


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
	_insets.add_theme_constant_override("margin_left", ceili(insets.x))
	_insets.add_theme_constant_override("margin_top", ceili(insets.y))
	_insets.add_theme_constant_override("margin_right", ceili(insets.z))
	_insets.add_theme_constant_override("margin_bottom", ceili(insets.w))
	var compact := get_viewport().get_visible_rect().size.x - insets.x - insets.z < 900.0
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS if compact else TextServer.OVERRUN_NO_TRIMMING
	for button: Button in [_crew_toggle, _yard_toggle, _customs_toggle, _berth_toggle, _mining_toggle, _close_button]:
		button.custom_minimum_size.x = 78.0 if compact else 104.0
		button.add_theme_font_size_override("font_size", 14 if compact else 17)
	for tab: Button in _equipment_tabs.values():
		tab.add_theme_font_size_override("font_size", 14 if compact else 17)
	var usable_height := get_viewport().get_visible_rect().size.y - insets.y - insets.w
	_mining_scroll.custom_minimum_size.y = clampf(usable_height - 280.0, 136.0, 380.0)
	_defense_scroll.custom_minimum_size.y = clampf(usable_height - 280.0, 136.0, 380.0)
	_transport_scroll.custom_minimum_size.y = clampf(usable_height - 210.0, 160.0, 420.0)
	_touches.clear()
	_scroll_gestures.clear()


static func _decimal(value: float) -> String:
	return ("%.1f" % value).replace(".", ",")


static func _label(parent: Container, caption: String, font_size: int, tint: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", tint)
	parent.add_child(label)
	return label


static func _button(parent: Container) -> Button:
	var button := Button.new()
	button.custom_minimum_size.y = 52.0
	button.add_theme_font_size_override("font_size", 17)
	button.add_theme_color_override("font_color", TEXT)
	button.add_theme_color_override("font_disabled_color", MUTED)
	button.add_theme_stylebox_override("normal", _style(Color("16403d"), Color("4e8b82"), 7, 12))
	button.add_theme_stylebox_override("hover", _style(Color("206058"), MINT, 7, 12))
	button.add_theme_stylebox_override("pressed", _style(Color("143331"), MINT, 7, 12))
	button.add_theme_stylebox_override("disabled", _style(Color("14242d"), BORDER, 7, 12))
	var focus := _style(Color.TRANSPARENT, MINT, 7, 0)
	focus.draw_center = false
	focus.set_border_width_all(2)
	button.add_theme_stylebox_override("focus", focus)
	parent.add_child(button)
	return button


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

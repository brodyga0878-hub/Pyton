extends RefCounted
## Local tariffs, inventories and offered freight routes.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const HYDROGEN := "hydrogen"
const PRE_HYDROGEN_GOODS := ["ore", "crystal", "ice", "circuits", "medical"]
const LEGACY_GOODS := ["ore", "crystal", "ice", "circuits", "medical", HYDROGEN]
const GOODS := [
	"ore", "crystal", "ice", "circuits", "medical", HYDROGEN,
	"grain", "protein", "rations", "cultures", "textiles", "sterile_kits",
	"alloys", "ceramics", "polymers", "power_cells", "machinery", "robotics",
	"optics", "computers", "instruments", "ecology", "luxuries", "spices",
	"filters", "fertilizer", "coolant", "weapon_parts", "biosamples", "reactor_fuel",
	"scrap", "reactor_waste", "sludge",
]
const DosTrade := preload("res://scripts/dos_trade.gd")
const ALL_GOODS := GOODS + DosTrade.EXTRA
const GROUPS := ["Основные", "Снабжение", "Промышленность", "Технологии", "Спецгрузы", "Утилизация"]
const GROUP_SIZE := 6
const MAX_HIDDEN_STOCK := 16
const SUPPLY_INTERVAL := 300.0
# Explicitly model these goods at the 330 FFE terminals. The rest keep their
# original restocking schedule until they have an actual production chain.
const LOCAL_GOODS := ["ore", "ice", "crystal", "grain", "rations", "hydrogen",
	"alloys", "circuits", "medical", "power_cells", "scrap", "machinery"]
const MAX_STOCK := 96
const STOCK_PER_PRICE_STEP := 6.0
const MAX_STOCK_PRICE_CHANGE := 8

const BUY_PRICES := {
	0: {"ore": 23, "crystal": 43, "ice": 17, "circuits": 34, "medical": 68, HYDROGEN: 18},
	1: {"ore": 25, "crystal": 34, "ice": 32, "circuits": 49, "medical": 54, HYDROGEN: 25},
	3: {"ore": 34, "crystal": 57, "ice": 26, "circuits": 58, "medical": 74, HYDROGEN: 13},
	10: {"ore": 32, "crystal": 52, "ice": 21, "circuits": 43, "medical": 42, HYDROGEN: 20},
	11: {"ore": 38, "crystal": 40, "ice": 37, "circuits": 65, "medical": 77, HYDROGEN: 27},
	Catalog.FRINGE_ARRIVAL_PORT: {"ore": 30, "crystal": 54, "ice": 33, "circuits": 56, "medical": 72, HYDROGEN: 21},
	Catalog.FRINGE_SECOND_PORT: {"ore": 41, "crystal": 40, "ice": 24, "circuits": 37, "medical": 61, HYDROGEN: 15},
	Catalog.HEATHER_PORT: {"ore": 45, "crystal": 56, "ice": 21, "circuits": 64, "medical": 78, HYDROGEN: 30},
	Catalog.LIMIT_PORT: {"ore": 42, "crystal": 39, "ice": 48, "circuits": 73, "medical": 86, HYDROGEN: 37},
	Catalog.GROUND_PAD: {"ore": 29, "crystal": 46, "ice": 23, "circuits": 57, "medical": 66, HYDROGEN: 19},
	Catalog.GROUND_HANGAR: {"ore": 39, "crystal": 49, "ice": 32, "circuits": 39, "medical": 57, HYDROGEN: 24},
}

const SUPPLY_SELL_PRICES := {
	0: {"circuits": 29, "medical": 57, HYDROGEN: 14},
	1: {"circuits": 43, "medical": 48, HYDROGEN: 20},
	3: {"circuits": 52, "medical": 67, HYDROGEN: 9},
	10: {"circuits": 38, "medical": 36, HYDROGEN: 16},
	11: {"circuits": 55, "medical": 68, HYDROGEN: 22},
	Catalog.FRINGE_ARRIVAL_PORT: {"circuits": 50, "medical": 65, HYDROGEN: 17},
	Catalog.FRINGE_SECOND_PORT: {"circuits": 32, "medical": 52, HYDROGEN: 11},
	Catalog.HEATHER_PORT: {"circuits": 56, "medical": 68, HYDROGEN: 25},
	Catalog.LIMIT_PORT: {"circuits": 63, "medical": 75, HYDROGEN: 31},
	Catalog.GROUND_PAD: {"circuits": 50, "medical": 56, HYDROGEN: 15},
	Catalog.GROUND_HANGAR: {"circuits": 34, "medical": 49, HYDROGEN: 19},
}

const REPAIR_PRICES := {
	0: 2, 1: 3, 3: 2, 10: 3, 11: 2, Catalog.FRINGE_ARRIVAL_PORT: 3, Catalog.FRINGE_SECOND_PORT: 2,
	Catalog.HEATHER_PORT: 4, Catalog.LIMIT_PORT: 4,
	Catalog.GROUND_PAD: 3, Catalog.GROUND_HANGAR: 2,
}

const INITIAL_STOCKS := {
	"0": {"ore": 45, "crystal": 12, "ice": 56, "circuits": 48, "medical": 13, HYDROGEN: 32},
	"1": {"ore": 31, "crystal": 38, "ice": 9, "circuits": 15, "medical": 38, HYDROGEN: 18},
	"3": {"ore": 14, "crystal": 8, "ice": 24, "circuits": 11, "medical": 7, HYDROGEN: 44},
	"10": {"ore": 18, "crystal": 11, "ice": 47, "circuits": 26, "medical": 55, HYDROGEN: 30},
	"11": {"ore": 8, "crystal": 32, "ice": 7, "circuits": 8, "medical": 9, HYDROGEN: 14},
	"16": {"ore": 37, "crystal": 12, "ice": 16, "circuits": 14, "medical": 11, HYDROGEN: 26},
	"17": {"ore": 17, "crystal": 42, "ice": 36, "circuits": 43, "medical": 25, HYDROGEN: 40},
	"20": {"ore": 23, "crystal": 19, "ice": 58, "circuits": 14, "medical": 10, HYDROGEN: 16},
	"24": {"ore": 21, "crystal": 54, "ice": 13, "circuits": 12, "medical": 8, HYDROGEN: 12},
	"87": {"ore": 62, "crystal": 16, "ice": 39, "circuits": 12, "medical": 18, HYDROGEN: 45},
	"88": {"ore": 19, "crystal": 22, "ice": 12, "circuits": 46, "medical": 26, HYDROGEN: 30},
}

const SPECIALTIES := {
	"mining": "Добыча и обогащение",
	"food": "Пищевое производство",
	"industry": "Производство оборудования",
	"research": "Исследования и медицина",
	"transit": "Перевалка и снабжение",
	"recycling": "Переработка и утилизация",
}
# Port functions coexist inside a settled system.
const PORT_SPECIALTIES := {
	0: "industry", 1: "food", 3: "mining", 10: "research", 11: "transit",
	Catalog.FRINGE_ARRIVAL_PORT: "transit", Catalog.FRINGE_SECOND_PORT: "recycling",
	Catalog.HEATHER_PORT: "food", Catalog.LIMIT_PORT: "mining",
	Catalog.GROUND_PAD: "food", Catalog.GROUND_HANGAR: "industry",
}
const STREAMED_LEGACY_GOODS := {
	"ore": {"price": 31, "source": "mining", "buyer": "industry"},
	"crystal": {"price": 48, "source": "mining", "buyer": "research"},
	"ice": {"price": 25, "source": "mining", "buyer": "food"},
	"circuits": {"price": 47, "source": "industry", "buyer": "research"},
	"medical": {"price": 64, "source": "research", "buyer": "transit"},
	HYDROGEN: {"price": 22, "source": "transit", "buyer": "mining"},
}
const NEW_GOODS := {
	"grain": {"name": "Зерно", "price": 24, "source": "food", "buyer": "transit", "use": "Пищевое сырьё для снабжения экипажей."},
	"protein": {"name": "Белковые смеси", "price": 33, "source": "food", "buyer": "research", "use": "Основа медицинских и пищевых смесей."},
	"rations": {"name": "Рационы", "price": 38, "source": "food", "buyer": "mining", "use": "Запасы для дальних добывающих смен."},
	"cultures": {"name": "Биокультуры", "price": 54, "source": "research", "buyer": "food", "use": "Закваски для тепличных и пищевых линий."},
	"textiles": {"name": "Техноткань", "price": 33, "source": "industry", "buyer": "transit", "use": "Ремонт скафандров и грузовых оболочек."},
	"sterile_kits": {"name": "Стерильные наборы", "price": 53, "source": "research", "buyer": "transit", "use": "Оснащение перевалочных медпунктов."},
	"alloys": {"name": "Сплавы", "price": 47, "source": "mining", "buyer": "industry", "use": "Сырьё для несущих деталей и обшивки."},
	"ceramics": {"name": "Керамика", "price": 41, "source": "mining", "buyer": "industry", "use": "Изоляторы и жаропрочные облицовки."},
	"polymers": {"name": "Полимеры", "price": 35, "source": "recycling", "buyer": "industry", "use": "Уплотнители, трубки и сменная тара."},
	"power_cells": {"name": "Энергоячейки", "price": 66, "source": "industry", "buyer": "transit", "use": "Питание маяков и грузовых механизмов."},
	"machinery": {"name": "Станки", "price": 83, "source": "industry", "buyer": "recycling", "use": "Оснастка для сортировки и переработки."},
	"robotics": {"name": "Роботехника", "price": 106, "source": "industry", "buyer": "mining", "use": "Удалённая работа в шахтах и карьерах."},
	"optics": {"name": "Оптика", "price": 68, "source": "research", "buyer": "industry", "use": "Линзы сканеров и производственных датчиков."},
	"computers": {"name": "Вычислители", "price": 90, "source": "industry", "buyer": "research", "use": "Вычислительные блоки лабораторий."},
	"instruments": {"name": "Приборы", "price": 79, "source": "research", "buyer": "mining", "use": "Полевые измерения и разведка залежей."},
	"ecology": {"name": "Агромодули", "price": 74, "source": "industry", "buyer": "food", "use": "Контроль питания культур на фермах."},
	"luxuries": {"name": "Изделия мастеров", "price": 102, "source": "transit", "buyer": "research", "use": "Редкие изделия для рынков больших поселений."},
	"spices": {"name": "Пряности", "price": 59, "source": "food", "buyer": "transit", "use": "Дорогие добавки к дорожным рационам."},
	"filters": {"name": "Фильтры", "price": 39, "source": "industry", "buyer": "recycling", "use": "Очистка воздуха и производственных стоков."},
	"fertilizer": {"name": "Удобрения", "price": 26, "source": "recycling", "buyer": "food", "use": "Питание тепличных посадок."},
	"coolant": {"name": "Охладители", "price": 52, "source": "mining", "buyer": "industry", "use": "Рабочие жидкости станков и теплообменников."},
	"weapon_parts": {"name": "Оружейные узлы", "price": 116, "source": "industry", "buyer": "transit", "use": "Комплектующие оборонных систем."},
	"biosamples": {"name": "Биообразцы", "price": 101, "source": "research", "buyer": "food", "use": "Образцы для контролируемого карантина."},
	"reactor_fuel": {"name": "Реакторное топливо", "price": 133, "source": "mining", "buyer": "research", "use": "Силовые установки портов."},
	"scrap": {"name": "Металлолом", "price": 15, "source": "industry", "buyer": "recycling", "use": "Вторичное сырьё для перерабатывающих линий."},
	"reactor_waste": {"name": "Реакторные отходы", "price": -24, "source": "research", "buyer": "recycling", "use": "Оплачиваемый вывоз и платная утилизация."},
	"sludge": {"name": "Загрязнённый шлам", "price": -16, "source": "industry", "buyer": "recycling", "use": "Отходы фильтрации, требующие приёмки."},
}
const ALLOWANCES := {
	"medical": [-1, 4],
	"weapon_parts": [3, 0],
	"biosamples": [0, 3],
	"reactor_fuel": [2, 0],
}
const CONTACTS := {
	3: {"name": "Перевалочный диспетчер", "goods": ["weapon_parts", "biosamples"]},
	10: {"name": "Поставщик лабораторий", "goods": ["medical", "biosamples", "reactor_fuel"]},
	11: {"name": "Агент складского ряда", "goods": ["medical", "weapon_parts", "reactor_fuel"]},
	Catalog.FRINGE_SECOND_PORT: {"name": "Приёмщик старого дока", "goods": ["weapon_parts", "biosamples", "reactor_fuel"]},
	Catalog.HEATHER_PORT: {"name": "Представитель каравана", "goods": ["medical", "biosamples", "reactor_fuel"]},
	Catalog.LIMIT_PORT: {"name": "Дальний снабженец", "goods": ["medical", "weapon_parts", "reactor_fuel"]},
}

const LUNAR_COURIER_ID := "iney_research_exchange"
const COURIERS := {
	"relay_calibration": {
		"id": "relay_calibration", "origin": 0, "stops": [1, 3], "reward": 570,
		"title": "Калибровка маяков", "cargo": "Калибровочные маяки",
	},
	"instrument_return": {
		"id": "instrument_return", "origin": 1, "stops": [3, 0], "reward": 660,
		"title": "Возврат приборов", "cargo": "Эталонные фотометры",
	},
	"outer_relay": {
		"id": "outer_relay", "origin": 3, "stops": [0, 10, 11], "reward": 1080,
		"title": "Связь с Веларом", "cargo": "Модули телеметрии",
	},
	"geology_archive": {
		"id": "geology_archive", "origin": 10, "stops": [11, 0, 1], "reward": 1050,
		"title": "Геологический архив", "cargo": "Контейнеры с образцами",
	},
	"clinical_supply": {
		"id": "clinical_supply", "origin": 11, "stops": [10, 3], "reward": 790,
		"title": "Снабжение медпункта", "cargo": "Портативные анализаторы",
	},
	"fringe_shuttle": {
		"id": "fringe_shuttle", "origin": Catalog.FRINGE_ARRIVAL_PORT,
		"stops": [Catalog.FRINGE_SECOND_PORT, Catalog.FRINGE_ARRIVAL_PORT], "reward": 620,
		"title": "Сверка сигналов", "cargo": "Регистраторы радиосигналов",
	},
	"fringe_beacons": {
		"id": "fringe_beacons", "origin": Catalog.FRINGE_SECOND_PORT,
		"stops": [Catalog.FRINGE_ARRIVAL_PORT, 10, 11], "reward": 1100,
		"title": "Маяки Кромки", "cargo": "Маячные компенсаторы",
	},
	"heather_cores": {
		"id": "heather_cores", "origin": Catalog.HEATHER_PORT,
		"stops": [Catalog.FRINGE_ARRIVAL_PORT, Catalog.FRINGE_SECOND_PORT], "reward": 1050,
		"title": "Керны Вереска", "cargo": "Кассеты с кернами",
	},
	"limit_telemetry": {
		"id": "limit_telemetry", "origin": Catalog.LIMIT_PORT,
		"stops": [Catalog.FRINGE_SECOND_PORT, 10, 11], "reward": 1440,
		"title": "Архив Предела", "cargo": "Записи дальнего наблюдения",
	},
	"slope_samples": {
		"id": "slope_samples", "origin": Catalog.GROUND_PAD, "stops": [11, 10], "reward": 690,
		"title": "Сверка проб Лазури", "cargo": "Контрольные кассеты",
	},
	"lazur_workshop": {
		"id": "lazur_workshop", "origin": Catalog.GROUND_HANGAR, "stops": [Catalog.GROUND_PAD, 10], "reward": 650,
		"title": "Посылка из мастерской", "cargo": "Сменные клапаны",
	},
	LUNAR_COURIER_ID: {
		"id": LUNAR_COURIER_ID, "origin": Catalog.LUNAR_OUTPOST_PORT,
		"stops": [1, Catalog.LUNAR_OUTPOST_PORT], "reward": 1100, "duration": 720,
		"title": "Сверка приборов", "cargo": "Калибровочный модуль",
	},
}
const PLANETARY_DELIVERY_PREFIX := "planetary_delivery_"
const PLANETARY_PAYLOADS := {
	"mining": {"cargo": "Опечатанные пробы породы", "premium": 0},
	"food": {"cargo": "Опечатанные сухие пайки", "premium": 12},
	"industry": {"cargo": "Опечатанные запасные клапаны", "premium": 24},
	"research": {"cargo": "Опечатанные приборные кассеты", "premium": 36},
	"transit": {"cargo": "Опечатанные диспетчерские ведомости", "premium": 48},
	"recycling": {"cargo": "Опечатанные сменные фильтры", "premium": 60},
}

# Only the fixed FFE ports are cached. Their initial inventories are
# invariant across saves, whereas actual stock always belongs to the pilot.
static var _dos_baselines := {}
var _dos_quotes := {}
var _stocks := _initial_stock()
var _hidden_stocks := _initial_hidden_stock()
# Unvisited streamed markets are at their deterministic baseline. Only changed goods are stored.
var _streamed_stocks: Dictionary[String, Dictionary] = {}


static func good_name(good: String) -> String:
	if good in DosTrade.EXTRA:
		return DosTrade.title(good)
	match good:
		"circuits": return "Микросхемы"
		"medical": return "Медикаменты"
		HYDROGEN: return "Водород"
		_: return str(NEW_GOODS[good].name) if NEW_GOODS.has(good) else Catalog.resource_name(good)


static func good_use(good: String) -> String:
	return str(NEW_GOODS[good].use) if NEW_GOODS.has(good) else ""


static func goods_for_group(group: int) -> Array:
	return GOODS.slice(group * GROUP_SIZE, (group + 1) * GROUP_SIZE)


static func allowance(authority: int, good: String) -> int:
	return int(ALLOWANCES[good][authority]) if authority in [0, 1] and ALLOWANCES.has(good) else -1


static func profile(port: int, owner: int, settlements: int, pressure: int, contested: bool) -> Dictionary:
	var place := str(PORT_SPECIALTIES.get(port, ""))
	var streamed := place.is_empty() and Catalog.is_procedural_port(port)
	if streamed:
		place = str(Catalog.site(port).get("specialty", "transit"))
		if not SPECIALTIES.has(place):
			place = "transit"
	elif place.is_empty():
		return {}
	var developed := Catalog.system_of_site(port) < Catalog.CORE_SYSTEM_COUNT
	var hazard := (0 if developed else 2) + (3 + pressure / 20 if contested else 0)
	var local := {"specialty": place, "label": SPECIALTIES[place], "owner": owner,
		"settlements": settlements, "risk": int(hazard)}
	if streamed:
		local["streamed"] = true
	return local


static func supply_flow(good: String, local: Dictionary) -> int:
	var streamed := bool(local.get("streamed", false))
	var item := _supply_profile(good, streamed)
	if item.is_empty() or local.is_empty():
		return 0
	var producer: bool = local.specialty == item.source
	var buyer: bool = local.specialty == item.buyer
	# Each procedural terminal has its own local supply, independent of other ports.
	var settlements := 1 if streamed else int(local.settlements)
	var production := 2 + settlements if producer else 0
	var demand := 2 + (settlements + 1) / 2 if buyer else 0
	if streamed and local.get("upgraded", false):
		production += 2 if producer else 0
		demand += 1 if buyer else 0
	if producer and int(local.risk) >= 4:
		production = maxi(1, production - 2)
	return production - demand


static func _supply_profile(good: String, streamed: bool) -> Dictionary:
	if streamed and STREAMED_LEGACY_GOODS.has(good):
		return STREAMED_LEGACY_GOODS[good]
	return NEW_GOODS.get(good, {})


static func contact(port: int, owner: int) -> Dictionary:
	if not CONTACTS.has(port):
		return {}
	var available: Array[String] = []
	for good: String in CONTACTS[port].goods:
		if allowance(owner, good) >= 0:
			available.append(good)
	return {} if available.is_empty() else {"name": CONTACTS[port].name, "goods": available}


static func price(port: int, good: String, side: String, local: Dictionary = {}) -> int:
	var streamed := Catalog.is_procedural_port(port)
	if side not in ["buy", "sell"] or (not BUY_PRICES.has(port) and not streamed):
		return 0
	var adjustment := 0
	if good in DosTrade.ITEMS and Catalog.is_dos_site(port):
		var quote := DosTrade.terms(port, good, int(local.get("day", 0)))
		if not quote.is_empty():
			var base := DosTrade.price(quote, side)
			if good in DosTrade.EXTRA:
				return base + int(local.get("risk", 0)) if base > 0 else base
			# Shared goods also feed the local factories and fixed escrow.
			# Apply the DOS deviation relative to its own table price, in
			# the smaller units used for payroll and intermediate materials.
			var nominal := maxi(1, int(DosTrade.MARKET[quote.index][0]))
			adjustment = clampi(roundi((float(quote.value) / nominal - 1.0) * 3.0), -2, 2)
	if not streamed and good in LEGACY_GOODS:
		if side == "buy":
			return BUY_PRICES[port].get(good, 0)
		return Catalog.price(port, good) if good in Catalog.RESOURCES else SUPPLY_SELL_PRICES[port].get(good, 0)
	var item := _supply_profile(good, streamed)
	if item.is_empty():
		return 0
	if local.is_empty():
		local = _default_profile(port)
	var tagged := int(item.price)
	var spread := maxi(3, roundi(absi(tagged) * 0.07))
	var flow := supply_flow(good, local)
	var fair := tagged + adjustment - signi(flow) * (maxi(5, absi(tagged) / 5) + absi(flow))
	if int(local.owner) == 1 and (allowance(1, good) >= 0 or item.source == "research"):
		fair += spread
	if tagged < 0:
		fair += mini(int(local.risk), 6) * signi(flow) * -1
		return mini(-spread - 1, fair) + (spread if side == "buy" else -spread)
	fair += int(local.risk) * (2 if flow < 0 else 1)
	return maxi(spread + 1, fair) + (spread if side == "buy" else -spread)


static func repair_price(port: int) -> int:
	if Catalog.is_procedural_port(port):
		return 2 if _default_profile(port).specialty == "industry" else 3
	return REPAIR_PRICES.get(port, 0)


static func courier_at(port: int, shift := 0) -> Dictionary:
	for route: Dictionary in COURIERS.values():
		if route.origin == port:
			return route.duplicate(true)
	if shift > 0 and Catalog.is_dos_site(port) and Catalog.is_port(port):
		return _historical_courier(port, shift)
	return _planetary_courier(port)


static func courier(id: String) -> Dictionary:
	if COURIERS.has(id):
		return COURIERS[id].duplicate(true)
	if not id.begins_with(PLANETARY_DELIVERY_PREFIX):
		return {}
	var digits := id.substr(PLANETARY_DELIVERY_PREFIX.length())
	var shift := 0
	if ":" in digits:
		var pieces := digits.split(":")
		if pieces.size() != 2 or not pieces[1].is_valid_int() or pieces[1].length() > 5:
			return {}
		shift = int(pieces[1])
		if shift < 1 or shift > 36526:
			return {}
		digits = pieces[0]
	var maximum := str(Catalog.SITE_ID_LIMIT - 1)
	if digits.is_empty() or digits.length() > maximum.length() or (digits.length() > 1 and digits[0] == "0"):
		return {}
	for index in range(digits.length()):
		var code := digits.unicode_at(index)
		if code < 48 or code > 57:
			return {}
	if digits.length() == maximum.length() and digits.casecmp_to(maximum) > 0:
		return {}
	var route := courier_at(digits.to_int(), shift)
	return route if not route.is_empty() and str(route.id) == id else {}


static func _planetary_courier(port: int) -> Dictionary:
	# Stable save IDs identify a real origin, never a transient catalog order.
	# Keep issued contracts valid after adding destinations to the same system.
	if Catalog.is_dos_site(port):
		return _historical_courier(port) if Catalog.is_port(port) else {}
	if not Catalog.is_procedural_port(port):
		return {}
	var specialist: Array = Catalog.settlement_pair(Catalog.system_of_site(port)) if Catalog.is_settlement_port(port) else []
	var upward := Catalog.is_streamed_surface_port(port) or Catalog.is_settlement_surface_port(port)
	var surface_port := port if upward else Catalog.FIRST_STREAMED_SURFACE_PORT_SITE + port - Catalog.FIRST_STREAMED_PORT_SITE
	var orbital_port := Catalog.FIRST_STREAMED_PORT_SITE + port - Catalog.FIRST_STREAMED_SURFACE_PORT_SITE if upward else port
	if specialist.size() == 2:
		orbital_port = specialist[0]
		surface_port = specialist[1]
	elif not Catalog.is_streamed_port(orbital_port) or not Catalog.is_streamed_surface_port(surface_port):
		return {}
	var system := Catalog.system_of_site(port)
	var pair := Catalog.freight_pair(system)
	if pair.size() != 2 or not pair.has(orbital_port) or not pair.has(surface_port):
		return {}
	if Catalog.system_of_site(orbital_port) != system or Catalog.system_of_site(surface_port) != system:
		return {}
	var terminal: Dictionary = Catalog.site(surface_port)
	var terminal_class := str(terminal.get("port_class", ""))
	if terminal_class not in ["surface_pad", "surface_hangar"]:
		return {}
	var payload: Dictionary = PLANETARY_PAYLOADS.get(str(Catalog.site(port).get("specialty", "transit")), PLANETARY_PAYLOADS.transit)
	var to_hangar := not upward and terminal_class == "surface_hangar"
	var reward := 190 + int(payload.premium) + (0 if upward else 30 if to_hangar else 15)
	return {
		"id": PLANETARY_DELIVERY_PREFIX + str(port), "origin": port,
		"stops": [orbital_port if upward else surface_port], "reward": reward,
		"title": ("Приборные кассеты на орбиту" if upward else "Приборные кассеты в лунный институт") if not specialist.is_empty() else ("Груз на орбиту" if upward else "Доставка на планету"),
		"cargo": str(payload.cargo), "duration": 270 if to_hangar else 240,
	}


static func _historical_courier(origin: int, shift := 0) -> Dictionary:
	# Match a dock to the nearest other historical terminal, preferring
	# ground/orbit transfers on one world. Use epoch zero so that travelling
	# bodies cannot silently change the destination of an accepted ticket.
	var port := Catalog.site(origin)
	var surface := port.has("ground_body")
	var host := int(port.get("ground_body", port.get("orbit_parent", -1)))
	var start: Vector3 = Orbit.sample(origin, 0.0).position
	var stop := -1
	var rank := 3
	var distance := INF
	for id: int in Catalog.ports_for(Catalog.system_of_site(origin)):
		if id == origin or not Catalog.is_dos_site(id):
			continue
		var candidate := Catalog.site(id)
		var parent := int(candidate.get("ground_body", candidate.get("orbit_parent", -1)))
		var priority := 2 if parent != host else int(candidate.has("ground_body") == surface)
		var gap := start.distance_to(Orbit.sample(id, 0.0).position)
		if priority < rank or (priority == rank and gap < distance):
			rank = priority
			distance = gap
			stop = id
	if stop == -1:
		return {}
	var goods: Dictionary = PLANETARY_PAYLOADS[port.specialty]
	var suffix := ""
	var bonus := 0
	if shift > 0:
		# The day is part of the issued ticket identity. Previously accepted
		# routes keep their cargo and promised pay even after the board changes.
		var context := DosTrade.policy(origin)
		var offset := posmod(origin + int(context.political_word) + shift, PLANETARY_PAYLOADS.size())
		goods = PLANETARY_PAYLOADS.values()[offset]
		suffix = ":" + str(shift)
		bonus = int(context.population_class) * 5 + int(context.danger_id) * 10
	return {"id": PLANETARY_DELIVERY_PREFIX + str(origin) + suffix, "origin": origin, "stops": [stop],
		"title": "Доставка в порт «%s»" % Catalog.site(stop).name, "cargo": str(goods.cargo),
		"duration": 360 + ceili(distance / 8.0), "reward": 205 + bonus + int(goods.premium) + ceili(distance / 24.0)}


func stock(port: int, good: String, hidden := false) -> int:
	if not hidden and Catalog.is_procedural_port(port):
		var changes: Dictionary = _streamed_stocks.get(str(port), {})
		return int(changes[good]) if changes.has(good) else _initial_count(port, good)
	var inventory: Dictionary = (_hidden_stocks if hidden else _stocks).get(str(port), {})
	return inventory.get(good, 0)


func _regional_base(port: int, good: String, side: String, local: Dictionary) -> int:
	# Ownership and war risk can change. Replace a terminal's base quotes
	# together on a change, never cache a quantity or a stock-dependent price.
	if local.is_empty():
		local = _default_profile(port)
	var table: Dictionary = _dos_quotes.get(port, {})
	if table.is_empty() or table.profile != local:
		table = {"profile": local.duplicate(), "buy": {}, "sell": {}}
		_dos_quotes[port] = table
	if not table[side].has(good):
		table[side][good] = price(port, good, side, local)
	return int(table[side][good])


func trade_value(port: int, good: String, side: String, quantity: int, local: Dictionary = {}, hidden := false) -> int:
	var capacity := MAX_HIDDEN_STOCK if hidden else MAX_STOCK
	if quantity <= 0 or quantity > capacity:
		return 0
	if side not in ["buy", "sell"]:
		return 0
	var regional := not hidden and Catalog.is_dos_site(port) and good in LOCAL_GOODS
	var base := _regional_base(port, good, side, local) if regional else price(port, good, side, local)
	if hidden:
		if local.is_empty() or not contact(port, int(local.owner)).get("goods", []).has(good):
			return 0
		var risk := int(local.risk)
		base = ceili(base * (1.45 if side == "buy" else 1.27)) + (12 if side == "buy" else 2) + risk * 3
	if base == 0:
		return 0
	var normal_stock := _hidden_initial(port, good) if hidden else _initial_count(port, good)
	var supply := stock(port, good, hidden)
	var total := 0
	for index in range(quantity):
		# Reversing a transaction quotes both sides at the same inventory levels.
		var slot := supply - index if side == "buy" else supply + index + 1
		var shortage := normal_stock - clampi(slot, 0, capacity)
		var step_size := 2.0 if hidden else STOCK_PER_PRICE_STEP
		var steps := mini(floori(absi(shortage) / step_size), MAX_STOCK_PRICE_CHANGE)
		# Quote the same stock level in both directions. Keep launch prices
		# unchanged and signal a shortage well before the last unit is sold.
		if regional:
			steps += mini(15, maxi(0, absi(shortage) - 2) / 2)
		var quote := base + signi(shortage) * steps
		total += maxi(1, quote) if base > 0 else mini(-1, quote)
	return total


func change_stock(port: int, good: String, amount: int, hidden := false) -> bool:
	if not hidden and Catalog.is_procedural_port(port):
		return _change_streamed_stock(port, good, amount)
	var inventory: Dictionary = (_hidden_stocks if hidden else _stocks).get(str(port), {})
	if not inventory.has(good):
		return false
	var current: int = inventory[good]
	if amount < -current:
		return false
	var capacity := MAX_HIDDEN_STOCK if hidden else MAX_STOCK
	inventory[good] = current + mini(amount, capacity - current)
	return true


func _change_streamed_stock(port: int, good: String, amount: int) -> bool:
	if good not in GOODS and not (Catalog.is_dos_site(port) and good in DosTrade.EXTRA):
		return false
	var key := str(port)
	var changes: Dictionary = _streamed_stocks.get(key, {})
	var baseline := _initial_count(port, good)
	var current := int(changes.get(good, baseline))
	if amount < -current:
		return false
	var updated := current + mini(amount, MAX_STOCK - current)
	if updated == baseline:
		changes.erase(good)
	else:
		changes[good] = updated
	if changes.is_empty():
		_streamed_stocks.erase(key)
	else:
		_streamed_stocks[key] = changes
	return true


func advance(previous_epoch: float, next_epoch: float, sim: RefCounted) -> void:
	var intervals := floori(next_epoch / SUPPLY_INTERVAL) - floori(previous_epoch / SUPPLY_INTERVAL)
	if intervals <= 0 and DosTrade.day(next_epoch) == DosTrade.day(previous_epoch):
		return
	for key: String in _stocks:
		var port := int(key)
		if not sim.station_operational(port):
			continue
		var local: Dictionary = sim.market_profile(port)
		var inventory: Dictionary = _stocks[key]
		for good: String in NEW_GOODS:
			inventory[good] = clampi(int(inventory[good]) + intervals * supply_flow(good, local), 0, MAX_STOCK)
	for key: String in _streamed_stocks.keys():
		var port := int(key)
		if not sim.station_operational(port) and not (port == Catalog.FIRST_THARGOID_SITE and sim.thargoid_level(port) >= 2):
			continue
		var local := _default_profile(port)
		# Preserve the original storage baseline for existing saves. A commissioned
		# workshop changes replenishment and prices, not the contents on reload.
		var live: Dictionary = sim.market_profile(port) if Catalog.is_strategy_port(port) or Catalog.is_thargoid_port(port) or Catalog.is_territory_port(port) else local
		var changes := _streamed_stocks[key]
		for good: String in changes.keys():
			if Catalog.is_dos_site(port) and good in LOCAL_GOODS:
				continue
			var baseline := _initial_count(port, good, local)
			if good in DosTrade.EXTRA:
				# Refresh the additional listings on the daily board boundary.
				var days := DosTrade.day(next_epoch) - DosTrade.day(previous_epoch)
				if days > 0 and good != "alien_artefacts":
					var target := mini(MAX_STOCK - 1, int(DosTrade.terms(port, good, DosTrade.day(next_epoch)).stock))
					changes[good] = int(move_toward(changes[good], target, 4.0 * days))
					if changes[good] == baseline:
						changes.erase(good)
				continue
			var offset := int(changes[good]) - baseline
			var recovered := intervals * (1 + maxi(0, supply_flow(good, live)))
			if recovered >= absi(offset):
				changes.erase(good)
			else:
				changes[good] -= signi(offset) * recovered
		if changes.is_empty():
			_streamed_stocks.erase(key)


func snapshot() -> Dictionary:
	var recorded := _stocks.duplicate(true)
	for key: String in _streamed_stocks:
		recorded[key] = _streamed_stocks[key].duplicate()
	return recorded


func hidden_snapshot() -> Dictionary:
	return _hidden_stocks.duplicate(true)


func restore(value: Variant, legacy := false, pre_expansion := false, pre_hydrogen := false,
		pre_ground_ports := false, pre_assortment := false, hidden: Variant = null,
		allowed_streamed_port := Callable()) -> bool:
	var cutoff := Catalog.DESTINATION_COUNT
	if legacy:
		cutoff = Catalog.PRE_TRAFFIC_DESTINATION_COUNT
	elif pre_expansion:
		cutoff = Catalog.PRE_EXPANSION_DESTINATION_COUNT
	elif pre_ground_ports:
		cutoff = Catalog.PRE_GROUND_DESTINATION_COUNT
	if not value is Dictionary:
		return false
	var restored := _initial_stock()
	var fields := GOODS
	if pre_hydrogen:
		fields = PRE_HYDROGEN_GOODS
	elif pre_assortment:
		fields = LEGACY_GOODS
	var required_ports := 0
	for port: String in restored:
		if int(port) >= cutoff:
			continue
		required_ports += 1
		var inventory: Variant = value.get(port)
		if not _restore_inventory(inventory, fields, restored[port], MAX_STOCK):
			return false
	if value.size() != required_ports and not allowed_streamed_port.is_valid():
		return false
	var streamed: Dictionary[String, Dictionary] = {}
	if value.size() > required_ports:
		for key: Variant in value:
			if not key is String or not key.is_valid_int() or key != str(int(key)):
				return false
			var port := int(key)
			if restored.has(key) and port < cutoff:
				continue
			if not Catalog.is_procedural_port(port) or not allowed_streamed_port.call(port):
				return false
			var changes := _restore_streamed_inventory(port, value[key])
			if changes.is_empty():
				return false
			streamed[key] = changes
	var contacts := _initial_hidden_stock()
	if not pre_assortment:
		if not hidden is Dictionary or hidden.size() != contacts.size():
			return false
		for port: String in contacts:
			if not _restore_inventory(hidden.get(port), CONTACTS[int(port)].goods, contacts[port], MAX_HIDDEN_STOCK):
				return false
	_stocks = restored
	_hidden_stocks = contacts
	_streamed_stocks = streamed
	return true


static func _restore_inventory(raw: Variant, fields: Array, destination: Dictionary, capacity: int) -> bool:
	if not raw is Dictionary or raw.size() != fields.size():
		return false
	for good: String in fields:
		var count: Variant = raw.get(good)
		if not _valid_stock_count(count, capacity):
			return false
		destination[good] = int(count)
	return true


static func _restore_streamed_inventory(port: int, raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty() or raw.size() > ALL_GOODS.size():
		return {}
	var local := _default_profile(port)
	var changes := {}
	for good: Variant in raw:
		if not good is String or (good not in GOODS and not (Catalog.is_dos_site(port) and good in DosTrade.EXTRA)):
			return {}
		var count: Variant = raw[good]
		if not _valid_stock_count(count, MAX_STOCK) or count == _initial_count(port, good, local):
			return {}
		changes[good] = int(count)
	return changes


static func _valid_stock_count(count: Variant, capacity: int) -> bool:
	return (count is int or count is float) and is_finite(float(count)) \
		and count >= 0 and count <= capacity and count == floorf(count)


static func _initial_stock() -> Dictionary:
	var inventories := INITIAL_STOCKS.duplicate(true)
	for port: String in inventories:
		for good: String in NEW_GOODS:
			inventories[port][good] = _initial_count(int(port), good)
	return inventories


static func _initial_count(port: int, good: String, local: Dictionary = {}) -> int:
	if local.is_empty() and Catalog.is_dos_site(port) and Catalog.is_port(port) and good in LOCAL_GOODS:
		if not _dos_baselines.has(port):
			var levels := {}
			var profile_data := _default_profile(port)
			for item: String in LOCAL_GOODS:
				levels[item] = _initial_count(port, item, profile_data)
			_dos_baselines[port] = levels
		return int(_dos_baselines[port][good])
	if good in DosTrade.EXTRA:
		var historical := DosTrade.terms(port, good, 0)
		return mini(MAX_STOCK - 1, int(historical.get("stock", 0)))
	if not NEW_GOODS.has(good):
		if not Catalog.is_procedural_port(port):
			return int(INITIAL_STOCKS.get(str(port), {}).get(good, 0))
		if not STREAMED_LEGACY_GOODS.has(good):
			return 0
	if local.is_empty():
		local = _default_profile(port)
	var supply := supply_flow(good, local)
	return 24 + supply * 3 + ((port * 11 + GOODS.find(good) * 7) % 9)


static func _default_profile(port: int) -> Dictionary:
	var system := Catalog.system_of_site(port)
	if Catalog.is_procedural_port(port):
		return profile(port, -1, 1, 0, false)
	return profile(port, 1 if system == Catalog.VELAR_SYSTEM else 0, Catalog.ports_for(system).size(), 0, false)


static func _initial_hidden_stock() -> Dictionary:
	var inventories := {}
	for port: int in CONTACTS:
		var stock := {}
		for good: String in CONTACTS[port].goods:
			stock[good] = _hidden_initial(port, good)
		inventories[str(port)] = stock
	return inventories


static func _hidden_initial(port: int, good: String) -> int:
	return 4 + (port * 3 + GOODS.find(good) * 7) % 8

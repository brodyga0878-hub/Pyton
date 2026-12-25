extends RefCounted
## Human expansion around Lave. The map reserves four exterior orbits, but
## service, trade and jurisdiction only begin when the construction ship arrives.
const C := preload("res://scripts/sector_catalog.gd")
const F := preload("res://scripts/faction_fronts.gd")
const E := preload("res://scripts/port_economy.gd")
const Network := preload("res://scripts/supply_network.gd")
const SHIFT := E.SUPPLY_INTERVAL
const HOME := [C.LAVE_SYSTEM, C.LAVE_SYSTEM + 1]
const HULL := {"ore":4, "alloys":2, "machinery":1}
const PLANT := {"machinery":2, "circuits":1}
const SUPPLY := {"rations":1}
const RECIPES := [["ore","alloys"], ["grain","medical"], ["rations","ore"], ["scrap","machinery"]]
const GRANT := 240
const BUDGET := 3000
const SUPPORT := 120
const CAPTURE := 55
const ROUNDS := 3
const COOLDOWN := 9
const BUILD_TRIP := 2
const HISTORY := 6
const FIELDS := ["begin","tick","accounts","rows","log"]
const MONEY := ["funds","spent","income"]
const FLEET := ["survey","depart","open","plant","made","first","next","round","pressure","wars","captures","side","aided","attack","defend"]
var _begin := -1
var _tick := -1
var _accounts: Array[Dictionary] = []
var _rows: Array[Dictionary] = []
var _log: Array[String] = []
var _selected := -1


static func _port(i: int) -> int:
	return C.FIRST_TERRITORY_SITE + i


static func _source(side: int) -> int:
	return C.ports_for(HOME[side])[0]


static func _name(i: int) -> String:
	return C.system(C.TERRITORY_SYSTEMS[i]).name


static func _owner(i: int, row: Dictionary) -> int:
	return posmod(i + int(row.captures), 2)


func owner(region: int) -> int:
	if _begin < 0:
		return -1
	var index := C.TERRITORY_SYSTEMS.find(region)
	if index < 0 or _rows[index].open == 0:
		return -1
	return _owner(index, _rows[index])


func upgraded(port: int) -> bool:
	return _begin >= 0 and C.is_territory_port(port) and _rows[port - C.FIRST_TERRITORY_SITE].plant > 0


func control(region: int) -> Dictionary:
	var authority := owner(region)
	if authority < 0:
		return {}
	var row := _rows[C.TERRITORY_SYSTEMS.find(region)]
	var war: bool = row.round > 0
	return {"owner":authority, "stage":"war" if war else "peace", "pressure":row.pressure,
		"challenger":1 - authority if war else -1, "round":row.round, "campaign":row.wars,
		"next_at":row.next * SHIFT, "next_event_at":row.next * SHIFT, "convoys":[]}


func _note(sim: RefCounted, i: int, message: String) -> void:
	var line := "%s · %s" % [_name(i), message]
	_log.push_front(line)
	if _log.size() > HISTORY:
		_log.pop_back()
	if sim.system_id == C.TERRITORY_SYSTEMS[i] or (_rows[i].aided == _rows[i].wars and _rows[i].wars > 0):
		sim._announce("operation_progress", line)


func _start(sim: RefCounted, tick: int) -> void:
	_begin = tick
	_tick = tick
	for system: int in HOME:
		sim.cartography.mark_discovered(system, sim.orbit_time)
		sim.supply_network.activate(system)
		_accounts.append({"funds":BUDGET, "spent":0, "income":0})
	for i in C.TERRITORY_SYSTEMS.size():
		var row := {}
		for key: String in FLEET:
			row[key] = 0
		row["survey"] = tick + 1 + 3 * i
		_rows.append(row)


# The buyer keeps separate campaign accounts. Industry is paid only for goods
# actually loaded, through the same external settlement used by a visiting pilot.
func _requisition(sim: RefCounted, side: int, goods: Dictionary, freight: int) -> bool:
	var port := _source(side)
	var bank := _accounts[side]
	var cost := freight
	if not sim.station_operational(port):
		return false
	var invoice := {}
	for good: String in goods:
		if int(sim.market.stock(port, good)) < int(goods[good]) + 3:
			return false
		invoice[good] = maxi(1, E.price(port, good, "buy", sim.market_profile(port))) * int(goods[good])
		cost += int(invoice[good])
	if bank.funds < cost:
		return false
	for good: String in goods:
		sim.market.change_stock(port, good, -int(goods[good]))
		sim.supply_network.pilot_payment(port, good, int(invoice[good]), goods[good])
	bank.funds -= cost
	bank.spent += cost
	return true


func advance(sim: RefCounted, tick: int) -> void:
	if tick <= _tick:
		return
	if _begin < 0:
		# A functioning pair of local markets starts work autonomously.
		for hub: int in HOME:
			if int(sim.supply_network._systems.get(str(hub), {}).get("rounds", 0)) < 6:
				return
		_start(sim, tick)
		return
	_tick = tick
	if (tick - _begin) % 6 == 0:
		for account in _accounts:
			var subsidy := mini(GRANT, BUDGET - int(account.funds))
			account.funds += subsidy
			account.income += subsidy
	for i in _rows.size():
		var row := _rows[i]
		var side := _owner(i, row)
		if tick < row.survey:
			continue
		if tick == row.survey:
			sim.cartography.mark_discovered(C.TERRITORY_SYSTEMS[i], sim.orbit_time)
			_note(sim, i, "Разведчики выбрали орбиту для строительства.")
			continue
		if row.depart == 0:
			if _requisition(sim, side, HULL, 60):
				row.depart = tick
				_note(sim, i, "Материалы погружены. Строительный корабль в пути.")
			continue
		if row.open == 0:
			if tick == row.depart + BUILD_TRIP:
				row.open = tick
				row.next = tick + 4
				_note(sim, i, "Открыта станция. Контроль получает «%s»." % F.faction_name(side))
			continue
		if row.plant == 0 and row.round == 0 and tick >= row.open + 2 and _requisition(sim, side, PLANT, 40):
			row.plant = tick
			_note(sim, i, "Новая линия · " + E.good_name(RECIPES[i][1]))
		if row.plant > 0 and tick > row.plant and row.round == 0:
			_produce(sim, i, row)
		if tick >= row.next:
			_war(sim, i, row, side, tick)


static func _produce(sim: RefCounted, i: int, row: Dictionary) -> void:
	var port := _port(i)
	var input: String = RECIPES[i][0]
	var output: String = RECIPES[i][1]
	if sim.market.stock(port, input) <= 3 or sim.market.stock(port, output) >= E.MAX_STOCK:
		return
	if sim.market.change_stock(port, input, -1):
		if sim.market.change_stock(port, output, 1):
			row.made += 1
		else:
			sim.market.change_stock(port, input, 1)


func _war(sim: RefCounted, i: int, row: Dictionary, side: int, tick: int) -> void:
	var enemy := 1 - side
	if row.round == 0:
		# Mobilisation is paid in advance. Poor or undersupplied factions wait.
		if not _requisition(sim, enemy, {"power_cells":1}, 35):
			row.next = tick + 3
			return
		if row.wars == 0:
			row.first = tick
		row.wars += 1
		row.round = 1
		row.pressure = 25
		row.next = tick + 1
		_note(sim, i, "Наступает «%s»." % F.faction_name(enemy))
		return
	# Attacking convoys draw from the home depots. Defenders use the
	# station's own stores, so unloading or taking supplies changes the odds.
	var attack := _requisition(sim, enemy, SUPPLY, 10)
	var defence: bool = sim.market.stock(_port(i), "rations") > 3 and sim.market.change_stock(_port(i), "rations", -1)
	if attack:
		row.attack += 1
	if defence:
		row.defend += 1
	var initiative := 5 if (int(row.wars) + i) % 2 == 1 else -5
	var change := (19 if attack else -6) - (9 if defence else 0) + initiative
	row.pressure = clampi(int(row.pressure) + change, 0, 100)
	row.round += 1
	row.next = tick + 1
	if row.round <= ROUNDS:
		return
	if row.pressure >= CAPTURE:
		row.captures += 1
		_note(sim, i, "Захват. Новая власть · %s. Таможня сменила правила." % F.faction_name(enemy))
	else:
		_note(sim, i, "Станция осталась под контролем фракции «%s»." % F.faction_name(side))
	row.round = 0
	row.pressure = 0
	row.side = 0
	row.next = tick + COOLDOWN


func _index(sim: RefCounted) -> int:
	return _selected if _selected >= 0 else maxi(0, C.TERRITORY_SYSTEMS.find(sim.system_id))


static func _key(id: String, text: String, enabled := true) -> Dictionary:
	return {"id":id, "name":text, "enabled":enabled}


static func _minutes(sim: RefCounted, tick: int) -> int:
	return maxi(0, ceili((tick * SHIFT - sim.orbit_time) / 60.0))


func status(sim: RefCounted) -> Dictionary:
	var office: bool = sim.station_services_available() and not sim.law_status().detained
	if _begin < 0:
		return {"title":"Четыре станции у Lave", "text":"Фракции начнут освоение через шесть смен работы рынков Lave и Diso. В порту можно открыть оба рынка сразу.",
			"hint":"Объявить программу можно бесплатно. Смена длится пять игровых минут.",
			"lines":["Разведка → доставка → строительство → производство → борьба за контроль."],
			"actions":[_key("charter", "Открыть", office)]}
	var i := _index(sim)
	var row := _rows[i]
	var side := _owner(i, row)
	var war: bool = row.round > 0
	var open: bool = row.open > 0
	var aid: bool = war and office and row.side == 0 and sim.credits >= SUPPORT
	var goal := _port(i) if open else _source(side)
	var buttons := [_key("territory_next", "Система %d/4  ›" % (i + 1)),
		_key("territory_route", "К станции" if open else "К складу", sim.docked != goal and sim.jump_seconds_left <= 0.0)]
	var title := "%s · %s" % [_name(i), F.faction_name(side)]
	var body := "Разведка через %d мин." % _minutes(sim, row.survey)
	var hint := "Поставки со склада «%s». Требуется 4 т руды, 2 т сплавов, 1 т станков. Неприкосновенный остаток 3 т." % C.site(goal).name
	var lines := ["Бюджеты экспедиций · Содружество %d кр.    Лига %d кр." % [_accounts[0].funds, _accounts[1].funds]]
	if open:
		body = "Перемирие. Следующая проверка сил через %d мин." % _minutes(sim, row.next)
		hint = "Стороны снабжают фронт рационами. Защитники используют запасы станции. Захват меняет власть и таможню."
		if war:
			body = "Атакует «%s» · раунд %d/3\nСила наступления · %d. Для захвата нужно %d." % [F.faction_name(1-side),row.round,row.pressure,CAPTURE]
			hint = "В порту можно оплатить один отряд за 120 кр. Он изменит силу наступления на 25 пунктов." if row.side == 0 else ("Вы поддержали оборону." if row.side == 1 else "Вы поддержали штурм.")
			buttons.append(_key("support_defence", "Защита · 120", aid))
			buttons.append(_key("support_assault", "Штурм · 120", aid))
			lines.append("До следующего раунда · %d мин.    Производство остановлено." % _minutes(sim, row.next))
		lines.append("Кампаний %d · захватов %d · запас рационов %d т" % [row.wars, row.captures, sim.market.stock(goal, "rations")])
		if row.plant > 0:
			lines.append("%s → %s · выпущено %d т" % [E.good_name(RECIPES[i][0]), E.good_name(RECIPES[i][1]), row.made])
		else:
			lines.append("Для линии нужны 2 т станков и 1 т микросхем.")
	elif row.depart > 0:
		body = "Сборка станции. До открытия %d мин." % _minutes(sim, row.depart + BUILD_TRIP)
	elif row.survey <= _tick:
		body = "Орбита выбрана. Ожидается отправка строительных материалов."
		for good: String in HULL:
			var shortfall := int(HULL[good]) + 3 - int(sim.market.stock(goal, good))
			if shortfall > 0:
				lines.append("%s · требуется ещё %d т" % [E.good_name(good), shortfall])
	for event in _log:
		if event.begins_with(_name(i) + " · "):
			lines.append(event)
			break
	return {"title":title,"text":body,"hint":hint,"lines":lines,"actions":buttons}


func act(sim: RefCounted, action: String) -> bool:
	if not status(sim).actions.any(func(button: Dictionary) -> bool: return button.id == action and button.enabled):
		return false
	if action == "charter":
		_start(sim, floori(sim.orbit_time / SHIFT))
		sim._announce("operation_progress", "Открыты рынки Lave и Diso. Разведчики готовятся к старту.")
		return true
	var i := _index(sim)
	var row := _rows[i]
	match action:
		"territory_next":
			_selected = (i + 1) % _rows.size()
		"territory_route":
			var port := _port(i) if row.open > 0 else _source(_owner(i, row))
			return sim._route_to_expedition_sponsor(port)
		"support_defence", "support_assault":
			var defend := action == "support_defence"
			row.side = 1 if defend else 2
			row.aided = row.wars
			row.pressure = clampi(int(row.pressure) + (-25 if defend else 25), 0, 100)
			sim.credits -= SUPPORT
			sim._announce("operation_progress", "Отряд отправлен в %s. Расходы %d кр." % [_name(i), SUPPORT])
		_:
			return false
	return true


func snapshot() -> Dictionary:
	if _begin < 0:
		return {}
	return {"begin":_begin,"tick":_tick,"accounts":_accounts,"rows":_rows,"log":_log}.duplicate(true)


func valid_network(network: RefCounted) -> bool:
	if _begin < 0:
		return true
	for system: int in HOME:
		if int(network._systems.get(str(system), {}).get("rounds", -1)) < _tick - _begin:
			return false
	return true


func compatible(known: Array) -> bool:
	if _begin < 0:
		return true
	if not known.has(HOME[0]) or not known.has(HOME[1]):
		return false
	for i in _rows.size():
		if _rows[i].survey <= _tick and not known.has(C.TERRITORY_SYSTEMS[i]):
			return false
	return true


func restore(value: Variant, epoch: float, _network: RefCounted, _known: Array) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	var dates := {}
	if value.size() != FIELDS.size() or not value.has_all(FIELDS) or not Network._numbers(value, dates, ["begin","tick"]) \
			or dates.begin > dates.tick or dates.tick != floori(epoch / SHIFT):
		return false
	if not value.rows is Array or value.rows.size() != C.TERRITORY_SYSTEMS.size() or not value.accounts is Array \
			or value.accounts.size() != 2 or not value.log is Array or value.log.size() > HISTORY:
		return false
	var banks: Array[Dictionary] = []
	var projects: Array[Dictionary] = []
	var logbook: Array[String] = []
	for line: Variant in value.log:
		if not line is String or line.length() > 200:
			return false
		logbook.append(line)
	for account: Variant in value.accounts:
		var record := {}
		if not account is Dictionary or account.size() != MONEY.size() or not Network._numbers(account, record, MONEY):
			return false
		if record.income > floori(float(dates.tick - dates.begin) / 6) * GRANT or record.funds > BUDGET or record.funds + record.spent != BUDGET + record.income:
			return false
		banks.append(record)
	for i in value.rows.size():
		var raw: Variant = value.rows[i]
		var row := {}
		if not raw is Dictionary or raw.size() != FLEET.size() or not Network._numbers(raw, row, FLEET):
			return false
		if row.survey != dates.begin + 1 + 3 * i or not _valid(row, dates.tick):
			return false
		projects.append(row)
	_accounts = banks
	_rows = projects
	_log = logbook
	_begin = dates.begin
	_tick = dates.tick
	return true


static func _valid(row: Dictionary, tick: int) -> bool:
	if row.depart > 0 and (row.depart <= row.survey or row.depart > tick):
		return false
	if row.open == 0:
		if row.depart > 0 and row.depart + BUILD_TRIP <= tick:
			return false
		for field: String in FLEET.slice(3):
			if row[field] != 0:
				return false
		return true
	if row.depart == 0 or row.open != row.depart + BUILD_TRIP or row.open > tick:
		return false
	if row.plant == 0 and row.made != 0:
		return false
	if row.plant > 0 and (row.plant < row.open + 2 or row.plant > tick or row.made > tick - row.plant):
		return false
	if row.next <= tick or row.next > tick + COOLDOWN or row.side > 2 or row.round > ROUNDS or row.pressure > 100:
		return false
	if row.round == 0 and (row.pressure != 0 or row.side != 0):
		return false
	if row.wars == 0:
		return row.first == 0 and row.next >= row.open + 4 and (row.next - row.open - 4) % 3 == 0 \
			and row.round + row.captures + row.attack + row.defend + row.aided == 0
	if row.first < row.open + 4 or row.first > tick or (row.first - row.open - 4) % 3 != 0 or row.aided > row.wars:
		return false
	if row.round == 1 and row.pressure != [25, 0, 50][row.side]:
		return false
	var complete: int = row.wars - int(row.round > 0)
	var rounds: int = complete * ROUNDS + maxi(0, row.round - 1)
	if row.captures > complete or row.attack > rounds or row.defend > rounds:
		return false
	if row.round > 0 and (row.next != tick + 1 or (row.side > 0) != (row.aided == row.wars)):
		return false
	var earliest: int = row.first + complete * (ROUNDS + COOLDOWN) + row.round
	return row.next >= earliest and (row.next - earliest) % 3 == 0


func valid_notice(port: int, authority: int, issued_at: float) -> bool:
	if not C.is_territory_port(port) or _begin < 0:
		return false
	var i := port - C.FIRST_TERRITORY_SITE
	var row := _rows[i]
	if row.open == 0 or issued_at < row.open * SHIFT:
		return false
	# A later capture must not transfer the old authority's claim.
	return authority == i % 2 or (row.captures > 0 and issued_at >= (row.first + ROUNDS) * SHIFT)

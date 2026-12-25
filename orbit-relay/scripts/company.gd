extends RefCounted
## A limited company with its own books. A ship flies out of the system
## where it was purchased. The fare includes the empty return jump.
const C := preload("res://scripts/sector_catalog.gd")
const DOS := preload("res://scripts/dos_outfitting.gd")
const Identity := preload("res://scripts/dos_identity.gd")
const E := preload("res://scripts/port_economy.gd")
const Net := preload("res://scripts/supply_network.gd")
const Plan := preload("res://scripts/interstellar_plan.gd")
const SLOTS := 3
const HULLS := [29, 38]
# A second-hand commercial conversion is sold only within the company.
const LOT_LIMIT := {29:6, 38:8}
const HIRE := [50, 90, 160]
const WAGE := [8, 5, 3]
const EQUITY := 500
const RESERVE := 24000
const LOAN := 2400
const TOTAL := 2520
const PAYMENT := 630
const TERM := 48
const GRACE := 6
const RESTART := 6
const LIMIT := 1000000000
const BOOK_KEYS := ["office", "opened", "tick", "cash", "funds", "draws", "expenses", "income", "issued",
	"paid", "debt", "due", "bad", "failed", "reopen", "buys", "sales", "losses", "seized", "runs", "robbed", "tonnes"]
const SHIP_KEYS := ["model", "home", "serial", "captain", "runs", "robbed", "tonnes"]
const LOT_KEYS := ["source", "destination", "start", "due", "quantity", "purchase", "sale", "cost", "wage"]
var _book := {}
var _slot := 0
var _model := 0
var _candidate := 0


static func _value(model: int) -> int:
	return int(DOS.ship(model).price) / 50


static func _name(ship: Dictionary, skill: int) -> String:
	return Identity.pilot(hash(["company", int(ship.home), int(ship.serial), skill]))


static func _wage(ship: Dictionary) -> int:
	return maxi(1, int(WAGE[int(ship.captain) - 1]) - (2 if ship.runs >= 3 else 0))


static func _now(sim: RefCounted) -> int:
	return floori(sim.orbit_time / E.SUPPLY_INTERVAL)


static func _docked(sim: RefCounted) -> bool:
	return C.is_dos_site(sim.docked) and C.is_port(sim.docked) and sim.station_services_available()


func _bank() -> int:
	return RESERVE + int(_book.paid) - int(_book.issued) * LOAN


func _note(line: String) -> void:
	_book.log.push_front(line)
	if _book.log.size() > 5:
		_book.log.pop_back()


func _active() -> bool:
	return not _book.is_empty() and _book.reopen == 0


func _selected() -> Dictionary:
	return _book.get("ships", {}).get(str(_slot), {})


func _late(tick: int) -> bool:
	return _book.debt > 0 and tick >= _book.due


func _create(sim: RefCounted) -> void:
	var tick := _now(sim)
	if _book.is_empty():
		for field: String in BOOK_KEYS:
			_book[field] = 0
		_book["ships"] = {}
		_book["log"] = []
	_book.office = sim.docked
	_book.opened = tick
	_book.tick = tick
	_book.reopen = 0
	_slot = 0
	_model = 0
	_candidate = 0
	sim.supply_network.activate(sim.system_id)
	_fund(sim)
	_note("Открыт счёт в порту «%s»." % C.site(sim.docked).name)


func _fund(sim: RefCounted) -> void:
	sim.credits -= EQUITY
	_book.funds += EQUITY
	_book.cash += EQUITY


func _pay_local(sim: RefCounted, port: int, amount: int) -> void:
	var region: Dictionary = sim.supply_network._region(port)
	region.households += amount
	region.external += amount
	_book.cash -= amount
	_book.expenses += amount


func _repay(limit: int) -> int:
	var paid := mini(limit, mini(_book.cash, _book.debt))
	_book.cash -= paid
	_book.debt -= paid
	_book.paid += paid
	if _book.debt == 0:
		_book.due = 0
	return paid


func _liquidate(sim: RefCounted, tick: int) -> void:
	# The borrower has exhausted the grace period. The bank takes the fleet
	# as collateral. Waiting cargo is impounded, its buyer gets escrow back.
	for ship: Dictionary in _book.ships.values():
		var lot: Dictionary = ship.lot
		if not lot.is_empty():
			_refund(sim, lot)
		_book.seized += 1
		var recovery := mini(_book.debt, _value(ship.model) / 3)
		_book.income += recovery
		_book.cash += recovery
		_repay(recovery)
	_book.ships.clear()
	_book.bad += _book.debt
	_book.debt = 0
	_book.due = 0
	_book.failed += 1
	_book.reopen = tick + RESTART
	var line := "Компания обанкротилась. Банк изъял флот. Новая регистрация через %d смен." % RESTART
	_note(line)
	sim._announce("operation_expired", line)


func busy(port: int) -> bool:
	if not _active():
		return false
	for ship: Dictionary in _book.ships.values():
		var lot: Dictionary = ship.lot
		if not lot.is_empty() and (lot.source == port or lot.destination == port):
			return true
	return false


func account_for(entry: Dictionary) -> void:
	if not _active():
		return
	for ship: Dictionary in _book.ships.values():
		var lot: Dictionary = ship.lot
		if not lot.is_empty() and lot.destination == entry.port:
			entry.incoming[lot.good] += int(lot.quantity)


# Only count genuinely idle berths. A manual booking uses the same market
# quotes and demand caps as dispatch during a normal supply shift.
func _offers(sim: RefCounted) -> Array:
	var offers := []
	for region: Dictionary in sim.supply_network._systems.values():
		var local_busy := {}
		for lot: Dictionary in region.routes:
			local_busy[lot.source] = true
			local_busy[lot.destination] = true
		for key: String in region.ports:
			var port := int(key)
			if not local_busy.has(port) and not sim.piracy.busy(port) and not busy(port) and sim.station_operational(port):
				var offer := Net._offer(sim.market, region, port, sim.market_profile(port))
				sim.piracy.account_for(offer)
				offers.append(offer)
	return offers


func _quote(sim: RefCounted, ship: Dictionary, offers: Array) -> Dictionary:
	var wage := _wage(ship)
	if _book.cash <= wage or _book.cash > LIMIT - 4096:
		return {}
	var home := C.system_of_site(ship.home)
	var spec := DOS.ship(ship.model)
	var rows := []
	for entry: Dictionary in offers:
		if busy(entry.port) or not sim.station_operational(entry.port):
			continue
		var system := C.system_of_site(entry.port)
		var row := entry.duplicate()
		if system == home:
			row.bids = {}
			row.targets = entry.targets.duplicate()
			for good: String in Net.GOODS:
				row.targets[good] = maxi(row.targets[good], int(entry.stock[good]) - int(LOT_LIMIT[ship.model]))
		else:
			var distance := C.jump_distance(system, home, sim.legacy_galaxy())
			if distance > Plan.MAX_RANGE or DOS.jump(ship.model, spec.drive, distance).fuel <= 0:
				continue
			row.asks = {}
		rows.append(row)
	var best := Plan.choose(rows, sim.legacy_galaxy(), 1, _book.cash - wage)
	if best.is_empty() or best[0].profit <= wage:
		return {}
	var order: Dictionary = best[0]
	order["wage"] = wage
	return order


func _dispatch(sim: RefCounted, ship: Dictionary, order: Dictionary, tick: int) -> bool:
	if order.is_empty() or not ship.lot.is_empty() or busy(order.source) or busy(order.destination):
		return false
	var network: RefCounted = sim.supply_network
	var buyer: Dictionary = network._region(order.destination)
	var amount := int(order.purchase) + int(order.wage) + int(order.cost)
	if _book.cash < amount or network.available_cash(order.destination) < order.sale or not sim.market.change_stock(order.source, order.good, -int(order.quantity)):
		return false
	network.pilot_payment(order.source, order.good, order.purchase, order.quantity)
	_book.expenses += order.purchase
	_book.cash -= order.purchase
	_pay_local(sim, order.source, order.cost + order.wage)
	buyer.ports[str(order.destination)].cash -= order.sale
	buyer.external -= order.sale
	ship.lot = {"source":order.source, "destination":order.destination, "good":order.good,
		"quantity":order.quantity, "start":tick, "due":tick + int(order.turns), "purchase":order.purchase,
		"sale":order.sale, "cost":order.cost, "wage":order.wage}
	_note("%s · %s · вылет." % [_name(ship, ship.captain), sim.piracy._label(ship.lot)])
	return true


func dispatch(sim: RefCounted, listings: Array, epoch: float) -> void:
	var tick := floori(epoch / E.SUPPLY_INTERVAL)
	if not _active() or _late(tick):
		return
	# Numbered order, independent of JSON dictionary insertion order.
	for i in SLOTS:
		var ship: Dictionary = _book.ships.get(str((i + tick) % SLOTS), {})
		if not ship.is_empty() and ship.auto and ship.lot.is_empty():
			_dispatch(sim, ship, _quote(sim, ship, listings), tick)


static func _refund(sim: RefCounted, lot: Dictionary) -> void:
	var region: Dictionary = sim.supply_network._region(lot.destination)
	region.ports[str(lot.destination)].cash += lot.sale
	region.external += lot.sale


func _arrive(sim: RefCounted, key: String, ship: Dictionary, tick: int) -> void:
	var lot: Dictionary = ship.lot
	if lot.is_empty() or tick < lot.due:
		return
	# A berth that was full on arrival does not roll a second ambush.
	var outcome := str(sim.piracy._raid(lot, tick * E.SUPPLY_INTERVAL)) if tick == lot.due else "safe"
	var who := _name(ship, ship.captain)
	if outcome == "safe":
		if not sim.station_operational(lot.destination) or sim.market.stock(lot.destination, lot.good) + int(lot.quantity) > E.MAX_STOCK \
				or _book.cash > LIMIT - int(lot.sale) or not sim.market.change_stock(lot.destination, lot.good, lot.quantity):
			return
		_book.cash += lot.sale
		_book.income += lot.sale
		_book.runs += 1
		_book.tonnes += lot.quantity
		ship.runs += 1
		ship.tonnes += lot.quantity
		var profit := int(lot.sale) - int(lot.purchase) - int(lot.cost) - int(lot.wage)
		_note("%s · доставлено %d т · прибыль %d кр." % [who, lot.quantity, profit])
	else:
		_refund(sim, lot)
		if outcome == "robbed":
			_book.robbed += 1
			ship.robbed += 1
			var port := int(sim.piracy._fence(lot, sim.legacy_galaxy()))
			sim.piracy._store(port, lot.good, lot.quantity)
			_note("%s · ограбление. На базу «%s» ушло %d т." % [who, C.site(port).name, lot.quantity])
		else:
			_book.losses += 1
			_book.ships.erase(key)
			_note("Погибли %s, %s и груз." % [who, DOS.ship(ship.model).name])
		sim._announce("operation_expired", _book.log.front())
	ship.lot = {}


func advance(sim: RefCounted, tick: int) -> void:
	if not _active() or tick <= _book.tick:
		return
	_book.tick = tick
	for i in SLOTS:
		var key := str(i)
		if _book.ships.has(key):
			_arrive(sim, key, _book.ships[key], tick)
	if not _late(tick):
		return
	var due := int(_book.due)
	_repay(TOTAL)
	if _book.debt == 0:
		_note("Банк закрыл кредит со счёта компании.")
		sim._announce("operation_paid", _book.log.front())
	elif tick >= due + GRACE:
		_liquidate(sim, tick)
	elif tick == due:
		_note("Просрочка · долг %d кр. На спасение флота осталось %d смен." % [_book.debt, GRACE])
		sim._announce("operation_expired", _book.log.front())


static func _button(id: String, label: String, enabled := true) -> Dictionary:
	return {"id":id, "name":label, "enabled":enabled}


func status(sim: RefCounted) -> Dictionary:
	var tick := _now(sim)
	var docked := _docked(sim)
	var page := {"title":"Торговая компания", "text":"Учредите компанию в порту DOS. Начальный капитал 500 кр. перейдёт с личного счёта на счёт фирмы.",
		"hint":"Купите грузовик и наймите капитана на странице «Мой флот». Рынки подключаются через «Предприятия».",
		"lines":[], "actions":[]}
	if not _active():
		var ready: bool = _book.is_empty() or tick >= _book.reopen
		if not _book.is_empty():
			page.title = "Банкротство · флот изъят"
			page.text = "Счёт закрыт. Пилот сохраняет личный корабль и свои деньги. " + ("Можно зарегистрировать компанию заново." if ready else "До новой регистрации осталось смен · %d." % (_book.reopen - tick))
			page.lines.append("Списано за всё время · %d кр.   Банкротств · %d" % [_book.bad, _book.failed])
		page.actions.append(_button("co_open" if _book.is_empty() else "co_restart", "Открыть · 500", docked and sim.credits >= EQUITY and ready))
		return page
	var b := _book
	page.title = "Компания · " + str(C.site(b.office).name)
	page.text = "На счёте %d кр. · кораблей %d/%d · долг %d кр." % [b.cash, b.ships.size(), SLOTS, b.debt]
	if b.debt == 0:
		page.lines.append("Кредит 2 400 кр. · вернуть 2 520 кр. за 48 смен. Резерв банка %d кр." % _bank())
	else:
		page.lines.append("Просрочка · до изъятия флота осталось смен %d" % (b.due + GRACE - tick) if _late(tick) else "До списания долга осталось смен · %d" % (b.due - tick))
	page.lines.append("Доставок %d · тоннаж %d т · ограблений %d · потеряно судов %d" % [b.runs, b.tonnes, b.robbed, b.losses])
	page.lines.append("Внесено %d кр. · выведено %d кр. · денежный результат %d кр." % [b.funds, b.draws, b.income - b.expenses])
	page.lines.append(b.log.front())
	page.hint = "Банк спишет долг в срок. Ещё 6 смен даётся на погашение просрочки. Затем банк изымет флот. Вывод доступен после погашения."
	if not docked:
		page.hint = "Для банковских операций войдите в порт DOS."
	if b.debt > 0:
		var repayment := mini(PAYMENT, mini(b.debt, b.cash))
		page.actions.append(_button("co_repay", "Внести %d" % repayment, docked and repayment > 0))
	else:
		page.actions.append(_button("co_loan", "Кредит 2400", docked and _bank() >= LOAN and b.cash <= LIMIT - LOAN))
	page.actions.append(_button("co_fund", "Вложить 500", docked and sim.credits >= EQUITY and b.cash <= LIMIT - EQUITY))
	var take := mini(EQUITY, b.cash)
	page.actions.append(_button("co_withdraw", "Снять %d" % take, docked and take > 0 and b.debt == 0 and sim.credits <= LIMIT - take))
	return page


func fleet_status(sim: RefCounted) -> Dictionary:
	if not _active():
		return {"title":"Мой торговый флот", "text":"Для покупки кораблей нужен расчётный счёт.",
			"hint":"Откройте страницу «Компания».", "lines":[], "actions":[]}
	var tick := _now(sim)
	var docked := _docked(sim)
	var enabled := docked and not _late(tick)
	var ship := _selected()
	var model: int = HULLS[_model] if ship.is_empty() else ship.model
	var value := _value(model)
	var page := {"title":"Борт %d/%d · %s" % [_slot + 1, SLOTS, DOS.ship(model).name], "text":"", "hint":"",
		"lines":["Счёт фирмы · %d кр.    Партия до %d т" % [_book.cash, LOT_LIMIT[model]]],
		"actions":[_button("co_slot", "Борт %d/%d  ›" % [_slot + 1, SLOTS])]}
	if ship.is_empty():
		page.text = "Свободный борт · подержанный грузовик за %d кр." % value
		page.hint = "Корабль возит товары из системы покупки. Нужен ещё хотя бы один подключённый рынок поблизости."
		page.actions.append(_button("co_model", "Модель  ›"))
		page.actions.append(_button("co_buy", "Купить %d" % value, enabled and _book.cash >= value))
	elif ship.captain == 0:
		var hire := int(HIRE[_candidate])
		page.text = "Кандидат · %s\nНаём %d кр. · оплата за рейс %d кр." % [_name(ship, _candidate + 1), hire, WAGE[_candidate]]
		page.hint = "Выберите одного из трёх капитанов. После трёх доставок рейсы обходятся дешевле."
		page.actions.append(_button("co_candidate", "Кандидат  ›"))
		page.actions.append(_button("co_hire", "Нанять %d" % hire, enabled and _book.cash >= hire))
	else:
		page.text = "%s · рейсов %d · доставлено %d т · ограблений %d" % [_name(ship, ship.captain), ship.runs, ship.tonnes, ship.robbed]
		page.lines.append("Порт приписки · %s    За рейс · %d кр." % [C.site(ship.home).name, _wage(ship)])
		var lot: Dictionary = ship.lot
		if lot.is_empty():
			var offer := _quote(sim, ship, _offers(sim))
			if not offer.is_empty():
				page.lines.append("Предложение · " + sim.piracy._label(offer))
				page.hint = "Затраты %d кр. · прибыль при доставке %d кр. · смен в пути %d." % [offer.purchase + offer.cost + offer.wage, offer.profit - offer.wage, offer.turns]
			else:
				page.hint = "Нет выгодных рейсов. Проверьте баланс и рынки. Режим «Авто» ищет заказ каждую смену."
			page.actions.append(_button("co_send", "Отправить", not offer.is_empty() and not _late(tick)))
		else:
			page.lines.append("В пути · " + sim.piracy._label(lot))
			page.hint = "До прибытия осталось смен · %d. В резерве покупателя %d кр." % [lot.due - tick, lot.sale] if lot.due > tick else "Корабль ждёт места на складе или на счёте."
		page.actions.append(_button("co_auto", "Отключить" if ship.auto else "Авто", ship.auto or not _late(tick)))
	if not ship.is_empty() and ship.lot.is_empty():
		var price := value / 2
		var region: Dictionary = sim.supply_network._region(ship.home)
		var enough := not region.is_empty() and int(region.households) >= price
		page.actions.append(_button("co_sell", "Продать %d" % price, docked and enough and _book.cash <= LIMIT - price))
	if _late(tick):
		page.hint = "Просрочка. Пополните счёт или продайте свободное судно, затем погасите долг."
	elif not docked and (ship.is_empty() or ship.captain == 0):
		page.hint = "Войдите в порт DOS для приобретения корабля и найма."
	page.lines.append(_book.log.front())
	return page


func act(sim: RefCounted, action: String) -> bool:
	var bank := action in ["co_open","co_restart","co_fund","co_withdraw","co_loan","co_repay"]
	var page := status(sim) if bank else fleet_status(sim)
	if not page.actions.any(func(option: Dictionary) -> bool: return option.id == action and option.enabled):
		return false
	var tick := _now(sim)
	var ship := _selected()
	var note := ""
	match action:
		"co_open", "co_restart":
			_create(sim)
			note = _book.log.front()
		"co_fund":
			_fund(sim)
			note = "На счёт фирмы внесено 500 кр."
		"co_withdraw":
			var amount := mini(_book.cash, EQUITY)
			_book.draws += amount
			_book.cash -= amount
			sim.credits += amount
			note = "Личный счёт пополнен на %d кр." % amount
		"co_loan":
			_book.issued += 1
			_book.cash += LOAN
			_book.debt = TOTAL
			_book.due = tick + TERM
			note = "Кредит выдан. Срок погашения · 48 смен по 5 минут."
		"co_repay":
			note = "В банк перечислено %d кр." % _repay(PAYMENT)
		"co_slot":
			_slot = (_slot + 1) % SLOTS
			_candidate = 0
			return true
		"co_model":
			_model = (_model + 1) % HULLS.size()
			return true
		"co_candidate":
			_candidate = (_candidate + 1) % HIRE.size()
			return true
		"co_buy":
			var model := int(HULLS[_model])
			sim.supply_network.activate(sim.system_id)
			_pay_local(sim, sim.docked, _value(model))
			_book.buys += 1
			_book.ships[str(_slot)] = {"home":sim.docked,"model":model,"serial":_book.buys,"captain":0,
				"auto":false,"runs":0,"robbed":0,"tonnes":0,"lot":{}}
			_candidate = 0
			note = "%s приобретён. Наймите капитана." % DOS.ship(model).name
		"co_hire":
			ship.captain = _candidate + 1
			_pay_local(sim, ship.home, HIRE[_candidate])
			note = "Капитан %s принят на службу." % _name(ship, ship.captain)
		"co_sell":
			var amount := _value(ship.model) / 2
			var region: Dictionary = sim.supply_network._region(ship.home)
			region.households -= amount
			region.external -= amount
			_book.income += amount
			_book.cash += amount
			_book.ships.erase(str(_slot))
			_book.sales += 1
			note = "Судно продано за %d кр. Экипаж распущен." % amount
		"co_send":
			if not _dispatch(sim, ship, _quote(sim, ship, _offers(sim)), tick):
				return false
			note = _book.log.front()
		"co_auto":
			ship.auto = not ship.auto
			note = "Капитан будет искать выгодные рейсы." if ship.auto else "Поиск новых рейсов отключён."
		_:
			return false
	if not action in ["co_open", "co_restart", "co_send"]:
		_note(note)
	sim._announce("operation_progress", note)
	return true


func snapshot() -> Dictionary:
	return _book.duplicate(true)


static func _port(id: int, network: RefCounted, known: Array) -> bool:
	return C.is_dos_site(id) and C.is_port(id) and C.system_of_site(id) in known \
		and not network._region(id).is_empty() and network._region(id).ports.has(str(id))


static func _decode_lot(source: Dictionary, ship: Dictionary, opened: int, tick: int, network: RefCounted, known: Array, legacy: bool) -> Dictionary:
	var lot := {}
	if source.size() != LOT_KEYS.size() + 1 or source.get("good") not in Net.GOODS or not Net._numbers(source, lot, LOT_KEYS):
		return {}
	if not _port(lot.source, network, known) or not _port(lot.destination, network, known) \
			or C.system_of_site(lot.source) != C.system_of_site(ship.home) or lot.start < opened or lot.start > tick:
		return {}
	var lane := Plan.route(lot.source, lot.destination, legacy, 0, 0, 0, 0)
	if lane.is_empty() or lot.due != lot.start + lane.turns or lot.cost < lane.cost or lot.cost > lane.cost + 256 \
			or not lot.quantity in range(1, LOT_LIMIT[ship.model] + 1) or lot.wage != _wage(ship) or lot.purchase < 1 \
			or lot.sale <= lot.purchase + lot.cost + lot.wage or lot.sale > lot.quantity * 256:
		return {}
	lot["good"] = source.good
	return lot


func restore(value: Variant, epoch: float, network: RefCounted, known: Array, legacy := false) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		_book = {}
		return true
	var b := {}
	if value.size() != BOOK_KEYS.size() + 2 or not Net._numbers(value, b, BOOK_KEYS) \
			or not value.get("ships") is Dictionary or value.ships.size() > SLOTS or not value.get("log") is Array \
			or value.log.is_empty() or value.log.size() > 5 or not _port(b.office, network, known):
		return false
	var tick := floori(epoch / E.SUPPLY_INTERVAL)
	if b.opened > b.tick or b.tick > tick or b.cash > LIMIT or b.funds < (b.failed + 1 - int(b.reopen > 0)) * EQUITY or int(b.funds) % EQUITY != 0:
		return false
	if b.cash != b.funds + b.issued * LOAN + b.income - b.expenses - b.draws - b.paid \
			or b.issued * TOTAL != b.paid + b.debt + b.bad or b.issued * LOAN > b.paid + RESERVE \
			or b.bad > b.failed * TOTAL or b.failed > b.issued or b.debt > TOTAL or (b.debt > 0) != (b.due > 0):
		return false
	if b.debt > 0 and (b.due < b.opened + TERM or b.due > tick + TERM or b.due + GRACE <= tick):
		return false
	if b.reopen > 0 and (b.debt != 0 or b.failed == 0 or b.cash != 0 or not value.ships.is_empty() or b.reopen != b.tick + RESTART):
		return false
	if b.buys != b.sales + b.losses + b.seized + value.ships.size() or b.tonnes < b.runs or b.tonnes > b.runs * Plan.MAX_LOT \
			or b.runs + b.losses + b.robbed > tick * SLOTS / 2 or b.expenses < b.buys * _value(HULLS[0]):
		return false
	b["log"] = []
	for line: Variant in value.log:
		if not line is String or line.is_empty() or line.length() > 320:
			return false
		b.log.append(line)
	var serials := {}
	var active := {}
	var booked := 0
	var runs := 0
	var robbed := 0
	var tonnes := 0
	b["ships"] = {}
	for key: Variant in value.ships:
		if not key is String or not key in ["0","1","2"]:
			return false
		var raw: Variant = value.ships[key]
		var ship := {}
		if not raw is Dictionary or raw.size() != SHIP_KEYS.size() + 2 or not Net._numbers(raw, ship, SHIP_KEYS) \
				or not raw.get("lot") is Dictionary or not raw.get("auto") is bool or not ship.model in HULLS \
				or not _port(ship.home, network, known) or ship.serial == 0 or ship.serial > b.buys or serials.has(ship.serial):
			return false
		serials[ship.serial] = true
		if ship.captain > HIRE.size() or (ship.captain == 0 and (raw.auto or not raw.lot.is_empty() or ship.runs + ship.robbed > 0)) \
				or ship.tonnes < ship.runs or ship.tonnes > ship.runs * LOT_LIMIT[ship.model] or (ship.runs + ship.robbed) * 2 > tick - b.opened:
			return false
		runs += int(ship.runs)
		robbed += int(ship.robbed)
		tonnes += int(ship.tonnes)
		ship["auto"] = raw.auto
		ship["lot"] = {}
		if not raw.lot.is_empty():
			var lot := _decode_lot(raw.lot, ship, b.opened, tick, network, known, legacy)
			if lot.is_empty() or active.has(lot.source) or active.has(lot.destination):
				return false
			ship.lot = lot
			active[lot.source] = true
			active[lot.destination] = true
			booked += int(lot.purchase) + int(lot.cost) + int(lot.wage)
		b.ships[key] = ship
	if runs > b.runs or robbed > b.robbed or tonnes > b.tonnes or b.expenses < booked + b.buys * _value(HULLS[0]):
		return false
	_book = b
	return true

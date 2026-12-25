extends RefCounted
## Bilateral agreements with the two human authorities. These ships carry
## goods between live markets under a barter treaty, outside the cash-based
## civilian network. A cargo is always in exactly one place.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Fronts := preload("res://scripts/faction_fronts.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const HUB := Catalog.FIRST_THARGOID_SITE
const HUMAN := [1, 11]
const FENCES := [949736, 906896]
const EXPORT := ["protein", "luxuries"]
const RETURN := ["cultures", "sterile_kits"]
const COST := 120
const TERM := 12
const INTERVAL := 6
const LOAD := 3
const CROSSING := 4
const REFIT := 5
const CEASEFIRE := 6
const WAR := 4
const TREATY_AT := 10
const WAR_AT := -20
const MIN_RESERVE := 6
const HISTORY := 8

var _clock := 0
var _origin := 0
var _seen := 0
var _established := 0
var _history: Array[String] = []
var _rows := [_initial(0), _initial(1)]
var first_partner := -1


static func _initial(id: int) -> Dictionary:
	return {"score": 25 if id == 0 else -5, "sent": 0, "delivered": 0, "lost": 0, "robbed": 0,
		"due": 0, "refit": 0, "guard": 0, "talks": 0, "cooldown": 0,
		"wars": 0, "war": 0, "ceasefire": 0, "blockade": 0, "wins": 0, "pressure": 0}


func begin(epoch: float, civ: RefCounted) -> void:
	_established = civ.levels.size() - civ.levels.count(0)
	_origin = floori(epoch / Economy.SUPPLY_INTERVAL)
	_clock = _origin


func talks(id: int) -> int:
	return _rows[id].talks if id in [0, 1] else 0


func _note(id: int, text: String) -> void:
	_history.push_front("Смена %d · %s · %s" % [_clock,
		"Содружество" if id == 0 else "Лига", text])
	if _history.size() > HISTORY:
		_history.pop_back()


static func _adjust(row: Dictionary, points: int) -> void:
	row.score = clampi(int(row.score) + points, -100, 100)


static func _shipment(id: int, serial: int) -> Dictionary:
	var outward := serial % 2 == 1
	return {"from": HUMAN[id] if outward else HUB, "to": HUB if outward else HUMAN[id],
		"good": EXPORT[id] if outward else RETURN[id]}


func _send(sim: RefCounted, id: int, row: Dictionary) -> void:
	var lot := _shipment(id, row.sent + 1)
	if sim.market.stock(lot.from, lot.good) < LOAD + MIN_RESERVE or sim.market.stock(lot.to, lot.good) + LOAD > Economy.MAX_STOCK:
		return
	if sim.market.change_stock(lot.from, lot.good, -LOAD):
		row.sent += 1
		row.due = CROSSING


static func _roll(id: int, serial: int, tick: int) -> int:
	var token := "hive/%d/%d/%d" % [id, serial, tick]
	return token.sha256_text().left(6).hex_to_int() % 10000


func _receive(sim: RefCounted, id: int, row: Dictionary) -> void:
	if row.due == 0:
		return
	var lot := _shipment(id, row.sent)
	if row.due > 0:
		row.due -= 1
		if row.due > 0:
			return
		# A convoy rolls only on arrival. It then waits safely for warehouse
		# space, even if a save was made with a full destination.
		var roll := _roll(id, row.sent, _clock)
		var protection: bool = row.guard > 0 or sim.piracy.guards.has(str(FENCES[id])) or sim.hive_council.protecting(id, _clock)
		var risk := (2400 if row.war > 0 else 1400) / (5 if protection else 1)
		if roll < risk:
			if roll < risk / 4:
				row.lost += 1
				row.refit = REFIT
				_adjust(row, -8)
				_note(id, "Транспорт погиб с грузом. Замена через 5 смен.")
			else:
				row.robbed += 1
				sim.piracy.store_treaty_loot(FENCES[id], lot.good, LOAD)
				_adjust(row, -4)
				_note(id, "Пираты увезли груз в %s · %s ×3" % [Catalog.system(FENCES[id]).name, Economy.good_name(lot.good)])
			return
		row.due = -1
	if sim.market.stock(lot.to, lot.good) + LOAD > Economy.MAX_STOCK or not sim.market.change_stock(lot.to, lot.good, LOAD):
		return
	row.due = 0
	row.delivered += 1
	sim.hive_council.receive(sim, id, row.sent)
	_adjust(row, 3)
	_note(id, "Доставка · %s ×3 → %s" % [Economy.good_name(lot.good), Catalog.site(lot.to).name])


func council_relief(sim: RefCounted, id: int, embassy: bool) -> void:
	var row: Dictionary = _rows[id]
	var before := _phase(row)
	_adjust(row, 15)
	if row.war > 0:
		_settlement(id, row, true)
	elif row.blockade > 0:
		row.blockade = 0
	_note(id, ("Консульство" if embassy else "Помощь экипажа") + " · отношения %+d" % row.score)
	_publish_change(sim, id, before)


func _settlement(id: int, row: Dictionary, peace: bool) -> void:
	row.war = 0
	row.ceasefire = CEASEFIRE
	row.blockade = 0
	if not peace and row.pressure > 0:
		row.wins += 1
		row.blockade = CEASEFIRE
		_note(id, "Станция в %s под блокадой. Снабжение замедлено." % _border(id))
	else:
		_note(id, "Достигнуто перемирие на 6 смен." if peace else "Улей удержал %s. Перемирие на 6 смен." % _border(id))
	row.score = maxi(row.score, TREATY_AT if peace else 0)
	row.pressure = 0


static func _border(id: int) -> String:
	return Catalog.system(Catalog.THARGOID_SYSTEMS[id]).name


func local_traffic(port: int) -> Array[Dictionary]:
	var list: Array[Dictionary] = []
	for id in 2:
		var row: Dictionary = _rows[id]
		var side := "Содружество" if id == 0 else "Лига"
		if port == HUB + id and contested(port):
			list.append({"id": "picket-%d-%d" % [id, row.wars], "faction": id,
				"name": side + " · дозор", "role": "patrol", "motion": "patrol"})
		if port != HUB or row.due not in [-1, 1, CROSSING]:
			continue
		var lot := _shipment(id, row.sent)
		if (lot.from == port) != (row.due == CROSSING):
			continue
		var movement := "departure" if row.due == CROSSING else ("arrival" if row.due == 1 else "hold")
		list.append({"id": "barter-%d-%d" % [id, row.sent], "faction": id, "role": "trader",
			"motion": movement, "name": side + " · " + Economy.good_name(lot.good) + " ×3"})
	return list


func border_notice(port: int) -> String:
	var id := port - HUB
	return _phase(_rows[id]) if contested(port) else ""


func _publish_change(sim: RefCounted, id: int, before: String) -> void:
	var row: Dictionary = _rows[id]
	var phase := _phase(row)
	if phase == before:
		return
	var title := ""
	var story := ""
	var faction := Fronts.faction_name(id)
	match phase:
		"Война":
			title = "hive_conflict"
			story = "Спор за систему %s перерос в войну. Фракция «%s» приостановила отправки. Посредники могут начать переговоры в доках ульев."
		"Блокада":
			title = "hive_blockade"
			story = "В системе %s действует блокада. Фракция «%s» ограничила снабжение. Гражданская стыковка разрешена."
		"Перемирие":
			title = "hive_armistice"
			story = "Объявлено перемирие в системе %s. Фракция «%s» и таргоиды прекратили боевые действия. Поставки возобновятся после переговоров."
		"Торговля":
			title = "hive_trade"
			story = "Открыт обмен с ульем в системе %s. Фракция «%s» отправляет грузы по три единицы. Время в пути составляет четыре смены."
		_:
			return
	var territory := 0 if title == "hive_trade" else id
	var key := "hive-%d-%d-%s" % [id, _clock, title.trim_prefix("hive_").replace("_", "-")]
	# Local issues do not announce undiscovered colonies to the whole galaxy.
	sim.news.record(key, title, Catalog.THARGOID_SYSTEMS[territory], sim.orbit_time, story % [_border(territory), faction])


func contested(port: int) -> bool:
	var id := port - HUB
	return id in [0, 1] and (_rows[id].war > 0 or _rows[id].blockade > 0)


func _politics(sim: RefCounted, id: int, row: Dictionary, new_sites: int) -> void:
	if new_sites > 0:
		# League exploration claims overlap the outer settlements. The other
		# authority depends on hive trade and is less sensitive to expansion.
		_adjust(row, -(12 if id == 1 else 2) * new_sites)
		_note(id, "Спор за новые орбиты · %d" % row.score if id == 1 else "Расширение ульев · %d" % row.score)
	if row.war > 0:
		var human := 6 + int(sim.factions.owner(Catalog.LUNAR_OUTPOST_SYSTEM) == id)
		var hive: int = 2 + sim.thargoids.fleet / 4 + int(row.guard > 0)
		# A flight of drones can hold an approach, but it does not end a
		# war immediately the way an accepted humanitarian mission does.
		if sim.hive_council.protecting(id, _clock):
			hive += 4
		row.pressure += human - hive
		row.war -= 1
		if row.war == 0:
			_settlement(id, row, false)
		return
	if row.ceasefire > 0:
		row.ceasefire -= 1
		row.blockade = maxi(0, int(row.blockade) - 1)
		if row.ceasefire == 0:
			_note(id, "Перемирие завершено. Возобновлены переговоры.")
		return
	if row.score <= WAR_AT:
		row.wars += 1
		row.war = WAR
		_note(id, "Война за %s. Договор приостановлен." % _border(id))
	elif row.score < TREATY_AT:
		_adjust(row, 2)
		if row.score >= TREATY_AT:
			_note(id, "Заключено торговое соглашение.")


func advance(sim: RefCounted, epoch: float) -> void:
	var tick := floori(epoch / Economy.SUPPLY_INTERVAL)
	if tick <= _clock:
		return
	_clock = tick
	var open: bool = sim.thargoids.level(HUB) >= 2
	var sites: int = sim.thargoids.levels.size() - sim.thargoids.levels.count(0)
	var prior := _seen
	if open:
		_seen = sites
	for id in 2:
		var row: Dictionary = _rows[id]
		var before := "До верфи" if prior == 0 else _phase(row)
		row.cooldown = maxi(0, int(row.cooldown) - 1)
		row.refit = maxi(0, int(row.refit) - 1)
		if open:
			if prior == 0:
				_note(id, "Верфь Miackce установила связь.")
			_politics(sim, id, row, sites - maxi(maxi(prior, _established), 1))
			_receive(sim, id, row)
			if row.score >= TREATY_AT and not row.war and not row.ceasefire and not row.refit and not row.due:
				_send(sim, id, row)
		row.guard = maxi(0, int(row.guard) - 1)
		if open:
			_publish_change(sim, id, before)


static func _at_embassy(sim: RefCounted) -> bool:
	return Catalog.is_thargoid_port(sim.docked) and sim.station_services_available() and sim.thargoids.trust > 0


func act(sim: RefCounted, action: String, id: int) -> bool:
	if id not in [0, 1] or not _at_embassy(sim):
		return false
	var row: Dictionary = _rows[id]
	if action == "talk" and row.cooldown == 0 and (row.score < 100 or first_partner == -1) and sim.mining.remove_cargo("crystal", 1):
		var before := _phase(row)
		if first_partner < 0:
			first_partner = id
		row.talks += 1
		row.cooldown = INTERVAL
		_adjust(row, 45)
		if row.war > 0:
			_settlement(id, row, true)
		elif row.blockade > 0:
			row.blockade = 0
			_note(id, "Блокада снята по соглашению сторон.")
		_publish_change(sim, id, before)
		_note(id, "Посредничество пилота · отношения %+d" % row.score)
		sim._announce("hive_talk", "Переговоры · %s · отношения %+d. Потрачен 1 кристалл." % [Fronts.faction_name(id), row.score])
		return true
	if action == "guard" and row.guard == 0 and sim.credits >= COST:
		sim.credits -= COST
		row.guard = TERM
		_note(id, "Нанят эскорт на 12 смен.")
		sim._announce("hive_guard", "Эскорт на 12 смен · −%d кр." % COST)
		return true
	return false


func _phase(row: Dictionary) -> String:
	if row.war > 0:
		return "Война"
	if row.blockade > 0:
		return "Блокада"
	if row.ceasefire > 0:
		return "Перемирие"
	if not _seen:
		return "До верфи"
	return "Торговля" if row.score >= TREATY_AT else "Переговоры"


func _detail(id: int, row: Dictionary) -> String:
	if row.war > 0:
		return "Бои за %s · осталось смен %d. Переговоры остановят войну." % [_border(id), row.war]
	if row.blockade > 0:
		return "%s · до снятия блокады %d смен. Переговоры снимут блокаду." % [_border(id), row.blockade]
	if row.ceasefire > 0:
		return "Перемирие · осталось смен %d" % row.ceasefire
	if row.refit > 0:
		return "Потерян транспорт. До замены смен · %d" % row.refit
	if row.due != 0:
		var lot := _shipment(id, row.sent)
		var eta := "смен · %d" % row.due if row.due > 0 else "склад полон"
		return "%s ×3 → %s · %s" % [Economy.good_name(lot.good), Catalog.site(lot.to).name, eta]
	if not _seen:
		return "Первые рейсы после открытия верфи Miackce."
	return "Договор при +10. Война при −20." if row.score < TREATY_AT else "Ожидаем товар или место на складе."


func status(sim: RefCounted) -> Dictionary:
	var rows := []
	var ready := _at_embassy(sim)
	for id in 2:
		var row: Dictionary = _rows[id]
		var crystal: bool = sim.mining.cargo_amount("crystal") > 0
		var hint := "Эскорт на 12 смен снижает риск в 5 раз."
		if not ready:
			hint = "Нужны док улья и доверие от 1 за поставку."
		elif row.cooldown:
			hint = "До повторных переговоров смен · %d." % row.cooldown
		elif row.score == 100 and first_partner >= 0:
			hint = "Достигнуто полное согласие."
		elif not crystal:
			hint = "Для переговоров купите или добудьте кристалл."
		elif row.score == 100:
			hint = "Выберите первого посла за 1 кристалл."
		else:
			hint = "Переговоры +45. Эскорт на 12 смен снижает риск в 5 раз."
		if row.guard:
			hint += " Охрана · %d смен." % row.guard
		rows.append({"id": id, "name": Fronts.faction_name(id), "score": row.score, "phase": _phase(row),
			"corridor": "%s — Miackce" % Catalog.site(HUMAN[id]).name,
			"detail": _detail(id, row), "sent": row.sent, "delivered": row.delivered, "lost": row.lost, "robbed": row.robbed,
			"wars": row.wars, "wins": row.wins, "cargo": LOAD if row.due != 0 else 0, "guarded": row.guard, "hint": hint,
			"can_talk": ready and crystal and row.cooldown == 0 and (row.score < 100 or first_partner == -1),
			"can_guard": ready and sim.credits >= COST and row.guard == 0,
			"talk_label": "Переговоры · 1 крис.", "guard_label": "Охрана · 120 кр."})
	return {"rows": rows, "history": _history.duplicate(), "credits": sim.credits,
		"next_in": Economy.SUPPLY_INTERVAL - fposmod(sim.orbit_time, Economy.SUPPLY_INTERVAL)}


func valid_exchange(changes: Dictionary) -> bool:
	# Each good moves in one direction. Transactions of the same kind
	# are eight or more shifts apart, enough to clear the last offset.
	for good: Variant in changes:
		var inbound: bool = good in EXPORT
		if not inbound and good not in RETURN:
			return false
		var id := EXPORT.find(good) if inbound else RETURN.find(good)
		var row: Dictionary = _rows[id]
		if (inbound and not row.delivered) or (not inbound and row.sent < 2):
			return false
		var base := Economy._initial_count(HUB, good)
		if not _int(changes[good], base + 1 if inbound else base - LOAD, base + LOAD if inbound else base - 1):
			return false
	return true


func snapshot() -> Dictionary:
	return {"origin": _origin, "clock": _clock, "established": _established, "seen": _seen, "first": first_partner,
		"rows": _rows.duplicate(true), "history": _history.duplicate()}


static func _int(n: Variant, low: int, high: int) -> bool:
	return (n is int or n is float) and is_finite(float(n)) and n >= low and n <= high and float(n) == floorf(n)


func restore(data: Variant, epoch: float, civ: RefCounted) -> bool:
	if not data is Dictionary or data.size() != 7 or not _int(data.get("clock"), 0, floori(epoch / Economy.SUPPLY_INTERVAL)) \
			or not _int(data.get("origin"), 0, data.clock) or not _int(data.get("first"), -1, 1) \
			or not _int(data.get("established"), 0, civ.levels.size() - civ.levels.count(0)) \
			or not _int(data.get("seen"), 0, civ.levels.size() - civ.levels.count(0)) \
			or not data.get("history") is Array or data.history.size() > HISTORY or not data.get("rows") is Array or data.rows.size() != 2:
		return false
	_origin = int(data.origin)
	_clock = int(data.clock)
	_seen = int(data.seen)
	_established = int(data.established)
	first_partner = int(data.first)
	if _seen and (civ.level(HUB) < 2 or _seen < 2):
		return false
	for text: Variant in data.history:
		if not text is String or text.length() > 160:
			return false
		_history.append(text)
	var shifts := _clock - _origin
	for id in 2:
		var raw: Variant = data.rows[id]
		var row: Dictionary = _rows[id]
		if not raw is Dictionary or raw.size() != row.size():
			return false
		var limits := {"score": 100, "due": CROSSING, "guard": TERM, "cooldown": INTERVAL, "refit": REFIT,
			"war": WAR, "ceasefire": CEASEFIRE, "blockade": CEASEFIRE, "pressure": 32, "talks": 1 + shifts / INTERVAL}
		for key: String in row:
			var low := -100 if key == "score" else (-32 if key == "pressure" else (-1 if key == "due" else 0))
			if not _int(raw.get(key), low, limits.get(key, shifts)):
				return false
			row[key] = int(raw[key])
		if row.sent != row.delivered + row.robbed + row.lost + int(row.due != 0) or row.sent > 1 + shifts / CROSSING \
				or (row.refit and (row.lost == 0 or row.due)) or (row.cooldown and not row.talks) \
				or row.wins > row.wars or (row.war and (row.wars == 0 or row.ceasefire)) or (not row.war and row.pressure != 0) \
				or row.blockade > row.ceasefire or (row.blockade and row.wins == 0) or (row.ceasefire and not row.wars) \
				or (not _seen and (row.sent or row.wars)) or (not civ.trust and (row.talks or row.guard)):
			return false
	return (first_partner == -1 and talks(0) + talks(1) == 0) or (first_partner >= 0 and talks(first_partner) > 0)

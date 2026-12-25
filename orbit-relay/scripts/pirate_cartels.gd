extends RefCounted
## Three competing networks, each with a home in both clusters of havens.
## Bases stay in place. Control changes which raider honours a pilot's pass.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ports := preload("res://scripts/pirate_ports.gd")
const E := preload("res://scripts/port_economy.gd")
const N := preload("res://scripts/supply_network.gd")
const HOMES := [0, 1, 2, 0, 1, 2]
const REST := 6
const CHASE := 2
const TENURE := 18
const RAID_COST := 120
const AID := 90
const PASS := 180
const KEYS := ["last", "attacks", "victories", "stolen", "tribute", "stopped", "assists", "passes"]
static var PORTS := Ports.PORTS.values()

var owners := HOMES.duplicate()
var expiry := [0,0,0,0,0,0]
var raid := {}
var permit := {}
var ledger := {"last":0,"attacks":0,"victories":0,"stolen":0,"tribute":0,"stopped":0,"assists":0,"passes":0}
var news := ""
var _view := -1


static func _name(index: int) -> String:
	return str(Catalog.site(PORTS[index]).name)


static func _region(index: int) -> int:
	return Catalog.system_of_site(PORTS[index])


static func _stock(sim: RefCounted, index: int) -> int:
	var items: Dictionary = sim.piracy.loot.get(str(PORTS[index]), {})
	var total := 0
	for good: String in E.LOCAL_GOODS:
		total += int(items.get(good, 0))
	return total


static func _funds(sim: RefCounted, index: int) -> int:
	return int(sim.piracy.cash.get(str(PORTS[index]), sim.piracy.FLOAT_CASH))


func pass_valid(system: int, epoch: float) -> bool:
	if permit.is_empty() or epoch >= int(permit.until) * E.SUPPLY_INTERVAL:
		return false
	var index := PORTS.find(Ports.port_for(system))
	return index >= 0 and permit.clan == owners[index]


func risk(system: int) -> int:
	var index := PORTS.find(Ports.port_for(system))
	if index < 0:
		return 8
	if not raid.is_empty() and raid.target == index:
		return 88
	return 76 if expiry[index] > 0 else 64


func _post(sim: RefCounted, line: String) -> void:
	news = line
	sim.piracy._note(line)


func _plan(sim: RefCounted, tick: int) -> void:
	if sim.piracy.loot.is_empty():
		return
	# A convoy's cargo, treaty cargo and sealed player deliveries are excluded.
	# Consider only regional goods currently held on the warehouse shelf.
	var value := -1
	var home := -1
	var goal := -1
	for target in PORTS.size():
		var stock := _stock(sim, target)
		if stock < 1 or sim.underworld.closed(PORTS[target]) or sim.piracy.guards.has(str(_region(target))):
			continue
		for source in PORTS.size():
			if owners[source] == owners[target] or sim.underworld.closed(PORTS[source]) or sim.piracy.guards.has(str(_region(source))):
				continue
			var money := _funds(sim, source)
			if money < 500 + RAID_COST:
				continue
			var distance := Catalog.jump_distance(_region(source), _region(target), sim.legacy_galaxy())
			if distance > 36.0:
				continue
			var score := 12 * mini(20, stock) + mini(10, money / 1000) - ceili(distance) + posmod(tick / REST + source, 5)
			if score > value:
				value = score
				home = source
				goal = target
	if home < 0:
		return
	sim.piracy.cash[str(PORTS[home])] = _funds(sim, home) - RAID_COST
	raid = {"source":home, "target":goal, "start":tick, "side":0}
	ledger.attacks += 1
	_post(sim, "Налёт · %s → %s. До боя две смены." % [_name(home), _name(goal)])


func _power(sim: RefCounted) -> Vector2i:
	var attack := int(raid.source)
	var defend := int(raid.target)
	var turn := int(raid.start) / REST
	var a := 3 + posmod(turn + attack, 5) + mini(4, _funds(sim, attack) / 2000)
	var d := 2 + posmod(turn * 3 + defend, 5) + mini(4, _funds(sim, defend) / 2000)
	a += 5 if raid.side == 1 else 0
	d += 5 if raid.side == 2 else 0
	return Vector2i(a, d)


func _resolve(sim: RefCounted, tick: int) -> void:
	var source := int(raid.source)
	var target := int(raid.target)
	var strength := _power(sim)
	var patrol: bool = raid.side == 2
	var opposed := false
	for index: int in [source, target]:
		patrol = patrol or sim.underworld.closed(PORTS[index]) or sim.piracy.guards.has(str(_region(index)))
		opposed = opposed or expiry[index] == tick
	raid = {}
	if patrol or opposed or strength.x <= strength.y:
		if patrol:
			ledger.stopped += 1
		_post(sim, "%s · %s." % [_name(target), "Дозор сорвал налёт" if patrol else "База отбила нападение"])
		return
	# Capturing a fence changes the controller, not the station ID. Never
	# spend its transit orders or remove chargeable goods from a pilot.
	var stock: Dictionary = sim.piracy.loot.get(str(PORTS[target]), {})
	var taken := 0
	for good: String in E.LOCAL_GOODS:
		var q := mini(4 - taken, int(stock.get(good, 0)))
		if q > 0:
			sim.piracy._store(PORTS[target], good, -q)
			sim.piracy._store(PORTS[source], good, q)
			taken += q
		if taken == 4:
			break
	var tribute := clampi(_funds(sim, target) - 500, 0, 260)
	sim.piracy.cash[str(PORTS[target])] = _funds(sim, target) - tribute
	sim.piracy.cash[str(PORTS[source])] = _funds(sim, source) + tribute
	owners[target] = owners[source]
	expiry[target] = tick + TENURE if owners[target] != HOMES[target] else 0
	ledger.victories += 1
	ledger.stolen += taken
	ledger.tribute += tribute
	_post(sim, "%s заняла базу %s · вывезено %d т и %d кр." % ["Группа «" + _name(owners[source]) + "»", _name(target), taken, tribute])


func advance(sim: RefCounted, tick: int) -> void:
	if tick <= ledger.last:
		return
	if ledger.attacks == 0 and ledger.passes == 0 and (tick % REST != 0 or sim.piracy.loot.is_empty()):
		return
	if not permit.is_empty() and tick >= permit.until:
		permit = {}
	if not raid.is_empty() and (tick >= raid.start + CHASE or sim.underworld.closed(PORTS[raid.source]) \
			or sim.underworld.closed(PORTS[raid.target]) or expiry[raid.source] == tick or expiry[raid.target] == tick):
		_resolve(sim, tick)
	for i in PORTS.size():
		if expiry[i] and (tick >= expiry[i] or sim.underworld.closed(PORTS[i])):
			owners[i] = HOMES[i]
			expiry[i] = 0
			_post(sim, "%s · местная группа вернула контроль." % _name(i))
	if tick % REST == 0 and raid.is_empty():
		_plan(sim, tick)
	if ledger.attacks > 0 or ledger.passes > 0:
		ledger.last = tick


static func _key(id: String, name: String, enabled := true) -> Dictionary:
	return {"id":id, "name":name, "enabled":enabled}


func _selected(sim: RefCounted) -> int:
	if _view >= 0:
		return _view
	if PORTS.has(sim.docked):
		return PORTS.find(sim.docked)
	if not raid.is_empty():
		return raid.target
	return PORTS.find(sim.underworld._current(sim))


func status(sim: RefCounted) -> Dictionary:
	var i := _selected(sim)
	var system := _region(i)
	var tick := floori(sim.orbit_time / E.SUPPLY_INTERVAL)
	var docked: bool = sim.station_services_available() and sim.jump_seconds_left <= 0 and not sim._escape.active
	var at_base: bool = docked and sim.docked == PORTS[i] and not sim.underworld.closed(PORTS[i])
	var can_call: bool = docked and sim.law_authority() >= 0 and not Ports.is_haven(sim.docked) and sim.law_status().wanted == 0
	var actions := [_key("ring_next","База %d/6  ›" % (i + 1)), _key("ring_route","К базе", sim.docked != PORTS[i])]
	var title := "%s · %s" % [Catalog.system(system).name, _name(i)]
	var detail := "Группа «%s» · баз под контролем %d" % [_name(owners[i]), owners.count(owners[i])]
	if expiry[i] > 0:
		detail += " · смен до возврата %d" % (expiry[i] - tick)
	var hint := "Группы выбирают склад для захвата каждые 6 смен. В открытом пиратском доке можно купить пропуск на 6 смен."
	if at_base:
		actions.append(_key("ring_pass","Пропуск · 180",permit.is_empty() and sim.credits >= PASS))
	if not permit.is_empty():
		detail += "\nПропуск группы «%s» · осталось смен %d" % [_name(permit.clan), permit.until - tick]
	if not raid.is_empty():
		var strength := _power(sim)
		detail += "\nНалёт · %s → %s · силы %d к %d · до боя %d с" % [
			_name(raid.source), _name(raid.target), strength.x, strength.y, ceili((raid.start + CHASE) * E.SUPPLY_INTERVAL - sim.orbit_time)]
		hint = "Из законного порта можно вызвать дозор. На базе нападающих можно оплатить подкрепление. Дозор сорвёт нападение."
		if raid.side == 0:
			actions.append(_key("ring_attack","Усилить · 90",at_base and i == raid.source and sim.credits >= AID))
			actions.append(_key("ring_patrol","Дозор · 90",can_call and sim.credits >= AID))
		else:
			hint = "Подкрепление отправлено." if raid.side == 1 else "Дозор отправлен. Подходы к базе под охраной."
	var lines := ["Касса · %d кр.    Товаров · %d т    Риск · %d" % [_funds(sim, i), _stock(sim, i), sim.piracy.risk(system)],
		"Налётов · %d    Побед · %d    Вывезено · %d т    Добыча · %d кр." % [ledger.attacks, ledger.victories, ledger.stolen, ledger.tribute]]
	if not news.is_empty():
		lines.append(news)
	return {"title":title,"text":detail,"actions":actions,"lines":lines,"hint":hint}


func act(sim: RefCounted, action: String) -> bool:
	var i := _selected(sim)
	if action == "ring_next":
		_view = (i + 1) % PORTS.size()
		return true
	if sim.jump_seconds_left > 0 or sim._escape.active:
		return false
	if action == "ring_route":
		sim.underworld._selected = PORTS[i]
		if not sim.underworld.act(sim, "plot_base"):
			return false
		_view = -1
		return true
	if not status(sim).actions.any(func(row: Dictionary) -> bool: return row.id == action and row.enabled):
		return false
	var tick := floori(sim.orbit_time / E.SUPPLY_INTERVAL)
	var note := ""
	match action:
		"ring_pass":
			sim.credits -= PASS
			sim.piracy.cash[str(PORTS[i])] = _funds(sim, i) + PASS
			permit = {"clan":owners[i],"until":tick + REST}
			ledger.passes += 1
			ledger.last = tick
			note = "Пропуск действует на базах этой группы. Действующий ордер на пирата имеет приоритет."
		"ring_attack":
			sim.credits -= AID
			raid.side = 1
			ledger.assists += 1
			note = "Силы налётчиков увеличены на 5."
		"ring_patrol":
			sim.credits -= AID
			raid.side = 2
			sim.piracy.guards[str(_region(raid.target))] = 3
			ledger.assists += 1
			note = "Дозор прикрывает грузовые корабли у базы."
		_: return false
	sim._announce("operation_progress", note)
	return true


func snapshot() -> Dictionary:
	if ledger.attacks == 0 and ledger.passes == 0:
		return {}
	return {"owners":owners, "expiry":expiry, "ledger":ledger, "raid":raid, "permit":permit, "news":news}.duplicate(true)


func restore(value: Variant, epoch: float) -> bool:
	if not value is Dictionary:
		return false
	if value.is_empty():
		return true
	if value.size() != 6 or not value.get("owners") is Array or not value.get("expiry") is Array \
			or value.owners.size() != PORTS.size() or value.expiry.size() != PORTS.size() or not value.get("ledger") is Dictionary \
			or not value.get("news") is String or value.news.length() > 200 or not value.get("raid") is Dictionary or not value.get("permit") is Dictionary:
		return false
	var tick := floori(epoch / E.SUPPLY_INTERVAL)
	if value.ledger.size() != KEYS.size() or not N._numbers(value.ledger, ledger, KEYS) or ledger.last != tick \
			or ledger.attacks > tick / REST or ledger.passes > 1 + tick / REST or ledger.assists > ledger.attacks \
			or ledger.victories + ledger.stopped > ledger.attacks or ledger.stolen > 4 * ledger.victories or ledger.tribute > 260 * ledger.victories:
		return false
	var occupied := 0
	for i in PORTS.size():
		var row := {}
		if not N._numbers({"owner":value.owners[i],"until":value.expiry[i]}, row, ["owner","until"]) or row.owner >= 3:
			return false
		if row.owner == HOMES[i]:
			if row.until != 0:
				return false
		elif row.until <= tick or row.until > tick + TENURE or row.until < REST + CHASE + TENURE or (row.until - TENURE) % REST != CHASE:
			return false
		else:
			occupied += 1
		owners[i] = row.owner
		expiry[i] = row.until
	if occupied > ledger.victories:
		return false
	news = value.news
	if not value.permit.is_empty():
		if value.permit.size() != 2 or not N._numbers(value.permit, permit, ["clan","until"]) or permit.clan >= 3 \
				or ledger.passes == 0 or permit.until <= tick or permit.until > tick + REST:
			return false
	if not value.raid.is_empty():
		if value.raid.size() != 4 or not N._numbers(value.raid, raid, ["source","target","start","side"]) or raid.side > 2 \
				or raid.source >= PORTS.size() or raid.target >= PORTS.size() or owners[raid.source] == owners[raid.target] \
				or raid.start < REST or raid.start % REST != 0 or raid.start > tick or raid.start + CHASE <= tick \
				or ledger.attacks <= ledger.victories + ledger.stopped or (raid.side > 0 and ledger.assists == 0):
			return false
	return true

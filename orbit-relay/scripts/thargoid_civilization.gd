extends RefCounted
## A separate polity. A settlement is commissioned only after survey, supply
## and assembly. No human authority or treasury slot is used by this fleet.
const C := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const SHIFT := 300.0
const LEVELS := ["Разведка", "Форпост", "Верфь", "Город-улей"]
const GOODS := ["ore", "ice", "crystal"]
const REQUEST := ["crystal", "ice", "ore", "ore", "crystal", "ice"]
const PRICES := {"crystal": 72, "ice": 38, "ore": 43}
const RESERVE := 24
const NO_SITE := -1
const AID_LIMIT := 100
const MAX_STEPS := 512
const MAX_LEVEL := 3
const COSTS := [[4, 2, 1], [7, 3, 2], [10, 6, 3]]
const CAPACITY := [0, 120, 320, 720]
const STARTING_CRAFT := 3

var levels := [0, 0, 0, 0, 0, 0]
var population := [0, 0, 0, 0, 0, 0]
var stock := {"ore": 8, "ice": 12, "crystal": 14, "alloys": 6}
var mined := {}
var history: Array[String] = []
var fleet := STARTING_CRAFT
var trust := 0
var budget := 9600
var focus := "Разведка · Miackce"
var _goal := 0
var _survey := 0
var _clock := 0
var _origin := 0
var _completed_at := -1
var _founders := []
var _steps := 0
# A short journal of external inputs. All stages, stocks, spending, fleet,
# population and progress are recomputed by the same planner on load.
var _journal := []


func begin(epoch: float) -> void:
	_origin = floori(epoch / SHIFT)
	_clock = _origin


func level(port: int) -> int:
	return levels[port - C.FIRST_THARGOID_SITE] if C.is_thargoid_port(port) else 0


func controls(system: int) -> bool:
	var index := C.THARGOID_SYSTEMS.find(system)
	return index >= 0 and levels[index] > 0


func _note(line: String) -> void:
	history.push_front(line)
	if history.size() > 10:
		history.pop_back()


func _name(i: int) -> String:
	return C.system(C.THARGOID_SYSTEMS[i]).name


func _stations() -> int:
	return levels.size() - levels.count(0)


func _choose_goal() -> int:
	# Two outposts per shipyard, and a population centre before the last
	# long expeditions. Prefer the least developed settlement thereafter.
	var outposts := _stations()
	var yards := levels.count(2) + levels.count(3)
	if outposts >= 4 and levels.count(3) == 0:
		return levels.find(2)
	if outposts >= 2 and 2 * yards < outposts:
		return levels.find(1)
	if outposts < levels.size():
		return levels.find(0)
	var smallest := int(levels.min())
	return levels.find(smallest) if smallest < MAX_LEVEL else -1


func _survey_time() -> int:
	if _goal < 0:
		return 0
	if levels[_goal] > 0:
		return 2 + int(levels[_goal]) - (1 if trust >= 5 else 0)
	if _goal == 0:
		return 2
	var nearest := INF
	for i in range(levels.size()):
		if levels[i] > 0:
			nearest = minf(nearest, C.jump_distance(C.THARGOID_SYSTEMS[i], C.THARGOID_SYSTEMS[_goal]))
	return 2 + ceili(nearest / 80.0)


func _needs() -> Dictionary:
	if _goal < 0:
		return {}
	var bill: Array = COSTS[levels[_goal]]
	# One additional mining or transport craft per colony level.
	var alloy := maxi(0, int(bill[0]) + 2 - int(stock.alloys))
	return {"ore": maxi(0, 2 * alloy - int(stock.ore)), "ice": maxi(0, int(bill[1]) + 1 - int(stock.ice)),
		"crystal": maxi(0, int(bill[2]) - int(stock.crystal))}


func _eligible(site: int) -> bool:
	var i := C.THARGOID_SYSTEMS.find(C.system_of_site(site))
	return i >= 0 and (i == 0 or levels[i] > 0) and C.mines_for(C.THARGOID_SYSTEMS[i]).has(site)


func _select_mine(sim: RefCounted) -> Array:
	var demand := _needs()
	var site := NO_SITE
	var remaining := 0
	var priority := 0
	for i in range(maxi(1, _stations())):
		for id: int in C.mines_for(C.THARGOID_SYSTEMS[i]):
			if sim._rig_fleet.active_at(id) or (sim.mining.phase != 0 and sim.mining.site_id == id):
				continue
			var good: String = C.site(id).resource
			var units := int(sim.mining.reserve_at(id)) - RESERVE
			var score := 10 * int(demand[good]) + maxi(0, 8 - int(stock[good]))
			if units > 0 and score > priority:
				priority = score
				remaining = units
				site = id
	if site < 0:
		return [NO_SITE, 0]
	var batch := mini(remaining, mini(8, 2 + fleet / 2))
	return [site, sim.mining.extract_remote(site, batch)]


func _step(site: int, amount: int, tick: int) -> void:
	_steps += 1
	if site >= 0:
		mined[str(site)] = int(mined.get(str(site), 0)) + amount
		stock[C.site(site).resource] += amount
	var yards := levels.count(2) + levels.count(3)
	var batches := mini(2 + yards, mini(int(stock.ore) / 2, maxi(0, 16 - int(stock.alloys))))
	stock.ore -= batches * 2
	stock.alloys += batches
	for index in range(_stations()):
		var capacity: int = CAPACITY[levels[index]]
		population[index] = mini(capacity, int(population[index]) + 2 + int(levels[index]) * 2)
	_survey += 1
	var phase := int(levels[_goal])
	var bill: Array = COSTS[phase]
	var label := _name(_goal)
	if _survey < _survey_time():
		focus = ("Разведка и перелёт · " if phase == 0 else "Сборка · ") + label
		return
	if stock.alloys < int(bill[0]) + 2 or stock.ice < int(bill[1]) + 1 or stock.crystal < bill[2]:
		var demand := _needs()
		var resource := "alloys"
		for good: String in GOODS:
			if demand[good] > 0:
				resource = good
				break
		focus = "Нужны материалы · %s · %s" % [Economy.good_name(resource), label]
		return
	stock.alloys -= int(bill[0]) + 2
	stock.ice -= int(bill[1]) + 1
	stock.crystal -= int(bill[2])
	fleet += 1
	levels[_goal] += 1
	if phase == 0:
		population[_goal] = 48
	_note("%s · %s · Флот +1" % [label, LEVELS[phase + 1]])
	_survey = 0
	_goal = _choose_goal()
	if _goal < 0:
		_completed_at = tick
		_founders = population.duplicate()
	focus = "Обслуживание городов" if _goal < 0 else "%s · %s" % [LEVELS[int(levels[_goal]) + 1], _name(_goal)]


func _settle(tick: int) -> void:
	_clock = tick
	if _completed_at >= 0:
		for i in range(population.size()):
			population[i] = mini(CAPACITY[MAX_LEVEL], int(_founders[i]) + 8 * (tick - _completed_at))


func _occupied(sim: RefCounted) -> bool:
	if levels[_goal] != 0 or _survey + 1 < _survey_time() or sim.system_id != C.THARGOID_SYSTEMS[_goal]:
		return false
	# Do not create a solid hull around a coasting pilot. Resume assembly
	# on the next shift once the construction berth and its approach are free.
	return sim.position.distance_squared_to(sim.target_position(C.FIRST_THARGOID_SITE + _goal)) < 110.0 * 110.0


func advance(sim: RefCounted, epoch: float) -> void:
	var due := floori(epoch / SHIFT)
	if due <= _clock:
		return
	while _clock < due and _goal >= 0 and _steps < MAX_STEPS:
		if _occupied(sim):
			sim._announce("thargoid_berth", "Отойдите от стройплощадки на 110 м. Станцию откроют в следующую смену.")
			break
		_clock += 1
		var draw := _select_mine(sim)
		# No source for an outstanding shortage. Do not waste journal space
		# or CPU on identical decisions during long periods of idle time.
		if draw[0] == NO_SITE and _survey >= _survey_time() and _needs().values().max() > 0:
			break
		_journal.append([_clock, draw[0], draw[1]])
		_step(draw[0], draw[1], _clock)
	_settle(due)


func _aid(index: int) -> void:
	var good: String = REQUEST[index]
	stock[good] += 1
	budget -= int(PRICES[good])
	trust += 1
	_note("%s · Доставка · %s ×1" % [_name(index), Economy.good_name(good)])
	if trust == 5:
		_note("Доверие 5 · Скидка на ремонт и ускоренная сборка на верфях.")


func _can_deliver(sim: RefCounted, port: int) -> bool:
	if level(port) == 0 or sim.docked != port or not sim.station_services_available() or trust >= AID_LIMIT:
		return false
	var good: String = REQUEST[port - C.FIRST_THARGOID_SITE]
	var price := int(PRICES[good])
	return sim.mining.cargo_amount(good) > 0 and budget >= price and sim.credits <= 1000000000 - price


func deliver(sim: RefCounted, port: int) -> bool:
	if not _can_deliver(sim, port):
		return false
	var i := port - C.FIRST_THARGOID_SITE
	var good: String = REQUEST[i]
	if not sim.mining.remove_cargo(good, 1):
		return false
	_journal.append([_clock, port, 1])
	_aid(i)
	sim.credits += int(PRICES[good])
	var result := "%s ×1 · +%d кр. · Доверие %d/100" % [Economy.good_name(good), PRICES[good], trust]
	if trust == 5:
		result += " Ремонт дешевле на 1 кр. за единицу."
	sim._announce("thargoid_trade", result)
	return true


func status(sim: RefCounted) -> Dictionary:
	var colonies: Array[Dictionary] = []
	var inhabitants := 0
	for i in range(levels.size()):
		var port := C.FIRST_THARGOID_SITE + i
		var system: int = C.THARGOID_SYSTEMS[i]
		var rank := int(levels[i])
		var good: String = REQUEST[i]
		var known: bool = sim.system_known(system)
		var stage := str(LEVELS[rank]) if rank else "Ожидает экспедицию"
		var progress := 100 if rank == MAX_LEVEL else 0
		if _goal == i:
			stage = "Строится · " + str(LEVELS[rank + 1])
			progress = mini(99, floori(100.0 * _survey / _survey_time()))
		var can_deliver := _can_deliver(sim, port)
		var reason := "Требуется стыковка" if rank else "Порт ещё закрыт"
		if rank and sim.docked == port:
			reason = "Приём груза открыт" if can_deliver else "Нужен товар в трюме"
			if trust >= AID_LIMIT:
				reason = "Программа поставок завершена"
		var route_ok: bool = rank > 0 and sim.docked != port and not sim._departure_requested and not sim._escape.active and sim.jump_seconds_left <= 0.0
		colonies.append({"system": system, "port": port, "name": C.site(port).name, "system_name": _name(i), "level": rank,
			"stage": stage, "progress": progress, "population": population[i], "good": good, "reward": PRICES[good],
			"can_deliver": can_deliver, "reason": reason, "can_route": route_ok, "route_label": "Курс" if known else "Принять сигнал"})
		inhabitants += int(population[i])
	return {"name": "Таргоиды", "population": inhabitants, "fleet": fleet, "stations": _stations(),
		"capacity": levels.size(), "trust": trust, "next_in": SHIFT - fposmod(sim.orbit_time, SHIFT),
		"focus": focus, "ore": stock.ore, "ice": stock.ice, "crystal": stock.crystal, "alloys": stock.alloys,
		"history": history.duplicate(), "colonies": colonies, "budget": budget}


func snapshot() -> Dictionary:
	return {"origin": _origin, "clock": _clock, "journal": _journal.duplicate(true)}


static func _integer(n: Variant, low: int, high: int) -> bool:
	return (n is int or n is float) and is_finite(float(n)) and n >= low and n <= high and float(n) == floorf(float(n))


func restore(data: Variant, epoch: float) -> bool:
	if not data is Dictionary or data.size() != 3 or not _integer(data.get("clock"), 0, floori(epoch / SHIFT)) \
			or not _integer(data.get("origin"), 0, int(data.clock)) or not data.get("journal") is Array \
			or data.journal.size() > MAX_STEPS + AID_LIMIT:
		return false
	_origin = int(data.origin)
	_clock = _origin
	for row: Variant in data.journal:
		if not row is Array or row.size() != 3 or not _integer(row[0], _clock, int(data.clock)) \
				or not _integer(row[1], -1, C.SITE_ID_LIMIT - 1) or not _integer(row[2], 0, 8):
			return false
		var tick := int(row[0])
		var site := int(row[1])
		var amount := int(row[2])
		if C.is_thargoid_port(site):
			if level(site) <= 0 or trust >= AID_LIMIT or amount != 1:
				return false
			_aid(site - C.FIRST_THARGOID_SITE)
		else:
			if tick <= _clock or _steps >= MAX_STEPS or _goal < 0:
				return false
			if site != NO_SITE:
				if not _eligible(site) or amount < 1 or amount > 2 + fleet / 2 \
						or int(mined.get(str(site), 0)) + amount > int(C.site(site).reserve) - RESERVE:
					return false
			elif amount != 0:
				return false
			_step(site, amount, tick)
		_journal.append([tick, site, amount])
		_clock = tick
	_settle(int(data.clock))
	return true


func reserves_valid(rig: RefCounted) -> bool:
	for key: String in mined:
		var site := int(key)
		if int(rig.reserve_at(site)) + int(mined[key]) > int(C.site(site).reserve):
			return false
	return true

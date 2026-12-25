extends RefCounted
## Police warrants refer to an actual scheduled raider. A claim requires both
## the named pilot's defeat and the commander's independent combat record.
const C := preload("res://scripts/sector_catalog.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Law := preload("res://scripts/law_network.gd")
const Roster := preload("res://scripts/pilot_roster.gd")
const Targeting := preload("res://scripts/combat_targeting.gd")
const TITLES := ["Стажёр", "Следопыт", "Охотник", "Ветеран", "Мастер", "Легенда"]
const THRESHOLDS := [0, 1, 3, 7, 15, 30]
const FEES := [250, 325, 425, 550, 700, 900]
const RAID_BONUS := 500
const MAX_COUNT := 1000000
const STAMPS := ["joined_at", "closed_at"]
const COUNTS := ["claims", "raids", "missed", "cancelled"]
const ORDER_FIELDS := ["origin", "system", "start", "pilot", "name", "registration", "proof"]
var joined_at := -1.0
var closed_at := -1.0
var claims := 0
var raids := 0
var missed := 0
var cancelled := 0
var _order := {}


func rank_index() -> int:
	for i in range(TITLES.size() - 1, -1, -1):
		if claims >= THRESHOLDS[i]:
			return i
	return 0


func earnings() -> int:
	var total := raids * RAID_BONUS
	for i in range(rank_index() + 1):
		var ceiling := claims if i == TITLES.size() - 1 else mini(claims, THRESHOLDS[i + 1])
		total += (ceiling - int(THRESHOLDS[i])) * int(FEES[i])
	return total


static func _raid(system: int) -> bool:
	return Havens.port_for(system) >= 0


static func _start_of(system: int, cycle: int) -> float:
	return cycle * Traffic.PERIOD - Traffic._local_time(system, 0.0)


static func _expiry(system: int, accepted: float) -> float:
	var cycle := maxi(0, Traffic._cycle(system, accepted))
	# Three local convoy passes. Interstellar cases also need travel time.
	if _raid(system):
		return _start_of(system, cycle + 18)
	return _start_of(system, cycle + 2) + Traffic.DEPARTURE


func deadline() -> float:
	return _expiry(_order.system, _order.start) if hunting() else INF


func hunting() -> bool:
	return not _order.is_empty() and _order.proof < 0.0


func _prize(system: int) -> int:
	return int(FEES[rank_index()]) + (RAID_BONUS if _raid(system) else 0)


func bounty(region: int, cycle: int) -> int:
	if not hunting() or region != _order.system or cycle < 0:
		return 0
	return _prize(region) if cycle >= Traffic._cycle(region, _order.start) and _start_of(region, cycle) < deadline() else 0


func _close(at: float) -> void:
	closed_at = at
	_order.clear()


func advance(sim: RefCounted) -> void:
	if not hunting():
		return
	var due := deadline()
	if sim.orbit_time >= due or sim.roster.last_kill(_order.system) >= maxi(0, Traffic._cycle(_order.system, _order.start)):
		missed = mini(MAX_COUNT, missed + 1)
		var message := "Срок ордера истёк." if sim.orbit_time >= due else "Цель обезврежена другим кораблём."
		_close(minf(due, sim.orbit_time))
		sim._announce("operation_expired", message + " Награды нет.")


func victory(sim: RefCounted, region: int, cycle: int) -> String:
	if bounty(region, cycle) == 0 or sim.orbit_time >= deadline() or sim.orbit_time < _order.start \
			or cycle != Traffic._cycle(region, sim.orbit_time) or sim.system_id != region \
			or sim.career.last_victory(region) != cycle or sim.roster.last_player_kill(region) != cycle:
		return ""
	var record: Dictionary = sim.ambient._damage_record(region, cycle)
	if record.get("defeated", -1.0) != sim.orbit_time or sim.roster.profile(region, "raider", cycle).id != _order.pilot:
		return ""
	_order.proof = float(sim.orbit_time)
	return " Полиция подтвердила цель. В гильдии вас ждут %d кр." % _prize(region)


static func _law_denial(sim: RefCounted) -> String:
	var report: Dictionary = sim.law_status()
	if report.detained:
		return "Полиция задержала корабль. Урегулируйте дело по связи."
	if report.authority not in [0, 1]:
		return "В этой системе нет отделения полиции гильдии."
	if report.wanted > 0 or report.debt > 0 or sim.customs.status(report.authority).debt > 0:
		return "Лицензия приостановлена. Розыск %d, долг %d кр. Откройте связь с полицией." % [report.wanted, report.debt + sim.customs.status(report.authority).debt]
	return ""


static func _office(sim: RefCounted) -> String:
	var reason := _law_denial(sim)
	if not reason.is_empty():
		return reason
	if not sim.station_services_available() or Havens.is_haven(sim.docked):
		return "Войдите в законный порт для работы с гильдией."
	return ""


static func _next_haven(sim: RefCounted) -> int:
	var nearest := -1
	var distance := INF
	for system: int in Havens.PORTS:
		var cycle := Traffic._cycle(system, sim.orbit_time)
		if sim.roster.last_kill(system) >= cycle or sim.piracy.truce.get(str(system), -1) == cycle:
			continue
		var candidate := C.jump_distance(sim.system_id, system, sim.legacy_galaxy())
		if candidate < distance:
			nearest = system
			distance = candidate
	return nearest


static func _cycle_start(sim: RefCounted, system: int) -> float:
	var cycle := maxi(0, Traffic._cycle(system, sim.orbit_time))
	var opens := _start_of(system, cycle) + Traffic.APPROACH
	return opens + Traffic.PERIOD if sim.orbit_time >= opens + Traffic.DEPARTURE - Traffic.APPROACH else opens


static func _poster(sim: RefCounted, system: int) -> Dictionary:
	var cycle := maxi(0, Traffic._cycle(system, sim.orbit_time))
	var target: Dictionary = sim.roster.profile(system, "raider", cycle)
	return {"origin":int(sim.docked), "system":system, "start":float(sim.orbit_time), "pilot":target.id,
		"name":target.name, "registration":target.registration, "proof":-1.0}


static func _option(action: String, label: String, enabled := true) -> Dictionary:
	return {"id":action, "name":label, "enabled":enabled}


func _profile() -> String:
	return TITLES[rank_index()] if joined_at >= 0.0 else "Нет лицензии"


func status(sim: RefCounted) -> Dictionary:
	var actions: Array[Dictionary] = []
	var issue := _office(sim)
	var row := {"title":"Гильдия охотников · " + _profile(), "text":"", "hint":issue, "actions":actions,
		"rank":rank_index() if joined_at >= 0.0 else -1, "claims":claims, "earnings":earnings(), "stage":"join", "reward":0, "site":-1}
	var stats := "Закрыто %d · налёты %d · выплачено %d кр. · упущено %d · отказов %d" % [claims, raids, earnings(), missed, cancelled]
	if joined_at < 0.0:
		row.text = "Охотьтесь на рейдеров по ордерам полиции. За первую победу полагается 250 кр. и допуск к охоте у пиратских баз."
		if issue.is_empty():
			row.hint = "Вступление бесплатное. Для получения награды нужен личный перехват."
		actions.append(_option("join", "Вступить", issue.is_empty()))
	elif _order.is_empty():
		row.stage = "board"
		row.text = stats
		var anchor := Traffic._anchor(sim)
		var cycle := Traffic._cycle(sim.system_id, sim.orbit_time)
		var ready: bool = issue.is_empty() and claims < MAX_COUNT and sim.orbit_time + Traffic.PERIOD * 19 < Law.MAX_TIME
		if ready and anchor >= 0 and not _raid(sim.system_id) and sim.roster.last_kill(sim.system_id) < maxi(0, cycle):
			var target := _poster(sim, sim.system_id)
			row.text += "\n%s · %s · %s · %d кр." % [target.name, target.registration, sim.target_name(anchor), _prize(sim.system_id)]
			row.reward = _prize(sim.system_id)
			row.hint = "Срок — до конца третьего прохода конвоя. Выплата в любом законном порту."
			actions.append(_option("accept", "Взять ордер"))
		elif issue.is_empty():
			row.hint = "Местных ордеров пока нет. Дождитесь следующего конвоя или смените порт."
		if ready and rank_index() >= 1:
			var distant := _next_haven(sim)
			if distant >= 0:
				var pirate := _poster(sim, distant)
				row.text += "\nПираты · %s · %s · %d кр." % [C.system(distant).name, pirate.name, _prize(distant)]
				actions.append(_option("raid", "На пиратов"))
	else:
		var system: int = _order.system
		var port := Havens.port_for(system)
		if not _raid(system):
			port = Traffic._anchor(sim) if system == sim.system_id else -1
			if port < 0:
				port = int(_order.origin)
		row.site = port
		row.reward = _prize(system)
		row.text = "%s · %s · %d кр.\n%s · %s" % [_order.name, _order.registration, row.reward, C.system(system).name, sim.target_name(port)]
		if hunting():
			row.stage = "hunt"
			var seconds := ceili(deadline() - sim.orbit_time)
			row.text += " · осталось %d мин %02d с" % [floori(seconds / 60.0), seconds % 60]
			var sighted := _visible(sim)
			var opens := _cycle_start(sim, system)
			row.hint = "Наведите корабль на рейдера и откройте огонь." if sighted else (
				"Патруль пиратов в пределах 100–512 м от базы. Выйдите за периметр." if _raid(system) else
				"Выход рейдера · %s. Курс ведёт к месту встречи конвоя." % sim.calendar_stamp(opens))
			var clear := sighted and Targeting.can_lock(sim, sim.ambient_status())
			if sighted and not clear:
				row.hint = "Рейдер в системе. Подлетите ближе и выйдите на прямую видимость."
			actions.append(_option("locate", "Захватить" if sighted else "К месту боя", clear if sighted else sim.docked != port))
			if not _raid(system) and system == sim.system_id and sim.docked >= 0 and opens - 18.0 > sim.orbit_time and sim.calendar_wait_status(opens - 18.0).allowed:
				actions.append(_option("wait", "Подождать"))
			actions.append(_option("cancel", "Отказаться", sim.station_services_available()))
		else:
			row.stage = "claim"
			if issue.is_empty():
				row.hint = stats if sim.credits <= Law.MAX_CREDITS - row.reward else "Освободите место на счёте. Награда сохранена."
			actions.append(_option("claim", "Забрать", issue.is_empty() and sim.credits <= Law.MAX_CREDITS - row.reward))
			if sim.system_id != C.system_of_site(_order.origin) or sim.docked < 0:
				actions.append(_option("locate", "К заказчику"))
	if sim.law_status().authority in [0, 1]:
		actions.append(_option("police", "Полиция"))
	return row


func _visible(sim: RefCounted) -> bool:
	if not hunting() or sim.system_id != _order.system or not Traffic.airborne(sim):
		return false
	var enemy: Dictionary = sim.ambient_status()
	return enemy.hostile and bounty(sim.system_id, enemy.cycle) > 0 and sim.roster.profile(sim.system_id, "raider", enemy.cycle).id == _order.pilot


func act(sim: RefCounted, action: String) -> bool:
	advance(sim)
	var page := status(sim)
	if not page.actions.any(func(o: Dictionary) -> bool: return o.id == action and o.enabled):
		return false
	var note := ""
	match action:
		"police":
			return true
		"join":
			joined_at = sim.orbit_time
			note = "Лицензия выдана. Ваш ранг — стажёр."
		"accept", "raid":
			_order = _poster(sim, _next_haven(sim) if action == "raid" else sim.system_id)
			note = "Полиция выдала ордер. Цель · %s." % _order.name
		"locate":
			if _visible(sim):
				return sim.select_combat_contact(sim.ambient_status().id)
			var site := int(page.site if hunting() else _order.origin)
			if site < 0 or sim.jump_seconds_left > 0.0 or sim._escape.active:
				return false
			var goal := C.system_of_site(site)
			sim.cartography.mark_discovered(goal, sim.orbit_time)
			return sim.select_target(site) if goal == sim.system_id else sim._turner._follow(sim, site)
		"wait":
			return sim.wait_on_calendar(_cycle_start(sim, _order.system) - 18.0)
		"cancel":
			cancelled = mini(MAX_COUNT, cancelled + 1)
			_close(sim.orbit_time)
			note = "Ордер возвращён без выплаты."
		"claim":
			var grade := rank_index()
			var payment := _prize(_order.system)
			sim.credits += payment
			claims += 1
			raids += int(_raid(_order.system))
			_close(sim.orbit_time)
			note = "Получено %d кр." % payment
			if rank_index() > grade:
				note += " Новый ранг · " + TITLES[rank_index()]
		_:
			return false
	sim._announce("operation_paid" if action == "claim" else "operation_progress", note)
	return true


func snapshot() -> Dictionary:
	if joined_at < 0.0:
		return {}
	return {"joined_at":joined_at, "closed_at":closed_at, "claims":claims, "raids":raids,
		"missed":missed, "cancelled":cancelled, "order":_order.duplicate(true)}


func compatible(career: RefCounted, ambient: RefCounted, roster: RefCounted = null) -> bool:
	if joined_at < 0.0:
		return true
	if claims + int(not _order.is_empty() and not hunting()) > career.status().combat_points:
		return false
	if _order.is_empty():
		return true
	var region := int(_order.system)
	var stamp := float(_order.start if hunting() else _order.proof)
	var cycle := maxi(0, Traffic._cycle(region, stamp))
	if roster == null:
		return false
	var target: Dictionary = roster.profile(region, "raider", cycle)
	if hunting():
		return roster.last_kill(region) < cycle and target.id == _order.pilot
	if career.last_victory(region) < cycle or roster.last_player_kill(region) < cycle:
		return false
	if roster.last_kill(region) == cycle and target.id != _order.pilot:
		return false
	var damage: Dictionary = ambient._damage_record(region, cycle)
	return damage.is_empty() or absf(float(damage.defeated) - _order.proof) <= 0.000002


func restore(value: Variant, epoch: float) -> bool:
	if not value is Dictionary or value.size() != 7 or not value.has_all(STAMPS + COUNTS + ["order"]):
		return false
	for field in STAMPS:
		if not Law._number(value[field], -1.0, epoch):
			return false
	for field in COUNTS:
		if not Law._integer(value[field], 0, MAX_COUNT):
			return false
	if value.joined_at < 0.0 or value.raids > maxi(0, int(value.claims) - 1):
		return false
	if value.claims + value.missed + value.cancelled > 0:
		if value.closed_at < value.joined_at:
			return false
	elif value.closed_at != -1.0:
		return false
	if not value.order is Dictionary:
		return false
	var task: Dictionary = value.order.duplicate(true)
	if not task.is_empty():
		if task.size() != ORDER_FIELDS.size() or not task.has_all(ORDER_FIELDS) or value.claims >= MAX_COUNT:
			return false
		if not Law._integer(task.origin, 0, C.SITE_ID_LIMIT - 1) or not C.is_port(int(task.origin)) or Havens.is_haven(int(task.origin)) \
				or not Law._integer(task.system, 0, C.SYSTEM_ID_LIMIT - 1) or not Law._number(task.start, maxf(value.joined_at, value.closed_at), epoch):
			return false
		task.origin = int(task.origin)
		task.system = int(task.system)
		var system := int(task.system)
		if _raid(system):
			if value.claims < 1:
				return false
		elif C.system_of_site(task.origin) != system or (system >= C.AUTHORED_SYSTEM_COUNT and not C.has_dos_system(system)):
			return false
		for field in ["pilot", "name", "registration"]:
			if not task[field] is String or task[field].is_empty() or task[field].length() > 96:
				return false
		var number := String(task.pilot).get_slice("/", 2)
		if not number.is_valid_int() or int(number) < 0 or int(number) > maxi(0, Traffic._cycle(system, task.start)):
			return false
		var identity := Roster.identity(system, "raider", int(number))
		if task.pilot != identity.id or task.name != identity.name or task.registration != identity.registration:
			return false
		var end := _expiry(system, task.start)
		if end > Law.MAX_TIME:
			return false
		if task.proof == -1.0:
			if epoch >= end:
				return false
		elif not Law._number(task.proof, task.start, epoch) or task.proof >= end:
			return false
		elif not _raid(system):
			var phase := Traffic._phase(system, task.proof)
			if phase < Traffic.APPROACH or phase >= Traffic.DEPARTURE:
				return false
	for field in STAMPS:
		set(field, float(value[field]))
	for field in COUNTS:
		set(field, int(value[field]))
	_order = task
	return true

extends RefCounted
## Crew careers belong to a route, not a particular hull. Each flight has
## a new fitted ship. A confirmed loss appoints a successor on the next shift.
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Identity := preload("res://scripts/dos_identity.gd")
const ROLES := ["trader", "patrol", "raider"]
const CALLINGS := {"trader":"Торговец", "patrol":"Эскорт", "raider":"Рейдер"}
const FREIGHT := ["grain", "medical", "alloys", "rations", "machinery", "circuits", "hydrogen", "ice", "ore", "crystal"]
const MAX_SYSTEMS := Catalog.AUTHORED_SYSTEM_COUNT + len(Catalog.DosFlight.Index.SYSTEMS) + len(Catalog.DosFlight.Index.STORY_SYSTEMS)
const EMPTY := {
	"first":-1, "last":-1, "runs":0, "delivered":0, "delivered_t":0, "robbed":0,
	"taken":0, "sold":0, "destroyed":0, "wreck":-1, "escort_lost":0, "patrol":-1,
	"killed":-1, "by_player":-1, "deaths":0, "saved":0, "called":0, "last_call":-1,
	"last_robbed":-1, "helped":-1, "last_tonnes":0, "last_stolen":0,
}
const OUTCOMES := ["none", "safe", "guard", "loot", "lost", "stopped"]
var _books := {}
var _pending := {}
var _idents := {}
var _selected := "trader"
var _watch := -1


static func _possible(system: int) -> bool:
	return system >= 0 and (system < Catalog.AUTHORED_SYSTEM_COUNT or (Catalog.has_dos_system(system) and not Catalog.ports_for(system).is_empty()))


static func cargo(system: int, cycle: int) -> String:
	return FREIGHT[posmod(hash([system, cycle, "manifest"]), FREIGHT.size())]


func _record(system: int, cycle: int) -> Dictionary:
	var key := str(system)
	if not _books.has(key):
		var book := EMPTY.duplicate()
		book["first"] = cycle
		book["result"] = "none"
		_books[key] = book
	return _books[key]


func last_kill(system: int) -> int:
	return _books.get(str(system), EMPTY).killed


func last_player_kill(system: int) -> int:
	return _books.get(str(system), EMPTY).by_player


static func identity(system: int, role: String, generation: int) -> Dictionary:
	if role not in ROLES or generation < 0:
		return {}
	var seed_value := hash([system, role, generation, "crew"])
	return {"id":"%d/%s/%d" % [system, role, generation], "name":Identity.pilot(seed_value),
		"registration":Identity.registration(seed_value), "generation":generation}


func profile(system: int, role: String, cycle: int) -> Dictionary:
	if role not in ROLES:
		return {}
	var rec: Dictionary = _books.get(str(system), EMPTY)
	var death: int = rec.killed if role == "raider" else (rec.wreck if role == "trader" else rec.patrol)
	var generation: int = rec.deaths if role == "raider" else (rec.destroyed if role == "trader" else rec.escort_lost)
	if death >= 0 and death >= cycle:
		generation -= 1
	var key := "%d/%s/%d" % [system, role, generation]
	if not _idents.has(key):
		if _idents.size() >= 512:
			_idents.clear()
		_idents[key] = identity(system, role, generation)
	var person: Dictionary = _idents[key].duplicate()
	# Characters continue to age between appointments in their home system.
	# Crew duty accrues off screen in O(1), without inventing combat earnings.
	var since := 0 if generation == 0 else death + 1
	person["shifts"] = maxi(0, cycle - since)
	return person


func defeated(system: int, cycle: int, support: bool) -> void:
	if cycle < 0 or cycle <= last_kill(system) or not _possible(system):
		return
	var rec := _record(system, cycle)
	rec.killed = cycle
	rec.deaths += 1
	if not support:
		rec.by_player = cycle


func friendly(system: int, cycle: int) -> bool:
	var rec: Dictionary = _books.get(str(system), EMPTY)
	return rec.helped >= 0 and rec.helped > rec.patrol and rec.helped < cycle


func wary(system: int, cycle: int) -> bool:
	var rec: Dictionary = _books.get(str(system), EMPTY)
	return rec.helped > rec.killed and rec.helped < cycle and cycle - rec.helped <= 5


func advance(sim: RefCounted, previous: float) -> void:
	var now := float(sim.orbit_time)
	if now <= previous:
		return
	var region := int(sim.system_id)
	# Settle any convoy already seen before leaving its system. Quiet watches
	# elsewhere accrue service time analytically, without inventing freight.
	var due := floori((now - Traffic.DEPARTURE) / Traffic.PERIOD)
	var prior := floori((previous - Traffic.DEPARTURE) / Traffic.PERIOD)
	if due == prior and not (Traffic._historical_lane(region) and not _pending.has(str(region)) \
			and Traffic._phase(region, now) >= Traffic.APPROACH and Traffic._phase(region, now) < Traffic.DEPARTURE):
		return
	var local := Traffic._historical_lane(region) and Traffic._anchor(sim) >= 0
	# The radio receiver can keep one other system tuned in. Process each
	# timestamp in address order, independent of how fast the clock advances.
	for flight in range(prior + 1, due + 1):
		var systems := {}
		if local:
			systems[region] = true
		if _watch >= 0:
			systems[_watch] = true
		for key: String in _pending.keys():
			if int(_pending[key]) == flight:
				systems[int(key)] = true
				_pending.erase(key)
		var sequence := systems.keys()
		sequence.sort()
		for place: int in sequence:
			_settle(sim, place, flight)
	if local:
		var phase := Traffic._phase(region, now)
		if phase >= Traffic.APPROACH and phase < Traffic.DEPARTURE:
			_pending[str(region)] = Traffic._cycle(region, now)


func _settle(sim: RefCounted, region: int, cycle: int) -> void:
	var traffic: RefCounted = sim.ambient
	if cycle < 0 or int(_books.get(str(region), EMPTY).last) >= cycle or not traffic._autonomous(region, cycle):
		return
	var rec := _record(region, cycle)
	var plan: RefCounted = traffic._encounter(region, cycle)
	var end := maxf(Traffic.RAID, traffic._stop(region, cycle))
	var merchant: Dictionary = plan.sample("trader", end)
	var guard: Dictionary = plan.sample("patrol", end)
	var raider: Dictionary = plan.sample("raider", end)
	var taken := int(raider.cargo)
	var expected := int(plan.sample("trader", Traffic.RAID).cargo)
	var destroyed: bool = merchant.hull <= 0.0
	# A 0.161.0 report can start mid-retreat after a fatal shot. The
	# damage log proves the loss but does not identify the shooter.
	var damage: Dictionary = traffic._damage_record(region, cycle)
	if rec.killed < cycle and damage.get("defeated", -1.0) >= 0.0:
		defeated(region, cycle, true)
	var stopped: bool = rec.killed == cycle
	var protected := false
	if not destroyed and taken == 0 and rec.last_call != cycle and (not damage.is_empty() or traffic._sortie(region, cycle).has("divert")):
		# Compare the actual route with a witness flight without the pilot.
		# A final shot after a convoy is already safe earns no favours.
		var witness := Traffic._new_encounter(region, cycle, [])
		var unaided := witness.sample("trader", witness.leave)
		protected = merchant.hull > unaided.hull or merchant.cargo > unaided.cargo
	rec.last = cycle
	rec.runs += 1
	rec.last_tonnes = int(merchant.cargo)
	rec.last_stolen = taken
	rec.result = "safe"
	if guard.hull <= 0.0:
		rec.patrol = cycle
		rec.escort_lost += 1
	if destroyed:
		rec.wreck = cycle
		rec.destroyed += 1
		rec.result = "lost"
	else:
		rec.delivered += 1
		rec.delivered_t += int(merchant.cargo)
	if taken > 0 and expected == int(merchant.cargo) + taken:
		rec.taken += taken
		rec.robbed += 1
		rec.last_robbed = cycle
		rec.result = "stopped" if stopped else "loot"
		if not stopped:
			var at := cycle * Traffic.PERIOD + Traffic.DEPARTURE
			rec.sold += int(sim.underworld.record_loot(sim, region, cargo(region, cycle), taken, at))
	if protected:
		rec.helped = cycle
		rec.saved += 1
		rec.result = "guard"


func snapshot() -> Dictionary:
	if _books.is_empty() and _pending.is_empty() and _watch < 0:
		return {}
	return {"regions":_books.duplicate(true), "pending":_pending.duplicate(), "watch":_watch}


static func _number(x: Variant, low: int, high: int) -> bool:
	return typeof(x) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(x)) and x >= low and x <= high and floorf(x) == x


static func _region(key: Variant) -> bool:
	return key is String and key.is_valid_int() and key == str(int(key)) and _possible(int(key))


func restore(value: Variant, epoch: float, known: Variant = null) -> bool:
	if not value is Dictionary or not is_finite(epoch) or epoch < 0:
		return false
	if value.is_empty():
		_books.clear()
		_pending.clear()
		_watch = -1
		return true
	if value.size() != 3 or not value.get("regions") is Dictionary or not value.get("pending") is Dictionary \
			or value.regions.size() > MAX_SYSTEMS or value.pending.size() > MAX_SYSTEMS:
		return false
	if not _number(value.get("watch"), -1, Catalog.GALAXY_SYSTEM_COUNT):
		return false
	var watch := int(value.watch)
	if watch >= 0 and (not Traffic._historical_lane(watch) or not _possible(watch) or (known != null and watch not in known)):
		return false
	var books := {}
	var pending := {}
	for key: Variant in value.pending:
		if not _region(key) or not Traffic._historical_lane(int(key)) or (known != null and int(key) not in known):
			return false
		var cycle := Traffic._cycle(int(key), epoch)
		var phase := Traffic._phase(int(key), epoch)
		if phase < Traffic.APPROACH or phase >= Traffic.DEPARTURE or not _number(value.pending[key], cycle, cycle):
			return false
		pending[key] = cycle
	for key: Variant in value.regions:
		if not _region(key) or (known != null and int(key) not in known):
			return false
		var raw: Variant = value.regions[key]
		if not raw is Dictionary or raw.size() != EMPTY.size() + 1 or not raw.get("result") is String or raw.result not in OUTCOMES:
			return false
		var cycle := Traffic._cycle(int(key), epoch)
		var rec := EMPTY.duplicate()
		for k: String in EMPTY:
			if not _number(raw.get(k), EMPTY[k], cycle if EMPTY[k] < 0 else (cycle + 1) * 4096):
				return false
			rec[k] = int(raw[k])
		rec["result"] = raw.result
		if not _valid(rec, int(key), cycle, epoch):
			return false
		books[key] = rec
	_watch = watch
	_books = books
	_pending = pending
	return true


static func _valid(rec: Dictionary, region: int, cycle: int, epoch: float) -> bool:
	if rec.first < 0 or rec.first > cycle or rec.last > floori((epoch - Traffic.DEPARTURE) / Traffic.PERIOD):
		return false
	if (rec.last >= 0) != (rec.runs > 0) or (rec.last >= 0) == (rec.result == "none") or rec.runs > maxi(0, rec.last - rec.first + 1):
		return false
	if rec.deaths > cycle - rec.first + 1 or rec.by_player > rec.killed or (rec.killed >= 0) != (rec.deaths > 0):
		return false
	if rec.killed == cycle and Traffic.Havens.port_for(region) < 0 and Traffic._phase(region, epoch) < Traffic.APPROACH:
		return false
	if rec.runs != rec.delivered + rec.destroyed or rec.escort_lost > rec.runs or rec.robbed + rec.saved > rec.delivered:
		return false
	if rec.runs > 0 and not Traffic._historical_lane(region):
		return false
	if rec.runs == 0 and rec.deaths == 0 and rec.last_call < 0:
		return false
	if rec.last >= 0 and ((rec.result == "guard") != (rec.helped == rec.last) or (rec.result in ["loot", "stopped"]) != (rec.last_robbed == rec.last)):
		return false
	if rec.result == "loot" and rec.sold < rec.last_stolen or rec.result == "stopped" and (rec.killed < rec.last or rec.sold > rec.taken - rec.last_stolen):
		return false
	if rec.last_call >= 0 and (rec.last_call <= rec.first or (rec.last_call == cycle and Traffic._phase(region, epoch) < Traffic.APPROACH)):
		return false
	if rec.taken < rec.robbed or rec.taken > 4 * rec.robbed or rec.sold > rec.taken or rec.last_stolen > mini(4, rec.taken):
		return false
	if rec.called > rec.saved or rec.last_tonnes > mini(4096, rec.delivered_t) or rec.delivered_t > rec.delivered * 4096:
		return false
	if (rec.result == "lost") != (rec.wreck == rec.last and rec.last >= 0) or (rec.last_stolen > 0) != (rec.result in ["loot", "stopped"]):
		return false
	for field: String in ["last", "killed", "by_player", "last_call", "wreck", "patrol", "last_robbed", "helped"]:
		if rec[field] != -1 and rec[field] < rec.first:
			return false
	for pair: Array in [["saved", "helped"], ["destroyed","wreck"], ["robbed","last_robbed"], ["escort_lost","patrol"], ["called","last_call"]]:
		if (rec[pair[0]] > 0) != (rec[pair[1]] >= 0) or (pair[0] != "called" and rec[pair[1]] > rec.last):
			return false
	return true


func _can_call(sim: RefCounted, rec: Dictionary, cycle: int) -> bool:
	if rec.called >= rec.saved or rec.last_call >= cycle or not friendly(sim.system_id, cycle):
		return false
	if not Traffic.airborne(sim) or not sim.ambient.in_danger(sim):
		return false
	if sim.ambient._support_local(sim.system_id, cycle):
		return false
	var enemy: Dictionary = sim.ambient.status(sim)
	var patrol := Traffic._by_role(sim.ambient.contacts(sim), "patrol")
	return not patrol.is_empty() and enemy.danger and patrol.hull > 0.0 \
		and Vector3(patrol.position).distance_to(enemy.position) <= Traffic.BEAM_RANGE \
		and sim.combat_line_clear(patrol.position, enemy.position)


func act(sim: RefCounted, action: String) -> bool:
	if action in ROLES and (action == "raider" or Traffic.Havens.port_for(sim.system_id) < 0):
		_selected = action
		return true
	if action == "watch":
		if _watch >= 0:
			_watch = -1
			sim._announce("operation_progress", "Канал конвоя отключён.")
			return true
		if not Traffic._historical_lane(sim.system_id) or Traffic._anchor(sim) < 0:
			return false
		_watch = int(sim.system_id)
		sim._announce("operation_progress", "После отлёта вы продолжите следить за конвоем в %s." % Catalog.system(_watch).name)
		return true
	if action != "call_escort":
		return false
	var cycle := Traffic._cycle(sim.system_id, sim.orbit_time)
	var rec: Dictionary = _books.get(str(sim.system_id), EMPTY)
	if not _can_call(sim, rec, cycle):
		return false
	sim.ambient.cover(sim, cycle)
	rec.called += 1
	rec.last_call = cycle
	sim._announce("operation_progress", "Эскорт узнал ваш корабль и открывает огонь по рейдеру.")
	return true


func _feed() -> String:
	if _watch < 0:
		return ""
	var record: Dictionary = _books.get(str(_watch), EMPTY)
	return "Канал %s · рейсов %d · потерь %d · похищено %d т." % [Catalog.system(_watch).name, record.runs, record.destroyed, record.taken]


func status(sim: RefCounted) -> Dictionary:
	var region := int(sim.system_id)
	var actions: Array[Dictionary] = []
	var page := {"title":"Пилоты · " + str(Catalog.system(region).name), "text":"В этой системе нет регулярного конвоя.",
		"hint":"Пилотов торгового каравана можно встретить, например, в Sol.", "actions":actions}
	if _watch >= 0:
		actions.append({"id":"watch", "name":"Отключить", "enabled":true})
		page.hint = _feed()
	if Traffic._anchor(sim) < 0:
		return page
	var cycle := Traffic._cycle(region, sim.orbit_time)
	var rec: Dictionary = _books.get(str(region), EMPTY)
	var haven := Traffic.Havens.port_for(region) >= 0
	var role := "raider" if haven else _selected
	var pilot := profile(region, role, cycle)
	for choice: String in ROLES:
		if not haven:
			actions.append({"id":choice, "name":CALLINGS[choice], "enabled":role != choice})
	if _watch < 0 and Traffic._historical_lane(region):
		actions.append({"id":"watch", "name":"Следить", "enabled":true})
	var phase := Traffic._phase(region, sim.orbit_time)
	var next := ceili((Traffic.PERIOD - phase) if haven else (Traffic.PERIOD - phase + Traffic.APPROACH if phase >= Traffic.DEPARTURE else maxf(0, Traffic.APPROACH - phase)))
	page.title = "%s · %s · %s" % [CALLINGS[role], pilot.name, pilot.registration]
	var body := "Система %s · выслуга %d смен" % [Catalog.system(region).name, pilot.shifts]
	if Traffic._historical_lane(region):
		var fit := Traffic.Npc.plan(region, maxi(0, cycle), role)
		body += " · " + str(fit.name)
	if pilot.generation > 0:
		body += " · замена № %d" % pilot.generation
	match role:
		"trader":
			body += "\nЛиния · доставлено %d т за %d рейсов. Потеряно судов %d." % [rec.delivered_t, rec.delivered, rec.destroyed]
			if Traffic._historical_lane(region):
				body += "\nГруз рейса · " + Economy.good_name(cargo(region, cycle))
		"patrol":
			body += "\nПод охраной · %d рейсов. Удалось провести без грабежа %d. Вместе с вами %d." % [rec.runs, rec.delivered - rec.robbed, rec.saved]
		"raider":
			body += "\nНа линии сбито %d рейдеров." % rec.deaths
			if not haven:
				body += " Нападений с добычей %d. Захвачено %d т, увезено на базы %d т." % [rec.robbed, rec.taken, rec.sold]
			if rec.killed >= 0 and rec.killed == cycle:
				body += "\nКорабль уничтожен. Ожидается замена."
			elif wary(region, cycle):
				body += "\nУзнаёт ваш корабль и ведёт огонь осторожнее."
	page.text = body
	var hint := "Следующий выход через %d с." % next if next > 0 else "Рейдер в зоне конвоя. Запросите данные по связи."
	if rec.killed >= 0 and rec.killed == cycle:
		hint = "Новый пилот приступит к службе через %d с." % ceili(Traffic.PERIOD - phase)
	elif haven:
		hint = "Засада на подходе к пиратской базе. Вблизи дока действует зона безопасности."
	if friendly(region, cycle):
		hint += " Вы знакомы с эскортом. Можно запросить прикрытие в бою." if rec.saved > rec.called else " Знакомый эскорт реагирует быстрее."
		actions.append({"id":"call_escort", "name":"Прикрытие · %d" % (rec.saved - rec.called),
			"enabled":_can_call(sim, rec, cycle)})
	if _watch >= 0:
		hint = _feed() + " " + ("Эскорт готов помочь." if friendly(region, cycle) else hint)
	page.hint = hint
	return page

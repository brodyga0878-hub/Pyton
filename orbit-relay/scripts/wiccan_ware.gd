extends RefCounted
## Old Curie to Ghandi. FFE modules 6/72/73/75, D1699 messages 458–463.
## The race has a local, deterministic field: no per-frame random draws,
## and a time jump across a finish has the same result as waiting there.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ground := preload("res://scripts/ground_port.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Papers := preload("res://scripts/periodicals.gd")
const DOS := preload("res://scripts/dos_outfitting.gd")
const Ships := preload("res://scripts/ship_systems.gd")
const Identity := preload("res://scripts/dos_identity.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")

const OLD_CURIE := 1764891136 # Gateway / Hope, row 8
const GHANDI := 1764890786 # Alioth / Wicca's World, row 25
const RIVALS := 49
const MODELS := [23, 24, 25, 33, 38, 48] # Gazette 248, FFE model IDs
const MAX_CREDITS := 1000000000
const CALENDAR_MARGIN := 1400.0
const CLOSE_MARGIN := 500.0
const DOS_DAY := 86400
const ROUTE_DAY := 16.0
const CLIMB := 8.0
const APPROACH := 14.0
const START_REPORT := {"frontier": 247, "dispatch": 248, "navigation": 249, "cargo": 250}
const RESULT_REPORT := {"frontier": 251, "dispatch": 252, "navigation": 253, "cargo": 254}

var _entry := {}
var _result := {}
var _field: Array[Dictionary] = []
var _leader_arrived := false


# In the DOS program register 56 holds the first prize. Field 65 truncates
# hundredths of that amount. This simulation's account stores whole credits.
func _prize() -> int:
	return Press._race_prize(String(_entry.pilot).hash())


func _make_field(entry: Dictionary) -> Array[Dictionary]:
	var pilots: Array[Dictionary] = []
	var origin := Catalog.system_of_site(OLD_CURIE)
	var goal := Catalog.system_of_site(GHANDI)
	var distance := Catalog.jump_distance(origin, goal, entry.legacy)
	var names := {entry.pilot: true, "Justine Time": true}
	var registrations := {}
	var epoch := float(entry.at)
	var a := String(entry.pilot).hash()
	var b := ("Wiccan Ware|" + String(entry.pilot)).hash()
	for number in range(RIVALS):
		# Take a private F1476 sequence. Never advance the game's shared generator.
		var seed_value := ((a << 16) | (a >> 16)) & 0xffffffff
		a = (a + b) & 0xffffffff
		b = seed_value
		var pilot := Identity.pilot(seed_value)
		var registration := Identity.registration(seed_value)
		while names.has(pilot) or registrations.has(registration):
			seed_value = (seed_value + 0x9e3779b9) & 0xffffffff
			pilot = Identity.pilot(seed_value)
			registration = Identity.registration(seed_value)
		names[pilot] = true
		registrations[registration] = true
		var model: int = MODELS[number % MODELS.size()]
		# RIG's reporter is explicitly aboard Cobra Mk III in article 250.
		# Her own report in 254 confirms she survived but did not win.
		if number == RIVALS - 1:
			model = 38
			pilot = "Justine Time"
			registration = "WE O U 1"
		var ship := DOS.ship(model)
		var jump := DOS.jump(model, ship.drive, distance)
		var departure := epoch + number * 0.6
		var transit := maxf(1.0, ceilf(jump.time / 8192.0))
		var arrival := departure + CLIMB + transit
		# Use the DOS 27-day horizon and 0..259199 second random offset
		# to seed the mobile course. The scaled approach depends on the
		# pilot's pace and actual drive, with late traffic held at Ghandi.
		var roll := ((seed_value >> 16) | (seed_value << 16)) & 0xffffffff
		var horizon := 27 * DOS_DAY - roll % (3 * DOS_DAY)
		var pace := 1.0 + ((seed_value >> 8) % 93) / 100.0
		var course := (horizon * ROUTE_DAY / DOS_DAY - 30.0) * pace
		pilots.append({"number": number + 1, "pilot": pilot, "registration": registration,
			"ship": ship.name, "model": model, "fuel": int(jump.fuel), "departure": departure,
			"arrival": arrival, "finish": arrival + course})
	pilots.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.finish < b.finish if a.finish != b.finish else a.number < b.number)
	if pilots.front().number == RIVALS:
		var reporter: Dictionary = pilots.pop_front()
		pilots.insert(1, reporter)
	var next := 0.0
	for pilot in pilots:
		# Use an exact binary fraction so ties and the closing instant
		# survive a JSON round trip even at the boundary.
		pilot.finish = maxf(snappedf(pilot.finish, 1.0 / 256.0), next)
		next = pilot.finish + 2.5
	return pilots


func _at_origin(sim: RefCounted) -> bool:
	return sim.docked == OLD_CURIE and sim.system_id == Catalog.system_of_site(OLD_CURIE) \
		and sim.station_services_available() and not sim._escape.active and sim.jump_seconds_left <= 0.0 \
		and sim.orbit_time <= Calendar.MAX_EPOCH - CALENDAR_MARGIN and Identity.Names._load()


func _cutoff() -> float:
	return float(_field.front().finish) + CLOSE_MARGIN


func deadline() -> float:
	if _entry.is_empty() or not _result.is_empty():
		return INF
	return _cutoff() if _leader_arrived else float(_field.front().finish)


func _rank(at: float) -> int:
	var rank := 1
	for pilot in _field:
		if at < pilot.finish:
			break
		rank += 1
	return rank


func _win() -> bool:
	return not _result.is_empty() and _result.outcome == "first"


func reputation() -> int:
	return int(_win())


func _winner_at() -> float:
	if _win():
		return float(_result.at)
	return float(_field.front().finish) if _leader_arrived else INF


func _due() -> int:
	if _result.is_empty():
		return 0
	match _result.outcome:
		"first": return _prize()
		"placed": return floori(_prize() / 100.0)
	return 0


func _outcome(at: float) -> String:
	if at >= _cutoff():
		return "late"
	return "first" if _rank(at) == 1 else "placed"


func _pending() -> bool:
	return _result.has("held") and not _result.has("collected")


func _payable(sim: RefCounted) -> bool:
	return sim.station_services_available() and sim.credits <= MAX_CREDITS - _due()


# No guesses about the winner before the first ship docks. Preserve the
# finishing ship's identity even after pilot trades or changes equipment.
func press_vars() -> Dictionary:
	if _entry.is_empty():
		return {}
	var fields := {63: _prize(), 65: floori(_prize() / 100.0)}
	if _win():
		var model := int(_result.model)
		var ship: String = DOS.STORY_NAMES.get(model, DOS.ship(model).get("name", ""))
		if model < 0:
			ship = Ships.profile(_result.hull).name
		fields[61] = _entry.pilot
		fields[62] = ship
		fields[64] = Identity.registration(("%s|%s" % [_entry.pilot, ship]).hash())
	elif _leader_arrived:
		var leader: Dictionary = _field.front()
		fields[61] = leader.pilot
		fields[62] = leader.ship
		fields[64] = leader.registration
	if not _result.is_empty() and _result.outcome == "placed":
		fields["Nu:2-49"] = _rank(_result.at) - 1
	return fields


func status(sim: RefCounted) -> Dictionary:
	var actions: Array[Dictionary] = []
	var at := float(sim.orbit_time)
	var row := {"title": "Wiccan Ware · «Жизнь на краю»", "stage": "offer", "site": OLD_CURIE,
		"text": "В Old Curie на планете Hope получите запись Jjagged Bbanner. Отсчёт начнётся сразу. Финиш в порту Ghandi системы Alioth.",
		"hint": "Сначала заправьтесь. Запись не занимает места в трюме.", "time": 0.0, "lock": false,
		"reward": Press._race_prize(Press._pilot(sim).hash()), "actions": actions, "voice": 458, "vars": press_vars()}
	if _entry.is_empty():
		actions.append({"id": "enter", "name": "Получить копию", "enabled": _at_origin(sim)})
		return row
	var amount := _due()
	var now := at if _result.is_empty() else float(_result.at)
	var rank := _rank(now)
	row.rank = rank
	row.first_at = _field.front().finish
	row.closes_at = _cutoff()
	row.site = GHANDI
	row.reward = amount
	if _result.is_empty():
		row.stage = "race"
		row.voice = 459 if sim.docked == OLD_CURIE else 460
		row.reward = floori(_prize() / 100.0) if _leader_arrived else _prize()
		row.time = maxf(0.0, deadline() - now)
		row.text = "Доставьте запись в Ghandi на Wicca's World. После посадки передача пройдёт автоматически."
		row.hint = "До прибытия первого соперника. Обновите курс после прыжка."
		if _leader_arrived:
			row.hint = "Финишировали %d из %d. Успейте забрать утешительный приз." % [rank - 1, RIVALS]
		if sim.system_id == Catalog.system_of_site(GHANDI) and not _leader_arrived:
			row.hint = "Вы пока лидируете. Выберите курс на Ghandi и включите автопилот."
		actions.append({"id": "quit_race", "name": "Сойти с гонки", "enabled": sim.jump_seconds_left <= 0.0})
		return row
	row.site = -1
	row.stage = "done_" + str(_result.outcome)
	row.hint = "Время гонки · %d мин %02d с" % [floori((now - _entry.at) / 60.0), floori(now - _entry.at) % 60]
	match _result.outcome:
		"retired":
			row.voice = -1
			row.text = "Вы сошли с дистанции. Организаторы отозвали вашу копию записи."
		"late":
			row.voice = 463
			row.text = "Гонка завершена. Первое место занял пилот %s на %s." % [row.vars[61], row.vars[62]]
		"first", "placed":
			row.voice = 461 if _win() else 462
			row.text = "Первое место! Запись доставлена в Ghandi. Репутация +1." if _win() else \
				"Ваше место — %d из 50. Раньше всех финишировал пилот %s." % [rank, row.vars[61]]
			if _pending():
				row.stage = "claim"
				row.hint = "Приз зарезервирован. Освободите место на счёте и обратитесь в любой порт."
				actions.append({"id": "collect", "name": "Забрать приз", "enabled": _payable(sim)})
			else:
				row.hint += " · Получено %d кр." % amount
	return row


func act(sim: RefCounted, action: String) -> bool:
	match action:
		"follow":
			if not _result.is_empty() or sim.jump_seconds_left > 0.0 or sim._escape.active:
				return false
			var goal := OLD_CURIE if _entry.is_empty() else GHANDI
			sim.cartography.mark_discovered(Catalog.system_of_site(goal), sim.orbit_time)
			if sim.system_id == Catalog.system_of_site(goal):
				return sim.select_target(goal)
			return sim._turner._follow(sim, goal)
		"enter":
			if not _entry.is_empty() or not _at_origin(sim):
				return false
			_entry = {"pilot": Press._pilot(sim), "legacy": sim.legacy_galaxy(), "at": sim.orbit_time}
			_field = _make_field(_entry)
			sim.cartography.mark_discovered(Catalog.system_of_site(GHANDI), sim.orbit_time)
			sim._announce("operation_progress", "Старт Wiccan Ware. Запись на борту. Курс на Ghandi в Alioth.")
		"quit_race":
			if _entry.is_empty() or not _result.is_empty() or sim.jump_seconds_left > 0.0:
				return false
			_retire(sim)
		"collect":
			if not _pending() or not _payable(sim):
				return false
			sim.credits += _due()
			_result["collected"] = sim.orbit_time
			sim._announce("operation_paid", "Приз Wiccan Ware · %d кр." % _due())
		_:
			return false
	return true


func _retire(sim: RefCounted) -> void:
	_result = {"outcome": "retired", "at": sim.orbit_time}
	sim._announce("operation_progress", "Вы сошли с дистанции Wiccan Ware.")


func advance(sim: RefCounted) -> void:
	if _entry.is_empty():
		return
	var now := float(sim.orbit_time)
	if not _leader_arrived and now >= _field.front().finish:
		_leader_arrived = true
		if _result.is_empty() and now < _cutoff():
			sim._announce("operation_progress", "%s первым прибыл в Ghandi. За доставку ещё положен утешительный приз." % _field.front().pilot)
	if not _result.is_empty():
		return
	if now >= _cutoff():
		_result = {"outcome": "late", "at": _cutoff()}
		sim._announce("operation_progress", "В Ghandi закрыли финиш Wiccan Ware.")
		return
	if sim._escape.active:
		_retire(sim)
		return
	if sim.docked != GHANDI or sim.system_id != Catalog.system_of_site(GHANDI) or now <= _entry.at:
		return
	_result = {"at": now, "outcome": _outcome(now)}
	if _win():
		_result["model"] = sim.ship.dos_model
		_result["hull"] = sim.ship.hull_id
	var amount := _due()
	if amount == 0:
		sim._announce("operation_progress", "Все соперники уже в Ghandi. Запись доставлена без приза.")
	elif sim.credits > MAX_CREDITS - amount:
		_result["held"] = int(sim.credits)
		sim._announce("operation_progress", "Приз Wiccan Ware зарезервирован. Освободите место на счёте.")
	else:
		sim.credits += amount
		sim._announce("operation_paid", "Wiccan Ware · место %d из 50. Начислено %d кр." % [_rank(now), amount])


func enrich(sim: RefCounted, feed_id: String, edition: Dictionary) -> void:
	if _entry.is_empty() or edition.is_empty() or not START_REPORT.has(feed_id):
		return
	var feed: Dictionary = Papers.FEEDS[feed_id]
	var at := float(edition.published_at)
	var index := Papers._index(feed, at)
	var before := Papers._epoch(feed, index - 1) if index > 0 else -1.0
	for finish: bool in [false, true]:
		var instant := _winner_at() if finish else float(_entry.at)
		if instant <= before or instant > at:
			continue
		var number := int(RESULT_REPORT[feed_id] if finish else START_REPORT[feed_id])
		var item := Press.article(number)
		var ctx := Press._context(sim)
		ctx.vars = press_vars() if finish else {}
		ctx.epoch = instant
		edition.articles.push_front({"id": "wiccan-%d" % number, "title": Press.render(item[1], number, ctx),
			"source": "%s · Wiccan Ware · DOS №%d" % [edition.title, number], "action": "",
			"related_available": false, "text": Press.render(item[2], number, ctx)})


# Project only the local climb or final. Off-screen entries use the same
# start, transit and docking instants as the rendered ones, including in ZIP.
func contacts(sim: RefCounted) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if _entry.is_empty() or sim.jump_seconds_left > 0.0:
		return rows
	var age := float(sim.orbit_time) - float(_entry.at)
	var departure: bool = sim.system_id == Catalog.system_of_site(OLD_CURIE)
	if departure and age > RIVALS * 0.6 + CLIMB:
		return rows
	if not departure and (sim.system_id != Catalog.system_of_site(GHANDI) \
			or sim.orbit_time < _field.front().finish - APPROACH or sim.orbit_time > _field.back().finish):
		return rows
	var site := OLD_CURIE if departure else GHANDI
	var deck: Vector3 = sim.docking_position(site)
	if sim.position.distance_squared_to(deck) > 2500.0 * 2500.0:
		return rows
	var axes := Ground.basis(site, sim.orbit_time)
	var drift: Vector3 = sim.surface_velocity(site, deck)
	for pilot in _field:
		var left := float(sim.orbit_time - pilot.departure if departure else pilot.finish - sim.orbit_time)
		var duration := CLIMB if departure else APPROACH
		if left < 0.0 or left > duration:
			continue
		var angle := float(pilot.number) * 2.39996323
		var side := (axes.x * cos(angle) + axes.y * sin(angle))
		var track := axes.z + side * 0.65
		var along := 6.0 * left + 1.8 * left * left
		var v := track * (6.0 + 3.6 * left) * (1.0 if departure else -1.0)
		var at := deck + axes.z * 16.0 + side * 22.0 + track * along
		rows.append({"id": "wiccan-%d" % pilot.number, "role": "trader", "hostile": false,
			"position": at, "velocity": drift + v, "forward": v.normalized(),
			"hull": 100.0, "name": "%s · %s" % [pilot.registration, pilot.ship],
			"pilot": pilot.pilot, "phase": "departing" if departure else "landing",
			"model": pilot.model, "fuel": pilot.fuel if departure else 0})
		if rows.size() >= 6:
			break
	return rows


func snapshot() -> Dictionary:
	if _entry.is_empty():
		return {}
	var saved := {"entry": _entry.duplicate()}
	if not _result.is_empty():
		saved["result"] = _result.duplicate()
	return saved


static func _number(x: Variant, low: float, high: float) -> bool:
	return (x is int or x is float) and is_finite(float(x)) and x >= low and x <= high


static func _integer(x: Variant, low: int, high: int) -> bool:
	return _number(x, low, high) and float(x) == floorf(x)


func _read_state(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or raw.size() != 1 + int(raw.has("result")) or not raw.get("entry") is Dictionary:
		return false
	var entry: Dictionary = raw.entry
	if entry.size() != 3 or not entry.get("pilot") is String or not entry.get("legacy") is bool \
			or not _number(entry.get("at"), 0.0, minf(epoch, Calendar.MAX_EPOCH - CALENDAR_MARGIN)):
		return false
	var pilot: String = entry.pilot
	if pilot.is_empty() or pilot != pilot.strip_edges() or pilot.length() > 23 or not Identity.Names._load():
		return false
	for i in range(pilot.length()):
		if pilot.unicode_at(i) < 32 or pilot.unicode_at(i) > 126:
			return false
	_entry = {"pilot": pilot, "at": float(entry.at), "legacy": entry.legacy}
	_field = _make_field(_entry)
	_leader_arrived = epoch >= _field.front().finish
	if not raw.has("result"):
		return epoch < _cutoff()
	if not raw.result is Dictionary:
		return false
	var result: Dictionary = raw.result
	if not _number(result.get("at"), _entry.at, epoch) or result.at > _cutoff():
		return false
	if result.get("outcome") == "retired":
		if result.size() != 2 or result.at >= _cutoff():
			return false
	else:
		if result.at <= _entry.at or result.get("outcome") != _outcome(result.at):
			return false
		var size := 2
		if result.outcome == "first":
			size += 2
			if not result.get("hull") is String or Ships.profile(result.hull).is_empty() or not _integer(result.get("model"), -1, 71):
				return false
			if result.model >= 0 and DOS.shell_id(result.model) != result.hull:
				return false
		if result.has("held"):
			size += 1
			var amount := _prize() if result.outcome == "first" else floori(_prize() / 100.0)
			if result.outcome == "late" or not _integer(result.held, MAX_CREDITS - amount + 1, MAX_CREDITS):
				return false
			if result.has("collected"):
				size += 1
				if not _number(result.collected, result.at, epoch):
					return false
		if result.size() != size:
			return false
	_result = result.duplicate()
	for key: String in ["model", "held"]:
		if _result.has(key):
			_result[key] = int(_result[key])
	return true


func restore(raw: Variant, epoch: float) -> bool:
	var candidate := new()
	if not candidate._read_state(raw, epoch):
		return false
	_entry = candidate._entry
	_result = candidate._result
	_field = candidate._field
	_leader_arrived = candidate._leader_arrived
	return true

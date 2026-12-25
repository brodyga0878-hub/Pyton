extends RefCounted
## Bilateral services are an extension of the existing barter flights.
## Only an unloaded, hive-to-human consignment can supply a joint depot.
const C := preload("res://scripts/sector_catalog.gd")
const D := preload("res://scripts/thargoid_diplomacy.gd")
const E := preload("res://scripts/port_economy.gd")
const Fronts := preload("res://scripts/faction_fronts.gd")
const TIERS := ["Обмен", "Лаборатория", "Ангар эскорта", "Консульство"]
const COST := [1, 2, 3]
const REVIEW := 6
const PROTECTION := 8
const COOLDOWN := 12
const REWARD := 2
const STORAGE := 12
const IDLE := "idle"
const RESULTS := [IDLE, "build", "watch", "medical", "peace", "aid", "escort", "claimed"]
const COUNTS := ["level", "clinics", "mediated", "watches", "relief", "patrol", "claimed", "losses",
	"received", "until", "ready", "request", "last", "serial"]
var _rows := [_blank(), _blank()]
var _clock := 0
var _selected := -1


static func _blank() -> Dictionary:
	return {"level":0, "clinics":0, "mediated":0, "watches":0, "relief":0, "patrol":0, "claimed":0,
		"losses":0, "received":0, "until":0, "ready":0, "request":0, "last":0, "serial":0, "result":IDLE}


static func _reserve(row: Dictionary) -> int:
	# Production uses 1+2+3 units to unlock the three permanent buildings.
	var level := int(row.level)
	return int(row.received) - level * (level + 1) / 2 - int(row.watches) - int(row.mediated) \
		- int(row.clinics) - REWARD * int(row.claimed)


static func _set_result(row: Dictionary, tick: int, code: String) -> void:
	row.last = tick
	row.result = code


func protecting(id: int, tick: int) -> bool:
	return id in [0, 1] and tick > 0 and int(_rows[id].until) >= tick


func receive(sim: RefCounted, id: int, serial: int) -> void:
	# Diplomacy calls once when all three tonnes have reached the terminal.
	# Divert one to development, or two to a waiting delivery contract.
	if id not in [0, 1] or serial < 2 or serial % 2:
		return
	var row: Dictionary = _rows[id]
	if serial <= row.serial:
		return
	var pending: bool = row.request > 0 and row.serial <= row.request and serial > row.request
	if not pending and sim.thargoids.level(D.HUB) < 3:
		return
	var quantity := mini(STORAGE - _reserve(row), REWARD if pending else 1)
	if quantity == 0 and pending:
		# A full depot already has the stock. The return still confirms the
		# contract; nothing else is removed from the port inventory.
		row.serial = serial
	elif quantity > 0 and sim.market.change_stock(D.HUMAN[id], D.RETURN[id], -quantity):
		row.received += quantity
		row.serial = serial


static func _eligible_level(civ: RefCounted, id: int) -> int:
	# Alternate the six existing hive cities between the two agreements.
	var count := 0
	for i in range(id, civ.levels.size(), 2):
		if civ.levels[i] == 3:
			count += 1
	return count


func advance(sim: RefCounted, tick: int) -> void:
	if tick <= _clock or sim.thargoids.level(D.HUB) < 2:
		return
	_clock = tick
	for id in 2:
		var row: Dictionary = _rows[id]
		var treaty: Dictionary = sim.diplomacy._rows[id]
		var losses := int(treaty.lost + treaty.robbed)
		var fresh := losses > int(row.losses)
		row.losses = losses
		# Never spend resources already promised to a pilot.
		var free := _reserve(row) - (REWARD if row.request > 0 else 0)
		if free <= 0:
			continue
		if row.level >= 2 and fresh and treaty.guard == 0 and not protecting(id, tick):
			row.watches += 1
			row.until = tick + PROTECTION
			_set_result(row, tick, "watch")
			continue
		if row.level == 3 and (treaty.war > 0 or treaty.blockade > 0) and treaty.cooldown == 0:
			row.mediated += 1
			sim.diplomacy.council_relief(sim, id, true)
			_set_result(row, tick, "peace")
			continue
		if tick % REVIEW != 0:
			continue
		var limit := _eligible_level(sim.thargoids, id)
		if row.level < limit:
			if free >= COST[row.level] and treaty.score >= D.TREATY_AT and not treaty.ceasefire and not treaty.war:
				row.level += 1
				_set_result(row, tick, "build")
			continue
		# Preserve enough for the next city. A lab replenishes the actual
		# human market when there is a shortage, never beyond its capacity.
		var stock := int(sim.market.stock(D.HUMAN[id], "medical"))
		if row.level > 0 and free >= 4 and stock < 30 and sim.market.change_stock(D.HUMAN[id], "medical", 2):
			row.clinics += 1
			_set_result(row, tick, "medical")


func _current(sim: RefCounted) -> int:
	if _selected in [0, 1]:
		return _selected
	var local := D.HUMAN.find(sim.docked)
	if local >= 0:
		return local
	for id in 2:
		if _rows[id].request or sim.diplomacy.contested(D.HUB + id):
			return id
	return 0


static func _button(id: String, title: String, enabled := true) -> Dictionary:
	return {"id":id, "name":title, "enabled":enabled}


func _options(sim: RefCounted, id: int) -> Dictionary:
	var row: Dictionary = _rows[id]
	var treaty: Dictionary = sim.diplomacy._rows[id]
	var local: bool = sim.docked == D.HUMAN[id] and sim.station_services_available()
	var stationed: bool = local or (C.is_thargoid_port(sim.docked) and sim.thargoids.trust > 0 and sim.station_services_available())
	var ready: bool = stationed and sim.thargoids.level(D.HUB) >= 2 and sim.diplomacy._seen > 0 and row.ready <= _clock and row.request == 0
	var useful: bool = sim.diplomacy.contested(D.HUB + id) or treaty.score < 100
	var arrived: bool = row.request > 0 and row.serial > row.request and _reserve(row) >= REWARD
	return {"aid":ready and useful and sim.mining.cargo_amount("medical") > 0,
		"shield":ready and row.until <= _clock and treaty.guard == 0 and sim.mining.cargo_amount("alloys") > 0,
		"arrived":arrived, "claim":local and arrived and sim.mining.free_capacity() >= REWARD,
		"route":sim.docked != D.HUMAN[id] and not sim._escape.active and sim.jump_seconds_left <= 0 and not sim._departure_requested}


func act(sim: RefCounted, action: String) -> bool:
	var id := _current(sim)
	if action == "hive_next":
		_selected = 1 - id
		return true
	var row: Dictionary = _rows[id]
	var flags := _options(sim, id)
	if action == "hive_route":
		return flags.route and sim._route_to_expedition_sponsor(D.HUMAN[id])
	if action == "hive_claim":
		if not flags.claim or not sim.mining.insert_cargo(D.RETURN[id], REWARD):
			return false
		row.claimed += 1
		row.request = 0
		_set_result(row, _clock, "claimed")
		sim._announce("hive_talk", "Получено от улья · %s ×%d." % [E.good_name(D.RETURN[id]), REWARD])
		return true
	if (action != "hive_aid" or not flags.aid) and (action != "hive_shield" or not flags.shield):
		return false
	if not sim.mining.remove_cargo("medical" if action == "hive_aid" else "alloys", 1):
		return false
	if _clock == 0:
		# A pilot from the previous release can make a choice before the
		# next shift. Do not invent stocks for their earlier shipments.
		_clock = sim.diplomacy._clock
		for side in 2:
			var old: Dictionary = sim.diplomacy._rows[side]
			_rows[side].losses = old.lost + old.robbed
	if action == "hive_aid":
		sim.diplomacy.council_relief(sim, id, false)
		row.relief += 1
		_set_result(row, _clock, "aid")
		sim._announce("hive_talk", "Помощь доставлена. Отношения с ульем улучшились.")
	else:
		row.patrol += 1
		row.until = _clock + PROTECTION
		_set_result(row, _clock, "escort")
		sim._announce("hive_guard", "Дроны защитят коридор на восемь смен.")
	_selected = id
	# Accept the first return flight still on its way, including a delayed one.
	var treaty: Dictionary = sim.diplomacy._rows[id]
	row.request = maxi(1, int(treaty.sent) - int(treaty.due != 0))
	row.ready = _clock + COOLDOWN
	return true


static func _summary(row: Dictionary) -> String:
	match row.result:
		"build": return "Улей открыл новый объект · " + str(TIERS[row.level])
		"watch": return "После потери груза улей направил дронов."
		"medical": return "Лаборатория передала в порт 2 т медикаментов."
		"peace": return "Консульство договорилось о прекращении огня."
		"aid": return "Вы доставили помощь пострадавшим."
		"escort": return "Ваш металл пошёл на оснащение дронов."
		"claimed": return "Получен груз за помощь улью."
	return "Совет ждёт поставок из Miackce."


func status(sim: RefCounted) -> Dictionary:
	var id := _current(sim)
	var row: Dictionary = _rows[id]
	var treaty: Dictionary = sim.diplomacy._rows[id]
	var flags := _options(sim, id)
	var port := str(C.site(D.HUMAN[id]).name)
	var label := str(E.good_name(D.RETURN[id]))
	var phase := str(sim.diplomacy._phase(treaty))
	var detail := "%s ↔ Miackce · %s · отношения %+d" % [port, phase, treaty.score]
	detail += "\nГородов-ульев %d/6 · %s · запас %d т" % [sim.thargoids.levels.count(3), TIERS[row.level], _reserve(row)]
	var hint := "Медикаменты дадут +15 к отношениям и помогут заключить перемирие. Сплавы дадут охрану на 8 смен."
	if treaty.war:
		hint = "Медикаменты остановят войну. Сплавы дадут дронам 8 смен защиты границы и перевозок."
	if sim.thargoids.level(D.HUB) < 2:
		hint = "Сначала таргоиды построят верфь в Miackce. Смена длится 5 игровых минут."
	elif row.request > 0:
		hint = "В порту «%s» заберите %s ×2. Освободите 2 т в трюме." % [port, label] if flags.arrived else \
			"Ваша награда · %s ×2. Дождитесь обратного рейса в порт «%s». При ограблении улей отправит следующий груз." % [label, port]
	elif row.ready > _clock:
		hint = "Следующий совместный заказ через %d мин. игрового времени." % ((row.ready - _clock) * 5)
	elif sim.docked != D.HUMAN[id] and not (C.is_thargoid_port(sim.docked) and sim.thargoids.trust > 0):
		hint = "Нужен порт «%s» или док таргоидов с доверием от 1. Привезите 1 т медикаментов или сплавов." % port
	else:
		hint += " Награда · %s ×2." % label
	var lines := ["Доставок %d · потерь %d · смен охраны %d · выпущено лекарств %d т" % [
		treaty.delivered, row.losses, maxi(treaty.guard, int(row.until) - _clock), int(row.clinics) * 2], _summary(row)]
	var actions := [_button("hive_next", "Другой договор"), _button("hive_route", "К порту", flags.route)]
	if row.request > 0:
		actions.append(_button("hive_claim", "Получить 2 т", flags.claim))
	else:
		actions.append(_button("hive_aid", "Помощь · 1 т", flags.aid))
		actions.append(_button("hive_shield", "Сплавы · 1 т", flags.shield))
	return {"title":"Совет ульев · " + Fronts.faction_name(id), "text":detail, "lines":lines, "hint":hint, "actions":actions}


func snapshot() -> Dictionary:
	return {} if _clock == 0 else {"clock":_clock, "rows":_rows.duplicate(true)}


func restore(data: Variant, epoch: float, _network: RefCounted, _known: Array) -> bool:
	if not data is Dictionary:
		return false
	if data.is_empty():
		return true
	if data.size() != 2 or not D._int(data.get("clock"), 1, floori(epoch / E.SUPPLY_INTERVAL)) \
			or not data.get("rows") is Array or data.rows.size() != 2:
		return false
	_clock = int(data.clock)
	for id in 2:
		var raw: Variant = data.rows[id]
		if not raw is Dictionary or raw.size() != _rows[id].size() or raw.get("result") not in RESULTS:
			return false
		var row: Dictionary = _rows[id]
		row.result = raw.result
		for field: String in COUNTS:
			if not D._int(raw.get(field), 0, 2 * _clock + COOLDOWN):
				return false
			row[field] = int(raw[field])
		if row.level >= TIERS.size() or row.last > _clock or row.until > _clock + PROTECTION or row.ready > _clock + COOLDOWN:
			return false
		if row.relief + row.patrol != row.claimed + int(row.request > 0) or row.relief + row.patrol > 1 + _clock / COOLDOWN:
			return false
		if _reserve(row) < 0 or _reserve(row) > STORAGE or row.serial % 2 or row.received > row.serial:
			return false
		if (row.last == 0) != (row.result == IDLE) or (row.until > 0) != (row.patrol + row.watches > 0) \
				or (row.ready > 0) != (row.relief + row.patrol > 0) or (row.serial == 0) != (row.received == 0):
			return false
		if row.clinics + row.level > _clock / REVIEW or (row.watches > 0 and row.level < 2) or (row.mediated > 0 and row.level < 3):
			return false
	return true


func compatible(civ: RefCounted, diplomacy: RefCounted) -> bool:
	if _clock == 0:
		return true
	if civ.level(D.HUB) < 2 or _clock != diplomacy._clock:
		return false
	for id in 2:
		var row: Dictionary = _rows[id]
		var treaty: Dictionary = diplomacy._rows[id]
		var finished := int(treaty.sent) - int(treaty.due != 0)
		if row.level > _eligible_level(civ, id) or row.serial > finished or row.request > maxi(1, finished):
			return false
		if row.losses != treaty.lost + treaty.robbed or row.watches > row.losses or row.received > treaty.delivered * REWARD:
			return false
	return true

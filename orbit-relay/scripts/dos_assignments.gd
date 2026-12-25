extends RefCounted
## FFE bulletin-board stories. Replay transitions to validate saves, including
## one-time payments and damaged cargo. Only one of these contracts at a time.
const C := preload("res://scripts/sector_catalog.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Papers := preload("res://scripts/periodicals.gd")
const Cal := preload("res://scripts/mission_calendar.gd")
const Arms := preload("res://scripts/combat_ordnance.gd")
const DAY := 120.0 # compressed appointment day, displayed in actual ship time
const SINGH := 1764891898
const MOORE := 1764891874
const YORKVILLE := 1764891793
const THOMPSON := 1764891792
const Identity := preload("res://scripts/dos_identity.gd")
const KEYS := ["junior", "furies", "duval", "jen", "finn", "thom", "rock", "til", "thr", "tj"]
const ORDERS := {
	"junior": {"name":"Друг Джуниора", "voice":350, "start":"pickup", "from":1764891865, "to":1764891848, "amount":2000, "cash":42, "seats":1,
		"text":"Перевезите дельфина из Fort Cousens на New California в порт Edmonds на Tracy. За травму в пути выплатят половину гонорара."},
	"furies": {"name":"Пять фурий", "voice":365, "start":"pickup", "from":1764891838, "to":1764890448, "amount":2000, "cash":44, "seats":0,
		"text":"Заберите статую в Fort O'Brien на Emerald и доставьте в Oliverport. Нужна свободная тонна. Берегите корпус после погрузки."},
	"duval": {"name":"Артефакт Дюваля", "voice":423, "start":"pickup", "from":1764890376, "to":1764890517, "amount":6000, "cash":50, "seats":0,
		"text":"Дождитесь передачи сокровища в Chekovport на Conversion. Доставьте его в Scott Town на Homeland. Нужна свободная тонна."},
	"jen": {"name":"Спасти Джен Тикку", "voice":402, "start":"pickup", "from":1764891778, "to":-1, "amount":2000, "cash":47, "seats":1,
		"text":"В назначенный срок заберите Джен из Camp Campbell на New America. Доставьте её в любой действующий порт Федерации. Нужно одно место."},
	"finn": {"name":"Двое попутчиков", "voice":288, "start":"outward", "from":SINGH, "to":MOORE, "amount":6000, "cash":34, "seats":2,
		"text":"Вылет из Singh. Доставьте двоих на Solo's Rock, вернитесь за ними и отвезите на Finn. Расчёт в конце обратного рейса."},
	"thom": {"name":"Пассажир до Thompson's Planet", "voice":338, "start":"carry", "from":-1, "to":YORKVILLE, "amount":6000, "cash":40, "seats":1,
		"text":"Доставьте пассажира на Thompson's Planet в системе Ackwada. Аванса нет. Заказчик ждёт прибытия в Yorkville."},
	"rock": {"name":"Академия Rockforth", "voice":320, "start":"strike", "from":THOMPSON, "to":-1, "amount":10000, "cash":39, "seats":0,
		"text":"Дождитесь отвлекающего манёвра на Thompson's Planet. Для залпа по академии нужны две боевые ракеты. Местные власти объявят розыск."},
	"til": {"name":"Дентара Раст", "voice":233, "start":"intercept", "from":1764891816, "to":-1, "amount":50000, "cash":20, "seats":0,
		"text":"Перехватите корабль лидера Армии освобождения Valhalla после вылета из Lowing. Оплата по возвращении. За нападение объявят розыск."},
	"thr": {"name":"Доктор Инниту", "voice":441, "start":"intercept", "from":1764890523, "to":-1, "amount":1500, "cash":10, "seats":0,
		"text":"Перехватите корабль доктора Джореба Инниту у Fort Grant на New Caledonia. Вернитесь за оплатой. За нападение объявят розыск."},
	"tj": {"name":"Военный спутник", "voice":380, "start":"silence", "from":1764891759, "to":-1, "amount":12000, "cash":55, "seats":0,
		"text":"У Gold заглушите и уничтожьте спутник. Снимите базу и вернитесь с плёнкой. Нужны военный привод и боевой ранг от 1. Спецоборудование выдаст штаб."},
}
# Keyed by operation and stage, using the original D1699 messages.
const LETTERS := {
	"junior":{"pickup":363, "carry":364, "paid":359, "partial":360, "late":362},
	"furies":{"pickup":378, "carry":379, "paid":377, "late":376},
	"duval":{"pickup":439, "carry":440, "paid":435, "late":436},
	"jen":{"pickup":421, "carry":422, "paid":419, "late":420},
	"finn":{"outward":314, "wait":315, "carry":316, "late":319},
	"thom":{"carry":344, "paid":349},
	"rock":{"strike":335, "report":330, "paid":336, "late":337},
	"til":{"intercept":251, "report":248, "paid":253},
	"thr":{"intercept":455, "report":454, "paid":456, "late":457},
	"tj":{"silence":395, "satellite":393, "photo":401, "report":401},
}
const BRIEFS := {"junior":333, "furies":343, "duval":346, "jen":345, "rock":334, "til":297, "thr":275}
const TARGET_LIFE := 360.0
const TARGET_HP := 80.0
const SECRET_SITE := 1764891759
const CONTACT_PREFIX := "ffe-target-"
const FINAL := ["paid", "partial", "failed", "cancelled"]
var active := ""
var _records := {}
var _events: Array[Dictionary] = []


func _appointment(key: String) -> float:
	var days := 7 if key == "finn" else (2 if key in ["furies", "duval"] else 10)
	return float(_records[key].start) + days * DAY


func _open_at(key: String) -> float:
	var appt := _appointment(key)
	if key == "finn":
		return appt + 56.0 * DAY
	return appt if key in ["jen", "duval", "furies", "rock", "thr", "til"] else 0.0


func _end(key: String, stage: String) -> float:
	var start := float(_records[key].start)
	var appt := _appointment(key)
	if stage in FINAL or stage == "late":
		return INF
	match key:
		"finn": return appt if stage == "outward" else appt + 84.0 * DAY
		"thom": return start + 9.0 * DAY
		"furies": return appt + (DAY if stage == "pickup" else 3.0 * DAY)
		"duval": return appt + (DAY if stage == "pickup" else 21.0 * DAY)
		"jen": return appt + (DAY if stage == "pickup" else 14.0 * DAY)
		"til", "thr": return appt + (TARGET_LIFE if stage == "intercept" else 12.0 * DAY)
		"rock": return appt + (DAY if stage == "strike" else 15.0 * DAY)
		"tj": return start + 30.0 * DAY
	return start + 14.0 * DAY


func deadline() -> float:
	return INF if active.is_empty() else _end(active, _records[active].stage)


func occupied_seats() -> int:
	if active.is_empty() or _records[active].stage not in ["outward", "carry", "late"]:
		return 0
	return ORDERS[active].seats


func tonnes() -> int:
	return int(active in ["duval", "furies"] and _records[active].stage in ["carry", "late"])


func issued(id: int) -> bool:
	if active != "tj":
		return false
	var stage: String = _records.tj.stage
	return id == 61 or (id == 9 and stage in ["silence", "satellite"]) or (id == 60 and stage == "silence")


static func _federal(site: int) -> bool:
	return C.is_port(site) and int(C.dos_policy(C.system_of_site(site)).get("allegiance_id", -1)) == 2


func _site(key: String, stage: String) -> int:
	if stage in FINAL or stage == "late":
		return -1
	if stage == "offer":
		return ORDERS[key].from
	if stage in ["outward", "wait"]:
		return MOORE
	if stage == "report":
		return _records[key].home
	if stage == "carry":
		if key == "jen":
			return C.dos_target(C.SOLAR_SYSTEM, 6)
		return SINGH if key == "finn" else ORDERS[key].to
	return ORDERS[key].from


func _variables(sim: RefCounted, key: String) -> Dictionary:
	var record: Dictionary = _records.get(key, {})
	var data: Dictionary = ORDERS[key]
	var fields := {int(data.cash): data.amount, 23:data.amount, 32:sim.target_name(record.home) if not record.is_empty() else "—"}
	if record.is_empty():
		if key == "finn":
			fields[35] = Cal.stamp(sim.orbit_time + 7.0 * DAY, sim.watch_calendar)
		return fields
	var when := _appointment(key)
	var stamp := Cal.stamp(when, sim.watch_calendar)
	var date := stamp.get_slice(" · ", 0)
	var time := stamp.get_slice(" · ", 1)
	var by := Cal.stamp(_end(key, "carry"), sim.watch_calendar)
	match key:
		"junior": fields[43] = by
		"finn":
			fields[35] = stamp
			fields[36] = Cal.stamp(_open_at(key), sim.watch_calendar)
			fields[37] = by
		"thom": fields[41] = by
		"duval": fields.merge({51:date,52:by,53:time})
		"furies": fields.merge({45:by,46:stamp})
		"jen": fields[48] = stamp
		"rock": fields[38] = stamp
		"tj": fields.merge({56:"Gold",57:"Liaethfa",58:"(0,7)",59:by,60:fields[32]})
		"til", "thr":
			var first := 16 if key == "til" else 6
			fields[first] = date
			fields[first + 1] = time
			fields[first + 2] = _registration(key)
			fields[first + 3] = _ship(key)
			fields[first + 5] = fields[32]
			fields[first + 6] = ""
			if key == "til":
				fields[13] = Press._pilot(sim)
	return fields


static func _ship(key: String) -> String:
	return "Imperial Courier" if key == "til" else "Cobra Mk III"


func _registration(key: String) -> String:
	return Identity.registration(int(_records[key].home) ^ key.hash())


func _range(sim: RefCounted, site: int) -> bool:
	if sim.system_id != C.system_of_site(site) or sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return false
	var offset: Vector3 = sim.target_position(site) - sim.position
	var height := offset.length() - float(C.site(site).radius)
	return height >= 30.0 and height <= 190.0 and sim.velocity.distance_to(sim.target_velocity(site)) <= 45.0 and sim.forward().dot(offset.normalized()) > 0.94


static func _live_slots(sim: RefCounted) -> Array[int]:
	var rack: RefCounted = sim.combat.ordnance
	var slots: Array[int] = []
	if rack.fitted and rack.missile.is_empty() and not sim.combat.disabled("launcher"):
		for i in range(rack.slots.size()):
			if rack.slots[i] != "" and not Arms.is_mine(rack.slots[i]):
				slots.append(i)
	return slots


func _denial(sim: RefCounted, key: String, stage: String) -> String:
	if sim._escape.active or sim.jump_seconds_left > 0.0:
		return "Дождитесь завершения перелёта или спасения."
	var data: Dictionary = ORDERS[key]
	if stage == "offer":
		if active != "":
			return "Сначала завершите заказ «%s»." % ORDERS[active].name
		if not sim.station_services_available():
			return "Заключить договор можно в действующем порту."
		if sim.orbit_time + 92 * DAY > Cal.MAX_EPOCH:
			return "Недостаточно времени до конца календаря."
		if key == "finn" and sim.docked != SINGH:
			return "Заказ выдаётся в порту Singh."
		if key == "thom" and sim.docked == YORKVILLE:
			return "Вы уже в пункте назначения. Обратитесь в другом порту."
		if key == "tj" and (not sim.ship.military_drive or sim.career.status().combat_rank < 1):
			return "Нужны военный привод и боевой ранг от 1."
	elif stage == "late":
		return "" if sim.station_services_available() and sim.mining.phase == 0 else "Высадите пассажиров или сдайте груз в ближайшем порту."
	elif stage in ["intercept", "strike", "satellite", "silence", "photo"]:
		if stage in ["intercept", "strike"] and sim.orbit_time < _open_at(key):
			return "Начало · " + sim.calendar_stamp(_open_at(key))
		if stage == "strike":
			if _live_slots(sim).size() < 2:
				return "Нужны две ракеты на исправной раме."
		if stage in ["strike", "photo"]:
			return "" if _range(sim, data.from) else "Наведите нос на центр тела с высоты 30–190 м, скорость до 45 м/с."
		if stage == "silence" and sim.combat.disabled("jammer"):
			return "Отремонтируйте подавитель связи."
		if stage in ["satellite", "silence"]:
			return "" if sim.system_id == C.system_of_site(SECRET_SITE) and sim.docked < 0 and not sim.landed and sim.position.distance_to(sim.target_position(SECRET_SITE)) < 680.0 else "Подлетите к Gold ближе 680 м от центра."
		return "Захватите корабль и откройте огонь."
	else:
		var site := _site(key, stage)
		var arrived: bool = _federal(sim.docked) if key == "jen" and stage == "carry" else sim.docked == site
		if not arrived or not sim.station_services_available():
			return "Подойдёт любой порт Федерации." if key == "jen" and stage == "carry" else "Войдите в указанный порт."
		if stage in ["wait", "pickup"] and sim.orbit_time < _open_at(key):
			return "Встреча · " + sim.calendar_stamp(_open_at(key))
	if (stage == "offer" and key in ["finn","thom"] or stage in ["pickup","wait"]) and int(sim.passenger_status().free_seats) < int(data.seats):
		return "Свободных мест в каюте не хватает."
	if stage == "pickup" and key in ["duval", "furies"] and (sim.mining.phase != 0 or sim.mining.free_capacity() < 1):
		return "Верните бур и освободите одну тонну в трюме."
	if stage in ["report", "carry"] and sim.credits > 1000000000 - _reward(key):
		return "Освободите место на счёте."
	return ""


func _reward(key: String) -> int:
	if key == "junior" and _records[key].hurt:
		return 1000
	if key == "furies" and _records[key].hurt:
		return 0
	return ORDERS[key].amount


func status(sim: RefCounted, key: String) -> Dictionary:
	if not ORDERS.has(key):
		return {}
	var rec: Dictionary = _records.get(key, {})
	var stage: String = rec.get("stage", "offer")
	var data: Dictionary = ORDERS[key]
	var site := _site(key, stage)
	var remaining := 0.0 if stage in FINAL or stage in ["offer","late"] else maxf(0.0, _end(key, stage) - sim.orbit_time)
	var voice := int(LETTERS[key].get(stage, data.voice))
	var detail: String = data.text
	var items: Array[Dictionary] = []
	var hint := ""
	var amount: int = data.amount
	if stage in FINAL:
		amount = rec.paid
		detail = "Выплачено %d кр." % amount if amount else ("Заказ отменён." if stage == "cancelled" else "Задание провалено. Выплаты не будет.")
		if stage == "partial":
			detail += " Дельфин пострадал в полёте."
		if stage == "failed":
			if rec.get("lost", false):
				detail = "Груз потерян при эвакуации. Оплаты не будет."
			elif key == "furies" and rec.hurt:
				detail = "Статуя повреждена. Заказчик отказался от груза и выплаты."
			else:
				voice = LETTERS[key].get("late", voice)
	else:
		hint = _denial(sim, key, stage)
		var task := "accept"
		var label := "Взять заказ"
		match stage:
			"pickup", "wait":
				task = "board"
				label = "Погрузить" if data.seats == 0 else "Принять на борт"
				var at := _open_at(key)
				var meeting: String = "Сейчас" if at <= sim.orbit_time else sim.calendar_stamp(at)
				detail = "Заберите %s. Начало приёма · %s." % ["пассажиров" if key == "finn" else data.name, meeting]
			"carry", "outward":
				task = "deliver"
				label = "Высадить" if int(data.seats) > 0 else "Выгрузить"
				detail = "На борту · %s. Доставьте в указанный порт." % data.name
				if key == "jen":
					detail = "Джен на борту. Доставьте её в любой порт Федерации. Курс по умолчанию ведёт в Лондон."
				if key == "finn" and stage == "outward":
					detail = "Высадите двоих на Solo's Rock и вернитесь за ними в назначенный срок."
				if rec.hurt:
					detail += " При ударе груз пострадал."
					amount = _reward(key)
			"late":
				task = "discharge"
				label = "Освободить борт"
				detail = "Срок истёк. Высадите пассажиров или передайте груз в ближайшем порту."
			"intercept":
				task = ""
				detail = "Вылет · %s. %s · %s. Цель уйдёт через 6 мин после старта." % [sim.calendar_stamp(_open_at(key)), _ship(key), _registration(key)]
			"strike":
				task = "strike"
				label = "Залп · 2 ракеты"
				detail = "Отвлекающий манёвр · %s. Окно для залпа — 2 мин. Возьмите Thompson's Planet на прицел." % sim.calendar_stamp(_open_at(key))
			"silence":
				task = "silence"
				label = "Заглушить"
				detail = "Приблизьтесь к Gold. Подавите сигнал спутника выданным глушителем."
			"satellite":
				task = "strike"
				label = "Пуск ракеты"
				detail = "Канал заглушён. Пустите выданную ядерную ракету по спутнику Gold."
			"photo":
				task = "photo"
				label = "Снимок"
				detail = "Спутник уничтожен. Держите Gold в прицеле на высоте 30–190 м при скорости до 45 м/с."
			"report":
				task = "report"
				label = "Сдать отчёт"
				detail = "Цель подтверждена. Вернитесь за оплатой в порт выдачи."
		if not task.is_empty():
			items.append({"id":task, "name":label, "enabled":hint.is_empty()})
		if stage in ["wait","pickup","strike","intercept"] and sim.docked >= 0:
			var until := _open_at(key) - (75.0 if stage in ["strike","intercept"] else 0.0)
			if until > sim.orbit_time and sim.calendar_wait_status(until).allowed:
				items.append({"id":"wait_dos", "name":"Подождать", "enabled":true})
		if stage not in ["offer","late","report"] and sim.station_services_available():
			items.append({"id":"cancel_dos", "name":"Отменить", "enabled":sim.mining.phase == 0})
	var locked := stage == "intercept" and not contact(sim).is_empty()
	return {"id":key, "stage":"done_" + stage if stage in FINAL else stage, "title":data.name,
		"text":detail, "voice":voice, "site":site, "time":remaining, "reward":amount, "hint":hint,
		"lock":locked, "actions":items, "vars":_variables(sim, key)}


# Replay the same transitions used by the live board. No stored stage, seat
# count or payout is authoritative and completed contracts cannot be repeated.
func _append(key: String, kind: String, at: float, site: int, amount := 0.0) -> bool:
	if not ORDERS.has(key) or not is_finite(at) or at < 0 or at > Cal.MAX_EPOCH \
			or (not _events.is_empty() and at < float(_events.back().at)) or (kind != "hit" and amount != 0.0):
		return false
	var data: Dictionary = ORDERS[key]
	if kind == "accept":
		if _records.has(key) or not active.is_empty() or not C.is_port(site) or at + 92 * DAY > Cal.MAX_EPOCH:
			return false
		if (key == "finn" and site != SINGH) or (key == "thom" and site == YORKVILLE):
			return false
		_records[key] = {"start":at, "home":site, "stage":data.start, "hurt":false, "paid":0, "hp":TARGET_HP}
		active = key
	else:
		if key != active:
			return false
		var rec: Dictionary = _records[key]
		var stage: String = rec.stage
		var goal := _site(key, stage)
		var due := _end(key, stage)
		if (at >= due) != (kind == "expire"):
			return false
		match kind:
			"expire":
				if site != -1 or at != due:
					return false
				rec.stage = "late" if stage in ["carry","outward"] else "failed"
			"cancel_dos", "discharge":
				if stage == "report" or not C.is_port(site) or (kind == "discharge") != (stage == "late"):
					return false
				rec.stage = "failed" if kind == "discharge" else "cancelled"
			"board":
				if stage not in ["pickup","wait"] or site != goal or at < _open_at(key):
					return false
				rec.stage = "carry"
			"lost":
				if site != -1 or tonnes() == 0:
					return false
				rec.lost = true
				rec.stage = "failed"
			"hurt":
				if key not in ["junior","furies"] or stage != "carry" or rec.hurt or site != -1:
					return false
				rec.hurt = true
			"deliver", "report":
				if (kind == "report" and stage != "report") or (kind == "deliver" and stage not in ["outward", "carry"]):
					return false
				if not (_federal(site) if key == "jen" else goal == site):
					return false
				if stage == "outward":
					rec.stage = "wait"
				else:
					rec.paid = _reward(key)
					rec.stage = "paid" if rec.paid == data.amount else ("partial" if rec.paid else "failed")
			"hit":
				if stage != "intercept" or at < _open_at(key) or site != goal or not is_finite(amount) or amount <= 0.0 or amount > rec.hp or (amount < 1.0 and amount != rec.hp):
					return false
				rec.hp = maxf(0.0, rec.hp - amount)
				if rec.hp <= 0.00001:
					rec.stage = "report"
			"silence", "strike", "photo":
				if goal != site:
					return false
				if stage == "strike" and kind == "strike" and at >= _open_at(key):
					rec.stage = "report"
				elif stage == "silence" and kind == "silence":
					rec.stage = "satellite"
				elif stage == "satellite" and kind == "strike":
					rec.stage = "photo"
				elif stage == "photo" and kind == "photo":
					rec.stage = "report"
				else:
					return false
			_:
				return false
		if rec.stage in FINAL:
			rec.finished = at
			active = ""
	_events.append({"key":key, "kind":kind, "at":at, "site":site, "amount":amount})
	return true


func advance(sim: RefCounted) -> void:
	if active.is_empty() or sim.orbit_time < deadline():
		return
	var title: String = ORDERS[active].name
	if _append(active, "expire", deadline(), -1):
		sim._announce("operation_expired", "Истёк срок задания «%s»." % title)


func lose_cargo(sim: RefCounted) -> void:
	advance(sim)
	if tonnes() and _append(active, "lost", sim.orbit_time, -1):
		sim.mining.story_tonnes = 0


func damaged(sim: RefCounted) -> void:
	if active in ["junior","furies"] and _records[active].stage == "carry" and not _records[active].hurt:
		_append(active, "hurt", sim.orbit_time, -1)


func act(sim: RefCounted, key: String, action: String) -> bool:
	if not ORDERS.has(key):
		return false
	advance(sim)
	var panel := status(sim, key)
	if action == "follow":
		if panel.lock:
			return sim.select_combat_contact(CONTACT_PREFIX + key)
		if panel.site < 0 or sim.docked == panel.site or sim.jump_seconds_left > 0.0 or sim._escape.active:
			return false
		var goal := C.system_of_site(panel.site)
		sim.cartography.mark_discovered(goal, sim.orbit_time)
		return sim.select_target(panel.site) if goal == sim.system_id else sim._turner._follow(sim, panel.site)
	if not panel.actions.any(func(option: Dictionary) -> bool: return option.id == action and option.enabled):
		return false
	if action == "wait_dos":
		return sim.wait_on_calendar(_open_at(key) - (75.0 if panel.stage in ["strike","intercept"] else 0.0))
	var site := int(panel.site if action in ["strike","photo","silence"] else sim.docked)
	if not _append(key, action, sim.orbit_time, site):
		return false
	if action == "strike" and key == "rock":
		var live := _live_slots(sim)
		var rack: RefCounted = sim.combat.ordnance
		for i in range(2):
			rack.slots[live[i]] = ""
		rack.selected_slot = rack.slots.find(rack.selected)
		sim._law.record(sim.law_authority(), "weapons", sim.orbit_time, true)
	if action == "photo" and sim.cartography.observation_time(site) < 0:
		sim.survey_action(site)
	sim.mining.story_tonnes = tonnes()
	var rec: Dictionary = _records[key]
	if rec.paid > 0:
		sim.credits += int(rec.paid)
		sim._announce("operation_paid", "Зачислено %d кр. · %s" % [rec.paid, ORDERS[key].name])
	elif rec.stage == "failed":
		sim._announce("operation_expired", "Заказ закрыт без оплаты.")
	elif rec.stage == "cancelled":
		sim._announce("operation_progress", "Заказ отменён. Обязательства сняты.")
	else:
		sim._announce("operation_progress", "Журнал обновлён · " + str(ORDERS[key].name))
	return true


func contact(sim: RefCounted) -> Dictionary:
	if active not in ["thr","til"] or _records[active].stage != "intercept" or sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return {}
	var port: int = ORDERS[active].from
	var t := float(sim.orbit_time) - _open_at(active)
	if t < 0.0 or t >= TARGET_LIFE or sim.system_id != C.system_of_site(port):
		return {}
	var pose := _pose(sim, port, t, 0.0)
	var contact_id := CONTACT_PREFIX + active
	return {"id":contact_id, "name":_ship(active) + " · " + _registration(active), "role":"raider", "channel":"operation",
		"position":pose, "velocity":(_pose(sim, port, t + 0.1, 0.1) - pose) / 0.1, "origin":port,
		"registration":_registration(active), "phase":"launch" if t < 12.0 else "escape", "hull":float(_records[active].hp)}


static func _pose(sim: RefCounted, port: int, t: float, dt: float) -> Vector3:
	var host := int(C.site(port).ground_body)
	var radius := float(C.site(host).radius)
	var axis: Vector3 = sim.station_axis(port)
	var tangent := Vector3.UP.cross(axis)
	if tangent.is_zero_approx():
		tangent = Vector3.RIGHT.cross(axis)
	var angle := maxf(0.0, t - 12.0) * 0.044
	var direction := axis * cos(angle) + tangent.normalized() * sin(angle)
	var altitude := 10.0 + minf(t, 12.0) * 12.0 + maxf(0.0, t - 330.0) * 9.0
	return sim.target_position(host) + sim.target_velocity(host) * dt + direction * (radius + altitude)


func hit(sim: RefCounted, id: String, damage: float) -> Dictionary:
	var ship := contact(sim)
	if ship.is_empty() or id != ship.id or not is_finite(damage):
		return {}
	var key := active
	if damage <= 0.0 or not _append(key, "hit", sim.orbit_time, ship.origin, minf(ship.hull, maxf(1.0, damage))):
		return {}
	var down: bool = _records[key].stage == "report"
	if down:
		sim._law.record(sim.law_authority(), "weapons", sim.orbit_time, true)
	return {"ok":true, "event":"operation_intercepted" if down else "operation_hit", "credits":0,
		"message":"Цель уничтожена. Вернитесь за оплатой." if down else "Попадание · %s" % ship.registration}


func counterfire(sim: RefCounted, dt: float) -> Dictionary:
	if active not in ["thr", "til"] or floori(sim.orbit_time / 5.0) == floori((sim.orbit_time - dt) / 5.0):
		return {}
	var ship := contact(sim)
	if ship.is_empty() or ship.hull >= TARGET_HP or sim.position.distance_to(ship.position) > 200.0 or not sim.combat_line_clear(ship.position, sim.position):
		return {}
	return {"damage":6.0, "source":ship.position, "message":"%s открыл ответный огонь." % ship.registration}


func enrich(sim: RefCounted, feed: String, edition: Dictionary) -> void:
	if _records.is_empty() or edition.is_empty() or feed != "frontier":
		return
	var paper: Dictionary = Papers.FEEDS[feed]
	var now := float(edition.published_at)
	var i := Papers._index(paper, now)
	var prev := Papers._epoch(paper, i - 1) if i > 0 else -1.0
	for key: String in _records:
		var record: Dictionary = _records[key]
		if record.stage not in ["paid", "partial"] or record.finished > now or record.finished <= prev or not BRIEFS.has(key):
			continue
		var id := int(BRIEFS[key])
		var item := Press.article(id)
		var ctx := Press._context(sim)
		ctx.epoch = record.finished
		ctx.vars.merge(_variables(sim, key), true)
		ctx.vars.merge({3:ctx.pilot, 4:_ship(key), 5:_registration(key), 14:_ship(key), 15:_registration(key), 49:ctx.pilot, 54:ctx.pilot}, true)
		edition.articles.append({"id":"ffe-order-" + key, "title":Press.render(item[1], id, ctx), "source":"Архив DOS · № %d" % id,
			"text":Press.render(item[2], id, ctx), "action":"", "related_available":false})


func snapshot() -> Array[Dictionary]:
	return _events.duplicate(true)


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Array or raw.is_empty() or raw.size() > 256:
		return false
	# Each of two targets has 80 HP and every non-lethal hit costs at least one.
	var trial := new()
	for e: Variant in raw:
		if not e is Dictionary or e.size() != 5 or not e.get("key") is String or not e.get("kind") is String:
			return false
		for k in ["at", "site", "amount"]:
			if typeof(e.get(k)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(float(e[k])):
				return false
		if e.site != floorf(e.site) or e.site < -1 or e.site >= C.SITE_ID_LIMIT or e.at > epoch or not trial._append(e.key, e.kind, e.at, int(e.site), e.amount):
			return false
	if trial.deadline() <= epoch:
		return false
	active = trial.active
	_records = trial._records
	_events = trial._events
	return true

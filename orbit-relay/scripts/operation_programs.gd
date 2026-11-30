extends RefCounted
## Each legal command evaluates named flight facts, then advances to a declared stage.

const COURIER_ID := "operation-red-kite-408"
const RELAY_ID := "operation-quiet-array"
const Catalog := preload("res://scripts/sector_catalog.gd")
const ObjectiveProgram := preload("res://scripts/objective_program.gd")
const SIGNAL_MANIFEST := "res://data/operations/signal.json"
const Reconnaissance := preload("res://scripts/reconnaissance.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const MERIDIAN := "meridian"
const ACCORD := "accord"
const ACCORD_SURFACE := Catalog.GROUND_BODY
const ACCORD_CARGO := 4
const ACCORD_TRUST := {"cooperate": {0: 3, 1: 2}, "supply": {0: -1, 1: 4}}
const ACCORD_PAY := {"cooperate": 1100, "supply": 1240}
const ACCORD_EVIDENCE := ["chosen_at", "orbit_at", "surface_at", "loaded_at", "delivered_at"]
const OUTPOST := Catalog.LUNAR_OUTPOST_PORT
const MERIDIAN_MOON := Reconnaissance.LUNAR_TARGET
const MERIDIAN_TRUST := {"public": {0: 3, 1: 1}, "licensed": {0: -1, 1: 4}}
const MERIDIAN_PAY := {"public": 780, "licensed": 940}
const HOME := 0
const VELAR := 1
const VELAR_PORT := 10
const SLATE := 7
const RELAY_ANCHOR := 13
const TOOL_PRICE := 120
const COURIER_HULL := 72.0
const BUILTIN_PROGRAMS := {
	"courier": {
		"title": "Красный коршун · РК-408", "issuer": HOME, "reward": 740, "limit": 960.0,
		"nodes": {
			"offer": {"text": "Разведка выяснила, когда вооружённый курьер РК-408 пройдёт через систему «Велар». Его нужно перехватить.",
				"actions": [["accept", "Принять срочный перехват", "issue", "intercept"]]},
			"intercept": {"text": "Перехватите РК-408 у Просеки. После принятия заказа судно появится через 35 с, а через 6 мин покинет район.", "site": RELAY_ANCHOR},
			"report": {"text": "РК-408 перехвачен. Сдайте отчёт на Маяке-7.", "site": HOME,
				"actions": [["report", "Сдать отчёт о перехвате", "at_site", "done"]]},
			"done": {"text": "Отчёт о перехвате РК-408 принят. Награда выплачена."},
		},
	},
	"relay": {
		"title": "Тихая решётка", "issuer": VELAR_PORT, "reward": 860, "limit": 1100.0,
		"nodes": {
			"offer": {"text": "Веларская лига предлагает вывести из строя нелегальный передатчик возле Просеки.",
				"actions": [["buy", "Установить глушитель · 120 кр.", "buy_tool", "offer"],
					["accept", "Принять задание", "issue_tool", "neutralize"]]},
			"neutralize": {"text": "Подойдите к передатчику на расстояние до 180 м и наведите на него нос. Для работы глушителя нужна прямая видимость.", "site": RELAY_ANCHOR,
				"actions": [["disable", "Заглушить установку", "can_disrupt", "report"]]},
			"report": {"text": "Передатчик отключён. Сдайте запись в порту «Створ».", "site": VELAR_PORT,
				"actions": [["report", "Сдать запись об отключении", "at_site", "done"]]},
			"done": {"text": "Помехи исчезли. Веларская лига приняла запись и выплатила награду."},
		},
	},
	MERIDIAN: {
		"title": "Внешний створ", "issuer": OUTPOST, "reward": 780, "limit": 1550.0,
		"nodes": {
			"offer": {"text": "После ввода «Инея» диспетчеры проверяют внешний створ. Им нужны два контрольных замера в одной системе.",
				"actions": [["accept", "Взять заказ", "issue_commissioned", "orbit"]]},
			"orbit": {"text": "Сравняйте скорость с газовым гигантом и запишите контрольный замер. На большой скорости показания ненадёжны.",
				"actions": [["survey", "Записать орбитальный замер", "orbit_survey", "surface"]]},
			"surface": {"text": "Сядьте на ледяной спутник. Сверьте орбитальный замер с неподвижным прибором на поверхности.",
				"site": MERIDIAN_MOON, "actions": [["proof", "Подтвердить наземный замер", "surface_proof", "choice"]]},
			"choice": {"text": "Тихий порт внесёт створ в общую карту за 780 кр. Створ предлагает 940 кр. за исключительную запись Веларской лиги. Содружество против закрытого доступа.",
				"actions": [["public", "Открытая карта", "free", "public"], ["licensed", "Лицензия Лиги", "free", "licensed"]]},
			"public": {"text": "Передайте оба замера диспетчерам Тихого порта для открытой публикации.", "site": Reconnaissance.LUNAR_PORT,
				"actions": [["report", "Передать для открытой карты", "at_site", "done_public"]]},
			"licensed": {"text": "Передайте оба замера диспетчерам Створа. Запись получит Веларская лига.",
				"site": VELAR_PORT, "actions": [["report", "Передать Лиге", "at_site", "done_licensed"]]},
			"done_public": {"text": "Диспетчеры Тихого порта открыли доступ к замерам. Обе фракции получили материалы, Содружество отметило ваш вклад."},
			"done_licensed": {"text": "Створ выкупил замеры для Веларской лиги. Лига отметила ваш вклад, Содружество осталось без записи."},
		},
	},
	ACCORD: {
		"title": "Два берега", "issuer": HOME, "reward": 1100, "limit": 2700.0,
		"nodes": {
			"offer": {"text": "После завершения «Внешнего створа» или «Слепой поправки» Маяк-7 предлагает решить спор об аварийных мастерских. У каждой стороны свой план и свои требования к доверию.",
				"actions": [["accept", "Обсудить соглашение", "issue_late", "choice"]]},
			"choice": {"text": "Общий протокол требует замера у Янтаря и проверки прибора на Лазури. Лига вместо этого предлагает снабдить два своих депо. Это разные маршруты и разные постоянные условия обслуживания.",
				"actions": [["cooperate", "Общий протокол", "accord_cooperate", "orbit"], ["supply", "Цепочка депо Лиги", "accord_supply", "procure"]]},
			"orbit": {"text": "У Янтаря войдите в верхний слой на высоте 26–84 м от условного радиуса и уравняйте скорость до 5 м/с. Штатный автопилот приведёт в зону измерения; сборщик топлива не требуется.", "site": Catalog.GAS_GIANT_ID,
				"actions": [["survey", "Записать контрольный проход", "accord_orbit", "surface"]]},
			"surface": {"text": "Сядьте на Лазурь в системе Велар. Сверьте запись прохода с наземным прибором, затем верните оба замера в Перевал.", "site": ACCORD_SURFACE,
				"actions": [["proof", "Сверить наземный прибор", "accord_surface", "public_report"]]},
			"public_report": {"text": "Пришвартуйтесь в Перевале. Общий протокол откроет льготный ремонт в мастерских Перевала и Маяка-7: на 1 кр. дешевле за процент корпуса.", "site": 3,
				"actions": [["report", "Ввести общий протокол", "at_site", "done_cooperate"]]},
			"procure": {"text": "Купите 4 ед. электроники на обычном рынке и подтвердите комплект на Маяке-7. Это настоящий груз: он займёт трюм и будет передан в Створе.", "site": HOME,
				"actions": [["load", "Подтвердить комплект · 4 электроники", "accord_load", "delivery"]]},
			"delivery": {"text": "Доставьте 4 ед. электроники в Створ. Пока груз не передан, проданные или выброшенные контейнеры придётся заменить.", "site": VELAR_PORT,
				"actions": [["deliver", "Передать 4 ед. электроники", "accord_deliver", "countersign"]]},
			"countersign": {"text": "Посетите Гранитный причал и получите вторую подпись. Депо Створа и Гранитного причала будут заправлять ваш корабль на 1 кр. дешевле за единицу топлива.", "site": 11,
				"actions": [["report", "Открыть цепочку депо", "at_site", "done_supply"]]},
			"done_cooperate": {"text": "Общий протокол принят. Маяк-7 и Перевал постоянно уменьшают ваш тариф ремонта на 1 кр. за процент корпуса. Запись доступна после загрузки; маршруты Лиги остались независимыми."},
			"done_supply": {"text": "Два депо снабжены и подписали соглашение. Створ и Гранитный причал постоянно уменьшают ваш тариф заправки на 1 кр. за единицу топлива. Мастерские Содружества сохранили прежние условия."},
		},
	},
}

static var _scripted_signal := ObjectiveProgram.new()
static var PROGRAMS: Dictionary = _build_programs()

var _records: Dictionary = {}
var _disruptor := false


static func _build_programs() -> Dictionary:
	var programs: Dictionary = BUILTIN_PROGRAMS.duplicate(true)
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(SIGNAL_MANIFEST))
	if not raw is Dictionary or str(raw.get("id", "")) != "signal" or not _scripted_signal.install(raw):
		push_error("Authored signal operation rejected: " + _scripted_signal.error_message())
		programs["signal"] = {"title": "Сигнал подо льдом", "issuer": HOME, "limit": 1500.0, "reward": 0,
			"nodes": {"offer": {"text": "Описание операции недоступно.", "actions": []}}}
	else:
		programs["signal"] = _scripted_signal.presentation()
	return programs


static func declarative_status() -> Dictionary:
	var definition := _scripted_signal.definition()
	var action_count := 0
	for node: Dictionary in definition.get("nodes", {}).values():
		action_count += node.get("actions", []).size()
	return {"ready": not definition.is_empty(), "id": definition.get("id", ""),
		"schema": definition.get("schema", -1), "nodes": definition.get("nodes", {}).size(), "actions": action_count,
		"max_nodes": ObjectiveProgram.MAX_NODES, "max_actions": ObjectiveProgram.MAX_ACTIONS,
		"max_reward": ObjectiveProgram.MAX_REWARD, "error": _scripted_signal.error_message()}


func _declarative_plan(sim: RefCounted, stage: String, site: int, command: String) -> Dictionary:
	var facts := {}
	for fact: String in ObjectiveProgram.FACTS:
		facts[fact] = _fact(sim, "signal", site, fact)
	return _scripted_signal.plan(stage, command, facts, int(sim.credits))


func deadline() -> float:
	var next := INF
	for id: String in _records:
		var record: Dictionary = _records[id]
		if _terminal(record.stage):
			continue
		var limit := float(record.started) + float(PROGRAMS[id].limit)
		if id == "courier" and record.stage == "intercept":
			limit = minf(limit, float(record.started) + 360.0)
		next = minf(next, limit)
	return next


func expire(epoch: float) -> Array[Dictionary]:
	var notices: Array[Dictionary] = []
	for id: String in _records:
		var record: Dictionary = _records[id]
		if _terminal(record.stage):
			continue
		var window := 360.0 if id == "courier" and record.stage == "intercept" else float(PROGRAMS[id].limit)
		if epoch >= float(record.started) + window:
			record.stage = "expired"
			record.changed = epoch
			notices.append(_result("operation_expired", "Срок задания «%s» истёк." % PROGRAMS[id].title))
	return notices


func status(sim: RefCounted, id: String) -> Dictionary:
	var program: Dictionary = PROGRAMS.get(id, {})
	if program.is_empty():
		return {}
	var record: Dictionary = _records.get(id, {})
	var stage := str(record.get("stage", "offer"))
	var node: Dictionary = program.nodes.get(stage, {})
	var state := {"title": program.title, "stage": stage, "reward": program.reward,
		"text": str(node.get("text", "Срок операции истёк.")), "time": 0.0,
		"site": int(node.get("site", program.issuer if stage == "offer" else -1)),
		"actions": [], "contact": {}, "hint": ""}
	if id == MERIDIAN and stage == "orbit":
		state.site = Catalog.gas_giant_for(Catalog.LUNAR_OUTPOST_SYSTEM)
	elif id == MERIDIAN and stage == "offer" and not sim.station_operational(OUTPOST):
		state.site = -1
	if stage == "expired":
		state.site = program.issuer
		state.actions = [{"id": "renew", "name": "Взять новое поручение",
			"enabled": _fact(sim, id, int(state.site), "issue")}]
	if stage != "offer" and not _terminal(stage):
		var window := 360.0 if id == "courier" and stage == "intercept" else float(program.limit)
		state.time = maxf(0.0, float(record.started) + window - float(sim.orbit_time))
	for step: Array in node.get("actions", []):
		var allowed := not _declarative_plan(sim, stage, int(state.site), str(step[0])).is_empty() if id == "signal" else _fact(sim, id, state.site, step[2])
		var option := {"id": step[0], "name": step[1], "enabled": allowed}
		if step[0] != "buy" or not _disruptor:
			state.actions.append(option)
	if id == "courier" and stage == "intercept":
		state.contact = courier(sim)
	if id == "relay" and stage == "neutralize":
		state.contact = relay(sim)
		state.hint = disruption_hint(sim)
	if id == MERIDIAN:
		state.reward = _meridian_reward(stage)
		if stage == "orbit":
			state.hint = "Можно записать контрольное показание." if state.actions[0].enabled else sim.body_dossier(state.site).reason
		elif stage != "offer" and not _terminal(stage):
			var count := int(float(record.survey_at) >= 0.0) + int(float(record.proof_at) >= 0.0)
			state.hint = "Контрольные замеры %d / 2" % count
	if id == ACCORD:
		var branch := str(record.get("branch", ""))
		state.reward = int(ACCORD_PAY.get(branch, ACCORD_PAY.cooperate))
		if stage == "choice":
			var trust := _accord_standing(sim)
			state.hint = "Доверие: Маяки %d, Лига %d. Общий протокол: минимум 1 / 0. Депо Лиги: минимум −2 / 1." % [trust[0], trust[1]]
		elif stage == "offer" and not _accord_unlocked(sim):
			state.hint = "Сначала завершите финал «Слепой поправки» или сдайте один из вариантов «Внешнего створа»."
		elif stage in ["procure", "delivery"]:
			state.hint = "Электроника в трюме: %d / %d." % [int(sim.mining.cargo_amount("circuits")), ACCORD_CARGO]
	return state


func perform(sim: RefCounted, id: String, command: String) -> Dictionary:
	var program: Dictionary = PROGRAMS.get(id, {})
	if program.is_empty():
		return {}
	var state := status(sim, id)
	if state.stage == "expired" and command == "renew" and _fact(sim, id, int(state.site), "issue"):
		_records.erase(id)
		return _result("operation_progress", "Поручение снова доступно.")
	if state.is_empty() or (state.stage != "offer" and state.time <= 0.0):
		return {}
	var node: Dictionary = program.nodes.get(state.stage, {})
	var scripted := id == "signal"
	var plan := _declarative_plan(sim, str(state.stage), int(state.site), command) if scripted else {}
	for step: Array in node.get("actions", []):
		if step[0] != command:
			continue
		var allowed := not plan.is_empty() if scripted else _fact(sim, id, state.site, step[2])
		if not allowed:
			continue
		if command == "buy":
			_disruptor = true
			return _result("operation_equipment", "Глушитель установлен.", -TOOL_PRICE)
		var records_observation: bool = "record_observation" in plan.get("effects", []) if scripted else command in ["survey", "proof"]
		if records_observation:
			var dossier: Dictionary = sim.body_dossier(state.site)
			if not dossier.known and not sim.survey_action(state.site):
				return {}
		var payment := 0
		if scripted:
			payment = int(plan.credits)
		elif command == "report":
			payment = int(state.reward)
		if int(sim.credits) > 1000000000 - payment:
			return {}
		var record: Dictionary = _records.get(id, {"started": sim.orbit_time, "stage": "", "changed": sim.orbit_time,
			"hull": COURIER_HULL if id == "courier" else 0.0})
		if id == MERIDIAN:
			match command:
				"accept":
					record["survey_at"] = -1.0
					record["proof_at"] = -1.0
				"survey": record["survey_at"] = sim.orbit_time
				"proof": record["proof_at"] = sim.orbit_time
		if id == ACCORD:
			match command:
				"accept":
					record["branch"] = ""
					for field: String in ACCORD_EVIDENCE:
						record[field] = -1.0
				"cooperate", "supply":
					record.branch = command
					record.chosen_at = sim.orbit_time
				"survey": record.orbit_at = sim.orbit_time
				"proof": record.surface_at = sim.orbit_time
				"load": record.loaded_at = sim.orbit_time
				"deliver":
					if not sim.mining.remove_cargo("circuits", ACCORD_CARGO):
						return {}
					record.delivered_at = sim.orbit_time
		record.stage = str(plan.next) if scripted else step[3]
		record.changed = sim.orbit_time
		_records[id] = record
		var message := str(program.nodes[record.stage].text)
		var receipt := _result("operation_paid" if payment > 0 else "operation_progress", message, payment)
		if scripted and not plan.trust.is_empty():
			receipt["trust"] = plan.trust
		if id == MERIDIAN and command == "report":
			receipt["trust"] = MERIDIAN_TRUST[state.stage]
		if id == ACCORD and command == "report":
			receipt["trust"] = ACCORD_TRUST[str(record.branch)]
		return receipt
	return {}


func courier(sim: RefCounted) -> Dictionary:
	var record: Dictionary = _records.get("courier", {})
	if record.get("stage") != "intercept" or sim.system_id != VELAR:
		return {}
	var age := float(sim.orbit_time) - float(record.started)
	if age < 35.0 or age >= 360.0:
		return {}
	var phase := (age - 35.0) * 0.032
	var orbit := Vector3(cos(phase) * 145.0, sin(phase) * 21.0, sin(phase) * 145.0)
	var drift := Vector3(-sin(phase) * 145.0, cos(phase) * 21.0, cos(phase) * 145.0) * 0.032
	return {"id": COURIER_ID, "name": "Красный коршун · РК-408", "role": "raider", "channel": "operation",
		"position": sim.target_position(RELAY_ANCHOR) + orbit, "velocity": sim.target_velocity(RELAY_ANCHOR) + drift,
		"hull": float(record.hull)}


func relay(sim: RefCounted) -> Dictionary:
	var record: Dictionary = _records.get("relay", {})
	if record.get("stage") not in ["neutralize", "report", "done"] or sim.system_id != VELAR:
		return {}
	return {"id": RELAY_ID, "name": "Ретранслятор «Тихая решётка»", "role": "relay",
		"position": sim.target_position(RELAY_ANCHOR) + Vector3(63.0, 155.0, 45.0),
		"velocity": sim.target_velocity(RELAY_ANCHOR), "hull": 100.0 if record.stage == "neutralize" else 0.0}


func disruption_hint(sim: RefCounted) -> String:
	var contact := relay(sim)
	if not _disruptor or contact.is_empty() or sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return "Выйдите в открытый космос и подойдите к передатчику, чтобы включить глушитель."
	var offset: Vector3 = contact.position - sim.position
	if offset.length() > 180.0 or offset.length() < 1.0:
		return "До передатчика %.0f м. Держитесь на расстоянии 1–180 м." % offset.length()
	if sim.forward().dot(offset.normalized()) < 0.94:
		return "Наведите нос корабля на отметку установки."
	if not sim.combat_line_clear(sim.position, contact.position):
		return "Между кораблём и установкой есть препятствие."
	return ""


func hit_courier(sim: RefCounted, id: String, damage: float) -> Dictionary:
	var contact := courier(sim)
	if id != COURIER_ID or damage <= 0.0 or contact.is_empty():
		return {}
	var record: Dictionary = _records["courier"]
	record.hull = maxf(0.0, float(record.hull) - damage)
	record.changed = sim.orbit_time
	if record.hull > 0.0:
		return _result("operation_hit", "Попадание по РК-408. Целостность корпуса %.0f%%." % (float(record.hull) / COURIER_HULL * 100.0))
	record.stage = "report"
	return _result("operation_intercepted", "РК-408 перехвачен. Вернитесь с докладом на Маяк-7.")


func counterfire(sim: RefCounted, dt: float) -> Dictionary:
	var contact := courier(sim)
	if contact.is_empty() or sim.docked >= 0 or sim.landed:
		return {}
	var next_shot := floori(float(sim.orbit_time) / 5.0)
	var previous_shot := floori((float(sim.orbit_time) - dt) / 5.0)
	if next_shot == previous_shot or sim.position.distance_squared_to(contact.position) > 175.0 * 175.0:
		return {}
	if not sim.combat_line_clear(contact.position, sim.position):
		return {}
	return {"damage": 4.5, "source": contact.position, "message": "РК-408 открыл ответный огонь."}


func snapshot() -> Dictionary:
	return {"disruptor": _disruptor, "records": _records.duplicate(true)}


func restore(raw: Variant, epoch: float, allow_meridian := true, allow_accord := true) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not raw.get("disruptor") is bool or not raw.get("records") is Dictionary:
		return false
	var records := {}
	for id: Variant in raw.records:
		if not PROGRAMS.has(id) or (id == MERIDIAN and not allow_meridian) or (id == ACCORD and not allow_accord):
			return false
		var data: Variant = raw.records[id]
		if not data is Dictionary or data.size() != (10 if id == ACCORD else 6 if id == MERIDIAN else 4) or not data.get("stage") is String:
			return false
		var stage: String = data.stage
		if stage == "offer" or (stage != "expired" and not PROGRAMS[id].nodes.has(stage)):
			return false
		if not _number(data.get("started"), 0.0, epoch) or not _number(data.get("changed"), float(data.started), epoch):
			return false
		if not _number(data.get("hull"), 0.0, COURIER_HULL if id == "courier" else 0.0):
			return false
		if id == "relay" and not raw.disruptor:
			return false
		if id == "courier" and ((stage == "intercept" and data.hull <= 0.0) or (stage in ["report", "done"] and data.hull != 0.0)):
			return false
		var window := 360.0 if id == "courier" and stage == "intercept" else float(PROGRAMS[id].limit)
		if not _terminal(stage) and epoch >= float(data.started) + window:
			return false
		if stage == "expired":
			var expired_window := 360.0 if id == "courier" and float(data.hull) > 0.0 else float(PROGRAMS[id].limit)
			if float(data.changed) < float(data.started) + expired_window:
				return false
		if stage.begins_with("done") and float(data.changed) >= float(data.started) + window:
			return false
		records[id] = {"stage": stage, "started": float(data.started), "changed": float(data.changed), "hull": float(data.hull)}
		if id == MERIDIAN:
			if not _restore_meridian_evidence(data, records[id]):
				return false
		if id == ACCORD:
			if not _restore_accord_evidence(data, records[id]):
				return false
	_disruptor = raw.disruptor
	_records = records
	return true


func accord_evidence_valid(story_finished_at: float, observation_time: Callable) -> bool:
	var record: Dictionary = _records.get(ACCORD, {})
	if record.is_empty():
		return true
	var meridian: Dictionary = _records.get(MERIDIAN, {})
	var preceding := float(meridian.get("changed", -1.0)) if str(meridian.get("stage", "")) in ["done_public", "done_licensed"] else -1.0
	if not ((story_finished_at >= 0.0 and story_finished_at <= float(record.started))
			or (preceding >= 0.0 and preceding <= float(record.started))):
		return false
	return _has_observation(Catalog.GAS_GIANT_ID, float(record.orbit_at), observation_time) \
		and _has_observation(ACCORD_SURFACE, float(record.surface_at), observation_time)


func port_terms(site: int) -> Dictionary:
	var result := {"repair_discount": 0, "fuel_discount": 0, "description": ""}
	var stage := str(_records.get(ACCORD, {}).get("stage", ""))
	if stage == "done_cooperate" and site in [HOME, 3]:
		result.repair_discount = 1
		result.description = "Общий протокол: ремонт на 1 кр. дешевле за процент корпуса."
	elif stage == "done_supply" and site in [VELAR_PORT, 11]:
		result.fuel_discount = 1
		result.description = "Цепочка депо: заправка на 1 кр. дешевле за единицу топлива."
	return result


static func _restore_accord_evidence(data: Dictionary, record: Dictionary) -> bool:
	if not data.get("branch") is String or data.branch not in ["", "cooperate", "supply"] \
			or float(data.started) + float(PROGRAMS[ACCORD].limit) > Calendar.MAX_EPOCH:
		return false
	record.branch = data.branch
	for key: String in ACCORD_EVIDENCE:
		if not _number(data.get(key), -1.0, float(data.changed)):
			return false
		var at := float(data[key])
		if at != -1.0 and (at < float(data.started) or at >= float(data.started) + float(PROGRAMS[ACCORD].limit)):
			return false
		record[key] = at
	var chosen := float(record.chosen_at) >= 0.0
	if chosen != (not str(record.branch).is_empty()):
		return false
	var orbit := float(record.orbit_at) >= 0.0
	var surface := float(record.surface_at) >= 0.0
	var loaded := float(record.loaded_at) >= 0.0
	var delivered := float(record.delivered_at) >= 0.0
	if (orbit and (record.branch != "cooperate" or record.orbit_at < record.chosen_at)) \
			or (surface and (not orbit or record.surface_at < record.orbit_at)) \
			or (loaded and (record.branch != "supply" or record.loaded_at < record.chosen_at)) \
			or (delivered and (not loaded or record.delivered_at < record.loaded_at)):
		return false
	if data.stage == "expired":
		return true
	match str(data.stage):
		"choice": return not chosen and not orbit and not surface and not loaded and not delivered
		"orbit": return record.branch == "cooperate" and chosen and not orbit and not surface and not loaded and not delivered
		"surface": return record.branch == "cooperate" and orbit and not surface and not loaded and not delivered
		"public_report", "done_cooperate": return record.branch == "cooperate" and orbit and surface and not loaded and not delivered
		"procure": return record.branch == "supply" and chosen and not orbit and not surface and not loaded and not delivered
		"delivery": return record.branch == "supply" and loaded and not delivered and not orbit and not surface
		"countersign", "done_supply": return record.branch == "supply" and loaded and delivered and not orbit and not surface
	return false


func lunar_evidence_valid(commissioned_at: float, observation_time: Callable) -> bool:
	var record: Dictionary = _records.get(MERIDIAN, {})
	if record.is_empty():
		return true
	if commissioned_at < 0.0 or float(record.started) < commissioned_at:
		return false
	var giant := Catalog.gas_giant_for(Catalog.LUNAR_OUTPOST_SYSTEM)
	return _has_observation(giant, float(record.survey_at), observation_time) \
		and _has_observation(MERIDIAN_MOON, float(record.proof_at), observation_time)


static func _has_observation(site: int, evidence_at: float, observation_time: Callable) -> bool:
	if evidence_at < 0.0:
		return true
	var scanned_at := float(observation_time.call(site))
	return scanned_at >= 0.0 and scanned_at <= evidence_at


static func _restore_meridian_evidence(data: Dictionary, record: Dictionary) -> bool:
	if float(data.started) + float(PROGRAMS[MERIDIAN].limit) > Calendar.MAX_EPOCH:
		return false
	for key: String in ["survey_at", "proof_at"]:
		if not _number(data.get(key), -1.0, float(data.changed)):
			return false
		var at := float(data[key])
		if at != -1.0 and (at < float(data.started) or at >= float(data.started) + float(PROGRAMS[MERIDIAN].limit)):
			return false
		record[key] = at
	var surveyed := float(record.survey_at) >= 0.0
	var proofed := float(record.proof_at) >= 0.0
	if proofed and (not surveyed or float(record.proof_at) < float(record.survey_at)):
		return false
	if data.stage == "expired":
		return true
	return surveyed == (data.stage != "orbit") and proofed == (data.stage not in ["orbit", "surface"])


static func _meridian_reward(stage: String) -> int:
	return int(MERIDIAN_PAY.get(stage.trim_prefix("done_"), MERIDIAN_PAY.public))


func _fact(sim: RefCounted, id: String, site: int, key: String) -> bool:
	var port := int(PROGRAMS[id].issuer)
	var issuing: bool = sim.docked == port and sim.station_services_available()
	match key:
		"issue": return issuing
		"issue_late": return issuing and _accord_unlocked(sim) and sim.orbit_time + float(PROGRAMS[ACCORD].limit) <= Calendar.MAX_EPOCH
		"accord_cooperate":
			var trust := _accord_standing(sim)
			return issuing and trust[0] >= 1 and trust[1] >= 0
		"accord_supply":
			var trust := _accord_standing(sim)
			return issuing and trust[0] >= -2 and trust[1] >= 1
		"accord_orbit":
			var dossier: Dictionary = sim.body_dossier(site)
			var altitude := float(dossier.range) - float(Catalog.site(site).radius)
			return dossier.in_system and sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 \
				and altitude >= 26.0 and altitude <= 84.0 and dossier.relative_speed <= 5.0 \
				and (dossier.known or dossier.can_scan)
		"accord_surface":
			var dossier: Dictionary = sim.body_dossier(site)
			return sim.landed_site == site and dossier.in_system and (dossier.known or dossier.can_scan)
		"accord_load": return issuing and sim.mining.cargo_amount("circuits") >= ACCORD_CARGO
		"accord_deliver": return sim.docked == VELAR_PORT and sim.station_services_available() and sim.mining.cargo_amount("circuits") >= ACCORD_CARGO
		"issue_commissioned": return issuing and sim.station_operational(OUTPOST) \
			and sim.orbit_time + float(PROGRAMS[MERIDIAN].limit) <= Calendar.MAX_EPOCH
		"issue_unlocked": return issuing and sim.deliveries > 0
		"at_site": return sim.docked == site and sim.station_services_available()
		"buy_tool": return issuing and not _disruptor and sim.credits >= TOOL_PRICE
		"issue_tool": return issuing and _disruptor and sim.factions.owner(sim.system_id) == 1
		"free": return sim.jump_seconds_left <= 0.0
		"survey":
			var dossier: Dictionary = sim.body_dossier(site)
			if dossier.can_scan:
				return true
			return dossier.known and dossier.in_system and sim.jump_seconds_left <= 0.0 and sim.docked < 0 \
				and (sim.landed_site == site or (dossier.range <= dossier.scan_limit and dossier.relative_speed <= 34.0))
		"can_disrupt": return disruption_hint(sim).is_empty()
		"orbit_survey":
			var dossier: Dictionary = sim.body_dossier(site)
			return dossier.in_system and sim.docked < 0 and not sim.landed and sim.jump_seconds_left <= 0.0 \
				and (dossier.can_scan or (dossier.known and dossier.range <= dossier.scan_limit and dossier.relative_speed <= 34.0))
		"surface_proof":
			var dossier: Dictionary = sim.body_dossier(site)
			return dossier.in_system and sim.landed and sim.landed_site == site and (dossier.can_scan or dossier.known)
	return false


func _accord_unlocked(sim: RefCounted) -> bool:
	return str(_records.get(MERIDIAN, {}).get("stage", "")) in ["done_public", "done_licensed"] \
		or float(sim.story.finale_snapshot().finished_at) >= 0.0


static func _accord_standing(sim: RefCounted) -> Array[int]:
	var factions: Array = sim.career.status().factions
	return [int(factions[0].trust), int(factions[1].trust)]


static func _terminal(stage: String) -> bool:
	return stage == "expired" or stage.begins_with("done")


static func _number(value: Variant, low: float, high: float) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and value >= low and value <= high


static func _result(event: String, message: String, credits := 0) -> Dictionary:
	return {"ok": true, "event": event, "message": message, "credits": credits}

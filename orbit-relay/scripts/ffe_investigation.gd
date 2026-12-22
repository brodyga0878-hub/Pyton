extends RefCounted
## Adaptation of the Turner / INRA / Thargoid messages in D1699.
## State is derived from a bounded log of choices. A saved stage is never trusted.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Periodicals := preload("res://scripts/periodicals.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const CULLODEN := 1764890783
const AAAI := 1764890782
const WRECK := 1764891677
const SHUTTLE := 1764891696
const HIVE := Catalog.FIRST_THARGOID_SITE
const BUNKER := 2850003
const BOUNTY := 5000
const TICKET := 100
const SERVICE_DELAY := 3600.0
const CHAPTERS := {
	"offer": {"site": -1, "voice": 42, "title": "Послание Джо Мерион",
		"text": "Командир [Pn, Джо Мерион просит лично передать сообщение в AAAI на Алиоте. Речь идёт о гибели Мика Тёрнера. Гонорар не предусмотрен.",
		"hint": "Примите поручение в любом действующем порту.",
		"choices": {"accept": ["Взять письмо", "letter"]}},
	"letter": {"site": AAAI, "voice": 50, "title": "Письмо для Мередит Арджент",
		"text": "На корабль Тёрнера напал военный спутник. Джо считает, что за нападением стоит INRA. Отдайте письмо Мередит до церемонии прощания.",
		"hint": "Пристыкуйтесь в New Rossyth и передайте письмо.",
		"choices": {"deliver": ["Передать письмо", "requiem"]}},
	"requiem": {"site": CULLODEN, "voice": 58, "title": "Реквием по Мику Тёрнеру",
		"text": "Мередит приглашает вас на церемонию в Fortress Culloden. Деньги за билеты пойдут на поиски пропавшего корабля.",
		"hint": "Взнос за участие в экспедиции — 100 кр.",
		"choices": {"buy": ["Билет · 100 кр.", "briefing"]}},
	"briefing": {"site": AAAI, "voice": 5, "title": "Экспедиция Арджент",
		"text": "Вы летите на своём корабле. До Pleione около 335 св. лет. На Cobra Mk III с военным приводом класса 4 хватит одного прыжка.",
		"hint": "В New Rossyth примите задание или откажитесь.",
		"choices": {"accept": ["В экспедицию", "wreck"], "decline": ["Отказаться", "done_declined"]}},
	"done_declined": {"site": -1, "voice": 6, "title": "Письмо доставлено",
		"text": "Вы отказались участвовать в поисках. Мередит передаст координаты другому пилоту.", "hint": "", "choices": {}},
	"wreck": {"site": WRECK, "voice": 18, "title": "Последний рейс Turner’s Quest",
		"text": "Бортовой самописец остался у Pleione 3c. Подойдите к спутнику и примите сигнал. Данные войдут в ваш атлас.",
		"hint": "Нужны близкое сканирование и скорость до 34 м/с.",
		"choices": {"survey": ["Считать запись", "recorder"]}},
	"recorder": {"site": AAAI, "voice": 41, "title": "След INRA",
		"text": "На записи видна передача опознавательного кода корабля военному спутнику. Вернитесь с самописцем в AAAI.",
		"hint": "Сдайте самописец в New Rossyth.",
		"choices": {"report": ["Сдать запись", "polaris"]}},
	"polaris": {"site": SHUTTLE, "voice": 76, "title": "Шаттл у Полярной звезды",
		"text": "Арджент обнаружила второй сигнал из системы Polaris. Состыкуйтесь с неопознанным объектом и проверьте его маршрут.",
		"hint": "Узел отмечен на карте Polaris как «????».",
		"choices": {"proof": ["Изучить шаттл", "inra"]}},
	"inra": {"site": SHUTTLE, "voice": 100, "title": "Вызов контрразведки INRA",
		"text": "Шаттл прибыл из Miackce. Контрразведка предлагает деньги за маршрут. Если передать координаты INRA, переговоры с таргоидами сорвутся.",
		"hint": "Ответьте на запрос на борту шаттла в Polaris.",
		"choices": {"cooperate": ["К таргоидам", "clones"], "inra": ["INRA · 5 000 кр.", "done_inra"]}},
	"done_inra": {"site": -1, "voice": 100, "title": "Маршрут передан INRA",
		"text": "Контрразведка перечислила 5 000 кр. и закрыла канал связи. Экспедиция завершена.", "hint": "", "choices": {}},
	"clones": {"site": HIVE, "voice": 118, "title": "Голос из улья",
		"text": "Лидер клонов обещает не открывать огонь. Он готов объяснить, что случилось с экспедицией Тёрнера.",
		"hint": "Дождитесь открытия улья в Miackce и войдите в док.",
		"choices": {"contact": ["Открыть канал", "offer_aid"]}},
	"offer_aid": {"site": HIVE, "voice": 123, "title": "Просьба лидера клонов",
		"text": "Улью нужна вакцина. На планете Hotice 1 остался подземный склад INRA. Таргоиды предлагают специальную ракету и захват для бурового модуля.",
		"hint": "Ответьте лидеру клонов в доке Miackce.",
		"choices": {"accept": ["Помочь", "breach"], "decline": ["Улететь", "done_refused"]}},
	"done_refused": {"site": -1, "voice": 120, "title": "Мирный отказ",
		"text": "Лидер клонов принял ваш отказ. Таргоиды разрешили покинуть улей.", "hint": "", "choices": {}},
	"breach": {"site": BUNKER, "voice": 125, "title": "Склад на Hotice 1",
		"text": "Наведите корабль на Hotice 1. В полёте откройте склад одной специальной ракетой. Обычные боеприпасы не расходуются.",
		"hint": "До поверхности не более 145 м. Скорость до 34 м/с.",
		"choices": {"breach": ["Открыть склад", "excavate"]}},
	"excavate": {"site": BUNKER, "voice": 125, "title": "Подъём контейнера",
		"text": "Склад открыт. Сядьте на Hotice 1 и отправьте модуль. Дождитесь сигнала готовности и верните контейнер на борт.",
		"hint": "Закройте панель, чтобы модуль закончил работу.",
		"choices": {"drill": ["Спустить модуль", "excavate"], "recover": ["Забрать модуль", "excavate"], "_loaded": ["", "return"]}},
	"return": {"site": HIVE, "voice": 129, "title": "Вакцина на борту",
		"text": "Контейнер запечатан в отсеке модуля. Вернитесь в Miackce. Груз можно передать только лидеру клонов.",
		"hint": "Разгрузите контейнер в доке улья.",
		"choices": {"deliver": ["Передать груз", "reward"]}},
	"reward": {"site": HIVE, "voice": 130, "title": "Награда за спасение улья",
		"text": "Таргоиды предлагают артефакт для продажи. Можно остаться на час для бесплатного ремонта и получить вознаграждение в кредитах.",
		"hint": "Для артефакта нужна 1 т свободного места.",
		"choices": {"cargo": ["Артефакт", "done_trade"], "service": ["Ремонт и 5 000 кр.", "service"]}},
	"service": {"site": HIVE, "voice": 130, "title": "Ремонт в улье",
		"text": "Дождитесь окончания работ в Miackce. Время можно ускорить в доке. После ремонта заберите вознаграждение.",
		"hint": "За расчётом обратитесь к лидеру клонов.",
		"choices": {"report": ["Забрать корабль", "done_service"]}},
	"done_trade": {"site": -1, "voice": 132, "title": "Почётный гость",
		"text": "Вакцина передана. Лидер клонов вручил вам инопланетный артефакт. Проверьте правила ввоза перед продажей.", "hint": "", "choices": {}},
	"done_service": {"site": -1, "voice": 132, "title": "Возвращение из Miackce",
		"text": "Улей спасён. Корпус восстановлен, и на ваш счёт переведено 5 000 кр.", "hint": "", "choices": {}},
}

# The DOS papers are historical parallels, separate from the local bulletin.
const BULLETINS := {
	"requiem": ["navigation", 391, "Записка Джо доставлена", "Мередит Арджент получила сведения о последнем полёте Тёрнера."],
	"briefing": ["frontier", 368, "Прощание с Тёрнером", "Сбор средств на экспедицию продолжился в Fortress Culloden."],
	"wreck": ["frontier", 394, "Новый рейс Арджент", "AAAI отправляет пилота к Pleione 3c."],
	"recorder": ["science", 392, "Сигнал у Pleione", "В атлас внесены данные о месте обнаружения самописца."],
	"polaris": ["dispatch", 405, "Чей спутник?", "Записи с места гибели Тёрнера оказались в руках AAAI."],
	"done_inra": ["dispatch", 536, "Экспедиция прервана", "Пилот передал контрразведке маршрут шаттла."],
	"offer_aid": ["science", 433, "Голос из Miackce", "Лидер клонов вышел на связь."],
	"excavate": ["dispatch", 530, "Атака на склад INRA", "На Hotice 1 вскрыто подземное хранилище."],
	"reward": ["science", 454, "Улей получил помощь", "Вакцину с Hotice 1 доставили в Miackce."],
	"done_trade": ["cargo", 562, "Торговля с ульем", "Таргоиды расплатились инопланетным артефактом."],
	"done_service": ["frontier", 562, "После экспедиции", "В Miackce пилоту вернули отремонтированный корабль."],
}

var _stage := "offer"
var _log: Array[Dictionary] = []


func collecting(site: int) -> bool:
	return _stage == "excavate" and site == BUNKER


func _ready_at(sim: RefCounted, site: int) -> bool:
	if sim._escape.active or sim._departure_requested or sim.jump_seconds_left > 0.0:
		return false
	if site < 0:
		return sim.station_services_available()
	if sim.system_id != Catalog.system_of_site(site):
		return false
	if _stage == "excavate":
		return sim.landed_site == site and sim.mining.site_id == site and sim._local_drill_available()
	if site in [WRECK, BUNKER]:
		if sim.target != site or sim.docked >= 0 or (_stage == "breach" and sim.landed):
			return false
		return sim.position.distance_to(sim.target_position(site)) <= float(Catalog.site(site).radius) + 145.0 \
			and sim.speed_relative_to(site) <= 34.0
	return sim.docked == site and sim.station_services_available()


func _enabled(sim: RefCounted, action: String) -> bool:
	match action:
		"buy": return sim.credits >= TICKET
		"drill": return sim.mining.phase == Rig.STOWED
		"recover": return sim.mining.phase == Rig.READY
		"cargo": return sim.mining.free_capacity() >= 1
		"inra", "service": return sim.credits <= 1000000000 - BOUNTY
		"report":
			if _stage == "service":
				return sim.credits <= 1000000000 - BOUNTY and sim.orbit_time >= _log.back().at + SERVICE_DELAY
	return true


func status(sim: RefCounted) -> Dictionary:
	var chapter: Dictionary = CHAPTERS[_stage]
	var site := int(chapter.site)
	var ready := _ready_at(sim, site)
	var items: Array[Dictionary] = []
	for id: String in chapter.choices:
		if id == "_loaded" or (id == "drill" and sim.mining.phase != Rig.STOWED) \
				or (id == "recover" and sim.mining.phase == Rig.STOWED):
			continue
		items.append({"id": id, "name": chapter.choices[id][0], "enabled": ready and _enabled(sim, id)})
	var hint := str(chapter.hint)
	if site >= 0 and sim.system_id != Catalog.system_of_site(site):
		var distance := Catalog.jump_distance(sim.system_id, Catalog.system_of_site(site), sim.legacy_galaxy())
		hint = "%.1f св. лет. После прыжка обновите курс. Следите за топливом." % distance
	if _stage == "service":
		var t := ceili((float(_log.back().at) + SERVICE_DELAY - sim.orbit_time) / 60.0)
		if t > 0:
			hint = "До завершения работ ещё %d мин." % t
	if _stage == "excavate" and ready:
		if sim.mining.phase == Rig.READY:
			hint = "Модуль у склада. Заберите контейнер."
		elif sim.mining.phase == Rig.STOWED:
			hint = "Захват установлен. Отправьте модуль к складу."
	if _stage in ["service", "inra", "reward"] and sim.credits > 1000000000 - BOUNTY:
		hint = "Сначала освободите место на счёте для 5 000 кр."
	return {"site": site, "time": 0.0, "title": chapter.title, "text": Press.render(chapter.text, chapter.voice, Press._context(sim)),
		"stage": _stage,
		"voice": chapter.voice, "reward": 0, "hint": hint, "actions": items}


func _follow(sim: RefCounted, site: int) -> bool:
	if site < 0 or sim.jump_seconds_left > 0.0 or sim._escape.active:
		return false
	var goal := Catalog.system_of_site(site)
	if sim.system_id == goal:
		return sim.select_target(site)
	if sim.plan_route(goal):
		return true
	# Communications can supply one new jump coordinate. Check payload,
	# current fuel and military waste before exposing the next waypoint.
	var budget := minf(sim.ship.active_jump_fuel(), sim.ship.waste_budget())
	var legacy := bool(sim.legacy_galaxy())
	var distance := Catalog.jump_distance(sim.system_id, goal, legacy)
	var next := -1
	var radius: int = sim.ship.base_jump_budget(budget, sim.mining.ore_hold)
	for candidate: int in Catalog.jump_candidates(sim.system_id, radius, true, legacy):
		if not Catalog.is_generated_system(candidate):
			continue
		var separation := Catalog.jump_distance(candidate, goal, legacy)
		if separation >= distance:
			continue
		var cost := int(sim.jump_tariff(sim.system_id, candidate))
		if cost > 0 and cost <= budget:
			next = candidate
			distance = separation
	if next < 0:
		return false
	sim.cartography.mark_discovered(next, sim.orbit_time)
	return sim.plan_jump(next)


func act(sim: RefCounted, action: String) -> bool:
	var chapter: Dictionary = CHAPTERS[_stage]
	var site := int(chapter.site)
	if action == "follow":
		return _follow(sim, site)
	if action == "_loaded" or not chapter.choices.has(action) or not _ready_at(sim, site) or not _enabled(sim, action):
		return false
	match action:
		"drill", "recover":
			return sim.mine_action()
		"survey":
			if sim.cartography.observation_time(site) < 0.0 and not sim.survey_action(site):
				return false
		"cargo":
			if not sim.mining.insert_cargo("alien_artefacts", 1):
				return false
		"buy":
			sim.credits -= TICKET
		"inra":
			sim.credits += BOUNTY
		"report":
			if _stage == "service":
				sim.credits += BOUNTY
				sim.ship.hull = 100.0
	_advance(sim, action)
	return true


func loaded(sim: RefCounted) -> void:
	if collecting(sim.landed_site) and sim.mining.phase == Rig.STOWED and sim.mining.site_id == BUNKER:
		_advance(sim, "_loaded")


func _advance(sim: RefCounted, action: String) -> void:
	_stage = CHAPTERS[_stage].choices[action][1]
	_log.append({"action": action, "at": sim.orbit_time})
	var site := int(CHAPTERS[_stage].site)
	if site >= 0:
		sim.cartography.mark_discovered(Catalog.system_of_site(site), sim.orbit_time)
	sim._announce("operation_paid" if _stage.begins_with("done") else "operation_progress", CHAPTERS[_stage].title)


func enrich(sim: RefCounted, feed_id: String, edition: Dictionary) -> void:
	if edition.is_empty() or _log.is_empty():
		return
	var feed: Dictionary = Periodicals.FEEDS[feed_id]
	var at := float(edition.published_at)
	var index := Periodicals._index(feed, at)
	var before := Periodicals._epoch(feed, index - 1) if index > 0 else -1.0
	var stage := "offer"
	for entry: Dictionary in _log:
		stage = CHAPTERS[stage].choices[entry.action][1]
		if entry.at <= before or entry.at > at or not BULLETINS.has(stage):
			continue
		var bulletin: Array = BULLETINS[stage]
		if bulletin[0] != feed_id:
			continue
		var number := int(bulletin[1])
		var item: Array = Press._load_data().articles[str(number)]
		var context := Press._context(sim)
		context.epoch = float(entry.at)
		edition.articles.push_front({"id": "turner-" + stage, "title": bulletin[2],
			"source": "%s · Мик Тёрнер" % edition.title, "related_available": false, "action": "",
			"text": "%s\n\nИз архива DOS · № %d · English\n%s\n%s" % [bulletin[3], number,
				Press.render(item[1], number, context), Press.render(item[2], number, context)]})


func snapshot() -> Array[Dictionary]:
	return _log.duplicate(true)


func restore(raw: Variant, epoch: float, atlas: RefCounted) -> bool:
	if not raw is Array or raw.is_empty() or raw.size() > CHAPTERS.size():
		return false
	var stage := "offer"
	var previous := 0.0
	var log_copy: Array[Dictionary] = []
	for entry: Variant in raw:
		if not entry is Dictionary or entry.size() != 2 or not entry.get("action") is String \
				or not (entry.get("at") is int or entry.get("at") is float):
			return false
		var action := str(entry.action)
		var at := float(entry.at)
		var choices: Dictionary = CHAPTERS[stage].choices
		if not is_finite(at) or at < previous or at > epoch or not choices.has(action) or action in ["drill", "recover"]:
			return false
		# A case cannot be on board before the full deployment, drilling
		# and retrieval cycle. Allow for JSON roundoff at distant epochs.
		if action == "_loaded":
			var duration := Rig.DEPLOY_SECONDS + float(Catalog.site(BUNKER).drill_seconds) + Rig.RETURN_SECONDS
			if at + 0.001 < previous + duration:
				return false
		if stage == "service" and at + 0.00001 < previous + SERVICE_DELAY:
			return false
		if action == "survey" and (atlas.observation_time(WRECK) < 0.0 or atlas.observation_time(WRECK) > at):
			return false
		stage = choices[action][1]
		var site := int(CHAPTERS[stage].site)
		if site >= 0 and not atlas.discovered(Catalog.system_of_site(site)):
			return false
		previous = at
		log_copy.append({"action": action, "at": at})
	_log = log_copy
	_stage = stage
	return true

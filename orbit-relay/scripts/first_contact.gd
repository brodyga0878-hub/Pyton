extends RefCounted
## The first delegation to receive the translation crystal chooses which
## local resource to survey. Observations remain part of the pilot's atlas.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Civilization := preload("res://scripts/thargoid_civilization.gd")
const HIVE := Catalog.FIRST_THARGOID_SITE
const HOME := Catalog.THARGOID_SYSTEMS[0]
enum { SIGNAL, DELIVERY, ENVOY, SURVEY, RETURN, COMPLETE }

var _stage := SIGNAL
var _target := -1


func completed() -> bool:
	return _stage == COMPLETE


static func _assignment(partner: int) -> int:
	if partner in [0, 1]:
		var kind := "planet" if partner == 0 else "asteroid"
		for site: int in Catalog.mines_for(HOME):
			if Catalog.site(site).kind == kind:
				return site
	return -1


static func _supplied(civ: RefCounted) -> bool:
	# A prior delivery in this particular dock counts. Pilots who have
	# exhausted every procurement slot elsewhere qualify on trust instead.
	return civ.trust == Civilization.AID_LIMIT or civ.supplied_at(HIVE)


func _card(title: String, detail: String, label: String, ready: bool) -> Dictionary:
	return {"stage": _stage, "title": title, "detail": detail, "action_label": label, "can_act": ready,
		"target": _target}


func status(sim: RefCounted) -> Dictionary:
	var local: bool = sim.system_id == HOME and sim.jump_seconds_left <= 0.0 \
		and not sim._escape.active and not sim._departure_requested
	var docked: bool = local and sim.docked == HIVE and sim.station_services_available()
	match _stage:
		SIGNAL:
			var ready: bool = sim.thargoid_level(HIVE) > 0
			var hint := "Дождитесь открытия улья в Miackce. Сигнал появится, когда заработает форпост."
			if ready:
				hint = "Принят сигнал из улья Miackce. Запишите его для расшифровки." if local \
					else "Перейдите в Miackce. В разделе «Таргоиды» примите сигнал улья и задайте курс."
			return _card("Сигнал Miackce", hint, "Записать сигнал", ready and local)
		DELIVERY:
			var supplied := _supplied(sim.thargoids)
			var hint := "Пристыкуйтесь к улью Miackce. Подготовьте два кристалла для поставки и переговоров."
			if supplied:
				hint = "Улей признаёт прежние поставки. Подтвердите контакт в доке Miackce. Повторно сдавать груз не нужно."
			elif docked and sim.credits > 1000000000 - Civilization.PRICES.crystal:
				hint = "На счёте нет места для выплаты за кристалл. Потратьте часть кредитов и повторите поставку."
			elif docked:
				hint = "Улей заплатит %d кр. за кристалл. Оставьте ещё один для переговоров. Кристаллы ищите на рынке или на спутнике Quwaack I-а." % Civilization.PRICES.crystal
			var ready: bool = docked and (supplied or sim.thargoid_status().colonies[0].can_deliver)
			var card := _card("Поставка в улей", hint, "Подтвердить" if supplied else "Передать 1 кристалл", ready)
			card["confirm"] = not supplied
			return card
		ENVOY:
			var partner: int = sim.diplomacy.first_partner
			var hint := "Справа нажмите «Переговоры» у одной из фракций. Нужен 1 кристалл. Содружеству нужен замер планеты, Лиге — астероида."
			if partner >= 0:
				var subject := "Содружество просит исследовать Miackce I" if partner == 0 \
					else "Лига просит исследовать астероид в Miackce"
				hint = subject + ". Получите задание в доке Miackce. Перед взлётом проверьте топливо."
			elif not docked:
				hint = "Вернитесь в док Miackce для переговоров. Возьмите с собой один кристалл."
			return _card("Первый посол", hint, "Взять задание", docked and partner >= 0)
		SURVEY:
			var scanned: bool = sim.cartography.observation_time(_target) >= 0.0
			var site := Catalog.site(_target)
			var subject := "планеты" if site.kind == "planet" else "астероида"
			var hint := "В Miackce выберите «%s» и нажмите «Авто». После посадки вернитесь сюда и запишите замер." % site.name
			if sim.docked >= 0 or sim.landed_site >= 0:
				hint = "Взлетите. " + hint
			if scanned:
				hint = "Наблюдение уже есть в атласе. В системе Miackce приложите его к отчёту."
			elif local and sim.body_dossier(_target).can_scan:
				return _card("Замер " + subject, "Вы в пределах дальности сканера. Запишите данные для совместного атласа.", "Записать замер", true)
			return _card("Замер " + subject, hint, "Взять из атласа" if scanned else "Записать замер", local and scanned)
		RETURN:
			var hint := "Пристыкуйтесь к улью Miackce и передайте отчёт. Награда — координаты шести систем и скидка на топливо."
			if sim.landed_site >= 0:
				hint = "Взлетите с поверхности. " + hint
			elif docked:
				hint = "Улей ждёт отчёт. В обмен вы получите координаты шести систем и скидку на топливо."
			return _card("Возврат в улей", hint, "Передать отчёт", docked)
	return _card("Навигация по сигналам", "На карте отмечены шесть систем. В ульях топливо дешевле на 1 кр. за единицу. Станции открываются по мере строительства.", "Завершено", false)


func act(sim: RefCounted) -> bool:
	if not status(sim).can_act:
		return false
	var message := ""
	match _stage:
		SIGNAL:
			message = "Ответ Miackce записан. Улей запрашивает поставку кристалла."
		DELIVERY:
			message = "Улей принял подтверждение прежних поставок."
			if not _supplied(sim.thargoids):
				if not sim.thargoid_action("deliver", HIVE):
					return false
				message = sim.status_message
		ENVOY:
			_target = _assignment(sim.diplomacy.first_partner)
			if _target < 0:
				return false
			message = "Цель для замера — «%s»." % Catalog.site(_target).name
		SURVEY:
			if sim.cartography.observation_time(_target) < 0.0 and not sim.survey_action(_target):
				return false
			message = "Данные в отчёте. Вернитесь в улей Miackce."
		RETURN:
			var opened := 0
			for system: int in Catalog.THARGOID_SYSTEMS:
				if sim.cartography.mark_discovered(system, sim.orbit_time):
					opened += 1
			message = "Первый контакт завершён. Новых отметок на карте — %d. В ульях действует скидка на топливо." % opened
	_stage += 1
	sim._announce("first_contact", message)
	return true


func snapshot() -> Dictionary:
	return {"stage": _stage, "target": _target}


func restore(raw: Variant, civ: RefCounted, diplomacy: RefCounted, atlas: RefCounted) -> bool:
	if not raw is Dictionary or raw.size() != 2 or not _integer(raw.get("stage"), SIGNAL, COMPLETE) \
			or not _integer(raw.get("target"), -1, Catalog.SITE_ID_LIMIT - 1):
		return false
	var stage := int(raw.stage)
	var target := int(raw.target)
	if stage >= DELIVERY and (civ.level(HIVE) < 1 or not atlas.discovered(HOME)):
		return false
	if stage >= ENVOY and not _supplied(civ):
		return false
	if stage >= SURVEY:
		var partner: int = diplomacy.first_partner
		if partner not in [0, 1] or diplomacy.talks(partner) < 1 or target < 0 or target != _assignment(partner):
			return false
	elif target != -1:
		return false
	if stage >= RETURN and atlas.observation_time(target) < 0.0:
		return false
	if stage == COMPLETE:
		for system: int in Catalog.THARGOID_SYSTEMS:
			if not atlas.discovered(system):
				return false
	_stage = stage
	_target = target
	return true


static func _integer(value: Variant, low: int, high: int) -> bool:
	return (value is int or value is float) and is_finite(float(value)) and low <= value and value <= high and floorf(value) == value

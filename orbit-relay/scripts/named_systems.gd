extends RefCounted
## Hand-written histories and permanent staffing ranges for the inhabited core.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")

const IDS := [Catalog.HOME_SYSTEM, Catalog.VELAR_SYSTEM, Catalog.FRINGE_SYSTEM,
	Catalog.HEATHER_SYSTEM, Catalog.LIMIT_SYSTEM, Catalog.BINARY_SYSTEM]
const ARCHIVE := {
	Catalog.HOME_SYSTEM: ["Как появились три порта",
		"Маяк‑7 начинался как диспетчерская для шахтёрских судов. Когда поток руды перегрузил причал, ремонт и смену экипажей перенесли в Тихий порт. Перевал отдали грузовым дальним рейсам. Три причала принадлежат одному союзу, но сами решают, что закупать и по какой цене.",
		"Ледяные луны и комета Дымка снабжали первые поселения водой. У Янтаря позже оборудовали безопасные маршруты подхода для сбора водорода. Пилоты с пустым прыжковым баком по-прежнему могут пополнить его здесь."],
	Catalog.VELAR_SYSTEM: ["Орбита и поверхность Лазури",
		"Створ вырос вокруг ремонтных мастерских, а Гранитный причал принял грузовые линии. Для тяжёлых запчастей на Лазури оставили открытую площадку Откос. За ней построили закрытый ангар, где можно обслуживать суда вдали от открытой палубы.",
		"После передачи портов Веларской лиге орбитальные и наземные службы подчинились общей таможне. Скальная Терраса сохранила старые аварийные маяки. Диспетчеры до сих пор проверяют по ним маршруты спасения."],
	Catalog.FRINGE_SYSTEM: ["Перевалка у рубежа",
		"На Кромку сначала ходили за кристаллами с астероида Рубец. Когда дальние рейсы начали останавливаться здесь на ремонт, первый причал назвали Рубежом. Второй порт, Свод, принял склады и расчёты между грузовыми линиями.",
		"Через Свод заказывают маяки для навигации и отправляют снабжение на места строительства новых станций. У местных капитанов до сих пор больше опыта в перевозке оборудования, чем в дальних пассажирских рейсах."],
	Catalog.HEATHER_SYSTEM: ["Площадка первого форпоста",
		"Вереск выбрали для первой стройки по двум разным источникам снабжения. На Ковыле лежит строительная руда, а с Ломи можно получить лёд. До открытия постоянного причала экспедиция должна проверить площадки и привезти энергетику и оборудование из действующих портов.",
		"Проект не закреплял систему за одной фракцией. После ввода в строй контроль переходит к стороне, которая оплатила и обеспечила экспедицию. Дальнейшая власть зависит от событий на рубеже."],
	Catalog.LIMIT_SYSTEM: ["Дальний узел",
		"Расположение Предела позволило проложить навигационный коридор за Вереском. Северину выбрали для наземной разведки, а кристаллы из Стежки заложили в расчёт будущего снабжения. Настоящие рейсы начнутся только после ввода Дальнего узла в строй.",
		"Перевозчики считают Предел резервным выходом для полётов дальше от населённого ядра. Из-за длинной линии снабжения на узле каждый склад ведёт отдельный учёт запасов."],
	Catalog.BINARY_SYSTEM: ["Пара звёзд Элиоры",
		"Элиору картографы выделили по двум источникам света с общим центром движения. Позже на снимках обнаружились каменистая планета и её небольшая луна. Для пролёта у обоих солнц пилоту нужен расчёт относительно барицентра.",
		"Постоянных портов в системе нет. Исследовательские рейсы рассчитывают обратный переход заранее или сами собирают водород возле подходящей звезды."],
}

# Separate facilities use registry ranges, while a planned port contributes only after opening.
const PERMANENT_STAFF := {
	0: Vector2i(340, 620), 1: Vector2i(220, 460), 3: Vector2i(410, 780),
	10: Vector2i(720, 1200), 11: Vector2i(490, 860),
	Catalog.GROUND_PAD: Vector2i(24, 48), Catalog.GROUND_HANGAR: Vector2i(34, 76),
	Catalog.FRINGE_ARRIVAL_PORT: Vector2i(160, 300), Catalog.FRINGE_SECOND_PORT: Vector2i(220, 410),
	Catalog.HEATHER_PORT: Vector2i(44, 94), Catalog.LIMIT_PORT: Vector2i(38, 84),
}


static func generated_archive(system_id: int, operational_ports: Array) -> Array[String]:
	var counts := {"star": 0, "planet": 0, "moon": 0, "asteroid": 0, "comet": 0, "gas": 0}
	var resources := PackedStringArray()
	var hierarchy := PackedStringArray()
	var primary := Catalog.star_for(system_id)
	for id: int in Catalog.targets_for(system_id):
		var site := Catalog.site(id)
		var kind := str(site.get("kind", ""))
		if counts.has(kind): counts[kind] += 1
		if Catalog.is_mine_site(id):
			var resource := str({"ore": "руда", "crystal": "кристаллы", "ice": "лёд"}.get(site.get("resource", ""), ""))
			if not resource.is_empty() and resource not in resources: resources.append(resource)
		if kind == "port" or (id == primary and not site.has("dos_frame")): continue
		var period := Orbit.period(id)
		if period <= 0.0: continue
		var parent := Orbit.orbit_parent(id)
		var name := str(Catalog.site(parent if parent >= 0 else primary).name)
		if site.has("dos_frame"):
			name = "центр масс «%s»" % site.dos_frame.name
		hierarchy.append("%s → %s · период модели %.1f с." % [site.name, name, period])
	var result: Array[String] = ["Структура системы и навигация"]
	if Catalog.has_dos_system(system_id):
		result.append("Имена объектов взяты из архива DOS. Дополнительные объекты кампании сохранены. Периоды и расстояния относятся к модели полёта.")
	else:
		result.append("Авторский процедурный мир. Размеры, периоды и расстояния ниже относятся к игровой модели; это не запись наблюдательного астрономического каталога.")
	result.append("Звёзд: %d; каменистых планет: %d; лун: %d; астероидов: %d; комет: %d; газовых гигантов: %d." % [counts.star, counts.planet, counts.moon, counts.asteroid, counts.comet, counts.gas])
	if not hierarchy.is_empty(): result.append("Родители орбит:\n" + "\n".join(hierarchy))
	if not resources.is_empty(): result.append("Ресурсы, отмеченные в каталоге: " + ", ".join(resources) + ". Текущий остаток залежи проверяется при обследовании и добыче.")
	if operational_ports.is_empty():
		result.append("Действующих портов нет. Рассчитайте обратный прыжок заранее; сборщик водорода работает у отмеченных звёзд" + (" и в верхних слоях газовых гигантов." if counts.gas > 0 else "."))
	else:
		var ports := PackedStringArray()
		for port: int in operational_ports: ports.append(str(Catalog.site(port).name))
		result.append("Действующие порты: " + ", ".join(ports) + ". Допуск к стыковке и доступные товары показывают службы выбранного порта.")
	if Catalog.system(system_id).has("settlement_profile"):
		result.append(str(Catalog.system(system_id).settlement_profile.purpose))
	if counts.gas > 0: result.append("У газовых гигантов нет твёрдой посадочной поверхности. Для посадки и бурового модуля выбирайте каменистые тела и луны.")
	return result


static func population(ports: Array) -> Vector2i:
	var total := Vector2i.ZERO
	for port: int in ports:
		total += Catalog.site(port).get("settlement_staff", PERMANENT_STAFF.get(port, Vector2i.ZERO))
	return total

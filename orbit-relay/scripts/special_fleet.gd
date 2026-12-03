extends RefCounted
## Service vessels on continuous holding tracks at the three main ports.

const Catalog := preload("res://scripts/sector_catalog.gd")
const Text := preload("res://scripts/flight_text.gd")
const SHIFT_SECONDS := 240.0
const SHIFTS_PER_PORT := 4
const HOLD_PERIOD := 124.0

const VESSELS := [
	{"id": "loop", "name": "Спасатель «Петля»", "name_en": "Rescue cutter Loop", "job": "Спасательная вахта", "job_en": "Rescue watch",
		"report": "Дежурим у внешнего створа. При аварийном вызове можем отдать немного реактивного топлива.",
		"report_en": "We're on station outside the dock. An emergency call can get you a little reaction fuel.",
		"shape": "fork", "size": Vector3(3.8, 1.7, 7.4), "paint": Color("d5b6a0"), "accent": Color("ff7359"), "aid": true},
	{"id": "cipher", "name": "Почтовый автомат «Шифр»", "name_en": "Mail drone Cipher", "job": "Беспилотная связь", "job_en": "Automated mail service",
		"report": "Автоматический ответ. Накопленные пакеты ждут окна передачи наземному узлу.",
		"report_en": "Automated reply. Buffered messages await a transmission window to the surface relay.",
		"shape": "antenna", "size": Vector3(2.6, 1.2, 4.8), "paint": Color("c4a97b"), "accent": Color("f9e48e")},
	{"id": "seam", "name": "Буксир «Шов»", "name_en": "Tug Stitch", "job": "Портовая буксировка", "job_en": "Port towing",
		"report": "Держим внешнюю линию, пока диспетчер освобождает створ для следующей буксировки.",
		"report_en": "Holding on the outer lane until port control clears the gate for the next tow.",
		"shape": "fork", "size": Vector3(4.5, 2.4, 6.8), "paint": Color("a0a9b5"), "accent": Color("ffb76a")},
	{"id": "rail", "name": "Навалочник «Рельс»", "name_en": "Bulk carrier Rail", "job": "Перевозка сыпучих грузов", "job_en": "Bulk freight",
		"report": "Проверяем затворы контейнеров. Выгрузка сыпучего груза идёт за пределами центрального створа.",
		"report_en": "Checking the container gates. Bulk unloading takes place outside the main approach.",
		"shape": "hold", "size": Vector3(6.6, 3.8, 13.8), "paint": Color("a58f7e"), "accent": Color("ffda80")},
	{"id": "contour", "name": "Картограф «Изолиния»", "name_en": "Survey vessel Contour", "job": "Съёмка рельефа", "job_en": "Terrain survey",
		"report": "Закончили проход над Лазурью. Переносим съёмку рельефа в портовый архив.",
		"report_en": "The pass over Lazur is complete. We're bringing the terrain survey to the port archive.",
		"shape": "panels", "size": Vector3(5.5, 1.45, 7.8), "paint": Color("6f98ab"), "accent": Color("95efda")},
	{"id": "droplet", "name": "Атмосферный зонд «Капля»", "name_en": "Atmospheric probe Droplet", "job": "Атмосферные измерения", "job_en": "Atmospheric sampling",
		"report": "Автоматический ответ. Нагрев датчиков в норме. Следующая серия измерений начнётся после калибровки.",
		"report_en": "Automated reply. Sensor temperature is normal. The next sampling run follows calibration.",
		"shape": "antenna", "size": Vector3(2.4, 1.8, 5.3), "paint": Color("607ea3"), "accent": Color("9ccaff")},
	{"id": "rivet", "name": "Ремонтный борт «Заклёпка»", "name_en": "Repair tender Rivet", "job": "Орбитальный ремонт", "job_en": "Orbital maintenance",
		"report": "Рабочие рамы закреплены. Порт принимает заказы на ремонт через свой сервис.",
		"report_en": "The workframes are secured. Repair orders go through the port's service desk.",
		"shape": "frame", "size": Vector3(6.0, 2.8, 8.8), "paint": Color("9b9f82"), "accent": Color("deef9b")},
	{"id": "ledger", "name": "Командный борт «Регистр»", "name_en": "Command ship Ledger", "job": "Координация патрулей", "job_en": "Patrol coordination",
		"report": "Координируем дозоры. Держите канал порта свободным до выдачи разрешения на сближение.",
		"report_en": "We're coordinating patrols. Keep the port channel clear until approach clearance is issued.",
		"shape": "bridge", "size": Vector3(6.2, 3.5, 11.6), "paint": Color("789b9a"), "accent": Color("b2f6d5"), "patrol": true},
	{"id": "farwake", "name": "Крейсер «Дальний след»", "name_en": "Long-range cruiser Far Wake", "job": "Дальняя экспедиция", "job_en": "Long-range expedition",
		"report": "Вернулись из дальнего рейса. До следующего вылета меняем экипаж и пополняем запас.",
		"report_en": "Back from a long-range cruise. We are rotating the crew and replenishing supplies before departure.",
		"shape": "bridge", "size": Vector3(7.5, 4.1, 16.0), "paint": Color("9c8ea9"), "accent": Color("d5b0ff")},
	{"id": "crossbeam", "name": "Инженерный челнок «Коромысло»", "name_en": "Engineering shuttle Crossbeam", "job": "Доставка смены", "job_en": "Engineering crew transfer",
		"report": "Везём смену и направляющие для внешней фермы. Пассажирской посадки на эту вахту нет.",
		"report_en": "Carrying a work crew and guide rails for the outer truss. This watch does not take passengers.",
		"shape": "frame", "size": Vector3(4.6, 2.0, 6.9), "paint": Color("b9a480"), "accent": Color("f2c689")},
	{"id": "moraine", "name": "Разведочный аппарат «Морена»", "name_en": "Prospecting craft Moraine", "job": "Обследование астероидов", "job_en": "Asteroid prospecting",
		"report": "Готовим следующий промер обломков. Держимся в стороне от обычной линии сближения.",
		"report_en": "Preparing the next debris survey. We're holding clear of the normal docking approach.",
		"shape": "panels", "size": Vector3(4.0, 2.4, 6.1), "paint": Color("8a81a6"), "accent": Color("e8b3e4")},
	{"id": "axis", "name": "Эскорт «Осевой»", "name_en": "Escort ship Axis", "job": "Сопровождение транспорта", "job_en": "Transport escort",
		"report": "Приняли дежурство у Рубежа. До выхода транспорта держим свободный коридор возвращения.",
		"report_en": "We've taken the watch near the frontier port. Holding the return corridor open until the transport departs.",
		"shape": "panels", "size": Vector3(7.3, 1.85, 9.4), "paint": Color("85999a"), "accent": Color("82e0ff"), "patrol": true},
]

const GROUP_BY_SYSTEM := {Catalog.HOME_SYSTEM: 0, Catalog.VELAR_SYSTEM: 1, Catalog.FRINGE_SYSTEM: 2}


static func profile(id: String) -> Dictionary:
	for vessel: Dictionary in VESSELS:
		if vessel.id == id:
			return vessel.duplicate()
	return {}


static func shift(sim: RefCounted) -> Dictionary:
	var system := int(sim.system_id)
	if sim.jump_seconds_left > 0.0 or not GROUP_BY_SYSTEM.has(system):
		return {}
	var port := int(Catalog.system(system).arrival_port)
	if not sim.station_operational(port):
		return {}
	var epoch := float(sim.orbit_time)
	var index := int(floorf(epoch / SHIFT_SECONDS)) % SHIFTS_PER_PORT
	var group := int(GROUP_BY_SYSTEM[system]) * SHIFTS_PER_PORT
	var vessel: Dictionary = VESSELS[group + index]
	return {"id": vessel.id, "port": port, "current": Text.field(vessel, "name"),
		"next": Text.field(VESSELS[group + (index + 1) % SHIFTS_PER_PORT], "name"),
		"remaining": ceili(SHIFT_SECONDS - fposmod(epoch, SHIFT_SECONDS)), "index": index}


static func track(sim: RefCounted, schedule: Dictionary) -> Dictionary:
	var port := int(schedule.port)
	var rate := TAU / HOLD_PERIOD
	var angle := fposmod(float(sim.orbit_time), HOLD_PERIOD) * rate + (int(schedule.index) + 1.0) * 0.78
	var offset := Vector3(310.0 * cos(angle), 205.0 + 26.0 * sin(2.0 * angle), 224.0 * sin(angle))
	var drift := Vector3(-310.0 * sin(angle), 52.0 * cos(2.0 * angle), 224.0 * cos(angle)) * rate
	return {"position": sim.target_position(port) + offset, "drift": sim.target_velocity(port), "lane_velocity": drift}

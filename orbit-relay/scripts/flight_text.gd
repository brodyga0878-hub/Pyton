extends RefCounted

const MESSAGES := {
	"LINK_TITLE": ["Видеоканал", "Video link"],
	"LINK_SHORTCUT": ["Связь", "Comms"],
	"LINK_CONNECTING": ["Настройка канала", "Connecting"],
	"LINK_IDENTIFYING": ["Проверка сигнала", "Identifying signal"],
	"LINK_OPEN": ["Приём", "Receiving"],
	"LINK_LOST": ["Сигнал потерян", "Signal lost"],
	"LINK_CLOSE": ["Завершить связь", "End transmission"],
	"LINK_NEXT": ["Другой канал", "Next channel"],
	"LINK_RECEIPT": ["Ответ", "Response"],
	"LINK_PILOT_LINE": ["Вы · %s", "You · %s"],
	"LINK_TRANSMITTING": ["Запрос передаётся…", "Transmitting request…"],
	"LINK_STATION_TITLE": ["Диспетчер · %s", "Traffic control · %s"],
	"LINK_STATION_DETAIL": ["Причал занят вашим кораблём. Услуги доступны в меню порта.", "Your ship is berthed. Services are available from the port menu."],
	"LINK_GREETING_STATION": ["Диспетчер порта на связи.", "Port control here. We have you on the channel."],
	"LINK_GREETING_PATROL": ["Говорит дозор. Принимаю запрос.", "Patrol here. Go ahead with your request."],
	"LINK_GREETING_SHIP": ["Слышу вас. Готов принять запрос.", "I read you. What do you need?"],
	"LINK_GREETING_DISPATCH": ["Диспетчер слушает.", "Dispatch listening."],
	"LINK_RETRY": ["Команда недоступна. Проверьте состояние канала.", "Command unavailable. Check the connection."],
	"LINK_DISPATCH": ["Диспетчерская связь", "Dispatch"],
	"LINK_DISPATCH_DETAIL": ["Выберите доступный корабль или вызовите помощь.", "Choose a ship in range or call for assistance."],
	"LINK_TARGET_LOST": ["Выбранный контакт вне зоны связи.", "The selected contact is out of comms range."],
	"LINK_SHIP_SIGNAL": ["%s · %.0f м\nСближение %+.1f м/с · корпус %.0f%%", "%s · %.0f m\nClosing %+.1f m/s · hull %.0f%%"],
	"LINK_REPORT": ["Запросить данные", "Request ship data"],
	"LINK_REPORT_RANGE": ["Корабль должен быть в пределах 1,8 км.", "The ship must be within 1.8 km."],
	"LINK_ROUTE": ["Маршрут к порту", "Request port route"],
	"LINK_ROUTE_REQUIRED": ["Нужны дружественный корабль в зоне связи и действующий порт.", "Requires a friendly ship in range and an operating port."],
	"LINK_DISTRESS": ["Вызвать помощь", "Call for assistance"],
	"LINK_DISTRESS_AIRBORNE": ["Вызов помощи доступен в открытом полёте.", "Assistance is available in open flight."],
	"LINK_DISTRESS_REQUIRED": ["Нужны топливо ниже 6 ед., дружественное судно в пределах 260 м и пауза 360 с между вызовами.", "Requires fuel below 6 units, a friendly ship within 260 m and 360 s between calls."],
	"LINK_LAW": ["Служба порядка · %s", "Law enforcement · %s"],
	"LINK_WANTED": ["Розыск %d · взыскания %d кр.", "Wanted %d · fines %d cr"],
	"LINK_LAST_CASE": ["Последняя запись: %s.", "Most recent offence: %s."],
	"LINK_ANSWER_TIME": ["Срок ответа %d с.", "Time to respond: %d s."],
	"LINK_RELEASE_TIME": ["Освобождение через %d с или после урегулирования.", "Release in %d s or after settlement."],
	"LINK_ANSWER": ["Ответить дозору", "Answer patrol"],
	"LINK_ALREADY_ANSWERED": ["Данные уже переданы.", "Identification has already been sent."],
	"LINK_PAY": ["Оплатить взыскания", "Pay fines"],
	"LINK_PAY_REQUIRED": ["Для оплаты нужны средства и открытые переговоры.", "Payment requires available funds and active negotiations."],
	"LINK_CONTEST": ["Оспорить", "Contest case"],
	"LINK_CONTEST_REQUIRED": ["Возражение доступно один раз после ответа или в порту.", "You can contest once after replying or while at port."],
	"LINK_BRIBE": ["Предложить 120 кр.", "Offer 120 cr"],
	"LINK_BRIBE_REQUIRED": ["Недостаточно средств или предложение уже сделано.", "Insufficient funds or offer already made."],
	"LINK_SETTLE": ["Закрыть дело", "Close case"],
	"LINK_RELEASE": ["Освободиться", "Request release"],
	"LINK_RELEASE_REQUIRED": ["Погасите взыскания или дождитесь окончания задержания.", "Pay your fines or wait for detention to end."],
	"LINK_HOSTILE_REPLY": ["Принимаю только опознавательные запросы.", "I only answer identification requests."],
	"LINK_PORT_REPLY": ["Могу передать координаты порта.", "I can send the port coordinates."],
	"LINK_SHIPMENT": ["Пункт назначения «%s». %s", "Destination: %s. %s"],
	"LINK_CARGO_AMOUNT": ["%s · %d ед.", "%s · %d units"],
	"LINK_CARGO_EMPTY": ["Трюм пуст.", "The hold is empty."],
	"LINK_SHIP_REPLY": ["«%s». Скорость %.0f м/с, корпус %.0f%%. %s", "‘%s’. Speed %.0f m/s, hull %.0f%%. %s"],
	"LINK_ROUTE_REPLY": ["В навигацию передан курс на «%s».", "Course for %s sent to navigation."],
	"LINK_DISTRESS_REPLY": ["«%s» передал %.1f ед. аварийного топлива прямо в бак.", "‘%s’ transferred %.1f units of emergency fuel directly to your tank."],
	"CAMERA_EXTERIOR": ["Сзади", "Chase"],
	"CAMERA_COCKPIT": ["Кабина", "Cockpit"],
	"CAMERA_REAR": ["Назад", "Rear"],
	"CAMERA_OBSERVER": ["Сбоку", "Observer"],
	"CAMERA_MISSILE": ["Ракета", "Missile"],
	"CAMERA_ORBIT": ["Облёт", "Orbit"],
	"CAMERA_ORBIT_EXIT": ["Выйти", "Exit"],
	"CAMERA_ORBIT_DRAG": ["Проведите по свободной части экрана, чтобы повернуть камеру", "Drag on the flight view to orbit the ship"],
	"CAMERA_TURRET_TOP": ["Верхняя", "Top"],
	"CAMERA_TURRET_BOTTOM": ["Нижняя", "Bottom"],
	"CAMERA_TURRET_EXIT": ["Выйти", "Exit"],
	"CAMERA_TURRET_DRAG": ["Ведите по экрану, чтобы направить турель", "Drag on the flight view to aim the turret"],
	"CAMERA_TURRET_WAIT": ["Турель наводится.", "Turret is moving into position."],
	"CAMERA_NEXT": ["Следующий ракурс «%s» (F1)", "Next camera: %s (F1)"],
	"CAMERA_LOCK_REQUIRED": ["Нужны ракетная телеметрия и активная ракета", "Requires missile telemetry and an active missile"],
	"AIM_LOCK": ["Захват", "Lock"],
	"AIM_LOCK_TOOLTIP": ["Захватить корабль у прицела (.)", "Lock a ship near the reticle (.)"],
	"AIM_LOCK_EMPTY": ["Подведите прицел к доступной цели.", "Bring the reticle onto a lockable target."],
	"COMBAT_EVASIVE": ["уклоняется", "evading"],
	"COMBAT_FIRE": ["Огонь", "Fire"],
	"COMBAT_FIRE_HINT": ["Удерживайте для огня · X — одиночный выстрел", "Hold to fire · X — single shot"],
	"COMBAT_ECM": ["РЭБ", "ECM"],
	"COMBAT_ECM_HINT": ["Сбить приближающуюся ракету", "Intercept the incoming missile"],
	"COMBAT_HEAT": ["%s · нагрев %d%%", "%s · heat %d%%"],
	"COMBAT_SHIELD": ["Щит %d / %d ед.", "Shields %d / %d"],
	"COMBAT_SHIELD_EMPTY": ["Щит 0 ед.", "Shields 0"],
	"COMBAT_ECM_DAMAGED": ["Повреждено устройство РЭБ", "ECM unit damaged"],
	"COMBAT_LASER_DAMAGED": ["Повреждён лазер «Нить»", "Thread laser damaged"],
	"COMBAT_INCOMING": ["Приближается ракета · %d м", "Incoming missile · %d m"],
	"COMBAT_PULSE_STOCK": ["Импульс %d", "Pulse %d"],
	"COMBAT_MISSILE_SLOT": ["Слот %d", "Slot %d"],
	"COMBAT_MISSILE_EMPTY": ["Нет ракет", "No missiles"],
	"COMBAT_MISSILE_NEXT": ["Выбрать следующую заряженную ракету (])", "Select the next loaded missile (])"],
	"COMBAT_MISSILE_STOCK": ["Пуск %d", "Launch %d"],
	"COMBAT_MISSILE_HINT": ["Пуск «%s» (Z)", "Launch %s (Z)"],
	"COMBAT_DECOY_STOCK": ["Ловушки %d", "Decoys %d"],
	"COMBAT_DECOY_HINT": ["Выпустить ложную цель ([)", "Deploy a decoy ([)"],
	"COMBAT_PAUSED": ["Время на паузе.", "Time is paused."],
	"COMBAT_COMPUTER_SHORTCUT": ["Бой", "Combat"],
	"COMBAT_COMPUTER_TOOLTIP": ["Боевой компьютер (0). Нужен навигационный компьютер.", "Combat computer (0). Requires the navigation computer."],
	"FLIGHT_PANEL_MENU": ["Меню", "Menu"],
	"FLIGHT_PANEL_CLOSE": ["Закрыть", "Close"],
	"GEAR_CONTROL": ["Шасси", "Gear"],
	"GEAR_PROGRESS": ["Шасси %d%%", "Gear %d%%"],
	"GEAR_EXTENDING": ["Выпуск шасси · %d%%", "Extending gear · %d%%"],
	"GEAR_RETRACTING": ["Уборка шасси · %d%%", "Retracting gear · %d%%"],
	"GEAR_APPROACH_PROGRESS": ["Выпуск · %d%%", "Extending · %d%%"],
	"GEAR_STOWED": ["Шасси убрано", "Gear retracted"],
	"GEAR_LOCKED": ["Шасси выпущено", "Gear down and locked"],
	"GEAR_WAIT": ["Дождитесь фиксации шасси.", "Wait for the gear to lock."],
	"GEAR_EXTEND": ["Выпустить шасси", "Extend gear"],
	"GEAR_EXTEND_HINT": ["Выпустить шасси (Y)", "Extend gear (Y)"],
	"GEAR_RETRACT_HINT": ["Убрать шасси (Y)", "Retract gear (Y)"],
	"AUTOPILOT_STOP_APPROACH": ["Остановить авто", "Stop autopilot"],
	"NAV_TITLE": ["Объекты системы", "System objects"],
	"NAV_SHORTCUT": ["Цели", "Targets"],
	"NAV_CLOSE": ["Закрыть", "Close"],
	"NAV_LIST": ["К целям", "Targets"],
	"NAV_NO_COMPUTER": ["Список целей доступен с навигационным компьютером.", "Install a navigation computer to use the target list."],
	"NAV_BEARING": ["Пеленг %+.0f° · угол %+.0f°", "Bearing %+.0f° · elevation %+.0f°"],
	"NAV_LABELS_ON": ["Подписи вкл.", "Labels on"],
	"NAV_LABELS_OFF": ["Подписи выкл.", "Labels off"],
	"NAV_GUIDE_ON": ["Коридор вкл.", "Guide on"],
	"NAV_GUIDE_OFF": ["Коридор выкл.", "Guide off"],
	"NAV_SHIPS_ON": ["Корабли вкл.", "Ships on"],
	"NAV_SHIPS_OFF": ["Корабли выкл.", "Ships off"],
	"SCANNER": ["Сканер", "Scanner"],
	"SCANNER_NOSE": ["НОС", "BOW"],
	"SCANNER_RANGE": ["%d м", "%d m"],
	"SCANNER_NONE": ["В пределах сканера нет кораблей.", "No ships in scanner range."],
	"SCANNER_PICK": ["Выберите контакт в списке.", "Select a contact."],
	"SCANNER_ALTITUDE": ["%d м · высота %+.0f м", "%d m · altitude %+.0f m"],
	"SCANNER_MAPPER": ["Досье доступно с радаром-картографом.", "Fit a radar mapper to read the dossier."],
	"SCANNER_LOCK": ["Взять на прицел", "Lock target"],
	"SCANNER_CLEAR": ["Снять захват", "Clear lock"],
	"SCANNER_LOCKED": ["Захват · %s", "Lock · %s"],
	"SCANNER_DETAIL": ["%s · %.1f м/с · корпус %.0f%%", "%s · %.1f m/s · hull %.0f%%"],
	"SCANNER_RAIDER": ["Рейдер", "Raider"],
	"SCANNER_CONVOY": ["Конвой", "Convoy"],
	"SCANNER_TRADER": ["Транспорт", "Transport"],
	"SCANNER_PATROL": ["Патруль", "Patrol"],
	"SCANNER_RELAY": ["Ретранслятор", "Relay"],
	"SCANNER_SHIP": ["Судно", "Vessel"],
}

static var _installed := false
static var _language := 0


static func set_language(language: int) -> void:
	if not _installed:
		for index in range(2):
			var catalogue := Translation.new()
			catalogue.locale = "ru" if index == 0 else "en"
			for key: String in MESSAGES:
				catalogue.add_message(key, MESSAGES[key][index])
			TranslationServer.add_translation(catalogue)
		_installed = true
	_language = clampi(language, 0, 1)
	var locale := "ru" if _language == 0 else "en"
	if TranslationServer.get_locale() != locale:
		TranslationServer.set_locale(locale)


static func text(key: String) -> String:
	if not _installed:
		set_language(_language)
	return TranslationServer.translate(key)


static func field(entry: Dictionary, key: String) -> String:
	var fallback := str(entry.get(key, ""))
	return str(entry.get(key + "_en", fallback)) if _language == 1 else fallback

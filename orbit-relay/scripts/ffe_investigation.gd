extends RefCounted
## Adaptation of the Turner / INRA / Thargoid messages in D1699.
## State is derived from a bounded log of choices. A saved stage is never trusted.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Periodicals := preload("res://scripts/periodicals.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const DOS := preload("res://scripts/dos_outfitting.gd")
const Hangar := preload("res://scripts/turner_hangar.gd")
const Tracker := preload("res://scripts/turner_interception.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const REQUIEM_DELAY := 48.0 * 3600.0
const DONATION := 1000
const CONSTRUCTION_DELAY := 2.0 * 3600.0
const CULLODEN := 1764890783
const AAAI := 1764890782
const WRECK := 1764891677
const SHUTTLE := 1764891696
const HIVE := Catalog.FIRST_THARGOID_SITE
const BUNKER := 2850003
const WERNER := Catalog.FIRST_STORY_PORT
const AGENT_DELAY := 20.0
const ANSWER_WINDOW := 30.0
const EXTRACTION_FEE := 100000
const INRA_PAYMENT := 100000
const BOUNTY := 5000
const TICKET := 100
const SERVICE_DELAY := 3600.0
# Only group adjacent lines belonging to the current choice. The primary
# letter remains a valid reference for earlier readers of status.voice.
const TRANSCRIPTS := {
	"agent_offer": [78, 79, 82], "agent_call": [85, 86, 88, 90],
	"destination": [89, 90], "warning": [87, 90], "evacuation": [91, 92],
	"debrief": [94, 95], "proposal": [101, 102, 103, 104],
	"container": [105, 106, 107, 108, 109, 110], "terms": [111, 112, 113, 114, 115],
	"stolen": [142, 143, 134],
}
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
		"text": "Мередит приглашает вас на церемонию в Fortress Culloden. До церемонии доступен билет. Позднее можно пожертвовать средства напрямую фонду Тёрнера.",
		"hint": "Взнос за участие в экспедиции — 100 кр.",
		"choices": {"buy": ["Билет · 100 кр.", "briefing"], "donate": ["Взнос · 1 000 кр.", "briefing"]}},
	"briefing": {"site": AAAI, "voice": 5, "title": "Экспедиция Арджент",
		"text": "AAAI заменит ваш корабль и вооружение на одноместный Argent's Quest с камерой. Груз останется у вас. Можно лететь на своём корабле.",
		"hint": "В New Rossyth примите задание или откажитесь.",
		"choices": {"quest": ["Взять Quest", "photograph"], "accept": ["Свой борт", "wreck"], "decline": ["Отказ", "done_declined"]}},
	"done_declined": {"site": -1, "voice": 6, "title": "Письмо доставлено",
		"text": "Вы отказались участвовать в поисках. Мередит передаст координаты другому пилоту.", "hint": "", "choices": {}},
	"photograph": {"site": WRECK, "voice": 18, "title": "Снимок Turner’s Quest",
		"text": "Возьмите курс на Pleione 3c. Подойдите к спутнику со скоростью до 34 м/с. Сфотографируйте место гибели корабля, затем считайте самописец.",
		"hint": "Снимок делается в пределах 145 м от поверхности.",
		"choices": {"photo": ["Снять на камеру", "wreck"]}},
	"wreck": {"site": WRECK, "voice": 18, "title": "Последний рейс Turner’s Quest",
		"text": "Бортовой самописец остался у Pleione 3c. Подойдите к спутнику и примите сигнал. Данные войдут в ваш атлас.",
		"hint": "Нужны близкое сканирование и скорость до 34 м/с.",
		"choices": {"survey": ["Считать запись", "recorder"], "abandon": ["Только фото", "no_recorder"]}},
	"no_recorder": {"site": AAAI, "voice": 78, "title": "Снимки без самописца",
		"text": "Вы увезли с Pleione 3c только снимки. Передайте камеру в New Rossyth. Мередит предлагает найти того, кто видел спасательную капсулу Тёрнера.",
		"hint": "Сдайте материалы в AAAI.",
		"choices": {"report": ["Сдать снимки", "agent_offer"]}},
	"agent_offer": {"site": AAAI, "voice": 78, "title": "Второй шанс",
		"text": "AAAI разрешает оставить Quest для тайного рейса в Liaethfa. У агента на планете Gold могут быть сведения о Тёрнере. При отказе расчёт составит 100 000 кр.",
		"hint": "Для эвакуации потребуется одно место.",
		"choices": {"accept": ["Согласиться", "rendezvous"], "decline": ["Отказ", "done_paid"]}},
	"rendezvous": {"site": WERNER, "voice": 83, "title": "Северная база INRA",
		"text": "На Gold в системе Liaethfa (0,7) пристыкуйтесь в Werner Starport. Проверьте объявление о цветах. Красный код — ответить. Зелёный — немедленно вернуться.",
		"hint": "Объявление можно прочесть в Werner Starport.",
		"choices": {"flowers": ["Объявление", "roses"]}},
	"roses": {"site": WERNER, "voice": 84, "title": "Срочная доставка роз",
		"text": "Intergalactic Flora and Fauna просит до завтра доставить староанглийские розы на Красную площадь. Код красный. После ответа на посадку агента будет 30 секунд.",
		"hint": "Освободите одно место, прежде чем ответить.",
		"choices": {"contact": ["Ответить", "agent_call"], "leave": ["Отмена", "aborted"]}},
	"agent_call": {"site": WERNER, "voice": 85, "title": "Под прикрытием",
		"text": "Агент узнал ваш корабль по регистрационному номеру. Пункт назначения совпадает с вашим портом отправления. Возьмётесь за доставку?",
		"hint": "Время ограничено.",
		"choices": {"agent": ["На борт", "evacuation"], "proof": ["Куда?", "destination"], "decline": ["Отказ", "warning"], "_arrest": ["", "done_arrested"]}},
	"destination": {"site": WERNER, "voice": 89, "title": "Опасный груз",
		"text": "«Немедленно отвезите меня в New Rossyth! Здесь меня найдут». Это сам агент. Ему нужно одно место в каюте.",
		"hint": "INRA уже заметила корабль.",
		"choices": {"agent": ["На борт", "evacuation"], "decline": ["Отказ", "warning"], "_arrest": ["", "done_arrested"]}},
	"warning": {"site": WERNER, "voice": 87, "title": "Наблюдение INRA",
		"text": "«Если меня арестуют, вы пойдёте со мной». Вы ещё можете взять агента на борт. Если сдадитесь, дозор задержит ваш корабль.",
		"hint": "Выберите, кому доверять.",
		"choices": {"agent": ["На борт", "evacuation"], "arrest": ["Сдаться", "done_arrested"], "_arrest": ["", "done_arrested"]}},
	"done_arrested": {"site": -1, "voice": 93, "title": "Раскрытие сети",
		"text": "INRA задержала агента и объявила вас в розыск. Эвакуация сорвана. Если корабль задержан, дождитесь освобождения или урегулируйте дело по связи.",
		"hint": "", "choices": {}},
	"evacuation": {"site": AAAI, "voice": 92, "title": "Агент на борту",
		"text": "Срочно покиньте базу. Одно пассажирское место занято агентом. Доставьте его в New Rossyth в системе Alioth.",
		"hint": "В порту передайте пассажира службе AAAI.",
		"choices": {"deliver": ["Высадить", "debrief"]}},
	"debrief": {"site": AAAI, "voice": 95, "title": "Доклад агента",
		"text": "Агент покинул корабль. Арджент опрашивает его и сверяет записи с вашими снимками. Закройте панель и дождитесь окончания проверки.",
		"hint": "Получите отчёт в New Rossyth.",
		"choices": {"report": ["Получить отчёт", "capsule"]}},
	"capsule": {"site": AAAI, "voice": 96, "title": "Журнал капсулы Тёрнера",
		"text": "Агент вывез журнал спасательной капсулы. В нём сохранились координаты шаттла в Polaris. Арджент предлагает отправиться туда на поиски.",
		"hint": "Вторая экспедиция начинается в New Rossyth.",
		"choices": {"accept": ["Продолжить", "polaris"], "decline": ["Расчёт", "done_paid"]}},
	"aborted": {"site": AAAI, "voice": 94, "title": "Возвращение без агента",
		"text": "Вы вышли из операции. За снимки без записи AAAI заплатит половину гонорара. Доложите об отмене в New Rossyth.",
		"hint": "К выплате 50 000 кр.",
		"choices": {"report": ["Расчёт", "done_partial"]}},
	"done_partial": {"site": -1, "voice": 97, "title": "Неполный отчёт",
		"text": "На счёт поступило 50 000 кр. Сведений о шаттле недостаточно для второй экспедиции.", "hint": "", "choices": {}},
	"done_paid": {"site": -1, "voice": 80, "title": "Окончательный расчёт",
		"text": "AAAI перечислила 100 000 кр. Арджент поручит дальнейшие поиски другому командиру.", "hint": "", "choices": {}},
	"recorder": {"site": AAAI, "voice": 41, "title": "След INRA",
		"text": "На записи видна передача опознавательного кода корабля военному спутнику. Вернитесь с самописцем в AAAI.",
		"hint": "Сдайте самописец в New Rossyth.",
		"choices": {"report": ["Сдать запись", "polaris"], "_debrief": ["", "assignment"]}},
	"assignment": {"site": AAAI, "voice": 64, "title": "Вторая экспедиция",
		"text": "AAAI подтвердила подлинность снимков и расшифровала самописец. В системе Polaris мог сохраниться рабочий шаттл таргоидов. Продолжить поиски?",
		"hint": "Мередит ждёт вашего решения в New Rossyth.",
		"choices": {"accept": ["Продолжить", "polaris"], "decline": ["Отказаться", "done_declined"]}},
	"polaris": {"site": SHUTTLE, "voice": 76, "title": "Шаттл у Полярной звезды",
		"text": "Арджент обнаружила второй сигнал из системы Polaris. Состыкуйтесь с неопознанным объектом и проверьте его маршрут.",
		"hint": "Узел отмечен на карте Polaris как «????».",
		"choices": {"proof": ["Изучить шаттл", "inra"]}},
	"inra": {"site": SHUTTLE, "voice": 100, "title": "Вызов контрразведки INRA",
		"text": "Шаттл прибыл из Miackce. Можно продолжить поиски, продать маршрут за 5 000 кр. или выслушать предложение INRA о секретной доставке.",
		"hint": "Ответьте на запрос на борту шаттла в Polaris.",
		"choices": {"cooperate": ["К улью", "clones"], "inra": ["5 000 кр.", "done_inra"], "deal": ["Условия", "proposal"]}},
	"proposal": {"site": SHUTTLE, "voice": 102, "title": "Предложение INRA",
		"text": "Контрразведка просит доставить контейнер в систему таргоидов. Единственный способ узнать условия — продолжить переговоры.",
		"hint": "Вы вправе отклонить предложение.",
		"choices": {"proof": ["Что внутри?", "container"], "deal": ["Оплата", "terms"], "cooperate": ["Отказ", "clones"]}},
	"container": {"site": SHUTTLE, "voice": 106, "title": "Содержимое контейнера",
		"text": "«Усовершенствованная версия прежнего подарка». На вопрос о заразности груза представитель INRA отвечать не стал.",
		"hint": "Узнайте условия контракта.",
		"choices": {"deal": ["Оплата", "terms"], "cooperate": ["Отказ", "clones"]}},
	"terms": {"site": SHUTTLE, "voice": 112, "title": "Аванс контрразведки",
		"text": "INRA предлагает 100 000 кр. сейчас и ещё столько же после удара по улью Miackce. В случае успеха INRA также обещает погасить штрафы и снять розыск.",
		"hint": "При отказе можно начать мирные переговоры.",
		"choices": {"accept": ["Взять аванс", "delivery"], "cooperate": ["Отказ", "clones"]}},
	"delivery": {"site": HIVE, "voice": 116, "title": "Контейнер INRA",
		"text": "Аванс получен. Кассета с ракетой опечатана. В Miackce решите, передать её лидеру клонов в доке или подготовить удар по улью в открытом космосе.",
		"hint": "При сдаче ракеты второго платежа не будет.",
		"choices": {"defect": ["Отдать", "confession"], "strike": ["К атаке", "armed"]}},
	"armed": {"site": HIVE, "voice": 143, "title": "Приказ INRA",
		"text": "Удар по улью сорвёт переговоры. Выберите его целью, наведите нос корабля и подтвердите пуск. Решение можно отменить до старта ракеты.",
		"hint": "Дистанция 70–600 м. Нужна прямая видимость.",
		"choices": {"confirm": ["Пуск", "strike_flight"], "withdraw": ["Отмена", "delivery"]}},
	"strike_flight": {"site": HIVE, "voice": 144, "title": "Ракета выпущена",
		"text": "Ракета наводится на улей Miackce. Дождитесь сообщения лидера клонов. Док закрыт.",
		"hint": "Для полёта закройте панель.",
		"choices": {"_arrived": ["", "quarantine"]}},
	"quarantine": {"site": WERNER, "voice": 117, "title": "Карантин в Miackce",
		"text": "Лидер клонов запретил стыковку и отозвал корабли к передовой базе. Вернитесь в Werner Starport на планете Gold и доложите INRA.",
		"hint": "Курс на Liaethfa (0,7).",
		"choices": {"report": ["Доложить", "done_strike"]}},
	"done_strike": {"site": -1, "voice": 114, "title": "Отчёт контрразведке",
		"text": "INRA подтвердила получение отчёта. Карантин завершён. Отношения с таргоидами испорчены. Переговоры через Арджент сорваны.",
		"hint": "", "choices": {}},
	"done_inra": {"site": -1, "voice": 100, "title": "Маршрут передан INRA",
		"text": "Контрразведка перечислила 5 000 кр. и закрыла канал связи. Экспедиция завершена.", "hint": "", "choices": {}},
	"clones": {"site": HIVE, "voice": 118, "title": "Голос из улья",
		"text": "Лидер клонов обещает не открывать огонь. Он готов объяснить, что случилось с экспедицией Тёрнера.",
		"hint": "Дождитесь открытия улья в Miackce и войдите в док.",
		"choices": {"contact": ["Открыть канал", "offer_aid"]}},
	"offer_aid": {"site": HIVE, "voice": 123, "title": "Просьба лидера клонов",
		"text": "Улью нужна вакцина. На планете Hotice 1 остался подземный склад INRA. Улей выдаст захват и ракету. Для Quest также подготовят оружие и заправят бак.",
		"hint": "Ответьте лидеру клонов в доке Miackce.",
		"choices": {"accept": ["Помочь", "breach"], "decline": ["Улететь", "done_refused"]}},
	"done_refused": {"site": -1, "voice": 120, "title": "Мирный отказ",
		"text": "Лидер клонов принял ваш отказ. Таргоиды разрешили покинуть улей.", "hint": "", "choices": {}},
	"breach": {"site": BUNKER, "voice": 125, "title": "Склад на Hotice 1",
		"text": "Цель на Hotice 1 находится у основной точки посадки. Подлетите к метке и пустите специальную ракету. Садитесь после попадания.",
		"hint": "До поверхности не более 145 м. Скорость до 34 м/с.",
		"choices": {"breach": ["Пуск ракеты", "excavate"], "_launch": ["", "missile"]}},
	"missile": {"site": BUNKER, "voice": 125, "title": "Ракета на пути к складу",
		"text": "Самонаведение включено. Ракета следует за вращением поверхности Hotice 1. Дождитесь сигнала о вскрытии склада.",
		"hint": "Закройте панель, чтобы продолжить полёт.",
		"choices": {"_impact": ["", "excavate"]}},
	"excavate": {"site": BUNKER, "voice": 125, "title": "Подъём контейнера",
		"text": "Склад открыт. Сядьте в радиусе 26 м от основной площадки и отправьте модуль. Дождитесь сигнала готовности и верните контейнер на борт.",
		"hint": "Закройте панель, чтобы модуль закончил работу.",
		"choices": {"drill": ["Спустить модуль", "excavate"], "recover": ["Забрать модуль", "excavate"], "_loaded": ["", "return"]}},
	"return": {"site": HIVE, "voice": 129, "title": "Вакцина на борту",
		"text": "Контейнер запечатан в отсеке модуля. Взлетите с Hotice 1. Будьте готовы к перехвату INRA. Передайте груз лидеру клонов в Miackce.",
		"hint": "Разгрузите контейнер в доке улья.",
		"choices": {"deliver": ["Передать груз", "reward"], "_jam": ["", "ultimatum"]}},
	"ultimatum": {"site": BUNKER, "voice": 140, "title": "INRA блокирует привод",
		"text": "Патруль требует сбросить контейнер. Если откажетесь, уничтожьте перехватчик. После сдачи груза можно попросить помощи у лидера клонов.",
		"hint": "Выйдите в открытый космос и ответьте INRA.",
		"choices": {"fight": ["В бой", "defence"], "surrender": ["Сбросить груз", "stolen"]}},
	"defence": {"site": BUNKER, "voice": 138, "title": "Прорыв блокады",
		"text": "Перехватчик INRA на орбите Hotice 1 глушит гиперпривод. Захватите его сканером. Уничтожьте корабль или сдайте контейнер.",
		"hint": "Выберите перехватчик на сканере и откройте огонь.",
		"choices": {"surrender": ["Сбросить груз", "stolen"], "_hit": ["", "defence"], "_kill": ["", "safe"]}},
	"stolen": {"site": HIVE, "voice": 134, "title": "Вакцина похищена",
		"text": "INRA забрала вакцину и оставила ракету. В Miackce в полёте можно атаковать улей. В доке можно сдать ракету как улику или начать погоню за похитителем.",
		"hint": "Сообщите о случившемся в доке улья.",
		"choices": {"track": ["Маяк", "pursuit"], "defect": ["Улика", "confession"], "decline": ["Отказ", "done_failed"], "strike": ["К атаке", "armed"]}},
	"confession": {"site": HIVE, "voice": 133, "title": "Разоружение в улье",
		"text": "Вы отказались выполнять приказ INRA и передали ракету лидеру клонов. Улей предложил корабль за помощь или артефакт для торговли.",
		"hint": "Корабль заменит ваш нынешний борт и вооружение.",
		"choices": {"build": ["Корабль", "construction"], "cargo": ["Артефакт", "done_trade"]}},
	"done_failed": {"site": -1, "voice": 136, "title": "Контейнер утрачен",
		"text": "Вы отказались преследовать похитителя. Лидер клонов прекратил переговоры. Улей остался без вакцины.", "hint": "", "choices": {}},
	"pursuit": {"site": HIVE, "voice": 135, "title": "Погоня за похитителем",
		"text": "Маяк обнаружил похитителя у Miackce. Взлетите, выберите перехватчик на сканере и уничтожьте его. Соберите контейнер среди обломков.",
		"hint": "Приготовьте тяговый луч или сборщик обломков.",
		"choices": {"_hit": ["", "pursuit"], "_kill": ["", "debris"]}},
	"debris": {"site": HIVE, "voice": 135, "title": "Контейнер среди обломков",
		"text": "Подойдите к метке. Используйте тяговый луч или сборщик обломков. Кнопка приёма станет доступна, когда корабль окажется в зоне захвата.",
		"hint": "Маяк продолжает передавать координаты.",
		"choices": {"scoop": ["Забрать груз", "safe"]}},
	"safe": {"site": HIVE, "voice": 127, "title": "Вакцина в безопасности",
		"text": "Помехи исчезли. Вакцина на борту. Вернитесь в Miackce и передайте спасённый контейнер лидеру клонов.",
		"hint": "Войдите в док улья.",
		"choices": {"deliver": ["Передать груз", "reward"]}},
	"reward": {"site": HIVE, "voice": 130, "title": "Награда за спасение улья",
		"text": "Выберите артефакт, ремонт с выплатой 5 000 кр. или постройку Thargoid War Ship. Через два часа улей заменит ваш корабль и вооружение.",
		"hint": "Для артефакта нужна 1 т свободного места.",
		"choices": {"build": ["Корабль", "construction"], "cargo": ["Артефакт", "done_trade"], "service": ["Ремонт", "service"]}},
	"construction": {"site": HIVE, "voice": 130, "title": "Строительство корабля",
		"text": "Улей готовит корабль и груз для торговли. Оставьте 1 т в трюме. Для ускорения работ включите ускорение времени в доке.",
		"hint": "Заберите корабль в доке Miackce.",
		"choices": {"report": ["Забрать корабль", "homecoming"]}},
	"homecoming": {"site": AAAI, "voice": 131, "title": "На борту Thargoid War Ship",
		"text": "Корабль готов. В трюме находится артефакт. Представьте корабль инженерам AAAI в New Rossyth и передайте приглашение к переговорам.",
		"hint": "Курс на New Rossyth в системе Alioth.",
		"choices": {"report": ["Передать приглашение", "done_alliance"]}},
	"done_alliance": {"site": -1, "voice": 77, "title": "Посольство таргоидов",
		"text": "AAAI изучила ваш корабль. Альянс благодарит за помощь в установлении связи с таргоидами. Корабль остаётся у вас.", "hint": "", "choices": {}},
	"service": {"site": HIVE, "voice": 130, "title": "Ремонт в улье",
		"text": "Дождитесь окончания работ в Miackce. Время можно ускорить в доке. После ремонта заберите вознаграждение.",
		"hint": "За расчётом обратитесь к лидеру клонов.",
		"choices": {"report": ["Забрать корабль", "done_service"]}},
	"done_trade": {"site": -1, "voice": 132, "title": "Почётный гость",
		"text": "Лидер клонов вручил вам инопланетный артефакт. Проверьте правила ввоза перед продажей.", "hint": "", "choices": {}},
	"done_service": {"site": -1, "voice": 132, "title": "Возвращение из Miackce",
		"text": "Улей спасён. Корпус восстановлен, и на ваш счёт переведено 5 000 кр.", "hint": "", "choices": {}},
}

# The DOS papers are historical parallels, separate from the local bulletin.
const BULLETINS := {
	"agent_offer": ["science", 392, "Капсула Тёрнера", "В AAAI получены снимки, но нет самописца. Начаты поиски капсулы."],
	"done_arrested": ["navigation", 406, "Арест агента", "В Werner Starport сорвана эвакуация агента AAAI."],
	"capsule": ["frontier", 400, "Архив с Gold", "Пассажир из Liaethfa доставил в New Rossyth запись из капсулы Тёрнера."],
	"delivery": ["dispatch", 436, "Контракт INRA", "Контрразведка оплатила доставку контейнера в Miackce."],
	"quarantine": ["science", 465, "Карантин", "Улей Miackce прекратил приём кораблей после попадания ракеты."],
	"done_strike": ["dispatch", 452, "INRA завершила операцию", "В Werner Starport принят отчёт об ударе по улью."],
	"done_failed": ["frontier", 562, "Срыв переговоров", "Улей не получил вакцину. Переговоры с Альянсом сорвались."],
	"stolen": ["dispatch", 530, "Пропажа вакцины", "Патруль INRA перехватил контейнер после взлёта с Hotice 1."],
	"confession": ["science", 454, "Улика из Hotice", "Лидер клонов принял у пилота ракету INRA."],
	"homecoming": ["science", 454, "Дар улья", "Пилот получил боевой корабль таргоидов и приглашение к переговорам."],
	"done_alliance": ["frontier", 450, "Курс на переговоры", "Инженеры New Rossyth изучили боевой корабль таргоидов."],
	"requiem": ["navigation", 391, "Записка Джо доставлена", "Мередит Арджент получила сведения о последнем полёте Тёрнера."],
	"briefing": ["frontier", 368, "Прощание с Тёрнером", "Сбор средств на экспедицию продолжился в Fortress Culloden."],
	"wreck": ["frontier", 394, "Новый рейс Арджент", "AAAI отправляет пилота к Pleione 3c."],
	"recorder": ["science", 392, "Сигнал у Pleione", "В атлас внесены данные о месте обнаружения самописца."],
	"polaris": ["dispatch", 405, "Чей спутник?", "Записи с места гибели Тёрнера оказались в руках AAAI."],
	"done_inra": ["dispatch", 536, "Экспедиция прервана", "Пилот передал контрразведке маршрут шаттла."],
	"offer_aid": ["science", 433, "Голос из Miackce", "Лидер клонов вышел на связь."],
	"excavate": ["dispatch", 530, "Атака на склад INRA", "На Hotice 1 вскрыто подземное хранилище."],
	"reward": ["science", 454, "Улей получил помощь", "Вакцину с Hotice 1 доставили в Miackce."],
	"done_trade": ["cargo", 454, "Торговля с ульем", "Таргоиды расплатились инопланетным артефактом."],
	"done_service": ["frontier", 454, "После экспедиции", "В Miackce пилоту вернули отремонтированный корабль."],
}

var _stage := "offer"
var _log: Array[Dictionary] = []


func requiem_at(epoch: float) -> float:
	return (epoch if _log.is_empty() else float(_log[0].at)) + REQUIEM_DELAY


func _recorded(action: String) -> bool:
	for entry in _log:
		if entry.action == action:
			return true
	return false


func permits_ship(model: int) -> bool:
	if model == DOS.QUEST:
		return _recorded("quest") and _stage not in ["homecoming", "done_alliance"]
	if model == DOS.WARSHIP:
		return _stage in ["homecoming", "done_alliance"]
	return true


func occupied_seats() -> int:
	return int(_stage == "evacuation")


func requires_mycoid() -> bool:
	return _stage in ["stolen", "delivery", "armed"]


func hive_quarantined() -> bool:
	return _stage in ["strike_flight", "quarantine"]


func collecting(site: int) -> bool:
	return _stage == "excavate" and site == BUNKER


func _storage_patch(direction: Vector3) -> bool:
	# Keep already deployed rigs from the earlier unrestricted campaign valid.
	if _log.back().action == "breach":
		return true
	return direction.distance_to(Vector3.BACK) * Tracker.bunker_offset(BUNKER, 0.0).length() <= Tracker.PATCH_RADIUS


func case_site(saved_direction: Variant) -> int:
	if not collecting(BUNKER) or not saved_direction is Array or saved_direction.size() != 3:
		return -1
	for part: Variant in saved_direction:
		if not (part is float or part is int) or not is_finite(float(part)):
			return -1
	var direction := Vector3(saved_direction[0], saved_direction[1], saved_direction[2])
	return BUNKER if _storage_patch(direction) else -1


func at_storage(sim: RefCounted) -> bool:
	return collecting(sim.landed_site) and _storage_patch(sim.landing_direction)


func _answer_until() -> float:
	# The interview clock starts on answering the advert. Asking a question
	# or reconsidering a refusal never restarts it.
	for entry in _log:
		if entry.action == "contact":
			return float(entry.at) + ANSWER_WINDOW
	return INF


func _detain(sim: RefCounted) -> void:
	var authority := maxi(0, sim.law_authority()) if sim.docked == WERNER else 0
	sim._law.record(authority, "evasion", sim.orbit_time, true)
	sim._law.record(authority, "permit", sim.orbit_time, true)
	if sim.docked == WERNER and sim.station_services_available():
		sim._apply_service_result(sim._law.arrive(authority, WERNER, sim.orbit_time))


func _settle_inra(sim: RefCounted) -> void:
	# D1699, 112 and 114. The sponsor covers outstanding fines. Keep the
	# incident history and do not touch commercial loans or future offences.
	for side in 2:
		var record: Dictionary = sim._law.status(side, sim.orbit_time)
		sim._law.pay(side, record.debt)
		sim.customs.pay(side, sim.customs.status(side).debt)
		sim._law.release(side, sim.customs.status(side).debt, sim.orbit_time)


func _diplomatic_shift(sim: RefCounted, amount: int, reason: String) -> void:
	# Apply once on the actual decision, never while replaying the log.
	# Trading, armistices and conflicts then run on their own supply clocks.
	for side in 2:
		var row: Dictionary = sim.diplomacy._rows[side]
		sim.diplomacy._adjust(row, amount)
		sim.diplomacy._note(side, "%s · отношения %+d" % [reason, row.score])


func jammed(sim: RefCounted) -> bool:
	return _stage in ["return", "ultimatum", "defence"] and sim.system_id == Catalog.system_of_site(BUNKER)


func advance_flight(sim: RefCounted, previous: float) -> void:
	if _stage == "wreck" and sim.docked == AAAI and _recorded("photo"):
		_advance(sim, "abandon")
	elif _stage in ["agent_call", "destination", "warning"] and sim.orbit_time >= _answer_until():
		_detain(sim)
		_advance(sim, "_arrest")
		sim.reset_time_scale()
	elif _stage == "strike_flight" and sim.orbit_time >= Tracker.strike_time(HIVE, _log.back()):
		_diplomatic_shift(sim, -100, "Удар по Miackce")
		_advance(sim, "_arrived")
		sim.reset_time_scale()
	elif _stage == "return" and not sim.landed and sim.docked < 0 and jammed(sim):
		_advance(sim, "_jam")
		sim.reset_time_scale()
		sim._announce("operation_progress", "INRA блокирует привод. Ответьте через «Особые операции» → «Тёрнер».")
	elif _stage == "missile" and sim.orbit_time >= _impact_at(_log.back()):
		_advance(sim, "_impact")
	elif _stage in ["defence", "pursuit"] and floori(previous / 5.0) < floori(sim.orbit_time / 5.0):
		var enemy := contact(sim)
		if not enemy.is_empty() and sim.position.distance_to(enemy.position) < 280.0 \
				and sim.combat_line_clear(enemy.position, sim.position):
			sim._apply_hostile_beam("operation_hit", {"damage": 4.0, "source": enemy.position,
				"message": "INRA открыла огонь. Используйте щит и РЭБ."})


static func _impact_at(entry: Dictionary) -> float:
	var origin := Vector3(entry.offset[0], entry.offset[1], entry.offset[2])
	return float(entry.at) + Tracker.elapsed(BUNKER, origin, entry.at)


func projectile(sim: RefCounted) -> Dictionary:
	if _stage == "strike_flight":
		return Tracker.strike_trail(sim, HIVE, _log.back())
	return Tracker.trail(sim, BUNKER, _log.back()) if _stage == "missile" else {}


func _damage() -> float:
	return float(_log.back().damage) if not _log.is_empty() and _log.back().action == "_hit" else 0.0


func contact(sim: RefCounted) -> Dictionary:
	if _stage not in ["defence", "pursuit"]:
		return {}
	return Tracker.pose(sim, CHAPTERS[_stage].site, Tracker.ARMOUR - _damage())


func debris(sim: RefCounted) -> Dictionary:
	if _stage != "debris":
		return {}
	return Tracker.pose(sim, HIVE, 0.0, _log.back().at)


func marker(sim: RefCounted) -> Dictionary:
	return debris(sim) if _stage == "debris" else contact(sim)


func hit(sim: RefCounted, id: String, damage: float) -> Dictionary:
	if id != Tracker.ID or not is_finite(damage) or damage <= 0.0 or contact(sim).is_empty():
		return {}
	var total := damage + _damage()
	var event := "operation_hit"
	var msg := "INRA · прочность корпуса %.0f%%." % (100.0 * (1.0 - total / Tracker.ARMOUR))
	if total >= Tracker.ARMOUR:
		_advance(sim, "_kill")
		event = "operation_intercepted"
		msg = "Маяк указывает на контейнер среди обломков." if _stage == "debris" else "Блокировка снята. Курс на Miackce."
	else:
		# A beam can apply many small hits. Coalesce only adjacent damage
		# events so the bounded choice log also remains the source of hull HP.
		if _log.back().action == "_hit":
			_log.pop_back()
		_log.append({"action": "_hit", "at": sim.orbit_time, "damage": total})
	return {"event": event, "message": msg, "ok": true, "credits": 0}


func _ready_at(sim: RefCounted, site: int) -> bool:
	if sim._escape.active or sim._departure_requested or sim.jump_seconds_left > 0.0:
		return false
	if site < 0:
		return sim.station_services_available()
	if sim.system_id != Catalog.system_of_site(site):
		return false
	if _stage in ["stolen", "delivery", "armed"]:
		return not sim.landed
	if _stage in ["ultimatum", "defence", "pursuit", "debris"]:
		return not sim.landed and sim.docked < 0
	if _stage == "excavate":
		return at_storage(sim) and sim.mining.site_id == site and sim._local_drill_available()
	if site in [WRECK, BUNKER]:
		if sim.target != site or sim.docked >= 0 or (_stage == "breach" and sim.landed):
			return false
		return sim.position.distance_to(sim.target_position(site)) <= float(Catalog.site(site).radius) + 145.0 \
			and sim.speed_relative_to(site) <= 34.0 and (site != BUNKER or Tracker.close_to_bunker(sim, site))
	return sim.docked == site and sim.station_services_available()


func _signed_contract() -> bool:
	# Hearing the proposal and declining it does not entitle a pilot
	# coerced later at Hotice to either of the promised payments.
	return _recorded("deal") and not _recorded("cooperate")


func _payment(action: String) -> int:
	if _stage == "terms" and action == "accept":
		return INRA_PAYMENT
	if _stage == "quarantine" and action == "report" and _signed_contract():
		return INRA_PAYMENT
	if _stage in ["agent_offer", "capsule"] and action == "decline":
		return EXTRACTION_FEE
	if _stage == "aborted" and action == "report":
		return EXTRACTION_FEE >> 1
	return 0


func _enabled(sim: RefCounted, action: String) -> bool:
	if sim.credits > 1000000000 - _payment(action):
		return false
	if _stage in ["agent_call", "destination", "warning"] and sim.orbit_time >= _answer_until():
		return false
	if _stage in ["stolen", "delivery"] and action != "strike" and not (sim.docked == HIVE and sim.station_services_available()):
		return false
	match action:
		"abandon": return _recorded("photo")
		"agent": return int(sim.passenger_status().free_seats) > 0
		"contact": return _stage != "roses" or int(sim.passenger_status().free_seats) > 0
		"strike": return sim.has_story_equipment(8) and sim.docked < 0 and sim.station_operational(HIVE)
		"confirm": return Tracker.strike_denial(sim, HIVE).is_empty()
		"buy": return sim.credits >= TICKET and sim.orbit_time < requiem_at(sim.orbit_time)
		"donate": return sim.credits >= DONATION
		"quest": return Hangar.denial(sim, DOS.QUEST).is_empty()
		"photo": return sim.has_story_equipment(61)
		"defect": return sim.has_story_equipment(8)
		"drill": return sim.mining.phase == Rig.STOWED
		"recover": return sim.mining.phase == Rig.READY
		"scoop": return Tracker.pickup(sim, debris(sim)).reason.is_empty()
		"cargo": return sim.mining.free_capacity() >= 1
		"build": return Hangar.denial(sim, DOS.WARSHIP).is_empty()
		"inra", "service": return sim.credits <= 1000000000 - BOUNTY
		"report":
			if _stage == "debrief":
				return sim.orbit_time >= _log.back().at + AGENT_DELAY
			if _stage == "service":
				return sim.credits <= 1000000000 - BOUNTY and sim.orbit_time >= _log.back().at + SERVICE_DELAY
			if _stage == "construction":
				return sim.orbit_time >= _log.back().at + CONSTRUCTION_DELAY and Hangar.denial(sim, DOS.WARSHIP).is_empty()
	return true


func status(sim: RefCounted) -> Dictionary:
	var chapter: Dictionary = CHAPTERS[_stage]
	var site := int(chapter.site)
	var ready := _ready_at(sim, site)
	var items: Array[Dictionary] = []
	for id: String in chapter.choices:
		if id == "strike" and (sim.docked >= 0 or not ready):
			continue
		if _stage == "stolen" and ready and sim.docked < 0 and id != "strike":
			continue
		if id.begins_with("_") or (id == "drill" and sim.mining.phase != Rig.STOWED) \
				or (id == "recover" and sim.mining.phase == Rig.STOWED) \
				or (id == "abandon" and not _recorded("photo")):
			continue
		items.append({"id": id, "name": chapter.choices[id][0], "enabled": ready and _enabled(sim, id)})
	var hint := str(chapter.hint)
	if site >= 0 and sim.system_id != Catalog.system_of_site(site):
		var distance := Catalog.jump_distance(sim.system_id, Catalog.system_of_site(site), sim.legacy_galaxy())
		hint = "%.1f св. лет. После прыжка обновите курс. Следите за топливом." % distance
	if _stage in ["agent_call", "destination", "warning"] and is_finite(_answer_until()):
		hint = "До задержания %d с." % maxi(0, ceili(_answer_until() - sim.orbit_time))
	if _stage in ["roses", "agent_call", "destination", "warning"] and int(sim.passenger_status().free_seats) < 1:
		hint = "В каюте нет свободного места для агента."
	if _stage == "debrief" and ready:
		var remaining := ceili(float(_log.back().at) + AGENT_DELAY - sim.orbit_time)
		if remaining > 0:
			hint = "До окончания опроса %d с." % remaining
	if _stage == "armed" and ready:
		var denial := Tracker.strike_denial(sim, HIVE)
		hint = "Цель захвачена. После пуска решения не изменить." if denial.is_empty() else denial
	if _stage in ["stolen", "delivery"] and ready:
		hint = "Для удара взлетите к улью." if sim.docked == HIVE else "Для мирного решения войдите в док."
	if _stage == "quarantine" and _signed_contract():
		hint = "Werner Starport · 100 000 кр. и снятие розыска."
	for option in items:
		if sim.credits > 1000000000 - _payment(option.id):
			hint = "Освободите место на счёте для выплаты."
	if _stage in ["letter", "requiem"]:
		var until := requiem_at(sim.orbit_time)
		hint = "Реквием · " + Calendar.stamp(until, sim.watch_calendar) if sim.orbit_time < until else "Реквием завершён. Фонд Тёрнера ещё принимает взносы."
	if _stage in ["briefing", "construction", "reward", "confession"] and ready:
		var reason := Hangar.denial(sim, DOS.QUEST if _stage == "briefing" else DOS.WARSHIP)
		if not reason.is_empty():
			hint = reason
	if _stage in ["service", "construction"]:
		var delay := SERVICE_DELAY if _stage == "service" else CONSTRUCTION_DELAY
		var t := ceili((float(_log.back().at) + delay - sim.orbit_time) / 60.0)
		if t > 0:
			hint = "До завершения работ ещё %d мин." % t
	if _stage == "excavate" and ready:
		if sim.mining.phase == Rig.READY:
			hint = "Модуль у склада. Заберите контейнер."
		elif sim.mining.phase == Rig.STOWED:
			hint = "Захват установлен. Отправьте модуль к складу."
	if _stage in ["defence", "pursuit"] and ready:
		var raider := contact(sim)
		if not raider.is_empty():
			hint = "Перехватчик · %.0f м · корпус %.0f%%" % [sim.position.distance_to(raider.position), 100.0 * raider.hull / Tracker.ARMOUR]
	if _stage == "debris" and ready:
		hint = Tracker.pickup(sim, debris(sim)).reason
	if _stage in ["service", "inra", "reward"] and sim.credits > 1000000000 - BOUNTY:
		hint = "Сначала освободите место на счёте для 5 000 кр."
	return {"site": site, "time": 0.0, "title": chapter.title, "text": Press.render(chapter.text, chapter.voice, Press._context(sim)),
		"stage": _stage, "lock": _stage in ["pursuit", "defence"] and ready,
		"voice": chapter.voice, "voices": TRANSCRIPTS.get(_stage, [chapter.voice]).duplicate(), "reward": 0, "hint": hint, "actions": items}


func _follow(sim: RefCounted, site: int) -> bool:
	if site < 0 or sim.jump_seconds_left > 0.0 or sim._escape.active:
		return false
	var goal := Catalog.system_of_site(site)
	if sim.system_id == goal:
		if not contact(sim).is_empty():
			return sim.select_combat_contact(Tracker.ID)
		if not debris(sim).is_empty():
			return true
		return sim.select_target(site)
	if sim.plan_route(goal):
		return true
	var budget := minf(sim.ship.active_jump_fuel(), sim.ship.waste_budget())
	var legacy := bool(sim.legacy_galaxy())
	var distance := Catalog.jump_distance(sim.system_id, goal, legacy)
	var next := -1
	var radius: int = sim.ship.base_jump_budget(budget, sim.mining.ore_hold)
	var candidates: Array[int] = []
	if sim.ship.dos_model in [DOS.QUEST, DOS.WARSHIP]:
		# A scan of the entire sphere is too expensive for these drives.
		# Look around a point just inside range in the target direction.
		var reach := DOS.range_ly(sim.ship.dos_model, sim.ship.dos_drive, budget)
		var aim := Catalog.system_position3(sim.system_id, legacy).move_toward(Catalog.system_position3(goal, legacy), 0.9 * reach)
		var cell := Vector2i((Vector2(aim.x, aim.y) / Catalog.SECTOR_SIZE).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				candidates.append_array(Catalog.sector_system_ids(cell + Vector2i(x, y), legacy))
	else:
		candidates = Catalog.jump_candidates(sim.system_id, radius, true, legacy)
	for candidate: int in candidates:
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
	if action.begins_with("_") or not chapter.choices.has(action) or not _ready_at(sim, site) or not _enabled(sim, action):
		return false
	var payment := _payment(action)
	match action:
		"arrest":
			_detain(sim)
		"withdraw":
			# Arming itself is reversible. Never let repeated cancellation
			# exhaust save capacity, replay a payment or lose a stolen case.
			_log.pop_back()
			_stage = "delivery" if _signed_contract() else "stolen"
			sim._announce("operation_progress", CHAPTERS[_stage].title)
			return true
		"confirm":
			var relative: Vector3 = sim.position - sim.target_position(HIVE)
			sim.set_story_equipment(8, false)
			_advance(sim, action)
			_log.back()["offset"] = [relative.x, relative.y, relative.z]
			return true
		"drill", "recover":
			return sim.mine_action()
		"quest":
			Hangar.handover(sim, DOS.QUEST)
		"survey":
			if sim.cartography.observation_time(site) < 0.0 and not sim.survey_action(site):
				return false
		"cargo":
			if not sim.mining.insert_cargo("alien_artefacts", 1):
				return false
		"buy", "donate":
			sim.credits -= TICKET if action == "buy" else DONATION
		"inra":
			sim.credits += BOUNTY
		"cooperate":
			sim.set_story_equipment(62, true)
		"accept":
			if _stage == "terms":
				sim.set_story_equipment(8, true)
			if _stage in ["assignment", "capsule"] and sim.ship.dos_model == DOS.QUEST:
				sim.ship.military_fuel = sim.ship.military_capacity()
				sim.ship.military_waste = 0
			if _stage == "offer_aid":
				sim.set_story_equipment(64, true)
				Hangar.upgrade(sim)
		"decline":
			if _stage == "offer_aid":
				sim.set_story_equipment(62, false)
			if _stage == "stolen":
				sim.set_story_equipment(8, false)
		"breach":
			var offset: Vector3 = sim.position - sim.target_position(site)
			_advance(sim, "_launch")
			_log.back()["offset"] = [offset.x, offset.y, offset.z]
			return true
		"surrender":
			sim.set_story_equipment(8, true)
		"track", "defect":
			sim.set_story_equipment(8, false)
			if action == "track":
				sim.set_story_equipment(63, true)
		"scoop":
			var pod := debris(sim)
			if Tracker.pickup(sim, pod).method == "tractor":
				sim._activate_cargo_tractor(pod.position)
			sim.set_story_equipment(63, false)
		"report":
			if _stage == "quarantine" and _signed_contract():
				_settle_inra(sim)
			if _stage == "no_recorder":
				sim.set_story_equipment(61, false)
			if _stage == "homecoming":
				_diplomatic_shift(sim, 45, "Посольство Арджент")
			if _stage == "recorder" and _recorded("photo"):
				sim.set_story_equipment(61, false)
				_advance(sim, "_debrief")
				return true
			if _stage == "service":
				sim.credits += BOUNTY
				sim.ship.hull = 100.0
			if _stage == "construction":
				Hangar.handover(sim, DOS.WARSHIP)
	sim.credits += payment
	_advance(sim, action)
	return true


func loaded(sim: RefCounted) -> void:
	if at_storage(sim) and sim.mining.phase == Rig.STOWED and sim.mining.site_id == BUNKER:
		sim.set_story_equipment(64, false)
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
		var archive := "Другая ветвь DOS" if number in [530, 536, 562] else "Из архива DOS"
		var item: Array = Press.article(number)
		var context := Press._context(sim)
		context.epoch = float(entry.at)
		edition.articles.push_front({"id": "turner-" + stage, "title": bulletin[2],
			"source": "%s · Мик Тёрнер" % edition.title, "related_available": false, "action": "",
			"text": "%s\n\n%s · № %d · перевод\n%s\n%s" % [bulletin[3], archive, number,
				Press.render(item[1], number, context), Press.render(item[2], number, context)]})


func snapshot() -> Array[Dictionary]:
	return _log.duplicate(true)


func restore(raw: Variant, epoch: float, atlas: RefCounted) -> bool:
	if not raw is Array or raw.is_empty() or raw.size() > CHAPTERS.size():
		return false
	var stage := "offer"
	var previous := 0.0
	var log_copy: Array[Dictionary] = []
	var answer_until := INF
	for entry: Variant in raw:
		if not entry is Dictionary or not entry.get("action") is String \
				or not (entry.get("at") is int or entry.get("at") is float):
			return false
		var action := str(entry.action)
		var at := float(entry.at)
		var choices: Dictionary = CHAPTERS[stage].choices
		if not is_finite(at) or at < previous or at > epoch or not choices.has(action) or action in ["drill", "recover", "withdraw"]:
			return false
		if entry.size() != (3 if action in ["_launch", "_hit", "confirm"] else 2):
			return false
		if stage == "roses" and action == "contact":
			answer_until = at + ANSWER_WINDOW
		if stage in ["agent_call", "destination", "warning"] \
				and ((action == "_arrest" and at + 0.00001 < answer_until) or (action != "_arrest" and at >= answer_until)):
			return false
		if stage == "debrief" and at + 0.00001 < previous + AGENT_DELAY:
			return false
		if action == "abandon" and not log_copy.any(func(record: Dictionary) -> bool: return record.action == "photo"):
			return false
		if action in ["_launch", "confirm"]:
			if not entry.get("offset") is Array or entry.offset.size() != 3:
				return false
			for axis: Variant in entry.offset:
				if not (axis is float or axis is int) or not is_finite(float(axis)):
					return false
			var offset := Vector3(entry.offset[0], entry.offset[1], entry.offset[2])
			if not offset.is_finite():
				return false
			if action == "confirm":
				if offset.length() < Tracker.MIN_LAUNCH_RANGE - 0.01 or offset.length() > Tracker.MAX_LAUNCH_RANGE + 0.01:
					return false
			else:
				var ground := Tracker.bunker_offset(BUNKER, at)
				if offset.length() > float(Catalog.site(BUNKER).radius) + 145.01 \
						or offset.normalized().distance_to(ground.normalized()) * ground.length() > Tracker.PATCH_RADIUS + 0.01:
					return false
		if action == "_arrived" and at + 0.001 < Tracker.strike_time(HIVE, log_copy.back()):
			return false
		if action == "_impact" and at + 0.001 < _impact_at(log_copy.back()):
			return false
		if action == "_hit" and (log_copy.back().action == "_hit" or not (entry.get("damage") is float or entry.get("damage") is int) \
				or not is_finite(float(entry.damage)) or entry.damage <= 0.0 or entry.damage >= Tracker.ARMOUR):
			return false
		if action == "_debrief" and not log_copy.any(func(record: Dictionary) -> bool: return record.action == "photo"):
			return false
		if stage == "construction" and at + 0.00001 < previous + CONSTRUCTION_DELAY:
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
		log_copy.append(entry.duplicate(true))
	_log = log_copy
	_stage = stage
	return true

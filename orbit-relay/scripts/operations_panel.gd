extends "res://scripts/recon_panel.gd"

signal operation_requested(id: String, action: String)

const Catalog := preload("res://scripts/sector_catalog.gd")
const Transmission := preload("res://scripts/turner_transmission.gd")
const Press := preload("res://scripts/ffe_press.gd")
const Assignments := preload("res://scripts/dos_assignments.gd")
const SHORT_TABS := ["Сигнал", "РК-408", "Решётка", "Створ", "Берега", "Тёрнер", "Гонка", "DOS"]
const TITLES := {"signal": "Подлёдный сигнал", "courier": "Перехват РК-408", "relay": "Тихая решётка", "meridian": "Внешний створ", "accord": "Два берега", "turner": "Мик Тёрнер", "race": "Wiccan Ware", "dos": "Задания DOS"}
const COMMANDS := ["accept", "buy", "survey", "proof", "research", "safety", "disable", "public", "licensed", "cooperate", "supply", "load", "deliver", "report", "renew", "follow",
	"decline", "inra", "contact", "breach", "drill", "recover", "cargo", "service",
	"donate", "quest", "photo", "fight", "surrender", "track", "defect", "scoop", "build",
	"abandon", "flowers", "leave", "arrest", "agent", "deal", "strike", "confirm", "withdraw",
	"enter", "quit_race", "collect", "board", "discharge", "silence", "wait_dos", "cancel_dos", "original"]

var _selected := "signal"
var _order_index := 0
var _page_number: Label
var _confirm := ""
var _transmission := Transmission.new()
var _original_page := 0
var _previous_stage := ""


func build() -> void:
	layer = 9
	var backdrop := ColorRect.new()
	backdrop.color = Color("09141d")
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layout = MarginContainer.new()
	add_child(_layout)
	_layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var rows := VBoxContainer.new()
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	rows.add_theme_constant_override("separation", 5)
	_layout.add_child(rows)
	var header := HBoxContainer.new()
	rows.add_child(header)
	_label(header, "Особые операции", 31, TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for key in ["previous_order", "next_order"]:
		_button(header, key, "Назад" if key == "previous_order" else "Далее")
		_buttons[key].custom_minimum_size.x = 82
		if key == "previous_order":
			_page_number = _label(header, "", 18, MINT)
			_page_number.autowrap_mode = TextServer.AUTOWRAP_OFF
			_page_number.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_page_number.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			_page_number.custom_minimum_size.x = 75
	_button(header, "close", "Закрыть")
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	rows.add_child(tabs)
	for id: String in TITLES:
		_button(tabs, "tab_" + id, TITLES[id])
		var tab: Button = _buttons["tab_" + id]
		tab.text = SHORT_TABS[TITLES.keys().find(id)]
		tab.custom_minimum_size.x = 76
		tab.add_theme_font_size_override("font_size", 16)
		tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_buttons["tab_" + id].toggle_mode = true
	_title = _label(rows, "", 25, MINT)
	var message := HBoxContainer.new()
	message.add_theme_constant_override("separation", 12)
	rows.add_child(message)
	message.add_child(_transmission)
	_detail = _label(message, "", 20, TEXT)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint = _label(rows, "", 18, MUTED)
	_result = _label(rows, "", 19, MINT)
	var commands := HBoxContainer.new()
	commands.add_theme_constant_override("separation", 8)
	rows.add_child(commands)
	for action: String in COMMANDS:
		_button(commands, action, "")
		_buttons[action].custom_minimum_size.x = 88
		_buttons[action].add_theme_font_size_override("font_size", 16)
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func _update_insets() -> void:
	super()
	if get_viewport().get_visible_rect().size.x <= 950:
		for side in ["left", "right", "top", "bottom"]:
			_layout.add_theme_constant_override("margin_" + side, 12)


func _operation_id() -> String:
	return Assignments.KEYS[_order_index] if _selected == "dos" else _selected


func refresh(message := "") -> void:
	if not is_open():
		return
	var status: Dictionary = _sim.operation_status(_operation_id())
	_page_number.visible = _selected == "dos"
	_buttons.previous_order.visible = _page_number.visible
	_buttons.next_order.visible = _page_number.visible
	_page_number.text = "%d / %d" % [_order_index + 1, Assignments.KEYS.size()]
	var transmission := _selected == "turner"
	_transmission.visible = transmission
	if _previous_stage != status.stage:
		_confirm = ""
		_original_page = 0
	_previous_stage = status.stage
	_title.text = str(status.title)
	_detail.text = str(status.text)
	var site := int(status.site)
	var destination := Catalog.system_of_site(site)
	var place := "" if destination < 0 else "%s · %s" % [_sim.target_name(site), Catalog.system(destination).name]
	var remaining := ceili(float(status.time))
	var terms := "%d кр. при выполнении" % int(status.reward)
	if remaining > 0:
		terms += " · осталось %d мин %02d с" % [floori(remaining / 60.0), remaining % 60]
	elif str(status.stage).begins_with("done"):
		terms = "Завершено"
	if status.stage == "late":
		terms = "Срок истёк"
	if transmission:
		_transmission.tune(status.stage)
		terms = "" if not str(status.stage).begins_with("done") else "Завершено"
	var details := [place, terms, str(status.hint)]
	_hint.text = "\n".join(details.filter(func(text: String) -> bool: return not text.is_empty()))
	for id: String in TITLES:
		var tab: Button = _buttons["tab_" + id]
		tab.set_pressed_no_signal(id == _selected)
		tab.disabled = id == _selected
	for action: String in COMMANDS:
		_buttons[action].hide()
	for option: Dictionary in status.actions:
		var button: Button = _buttons[option.id]
		button.text = option.name
		button.disabled = not option.enabled
		button.show()
	if int(status.get("voice", -1)) >= 0:
		_show_transcript(int(status.voice), status.get("vars", {}), status.get("voices", []))
	var follow: Button = _buttons.follow
	follow.text = "Захватить" if status.get("lock", false) else "Проложить курс"
	follow.disabled = _sim.jump_seconds_left > 0.0
	follow.visible = site >= 0 and site != _sim.docked and site != _sim.landed_site and status.stage not in ["missile", "debris", "ultimatum"]
	if not message.is_empty():
		_result.text = message


func _show_transcript(voice: int, variables: Dictionary, voices: Array) -> void:
	var original: Button = _buttons.original
	original.show()
	original.text = "Письмо"
	var translated := PackedStringArray()
	var english := PackedStringArray()
	for id: int in ([voice] if voices.is_empty() else voices):
		translated.append(Press.voice_ru(_sim, id, variables).replace("\n", " ").strip_edges())
		english.append(Press.voice(_sim, id, variables).replace("\n", " ").strip_edges())
	var pages: Array[String] = []
	var russian_pages := 0
	for letter: String in ["  ".join(translated), "  ".join(english)]:
		while letter.length() > 166:
			var cut := letter.rfind(" ", 166)
			if cut < 1:
				cut = 166
			pages.append(letter.left(cut))
			letter = letter.substr(cut).strip_edges()
		pages.append(letter)
		if russian_pages == 0:
			russian_pages = pages.size()
	if _original_page > pages.size():
		_original_page = 0
	if _original_page > 0:
		var ru := _original_page <= russian_pages
		_title.text = "%s · письмо %d · %d/%d" % ["Перевод" if ru else "Оригинал DOS", voice,
			_original_page if ru else _original_page - russian_pages, russian_pages if ru else pages.size() - russian_pages]
		_detail.text = pages[_original_page - 1]
		original.text = "Далее" if _original_page < pages.size() else "К заданию"
		if _original_page == russian_pages:
			original.text = "Оригинал"


func open(sim: RefCounted) -> void:
	_confirm = ""
	_original_page = 0
	super(sim)


func _request(action: String) -> void:
	if action in ["cancel_dos", "quit_race"] and _confirm != action:
		_confirm = action
		_result.text = "Повторный старт недоступен. Для отказа нажмите ещё раз."
		return
	_confirm = ""
	if action == "close":
		dismissed.emit()
	elif action == "original":
		_result.text = ""
		_original_page += 1
		refresh()
	elif action in ["previous_order", "next_order"]:
		_order_index = posmod(_order_index + (1 if action == "next_order" else -1), Assignments.KEYS.size())
		_original_page = 0
		_result.text = ""
		refresh()
	elif action.begins_with("tab_"):
		_selected = action.trim_prefix("tab_")
		_original_page = 0
		if _selected == "dos" and not _sim._assignments.active.is_empty():
			_order_index = Assignments.KEYS.find(_sim._assignments.active)
		_result.text = ""
		refresh()
	else:
		_original_page = 0
		operation_requested.emit(_operation_id(), action)

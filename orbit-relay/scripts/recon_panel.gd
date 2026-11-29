extends CanvasLayer

signal action_requested(action: String)
signal dismissed()

const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")

var _sim: RefCounted
var _layout: MarginContainer
var _title: Label
var _detail: Label
var _hint: Label
var _result: Label
var _buttons: Dictionary[String, Button] = {}
var _touches: Dictionary[int, Button] = {}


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
	rows.add_theme_constant_override("separation", 14)
	rows.alignment = BoxContainer.ALIGNMENT_CENTER
	_layout.add_child(rows)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	rows.add_child(header)
	_label(header, "Фотосъёмка", 31, TEXT).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_button(header, "close", "Закрыть")
	_title = _label(rows, "", 24, MINT)
	_detail = _label(rows, "", 19, TEXT)
	_hint = _label(rows, "", 18, MUTED)
	_result = _label(rows, "", 19, MINT)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 8)
	rows.add_child(controls)
	_button(controls, "buy", "Установить камеру")
	_button(controls, "accept", "Взять заказ")
	_button(controls, "follow", "Построить курс")
	_button(controls, "photo", "Сделать снимок")
	_button(controls, "survey", "Измерения")
	_button(controls, "report", "Сдать материалы")
	_button(controls, "cancel", "Отменить заказ")
	get_viewport().size_changed.connect(_update_insets)
	_update_insets()
	hide()


func open(sim: RefCounted) -> void:
	_sim = sim
	_touches.clear()
	_result.text = ""
	show()
	refresh()


func close() -> void:
	_touches.clear()
	_sim = null
	hide()


func is_open() -> bool:
	return visible and _sim != null


func refresh(message := "") -> void:
	if not is_open():
		return
	var info: Dictionary = _sim.recon_status()
	var lunar := bool(info.get("lunar", false))
	var surface_done := bool(info.get("surface_done", false))
	var photo_ready: bool = info.score >= info.minimum_score
	var at_surface: bool = lunar and int(info.target) >= 0 and _sim.landed_site == info.target
	_buttons.buy.visible = not info.fitted
	_buttons.buy.disabled = not info.can_buy
	_buttons.buy.text = "Камера · %d кр." % int(info.cost)
	_buttons.accept.visible = not info.active and info.available and not info.completed
	_buttons.accept.disabled = not info.can_accept
	_buttons.follow.visible = info.active and info.can_plot and not (at_surface and not surface_done)
	_buttons.follow.text = "К порту выдачи" if lunar and surface_done else "Построить курс"
	_buttons.photo.visible = info.active and _sim.docked < 0 and (not lunar or (not _sim.landed and not surface_done))
	_buttons.photo.disabled = not info.can_photo
	_buttons.survey.visible = lunar and info.active and photo_ready and at_surface and not surface_done
	_buttons.survey.disabled = not bool(info.get("can_survey", false))
	_buttons.report.visible = info.can_cancel
	_buttons.report.disabled = not info.can_report
	_buttons.cancel.visible = info.can_cancel
	_hint.text = info.photo_hint if info.active else "Камеру можно установить в порту."
	if lunar:
		_refresh_lunar(info, photo_ready)
	elif info.active:
		_title.text = "Съёмка «%s»" % info.target_name
		_detail.text = "Сдача в порту «%s» · осталось %s\nЛучший снимок %d из 100 · минимум %d · награда %d кр." % [
			info.issuer_name, _time_label(float(info.remaining)), info.score, info.minimum_score, info.reward,
		]
		if info.can_report:
			_hint.text = "Материалы готовы к сдаче."
	elif info.available:
		_title.text = "Заказ выполнен" if info.completed else "Заказ на съёмку «%s»" % info.target_name
		_detail.text = "Основная награда %d кр. Премия зависит от качества снимка." % info.reward
	else:
		_title.text = "Бортовая камера установлена" if info.fitted else "Бортовая камера не установлена"
		_detail.text = "Заказы выдают на Маяке-7, в портах «Створ» и «Тихий порт»."
	if not message.is_empty():
		_result.text = message


func _refresh_lunar(info: Dictionary, photo_ready: bool) -> void:
	_title.text = "Обследование «%s»" % info.target_name
	var radio_hint := str(info.accept_hint)
	if not info.active:
		if info.completed:
			_title.text = "Обследование завершено"
			_detail.text = "Снимок и наземные измерения сданы."
			_hint.text = ""
			return
		_detail.text = "Система «%s» · %s с принятия заказа\nНаграда %d кр. · премия за качество снимка" % [
			info.target_system_name, _time_label(float(info.window)), info.reward,
		]
		_hint.text = "%sСфотографируйте луну в полёте. Нужна оценка от %d. Затем сядьте и проведите измерения. Верните материалы в порт выдачи." % [
			"" if info.target_known else radio_hint + "\n", info.minimum_score,
		]
		if not info.fitted:
			_hint.text += "\nДля заказа установите камеру."
		return
	var measured: String = "выполнены" if info.surface_done else "ожидаются"
	_detail.text = "Система «%s» · сдача в порту «%s»\nОсталось %s · награда %d кр.\nЛучший снимок %d из 100 · минимум %d · измерения %s" % [
		info.target_system_name, info.issuer_name, _time_label(float(info.remaining)), info.reward,
		info.score, info.minimum_score, measured,
	]
	if info.can_report:
		_hint.text = "Снимок и измерения готовы к сдаче."
	elif not info.target_known:
		_hint.text = radio_hint
	elif info.surface_done:
		_hint.text = "Вернитесь в порт выдачи. При необходимости соберите водород у газового гиганта и пополните прыжковый бак через «Топливо»."
	elif info.can_survey:
		_hint.text = "Нажмите «Измерения», чтобы записать данные с поверхности луны."
	elif photo_ready:
		_hint.text = "Снимок принят. %s" % info.survey_hint
	else:
		_hint.text = "Сделайте снимок луны до посадки.\n%s" % info.photo_hint


static func _time_label(seconds: float) -> String:
	var total := ceili(seconds)
	return "%d мин %02d с" % [floori(total / 60.0), total % 60]


func _label(parent: Control, caption: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = caption
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label


func _button(parent: Control, action: String, caption: String) -> void:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size = Vector2(114, 52)
	button.add_theme_font_size_override("font_size", 17)
	button.pressed.connect(_request.bind(action))
	parent.add_child(button)
	_buttons[action] = button


func _request(action: String) -> void:
	if action == "close":
		dismissed.emit()
	else:
		action_requested.emit(action)


func _input(event: InputEvent) -> void:
	if not is_open() or not event is InputEventScreenTouch:
		return
	get_viewport().set_input_as_handled()
	if event.pressed:
		for button: Button in _buttons.values():
			if _hit(button, event.position):
				_touches[event.index] = button
				return
		return
	var captured: Button = _touches.get(event.index)
	_touches.erase(event.index)
	if not event.canceled and captured != null and _hit(captured, event.position):
		captured.pressed.emit()


func _hit(button: Button, point: Vector2) -> bool:
	return button.is_visible_in_tree() and not button.disabled and button.get_global_rect().has_point(point)


func _update_insets() -> void:
	var inset := clampi(roundi(get_viewport().get_visible_rect().size.x * 0.07), 18, 110)
	for side: String in ["left", "right"]:
		_layout.add_theme_constant_override("margin_" + side, inset)
	for side: String in ["top", "bottom"]:
		_layout.add_theme_constant_override("margin_" + side, 16)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_touches.clear()

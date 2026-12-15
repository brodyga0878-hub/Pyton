extends VBoxContainer
## Diplomacy lives inside the expansion board. It reads the pilot but never
## changes the simulation directly, even when a trade is confirmed.

signal requested(action: String, faction: int)

const Contact := preload("res://scripts/first_contact.gd")
const Diplomacy := preload("res://scripts/thargoid_diplomacy.gd")
const INK := Color("edf7f9")
const MUTED := Color("adc0c9")
const MINT := Color("a4e9d6")
const AMBER := Color("ffcd86")
const ALERT := Color("ffa79e")
const TRACK := Color("29414e")
const ACCENT := Color("65d9bf")

var buttons: Array[Button] = []
var panes: Array[ScrollContainer] = []
var rows: Array[Dictionary] = []
var pending: Dictionary = {}
var _sim: RefCounted
var _confirmation: HBoxContainer
var _message: Label
var _confirm: Button
var _cancel: Button
var _stage: Label
var _segments: Array[ColorRect] = []
var _title: Label
var _detail: Label
var _action: Button
var _contact_offer: Dictionary = {}
var _wallet: Label
var _clock: Label
var _history: Array[Label] = []


func build(ui: Script) -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_confirmation = _line(self)
	_confirm = ui._button(_confirmation, "Подтвердить")
	_cancel = ui._button(_confirmation, "Отмена")
	_message = ui._label(_confirmation, "", 17, AMBER)
	_message.size_flags_horizontal = SIZE_EXPAND_FILL
	_message.custom_minimum_size.x = 280
	_confirm.pressed.connect(_approve)
	_cancel.pressed.connect(clear_prompt)
	buttons.append_array([_confirm, _cancel])
	var body := _line(self, 14)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	panes.append(ui._thargoid_pane(body))
	panes.append(ui._thargoid_pane(body))
	panes[1].size_flags_stretch_ratio = 1.49
	var left: VBoxContainer = ui._column(panes[0], 10)
	var right: VBoxContainer = ui._column(panes[1], 10)
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	_build_contact(ui, left)
	for index in range(2):
		_build_faction(ui, right, index)
	hide()


static func _line(parent: Control, gap := 10) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", gap)
	parent.add_child(line)
	return line


func _build_contact(ui: Script, parent: Control) -> void:
	var card: VBoxContainer = ui._card(parent, 0)
	var head := _line(card)
	ui._label(head, "Первый контакт", 18, MINT).size_flags_horizontal = SIZE_EXPAND_FILL
	_stage = ui._label(head, "", 17, MINT)
	_stage.autowrap_mode = TextServer.AUTOWRAP_OFF
	var progress := _line(card, 6)
	for i in range(Contact.COMPLETE):
		var segment := ColorRect.new()
		segment.custom_minimum_size.y = 5
		segment.size_flags_horizontal = SIZE_EXPAND_FILL
		segment.mouse_filter = MOUSE_FILTER_IGNORE
		progress.add_child(segment)
		_segments.append(segment)
	_title = ui._label(card, "", 23, INK)
	_detail = ui._label(card, "", 17, MUTED)
	_action = ui._button(card, "")
	_action.pressed.connect(_contact)
	buttons.append(_action)
	_wallet = ui._label(card, "", 17, AMBER)
	var journal: VBoxContainer = ui._card(parent, 0)
	ui._label(journal, "Сводка с маршрутов", 20, INK)
	_clock = ui._label(journal, "", 16, MINT)
	journal.add_child(HSeparator.new())
	for i in range(Diplomacy.HISTORY):
		_history.append(ui._label(journal, "", 16, INK if i == 0 else MUTED))


func _build_faction(ui: Script, parent: Control, index: int) -> void:
	var card: VBoxContainer = ui._card(parent, 0)
	card.add_theme_constant_override("separation", 8)
	var head := _line(card)
	var title: Label = ui._label(head, "", 21, INK)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	var phase: Label = ui._label(head, "", 17, MINT)
	phase.autowrap_mode = TextServer.AUTOWRAP_OFF
	var meter := _line(card, 3)
	# Two half-width bars share zero in the middle.
	var sides: Array[ProgressBar] = []
	for i in range(2):
		var bar := ProgressBar.new()
		bar.size_flags_horizontal = SIZE_EXPAND_FILL
		bar.custom_minimum_size.y = 6
		bar.show_percentage = false
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.fill_mode = ProgressBar.FILL_END_TO_BEGIN if i == 0 else ProgressBar.FILL_BEGIN_TO_END
		bar.add_theme_stylebox_override("background", ui._style(TRACK, TRACK, 2, 0))
		var color := Color("e58a78") if i == 0 else ACCENT
		bar.add_theme_stylebox_override("fill", ui._style(color, color, 2, 0))
		meter.add_child(bar)
		sides.append(bar)
	var corridor: Label = ui._label(card, "", 16, AMBER)
	var detail: Label = ui._label(card, "", 17, INK)
	var stats: Label = ui._label(card, "", 16, MINT)
	var hint: Label = ui._label(card, "", 16, MUTED)
	var actions := _line(card)
	var talk: Button = ui._button(actions, "")
	var guard: Button = ui._button(actions, "")
	for button: Button in [talk, guard]:
		button.size_flags_horizontal = SIZE_EXPAND_FILL
		button.custom_minimum_size.y = 48
		button.add_theme_font_size_override("font_size", 16)
		buttons.append(button)
	talk.pressed.connect(_ask.bind(index, "talk"))
	guard.pressed.connect(_ask.bind(index, "guard"))
	rows.append({"title": title, "phase": phase, "sides": sides, "corridor": corridor, "detail": detail, "stats": stats,
		"hint": hint, "talk": talk, "guard": guard, "offer": {}})


func refresh(pilot: RefCounted, notice := "") -> void:
	_sim = pilot
	var status: Dictionary = pilot.diplomacy_status()
	var contact: Dictionary = status.contact
	_stage.text = "%d / %d" % [contact.stage, Contact.COMPLETE]
	for i in range(_segments.size()):
		_segments[i].color = ACCENT if i < contact.stage else TRACK
	_title.text = contact.title
	_detail.text = contact.detail
	_action.text = contact.action_label
	_action.disabled = not contact.can_act
	_action.visible = not _action.text.is_empty()
	_contact_offer = contact.duplicate()
	_wallet.text = "Баланс · %d кр.    Кристаллы · %d" % [status.credits, pilot.mining.cargo_amount("crystal")]
	var seconds := maxi(0, ceili(status.next_in))
	_clock.text = "Следующая смена через %d:%02d" % [seconds / 60, seconds % 60]
	for i in range(_history.size()):
		_history[i].visible = i == 0 or i < status.history.size()
		if _history[i].visible:
			_history[i].text = status.history[i] if i < status.history.size() else (
				"Договор возможен от %+d. При %d начинается война. Одна смена длится пять игровых минут." % [
					Diplomacy.TREATY_AT, Diplomacy.WAR_AT])
	for i in range(rows.size()):
		var row := rows[i]
		var faction: Dictionary = status.rows[i]
		row.title.text = faction.name
		row.phase.text = "%s   %+d" % [faction.phase, faction.score]
		row.phase.add_theme_color_override("font_color", ALERT if faction.score < 0 or faction.phase == "Блокада" else MINT)
		row.sides[0].value = maxi(0, -faction.score)
		row.sides[1].value = maxi(0, faction.score)
		row.corridor.text = faction.corridor
		row.detail.text = faction.detail
		row.stats.visible = faction.sent > 0
		row.stats.text = "Рейсов %d · Доставлено %d · Ограблено %d · Потеряно %d" % [
			faction.sent, faction.delivered, faction.robbed, faction.lost]
		row.hint.text = faction.hint
		row.hint.visible = not faction.hint.is_empty()
		row.talk.text = faction.talk_label
		row.talk.disabled = not faction.can_talk
		row.guard.text = faction.guard_label
		row.guard.disabled = not faction.can_guard
		row.offer = _offer(faction)
	if not notice.is_empty():
		clear_prompt(notice)
	elif not pending.is_empty() and not _current(pending.action, pending.offer, status):
		clear_prompt("Условия изменились. Проверьте предложение.")


func _offer(faction: Dictionary) -> Dictionary:
	return {"id": faction.id, "name": faction.name, "docked": _sim.docked, "phase": faction.phase,
		"can_talk": faction.can_talk, "can_guard": faction.can_guard,
		"talk_label": faction.talk_label, "guard_label": faction.guard_label}


func _current(action: String, offer: Dictionary, status: Dictionary) -> bool:
	if action == "contact":
		return offer == status.contact
	for faction: Dictionary in status.rows:
		if faction.id == offer.id:
			return _offer(faction) == offer
	return false


func _contact() -> void:
	if not pending.is_empty() or not _action.is_visible_in_tree() or _action.disabled:
		return
	if _contact_offer != _sim.diplomacy_status().contact:
		refresh(_sim, "Задание изменилось. Проверьте новый этап.")
		return
	if _contact_offer.get("confirm", false):
		_preview("contact", _contact_offer, "%s · %s?" % [_title.text, _action.text])
	else:
		requested.emit("contact", -1)


func _ask(index: int, action: String) -> void:
	var row := rows[index]
	if not pending.is_empty() or not row[action].is_visible_in_tree() or row[action].disabled:
		return
	if not _current(action, row.offer, _sim.diplomacy_status()):
		refresh(_sim, "Условия изменились. Проверьте предложение.")
		return
	var question := "Потратить 1 кристалл на переговоры?"
	if action == "guard":
		question = "Нанять охрану на %d смен за %d кр.?" % [Diplomacy.TERM, Diplomacy.COST]
	_preview(action, row.offer, "%s · %s" % [row.offer.name, question])


func _preview(action: String, offer: Dictionary, caption: String) -> void:
	pending = {"action": action, "offer": offer}
	_message.text = caption
	_confirmation.show()
	_confirm.show()
	_cancel.show()


func _approve() -> void:
	if pending.is_empty() or not _confirm.is_visible_in_tree():
		return
	var order := pending
	clear_prompt()
	if not _current(order.action, order.offer, _sim.diplomacy_status()):
		refresh(_sim, "Условия изменились. Проверьте предложение.")
		return
	requested.emit(order.action, order.offer.get("id", -1))


func clear_prompt(notice := "") -> void:
	pending = {}
	_confirmation.visible = not notice.is_empty()
	_confirm.hide()
	_cancel.hide()
	_message.text = notice


func reset() -> void:
	_sim = null
	clear_prompt()
	for pane: ScrollContainer in panes:
		pane.scroll_vertical = 0


func contains_button_at(button: Button, point: Vector2) -> bool:
	for pane: ScrollContainer in panes:
		if pane.is_ancestor_of(button):
			return pane.get_global_rect().has_point(point)
	return true

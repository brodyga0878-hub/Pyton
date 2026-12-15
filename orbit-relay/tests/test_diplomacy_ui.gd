extends SceneTree

const Board := preload("res://scripts/expansion_board.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Fronts := preload("res://scripts/faction_fronts.gd")

var _view: SubViewport
var _board: Board
var _actions: Array = []
var _checks := 0
var _errors: Array[String] = []


class SamplePilot extends Flight:
	var report := {
		"contact": {"title": "Первый посол", "stage": 2, "action_label": "Взять задание", "can_act": true,
			"detail": "Справа нажмите «Переговоры» у одной из фракций. Нужен 1 кристалл. Содружеству нужен замер планеты, Лиге — астероида."},
		"credits": 3456, "next_in": 91.25, "history": [], "rows": [],
	}

	func diplomacy_status() -> Dictionary:
		return report

	func setup() -> void:
		for i in range(8):
			report.history.append("Смена %d · Из Miackce вышел транспорт. Партия кристаллов погружена, корабль следует к месту назначения." % (16 - i))
		for i in range(2):
			report.rows.append({"id": i, "name": Fronts.faction_name(i), "phase": "Торговый договор" if i == 0 else "Конфликт",
				"corridor": "Станция ↔ Miackce", "score": 67 if i == 0 else -35, "sent": 23, "delivered": 19, "robbed": 2, "lost": 1,
				"detail": "Транспорт с оборудованием отправился в Miackce. До прибытия осталось две смены.",
				"hint": "Для переговоров и охраны нужны доверие таргоидов и стыковка с действующей станцией.",
				"talk_label": "Переговоры · 1 крис.", "guard_label": "Охрана · 120 кр.", "can_talk": true, "can_guard": true})


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	root.add_child(_view)
	_board = Board.new()
	_view.add_child(_board)
	_board.diplomacy_requested.connect(_receive_sample)
	for size: Vector2i in [Vector2i(854, 480), Vector2i(960, 540), Vector2i(1280, 720)]:
		_view.size = size
		await _visit()
	_board.diplomacy_requested.disconnect(_receive_sample)
	await _live_pilot()
	_view.queue_free()
	await process_frame
	for error in _errors:
		printerr(error)
	print("Diplomacy panel: %d checks, %d failures." % [_checks, _errors.size()])
	quit(int(not _errors.is_empty()))


func _live_pilot() -> void:
	_view.size = Vector2i(960, 540)
	var pilot := Flight.new()
	pilot._advance_world_calendar(600.0)
	pilot.system_id = Catalog.THARGOID_SYSTEMS[0]
	pilot.cartography.mark_discovered(pilot.system_id, pilot.orbit_time)
	pilot.target = Catalog.FIRST_THARGOID_SITE
	pilot._dock()
	pilot.credits = 200
	pilot.mining.insert_cargo("crystal", 2)
	_board.diplomacy_requested.connect(func(action: String, faction: int) -> void:
		if pilot.diplomacy_action(action, faction):
			_board.refresh(pilot.status_message))
	_board.open(pilot)
	await _settle()
	await _tap(_board._thargoid_tab)
	await _tap(_board._diplomacy_tab)
	var panel := _board._diplomacy
	var first := panel.rows[0]
	_expect(first.talk.disabled and first.guard.disabled, "Docked but untrusted pilots need a delivery first")
	await _tap(panel._action)
	await _tap(panel._action)
	_expect(panel.pending.action == "contact" and pilot.mining.cargo_amount("crystal") == 2, "Two successive taps cannot give away a crystal")
	await _tap(panel._cancel)
	_expect(pilot.diplomacy_status().contact.stage == 1 and pilot.thargoids.trust == 0, "Cancellation keeps the delivery open")
	await _tap(panel._action)
	await _tap(panel._confirm)
	_expect(pilot.credits == 272 and pilot.mining.cargo_amount("crystal") == 1 and not first.talk.disabled
		and not first.guard.disabled and panel._stage.text == "2 / 5", "Confirmed delivery enables diplomatic actions")
	await _tap(first.guard)
	await _tap(panel._confirm)
	_expect(pilot.credits == 152 and first.guard.disabled and pilot.diplomacy_status().rows[0].guarded == 12,
		"Payment for guards is applied once to the chosen route")
	await _tap(first.talk)
	await _tap(panel._confirm)
	_expect(pilot.diplomacy.first_partner == 0 and pilot.mining.cargo_amount("crystal") == 0 and first.talk.disabled
		and not panel._action.disabled, "One crystal selects one envoy and unlocks the survey")
	await _tap(panel._action)
	_expect(panel._stage.text == "3 / 5" and "планеты" in panel._title.text, "The UI shows the assigned planet survey")
	_board.close()


func _receive_sample(action: String, faction: int) -> void:
	_actions.append([action, faction])
	_board.refresh("Принято")


func _visit() -> void:
	_actions.clear()
	var pilot := SamplePilot.new()
	pilot.setup()
	var before := pilot.snapshot()
	_board.open(pilot)
	await _settle()
	var panel := _board._diplomacy
	_expect(not _board._diplomacy_tab.is_visible_in_tree() and not panel.is_visible_in_tree(), "No political controls on the frontier screen")
	await _tap(_board._thargoid_tab)
	_expect(_shown(_board._diplomacy_tab) and _shown(_board._close_button)
		and not _board._diplomacy_tab.get_global_rect().intersects(_board._thargoid_tab.get_global_rect()), "Colony header including Diplomacy fits")
	await _tap(_board._diplomacy_tab)
	_expect(_shown(panel) and _shown(_board._close_button) and _shown(panel.panes[0]) and _shown(panel.panes[1])
		and not _board._thargoid_page.visible and not _board._frontier_body.visible, "Dedicated two-pane view fits")
	_expect(_shown(panel._action) and panel._stage.text == "2 / 5" and "3456" in panel._wallet.text
		and "1:32" in panel._clock.text and before == pilot.snapshot(), "Reading balances, stage and next shift does not mutate the pilot")
	for i in range(2):
		var row := panel.rows[i]
		var faction: Dictionary = pilot.report.rows[i]
		_expect(row.title.text == faction.name and faction.phase in row.phase.text and str(faction.score) in row.phase.text
			and row.sides[i].value == 0 and row.sides[1 - i].value == abs(faction.score), "Signed relationship and direction")
		_expect("19" in row.stats.text and row.hint.text == faction.hint and row.detail.text == faction.detail and row.corridor.text == faction.corridor,
			"Trade status and participation requirements match the selected faction")
		var bounds := panel.panes[1].get_global_rect()
		for item: Control in [row.title, row.phase, row.stats, row.talk, row.guard]:
			var frame := item.get_global_rect()
			_expect(frame.position.x >= bounds.position.x and frame.end.x <= bounds.end.x, "Inside column · " + item.text)
	var first := panel.rows[0]
	var second := panel.rows[1]
	var talk: Button = first.talk
	_expect(_shown(talk) and _shown(first.guard) and panel.panes[1].get_global_rect().encloses(talk.get_global_rect()),
		"First faction's action fits above the fold")
	_swipe(talk.get_global_rect().get_center(), 114)
	await _settle()
	_expect(_actions.is_empty() and panel.pending.is_empty() and panel.panes[0].scroll_vertical == 0,
		"Dragging over negotiation never activates it")
	for pane: ScrollContainer in panel.panes:
		for i in range(9):
			_swipe(pane.get_global_rect().get_center(), 120)
	await _settle()
	_expect(panel.panes[0].get_global_rect().encloses(panel._history.back().get_global_rect())
		and panel.panes[1].get_global_rect().encloses(second.guard.get_global_rect()), "Last event and second delegation are accessible")
	if _view.size.x <= 960:
		_expect(panel.panes[1].scroll_vertical > 0 and panel.panes[0].scroll_vertical > 0, "Both touch lists scroll on small screens")
	await _tap(second.guard)
	_expect(panel.pending.action == "guard" and second.title.text in panel._message.text and "120" in panel._message.text
		and _actions.is_empty(), "Guard action previews faction and price")
	await _tap(panel._cancel)
	_expect(_actions.is_empty() and panel.pending.is_empty(), "Cancel preserves funds")
	await _tap(second.guard)
	pilot.report.rows[1].can_guard = false
	await _tap(panel._confirm)
	_expect(_actions.is_empty() and panel.pending.is_empty() and second.guard.disabled and "изменились" in panel._message.text,
		"Invalidated action cannot be confirmed")
	for pane: ScrollContainer in panel.panes:
		pane.scroll_vertical = 0
	await _settle()
	await _tap(talk)
	_board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _settle()
	_expect(panel.pending.is_empty() and not panel._confirmation.visible, "Focus loss clears pending action")
	var point := talk.get_global_rect().get_center()
	_touch(point, true)
	pilot.report.rows[0].phase = "Перемирие"
	_touch(point, false)
	await _settle()
	_expect(panel.pending.is_empty() and "Перемирие" in first.phase.text, "No stale negotiations after a political change")
	await _tap(talk)
	await _tap(panel._confirm)
	panel._confirm.pressed.emit()
	_expect(_actions == [["talk", 0]] and panel._message.text == "Принято", "One approval produces one negotiation")
	await _tap(panel._action)
	_expect(_actions.back() == ["contact", -1], "Contact action sends no faction choice")
	await _tap(talk)
	await _tap(_board._diplomacy_tab)
	_expect(not panel.visible and panel.pending.is_empty() and _board._thargoid_page.visible, "Returning to colonies cancels pending action")
	await _tap(_board._diplomacy_tab)
	await _tap(_board._thargoid_tab)
	_expect(_board._frontier_body.visible and not panel.visible and not _board._thargoid_page.visible,
		"Returning directly to the frontier restores its tabs")
	_board.close()


func _settle() -> void:
	for frame in range(3):
		await process_frame


func _shown(item: Control) -> bool:
	return item.is_visible_in_tree() and _view.get_visible_rect().encloses(item.get_global_rect())


func _tap(button: Button) -> void:
	_expect(_shown(button) and button.size.y >= 44 and not button.disabled, "Reachable touch control · " + button.text)
	var point := button.get_global_rect().get_center()
	_touch(point, true)
	_touch(point, false)
	await _settle()


func _swipe(point: Vector2, height: int) -> void:
	_touch(point, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 3
	drag.relative = Vector2(0, -height)
	drag.position = point + drag.relative
	_view.push_input(drag, true)
	_touch(drag.position, false)


func _touch(point: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 3
	event.position = point
	event.pressed = pressed
	_view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_errors.append("%s · %s" % [_view.size, message])
	return condition

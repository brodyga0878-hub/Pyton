extends SceneTree

const Board := preload("res://scripts/expansion_board.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")

var _view: SubViewport
var _board: Board
var _pilot: SamplePilot
var _actions: Array = []
var _checks := 0
var _errors: Array[String] = []


class SamplePilot extends Flight:
	var services := true
	var report: Dictionary = {
		"name": "Колонии таргоидов", "focus": "Расширение флота", "population": 12567, "fleet": 85,
		"stations": 3, "capacity": 6, "trust": 29, "next_in": 63.1, "ore": 185, "ice": 201,
		"crystal": 72, "alloys": 18, "history": [], "colonies": [],
	}

	func thargoid_status() -> Dictionary:
		return report

	func station_services_available() -> bool:
		return services if Catalog.is_thargoid_port(docked) else super.station_services_available()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_view = SubViewport.new()
	root.add_child(_view)
	_board = Board.new()
	_view.add_child(_board)
	_board.thargoid_requested.connect(_receive_sample)
	for size: Vector2i in [Vector2i(854, 480), Vector2i(960, 540), Vector2i(1280, 720)]:
		_view.size = size
		await _visit()
	_board.thargoid_requested.disconnect(_receive_sample)
	await _live_simulation()
	_view.queue_free()
	await process_frame
	for error in _errors:
		printerr(error)
	print("Thargoid colony board: %d checks, %d failures." % [_checks, _errors.size()])
	quit(int(not _errors.is_empty()))


func _receive_sample(action: String, port: int) -> void:
	_actions.append([action, port])
	_board.refresh("Получено 87 кр." if action == "deliver" else "Сигнал отмечен на карте.")


func _live_simulation() -> void:
	_view.size = Vector2i(854, 480)
	var pilot := Flight.new()
	var port := Catalog.FIRST_THARGOID_SITE
	var system := Catalog.system_of_site(port)
	_board.thargoid_requested.connect(func(action: String, destination: int) -> void:
		if pilot.thargoid_action(action, destination):
			_board.refresh(pilot.status_message))
	_board.open(pilot)
	await _settle()
	await _tap(_board._thargoid_tab)
	var first := _board._thargoid_rows[0]
	_expect(not first.actions.visible and not pilot.system_known(system), "A colony under construction has no active controls")
	pilot._advance_world_calendar(600.0)
	_board.refresh()
	await _settle()
	if not _expect(first.actions.visible and not first.route.disabled and first.deliver.disabled
			and not pilot.system_known(system), "Reading new outpost intelligence does not discover its system"):
		return
	var launch := pilot.position
	await _tap(first.route)
	_expect(pilot.system_known(system) and first.route.text == "Курс" and pilot.position == launch
		and pilot.jump_seconds_left <= 0.0, "Receiving a distant signal changes the chart without starting a jump")
	pilot._port_account.leave()
	pilot.system_id = system
	pilot.target = port
	pilot._dock()
	var initial := pilot.thargoid_status()
	var commodity: String = initial.colonies[0].good
	var credits := pilot.credits
	pilot.mining.insert_cargo(commodity, 3)
	_board.refresh()
	await _settle()
	await _tap(first.deliver)
	await _tap(_board._thargoid_confirm)
	var settled := pilot.thargoid_status()
	_expect(pilot.credits == credits + initial.colonies[0].reward and pilot.mining.cargo_amount(commodity) == 2
		and settled.trust == initial.trust + 1 and settled[commodity] == initial[commodity] + 1,
		"One confirmed delivery updates hold, payment, stock and trust exactly once")
	_expect(_board._thargoid_message.text == pilot.status_message and settled.history[0] in _board._thargoid_history.text
		and str(settled.budget) in _board._thargoid_budget.text and _shown(first.deliver),
		"Receipt, newest journal entry and remaining budget match the actual simulation")
	_board.close()


func _visit() -> void:
	_actions.clear()
	_pilot = SamplePilot.new()
	var data := _pilot.report
	for colony: Dictionary in Catalog.thargoid_colonies():
		var number: int = data.colonies.size()
		colony.merge({"system_name": Catalog.system(colony.system).name, "level": (number + 1) % 4,
			"progress": 63, "stage": "Развитие станции", "population": 1652 + number, "good": "crystal",
			"can_route": true, "can_deliver": true, "reward": 87, "route_label": "Отметить сигнал на карте",
			"reason": "Для передачи груза нужен допуск в док."})
		data.colonies.append(colony)
	for turn in range(18):
		data.history.append("Смена %d · Передача материалов." % turn)
	var before := _pilot.snapshot()
	_board.open(_pilot)
	await _settle()
	await _tap(_board._thargoid_tab)
	_expect(_shown(_board._thargoid_scroll) and _shown(_board._thargoid_report) and _shown(_board._close_button)
		and not _board._frontier_body.visible and _board._thargoid_page.visible, "Both panes fit the viewport")
	_expect(_board._thargoid_name.text == data.name and data.focus in _board._thargoid_focus.text
		and "1:04" in _board._thargoid_next.text and _pilot.snapshot() == before,
		"Inspecting development and the next decision leaves the voyage unchanged")
	for key: String in ["population", "fleet", "trust", "stations", "ore", "ice", "crystal", "alloys"]:
		var metric := _board._thargoid_metrics[key]
		_expect(str(data[key]) in metric.text and metric.get_global_rect().end.x <= _board._thargoid_report.get_global_rect().end.x,
			"Metric stays within its column · " + key)
	if not _expect(_board._thargoid_rows.size() == data.colonies.size(), "One card for each actual colony"):
		return
	var first := _board._thargoid_rows[0]
	var port: int = data.colonies[0].port
	_expect(first.progress.value == 63 and "Форпост" in first.level.text and "1652" in first.site.text
		and "87" in first.demand.text and first.deliver.disabled and _shown(first.deliver),
		"Outside the dock, costs remain visible but transfer is unavailable")
	_expect(first.route.text == data.colonies[0].route_label and _shown(first.route)
		and not first.route.get_global_rect().intersects(first.deliver.get_global_rect()), "Signal and delivery taps do not overlap")
	_swipe(first.route.get_global_rect().get_center(), 92)
	await _settle()
	_expect(_board._thargoid_scroll.scroll_vertical > 0 and _board._thargoid_report.scroll_vertical == 0
		and _actions.is_empty(), "A swipe on a route scrolls the colonies without activating the button")
	for i in range(16):
		_swipe(_board._thargoid_scroll.get_global_rect().get_center(), 110)
		_swipe(_board._thargoid_report.get_global_rect().get_center(), 110)
	await _settle()
	var last: Dictionary = _board._thargoid_rows.back()
	_expect(_board._thargoid_report.scroll_vertical > 0 and data.history.back() in _board._thargoid_history.text
		and _board._thargoid_scroll.get_global_rect().encloses(last.route.get_global_rect()), "Both lists reach their final entry")
	await _tap(last.route)
	_expect(_actions == [["route", data.colonies.back().port]] and "карте" in _board._thargoid_message.text,
		"A tapped signal uses the selected port and reports the result")
	_board._thargoid_scroll.scroll_vertical = 0
	await _settle()
	var point: Vector2 = first.route.get_global_rect().get_center()
	_touch(point, true)
	data.colonies[0].can_route = false
	_touch(point, false)
	await _settle()
	_expect(_actions.size() == 1 and first.route.disabled, "A stale signal cannot navigate")
	_pilot.docked = port
	_pilot.mining.insert_cargo("crystal", 2)
	_board.refresh()
	await _settle()
	await _tap(first.deliver)
	_expect(_actions.size() == 1 and "87" in _board._thargoid_message.text, "Offer preview has no side effects")
	await _tap(_board._thargoid_cancel)
	_expect(_board._thargoid_pending.is_empty() and _actions.size() == 1, "Transfer can be cancelled")
	await _tap(first.deliver)
	_pilot.services = false
	await _tap(_board._thargoid_confirm)
	_expect(_actions.size() == 1 and first.deliver.disabled and "изменились" in _board._thargoid_message.text,
		"Losing dock services during confirmation cancels the shipment")
	_pilot.services = true
	_board.refresh()
	await _settle()
	await _tap(first.deliver)
	_board.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(_board._thargoid_pending.is_empty() and not _board._thargoid_bar.visible, "Backgrounding cancels approval")
	await _settle()
	await _tap(first.deliver)
	await _tap(_board._thargoid_confirm)
	_board._thargoid_confirm.pressed.emit()
	_expect(_actions.size() == 2 and _actions.back() == ["deliver", port] and "87" in _board._thargoid_message.text,
		"Approval emits one cargo request for the intended port")
	_pilot.docked = 0
	await _tap(_board._thargoid_tab)
	_expect(_board._frontier_body.visible and not _board._thargoid_page.visible and _shown(_board._project_tab),
		"Return restores the expedition and faction tabs")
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

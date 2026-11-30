extends SceneTree

const Game := preload("res://main.tscn")
const Fixture := preload("res://tests/flight_fixture.gd")
const Link := preload("res://scripts/flight_comms_view.gd")
const Law := preload("res://scripts/law_network.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	viewport.own_world_3d = true
	root.add_child(viewport)
	var game := Game.instantiate()
	viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	var panel: CanvasLayer = game._comms
	panel.set_process(false)
	await _station_scene(viewport, game, panel)
	Fixture.launch(game.flight)
	var friendly := _friendly_contact(game.flight)
	if not friendly.is_empty():
		game.flight.position = friendly.position + Vector3.UP * 30.0
	game.flight.ship.fuel = 2.0
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["comms"])
	if _expect(panel.is_open() and not game._hud._input_enabled and panel._portrait.is_visible_in_tree()
		and "Видеоканал" in panel._title.text, "The live HUD touch opens an animated communication overlay"):
		var distress: Button = panel._buttons["distress"]
		await process_frame
		_tap(viewport, distress)
		_expect(distress.disabled and is_equal_approx(game.flight.ship.fuel, 2.0)
			and panel._caption.text == "Настройка канала", "Touch cannot request fuel during connection setup")
		panel._process(Link.CONNECT_TIME * 0.6)
		_expect(panel._caption.text == "Проверка сигнала" and panel._meter.value > 0.0
			and panel._meter.value < 1.0 and distress.disabled, "Identification advances the connection without arming commands")
		panel._process(Link.CONNECT_TIME + 0.01)
		_expect(panel._caption.text == "Приём" and panel._portrait.clock >= Link.CONNECT_TIME,
			"The portrait connects and advances independently of flight simulation")
		await process_frame
		var point := distress.get_global_rect().get_center()
		_touch(viewport, point, true)
		_touch(viewport, point, false, true)
		_expect(is_equal_approx(game.flight.ship.fuel, 2.0) and not panel._receipt.visible,
			"Canceling the touch does not send an emergency request")
		_tap(viewport, distress)
		_expect(is_equal_approx(game.flight.ship.fuel, 6.0) and panel._portrait.transmitting
			and not panel._receipt.visible and "Запрос передаётся" in panel._dialogue.text and distress.disabled,
			"The model completes emergency refueling while the outgoing line is shown")
		panel._process(Link.TRANSMIT_TIME + 0.01)
		_expect(is_equal_approx(game.flight.ship.fuel, 6.0) and panel._receipt.visible
			and "аварийного топлива" in panel._receipt.text and panel._portrait.reply_until > panel._portrait.clock
			and distress.disabled, "A real response transfers fuel and animates the visible receipt")
		_tap(viewport, panel._close)
		_expect(not panel.is_open() and game._hud._input_enabled, "Touch closing the view restores the flight HUD")

	await _call_selected_ship(viewport, game, friendly, panel)
	await _compact_channel(viewport, game, friendly, panel)
	game.presentation.change("language", 1)
	game._apply_presentation()
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["comms"])
	_expect(panel.is_open() and panel._title.text.begins_with("Video link")
		and panel._close.text == "End transmission" and game._hud._actions["comms"].text == "Comms"
		and panel._buttons["distress"].text == "Call for assistance" and panel._summary.text.begins_with("Choose a ship"),
		"English translates the live communication controls and dispatcher instructions")
	await process_frame
	_tap(viewport, panel._switch)
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	_tap(viewport, panel._buttons["report"])
	panel._process(Link.TRANSMIT_TIME + 0.01)
	_expect(panel._receipt.text.begins_with("Response\n") and "Speed" in panel._receipt.text
		and "Closing" in panel._summary.text and panel._dialogue.text == "You · Request ship data",
		"The addressed ship, pilot transcript and live telemetry appear in English")
	panel.handle_back()
	_check_flight_labels(game, 1)
	_check_flight_labels(game, 0)
	await _patrol_scene(viewport, game, panel)
	viewport.queue_free()
	await process_frame
	print("Flight communications view: %d checks, %d failures" % [_checks, _failures.size()])
	for message: String in _failures:
		printerr(message)
	quit(0 if _failures.is_empty() else 1)


func _station_scene(viewport: SubViewport, game: Node, panel: CanvasLayer) -> void:
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["comms"])
	viewport.size = Vector2i(854, 480)
	await process_frame
	_expect(panel.is_open() and panel._portrait.scene_kind == "station" and not panel._portrait.linked
		and not panel._dialogue.visible and game.flight.target_name(game.flight.docked) in panel._title.text,
		"The docked pilot hails their actual station with no speaking scene during setup")
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	var station_tint: Color = panel._portrait._tint()
	_expect(panel._portrait.linked and panel._portrait._voice_level() > 0.0
		and panel._dialogue.text == "Диспетчер порта на связи."
		and panel._hints["distress"].text == "Вызов помощи доступен в открытом полёте."
		and panel._scroll.get_global_rect().encloses(panel._dialogue.get_global_rect()),
		"The station scene greets the pilot and the line fits on the compact viewport")
	panel._process(Link.TransmissionPortrait.GREETING_TIME + 0.01)
	_expect(panel._portrait._voice_level() == 0.0 and panel._portrait.linked and station_tint.b > station_tint.r,
		"The quiet station animation and readable greeting survive the end of speech")
	_tap(viewport, panel._close)
	viewport.size = Vector2i(1280, 720)
	await process_frame


func _call_selected_ship(viewport: SubViewport, game: Node, contact: Dictionary, panel: CanvasLayer) -> void:
	if not _expect(not contact.is_empty(), "A nearby friendly scanner contact exists for the mobile call"):
		return
	var hud: CanvasLayer = game._hud
	_tap(viewport, hud._actions["navigation_toggle"])
	await process_frame
	_tap(viewport, hud._actions["scanner_toggle"])
	game._update_display(0.0)
	await process_frame
	var index: int = hud._scanner_ids.find(contact.id)
	if not _expect(index >= 0 and hud.scanner_is_open(), "The open scanner lists the actual in-range ship"):
		return
	var list: ItemList = hud._scanner_list
	var point := list.get_item_rect(index).get_center() + list.get_global_rect().position
	_touch(viewport, point, true)
	_touch(viewport, point, false)
	_tap(viewport, hud._actions["comms_contact"])
	if _expect(panel.is_open() and panel.contact_id() == contact.id and contact.name in panel._title.text,
		"Tapping a scanner row and Comms opens the addressed ship channel"):
		_expect(not panel._receipt.visible and "Сближение" in panel._summary.text
			and "30 м" in panel._summary.text and not panel._portrait.direction.is_zero_approx(),
			"The addressed ship shows real bearing and range without the dispatcher receipt")
		panel._process(Link.CONNECT_TIME + 0.01)
		await process_frame
		_expect(panel._portrait.scene_kind == "ship" and panel._dialogue.text == "Слышу вас. Готов принять запрос.",
			"The selected ship uses its own live scene and greeting")
		var report: Button = panel._buttons["report"]
		_tap(viewport, report)
		panel._process(Link.TRANSMIT_TIME + 0.01)
		_expect(panel._receipt.visible and contact.name in panel._receipt.text,
			"The addressed ship returns its own report rather than the dispatcher view")
		_tap(viewport, panel._close)


func _compact_channel(viewport: SubViewport, game: Node, contact: Dictionary, panel: CanvasLayer) -> void:
	if contact.is_empty():
		return
	game._open_comms(contact.id)
	viewport.size = Vector2i(854, 480)
	await process_frame
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	var screen := Rect2(Vector2.ZERO, Vector2(viewport.size))
	_expect(screen.encloses(panel._panel.get_global_rect()) and screen.encloses(panel._close.get_global_rect())
		and screen.encloses(panel._switch.get_global_rect()) and panel._switch.size.x >= 48.0,
		"The compact phone view fits the portrait, channel switch and close control")
	_tap(viewport, panel._buttons["report"])
	panel._process(Link.TRANSMIT_TIME + 0.01)
	_expect(panel._receipt.visible and contact.name in panel._receipt.text, "The addressed report is touchable on the compact viewport")
	await process_frame
	var origin: Vector3 = game.flight.position
	game.flight.position += Vector3.UP * 4000.0
	_tap(viewport, panel._buttons["report"])
	_expect(panel._caption.text == "Сигнал потерян" and panel._buttons["report"].disabled
		and "Команда недоступна" in panel._receipt.text, "A contact lost immediately before command dispatch returns actionable feedback")
	game.flight.position = origin
	panel._process(Link.SIGNAL_REFRESH + 0.01)
	_expect(panel._buttons["report"].disabled and panel._caption.text == "Настройка канала",
		"A returning contact establishes a new connection before accepting commands")
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	_tap(viewport, panel._buttons["report"])
	_expect(panel._portrait.transmitting and not panel._pending_receipt.is_empty(),
		"A reacquired contact can start another exchange")
	_tap(viewport, panel._switch)
	_expect(panel.contact_id() != contact.id and panel._pending_receipt.is_empty()
		and not panel._receipt.visible and panel._meter.value == 0.0,
		"Touch switching channels clears stale replies and reconnects independently")
	await process_frame
	_tap(viewport, panel._close)
	_expect(not panel.is_open() and game._hud._input_enabled, "Closing from the compact layout releases the flight controls")
	viewport.size = Vector2i(1280, 720)
	game._update_display(0.0)
	await process_frame


func _patrol_scene(viewport: SubViewport, game: Node, panel: CanvasLayer) -> void:
	var owner: int = game.flight.factions.owner(game.flight.system_id)
	game.flight._law.record(owner, "traffic", game.flight.orbit_time)
	game.flight._law.approach(game.flight, 0.05)
	game.flight.credits = 200
	game._update_display(0.0)
	await process_frame
	_tap(viewport, game._hud._actions["comms"])
	viewport.size = Vector2i(854, 480)
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	var button: Button = panel._buttons.get("answer")
	var heading: Label = panel._title
	var panel_rect: Rect2 = panel._panel.get_global_rect()
	var screen := Rect2(Vector2.ZERO, Vector2(viewport.size))
	if _expect(panel.is_open() and panel._portrait.scene_kind == "patrol" and panel._portrait._tint().r > panel._portrait._tint().b
		and panel._dialogue.text == "Говорит дозор. Принимаю запрос."
		and button != null and not button.disabled and "Срок ответа" in panel._summary.text
		and heading.get_line_count() == 2 and heading.get_visible_line_count() == 2 and screen.encloses(panel_rect),
		"The actual law patrol uses the patrol scene, live deadline and reply button"):
		var epoch: float = game.flight.orbit_time
		_tap(viewport, button)
		_expect(game.flight.law_status().phase == "negotiation" and panel._portrait.transmitting
			and not panel._receipt.visible and not panel._pending_receipt.is_empty(),
			"Answering the patrol immediately changes the legal state and queues the actual response")
		game._physics_process(8.0)
		panel._process(Link.TRANSMIT_TIME * 0.6)
		_expect(game.flight.orbit_time == epoch and panel._portrait.transmitting and not panel._receipt.visible,
			"The exchange advances only on the interface clock, not simulation time")
		panel._process(Link.TRANSMIT_TIME * 0.6)
		await process_frame
		_expect(panel._portrait._voice_level() > 0.0 and panel._receipt.visible
			and "Данные корабля приняты" in panel._receipt.text
			and panel._scroll.get_global_rect().encloses(panel._receipt.get_global_rect()),
			"The patrol's timed response is completely readable on the compact viewport")
		panel._process(Link.RECEIVE_TIME + 0.01)
		_expect(panel._portrait._voice_level() == 0.0 and panel._receipt.visible,
			"The response is retained after the patrol animation returns to idle")
		var scroll_box: Rect2 = panel._scroll.get_global_rect()
		var origin := scroll_box.get_center() + Vector2(0.0, 100.0)
		_drag(viewport, origin, origin - Vector2(0.0, 215.0))
		await process_frame
		_expect(panel._scroll.scroll_vertical > 0 and game.flight.credits == 200
			and scroll_box.encloses(panel._buttons["release"].get_global_rect()),
			"Dragging the compact transcript reaches the last action without executing a command")
		_drag(viewport, origin - Vector2(0.0, 220.0), origin)
		await process_frame
		_tap(viewport, panel._buttons["pay"])
		_expect(game.flight.law_status().debt == 0 and game.flight.credits == 105 and panel._portrait.transmitting,
			"Touch still pays the actual fine once while the second exchange starts")
		_tap(viewport, panel._close)
		_expect(not panel.is_open() and panel._pending_receipt.is_empty() and game.flight.credits == 105,
			"Closing during transmission drops visual state and preserves the paid fine")
		game._open_comms(Law.PATROL_ID)
		panel._process(Link.CONNECT_TIME + Link.TRANSMIT_TIME)
		_expect(panel._portrait.scene_kind == "patrol" and not panel._receipt.visible
			and panel._dialogue.text.begins_with("Говорит дозор"),
			"Reopening the same officer does not replay a previous exchange")
	if panel.is_open():
		panel.handle_back()


func _check_flight_labels(game: Node, language: int) -> void:
	game.presentation.change("language", language)
	game._apply_presentation()
	game._update_display(0.0)
	var hud: CanvasLayer = game._hud
	hud._sync_gear(game.flight.gear_status(), true)
	var english := language == 1
	_expect(hud._actions["fire"].text == ("Fire" if english else "Огонь")
		and hud._actions["gear"].text == ("Gear" if english else "Шасси")
		and hud._actions["gear"].tooltip_text.begins_with("Gear retracted" if english else "Шасси убрано")
		and hud._actions["missile_fire"].text.begins_with("Launch " if english else "Пуск ")
		and hud._actions["decoy"].text.begins_with("Decoys " if english else "Ловушки "),
		"Gear readiness, weapons and ammunition labels follow language %d" % language)


func _friendly_contact(flight: RefCounted) -> Dictionary:
	for contact: Dictionary in flight.traffic_contacts():
		if contact.role in ["trader", "patrol"] and not contact.get("hostile", false):
			return contact
	return {}


func _tap(viewport: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(viewport, point, true)
	_touch(viewport, point, false)


func _touch(viewport: SubViewport, point: Vector2, pressed: bool, canceled := false) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	viewport.push_input(event, true)


func _drag(viewport: SubViewport, from: Vector2, to: Vector2) -> void:
	_touch(viewport, from, true)
	var event := InputEventScreenDrag.new()
	event.index = 9
	event.position = to
	viewport.push_input(event, true)
	_touch(viewport, to, false)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

extends SceneTree

const Computer := preload("res://scripts/combat_computer.gd")
const Text := preload("res://scripts/flight_text.gd")

var _checks := 0
var _failures: Array[String] = []
var _commands: Array[String] = []
var _locks: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _check_panel()
	print("Combat computer: %d checks, %d failures" % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(int(not _failures.is_empty()))


func _check_panel() -> void:
	Text.set_language(0)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(1280, 720)
	root.add_child(viewport)
	var panel := Computer.new()
	panel.action_requested.connect(_on_action)
	panel.contact_requested.connect(_on_contact)
	viewport.add_child(panel)
	_expect(not panel.is_open() and not panel.handle_back(), "New tactical computer waits to be opened")
	var loadout := _loadout()
	var contacts := _contacts()
	panel.sync(loadout, contacts, "")
	panel.show()
	await process_frame
	await process_frame
	var fire := _button(panel, "Fire")
	var missile := _button(panel, "MissileFire")
	var first := _button(panel, "Contact1")
	var second := _button(panel, "Contact2")
	var close := _button(panel, "Close")
	var clear := _button(panel, "Clear")
	_expect(_fits(panel, viewport), "Tactical computer leaves the reticle and left flight view uncovered")
	_expect(_readable(close) and _readable(clear) and panel._missile.size.x >= 48.0,
		"The heading actions have readable labels and touch widths, and the ammo counter has room")
	_expect(first.get_meta("contact") == "raider" and not first.disabled and second.get_meta("contact") == "runner"
		and panel._rows[0].speed.text == "+19 м/с" and panel._rows[2].button.disabled
		and _button(panel, "Contact6").visible and panel._contact_count.text == "Контакты 6 из 7",
		"Lockable ships precede neutral traffic with signed telemetry and a bounded contact list")
	_expect(fire.disabled and missile.disabled and clear.disabled and panel._hull.label.text == "Корпус 87%"
		and panel._shield.label.text == "Щит 50%", "Own condition is visible before any weapons are armed")
	_tap(viewport, fire)
	_tap(viewport, first)
	_expect(_locks == ["raider"] and _commands.is_empty(), "Touch selects the displayed hostile once and cannot fire without a lock")

	panel.sync(loadout, contacts, "raider")
	_tap(viewport, fire)
	_tap(viewport, missile)
	_tap(viewport, _button(panel, "Decoy"))
	_tap(viewport, _button(panel, "Ecm"))
	_expect(_commands == ["fire", "missile_fire", "decoy", "ecm"] and first.disabled
		and first.get_meta("contact") == "raider", "One native touch dispatches each ready combat command with the lock pinned")
	_tap(viewport, clear)
	_expect(_locks == ["raider", ""], "The clear button requests release of the current lock")

	var hostile_point := second.get_global_rect().get_center()
	_touch(viewport, hostile_point, true)
	contacts[1].lockable = false
	panel.sync(loadout, contacts, "raider")
	_touch(viewport, hostile_point, false)
	_expect(_locks.size() == 2, "A contact becoming unavailable mid-gesture cannot trigger another target")
	contacts[1].lockable = true
	panel.sync(loadout, contacts, "raider")
	var missile_point := missile.get_global_rect().get_center()
	_touch(viewport, missile_point, true)
	loadout.missile.slot = 1
	panel.sync(loadout, contacts, "raider")
	_touch(viewport, missile_point, false)
	_expect(_commands.size() == 4, "Changing the selected missile rail while touching launch cancels the original command")
	var fire_point := fire.get_global_rect().get_center()
	_touch(viewport, fire_point, true)
	panel.sync(loadout, contacts, "runner")
	_touch(viewport, fire_point, false)
	_expect(_commands.size() == 4, "A changed lock during a trigger touch cannot fire at the replacement contact")

	var close_point := close.get_global_rect().get_center()
	_touch(viewport, close_point, true)
	var drag := InputEventScreenDrag.new()
	drag.index = 17
	drag.position = close_point + Vector2(24.0, 0.0)
	viewport.push_input(drag, true)
	_touch(viewport, close_point, false)
	_touch(viewport, close_point, true)
	panel.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_touch(viewport, close_point, false)
	_touch(viewport, close_point, true)
	panel.hide()
	panel.show()
	_touch(viewport, close_point, false)
	_expect(_commands.size() == 4, "Drag, focus loss and closing clear an unfinished touch")

	Text.set_language(1)
	viewport.size = Vector2i(640, 360)
	panel.sync(loadout, contacts, "runner")
	await process_frame
	await process_frame
	_expect(_fits(panel, viewport) and _button(panel, "Contact1").get_meta("contact") == "runner"
		and not _button(panel, "Contact3").visible and fire.text == "Fire" and close.text == "Close"
		and _readable(close) and _readable(clear) and panel._missile.size.x >= 48.0,
		"Short landscape layout keeps the current contact and translated touch controls inside the safe pane")
	loadout.projectile = true
	loadout.projectile_distance = 93.0
	loadout.missile.ready = false
	panel.sync(loadout, contacts, "runner")
	await process_frame
	_expect(_fits(panel, viewport) and missile.disabled and panel._hint.text == "Incoming missile · 93 m",
		"Readiness changes and incoming ordnance are shown while the computer is open")
	loadout.projectile = false
	loadout.fire = {"ok": false, "reason": "Камера завершает переход к нижней турели. Прицельный огонь пока недоступен."}
	panel.sync(loadout, contacts, "runner")
	await process_frame
	await process_frame
	_expect(_fits(panel, viewport) and fire.disabled, "A long firing restriction fits alongside all equipped actions on the small panel")
	_click(viewport, close)
	_expect(_commands.size() == 5 and _commands.back() == "close", "A physical mouse also dismisses the panel")
	_expect(panel.handle_back() and _commands.size() == 6 and _commands.back() == "close",
		"System back routes through the same dismissal command")
	Text.set_language(0)
	viewport.queue_free()


func _button(panel: Computer, suffix: String) -> Button:
	return panel.find_child("Combat" + suffix, true, false) as Button


func _fits(panel: Computer, viewport: SubViewport) -> bool:
	var screen := viewport.get_visible_rect()
	var bounds := panel._panel.get_global_rect()
	return screen.encloses(bounds) and bounds.position.x >= screen.get_center().x and bounds.end.x < screen.end.x


func _readable(button: Button) -> bool:
	var font := button.get_theme_font("font")
	var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	return button.is_visible_in_tree() and button.size.x >= maxf(48.0, text_width + 8.0)


func _tap(viewport: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(viewport, point, true)
	_touch(viewport, point, false)


func _touch(viewport: SubViewport, position: Vector2, pressed: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 17
	event.position = position
	event.pressed = pressed
	viewport.push_input(event, true)


func _click(viewport: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	viewport.push_input(motion, true)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.pressed = pressed
		viewport.push_input(event, true)


func _on_action(action: String) -> void:
	_commands.append(action)


func _on_contact(id: String) -> void:
	_locks.append(id)


func _expect(condition: bool, description: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(description)


static func _loadout() -> Dictionary:
	return {"name": "Нить", "hull": 87.0, "heat": 19.0, "shield": 40.0, "shield_max": 80.0,
		"fire": {"ok": true}, "ecm_fitted": true, "ecm_ok": true,
		"missile": {"fitted": true, "name": "Копьё", "slot": 0, "next_slot": 1, "ammo": 1, "ready": true},
		"decoy": {"count": 2, "ready": true}, "pulse": {"count": 1, "ready": true}}


static func _contacts() -> Array[Dictionary]:
	return [
		{"id": "raider", "name": "Рейдер «Тень»", "distance": 78.0, "closing_speed": 19.3, "attackable": true, "lockable": true},
		{"id": "runner", "name": "Рейдер «Сполох»", "distance": 120.0, "closing_speed": -12.0, "attackable": true, "lockable": true},
		{"id": "blocked", "name": "Рейдер «Искра»", "distance": 50.0, "closing_speed": 4.0, "attackable": true, "lockable": false},
		{"id": "hauler", "name": "Грузовик", "distance": 35.0, "relative_speed": 11.0, "attackable": false, "lockable": false},
		{"id": "patrol", "name": "Патруль", "distance": 40.0, "relative_speed": 18.0, "attackable": false, "lockable": false},
		{"id": "scout", "name": "Разведчик", "distance": 41.0, "relative_speed": 22.0, "attackable": false, "lockable": false},
		{"id": "convoy", "name": "Конвой", "distance": 100.0, "relative_speed": 12.0, "attackable": false, "lockable": false},
	]

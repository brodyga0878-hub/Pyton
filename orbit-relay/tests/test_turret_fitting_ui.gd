extends SceneTree

const Services := preload("res://scripts/port_services.gd")
var checks := 0
var failures: Array[String] = []


class FittingGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_fitting(Vector2i(854, 480))
	await _test_fitting(Vector2i(1544, 720))
	for failure: String in failures:
		printerr(failure)
	print("Independent turret fitting interface: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_fitting(size: Vector2i) -> void:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	root.add_child(view)
	var game := FittingGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game._hud.set_input_enabled(true)
	var pilot := game.flight
	pilot.credits = 120000
	game._update_display(0.0)
	await process_frame
	_tap(view, game._hud._actions["services"])
	await process_frame
	var panel := game._services
	_tap(view, panel._mining_toggle)
	await process_frame
	_tap(view, panel._equipment_tabs[Services.EquipmentPage.DEFENSE])
	await process_frame
	_tap(view, panel._defense_tabs[Services.DefensePage.TURRETS])
	await process_frame
	_expect(panel._defense_turrets.is_visible_in_tree() and not panel._defense_equipment.is_visible_in_tree(),
		"Real touch opens the independent turret page at %s" % size)
	_expect(_weapon(pilot, "upper") == "pulse" and _weapon(pilot, "lower") == "pulse",
		"The starter reports both actual fitted weapons")
	var focus: Button = panel._turret_buttons["combat_turret_upper_focus"]
	await _reveal(panel, focus)
	_expect(_inside(view, panel, focus) and not focus.disabled, "The upper purchase is a clipped, thumb-sized target")
	if size.x < 900:
		var before := pilot.snapshot()
		var start := focus.get_global_rect().get_center()
		_touch(view, start, true)
		var drag := InputEventScreenDrag.new()
		drag.index = 9
		drag.position = start - Vector2(0, 70)
		drag.relative = Vector2(0, -70)
		view.push_input(drag, true)
		_touch(view, drag.position, false)
		await process_frame
		_expect(panel._defense_scroll.scroll_vertical > 0 and pilot.snapshot() == before,
			"A finger swipe scrolls the narrow fitting page without buying the pressed weapon")
		await _reveal(panel, focus)
	var balance: int = pilot.credits
	var cost: int = pilot.service_offer("combat_turret_upper_focus").cost
	var nose: String = pilot.combat_equipment_status().weapon
	_tap(view, focus)
	await process_frame
	_expect(_weapon(pilot, "upper") == "focus" and _weapon(pilot, "lower") == "pulse"
		and pilot.combat_equipment_status().weapon == nose and pilot.credits == balance - cost,
		"Buying the upper gun charges its exact quote and leaves lower and nose weapons unchanged")
	var remove: Button = panel._turret_buttons["combat_turret_upper_remove"]
	await _reveal(panel, remove)
	_tap(view, remove)
	await process_frame
	_expect(_weapon(pilot, "upper").is_empty() and _weapon(pilot, "lower") == "pulse" and pilot.credits == balance - cost,
		"The upper weapon can be removed to reserve without charging or altering the lower gun")
	var pulse: Button = panel._turret_buttons["combat_turret_upper_pulse"]
	await _reveal(panel, pulse)
	_expect(pulse.text.contains("из резерва") and not pulse.disabled, "The replaced pulse weapon is offered from reserve")
	_tap(view, pulse)
	await process_frame
	_expect(_weapon(pilot, "upper") == "pulse" and pilot.credits == balance - cost,
		"Refitting the upper pulse consumes reserve without another purchase")
	var lower: Button = panel._turret_buttons["combat_turret_lower_focus"]
	await _reveal(panel, lower)
	_expect(_inside(view, panel, lower) and lower.text.contains("из резерва"),
		"The lower gun's own action remains reachable and offers the stored focus weapon")
	_tap(view, lower)
	await process_frame
	_expect(_weapon(pilot, "upper") == "pulse" and _weapon(pilot, "lower") == "focus" and pilot.credits == balance - cost,
		"The reserved focus weapon transfers to the lower position independently")
	await _reveal(panel, remove)
	_touch(view, remove.get_global_rect().get_center(), true)
	_expect(pilot.service_action("combat_turret_upper_remove"), "An external change can invalidate a held fitting quote")
	panel.refresh()
	await process_frame
	var changed := pilot.snapshot()
	_touch(view, remove.get_global_rect().get_center(), false)
	_expect(pilot.snapshot() == changed and remove.disabled, "A held fitting touch is cancelled when its real quote changes")
	_tap(view, panel._defense_tabs[Services.DefensePage.EQUIPMENT])
	await process_frame
	panel._request_turret_service("combat_turret_upper_pulse", "upper")
	_expect(pilot.snapshot() == changed and not panel._defense_turrets.is_visible_in_tree(),
		"A hidden turret page cannot execute an equipment action")
	view.queue_free()
	await process_frame


func _reveal(panel: Services, button: Button) -> void:
	panel._defense_scroll.ensure_control_visible(button)
	await process_frame
	await process_frame


func _weapon(pilot: RefCounted, position: String) -> String:
	return str(pilot.combat_equipment_status().turrets[position].weapon)


func _inside(view: SubViewport, panel: Services, button: Button) -> bool:
	var rect := button.get_global_rect()
	return button.is_visible_in_tree() and rect.size.y >= 44 \
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(rect) \
		and panel._defense_scroll.get_global_rect().intersection(rect).size.y >= 44


func _tap(view: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(view, point, true)
	_touch(view, point, false)


func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition

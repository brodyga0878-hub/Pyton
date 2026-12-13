extends SceneTree

var _checks := 0
var _failures: Array[String] = []


class PortGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for layout in [0, 1]:
		var view := SubViewport.new()
		view.size = Vector2i(854, 480)
		view.own_world_3d = true
		root.add_child(view)
		var game := PortGame.new()
		game.show_voyage_menu_on_launch = true
		view.add_child(game)
		game.set_process(false)
		game.set_physics_process(false)
		game._flight_active = true
		game._voyages.close()
		game.presentation.layout = layout
		game._apply_presentation()
		game._hud.set_input_enabled(true)
		game._update_display(0.0)
		await process_frame
		await _visit(view, game)
		view.queue_free()
		await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Industrial development overview: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _visit(view: SubViewport, game: PortGame) -> void:
	var pilot := game.flight
	var panel := game._market
	_tap(view, game._hud._actions["market"])
	await process_frame
	_tap(view, panel._freight_tab)
	await process_frame
	if not _expect(_visible(view, panel._ledger_tab) and not panel._development_button.is_visible_in_tree(),
			"The economic overview adds no button outside the ledger"):
		return
	_tap(view, panel._ledger_tab)
	await process_frame
	for button: Button in [panel._ledger_buttons[""], panel._ledger_buttons["pilot"], panel._ledger_buttons["npc"],
			panel._development_button, panel._ledger_copy]:
		_expect(_visible(view, button) and button.size.y >= 44.0, "Compact touch target fits for %s" % button.text)
	_tap(view, panel._ledger_buttons["pilot"])
	await process_frame
	var position := panel._development_button.get_global_rect()
	_tap(view, panel._development_button)
	await process_frame
	if not _expect(panel._development_list.is_visible_in_tree() and panel._development_button.button_pressed
			and panel._development_button.get_global_rect() == position and not panel._ledger_list.is_visible_in_tree()
			and not panel._ledger_copy.is_visible_in_tree() and not panel._ledger_buttons["pilot"].button_pressed,
			"Toggling the summary hides receipts and copying without moving the toggle"):
		return
	_expect("Смен завершено · 0" in panel._freight_count.text and "60:00" in panel._freight_count.text
		and "пока не модернизированы" in panel._development_stations.text, "Opening shift reports no fabricated activity")
	pilot._advance_world_calendar(14400.0)
	panel.refresh()
	await process_frame
	await process_frame
	var report := pilot.industrial_development_status()
	var funds: Array = pilot.state_finance_status().treasuries
	_expect(report.rounds == 4 and "Смен завершено · 4" in panel._freight_count.text
		and _visible(view, panel._freight_count) and _visible(view, panel._ledger_tab),
		"Refresh shows actual completed shifts and preserves navigation")
	for id in range(2):
		var row: Dictionary = panel._development_rows[id]
		var account: Dictionary = funds[id]
		_expect(_visible(view, row.title) and row.title.text == account.name
			and _visible(view, row.policy) and row.policy.text == (report.mine_label if id == 0 else report.factory_label)
			and "%d кр." % int(account.balance) in row.balance.text
			and "%d кр." % int(account.industrial_income) in row.balance.text,
			"Faction %d uses its own live policy, treasury and industrial income" % id)
	_expect("Добыто руды · %d" % int(report.mined) in panel._development_rows[0].work.text
		and "Выпущено микросхем · %d" % int(pilot.interstate_industry_status().produced) in panel._development_rows[1].work.text
		and "Продано приборов · %d" % int(report.local_sales) in panel._development_rows[1].work.text,
		"Mining and finished goods use their respective cumulative counters")
	for _drag in range(5):
		_swipe_up(view, panel._freight_scroll.get_global_rect())
	await process_frame
	var upgrades: Array = report.upgrades
	_expect(not upgrades.is_empty() and panel._freight_scroll.scroll_vertical > 0
		and panel._freight_scroll.get_global_rect().encloses(panel._development_stations.get_global_rect())
		and "Вложено %d кр." % (upgrades.size() * int(report.investment_cost)) in panel._development_investment.text,
		"Touch scrolling reveals upgrades and their whole cost")
	for project: Dictionary in upgrades:
		_expect(pilot.target_name(int(project.port)) in panel._development_stations.text
			and pilot.calendar_stamp(float(project.epoch)) in panel._development_stations.text
			and funds[int(project.owner)].name in panel._development_stations.text,
			"An actual upgraded port, owner and date appear together")
	var before := pilot.snapshot()
	_tap(view, panel._development_button)
	await process_frame
	_expect(panel._ledger_list.is_visible_in_tree() and panel._ledger_buttons["pilot"].button_pressed
		and panel._freight_scroll.scroll_vertical == 0 and _visible(view, panel._ledger_copy),
		"Closing the summary restores the selected pilot filter and the ledger controls")
	_tap(view, panel._development_button)
	await process_frame
	_tap(view, panel._ledger_buttons["npc"])
	await process_frame
	_expect(panel._ledger_buttons["npc"].button_pressed and not panel._development_list.visible
		and not panel._ledger_copy.disabled, "Selecting another receipt filter exits the summary")
	_tap(view, panel._development_button)
	await process_frame
	_tap(view, panel._ledger_tab)
	await process_frame
	_expect(panel._freight_list.is_visible_in_tree() and not panel._development_list.visible and pilot.snapshot() == before,
		"The return button closes both views without changing the simulation")


static func _visible(view: SubViewport, item: Control) -> bool:
	return item.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(item.get_global_rect())


static func _swipe_up(view: SubViewport, area: Rect2) -> void:
	var point := area.get_center()
	_touch(view, point, true)
	var movement := InputEventScreenDrag.new()
	movement.index = 9
	movement.position = point - Vector2(0, 100)
	view.push_input(movement, true)
	_touch(view, movement.position, false)


static func _tap(view: SubViewport, button: Button) -> void:
	var point := button.get_global_rect().get_center()
	_touch(view, point, true)
	_touch(view, point, false)


static func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 9
	event.position = point
	event.pressed = down
	view.push_input(event, true)


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

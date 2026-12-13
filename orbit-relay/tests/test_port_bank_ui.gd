extends SceneTree

const Services := preload("res://scripts/port_services.gd")

var _checks := 0
var _failures: Array[String] = []


class BankGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _visit_bank(Vector2i(854, 480))
	await _visit_bank(Vector2i(1544, 720))
	for failure: String in _failures:
		printerr(failure)
	print("Port bank interface: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _visit_bank(size: Vector2i) -> void:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	root.add_child(view)
	var game := BankGame.new()
	game.show_voyage_menu_on_launch = true
	view.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game._flight_active = true
	game._voyages.close()
	game._hud.set_input_enabled(true)
	var pilot := game.flight
	pilot.credits = 120
	game._update_display(0.0)
	await process_frame
	_tap(view, game._hud._actions["services"])
	await process_frame
	var panel := game._services
	if not _expect(_usable(view, panel._bank_toggle), "The core port shows a thumb-sized bank shortcut at %s" % size):
		view.queue_free()
		await process_frame
		return
	_tap(view, panel._bank_toggle)
	await process_frame
	var starting := pilot.state_finance_status()
	var quote := pilot.service_offer("bank_borrow")
	if not _expect(panel._station_page == Services.StationPage.BANK and _usable(view, panel._bank_borrow)
		and quote.allowed and str(quote.cost) in panel._bank_terms.text and str(quote.total) in panel._bank_terms.text,
		"The loan term, principal and total repayment are visible before touching borrow"):
		view.queue_free()
		await process_frame
		return
	var held := panel._bank_borrow.get_global_rect().get_center()
	_touch(view, held, true)
	pilot.update(0.25, Vector2.ZERO, 0.0, false, false)
	panel.refresh()
	await process_frame
	_touch(view, held, false)
	await process_frame
	var borrowed := pilot.state_finance_status()
	if not _expect(borrowed.loan_active and pilot.credits == 120 + int(quote.cost)
		and int(borrowed.bank_reserve) == int(starting.bank_reserve) - int(quote.cost)
		and "Вернуть до" in panel._bank_due.text and _usable(view, panel._bank_repay),
		"A borrow held across a normal clock tick issues one real loan, debits the finite bank and displays its exact deadline"):
		view.queue_free()
		await process_frame
		return
	held = panel._bank_repay.get_global_rect().get_center()
	_touch(view, held, true)
	pilot.credits = 25
	panel.refresh()
	await process_frame
	_touch(view, held, false)
	await process_frame
	_expect(pilot.credits == 25 and int(pilot.state_finance_status().remaining) == int(borrowed.remaining),
		"A held payment cannot debit a different amount after the in-game wallet changes")
	_tap(view, panel._bank_repay)
	await process_frame
	_expect(pilot.credits == 0 and int(pilot.state_finance_status().remaining) == int(borrowed.remaining) - 25
		and panel._bank_repay.disabled, "A new touch pays only the displayed amount and then disables an empty wallet")
	pilot.credits = 500
	pilot.orbit_time = float(borrowed.due) + 1.0
	panel.refresh()
	await process_frame
	_expect("Просрочен" in panel._bank_due.text and _usable(view, panel._bank_repay),
		"A past due date is visible and does not prevent repayment")
	for _payment in range(5):
		if _usable(view, panel._bank_repay):
			_tap(view, panel._bank_repay)
			await process_frame
	var settled := pilot.state_finance_status()
	_expect(not settled.loan_active and int(settled.bank_reserve) == int(starting.bank_reserve) + int(borrowed.interest),
		"Closing the loan through Main returns the principal and fixed interest to the bank once")
	pilot.credits = 700
	panel.refresh()
	_tap(view, panel._deposit_toggle)
	await process_frame
	var open: Button = panel._deposit_buttons.bank_deposit_large
	var collect: Button = panel._deposit_buttons.bank_withdraw
	_expect(_usable(view, open) and _usable(view, panel._deposit_buttons.bank_deposit_small)
		and "520" in open.text and "4%" in panel._bank_terms.text and "20" in panel._bank_terms.text,
		"Both savings products and the rates fit the panel at %s" % size)
	_tap(view, open)
	await process_frame
	_expect(_usable(view, collect) and pilot.credits == 200 and "досрочно" in collect.text
		and "500" in collect.text and "520" in panel._bank_terms.text, "Show early return and maturity amount")
	held = collect.get_global_rect().get_center()
	_touch(view, held, true)
	pilot.orbit_time = pilot.state_finance_status().deposit.due
	panel.refresh()
	await process_frame
	_touch(view, held, false)
	await process_frame
	_expect(pilot.credits == 200 and "520" in collect.text and _usable(view, collect),
		"A held early-withdrawal touch cannot accept a changed maturity quote")
	_tap(view, collect)
	await process_frame
	_expect(pilot.credits == 720 and _usable(view, open) and "20 кр." in panel._bank_terms.text,
		"Collect the exact interest once and reopen the savings form")
	_tap(view, panel._deposit_toggle)
	await process_frame
	_tap(view, panel._bank_borrow)
	await process_frame
	_expect(_usable(view, panel._bank_payoff) and "330" in panel._bank_payoff.text and _usable(view, panel._bank_repay),
		"Both the small payment and the full remaining loan are visible")
	_tap(view, panel._bank_payoff)
	await process_frame
	_expect(pilot.credits == 690 and not pilot.state_finance_status().loan_active and _usable(view, panel._bank_borrow),
		"One payoff tap debits only the shown balance")
	_tap(view, panel._bank_toggle)
	await process_frame
	_expect(panel._station_page == Services.StationPage.SERVICES and panel._services.visible,
		"The bank shortcut returns to the ordinary port service page")
	view.queue_free()
	await process_frame


func _usable(view: SubViewport, button: Button) -> bool:
	var rect := button.get_global_rect()
	return button.is_visible_in_tree() and not button.disabled and rect.size.y >= 44.0 \
		and view.get_visible_rect().encloses(rect)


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


func _expect(condition: bool, message: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(message)
	return condition

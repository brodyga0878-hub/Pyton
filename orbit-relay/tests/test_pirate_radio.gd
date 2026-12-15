extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Link := preload("res://scripts/flight_comms_view.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Economy := preload("res://scripts/port_economy.gd")
const RIEDQUAT := 949736

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_contact()
	await _test_touch()
	print("Pirate radio: %d checks, %d failures." % [_checks, _failures.size()])
	for failure: String in _failures:
		printerr(failure)
	quit(0 if _failures.is_empty() else 1)


func _encounter() -> Flight:
	var pilot := Flight.new()
	pilot.system_id = RIEDQUAT
	pilot.cartography.mark_discovered(RIEDQUAT, 0)
	pilot.target = Havens.port_for(RIEDQUAT)
	pilot._dock()
	if not _expect(pilot.mining.insert_cargo("ore", 4) and _offer(pilot.comms_status()).is_empty()
			and Fixture.depart(pilot), "Cargo does not trigger a demand on the docked station channel"):
		return null
	pilot.change_throttle(0.10)
	pilot.update(6.0, Vector2.ZERO, 0.0, false, false)
	if not _expect(pilot.ambient_status().danger and not _offer(pilot.comms_status()).is_empty(),
			"A real Riedquat ambush issues a demand during the warning interval"):
		return null
	return pilot


func _offer(state: Dictionary) -> Dictionary:
	for command: Dictionary in state.actions:
		if command.has("pirate_id"):
			return command
	return {}


func _test_contact() -> void:
	var pilot := _encounter()
	if pilot == null:
		return
	var shared := pilot.comms_status()
	var offer := _offer(shared)
	var demand: Dictionary = pilot.pirate_demand()
	var direct := pilot.comms_status(demand.id)
	_expect(offer.enabled and offer.pirate_id == demand.id and offer == _offer(direct)
			and shared.scene.id == demand.id and direct.scene.id == demand.id
			and Economy.good_name(demand.good) in offer.label and str(demand.quantity) in offer.label
			and ("%d с" % ceili(demand.seconds)) in direct.summary,
			"Both channels identify the same live attacker, terms and time left")
	var other := ""
	for id: String in shared.channels:
		if not id.is_empty() and id != demand.id:
			other = id
			break
	_expect(not other.is_empty() and _offer(pilot.comms_status(other)).is_empty()
			and not pilot.comms_action(offer.id, other) and pilot.comms_action("report", other),
			"An unrelated live channel still reports telemetry but cannot receive the cargo")
	_expect(not pilot.comms_action(offer.id, "lost") and not pilot.comms_action(offer.id + ":expired")
			and pilot.mining.cargo_amount("ore") == 4, "Unknown channels and altered commands cannot surrender cargo")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(pilot.snapshot()))
	var pending := Flight.new()
	if _expect(pending.restore(saved)
			and _offer(pending.comms_status()) == offer, "Pending terms survive a mid-encounter reload"):
		_expect(pending.mining.remove_cargo("ore", 4) and pending.mining.insert_cargo("medical", 4)
				and not pending.comms_action(offer.id) and pending.mining.cargo_amount("medical") == 4,
				"An old command cannot silently substitute a different cargo")
		pending.mining.remove_cargo("medical", 4)
		pending.mining.insert_cargo("ore", 4)
		pending.update(float(demand.seconds) + 0.2, Vector2.ZERO, 0.0, false, false)
		var remaining := pending.mining.cargo_amount("ore")
		_expect(pending.ambient_status().danger and _offer(pending.comms_status()).is_empty()
				and not pending.comms_action(offer.id, demand.id) and pending.mining.cargo_amount("ore") == remaining,
				"Even with the same attacker nearby, the first shot ends the offer")
	pilot.position += Vector3.UP * 4000.0
	_expect(not pilot.comms_action(offer.id) and not pilot.comms_action(offer.id, demand.id)
			and pilot.mining.cargo_amount("ore") == 4, "A stale button cannot transfer cargo after loss of contact")
	pilot = Flight.new()
	if not _expect(pilot.restore(saved) and _offer(pilot.comms_status(demand.id)) == offer,
			"Reloading the warning reopens the original pirate channel"):
		return
	var credits := pilot.credits
	_expect(pilot.comms_action(offer.id, demand.id) and pilot.status_event == "pirate_paid"
			and pilot.mining.cargo_amount("ore") == 4 - demand.quantity and pilot.credits == credits,
			"A direct reply after reloading transfers precisely the requested goods without a cash transaction")
	_expect(not pilot.comms_action(offer.id, demand.id) and not pilot.comms_action(offer.id)
			and _offer(pilot.comms_status()).is_empty() and pilot.mining.cargo_amount("ore") == 4 - demand.quantity,
			"Neither channel can repeat a completed surrender")
	var restored := Flight.new()
	_expect(restored.restore(JSON.parse_string(JSON.stringify(pilot.snapshot())))
			and not restored.comms_action(offer.id) and _offer(restored.comms_status()).is_empty()
			and restored.mining.cargo_amount("ore") == 4 - demand.quantity,
			"Reloading preserves the paid truce and exact cargo balance")


func _test_touch() -> void:
	var pilot := _encounter()
	if pilot == null:
		return
	var offer := _offer(pilot.comms_status())
	var requested := int(pilot.pirate_demand().quantity)
	var viewport := SubViewport.new()
	viewport.size = Vector2i(854, 480)
	root.add_child(viewport)
	var panel := Link.new()
	viewport.add_child(panel)
	panel.set_process(false)
	panel.dismissed.connect(panel.close)
	panel.command_requested.connect(func(action: String) -> void:
		panel.command_finished(pilot.comms_action(action, panel.contact_id())))
	panel.open(pilot, offer.pirate_id)
	await process_frame
	var button: Button = panel._buttons[offer.id]
	_tap(viewport, button)
	_expect(button.disabled and pilot.mining.cargo_amount("ore") == 4,
			"The transfer stays disabled until connected")
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	_expect(not button.disabled and button.text == offer.label and "бой" in panel._dialogue.text
			and panel._scroll.get_global_rect().encloses(button.get_global_rect())
			and Rect2(Vector2.ZERO, Vector2(viewport.size)).encloses(panel._close.get_global_rect()),
			"Both choices fit the compact view without scrolling")
	_tap(viewport, button, true)
	_tap(viewport, panel._close)
	_expect(not panel.is_open() and pilot.mining.cargo_amount("ore") == 4
			and not _offer(pilot.comms_status()).is_empty(), "Cancelling a touch or leaving the link never gives up cargo")
	panel.open(pilot)
	panel._process(Link.CONNECT_TIME + 0.01)
	await process_frame
	_tap(viewport, panel._buttons[offer.id])
	panel._process(Link.TRANSMIT_TIME + 0.01)
	_expect(panel._receipt.visible and pilot.status_message in panel._receipt.text
			and not panel._buttons.has(offer.id) and pilot.mining.cargo_amount("ore") == 4 - requested,
			"Touching the shared-channel command removes it and shows the actual transfer receipt")
	viewport.queue_free()
	await process_frame


func _tap(viewport: SubViewport, button: Button, cancel := false) -> void:
	var point := button.get_global_rect().get_center()
	for down: bool in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 3
		event.position = point
		event.pressed = down
		event.canceled = cancel and not down
		viewport.push_input(event, true)


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

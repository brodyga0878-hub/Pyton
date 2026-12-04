extends SceneTree

const Main := preload("res://main.tscn")
const Flight := preload("res://scripts/flight_sim.gd")
const Session := preload("res://scripts/session_io.gd")
const GOOD := "ore"

var _checks := 0
var _failures: Array[String] = []
var _viewport: SubViewport


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_viewport = SubViewport.new()
	_viewport.size = Vector2i(1280, 720)
	_viewport.own_world_3d = true
	root.add_child(_viewport)
	await _test_cargo_console()
	for game in _viewport.get_children():
		game.queue_free()
	await process_frame
	await _test_tractor_console()
	_viewport.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Cargo console integration: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_cargo_console() -> void:
	var game := Main.instantiate()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight._launch()
	if not _expect(game.flight.docked < 0 and game.flight.mining.insert_cargo(GOOD, 2),
		"Prepare a real airborne ship whose storage still has room"):
		return
	game.flight.position = Vector3(0, 0, 730)
	game.flight.velocity = Vector3.ZERO
	game.flight.autopilot = false
	game._handle_action("fuel")
	await process_frame
	var console: CanvasLayer = game._services
	if not _expect(console.is_open() and console._discard_row.visible and not console._discard_button.disabled,
		"An airborne ship can select and eject goods through the fuel and cargo console"):
		return
	await _tap(console._discard_button)
	_expect(game.flight.local_cargo_pods().is_empty() and game.flight.mining.cargo_amount(GOOD) == 2,
		"Arming the discard does not move cargo before confirmation")
	await _tap(console._discard_button)
	var pod: Dictionary = game.flight.cargo_pod_status()
	if not _expect(pod.active and game.flight.mining.cargo_amount(GOOD) == 1 and console._cargo_pod_row.visible,
		"Confirming launches a physical one-unit pod and updates the cargo console"):
		return
	var id: int = pod.id
	var mesh: Node3D = game._view._cargo_pod_views.get(id)
	_expect(is_instance_valid(mesh) and mesh.visible and mesh.position.is_equal_approx(pod.position),
		"The flight renderer creates a marked container at its simulated position")
	_expect(console._cargo_pod_collect.disabled, "A ship without the collection module cannot take a pod aboard")
	await _tap(console._cargo_pod_track)
	_expect(not console.is_open() and game.flight.cargo_pod_status().tracking and game._hud._input_enabled,
		"Tracking a container from the menu returns control to the pilot")
	var persisted := Flight.new()
	_expect(persisted.restore(Session.load_state()) and persisted.cargo_pod_status().tracking
		and persisted.cargo_pod_status().id == id, "The tracked physical pod is restored from the real autosave")

	game.flight.ship.fragment_collector = true
	game.flight.position = Vector3(pod.position) + Vector3(0, 0, 3)
	game.flight.velocity = pod.velocity
	game._handle_action("fuel")
	await process_frame
	if not _expect(console.is_open() and not console._cargo_pod_collect.disabled and console._cargo_pod_collect.text == "Подобрать",
		"Matching the pod's position and motion with a fitted collector enables pickup"):
		return
	await _tap(console._cargo_pod_collect)
	_expect(not game.flight.cargo_pod_status().active and game.flight.mining.cargo_amount(GOOD) == 2
		and not console._cargo_pod_row.visible and not game._view._cargo_pod_views.has(id),
		"Pickup returns exactly one original unit and removes the container from the console and scene")


func _test_tractor_console() -> void:
	var game := Main.instantiate()
	_viewport.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.flight = Flight.new()
	game.flight.credits = 1000
	game._update_display(0.0)
	game._handle_action("services")
	var console: CanvasLayer = game._services
	if not _expect(console.is_open(), "A normal port exposes its equipment vendor"):
		return
	await _tap(console._mining_toggle)
	var price: int = game.flight.service_offer("cargo_tractor").cost
	var tractor: Button = console._action_buttons["cargo_tractor"]
	var safe := _viewport.get_visible_rect().grow_individual(-24.0, -20.0, -24.0, -20.0)
	if not _expect(price > 0 and _viewport.get_visible_rect().encloses(tractor.get_global_rect()),
		"The flight equipment tab offers the tractor at an on-screen touch target"):
		return
	for button: Button in console._drive_buttons.values():
		_expect(safe.encloses(button.get_global_rect()), "The new offer leaves the %s drive selector inside the safe area" % button.text)
	await _tap(tractor)
	if not _expect(game.flight.ship.cargo_tractor and game.flight.credits == 1000 - price
		and not game.flight.service_offer("cargo_tractor").allowed,
		"Purchase through the service UI installs an independent tractor and debits the quote once"):
		return
	_expect(not tractor.disabled and tractor.text == "Снять в резерв",
		"After purchase the service button offers to store the tractor in reserve")
	await _tap(console._close_button)
	game.flight._launch()
	game.flight.position = Vector3(0, 0, 730)
	game.flight.velocity = Vector3.ZERO
	game.flight.autopilot = false
	if not _expect(game.flight.mining.insert_cargo(GOOD, 1) and game.flight.jettison_cargo(GOOD),
		"Prepare a physical container for the onboard test"):
		return
	var pod: Dictionary = game.flight.cargo_pod_status()
	var distance: float = Flight.FRAGMENT_COLLECT_RANGE + 25.0
	game.flight.position = Vector3(pod.position) - game.flight.forward() * distance
	game.flight.velocity = pod.velocity
	var fuel: float = game.flight.ship.fuel
	game._handle_action("fuel")
	await process_frame
	if not _expect(console.is_open() and console._cargo_pod_collect.text == "Притянуть"
		and not console._cargo_pod_collect.disabled and not game.flight.ship.fragment_collector,
		"The cargo console offers tractor capture beyond the contact collector's reach"):
		return
	await _tap(console._cargo_pod_collect)
	_expect(not console.is_open() and game.flight.local_cargo_pods().is_empty() and game.flight.mining.cargo_amount(GOOD) == 1
		and is_equal_approx(game.flight.ship.fuel, fuel - Flight.CARGO_TRACTOR_FUEL),
		"One tap consumes the beam's fuel and accepts exactly one unit of cargo")


func _tap(button: Button) -> void:
	await process_frame
	if not _expect(button.is_visible_in_tree() and not button.disabled, "Interactive cargo button: " + button.text):
		return
	var at := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var touch := InputEventScreenTouch.new()
		touch.index = 4
		touch.position = at
		touch.pressed = pressed
		_viewport.push_input(touch, true)
	await process_frame


func _expect(condition: bool, description: String) -> bool:
	_checks += 1
	if not condition:
		_failures.append(description)
	return condition

extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Services := preload("res://scripts/port_services.gd")
const Ships := preload("res://scripts/ship_systems.gd")

var checks := 0
var failures: Array[String] = []


class YardGame extends "res://scripts/main.gd":
	func _save(_keep_backup: bool = false) -> void:
		pass


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_supply_and_migration()
	await _test_touch(Vector2i(854, 480), true)
	await _test_touch(Vector2i(1544, 720), false)
	for failure: String in failures:
		printerr(failure)
	print("Fleet shipyard catalogue: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _test_supply_and_migration() -> void:
	var home := Flight.new()
	home.credits = 200000
	var registry := home.shipyard_catalog_entries()
	if not _expect(registry.size() == 45 and home.shipyard_offers().size() == 2,
			"All 45 commercial ships are listed and the previous two offers stay in their own market"):
		return
	var moorings := {
		0: _at_yard(0),
		10: _at_yard(10),
		Catalog.FRINGE_ARRIVAL_PORT: _at_yard(Catalog.FRINGE_ARRIVAL_PORT),
	}
	var roles := {}
	for model: Dictionary in registry:
		var hull: String = model.id
		roles[model.role] = true
		var quote := home.shipyard_catalog_offer(hull)
		var berth: int = quote.supplier
		var destination: Dictionary = moorings[berth]
		var pilot := Flight.new()
		if not _expect(pilot.restore(destination) and pilot.shipyard_available(), "Restore licensed berth for " + hull):
			continue
		if hull == Ships.STARTER_HULL:
			_expect(pilot.shipyard_swap(Ships.FREIGHTER_HULL), "Use a different ship before rebuying the starter")
		var before: int = pilot.credits
		var old: String = pilot.ship.hull_id
		var local := pilot.shipyard_catalog_offer(hull)
		var base := int(Ships.profile(hull).price)
		var expected := base if local.stocked else base + ceili(float(base) * 0.1)
		if not _expect(local.purchase_ok and local.purchase_cost == expected
				and pilot.shipyard_action("catalog_purchase", hull) and pilot.ship.hull_id == hull
				and pilot.credits == before - expected and pilot.shipyard_storage().size() == 1
				and pilot.shipyard_storage()[0].hull == old,
				"Buy through the normal catalogue transaction, with exact cost and parking: " + hull):
			continue
		var restored := Flight.new()
		_expect(restored.restore(pilot.snapshot()) and restored.ship.hull_id == hull
			and restored.mining.cargo_capacity == restored.ship.cargo_capacity()
			and restored.combat.ordnance.slots.size() == Ships.missile_rails_for(hull),
			"Cold reload restores purchased hull, cargo capacity and launcher rails: " + hull)
		if berth != 0 and not quote.stocked:
			var unchanged := home.snapshot()
			_expect(not quote.purchase_ok and not home.shipyard_action("catalog_purchase", hull) and home.snapshot() == unchanged,
				"A catalogue from another yard cannot buy its remote delivery: " + hull)
	_expect(roles.size() == 9, "Every commercial catalogue class ships at least one hull")
	var offsite := Flight.new()
	_expect(not offsite.shipyard_action("catalog_purchase", "missing-hull"), "Unknown IDs are ignored by normal yard rules")
	var hauling := ""
	for model: Dictionary in registry:
		if model.role == "shuttle":
			hauling = model.id
			break
	if not hauling.is_empty():
		var poor := Flight.new()
		poor.credits = 0
		var saved := poor.snapshot()
		_expect(not poor.shipyard_action("catalog_purchase", hauling) and poor.snapshot() == saved,
			"An unfunded catalogue transaction preserves the entire pilot save")


func _test_touch(size: Vector2i, check_reprice: bool) -> void:
	var view := SubViewport.new()
	view.size = size
	view.own_world_3d = true
	root.add_child(view)
	var game := YardGame.new()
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
	var yard := game._services
	_tap(view, yard._yard_toggle)
	await process_frame
	_tap(view, yard._yard_tabs[Services.YardPage.CATALOG])
	await process_frame
	if not _expect(yard._yard_catalog.visible and yard._yard_catalog_position.text == "1 / 15"
			and yard._yard_catalog_filter.text.ends_with("45") and _inside(view, yard._yard_catalog_next),
			"The full catalogue is reachable by real touches at %s" % size):
		view.queue_free()
		await process_frame
		return
	if check_reprice:
		await _test_repriced_touch(view, pilot, yard)
	_tap(view, yard._yard_catalog_filter)
	await process_frame
	var ordered: String = yard._yard_catalog_id
	var selected := pilot.shipyard_catalog_offer(ordered)
	if _expect(yard._yard_catalog_filter.text.begins_with("Шаттлы") and selected.get("role") == "shuttle"
			and not selected.stocked and _inside(view, yard._yard_catalog_purchase)
			and _inside(view, yard._yard_catalog_exchange) and not yard._yard_catalog_purchase.disabled,
			"The compact class filter shows a shippable model and both purchase controls at %s" % size):
		var credits: int = pilot.credits
		_tap(view, yard._yard_catalog_purchase if check_reprice else yard._yard_catalog_exchange)
		await process_frame
		if check_reprice:
			_expect(pilot.ship.hull_id == ordered and pilot.credits == credits - int(selected.purchase_cost)
				and pilot.shipyard_storage().size() == 1 and game._view._ship.is_inside_tree(),
				"A normal new ship purchase through Main installs the visible frame and parks the previous hull")
			_tap(view, yard._yard_tabs[Services.YardPage.HANGAR])
			await process_frame
			_expect(yard._yard_stored_rows[0].switch.visible and _inside(view, yard._yard_stored_rows[0].switch),
				"The previously owned ship is selectable through the existing hangar")
		else:
			_expect(pilot.ship.hull_id == ordered and pilot.credits == credits - int(selected.net_cost)
				and pilot.shipyard_storage().is_empty() and game._view._ship.is_inside_tree(),
				"Catalogue exchange credits the previous hull and applies the exact displayed fee")
	view.queue_free()
	await process_frame


func _test_repriced_touch(view: SubViewport, pilot: Flight, yard: Services) -> void:
	var target := Ships.SCOUT_HULL
	for _page in range(15):
		var located := false
		for button: Button in yard._yard_catalog_rows:
			if button.get_meta("hull") == target:
				_tap(view, button)
				await process_frame
				located = true
				break
		if located:
			break
		_tap(view, yard._yard_catalog_next)
		await process_frame
	pilot.orbit_time = float(Flight.SHIPYARD_FEATURES_START + 2) * Flight.SHIPYARD_STOCK_SECONDS
	yard.refresh()
	await process_frame
	var price := pilot.shipyard_catalog_offer(target)
	if not _expect(yard._yard_catalog_id == target and price.stocked and price.purchase_ok
			and _inside(view, yard._yard_catalog_purchase), "A stocked scout shows its local quote in the catalogue"):
		return
	var held := yard._yard_catalog_purchase.get_global_rect().get_center()
	_touch(view, held, true)
	pilot.orbit_time += Flight.SHIPYARD_STOCK_SECONDS
	yard.refresh()
	await process_frame
	var before := pilot.snapshot()
	_touch(view, yard._yard_catalog_purchase.get_global_rect().get_center(), false)
	var repriced := pilot.shipyard_catalog_offer(target)
	_expect(not repriced.stocked and repriced.purchase_ok and repriced.purchase_cost > price.purchase_cost
		and pilot.snapshot() == before, "A touch held across restock cannot accept a higher price on release")


func _at_yard(port: int) -> Dictionary:
	var pilot := Flight.new()
	pilot.credits = 200000
	var state := pilot.snapshot()
	var berth := pilot.docking_position(port)
	state.position = [berth.x, berth.y, berth.z]
	state.system_id = Catalog.system_of_site(port)
	state.target = port
	state.docked = port
	return state


func _inside(view: SubViewport, button: Button) -> bool:
	return button.is_visible_in_tree() and button.get_global_rect().size.y >= 44 \
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(button.get_global_rect())


func _tap(view: SubViewport, button: Button) -> void:
	var center := button.get_global_rect().get_center()
	_touch(view, center, true)
	_touch(view, center, false)


func _touch(view: SubViewport, point: Vector2, down: bool) -> void:
	var input := InputEventScreenTouch.new()
	input.index = 4
	input.position = point
	input.pressed = down
	view.push_input(input, true)


func _expect(condition: bool, label: String) -> bool:
	checks += 1
	if not condition:
		failures.append(label)
	return condition

extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Market := preload("res://scripts/port_market.gd")
const Economy := preload("res://scripts/port_economy.gd")
const Trade := Economy.DosTrade
const Session := preload("res://scripts/session_io.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var pilot := Flight.new()
	pilot.start_solar_voyage()
	pilot.target = Catalog.dos_target(Catalog.SOLAR_SYSTEM, 6)
	pilot._dock()
	pilot.credits = 100000
	var port := pilot.docked
	var banned := ""
	var titles := {}
	for good: String in Trade.ITEMS:
		var title := Trade.title(good)
		var terms := Trade.terms(port, good, 0)
		_check(title != "" and title not in titles, "Distinct DOS label for " + good + " · " + title)
		titles[title] = true
		_check(terms.index == Trade.ITEMS.find(good) and terms == Trade.terms(port, good, 0), "Deterministic terms for " + good)
		if terms.illegal:
			banned = good
			_check(not pilot.market_trade(good, "buy", 1), "Prohibited purchase")
	_check(Trade.ITEMS.size() == 33 and Trade.EXTRA.size() == 25, "Eight existing goods shared")
	var view := Market.new()
	root.add_child(view)
	view.build()
	view.open(pilot)
	view._historical_goods.pressed.emit()
	var seen := {}
	for group in range(Economy.GROUPS.size()):
		for good: String in view._goods_buttons:
			if view._goods_buttons[good].visible:
				_check(good in Trade.ITEMS and good not in seen, "Only DOS commodities displayed once per cycle")
				seen[good] = true
		view._change_group(1)
	_check(seen.size() == 33, "All six market pages reachable")
	view.close()
	view.queue_free()
	await process_frame
	var price := pilot.credits
	var stock := pilot.market.stock(port, "water")
	_check(pilot.market_trade("water", "buy", 2) and pilot.mining.cargo_amount("water") == 2 and pilot.market.stock(port, "water") == stock - 2, "Two tonnes leave the market")
	var cold := Flight.new()
	_check(Session.save_state(pilot.snapshot(), "user://trade.json") == OK and cold.restore(Session.load_single_state("user://trade.json"))
		and cold.mining.cargo_amount("water") == 2 and cold.market.stock(port, "water") == stock - 2, "Carry new cargo and stocks through disk")
	_check(cold.market_trade("water", "sell", 2) and cold.credits <= price and cold.mining.cargo_amount("water") == 0, "Round trip cannot mint credits")
	_check(not banned.is_empty(), "A local ban is represented")
	if banned != "":
		_check(pilot.mining.insert_cargo(banned, 1), "Bring a unit from abroad")
		pilot._inspect_docked_cargo()
		_check(pilot.mining.cargo_amount(banned) == 0 and pilot.law_status().counts.smuggling == 1, "Local government confiscates only forbidden goods")
	var previous := cold.courier_offer()
	var ships := cold._shipyard_stock()
	cold._advance_world_calendar(90.0)
	cold._hold_docked_pose()
	var next := cold.courier_offer()
	_check(previous.id != next.id and not cold.accept_courier(previous.id), "Stale advert refused")
	_check(not ships.is_empty() and ships != cold._shipyard_stock(), "Midnight rotates stock")
	_check(cold.accept_courier(next.id) and Flight.new().restore(cold.snapshot()), "Accepted daily terms survive a reload")
	print("DOS market and jobs: %d checks, %d failures" % [checks, failures])
	quit(int(failures > 0))

func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		printerr(label)
		failures += 1

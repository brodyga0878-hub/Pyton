extends SceneTree
## Run godot --headless --no-header --path orbit-relay --script /absolute/path/market_audit.gd to print TSV.
## Every transaction runs on a separate copy of the initial state, without advancing the clock.

const Flight = preload("res://scripts/flight_sim.gd")
const Catalog = preload("res://scripts/sector_catalog.gd")
const Economy = preload("res://scripts/port_economy.gd")
const PORTS := [0, 3, 10]
const FUNDS := 1000
var checks := 0
var errors := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var result := []
	_check(ProjectSettings.get_setting("application/config/version") == "0.147.0", "version")
	_check(Economy.GOODS.size() == 33, "catalogue")
	for port in PORTS:
		var template := _port(port)
		_check(template.credits == 0 and template.docked == port and template.orbit_time == 0
			and template.mining.ore_hold == 0 and template.station_services_available(), "fresh berth")
		var rows := []
		var state := template.snapshot()
		for good in Economy.GOODS:
			var fresh := Flight.new()
			_check(fresh.restore(state), "fresh restore "+good)
			var offer := fresh.market_quote(good, "buy", 1)
			var stock := fresh.market.stock(port, good)
			_check(offer.stock == stock and fresh.market_trade(good, "buy", 1) == offer.ok, "empty wallet "+good)
			_check(fresh.mining.cargo_amount(good) == int(offer.ok) and fresh.market.stock(port, good) == stock - int(offer.ok) and fresh.credits == (-offer.cost if offer.ok else 0), "empty wallet balance "+good)
			var quotes := {}
			for side in ["buy", "sell"]:
				var pilot := Flight.new()
				_check(pilot.restore(state), "new transaction "+good)
				pilot.credits = FUNDS
				if side == "sell":
					_check(pilot.mining.insert_cargo(good, 1), "initial item "+good)
				var q := pilot.market_quote(good, side, 1)
				_check(stock == q.stock and q.unit == q.cost and (q.ok == q.listed) and q.listed == (q.allowance != 0), "public quote "+good)
				_check(pilot.market_trade(good, side, 1) == q.ok, "transaction "+good)
				var delta := (1 if side == "sell" else -1) * int(q.ok)
				_check(pilot.credits == FUNDS + delta * int(q.cost) and pilot.market.stock(port, good) == stock + delta and pilot.mining.cargo_amount(good) == int(side == "sell") - delta, "settlement "+good)
				_check(Flight.new().restore(pilot.snapshot()), "restore after transaction "+good)
				quotes[side] = q
			_check(offer.unit == quotes.buy.unit and (not offer.listed or quotes.sell.unit < quotes.buy.unit), "spread "+good)
			rows.append({"name":Economy.good_name(good),"good":good,"stock":stock,"start":offer,"buy":quotes.buy,"sell":quotes.sell})
		result.append({"port":port,"name":template.target_name(port),"profile":template.market_profile(port),"rows":rows})
	if errors:
		quit(1)
		return
	printerr("Market audit: %d checks, %d failures" % [checks, errors])
	print("Порт\t№\tТовар Android\tКод\tОстаток, ед.\tПилот покупает 1 ед., кр.\tПилот продаёт 1 ед., кр.\tЛимит на борту, ед.\tПокупка при 0 кр.\tПокупка при 1 000 кр.\tПродажа при 1 000 кр. и 1 ед. в трюме")
	for station: Dictionary in result:
		var number := 0
		for row: Dictionary in station.rows:
			number += 1
			var quota := int(row.buy.allowance)
			print("\t".join(PackedStringArray([station.name, str(number), row.name, row.good, str(row.stock),
				str(row.buy.unit) if row.buy.listed else "—", str(row.sell.unit) if row.sell.listed else "—",
				"Без квоты" if quota < 0 else "Запрет" if quota == 0 else str(quota),
				"Выплата за вывоз" if row.start.ok else row.start.reason, "Доступна" if row.buy.ok else row.buy.reason,
				"Доступна" if row.sell.ok else row.sell.reason])))
	quit(0)


func _port(port: int) -> Flight:
	var pilot := Flight.new()
	if port != 0:
		var station := pilot.target_contact(port)
		var state := pilot.snapshot()
		state.merge({"system_id":Catalog.system_of_site(port),"position":[station.x,station.y,station.z],"docked":port,"target":port},true)
		_check(pilot.restore(state), "valid berth at %d" % port)
	return pilot


func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		printerr("Failure: " + label)
		errors += 1

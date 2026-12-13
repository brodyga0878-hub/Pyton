extends RefCounted
## Each economic shift consumes actual goods. Shipments and their invoices stay
## with the existing carriers, so a long calendar skip cannot settle a load twice.

const Catalog := preload("res://scripts/sector_catalog.gd")
const INVESTMENT_COST := 500
const INDUSTRY_RESERVE := 1500
const Industry := preload("res://scripts/interstate_industry.gd")
const Hauler := preload("res://scripts/interstate_procurement.gd")
const Export := preload("res://scripts/industrial_exports.gd")
const INTERVAL := 3600.0
const MINE_PORT := 1
const SHIFT_COST := 120
const DEVICE_PRICE := 120
const DEVICE_MAX := 4
const RESERVE := 6
const FIELDS := ["rounds", "mined", "consumed", "local_sales", "mine_action", "factory_action", "upgrades"]
const MINE_POLICIES := {
	"planning": "Оценка запасов",
	"mine": "Добыча руды",
	"reserve": "Сохранение запасов",
	"rations": "Нужны рационы",
	"funds": "Экономия бюджета",
	"backlog": "Приостановка добычи",
}
const FACTORY_POLICIES := {
	"planning": "Оценка заказов",
	"market": "Местная сборка",
	"recovery": "Пополнение казны",
	"surplus": "Разгрузка склада",
	"export": "Резерв для экспорта",
	"optics": "Нужна оптика",
}

var _upgrades: Array[Dictionary] = []
var rounds := 0
var mined := 0
var consumed := 0
var local_sales := 0
var _mine_action := "planning"
var _factory_action := "planning"


static func next_event_time(epoch: float) -> float:
	var due := (floorf(epoch / INTERVAL) + 1.0) * INTERVAL
	return due if due <= Industry.MAX_EPOCH else INF


func advance(market: RefCounted, carrier: Dictionary, exports: Dictionary, produced: int,
		treasuries: Array, colonies: Array) -> void:
	rounds += 1
	# Commonwealth workshops use delivered chips to maintain the mining fleet.
	# Unsold stock stays on the market. A second shift can clear a backlog.
	var available := mini(int(exports.delivered) - consumed, market.stock(Export.DESTINATION, Industry.OUTPUT) - RESERVE)
	var workshop_limit := Export.LOT * (2 if int(colonies[0]) > 0 else 1)
	var used := mini(available, workshop_limit)
	if used > 0 and market.change_stock(Export.DESTINATION, Industry.OUTPUT, -used):
		consumed += used
	_mine_action = _plan_mine(market, carrier, int(treasuries[0].balance))
	if _mine_action == "mine":
		# The food depot provisions a shift. The ore goes to the depot, not
		# directly to the factory. The freighter still has to buy and move it.
		if market.change_stock(MINE_PORT, "rations", -1):
			if market.change_stock(MINE_PORT, Industry.ORE, Hauler.LOT):
				mined += Hauler.LOT
			else:
				market.change_stock(MINE_PORT, "rations", 1)
				_mine_action = "reserve"
		else:
			_mine_action = "rations"
	# League workshops fit local optics to chips that are not already on a
	# freighter. Only a completed device earns the public contract price.
	var chips := int(market.stock(Industry.MARKET_PORT, Industry.OUTPUT))
	var available_local := mini(produced - int(exports.dispatched) - local_sales, chips - RESERVE)
	var optics := int(market.stock(Industry.MARKET_PORT, "optics"))
	var quota := 2
	_factory_action = "market"
	if int(treasuries[1].balance) < 960:
		_factory_action = "recovery"
		quota = DEVICE_MAX
	elif chips >= 48 and int(colonies[1]) > 0:
		_factory_action = "surplus"
		quota = DEVICE_MAX
	var units := mini(quota, mini(available_local, optics))
	if available_local < 1:
		_factory_action = "export"
	elif optics < 1:
		_factory_action = "optics"
	elif market.change_stock(Industry.MARKET_PORT, "optics", -units):
		if market.change_stock(Industry.MARKET_PORT, Industry.OUTPUT, -units):
			local_sales += units
		else:
			market.change_stock(Industry.MARKET_PORT, "optics", units)
			_factory_action = "export"


func _plan_mine(market: RefCounted, carrier: Dictionary, funds: int) -> String:
	if market.stock(Industry.MARKET_PORT, Industry.OUTPUT) > 88 or carrier.phase in ["holding", "waiting_capacity"]:
		return "backlog"
	for port: int in Hauler.SOURCES:
		if market.stock(port, Industry.ORE) >= Hauler.STOCK_FLOOR + Hauler.LOT:
			return "reserve"
	if funds < SHIFT_COST:
		return "funds"
	if market.stock(MINE_PORT, "rations") < 1:
		return "rations"
	return "mine"


func upgraded(port: int) -> bool:
	for project: Dictionary in _upgrades:
		if int(project.port) == port:
			return true
	return false


func invested(authority: int) -> int:
	var total := 0
	for project: Dictionary in _upgrades:
		if int(project.owner) == authority:
			total += INVESTMENT_COST
	return total


func invest(market: RefCounted, strategy: RefCounted, accounts: Array, epoch: float) -> void:
	# Leave working capital for the two possible ore contracts and the next
	# mining shift. Each state can equip at most one commissioned port per shift.
	for owner in range(2):
		var account: Dictionary = accounts[owner]
		if int(account.balance) < INDUSTRY_RESERVE + INVESTMENT_COST \
				or int(account.industrial_income) < INVESTMENT_COST:
			continue
		var supplier := 0 if owner == 0 else Industry.MARKET_PORT
		var part := "machinery" if owner == 0 else "optics"
		if market.stock(supplier, part) < RESERVE + 2:
			continue
		for colony: Dictionary in Catalog.STRATEGY_COLONIES:
			var port := int(colony.port)
			if upgraded(port) or strategy.owner(int(colony.system)) != owner:
				continue
			if market.change_stock(supplier, part, -2):
				_upgrades.append({"port": port, "owner": owner, "epoch": epoch})
			break


func valid_commissions(strategy: RefCounted) -> bool:
	for upgrade in _upgrades:
		var region := Catalog.system_of_site(int(upgrade.port))
		if strategy.owner(region) != int(upgrade.owner) or strategy.commissioned_at(region) > float(upgrade.epoch):
			return false
	return true


func extraction_cost() -> int:
	@warning_ignore("integer_division")
	return (mined / Hauler.LOT) * SHIFT_COST


func mine_net(carrier: Dictionary) -> int:
	return int(carrier.spent) - int(carrier.loaded_cost) - extraction_cost() - invested(0) if rounds else 0


func factory_net(exports: Dictionary) -> int:
	return int(exports.spent) - int(exports.loaded_cost) + local_sales * DEVICE_PRICE - invested(1) if rounds else 0


func policy(id: int) -> Dictionary:
	if id == 0:
		return {"policy_label": "Приоритет · " + str(MINE_POLICIES[_mine_action]),
			"policy_result": "Добыто %d ед. · Израсходовано %d микросхем" % [mined, consumed]}
	return {"policy_label": "Приоритет · " + str(FACTORY_POLICIES[_factory_action]),
		"policy_result": "Продано %d приборов · Выручка %d кр." % [local_sales, local_sales * DEVICE_PRICE]}


func status(epoch: float) -> Dictionary:
	var result := snapshot()
	result.merge({"investment_cost": INVESTMENT_COST, "mine_cost": extraction_cost(), "device_revenue": local_sales * DEVICE_PRICE,
		"retail_sales": consumed * Export.RETAIL_PER_UNIT, "next_at": next_event_time(epoch),
		"mine_label": MINE_POLICIES[_mine_action], "factory_label": FACTORY_POLICIES[_factory_action]})
	return result


func snapshot() -> Dictionary:
	return {"rounds": rounds, "mined": mined, "consumed": consumed, "local_sales": local_sales,
		"mine_action": _mine_action, "factory_action": _factory_action, "upgrades": _upgrades.duplicate(true)}


func restore(raw: Variant, epoch: float) -> bool:
	if not raw is Dictionary or raw.size() != FIELDS.size() or not raw.has_all(FIELDS) \
			or not _integer(raw.rounds, floori((epoch + Industry.CLOCK_TOLERANCE) / INTERVAL)) \
			or not _integer(raw.mined, int(raw.rounds) * Hauler.LOT) or int(raw.mined) % Hauler.LOT != 0 \
			or not _integer(raw.consumed, int(raw.rounds) * Export.LOT * 2) \
			or not _integer(raw.local_sales, int(raw.rounds) * DEVICE_MAX) \
			or not raw.mine_action is String or not raw.factory_action is String \
			or not MINE_POLICIES.has(raw.mine_action) or not FACTORY_POLICIES.has(raw.factory_action) \
			or (raw.rounds == 0) != (raw.mine_action == "planning") or (raw.rounds == 0) != (raw.factory_action == "planning") \
			or (raw.mine_action == "mine" and raw.mined == 0) \
			or (raw.factory_action in ["market", "surplus", "recovery"] and raw.local_sales == 0):
		return false
	if not raw.upgrades is Array or raw.upgrades.size() > Catalog.STRATEGY_COLONIES.size():
		return false
	var seen: Array[int] = []
	var last: Array[float] = [0.0, 0.0]
	var projects: Array[Dictionary] = []
	for item: Variant in raw.upgrades:
		if not item is Dictionary or item.size() != 3 or not item.has_all(["port", "owner", "epoch"]) \
				or not _integer(item.port, Catalog.SITE_ID_LIMIT - 1) or not Catalog.is_strategy_port(int(item.port)) \
				or int(item.port) in seen or not _integer(item.owner, 1) or not _integer(item.epoch, floori(epoch)) \
				or fmod(float(item.epoch), INTERVAL) != 0.0 or float(item.epoch) <= last[int(item.owner)] \
				or raw.rounds == 0:
			return false
		seen.append(int(item.port))
		last[int(item.owner)] = float(item.epoch)
		projects.append({"port": int(item.port), "owner": int(item.owner), "epoch": float(item.epoch)})
	_upgrades = projects
	rounds = int(raw.rounds)
	mined = int(raw.mined)
	consumed = int(raw.consumed)
	local_sales = int(raw.local_sales)
	_mine_action = raw.mine_action
	_factory_action = raw.factory_action
	return true


static func _integer(value: Variant, maximum: int) -> bool:
	return (value is int or value is float) and value >= 0 and value <= maximum and value == floorf(value)

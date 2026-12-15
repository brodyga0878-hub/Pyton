extends SceneTree

const Planner := preload("res://scripts/production_plan.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
const GOODS := ["ore", "ice", "crystal", "grain", "rations", "hydrogen", "alloys", "circuits",
	"medical", "power_cells", "scrap", "machinery"]
const FIELDS := ["site", "good", "quantity", "inputs", "cost", "reason"]
# These ports select the established profile. Prices for the behavioural
# tests are synthetic so that each condition can be varied independently.
const FACTORY := 0
const FARM := 1
const MINE := 3
const SHIPPER := 11
const RECYCLER := Catalog.FRINGE_SECOND_PORT
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_real_quotations()
	_extraction()
	_warehouse()
	_costs()
	_priority()
	print("Production decisions: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _real_quotations() -> void:
	var market := Economy.new()
	var seen := {}
	var active := {}
	for port in range(Catalog.FIRST_DOS_SITE, Catalog.FIRST_THARGOID_SITE):
		if not Catalog.is_procedural_port(port):
			continue
		var profile := Economy.profile(port, -1, 1, 0, false)
		var specialty: String = profile.specialty
		if seen.has(specialty):
			continue
		seen[specialty] = true
		var bids := {}
		var asks := {}
		var stock := {}
		for good: String in GOODS:
			bids[good] = market.trade_value(port, good, "sell", 1, profile)
			asks[good] = market.trade_value(port, good, "buy", 1, profile)
			stock[good] = 26
		var target := stock.duplicate()
		for recipe: Dictionary in Planner.RECIPES[specialty]:
			var good: String = recipe.good
			var key := "%s %s" % [specialty, good]
			var deposit := [{"site": 44, "good": good, "remaining": 50}]
			stock[good] = 20
			var plan := Planner.choose(port, stock, target, recipe.cost, deposit, bids, asks, {good: 6})
			_expect(plan.size() == FIELDS.size() and plan.has_all(FIELDS)
				and plan.good == good and plan.quantity == recipe.quantity and plan.cost == recipe.cost
				and plan.inputs == recipe.inputs and plan.site == (44 if recipe.get("extract", false) else -1)
				and Economy.good_name(good) in plan.reason, key + " with historical terminal prices: " + plan.reason)
			var expense: int = plan.cost
			for input: String in plan.inputs:
				expense += int(plan.inputs[input]) * int(asks[input])
			_expect(expense < int(bids[good]) * int(plan.quantity), key + " covers full replacement cost")
			stock[good] = 26
			active[good] = true
	_expect(seen.size() == 6 and active.size() == 11 and not active.has("scrap"),
		"Six specializations, eleven products and one recovered input")


func _extraction() -> void:
	var deposits := [{"site": 51, "good": "ore", "remaining": 14}, {"site": 32, "good": "ore", "remaining": 14},
		{"site": 1, "good": "ice", "remaining": 100}, {"site": 7, "good": "ore", "remaining": 7}]
	var bids := {"ore": 30, "rations": 22}
	var stock := {"ore": 2, "rations": 1}
	var targets := {"ore": 8, "rations": 1}
	var args := [MINE, stock, targets, 8, deposits, bids, {"rations": 30}, {"ore": 6}]
	var before := args.duplicate(true)
	var plan := Planner.choose.callv(args) as Dictionary
	_expect(plan.site == 32 and plan.quantity == 4 and plan.inputs == {"rations": 1}
		and plan.cost == 8 and plan.good == "ore", "Choose the richest matching vein, tie by ID")
	deposits.reverse()
	_expect(Planner.choose.callv(args) == plan, "Deposit array order does not change the shift")
	deposits.reverse()
	plan.inputs.rations = 20
	_expect(args == before and Planner.choose.callv(args).inputs.rations == 1, "No mutation of caller or recipe data")
	deposits.resize(1)
	deposits[0].remaining = Planner.DEPOSIT_RESERVE + 2
	_expect(Planner.choose.callv(args).quantity == 2, "Small vein produces a smaller profitable load")
	deposits[0].remaining = Planner.DEPOSIT_RESERVE + 1
	_idle(Planner.choose.callv(args), "окупается")
	deposits[0].remaining = Planner.DEPOSIT_RESERVE
	_idle(Planner.choose.callv(args), "залежей")
	deposits[0].remaining = 50
	stock.rations = 0
	_idle(Planner.choose.callv(args), Economy.good_name("rations"))
	stock.rations = 1
	args[3] = 7
	_idle(Planner.choose.callv(args), "8 кр.")


func _warehouse() -> void:
	var stock := {"ice": 8, "hydrogen": 10}
	var targets := {"hydrogen": 10}
	var shortage := {"hydrogen": 0}
	var args := [SHIPPER, stock, targets, 50, [], {"ice": 13, "hydrogen": 18}, {"ice": 15}, shortage]
	_idle(Planner.choose.callv(args), "достаточно")
	shortage.hydrogen = 3
	_expect(Planner.choose.callv(args).quantity == 3, "Remote demand can justify an export lot")
	stock.hydrogen = 13
	_idle(Planner.choose.callv(args), "достаточно")
	stock.hydrogen = 8
	shortage.hydrogen = 2
	_idle(Planner.choose.callv(args), "спрос")
	stock.hydrogen = 0
	shortage.hydrogen = 0
	_idle(Planner.choose.callv(args), "достаточно")
	stock.hydrogen = 16
	shortage.hydrogen = 100
	_idle(Planner.choose.callv(args), "склад")
	stock.hydrogen = Economy.MAX_STOCK - 1
	targets.hydrogen = Economy.MAX_STOCK
	_idle(Planner.choose.callv(args), "партию")
	stock.hydrogen = Economy.MAX_STOCK
	_idle(Planner.choose.callv(args), "склад")
	_idle(Planner.choose(-1, {}, {}, 999, [], {}, {}, {}), "производства")


func _costs() -> void:
	var stock := {"ore": 3, "alloys": 4}
	var targets := {"ore": 2, "alloys": 6}
	var bids := {"ore": 20, "alloys": 29}
	var asks := {"ore": 35}
	# The first unit is surplus worth 20. The second costs 35 to replace.
	# At 29 each, sales cover exactly those 55 plus a three-credit operating bill.
	_idle(Planner.choose(MINE, stock, targets, 50, [], bids, asks, {}), "окупается")
	bids.alloys = 30
	var plan := Planner.choose(MINE, stock, targets, 3, [], bids, asks, {})
	_expect(plan.good == "alloys" and plan.quantity == 2 and plan.inputs == {"ore": 2}
		and plan.site == -1 and plan.cost == 3, "Input value influences the decision, only operating costs are charged")
	asks.ore = 50
	_idle(Planner.choose(MINE, stock, targets, 3, [], bids, asks, {}), "окупается")
	stock.ore = 4
	_expect(Planner.choose(MINE, stock, targets, 3, [], bids, asks, {}).quantity == 2,
		"Surplus can be processed even if repurchasing would be expensive")
	_idle(Planner.choose(RECYCLER, {}, {"alloys": 4}, 12, [], {"alloys": 40}, {}, {}), "Металлолом")
	_idle(Planner.choose(RECYCLER, {"scrap": 4}, {"alloys": 4}, 12, [], {"alloys": 40}, {}, {}), "цены сырья")
	_idle(Planner.choose(RECYCLER, {"scrap": 4}, {"alloys": 4}, 12, [], {"scrap": 6}, {}, {}), "цены сбыта")


func _priority() -> void:
	var stock := {"alloys": 10, "crystal": 10}
	var bids := {"alloys": 50, "crystal": 40, "circuits": 30, "power_cells": 40}
	var targets := {"circuits": 4, "power_cells": 3}
	var plan := Planner.choose(FACTORY, stock, targets, 20, [], bids, {}, {})
	_expect(plan.good == "circuits", "Choose higher margin with comparable demand")
	plan = Planner.choose(FACTORY, stock, targets, 20, [], bids, {}, {"power_cells": 25})
	_expect(plan.good == "power_cells", "An energy shortage can change the production mix")
	plan = Planner.choose(FACTORY, stock, targets, 7, [], bids, {}, {"power_cells": 25})
	_expect(plan.good == "circuits", "Unaffordable high-priority lot does not block a cheaper one")
	var farm := {"ice": 1, "grain": 0, "rations": 0}
	var goal := {"grain": 4, "rations": 2}
	var prices := {"ice": 30, "grain": 16, "rations": 28}
	plan = Planner.choose(FARM, farm, goal, 20, [], prices, {"grain": 22}, {})
	_expect(plan.good == "grain" and plan.inputs == {"ice": 1}, "Farm grows the missing feedstock first")
	farm.ice = 0
	farm.grain = plan.quantity
	plan = Planner.choose(FARM, farm, goal, 20, [], prices, {"grain": 22}, {})
	_expect(plan.good == "rations" and plan.quantity == 2 and plan.inputs == {"grain": 1},
		"Next shift can process harvested grain")


func _idle(plan: Dictionary, expected: String) -> void:
	_expect(plan.size() == FIELDS.size() and plan.has_all(FIELDS) and plan.quantity == 0
		and plan.cost == 0 and plan.site == -1 and plan.good.is_empty() and plan.inputs.is_empty()
		and expected in plan.reason, "Idle shift: expected " + expected + ", got " + str(plan))


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(label)

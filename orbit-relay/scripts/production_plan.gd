extends RefCounted
## Pure, single-shift decision. The caller owns the deposit, warehouse and cash.
## Input valuations are for comparing alternatives only. The returned cost is
## strictly the operating bill (labour, power and transport), paid once per lot.
const Economy := preload("res://scripts/port_economy.gd")
const DEPOSIT_RESERVE := 3
const EXPORT_LOTS := 2

# Recipes are ordered to resolve equal scores deterministically after a reload.
const RECIPES := {
	"mining": [
		{"good": "ore", "quantity": 4, "inputs": {"rations": 1}, "cost": 8, "extract": true},
		{"good": "ice", "quantity": 5, "inputs": {"rations": 1}, "cost": 8, "extract": true},
		{"good": "crystal", "quantity": 3, "inputs": {"rations": 1}, "cost": 8, "extract": true},
		{"good": "alloys", "quantity": 2, "inputs": {"ore": 2}, "cost": 3},
	],
	"industry": [
		{"good": "circuits", "quantity": 4, "inputs": {"alloys": 1, "crystal": 1}, "cost": 7},
		{"good": "power_cells", "quantity": 3, "inputs": {"alloys": 1, "crystal": 1}, "cost": 8},
		{"good": "machinery", "quantity": 2, "inputs": {"alloys": 1, "circuits": 1}, "cost": 8},
	],
	"research": [
		{"good": "medical", "quantity": 3, "inputs": {"grain": 1, "power_cells": 1}, "cost": 7},
	],
	"transit": [
		{"good": "hydrogen", "quantity": 3, "inputs": {"ice": 1}, "cost": 4},
	],
	"food": [
		{"good": "grain", "quantity": 4, "inputs": {"ice": 1}, "cost": 4},
		{"good": "rations", "quantity": 2, "inputs": {"grain": 1}, "cost": 3},
	],
	"recycling": [
		{"good": "alloys", "quantity": 1, "inputs": {"scrap": 1}, "cost": 4},
	],
}


static func choose(port: int, stock: Dictionary, targets: Dictionary, cash: int, deposits: Array,
		bids: Dictionary, asks: Dictionary, shortage: Dictionary) -> Dictionary:
	var specialty := str(Economy.profile(port, -1, 1, 0, false).get("specialty", ""))
	if not RECIPES.has(specialty):
		return _idle("Нет производства")
	var choice := _idle("Запасов достаточно")
	var best_score := 0
	var blocked_priority := -1
	for recipe: Dictionary in RECIPES[specialty]:
		var good: String = recipe.good
		var owned := int(stock.get(good, 0))
		var goal := clampi(int(targets.get(good, 0)), 0, Economy.MAX_STOCK)
		# The system's unmet demand already includes the local deficit. Unsold
		# surplus may serve remote buyers before another shift is justified.
		var local := maxi(0, goal - owned)
		# An explicit zero also covers arrivals already bound for this port.
		var demand := int(shortage.get(good, local)) - maxi(0, owned - goal)
		if demand <= 0:
			continue
		var room := mini(Economy.MAX_STOCK, goal + EXPORT_LOTS * int(recipe.quantity)) - owned
		var plan := _quote(recipe, room, demand, stock, targets, cash, deposits, bids, asks)
		var priority := mini(local, 32) + mini(demand, 32)
		if plan.quantity == 0:
			if best_score == 0 and priority > blocked_priority:
				choice = plan
				blocked_priority = priority
			continue
		# Prefer profitable shifts that address larger unmet needs. Limit the
		# weight of demand so one large distant order cannot drown local needs.
		var score := int(plan.margin) * (32 + priority)
		if score > best_score:
			best_score = score
			choice = plan
	choice.erase("margin")
	return choice


static func _quote(recipe: Dictionary, room: int, demand: int, stock: Dictionary, targets: Dictionary, cash: int,
		deposits: Array, bids: Dictionary, asks: Dictionary) -> Dictionary:
	var good: String = recipe.good
	var name := Economy.good_name(good)
	var quantity: int = recipe.quantity
	var site := -1
	if room <= 0:
		return _idle("%s · запас на складе достаточен" % name)
	if recipe.get("extract", false):
		var largest := DEPOSIT_RESERVE
		for source: Dictionary in deposits:
			var id := int(source.get("site", -1))
			var left := int(source.get("remaining", 0))
			if id < 0 or source.get("good") != good or left <= DEPOSIT_RESERVE:
				continue
			if left > largest or (left == largest and id < site):
				largest = left
				site = id
		if site < 0:
			return _idle("%s · нет доступных залежей" % name)
		quantity = mini(quantity, mini(largest - DEPOSIT_RESERVE, mini(room, demand)))
	elif quantity > room:
		return _idle("%s · не хватает места на партию" % name)
	elif quantity > demand:
		return _idle("%s · спрос меньше партии" % name)
	var cost: int = recipe.cost
	if cash < cost:
		return _idle("%s · на смену нужно %d кр." % [name, cost])
	var margin := int(bids.get(good, 0)) * quantity - cost
	if int(bids.get(good, 0)) <= 0:
		return _idle("%s · нет цены сбыта" % name)
	for input: String in recipe.inputs:
		var units := int(recipe.inputs[input])
		var held := int(stock.get(input, 0))
		if held < units:
			return _idle("%s · не хватает «%s» ×%d" % [name, Economy.good_name(input), units - held])
		# Surplus can be sold at the bid. Using reserve stock would require
		# buying it back at the ask. Value each portion of the lot separately.
		var surplus := clampi(held - int(targets.get(input, 0)), 0, units)
		var bid := int(bids.get(input, 0))
		var ask := int(asks.get(input, 0))
		if (surplus > 0 and bid <= 0) or (surplus < units and ask <= 0):
			return _idle("Нет цены сырья «%s»" % Economy.good_name(input))
		margin -= surplus * bid + (units - surplus) * maxi(ask, bid)
	if margin <= 0:
		return _idle("%s · смена не окупается" % name)
	var action := "Добыча" if site >= 0 else "Производство"
	return {"site": site, "good": good, "quantity": quantity, "inputs": recipe.inputs.duplicate(),
		"cost": cost, "margin": margin, "reason": "%s · %s ×%d" % [action, name, quantity]}


static func _idle(reason: String) -> Dictionary:
	return {"site": -1, "good": "", "quantity": 0, "inputs": {}, "cost": 0, "reason": reason}

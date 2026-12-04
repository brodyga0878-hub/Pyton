extends SceneTree

const Strategy := preload("res://scripts/faction_strategy.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
var checks := 0
var failures: Array[String] = []

class Market extends RefCounted:
	var counts := {0: {"ore": 100, "circuits": 100}, 10: {"ore": 100, "circuits": 100}}
	var refuse_ore := false
	func stock(port: int, good: String) -> int:
		return int(counts.get(port, {}).get(good, 0))
	func trade_value(_port: int, good: String, _side: String, units: int) -> int:
		return units * (7 if good == "ore" else 11)
	func change_stock(port: int, good: String, amount: int) -> bool:
		if (refuse_ore and good == "ore" and amount < 0) or stock(port, good) + amount < 0:
			return false
		counts[port][good] = stock(port, good) + amount
		return true

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
	return ok

func _run() -> void:
	_actual_market()
	_restart_and_rejection()
	_blocked_and_large_clock()
	for failure: String in failures:
		printerr(failure)
	print("Offline faction strategy: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func _actual_market() -> void:
	var strategy := Strategy.new()
	var candidates := Catalog.strategy_colonies()
	expect(strategy.configure(candidates, 0.0, 139), "Configure only the three isolated original settlement candidates")
	expect(strategy.status(0.0).rows.size() == 2 and strategy.next_event_time() >= 480.0
		and strategy.next_event_time() <= 720.0, "Two named offline factions begin with visible bounded budgets and delayed decisions")
	for candidate: Dictionary in candidates:
		expect(strategy.owner(candidate.system) == -1 and not strategy.is_public(candidate.system), "No candidate is owned or public before scouting")
	var m := Economy.new()
	var stock := {"ore": m.stock(0, "ore") + m.stock(10, "ore"), "circuits": m.stock(0, "circuits") + m.stock(10, "circuits")}
	var completed: Array[int] = []
	var commission := func(system: int, port: int, faction: int, at: float) -> bool:
		expect(strategy.is_public(system) and strategy.owner(system) == -1 and faction in [0, 1]
			and Catalog.system_of_site(port) == system and at >= 480.0, "Commission callback receives a paid, scouted candidate before ownership is published")
		completed.append(system)
		return true
	var sent := {"ore": 0, "circuits": 0}
	var kinds: Array[String] = []
	for _tick in range(500):
		var due := strategy.next_event_time()
		if not is_finite(due):
			break
		var events := strategy.advance(m, due, commission)
		for event: Dictionary in events:
			if event.kind not in kinds:
				kinds.append(event.kind)
			if event.kind == "shipment_departed":
				var count := 0
				for good: String in event.goods:
					sent[good] += int(event.goods[good])
					count += int(event.goods[good])
				expect(count <= Strategy.SHIPMENT_CAPACITY and event.cost > event.freight_fee
					and event.arrival_at > event.at, "Each actual shipment has finite purchased cargo and a future arrival")
		var cold := Strategy.new()
		expect(cold.restore(JSON.parse_string(JSON.stringify(strategy.snapshot())), candidates, due)
			and cold.snapshot() == strategy.snapshot(), "Every scheduled milestone round-trips through JSON without numeric-type drift")
		expect(stock.ore - m.stock(0, "ore") - m.stock(10, "ore") == sent.ore
			and stock.circuits - m.stock(0, "circuits") - m.stock(10, "circuits") == sent.circuits,
			"All dispatched materials come from actual source-port inventories")
	expect(completed.size() == 3 and completed[0] == candidates[0].system and not is_finite(strategy.next_event_time()),
		"Both factions autonomously finish the finite expansion region, preferring nearby inexpensive first construction")
	expect(kinds.has("scout_started") and kinds.has("scouted") and kinds.has("shipment_delivered") and kinds.has("commissioned"),
		"The real model traverses scouting, paid logistics and commissioning without scenario actions")
	for candidate: Dictionary in candidates:
		expect(strategy.owner(candidate.system) in [0, 1] and strategy.is_public(candidate.system), "Ownership appears only after completed material delivery and callback success")
	for row: Dictionary in strategy.status(20000.0).rows:
		expect(row.credits >= 0 and row.credits <= Strategy.CREDIT_CAP and row.completed_systems.size() > 0,
			"Both named factions retain bounded credited accounts and at least one completed station")

func _restart_and_rejection() -> void:
	var candidates := Catalog.strategy_colonies()
	var a := Strategy.new()
	a.configure(candidates, 123.137, 139)
	var m := Market.new()
	for _tick in range(12):
		var due := a.next_event_time()
		a.advance(m, due, func(_s: int, _p: int, _f: int, _t: float) -> bool: return true)
		if a.snapshot().projects.any(func(p: Dictionary) -> bool: return p.stage == "transit"):
			break
	var saved := a.snapshot()
	var b := Strategy.new()
	expect(b.restore(JSON.parse_string(JSON.stringify(saved)), candidates, float(saved.clock)), "Mid-flight manifests restore at a fractional game epoch")
	var clone := Market.new()
	clone.counts = m.counts.duplicate(true)
	for _tick in range(150):
		var due := a.next_event_time()
		if not is_finite(due):
			break
		var events_a := a.advance(m, due, func(_s: int, _p: int, _f: int, _t: float) -> bool: return true)
		var events_b := b.advance(clone, due, func(_s: int, _p: int, _f: int, _t: float) -> bool: return true)
		expect(events_a == events_b and a.snapshot() == b.snapshot() and m.counts == clone.counts,
			"Restarted strategy preserves exact choices, dates, paid shipments and market changes")
	var pristine := b.snapshot()
	for key: String in ["seed", "version", "clock", "configuration"]:
		var bad := pristine.duplicate(true)
		bad[key] = "bad" if key != "version" else 999
		expect(not b.restore(bad, candidates, float(pristine.clock)) and b.snapshot() == pristine, "Reject malformed strategy metadata atomically: " + key)
	var bad := pristine.duplicate(true)
	bad.factions[0].credits += 1
	expect(not b.restore(bad, candidates, float(pristine.clock)), "A forged treasury must agree with accepted income and the paid project ledger")
	bad = pristine.duplicate(true)
	bad.projects[0].shipments[0].goods.ore = 9
	expect(not b.restore(bad, candidates, float(pristine.clock)), "A forged cargo manifest cannot exceed the physical shipment capacity")
	var forbidden := candidates.duplicate(true)
	forbidden[0].system = Catalog.HEATHER_SYSTEM
	expect(not Strategy.new().configure(forbidden, 0.0), "Player frontier construction is excluded from autonomous candidate configuration")
	forbidden = candidates.duplicate(true)
	forbidden.append(candidates[0])
	expect(not Strategy.new().configure(forbidden, 0.0), "Duplicate settlement addresses cannot be commissioned twice")
	forbidden = candidates.duplicate(true)
	forbidden[0].materials.ore = 100
	expect(not Strategy.new().configure(forbidden, 0.0), "Candidate material and state sizes are bounded before activation")

func _blocked_and_large_clock() -> void:
	var candidates := Catalog.strategy_colonies()
	var a := Strategy.new()
	a.configure(candidates, 0.0)
	var empty := Market.new()
	empty.counts = {0: {"ore": 0, "circuits": 0}, 10: {"ore": 0, "circuits": 0}}
	var events := a.advance(empty, Strategy.MAX_EPOCH, func(_s: int, _p: int, _f: int, _t: float) -> bool: return true)
	expect(events.size() <= Strategy.MAX_EVENTS_PER_ADVANCE and a.status(Strategy.MAX_EPOCH).rows[0].credits == Strategy.CREDIT_CAP,
		"A huge game-clock advance uses bounded work and caps recurring income")
	for candidate: Dictionary in candidates:
		expect(a.owner(candidate.system) == -1, "Missing source resources cannot create an operational station")
	var cold := Strategy.new()
	expect(cold.restore(JSON.parse_string(JSON.stringify(a.snapshot())), candidates, Strategy.MAX_EPOCH), "End-of-calendar waiting state remains a valid save")
	var rollback := Market.new()
	rollback.refuse_ore = true
	var original := rollback.counts.duplicate(true)
	var blocked := Strategy.new()
	# Moriksa's first8-unit load contains both keys; another independent
	# candidate can legitimately fill a load with circuits before trying ore.
	blocked.configure([candidates[0]], 0.0)
	blocked.advance(rollback, 1000.0, func(_s: int, _p: int, _f: int, _t: float) -> bool: return false)
	expect(rollback.counts == original and blocked.snapshot().factions[0].spent == Strategy.SCOUT_COST,
		"A partial source-market withdrawal rolls back before either credits or a shipment is committed")
	var waiting := Strategy.new()
	waiting.configure(candidates, 0.0)
	var market := Market.new()
	for _tick in range(150):
		var due := waiting.next_event_time()
		if due > 15000.0:
			break
		waiting.advance(market, due, func(_s: int, _p: int, _f: int, _t: float) -> bool: return false)
	var consumed := market.counts.duplicate(true)
	var previous_spent: int = waiting.snapshot().factions[0].spent
	waiting.advance(market, 20000.0, func(_s: int, _p: int, _f: int, _t: float) -> bool: return false)
	expect(market.counts == consumed and waiting.snapshot().factions[0].spent == previous_spent
		and waiting.owner(candidates[0].system) == -1, "A declined Flight commissioning callback cannot repeatedly charge, consume cargo or grant ownership")
	var late := Strategy.new()
	var fresh := Strategy.new()
	fresh.configure(candidates, 0.0)
	expect(late.restore(JSON.parse_string(JSON.stringify(fresh.snapshot())), candidates, 10000.0)
		and late.next_event_time() <= 10000.0, "An overdue saved decision is accepted without dropping its pending deterministic work")

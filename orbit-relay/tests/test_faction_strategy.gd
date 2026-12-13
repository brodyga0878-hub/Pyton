extends SceneTree

const Strategy := preload("res://scripts/faction_strategy.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Economy := preload("res://scripts/port_economy.gd")
var checks := 0
var failures: Array[String] = []

class Market extends RefCounted:
	var counts := {
		0: {"ore": 100, "circuits": 100, "machinery": 100, "robotics": 100, "computers": 100},
		10: {"ore": 100, "circuits": 100, "machinery": 100, "robotics": 100, "computers": 100}}
	var extra_per_unit := {}
	var refuse_ore := false
	func stock(port: int, good: String) -> int:
		return int(counts.get(port, {}).get(good, 0))
	func trade_value(port: int, good: String, _side: String, units: int) -> int:
		return units * ((7 if good == "ore" else 11) + int(extra_per_unit.get(port, 0)))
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
	_reserve_purchasing()
	_portfolio_choice()
	for failure: String in failures:
		printerr(failure)
	print("Offline faction strategy: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func _actual_market() -> void:
	var strategy := Strategy.new()
	var candidates := Catalog.strategy_colonies()
	expect(strategy.configure(candidates, 0.0, 139), "Configure both waves of independent settlement projects")
	expect(strategy.status(0.0).rows.size() == 2 and strategy.next_event_time() >= 480.0
		and strategy.next_event_time() <= 720.0, "Two named offline factions begin with visible bounded budgets and delayed decisions")
	for candidate: Dictionary in candidates:
		expect(strategy.owner(candidate.system) == -1 and not strategy.is_public(candidate.system), "No candidate is owned or public before scouting")
	var m := Economy.new()
	var stock := {}
	for depot in [0, 1, 3, 10, 11]:
		stock[depot] = {}
		for candidate: Dictionary in candidates:
			for good: String in candidate.materials:
				stock[depot][good] = m.stock(depot, good)
	var completed: Array[int] = []
	var commission := func(system: int, port: int, faction: int, at: float) -> bool:
		expect(strategy.is_public(system) and strategy.owner(system) == -1 and faction in [0, 1]
			and Catalog.system_of_site(port) == system and at >= 480.0, "Commission callback receives a paid, scouted candidate before ownership is published")
		completed.append(system)
		return true
	var kinds: Array[String] = []
	for _tick in range(500):
		var due := strategy.next_event_time()
		if not is_finite(due):
			break
		var events := strategy.advance(m, due, commission)
		for event: Dictionary in events:
			if event.kind not in kinds:
				kinds.append(event.kind)
			if event.kind == "scout_started" and event.system in [5, 9]:
				expect(completed.has(7) and completed.has(8) and completed.has(10),
					"Both second-wave scouts wait for all original colonies to open")
			if event.kind == "shipment_departed":
				var count := 0
				for good: String in event.goods:
					stock[event.source_port][good] -= int(event.goods[good])
					count += int(event.goods[good])
				expect(count <= Strategy.SHIPMENT_CAPACITY and event.cost > event.freight_fee
					and event.arrival_at > event.at, "Each actual shipment has finite purchased cargo and a future arrival")
		var cold := Strategy.new()
		expect(cold.restore(JSON.parse_string(JSON.stringify(strategy.snapshot())), candidates, due)
			and cold.snapshot() == strategy.snapshot(), "Every scheduled milestone round-trips through JSON without numeric-type drift")
		var balanced := true
		for depot: int in stock:
			for good: String in stock[depot]:
				balanced = balanced and stock[depot][good] == m.stock(depot, good)
		expect(balanced, "All five suppliers match the dispatched quantities of every construction input at %s" % due)
	expect(completed.size() == 5 and completed[0] == candidates[0].system and not is_finite(strategy.next_event_time()),
		"Both factions autonomously finish the finite expansion region, preferring nearby inexpensive first construction")
	expect(kinds.has("scout_started") and kinds.has("scouted") and kinds.has("shipment_delivered") and kinds.has("commissioned"),
		"The real model traverses scouting, paid logistics and commissioning without scenario actions")
	for candidate: Dictionary in candidates:
		expect(strategy.owner(candidate.system) in [0, 1] and strategy.is_public(candidate.system), "Ownership appears only after completed material delivery and callback success")
	for row: Dictionary in strategy.status(20000.0).rows:
		expect(row.credits >= 0 and row.credits <= Strategy.CREDIT_CAP and row.completed_systems.size() > 0,
			"Both named factions retain bounded credited accounts and at least one completed station")


func _reserve_purchasing() -> void:
	var candidates := [Catalog.strategy_colonies()[0]]
	var strategy := Strategy.new()
	strategy.configure(candidates, 0.0)
	var m := Market.new()
	m.counts = {0: {"circuits": 0, "ore": 0}, 1: {"circuits": 12, "ore": 8},
		3: {"circuits": 6, "ore": 6}, 10: {"circuits": 12, "ore": 8}}
	var commission := func(_s: int, _p: int, _f: int, _t: float) -> bool: return true
	strategy.advance(m, 678.0, commission)
	var status: Dictionary = strategy.status(678.0).rows[0]
	if not expect(status.stage == "transit" and status.source_port == 1 and status.home_port == 0
			and status.shipment.reserve and status.reserve_trips == 1 and status.shipment.cost == 110
			and status.shipment.freight_fee == 30 and status.reserve_spent == 110 and status.next_at == 828.0,
			"Identical eight-unit loads favour the cheaper domestic reserve, with a real freight surcharge and longer journey"):
		return
	expect(m.counts[1] == {"circuits": 6, "ore": 6} and m.counts[10].circuits == 12
		and status.credits == Strategy.INITIAL_CREDITS + 2 * Strategy.INCOME_CREDITS - Strategy.SCOUT_COST - 110,
		"One reserve purchase debits exactly one budget and leaves the six-unit local buffer intact")
	var saved := strategy.snapshot()
	var restored := Strategy.new()
	expect(restored.restore(JSON.parse_string(JSON.stringify(saved)), candidates, 678.0)
		and restored.status(678.0).rows[0] == status, "Reload keeps the actual supplier, costs and next delivery")
	for field in ["source_port", "freight_fee", "due_at", "version"]:
		var bad := saved.duplicate(true)
		match field:
			"source_port": bad.projects[0].shipments[0].source_port = Catalog.GROUND_PAD
			"freight_fee":
				bad.projects[0].shipments[0].freight_fee = 20
				bad.factions[0].spent -= 10
				bad.factions[0].credits += 10
			"due_at":
				bad.projects[0].shipments[0].due_at -= 30
				bad.factions[0].next_at -= 30
			"version": bad.version = 1
		expect(not restored.restore(bad, candidates, 678.0) and restored.snapshot() == saved,
			"Forged backup transport rejected atomically: " + field)
	m.counts[10].ore = 6
	var waiting := restored.advance(m, 828.0, commission)
	expect(waiting.size() == 2 and waiting[0].kind == "shipment_delivered"
		and waiting[1].reason == "materials" and restored.status(828.0).rows[0].credits == status.credits,
		"No reserve supplier sells its protected stock, and waiting incurs no charge")
	m.counts[10].ore = 16
	restored.advance(m, 918.0, commission)
	var partner: Dictionary = restored.status(918.0).rows[0]
	if not expect(partner.stage == "transit" and partner.source_port == 10 and partner.shipment.freight_fee == 40
			and partner.next_at == 1098.0 and partner.reserve_trips == 2 and m.counts[10].ore == 8,
			"A partner resupply wakes construction at the scheduled retry with a longer paid haul"):
		return
	restored.advance(m, 1278.0, commission)
	expect(restored.owner(candidates[0].system) == 0 and m.counts[10].ore == 6
		and restored.status(1278.0).rows[0].reserve_spent == 260,
		"Commission after the final partial load preserves sponsorship and bounded paid reserve history")
	var other := Strategy.new()
	other.configure(candidates, 0.0)
	m.counts[1] = {"circuits": 12, "ore": 8}
	m.counts[10] = {"circuits": 12, "ore": 8}
	m.extra_per_unit[1] = 3
	other.advance(m, 678.0, commission)
	expect(other.status(678.0).rows[0].source_port == 10 and m.counts[1].ore == 8,
		"Market prices can outweigh a partner's higher transport fee")
	var legacy := Strategy.new()
	legacy.configure(candidates, 0.0)
	m = Market.new()
	legacy.advance(m, 678.0, commission)
	var old := legacy.snapshot()
	old.version = 1
	expect(restored.restore(old, candidates, 678.0) and restored.status(678.0).rows[0].shipment.reserve == false
		and restored.snapshot().projects == old.projects, "Version 1 home shipments upgrade without purchasing cargo twice")


func _portfolio_choice() -> void:
	var candidates := Catalog.strategy_colonies().slice(0, 2)
	var m := Market.new()
	var strategy := Strategy.new()
	var commission := func(_s: int, _p: int, _f: int, _t: float) -> bool: return true
	# Both sites draw from the same supplier. The closer one needs a missing good.
	candidates[0].materials = {"crystal": 16, "ore": 2}
	candidates[1].materials = {"circuits": 8, "ore": 10}
	m.counts[0].crystal = 16
	strategy.configure(candidates, 0.0)
	strategy.advance(m, 558.0, commission)
	var supplied: int = strategy.status(558.0).rows[0].goal_system
	m.counts[0].crystal = 0
	strategy.configure(candidates, 0.0)
	strategy.advance(m, 558.0, commission)
	expect(supplied == candidates[0].system and strategy.status(558.0).rows[0].goal_system == candidates[1].system,
		"With the same seed and travel distances a missing local input changes the first exploration decision")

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
	var truncated := pristine.duplicate(true)
	truncated.projects = truncated.projects.slice(0, 3)
	var earlier := Strategy.new()
	earlier.configure(candidates.slice(0, 3), 123.137, 139)
	truncated.configuration = earlier.snapshot().configuration
	expect(not b.restore(truncated, candidates, float(pristine.clock)) and b.snapshot() == pristine,
		"A truncated current ledger must never migrate as the previous three-project version")
	var premature := pristine.duplicate(true)
	premature.projects[3].claimed_at = premature.projects[0].completed_at
	expect(not b.restore(premature, candidates, float(pristine.clock)) and b.snapshot() == pristine,
		"Reject a second-wave claim before all original ports opened")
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

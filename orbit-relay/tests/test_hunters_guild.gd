extends "res://tests/test_ffe_story.gd"
## Arrivals are controlled. Convoys, contact IDs, weapons, warrants and ZIPs use game code.
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Guild := preload("res://scripts/hunters_guild.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Law := preload("res://scripts/law_network.gd")


func _run() -> void:
	_solar()
	_refusals()
	_delayed_claim()
	_promotion()
	for failure: String in failures:
		printerr(failure)
	print("Hunters guild: %d checks, %d failures." % [checks, failures.size()])
	quit(int(not failures.is_empty()))


func _solar() -> void:
	var sim := Flight.new()
	sim.start_solar_voyage()
	sim.credits = 50000
	var port := Traffic._anchor(sim)
	_dock(sim, port)
	_check(not sim.snapshot().has("guild") and not sim.guild.act(sim, "accept"), "No warrant without licence")
	if not _check(sim.guild.act(sim, "join") and not sim.guild.act(sim, "join")
			and not sim.guild.act(sim, "raid") and sim.guild.act(sim, "accept"), "First local warrant in Sol"):
		return
	var target := sim.roster.profile(sim.system_id, "raider", 0)
	var page := sim.guild.status(sim)
	_check(page.text.contains(target.registration) and page.text.contains(target.name)
		and page.reward == 250 and page.site == port and not sim.guild.act(sim, "claim"), "Named poster, no premature payout")
	var bad := sim.snapshot()
	bad.guild.order.pilot = "fake"
	_check(not Flight.new().restore(bad), "Reject swapped target")
	bad = sim.snapshot()
	bad.guild.order.proof = 0.0
	_check(not Flight.new().restore(bad), "Reject forged proof")
	_check(sim.guild.act(sim, "wait"), "Start calendar wait")
	sim.update(0.2, Vector2.ZERO, 0.0, false, false)
	_check(sim.orbit_time == 8.0, "Wait for scheduled flight")
	sim = _copy(sim, "accepted hunt")
	sim._launch()
	sim._advance_world_calendar(40.0 - sim.orbit_time)
	sim.position = sim.ambient_status().position + Vector3.BACK * 100.0
	if not _check(sim.ambient_status().hostile and sim.guild.act(sim, "locate")
			and sim.combat_lock_id() == sim.ambient_status().id, "Lock named target"):
		return
	for n in range(12):
		var contact := sim.ambient_status()
		if not contact.hostile:
			break
		sim.position = contact.position + 100.0 * Vector3.BACK
		sim.velocity = contact.velocity
		sim._set_orientation(Quaternion.IDENTITY)
		sim.fire_action()
		sim.update(0.65, Vector2.ZERO, 0.0, false, false)
	if not _check(sim.guild.status(sim).stage == "claim" and not sim.guild.act(sim, "claim")
			and sim.guild.victory(sim, sim.system_id, 0).is_empty(), "Laser kill confirmed exactly once"):
		return
	_dock(sim, port)
	sim = _copy(sim, "unpaid proof")
	bad = sim.snapshot()
	bad.career.bounty.last_convoys[str(sim.system_id)] = 2
	_check(not Flight.new().restore(bad), "Reject future convoy kill")
	var authority := sim.law_authority()
	_check(sim._law.record(authority, "piracy", sim.orbit_time) and not sim.guild.act(sim, "claim")
		and sim.guild.act(sim, "police"), "Wanted pilot referred to police")
	_check(sim.comms_action("pay") and not sim.guild.act(sim, "claim") and sim.comms_action("release"), "Payment and release are separate")
	var balance := sim.credits
	sim.credits = Law.MAX_CREDITS
	_check(not sim.guild.act(sim, "claim"), "Overfull account keeps proof")
	sim.credits = balance
	if not _check(sim.guild.act(sim, "claim") and sim.credits == balance + 250
			and sim.guild.rank_index() == 1 and not sim.guild.act(sim, "claim"), "First payout and promotion"):
		return
	sim = _copy(sim, "claimed contract")
	if not _check(not sim.guild.act(sim, "accept") and sim.guild.act(sim, "raid"), "No recycled local target, distant mission unlocked"):
		return
	var site := int(sim.guild.status(sim).site)
	var system := Catalog.system_of_site(site)
	_check(Havens.port_for(system) == site and sim.guild.act(sim, "locate") and sim.system_known(system), "Chart route to pirate base")
	_dock(sim, site)
	sim._launch()
	sim.position = sim.target_position(site) + Vector3.BACK * 200.0
	_hit(sim)
	if not _check(sim.guild.status(sim).stage == "claim", "Pirate ambush proof"):
		return
	_dock(sim, site)
	_check(not sim.guild.act(sim, "claim") and sim.guild.act(sim, "locate"), "No police office at pirate base, route home")
	_dock(sim, port)
	balance = sim.credits
	_check(sim.guild.act(sim, "claim") and sim.credits == balance + 825 and sim.guild.earnings() == 1075
		and sim.guild.raids == 1 and sim.guild.claims == 2, "Raid bonus paid once")
	sim = _copy(sim, "interstellar bounty")
	_check(sim.guild.earnings() == 1075 and not sim.guild.act(sim, "claim"), "Paid raid remains closed")


func _hit(sim: Flight) -> void:
	var contact := sim.ambient_status()
	if not _check(contact.hostile, "Actual combat contact"):
		return
	var result := sim.ambient.missile_hit(sim, contact.id, 200.0)
	sim._apply_ambient_result(result)
	var balance := sim.credits
	var points := int(sim.career.status().combat_points)
	sim._apply_ambient_result(result)
	_check(sim.credits == balance and sim.career.status().combat_points == points, "Duplicate hit ignored")


func _refusals() -> void:
	var sim := Flight.new()
	_dock(sim, 0)
	_check(sim.guild.act(sim, "join") and sim.guild.act(sim, "accept") and sim.guild.act(sim, "cancel")
		and sim.guild.cancelled == 1 and not sim.guild.act(sim, "cancel"), "Forfeit a warrant")
	if not _check(sim.guild.act(sim, "accept"), "Re-open warrant"):
		return
	sim._advance_world_calendar(sim.guild.deadline())
	_check(not sim.guild.hunting() and sim.guild.missed == 1 and not sim.guild.act(sim, "claim"), "Expiry at exact time")
	_check(sim.guild.act(sim, "accept"), "Fresh warrant")
	sim._launch()
	sim._advance_world_calendar(95.0)
	var cycle := Traffic._cycle(sim.system_id, sim.orbit_time)
	sim.ambient._take_hit(sim, 200.0, true)
	sim._apply_ambient_result({"event": "ambient_support_victory", "message": "Эскорт сбил рейдера."})
	_check(sim.status_event == "ambient_support_victory" and sim.status_message.contains("Эскорт") and sim.status_message.contains("Награды нет"), "Explain why the order is closed")
	_check(not sim.guild.hunting() and sim.guild.missed == 2 and sim.guild.claims == 0
		and sim.guild.victory(sim, sim.system_id, cycle).is_empty(), "Patrol kill cancels order without bounty")


func _delayed_claim() -> void:
	var sim := Flight.new()
	_dock(sim, 0)
	if not _check(sim.guild.act(sim, "join") and sim.guild.act(sim, "accept"), "Deferred payout"):
		return
	sim._launch()
	sim._advance_world_calendar(40.0)
	_hit(sim)
	for n in range(3):
		sim._advance_world_calendar(Traffic.PERIOD)
		_hit(sim)
	_dock(sim, 0)
	sim = _copy(sim, "proof survives other battles and the deadline")
	var bad := sim.snapshot()
	bad.guild.order.registration = "FA-000"
	_check(not Flight.new().restore(bad), "Reject altered registration on historical proof")
	var balance := sim.credits
	_check(sim.guild.act(sim, "claim") and sim.credits == balance + 250 and sim.guild.claims == 1, "Only commissioned kill pays")


func _promotion() -> void:
	var sim := Flight.new()
	_dock(sim, 0)
	sim.guild.act(sim, "join")
	sim._advance_world_calendar(40.0)
	var paid := 0
	for n in range(31):
		if not _check(sim.guild.act(sim, "accept"), "Accept warrant %d" % n):
			return
		var reward := int(Guild.FEES[sim.guild.rank_index()])
		sim._launch()
		_hit(sim)
		_dock(sim, 0)
		var balance := sim.credits
		paid += reward
		if not _check(sim.guild.act(sim, "claim") and sim.credits == balance + reward
				and sim.guild.earnings() == paid and sim.guild.claims == n + 1, "Pay grade after %d wins" % n):
			return
		if n + 1 in Guild.THRESHOLDS:
			_check(sim.guild.rank_index() == Guild.THRESHOLDS.find(n + 1), "Rank threshold %d" % (n + 1))
		sim._advance_world_calendar(Traffic.PERIOD)
	_check(sim.guild.rank_index() == 5 and sim.guild.status(sim).reward == 900, "Top tier")
	_dock(sim, 0)
	sim = _copy(sim, "maximum rank")
	_check(sim.guild.earnings() == paid and sim.guild.claims == 31, "All payouts retained")

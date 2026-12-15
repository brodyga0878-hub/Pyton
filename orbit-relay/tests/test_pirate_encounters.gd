extends SceneTree
## Start docked, then leave each haven through its real departure sequence.
## No relocation of the pilot or the raider after launch.
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Ambient := preload("res://scripts/civilian_traffic.gd")
const Havens := preload("res://scripts/pirate_ports.gd")
const Fixture := preload("res://tests/flight_fixture.gd")
const Session := preload("res://scripts/session_io.gd")
const RIEDQUAT := 949736
const CHECKPOINT := "user://pirate-encounter.json"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_expect(Havens.PORTS.size() == 6, "All six havens are registered")
	for system: int in Havens.PORTS:
		_cross_departure_lane(system)
	print("Pirate encounters: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _cross_departure_lane(system: int) -> void:
	var pilot := Flight.new()
	var port := Havens.port_for(system)
	var name := pilot.target_name(port)
	pilot.system_id = system
	pilot.cartography.mark_discovered(system, 0.0)
	pilot.target = port
	pilot._dock()
	if not _expect(pilot.mining.insert_cargo("medical", 5) and not pilot.ambient_status().hostile
			and Fixture.depart(pilot), name + " launches with a valuable cargo"):
		return
	pilot.change_throttle(0.10)
	_step(pilot, 4.0)
	_expect(pilot.position.distance_to(pilot.target_position(port)) <= Ambient.PORT_CLEARANCE
		and not pilot.ambient_status().hostile and pilot.ambient.contacts(pilot).is_empty()
		and not pilot.fire_status().ok and pilot.ship.hull == 100.0, name + " protects the dock and gate")
	_step(pilot, 2.4)
	var target := pilot.ambient_status()
	var pending := pilot.ambient.snapshot()
	var delay := float(pending.next_attack) - pilot.orbit_time
	if not _expect(target.danger and target.get("pirate", false) and target.cycle == 0
			and target.id == "ambient-raider-%d-0" % system and pending.engaged_system == system
			and delay > 6.0 and delay <= Ambient.PIRATE_WARNING and not pilot.time_status().allowed,
			name + " has an attack warning with time to flee or negotiate"):
		return
	var marks: Array = pilot.scanner_status(pilot.traffic_contacts()).contacts
	_expect(marks.any(func(row: Dictionary) -> bool: return row.id == target.id and row.attackable)
		and pilot.select_combat_contact(target.id), name + " has a visible, lockable target")
	if system == RIEDQUAT:
		_escape_at_speed(pilot)
		_check_critical_hull(pilot)
		_surrender(pilot)
	_step(pilot, delay - 0.1)
	_expect(pilot.ship.hull == 100.0 and pilot.combat_beams().is_empty(), name + " warning is respected")
	_step(pilot, 0.15)
	_expect(pilot.ship.hull == 94.0 and pilot.combat_beams().any(func(row: Dictionary) -> bool: return row.hostile)
		and not pilot.ambient.snapshot().has("escort_support"), name + " takes real damage without convoy support")
	_expect(pilot.mining.cargo_amount("medical") == 4 and pilot.piracy.loot.get(str(port), {}).get("medical") == 1
		and pilot.piracy.boarded.get(str(system), -1) == 0, name + " transfers one unit on the first hull breach")
	if system == RIEDQUAT:
		_check_battle(pilot, target.id)


func _escape_at_speed(pilot: Flight) -> void:
	var escaped := Flight.new()
	if not _expect(escaped.restore(pilot.snapshot()), "Reload the first warning before choosing to flee"):
		return
	escaped.change_throttle(1.0)
	_step(escaped, Ambient.PIRATE_WARNING + 0.2)
	_expect(escaped.ship.hull == 100.0 and not escaped.ambient_status().hostile
		and escaped.ambient.snapshot().engaged_system == -1, "Full throttle evades the ambush before the first shot")


func _check_critical_hull(pilot: Flight) -> void:
	var damaged := Flight.new()
	if not _expect(damaged.restore(pilot.snapshot()), "Reload the encounter with a critically damaged hull"):
		return
	damaged.ship.hull = 1.0
	_expect(damaged.ambient.in_danger(damaged) and damaged.combat_lock_contact().get("pirate", false),
		"A critical hull does not grant immunity or lose the scanner lock")
	_expect(damaged.mining.insert_cargo("ore", 2) and damaged.escape_status().can_eject,
		"The pilot has a mixed cargo and can still eject before the fatal volley")
	_step(damaged, float(damaged.ambient.snapshot().next_attack) - damaged.orbit_time + 0.05)
	_expect(damaged.ship.hull == 0.0 and damaged.escape_status().active and damaged.escape_status().can_signal
		and damaged.mining.ore_hold == 0 and damaged.piracy.loot.is_empty() and damaged.piracy.boarded.is_empty()
		and not damaged.ambient.in_danger(damaged) and damaged.ambient.contacts(damaged).is_empty()
		and damaged.combat_lock_id().is_empty(), "A lethal volley destroys all cargo and ejects the pilot without a second theft")
	var pod := Flight.new()
	_expect(Session.save_state(damaged.snapshot(), CHECKPOINT) == OK and pod.restore(Session.load_single_state(CHECKPOINT))
		and pod.ship.hull == 0.0 and pod.escape_status().active and pod.mining.ore_hold == 0
		and pod.request_rescue(), "The real capsule survives disk reload with a working distress signal")


func _surrender(pilot: Flight) -> void:
	var paid := Flight.new()
	if not _expect(paid.restore(pilot.snapshot()) and paid.pirate_demand().get("quantity") == 3,
			"An active demand survives cold loading"):
		return
	var offered := paid.pirate_demand()
	var result := paid.surrender_pirates(offered.id)
	paid.change_throttle(-1.0)
	_step(paid, Ambient.PIRATE_WARNING + 0.5)
	_expect(result.get("ok", false) and paid.ship.hull == 100.0 and paid.mining.cargo_amount("medical") == 2
		and paid.combat_lock_id().is_empty() and not paid.ambient_status().hostile and paid.pirate_truce(0)
		and not paid.pirate_truce(1), "The truce prevents the scheduled attack for only the paid shift")


func _check_battle(pilot: Flight, id: String) -> void:
	# Continue in the same lane. Drop thrust and return fire with the regular gun.
	var retained := pilot.mining.cargo_amount("medical")
	pilot.change_throttle(-1.0)
	_aim(pilot)
	if not _expect(pilot.fire_action() and pilot.ambient_status().hull == 76.0,
			"The normal ship weapon damages the pirate"):
		return
	var record := pilot.ambient.snapshot()
	var cold := Flight.new()
	if not _expect(Session.save_state(pilot.snapshot(), CHECKPOINT) == OK
			and cold.restore(Session.load_single_state(CHECKPOINT)) and cold.combat_lock_id() == id
			and cold.piracy.snapshot() == pilot.piracy.snapshot() and cold.mining.cargo_amount("medical") == retained
			and cold.ambient_status().hull == 76.0 and cold.ambient.snapshot() == record and cold.ship.hull == 94.0,
			"Disk round trip preserves the attack clock, both hulls, cycle and lock"):
		return
	_reject_corrupt_history(cold)
	var incoming := Flight.new()
	_step(pilot, Ambient.ATTACK_DELAY)
	_expect(not pilot.combat.projectile_status().is_empty() and incoming.restore(pilot.snapshot())
		and incoming.mining.cargo_amount("medical") == 4 and incoming.piracy.snapshot() == cold.piracy.snapshot()
		and incoming.combat.projectile_status() == pilot.combat.projectile_status(),
		"Second salvo and its moving projectile survive reload in a high-ID system")
	for frame in range(240):
		if not cold.ambient_status().hostile:
			break
		_aim(cold)
		if cold.fire_status().ok:
			cold.fire_action()
		_step(cold, Fixture.STEP)
	if not _expect(not cold.ambient_status().hostile and cold.combat_lock_id().is_empty()
			and cold.career.status().combat_points == 1 and cold.mining.cargo_amount("medical") == retained,
			"An unmodified starter ship can defeat the pirate and retain the remaining cargo"):
		return
	var won := Flight.new()
	if not _expect(Session.save_state(cold.snapshot(), CHECKPOINT) == OK
			and won.restore(Session.load_single_state(CHECKPOINT)) and not won.ambient_status().hostile
			and won.career.note_ambient_victory(RIEDQUAT, 0, 0, 500).is_empty()
			and won.career.status().combat_points == 1, "Reload cannot resurrect or reward the same pirate twice"):
		return
	var bad := won.snapshot()
	bad.career.bounty.last_pirates[str(RIEDQUAT)] = 1
	_expect(not Flight.new().restore(bad), "Career rejects a future pirate victory")
	# Probe the next patrol at the same port, independently of the pilot's flight.
	var later := Flight.new()
	later.system_id = RIEDQUAT
	later.cartography.mark_discovered(RIEDQUAT, 0.0)
	later.orbit_time = Ambient.PERIOD + 54.0
	later.docked = -1
	later.position = later.target_position(Havens.port_for(RIEDQUAT)) + 130.0 * Vector3.BACK
	_expect(later.ambient.restore(won.ambient.snapshot(), later.orbit_time)
		and later.ambient_status().id == "ambient-raider-%d-1" % RIEDQUAT
		and later.ambient_status().hull == 100.0 and later.ambient.missile_hit(later, id, 100.0).is_empty(),
		"A new shift has full health, no phantom escort damage and a new target ID")


func _reject_corrupt_history(pilot: Flight) -> void:
	var clean := pilot.ambient.snapshot()
	var epoch := pilot.orbit_time
	for code: String in ["foreign", "negative", "late", "escort", "phantom", "future"]:
		var raw := clean.duplicate(true)
		var entry: Dictionary = raw.raider_damage[str(RIEDQUAT)]
		match code:
			"foreign": raw.raider_damage[str(Catalog.SOLAR_SYSTEM)] = entry
			"negative": raw.engaged_cycle = -1
			"late": raw.next_attack = epoch + Ambient.PIRATE_WARNING + 1.0
			"escort": raw.escort_support = {"system": RIEDQUAT, "cycle": 0, "ready_at": epoch}
			"phantom": entry.defeated = epoch
			"future": entry.cycle = 1
		_expect(not pilot.ambient.restore(raw, epoch) and pilot.ambient.snapshot() == clean,
			"Reject forged %s encounter data atomically" % code)


func _aim(pilot: Flight) -> void:
	var facing := pilot.position.direction_to(pilot.ambient_status().position)
	pilot.yaw = atan2(-facing.x, -facing.z)
	pilot.pitch = asin(facing.y)


func _step(pilot: Flight, seconds: float) -> void:
	pilot.update(seconds, Vector2.ZERO, 0.0, false, false)


func _expect(value: bool, label: String) -> bool:
	_checks += 1
	if not value:
		printerr(label)
		_failures += 1
	return value

extends SceneTree
# Run with the extracted APK pack and isolated XDG directories. The two
# playthroughs below start independently from the untouched live ZIP.
const Flight := preload("res://scripts/flight_sim.gd")
const Traffic := preload("res://scripts/civilian_traffic.gd")
const Session := preload("res://scripts/session_io.gd")
const Import := preload("res://scripts/voyage_import.gd")
const EPOCH := 2.0 * Traffic.PERIOD + Traffic.RAID
const STEP := 1.0 / 60.0
var archive := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not DirAccess.dir_exists_absolute(args[0]):
		printerr("Supply -- /existing/output/directory")
		quit(2)
		return
	archive = args[0].path_join("Elite-0.161.0-Convoy.zip")
	quit(0 if _demo() else 1)


func _demo() -> bool:
	var original := Flight.new()
	original.start_solar_voyage()
	if not original.apply_dos_ship(38):
		return false
	original._advance_world_calendar(EPOCH)
	original.target = Traffic._anchor(original)
	var enemy := original.ambient_status()
	if not enemy.hostile or enemy.cycle != 2:
		return false
	# Frame all three ships, within laser range but outside the pirate's
	# threat radius. Merely watching must not draw fire from the trader.
	original.position = enemy.position + Vector3(-88, 271, 60)
	original.velocity = original.target_velocity(original.target)
	var sight := Vector3(2, -271, 21)
	original._set_orientation(Basis.looking_at(sight, Vector3.FORWARD).get_rotation_quaternion())
	if not original.select_combat_contact(enemy.id):
		return false
	var result := Session.new().export_report(original.snapshot(), archive)
	print("Live ZIP ", result.get("flight_state_source"))
	if not result.ok or result.flight_state_source != "live":
		return false
	var bystander := _replay(false)
	var defender := _replay(true)
	if bystander.is_empty() or defender.is_empty():
		return false
	return bystander.tactic == "loot" and defender.outfit.cargo == bystander.outfit.cargo + 4 \
		and defender.hull > bystander.hull


func _replay(intervene: bool) -> Dictionary:
	var pilot := Flight.new()
	if Import.load_report(archive, pilot.restore) != OK or pilot.docked >= 0 or pilot.landed \
			or pilot.system_id != Traffic.Catalog.SOLAR_SYSTEM or pilot.orbit_time != EPOCH:
		return {}
	var enemy := pilot.ambient_status()
	var contacts := pilot.ambient.contacts(pilot)
	print("Sol · ", pilot.target_name(pilot.target), " · ", pilot.ship.active_name(), " · ", enemy.name, " ", enemy.distance, " m")
	if contacts.size() != 3 or enemy.danger or pilot.combat_lock_id() != enemy.id or not pilot.fire_status().ok:
		return {}
	for contact: Dictionary in contacts:
		if pilot.forward().dot(pilot.position.direction_to(contact.position)) < cos(deg_to_rad(30.0)) \
				or not pilot.combat_line_clear(pilot.position, contact.position):
			return {}
	var shots := 0
	for frame in range(15 * 60):
		if intervene and frame % 30 == 0 and shots < 4 and pilot.fire_action():
			shots += 1
		pilot.update(STEP, Vector2.ZERO, 0.0, false, false)
	var trader := Traffic._by_role(pilot.ambient.contacts(pilot), "trader")
	if trader.is_empty() or not pilot.comms_action("report", trader.id):
		return {}
	print("Shots ", shots, " · ", trader.name, " · ", trader.tactic, " · ", trader.hull, "% · ", trader.outfit.cargo, " t")
	if not intervene:
		print(pilot.comms_status(trader.id).receipt)
	return trader

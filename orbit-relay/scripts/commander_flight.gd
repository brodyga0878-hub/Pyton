extends RefCounted
## Only the relative state of an unambiguously identified, non-rotating
## physical body can cross into the new voyage. Never follow saved pointers.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Dynamics := preload("res://scripts/orbital_dynamics.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Coast := Dynamics.DosCoast
const STRIDE := Coast.Kernel.OBJECT_BYTES
const BASE := 0x74
const LAST_SLOT := Coast.LAST_SLOT


static func _parent(code: int, row: int, word: int) -> int:
	if row <= 0 or row > LAST_SLOT or (word & 0x7fff) == 0:
		return -1
	for system: int in Catalog.DosFlight.Index.all_systems:
		if int(Catalog.DosFlight.Index.all_systems[system][0]) != code:
			continue
		var id := Catalog.dos_target(system, row)
		if id < 0 or Catalog.is_port(id):
			return -1
		var info := Catalog.site(id)
		if info.get("dos_index") == row and info.get("dos_gravity") == word and Orbit.body_gravity_parameter(id) > 0.0:
			return id
		return -1
	return -1


static func extract(raw: Dictionary, physics: PackedByteArray, start: int) -> void:
	if raw.get("phase") not in [0, 2] or physics.size() != BASE + (LAST_SLOT + 1) * STRIDE \
			or start < BASE or start > physics.size() - STRIDE or (start - BASE) % STRIDE != 0:
		return
	if start != BASE + physics[start + 0x86] * STRIDE or physics[start + 0x87] != 3 or physics[start + 0x57] != 0:
		return
	# F880 emits records in order, while F927 allocates from 114 down.
	# Require an orbital flag, slot echo, body control, matching hierarchy
	# and the full F880 gravity word. An occupied/nonstandard bank falls back.
	var slot := int(physics[start + 0x56])
	if slot <= 0 or slot > LAST_SLOT or (physics[slot] & 16) == 0:
		return
	var parent := BASE + slot * STRIDE
	if physics[parent + 0x86] != slot or physics[parent + 0x87] != 1:
		return
	var row := LAST_SLOT + 1 - slot
	var word := physics.decode_u32(parent + 0xa4)
	var id := _parent(int(raw.get("system_code", -1)), row, word)
	if id < 0:
		return
	var ancestor := int(Catalog.site(id).dos_parent)
	if physics[parent + 0x56] != Coast.slot_for(ancestor):
		return
	raw["flight"] = {"parent": row, "gravity": word, "words": Coast.pack_body(physics.slice(start, start + STRIDE))}


static func normalize(raw: Dictionary, record: Dictionary) -> bool:
	if not raw.has("flight"):
		return true
	var motion: Variant = raw.flight
	if record.get("phase") not in [0, 2] or not record.has("model_id") or not record.has("system_code") \
			or not motion is Dictionary or motion.size() != 3 or Coast.unpack_body(motion.get("words")).is_empty():
		return false
	for key: String in ["parent", "gravity"]:
		var value: Variant = motion.get(key)
		if typeof(value) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(value) or value < 1 or value > 0xffffffff or int(value) != value:
			return false
	var index := int(motion.parent)
	var gravity := int(motion.gravity)
	if _parent(int(record.system_code), index, gravity) < 0:
		return false
	record["flight"] = {"parent": index, "gravity": gravity, "words": motion.words}
	return true


static func _safe(sim: RefCounted, point: Vector3, speed: Vector3) -> bool:
	if not point.is_finite() or not speed.is_finite() or speed.length() > sim.MAX_SAVED_SPEED - 1.0 \
			or point.abs()[point.abs().max_axis_index()] > 10000000.0:
		return false
	# Keep one second of clearance, taking the relative velocity of each
	# potential obstacle into account. Include hazardous air and stellar heat.
	for id: int in Catalog.targets_for(sim.system_id):
		var radius := float(Catalog.site(id).radius)
		if Catalog.is_star(id):
			radius = maxf(Catalog.SCOOP_OUTER, Catalog.stellar_clearance(id))
		else:
			radius = maxf(radius * Dynamics.Terrain.MAX_RADIUS_FACTOR, radius + float(Atmosphere.profile(id).get("height", 0.0)))
		var clearance := radius + Dynamics.Terrain.CONTACT_CLEARANCE + speed.distance_to(sim.target_velocity(id))
		if point.distance_to(sim.target_position(id)) <= clearance:
			return false
	var flyby: int = sim._encounter_site(sim.system_id, sim.orbit_time, point, -1, -1)
	return not sim._blocked(point) and (flyby < 0 or not sim._inside_hull(point, flyby))


static func resume(sim: RefCounted, record: Dictionary) -> bool:
	if sim.docked >= 0 or sim.landed or not record.has("flight"):
		return false
	var checked := record.duplicate()
	if not normalize(record, checked):
		return false
	var motion: Dictionary = checked.flight
	var id := _parent(record.system_code, motion.parent, motion.gravity)
	if id < 0 or Catalog.system_of_site(id) != sim.system_id:
		return false
	var force := Dynamics.DosForce.new(motion.gravity, Orbit.body_gravity_parameter(id))
	var body := Coast.unpack_body(motion.words)
	var point: Vector3 = sim.target_position(id) + force.position_of(body)
	var speed: Vector3 = sim.target_velocity(id) + force.velocity_of(body)
	if not _safe(sim, point, speed):
		return false
	var coast := Coast.new()
	var anchor := {"site": id, "phase": 0.0, "carry": 0, "words": motion.words}
	if not coast.restore(anchor, Dynamics._sources_for(sim.system_id), point, speed, sim.orbit_time):
		return false
	# Apply only after all checks. Phase 2 never restarts a stale autopilot.
	sim.set_flight_assist(false)
	sim.local_gravity = true
	sim.dos_coast = coast
	sim.position = point
	sim.velocity = speed
	sim.target = id
	sim._refresh_flyby(false)
	return true

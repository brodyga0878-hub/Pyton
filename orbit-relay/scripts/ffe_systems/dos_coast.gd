extends RefCounted
## Distance compression makes direct comparison of all distances in the DOS
## register invalid. Build a branch of the physical hierarchy at ONE scale,
## then apply F606. The currently active FOR, unlike the map focus, is state.

const Force := preload("res://scripts/ffe_systems/dos_force.gd")
const Orbit := preload("res://scripts/orbit_ephemeris.gd")
const Kernel := Force.Kernel
# The source clock uses 2^32 ticks per day. Carry the exact residual in
# units of 1/86400 of a tick, so serializing it never rounds a future step.
const STEP := 1.0 / 16.0
const STEP_NUMERATOR := 1 << 28
const DAY_SECONDS := 86400
const LAST_SLOT := 0x72
const POLICY := "f606_f603_f1512_v1"

var site := -1
var position := Vector3.ZERO
var velocity := Vector3.ZERO
var _epoch := -1.0
var _checkpoint := PackedByteArray()
var _phase := 0.0
var _carry := 0


# Entries contain parent, mass exponent, F590 shift and orbital flag.
# A switch to a sibling first leaves the current FOR. The scan is descending
# and ties never replace an earlier candidate.
static func select(current: int, rotation: int, bank: Dictionary) -> int:
	if rotation != 0:
		return current
	var best := current
	var upper := 0
	var score := 0x32
	if current != 0:
		upper = int(bank[current][0])
		score = 32 + 4 * _weight(bank[current])
		if upper != 0 and 40 + _weight(bank[upper]) <= score:
			return upper
	var ids := bank.keys()
	ids.sort()
	for i in range(ids.size() - 1, -1, -1):
		var id := int(ids[i])
		var entry: Array = bank[id]
		if (int(entry[3]) & 16) == 0:
			continue
		var distance := _weight(entry)
		if int(entry[0]) == current:
			if 16 * distance < score:
				best = id
				score = 16 * distance
		elif int(entry[0]) == upper and 32 + 4 * distance < score:
			return upper
	return best


static func _weight(entry: Array) -> int:
	return int(entry[2]) - int(entry[1])


# F880 emits rows in ascending order, F927 takes free slots from 114
# downwards. F606 ties therefore prefer the lower original row number.
static func slot_for(row: int) -> int:
	return LAST_SLOT + 1 - row if row >= 1 and row <= LAST_SLOT else 0


func choose(sources: Array, centers: PackedVector3Array, point: Vector3, seed: int, gas_radii: float) -> int:
	if seed < 0 or sources[seed].native_force == null:
		return seed
	# Use the planet's scale for its satellites too. In compressed systems
	# far-away gas giants can otherwise beat the local planet even at its
	# surface. Include direct children/siblings on the near side of their
	# parent, plus the active branch and all of its ancestors.
	var root := seed
	while sources[root].depth > 1 and sources[root].parent >= 0:
		root = sources[root].parent
	if sources[root].native_force == null:
		root = seed
	var ratio: float = sources[root].native_force.scale / Force.METRES_PER_RAW
	var current := slot_for(sources[seed].dos_index)
	var bank := {}
	var indices := {}
	var ancestor := seed
	while ancestor >= 0:
		indices[slot_for(sources[ancestor].dos_index)] = ancestor
		ancestor = sources[ancestor].parent
	for i in range(sources.size()):
		var source: RefCounted = sources[i]
		var parent: int = source.parent
		var id := slot_for(source.dos_index)
		if source.native_force == null or id <= 0:
			continue
		if not indices.has(id) and parent >= 0:
			if parent != seed and parent != sources[seed].parent:
				continue
			var distance := point.distance_squared_to(centers[i])
			if distance > point.distance_squared_to(centers[parent]) or distance > centers[i].distance_squared_to(centers[parent]):
				continue
			if source.localized and distance >= source.radius * source.radius * gas_radii * gas_radii:
				continue
		var delta := centers[i] - point
		var raw := PackedInt64Array([roundi(delta.x * ratio), roundi(delta.y * ratio), roundi(delta.z * ratio)])
		var shift := maxi(0, Kernel._vec64_msb(raw) - 13)
		var parent_id := 0
		if parent >= 0 and sources[parent].native_force != null:
			parent_id = slot_for(sources[parent].dos_index)
		bank[id] = [parent_id, source.mass_exponent, shift, 16]
		indices[id] = i
		if source.site == site:
			current = id
	if not bank.has(current):
		return seed
	var upper := int(bank[current][0])
	if upper > 0 and not bank.has(upper):
		return seed
	var selected := select(current, 0, bank)
	return int(indices[selected]) if selected > 0 and bank.has(selected) else seed


# A low seven-bit truncation in F1512 happens ONCE per DOS step, never once
# per rendered frame. Partial updates re-evaluate from the last checkpoint,
# including its 16-bit fractional velocities. Discarding fractional ticks or
# using the render delta as the DOS step changes the coast at 60/120 Hz.
static func _integrate(body: PackedByteArray, force: Force, ticks: int) -> PackedByteArray:
	if ticks <= 0:
		return body
	var kick := Kernel.update(body, force.parent, ticks)
	if kick.is_empty():
		return PackedByteArray()
	var drift := Kernel.integrate(kick.body, [ticks, 0])
	return drift.get("body", PackedByteArray())


func _matches(point: Vector3, speed: Vector3, epoch: float) -> bool:
	return site >= 0 and absf(_epoch - epoch) < 0.000001 and point == position and velocity == speed


func advance(id: int, force: Force, point: Vector3, speed: Vector3, epoch: float, delta: float) -> bool:
	if force == null or not is_finite(delta) or delta <= 0.0 or delta > STEP + 0.000001:
		site = -1
		return false
	if id != site or not _matches(point, speed, epoch):
		# Transfer using the old world-space position and velocity. Restoring
		# the new center at the other end already includes ancestor motion.
		var center := Orbit.sample(id, epoch)
		_checkpoint = force.body_at(point - center.position, speed - center.velocity)
		_phase = 0.0
		_carry = 0
	site = -1
	if _checkpoint.is_empty():
		return false
	_phase += delta
	if _phase >= STEP - 1e-10:
		var exact := STEP_NUMERATOR + _carry
		var ticks := roundi(float(exact) / DAY_SECONDS)
		_carry = exact - ticks * DAY_SECONDS
		_checkpoint = _integrate(_checkpoint, force, ticks)
		if _checkpoint.is_empty():
			return false
		_phase = maxf(0.0, _phase - STEP)
	var body := _integrate(_checkpoint, force, roundi(_phase * Force.TICKS_PER_SECOND + float(_carry) / DAY_SECONDS))
	if body.is_empty():
		return false
	_epoch = epoch + delta
	var next := Orbit.sample(id, _epoch)
	position = next.position + force.position_of(body)
	velocity = next.velocity + force.velocity_of(body)
	if not position.is_finite() or not velocity.is_finite():
		return false
	site = id
	return true


func fork() -> RefCounted:
	# The kernel always writes to a duplicate. Forecast and live flight
	# can therefore share the old checkpoint without mutating one another.
	var copy: RefCounted = get_script().new()
	copy.site = site
	copy.position = position
	copy.velocity = velocity
	copy._epoch = _epoch
	copy._checkpoint = _checkpoint
	copy._phase = _phase
	copy._carry = _carry
	return copy


func snapshot(point: Vector3, speed: Vector3, epoch: float) -> Dictionary:
	if not _matches(point, speed, epoch):
		return {}
	return {"site": site, "phase": _phase, "carry": _carry, "words": pack_body(_checkpoint)}


static func pack_body(body: PackedByteArray) -> String:
	if body.size() != Kernel.OBJECT_BYTES:
		return ""
	var words := body.slice(0x3e, 0x56)
	words.append_array(body.slice(0x8c, 0x98))
	words.append_array(body.slice(0xec, 0xf2))
	return words.hex_encode()


static func unpack_body(encoded: Variant) -> PackedByteArray:
	if not encoded is String or encoded.length() != 84 or not encoded.is_valid_hex_number(false):
		return PackedByteArray()
	var words: PackedByteArray = encoded.hex_decode()
	if words.size() != 42 or words.hex_encode() != encoded:
		return PackedByteArray()
	var anchor := PackedByteArray()
	anchor.resize(Kernel.OBJECT_BYTES)
	anchor[0x56] = 1
	for i in range(24):
		anchor[0x3e + i] = words[i]
	for i in range(12):
		anchor[0x8c + i] = words[24 + i]
	for i in range(6):
		anchor[0xec + i] = words[36 + i]
	return anchor


func restore(state: Variant, sources: Array, point: Vector3, speed: Vector3, epoch: float) -> bool:
	if not state is Dictionary:
		return false
	if state.is_empty():
		return true
	if state.size() != 4 or not state.has("words"):
		return false
	for key: String in ["site", "phase", "carry"]:
		if typeof(state.get(key)) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(state[key]):
			return false
	if state.phase < 0.0 or state.phase >= STEP or floorf(state.carry) != state.carry or absf(state.carry) >= 0.5 * DAY_SECONDS:
		return false
	var force: Force
	for source: RefCounted in sources:
		if source.site == state.site:
			force = source.native_force
			break
	if force == null:
		return false
	var anchor := unpack_body(state.words)
	if anchor.is_empty():
		return false
	var body := _integrate(anchor, force, roundi(state.phase * Force.TICKS_PER_SECOND + float(state.carry) / DAY_SECONDS))
	if body.is_empty():
		return false
	var center := Orbit.sample(int(state.site), epoch)
	if point != center.position + force.position_of(body) or speed != center.velocity + force.velocity_of(body):
		return false
	site = int(state.site)
	position = point
	velocity = speed
	_epoch = epoch
	_checkpoint = anchor
	_phase = state.phase
	_carry = int(state.carry)
	return true

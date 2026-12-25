extends RefCounted
## F603 input/output adapter. Preserve orbital time and scale distance so
## gravitational parameters obey mu_scene = mu_source / length_scale^3.
const Kernel := preload("res://scripts/ffe_systems/source_gravity.gd")
const Numbers := preload("res://scripts/ffe_systems/ffe_math.gd")
const TICKS_PER_SECOND := 4294967296.0 / 86400.0
const METRES_PER_RAW := 16785.0 / 16777216.0
const VELOCITY_UNIT := 16785.0 / 172800.0
const SAMPLE_TICKS := 49710
var parent := PackedByteArray()
var scale := 0.0


func _init(word: int, scene_mu: float) -> void:
	if word <= 0 or Numbers.s16(word) <= 0 or scene_mu <= 0.0:
		return
	var raw_mu := Numbers.real(word) * 268435456.0 * TICKS_PER_SECOND * VELOCITY_UNIT
	var mu := raw_mu * METRES_PER_RAW * METRES_PER_RAW
	scale = pow(mu / scene_mu, 1.0 / 3.0)
	parent.resize(Kernel.OBJECT_BYTES)
	parent.encode_u32(0xa4, word)


func body_at(relative: Vector3, velocity := Vector3.ZERO) -> PackedByteArray:
	var body := PackedByteArray()
	if scale <= 0.0 or not relative.is_finite() or not velocity.is_finite():
		return body
	body.resize(Kernel.OBJECT_BYTES)
	body[0x56] = 1
	for i in range(3):
		var p := roundf(relative[i] * scale / METRES_PER_RAW)
		var v := roundf(velocity[i] * scale / VELOCITY_UNIT)
		if absf(p) >= 9223372036854775808.0 or absf(v) >= 2147483648.0:
			return PackedByteArray()
		body.encode_s64(0x3e + i * 8, int(p))
		body.encode_s32(0x8c + i * 4, int(v))
	return body


func position_of(body: PackedByteArray) -> Vector3:
	var p := Vector3.ZERO
	for i in range(3):
		p[i] = body.decode_s64(0x3e + i * 8) * METRES_PER_RAW / scale
	return p


func velocity_of(body: PackedByteArray) -> Vector3:
	var v := Vector3.ZERO
	for i in range(3):
		var q16 := body.decode_s32(0x8c + i * 4) * 65536 + body.decode_u16(0xec + i * 2)
		v[i] = q16 * VELOCITY_UNIT / (65536.0 * scale)
	return v


func acceleration(relative: Vector3, smooth_field := true) -> Vector3:
	var kick := Kernel.update(body_at(relative), parent, SAMPLE_TICKS)
	if kick.is_empty():
		return Vector3.ZERO
	# F603 reuses the squared-distance exponent for the cube. For an
	# oblique vector the truncated norm can cross bit 14 without a shift
	# of the largest component. Compensate only in scene units so the
	# same orbit does not gain a factor of two when the ship turns.
	if not kick.trace.get("velocity_written", false):
		return Vector3.ZERO
	if not smooth_field:
		return velocity_of(kick.body) * (TICKS_PER_SECOND / SAMPLE_TICKS)
	var exponent := Numbers.s16(int(kick.trace.distance_packed) >> 16)
	var scale_factor := pow(2.0, int(kick.trace.truncate_shift) - exponent - 1)
	return velocity_of(kick.body) * (TICKS_PER_SECOND / SAMPLE_TICKS * scale_factor)

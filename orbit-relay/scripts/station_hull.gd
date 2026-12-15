extends RefCounted
## Approximate solids matching the hub, arms and ring on the visible port models.

const Catalog := preload("res://scripts/sector_catalog.gd")
const DockAccess := preload("res://scripts/dock_access.gd")
const Ships := preload("res://scripts/ship_systems.gd")
enum Form { PODS, PANELS, RING, THARGOID }
const RING_PORTS := [3, 10]
const RIM_OUTER_RADIUS := 5.9
const MAX_HULL_REACH := 6.0
const LOBES := 8
const LOBE_ROOT := 6.4
const LOBE_TIP := 23.8
const INNER_TIP := 18.5
const NECK_ROOT := 2.0
const NECK_RIM := 8.0 + DockAccess.HATCH_AXIS_OFFSET
# Half sizes along the model's right, up and aft axes. The original six
# hand-built meshes in FlightView predate the parametric fleet profiles.
const BUILT_IN_EXTENTS := {
	"courier": Vector3(1.79, 0.61, 1.82),
	"surveyor": Vector3(1.33, 0.90, 2.04),
	"freighter": Vector3(2.71, 1.23, 3.40),
	"utility": Vector3(2.88, 1.01, 2.15),
	"interceptor": Vector3(2.00, 0.83, 2.10),
	"hauler": Vector3(2.48, 1.01, 3.40),
}


static func half_extents(hull: String, gear: float) -> Vector3:
	var size: Vector3
	if BUILT_IN_EXTENTS.has(hull):
		size = BUILT_IN_EXTENTS[hull]
	else:
		var profile: Dictionary = Ships.HULLS[hull]
		var body: Vector3 = profile.body
		var engine: Vector3 = profile.engines
		var pod: Vector2 = profile.pod
		size = Vector3(engine.x + pod.x, maxf(body.y + 0.16, absf(engine.y) + pod.y), maxf(body.z, engine.z + 0.20))
		match profile.get("form", ""):
			"fighter", "escort":
				size.x = maxf(size.x, minf(2.81, engine.x + 0.44))
				var fin := 0.81 if profile.form == "fighter" else 1.63
				size.y = maxf(size.y, engine.y + body.y * 1.06 * fin)
			"scout":
				size.z = maxf(size.z, body.z * 1.13 + 0.10)
			"tug":
				size.z = maxf(size.z, body.z * 0.77 + 0.32)
		if Ships.turret_mounts_for(hull) != 0:
			size.y = maxf(size.y, body.y + 0.30)
		if (Ships.gun_mounts_for(hull) & Ships.AFT_MOUNT) != 0:
			size.z = maxf(size.z, Ships.aft_muzzle_for(hull).z)
	if gear > 0.0:
		# The three feet extend down the nose axis. Match FlightView's stroke.
		var travel := lerpf(0.02, 1.0, smoothstep(0.0, 1.0, gear))
		var radius := lerpf(0.38, 1.32, travel) + 0.28
		size = size.max(Vector3(radius, radius, lerpf(0.75, 3.92, travel) + 0.065))
	return size


static func hatch_clearance(offset: Vector2, axes: Basis, size: Vector3) -> float:
	# A projected oriented box is convex. The furthest point from the
	# aperture centre is a corner. Include depth for yawed/pitched entries.
	var right := Vector2(axes.x.x, axes.x.y) * size.x
	var up := Vector2(axes.y.x, axes.y.y) * size.y
	var aft := Vector2(axes.z.x, axes.z.y) * size.z
	var maximum := 0.0
	for corner: Vector2 in [right + up + aft, right + up - aft, right - up + aft, right - up - aft]:
		maximum = maxf(maximum, maxf((offset + corner).length_squared(), (offset - corner).length_squared()))
	return DockAccess.HATCH_RADIUS - sqrt(maximum)


static func hatch_blocked(start: Vector3, end: Vector3, axes: Basis, size: Vector3, opened: bool) -> bool:
	# Coordinates relative to the moving hatch centre, +Z pointing outwards.
	# Never trap ships backing away or already past a shutter that just closed.
	if end.z > start.z or (not opened and start.z < 0.0):
		return false
	var depth := axes.transposed().z.abs().dot(size)
	if end.z > depth or start.z < -depth:
		return false
	# Clip this step to the interval in which the hull overlaps the hatch.
	var step := maxf(start.z - end.z, 0.000001)
	var a := Vector2(start.x, start.y)
	var b := Vector2(end.x, end.y)
	var first := a.lerp(b, clampf((start.z - depth) / step, 0.0, 1.0))
	var last := a.lerp(b, clampf((start.z + depth) / step, 0.0, 1.0))
	var nearest := Geometry2D.get_closest_point_to_segment(Vector2.ZERO, first, last)
	if nearest.length_squared() > RIM_OUTER_RADIUS * RIM_OUTER_RADIUS:
		# A transit entirely outside the outer ring must remain possible.
		var inward := axes.transposed() * Vector3(nearest.x, nearest.y, 0.0).normalized()
		if nearest.length() - inward.abs().dot(size) > RIM_OUTER_RADIUS:
			return false
	if not opened:
		return start.z > end.z
	var before := hatch_clearance(first, axes, size)
	var after := hatch_clearance(last, axes, size)
	# A pilot already grazing the rim can correct laterally towards the axis.
	if before < 0.0 and after > before and start.z - end.z < 0.0001 and first.length() <= DockAccess.HATCH_RADIUS:
		return false
	return minf(before, after) < 0.0


# The DOS station classes select existing campaign silhouettes. Keep the
# visible hull and solid regions on exactly the same variant.
static func form_for(port: int) -> Form:
	if Catalog.is_thargoid_port(port):
		return Form.THARGOID
	if Catalog.is_dos_site(port):
		match int(Catalog.site(port).get("dos_type", 0)):
			33: return Form.PANELS
			34: return Form.RING
	if port in RING_PORTS:
		return Form.RING
	return Form.PANELS if port == 0 else Form.PODS


static func contains(port: int, point: Vector3) -> bool:
	var radial := Vector2(point.x, point.y).length()
	if radial > 25.0 or point.z < -9.0 or point.z > NECK_RIM:
		return false
	if point.z > 2.65:
		if not Catalog.is_thargoid_port(port) or radial < 4.75 or radial > 7.3:
			return false
		var profile := neck_section(inverse_lerp(NECK_ROOT, NECK_RIM, point.z))
		var step := TAU / LOBES
		var local := Vector2(point.x, point.y).rotated(-step * roundf(atan2(point.y, point.x) / step))
		return local.distance_squared_to(Vector2(profile.x, profile.y)) <= (profile.z + 0.02) * (profile.z + 0.02)
	if point.z >= -8.55 and point.z <= 1.33 and radial < lerpf(9.2, 7.0, inverse_lerp(-8.55, 1.33, point.z)):
		return true
	if point.z > 1.3 and radial >= 4.4 and radial <= 7.0:
		return true
	var form := form_for(port)
	if form == Form.THARGOID:
		return _lobe_contains(point, false) or _lobe_contains(point, true)
	if form == Form.RING:
		if point.z > -2.1 or point.z < -7.1:
			return false
		if radial >= 15.1 and radial <= 20.65:
			return true
		return _arms(point, 8, PI * 0.125, 7.0, 18.0, 0.72, -3.8, 1.0)
	if form == Form.PANELS:
		if _arms(point, 4, PI * 0.5, 6.0, 20.0, 1.49, -4.0, 1.85):
			return true
		for arm in range(4):
			var panel := Vector2(point.x, point.y).rotated(-TAU * float(arm + 1) / 4.0)
			if panel.x > 11.0 and panel.x < 22.0 and absf(absf(panel.y) - 4.0) < 3.0 and absf(point.z + 4.3) < 0.66:
				return true
		return false
	if _arms(point, 3, PI * 0.16, 6.3, 18.7, 2.25, -6.0, 2.25):
		return true
	for arm in range(3):
		var pod := Vector2.from_angle(TAU * float(arm) / 3.0 + PI * 0.16) * 17.0
		if Vector2(point.x, point.y).distance_squared_to(pod) < 4.8 * 4.8 and absf(point.z + 4.0) < 4.55:
			return true
	return false


static func _arms(point: Vector3, count: int, base: float, start: float, end: float, width: float, z: float, depth: float) -> bool:
	if absf(point.z - z) > depth:
		return false
	for arm in range(count):
		var local := Vector2(point.x, point.y).rotated(-base - TAU * float(arm) / float(count))
		if local.x >= start and local.x <= end and absf(local.y) < width:
			return true
	return false


# The living station and its collision hull share two staggered whorls.
# Each section in a radial plane is (centre Y, centre Z, half width, half depth).
static func lobe_section(t: float, inner: bool) -> Vector4:
	var curve := maxf(sin(PI * t), 0.0)
	var swell := pow(curve, 0.62)
	var bend := sin(TAU * t)
	if inner:
		return Vector4(1.7 * t * t - curve, -5.8 + 1.65 * curve - bend,
			3.15 * swell, 1.72 * swell)
	return Vector4(1.14 * curve - 2.85 * t * t * t, -3.1 + 2.55 * curve - bend - 0.9 * t * t * t,
		(4.65 - 1.58 * t) * swell, 2.12 * swell)


static func _lobe_contains(point: Vector3, inner: bool) -> bool:
	var ray := Vector2(point.x, point.y)
	var step := TAU / LOBES
	var origin := step * 0.5 if inner else 0.0
	var local := ray.rotated(-origin - step * roundf((ray.angle() - origin) / step))
	var t := inverse_lerp(LOBE_ROOT, INNER_TIP if inner else LOBE_TIP, local.x)
	if t < -0.00001 or t > 1.00001:
		return false
	var profile := lobe_section(clampf(t, 0.0, 1.0), inner)
	var cross_section := Vector2(local.y - profile.x, point.z - profile.y)
	return (cross_section / Vector2(profile.z + 0.12, profile.w + 0.12)).length_squared() <= 1.0


# The eight hollow ribs run outside the 4.4 m docking aperture.
static func neck_section(t: float) -> Vector3:
	var bow := sin(PI * t)
	return Vector3(6.08 - t * 0.70 + 0.56 * bow, 0.92 * bow, 0.22 + 0.33 * (1.0 - bow))

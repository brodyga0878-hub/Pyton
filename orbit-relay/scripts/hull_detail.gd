extends RefCounted
## Static fittings on the player's pressure hull. Each tier is a single opaque
## surface. Vertex alpha selects emission, never transparency or extra lights.

const GASKET := Color("111d26")
const FRAME := Color("405564")
const EDGE := Color("b9cad0")
const ALLOY := Color("718a97")
const BRASS := Color("d69952")
const CABIN := Color("ffd99800")
const PORT := Color("ff514400")
const STARBOARD := Color("71fbc600")

static var _finish: ShaderMaterial
var _inlay := SurfaceTool.new()
var _trim := SurfaceTool.new()


# Map normalized rectangles to one planar face of FlightView's octagonal
# sections. X spans -1..1 across the flat, Y runs 0..1 along the hull.
class Face:
	var start: Vector3
	var end: Vector3
	var across: Vector3
	var width: Vector2
	var normal: Vector3

	func _init(frame: Transform3D, a: Vector3, b: Vector3, axis: Vector3, span: Vector2) -> void:
		start = frame * a
		end = frame * b
		across = frame.basis * axis
		width = span
		normal = (end - start).cross(across).normalized()

	func point(x: float, y: float, relief: float) -> Vector3:
		return start.lerp(end, y) + across * (lerpf(width.x, width.y, y) * x) + normal * relief

	func strip(tool: SurfaceTool, color: Color, x: float, y: float, w: float, h: float, depth: float) -> void:
		var a := point(x, y, depth)
		var b := point(x + w, y + h, depth)
		tool.set_color(color)
		tool.set_normal(normal)
		tool.add_vertex(a)
		tool.add_vertex(point(x + w, y, depth))
		tool.add_vertex(b)
		tool.add_vertex(a)
		tool.add_vertex(b)
		tool.add_vertex(point(x, y + h, depth))

	# Clipped corners, with a folded lip down to the mounting surface.
	func cover(tool: SurfaceTool, color: Color, x: float, y: float, w: float, h: float) -> void:
		var corners := PackedVector2Array([Vector2(0, 0.13), Vector2(0.13, 0), Vector2(0.87, 0),
			Vector2(1, 0.13), Vector2(1, 0.87), Vector2(0.87, 1), Vector2(0.13, 1), Vector2(0, 0.87)])
		var mid := point(x + w * 0.5, y + h * 0.5, 0.012)
		for i in corners.size():
			var a := point(x + corners[i - 1].x * w, y + corners[i - 1].y * h, 0.012)
			var b := point(x + corners[i].x * w, y + corners[i].y * h, 0.012)
			var c := mid.lerp(a, 1.09) - normal * 0.013
			var d := mid.lerp(b, 1.09) - normal * 0.013
			tool.set_color(color)
			tool.set_normal(normal)
			tool.add_vertex(mid)
			tool.add_vertex(a)
			tool.add_vertex(b)
			tool.set_color(EDGE if i == 2 else FRAME)
			tool.set_normal((d - a).cross(c - a).normalized())
			for vertex: Vector3 in [a, c, d, a, d, b]:
				tool.add_vertex(vertex)


static func build(ship: Node3D, profile: Dictionary, inlay: Node3D, trim: Node3D) -> void:
	var batch := new()
	batch._inlay.begin(Mesh.PRIMITIVE_TRIANGLES)
	batch._trim.begin(Mesh.PRIMITIVE_TRIANGLES)
	var model: String = profile.get("model", "courier")
	var frame: Node3D = ship.get_node("FleetAirframe") if model == "fleet" else ship
	for part: Node in frame.get_children():
		if not part.has_meta("shell_sections"):
			continue
		var rows: Array[Vector3] = part.get_meta("shell_sections")
		var paint: ShaderMaterial = part.material_override
		var tint: Variant = paint.get_shader_parameter("paint")
		# Survey and utility shells have nonuniform scale after construction.
		var pose: Transform3D = frame.transform * part.transform if frame != ship else part.transform
		if tint is Color:
			batch._shell(pose, rows, tint, model)
		else:
			batch._canopy(pose, rows)
	inlay.name = "HullInlay"
	trim.name = "HullTrim"
	attach(inlay, batch._inlay)
	attach(trim, batch._trim)


static func attach(parent: Node3D, tool: SurfaceTool) -> MeshInstance3D:
	if _finish == null:
		_finish = ShaderMaterial.new()
		_finish.shader = Shader.new()
		_finish.shader.code = """
shader_type spatial;
void fragment() {
	ALBEDO = COLOR.rgb;
	METALLIC = 0.43 * COLOR.a;
	ROUGHNESS = 0.47;
	EMISSION = COLOR.rgb * (0.055 + 0.88 * (1.0 - COLOR.a));
}
"""
	var mesh := MeshInstance3D.new()
	tool.index()
	mesh.mesh = tool.commit()
	mesh.material_override = _finish
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mesh)
	return mesh


static func _deck(frame: Transform3D, a: Vector3, b: Vector3) -> Face:
	return Face.new(frame, Vector3(0, a.z, a.x), Vector3(0, b.z, b.x),
		Vector3.RIGHT, Vector2(a.y, b.y) * 0.71)


static func _stern(frame: Transform3D, section: Vector3) -> Face:
	return Face.new(frame, Vector3(0, section.z * 0.64, section.x),
		Vector3(0, -section.z * 0.64, section.x), Vector3.RIGHT, Vector2.ONE * section.y * 0.71)


static func _wall(frame: Transform3D, a: Vector3, b: Vector3, side: float) -> Face:
	return Face.new(frame, Vector3(a.y * side, 0, a.x), Vector3(b.y * side, 0, b.x),
		Vector3.DOWN * side, Vector2(a.z, b.z) * 0.64)


func _canopy(frame: Transform3D, rows: Array[Vector3]) -> void:
	# Two canopy rails terminate at the aft edge. Keep the centre clear.
	for i in range(1, rows.size()):
		var roof := _deck(frame, rows[i - 1], rows[i])
		for x: float in [-0.97, 0.81]:
			roof.strip(_inlay, ALLOY, x, 0.0, 0.16, 1.0, 0.006)
			roof.strip(_trim, EDGE, x + 0.06, 0.03, 0.04, 0.94, 0.009)
	var end := _stern(frame, rows[-1])
	end.strip(_inlay, ALLOY, -0.98, 0.02, 1.96, 0.15, 0.006)
	for x: float in [-0.97, 0.77]:
		end.strip(_inlay, FRAME, x, 0.17, 0.20, 0.82, 0.006)
		end.strip(_trim, CABIN, x, 0.20, 0.20, 0.22, 0.009)


func _shell(frame: Transform3D, rows: Array[Vector3], paint: Color, model: String) -> void:
	var side := signf(frame.origin.x)
	var last := rows[-1]
	var rear := _stern(frame, last)
	var top := _deck(frame, rows[-2], last)
	if side == 0:
		# Skip the lower keel, the canopy surround and the survey antenna.
		if (model in ["courier", "survey"] and frame.origin.y != 0.0) or (model == "hauler" and frame.origin.y < 0):
			return
		var bay := _deck(frame, rows[-3], rows[-2])
		_dorsal(bay, top, paint)
		if model in ["fleet", "specialist", "interceptor"] or frame.origin.y > 0.0:
			_windows(rear)
		# Cargo stacks cover the sides of the lower freighter keel.
		if frame.origin.y >= 0.0:
			for s: float in [-1.0, 1.0]:
				_windows(_wall(frame, rows[1], rows[2], s))
		return

	var marker := PORT if side < 0 else STARBOARD
	if last.z <= 0.08:
		# Thin wing trailing edge, clear of the paired engine bells.
		var x := 0.39 if side < 0 else -0.92
		rear.strip(_inlay, GASKET, x - 0.06, 0.04, 0.65, 0.92, 0.003)
		rear.strip(_inlay, marker, x, 0.18, 0.53, 0.64, 0.005)
		top.strip(_trim, BRASS, x, 0.78, 0.53, 0.07, 0.005)
	elif (model in ["freighter", "utility"] and absf(frame.origin.x) < 1.8) or (model == "hauler" and frame.origin.y > 0):
		_container(rear, paint)
	else:
		_pod(top, paint, marker)
		var wall := _wall(frame, rows[1], rows[2], side)
		wall.cover(_inlay, paint.lerp(FRAME, 0.45), -0.78, 0.12, 1.56, 0.68)
		for i in 4:
			wall.strip(_trim, FRAME, -0.47, 0.51 + i * 0.055, 0.94, 0.028, 0.017)
		wall.strip(_trim, BRASS, -0.51, 0.24, 1.02, 0.06, 0.017)


func _dorsal(bay: Face, top: Face, paint: Color) -> void:
	bay.cover(_inlay, FRAME, -0.38, 0.12, 0.76, 0.79)
	for i in 6:
		bay.strip(_trim, ALLOY, -0.29, 0.22 + 0.103 * i, 0.58, 0.052, 0.016)
	for x: float in [-0.92, 0.46]:
		bay.cover(_inlay, paint.lerp(EDGE, 0.27), x, 0.10, 0.46, 0.82)
		bay.strip(_trim, BRASS, x + 0.06, 0.65, 0.34, 0.075, 0.016)
		top.cover(_inlay, ALLOY, x, 0.12, 0.46, 0.76)
		top.strip(_trim, GASKET, x + 0.04, 0.32, 0.38, 0.36, 0.016)
		top.strip(_trim, CABIN, x + 0.09, 0.40, 0.28, 0.20, 0.019)


func _windows(face: Face) -> void:
	face.cover(_inlay, FRAME, -0.88, 0.17, 1.76, 0.66)
	face.strip(_inlay, GASKET, -0.73, 0.32, 1.46, 0.36, 0.016)
	for i in 5:
		face.strip(_inlay, CABIN if i != 2 else ALLOY, -0.65 + 0.27 * i, 0.39, 0.22, 0.22, 0.019)
	face.strip(_trim, EDGE, -0.67, 0.22, 1.34, 0.06, 0.016)


func _pod(top: Face, paint: Color, marker: Color) -> void:
	top.cover(_inlay, paint.lerp(FRAME, 0.55), -0.89, 0.08, 1.78, 0.84)
	top.strip(_inlay, GASKET, -0.68, 0.16, 1.36, 0.66, 0.015)
	top.strip(_inlay, marker, -0.53, 0.23, 1.06, 0.19, 0.019)
	for i in 3:
		top.strip(_trim, ALLOY, -0.54, 0.49 + i * 0.10, 1.08, 0.065, 0.019)


func _container(rear: Face, paint: Color) -> void:
	for x: float in [-0.91, 0.05]:
		rear.cover(_inlay, paint.lerp(ALLOY, 0.24), x, 0.09, 0.86, 0.82)
		for i in 3:
			rear.strip(_trim, FRAME, x + 0.14, 0.23 + i * 0.15, 0.58, 0.075, 0.016)
		rear.strip(_trim, BRASS, x + 0.17, 0.71, 0.52, 0.09, 0.016)

extends RefCounted
## Local-space trim for the three human orbital port silhouettes. Each layer
## is one opaque surface, shared across ports. No local lights or updates.
const Hull := preload("res://scripts/station_hull.gd")
const STEEL := Color(0.52, 0.63, 0.74, 0.06)
const ICE := Color(0.78, 0.85, 0.88, 0.08)
const SLATE := Color(0.22, 0.32, 0.42, 0.12)
const RECESS := Color(0.035, 0.076, 0.13, 0.24)
const GOLD := Color(0.93, 0.55, 0.21, 0.23)
const SKY := Color(0.37, 0.83, 1.0)
const WARM := Color(1.0, 0.78, 0.47)
const WHITE := Color(0.84, 0.96, 1.0)
const DIM := Color(0.24, 0.42, 0.58, 0.82)
const WINDOW_BANK := [WHITE, SKY, DIM, WARM, SKY]
const QUARTER := TAU / 4.0
const SPOKE := TAU / 8.0
static var _meshes: Dictionary[Vector2i, ArrayMesh] = {}
static var _finish: ShaderMaterial

var _positions := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var _uv := PackedVector2Array()
var _indices := PackedInt32Array()
var _centre := Vector3.ZERO


static func install(station: Node3D, hatch: Node3D, form: int, fittings: Array[Node3D]) -> void:
	if form == Hull.Form.THARGOID:
		return
	# The hatch moves relative to its hub. Share its *own* traffic signal
	# material so pilots always see the same clearance as on the original lamps.
	var signals := _layer(hatch, "BerthIndicators", -1, 0, 285.0, fittings)
	signals.material_override = hatch.signal_paint
	_layer(hatch, "BerthMachinery", -1, 1, 155.0, fittings)
	_layer(station, "OrbitalBelt", form, 1, 205.0, fittings)
	_layer(station, "OrbitalTrim", form, 2, 110.0, fittings)


static func _layer(parent: Node3D, label: String, form: int, tier: int, distance: float, fittings: Array[Node3D]) -> MeshInstance3D:
	var key := Vector2i(form, tier)
	if not _meshes.has(key):
		_meshes[key] = new()._build(form, tier)
	var node := MeshInstance3D.new()
	node.name = label
	node.mesh = _meshes[key]
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_end = distance
	node.visibility_range_end_margin = distance * 0.08
	node.set_meta("minimum_profile", tier)
	parent.add_child(node)
	fittings.append(node)
	return node


func _build(form: int, tier: int) -> ArrayMesh:
	if form == -1:
		_entrance(tier == 0)
	else:
		var close := tier == 2
		_hub(close)
		match form:
			Hull.Form.RING: _ring(close)
			Hull.Form.PODS: _pods(close)
			Hull.Form.PANELS: _wings(close)
	var data := []
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX] = _positions
	data[Mesh.ARRAY_NORMAL] = _normals
	data[Mesh.ARRAY_COLOR] = _colors
	data[Mesh.ARRAY_TEX_UV] = _uv
	data[Mesh.ARRAY_INDEX] = _indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data)
	if _finish == null:
		# Vertex alpha stores the self-lit fraction, never transparency.
		var shader := Shader.new()
		shader.code = """
shader_type spatial;
void fragment() {
	float lit = COLOR.a;
	ALBEDO = COLOR.rgb * (1.0 - lit);
	vec2 pane = UV * (1.0 - UV);
	EMISSION = COLOR.rgb * lit * (0.64 + 5.76 * pane.x * pane.y);
	SPECULAR = 0.43 * (1.0 - lit);
	ROUGHNESS = 0.46;
	METALLIC = 0.38 * (1.0 - lit);
}
"""
		_finish = ShaderMaterial.new()
		_finish.shader = shader
	mesh.surface_set_material(0, _finish)
	return mesh


func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
	var start := _positions.size()
	var normal := (b - a).cross(c - a).normalized()
	for point: Vector3 in [a, b, c, d]:
		_positions.append(point)
		_normals.append(normal)
		_colors.append(ink)
	_uv.append(Vector2.ZERO)
	_uv.append(Vector2.RIGHT)
	_uv.append(Vector2.ONE)
	_uv.append(Vector2.DOWN)
	for offset: int in [0, 2, 1, 0, 3, 2]:
		_indices.append(start + offset)


# Sweep two points of a radial cross-section (radius, local z). Positive
# radial steps face the pilot and negative z steps face out along the rim.
func _band(angle: float, width: float, a: Vector2, b: Vector2, ink: Color, steps := 1) -> void:
	var first := _centre + Vector3.BACK * a.y
	var last := _centre + Vector3.BACK * b.y
	var left := Vector3.RIGHT.rotated(Vector3.BACK, angle - width * 0.5)
	for i in range(steps):
		var right := Vector3.RIGHT.rotated(Vector3.BACK, angle + width * (float(i + 1) / steps - 0.5))
		_quad(first + left * a.x, last + left * b.x, last + right * b.x, first + right * a.x, ink)
		left = right


func _face(angle: float, width: float, inner: float, outer: float, z: float, ink: Color, steps := 1) -> void:
	_band(angle, width, Vector2(inner, z), Vector2(outer, z), ink, steps)


func _plate(angle: float, x0: float, x1: float, y: float, width: float, z: float, ink: Color) -> void:
	var basis := Basis(Vector3.BACK, angle)
	var a := basis * Vector3(x0, y - width * 0.5, z)
	var b := basis * Vector3(x1, y - width * 0.5, z)
	var step := basis.y * width
	_quad(a, b, b + step, a + step, ink)


func _entrance(lamps: bool) -> void:
	for i in range(4):
		var a := i * QUARTER
		if lamps:
			for side: float in [-1.0, 1.0]:
				var sector := a + side * 0.25
				_band(sector, 0.45, Vector2(4.83, 0.53), Vector2(4.87, 0.69), WHITE, 5)
				_face(sector, 0.45, 4.87, 5.13, 0.69, WHITE, 5)
				_band(sector, 0.45, Vector2(5.13, 0.69), Vector2(5.17, 0.53), WHITE, 5)
			continue
		_face(a, 1.08, 4.73, 5.30, 0.655, RECESS, 12)
		_band(a, 1.08, Vector2(5.3, 0.655), Vector2(5.69, 0.29), SLATE, 12)
		_face(a, 0.98, 5.66, 5.75, 0.30, STEEL, 10)
		var axis := a + SPOKE
		_face(axis, 0.45, 4.76, 5.67, 0.65, SLATE, 5)
		_band(axis, 0.45, Vector2(5.67, 0.65), Vector2(5.82, 0.10), STEEL, 5)
		_face(axis, 0.21, 5.19, 5.64, 0.67, RECESS, 3)
		for side: float in [-1.0, 1.0]:
			_face(axis + 0.16 * side, 0.07, 4.87, 5.56, 0.68, GOLD)
		# The four existing 12 m rails carry inset running lights down
		# their outward and inward faces. The central corridor stays clear.
		for section in range(4):
			var z := -0.75 - 2.8 * section
			_band(axis, 0.044, Vector2(5.88, z), Vector2(5.88, z - 1.92), SKY)
			_band(axis, 0.037, Vector2(5.32, z - 1.92), Vector2(5.32, z), WHITE)


func _hub(close: bool) -> void:
	for i in range(16):
		var a := i * TAU / 16.0
		if close:
			_face(a, 0.325, 5.48, 5.70, 2.16, STEEL, 4)
			for j in range(3):
				_face(a + (j - 1) * 0.083, 0.043, 5.5, 5.68, 2.19, RECESS)
			# Back-facing service panels on the aft cap.
			_face(a, 0.36, 8.86, 6.63, -8.43, SLATE if i % 2 else STEEL, 4)
			_face(a, 0.32, 8.59, 8.23, -8.45, RECESS, 4)
			_face(a, 0.25, 8.51, 8.32, -8.47, WARM, 4)
			_face(a, 0.27, 6.38, 6.11, -8.43, GOLD, 4)
		else:
			_face(a, 0.36, 5.81, 6.16, 2.17, RECESS, 4)
			_face(a, 0.29, 5.88, 6.10, 2.20, SKY if i % 4 else WARM, 4)
			_band(a, 0.38, Vector2(8.87, -7.10), Vector2(9.084, -8.22), RECESS, 5)
			for j in range(5):
				var lamp: Color = WINDOW_BANK[(i * 3 + j) % 5]
				_band(a + (j - 2) * 0.069, 0.052, Vector2(8.95, -7.46), Vector2(9.035, -7.83), lamp)


func _ring(close: bool) -> void:
	# Two bevels follow the 17.9 m torus. Leave the existing coloured
	# centreline and the eight radial radiator mounts legible.
	for i in range(32):
		var a := i * TAU / 32.0
		if close:
			_band(a, 0.187, Vector2(19.09, -4.01), Vector2(19.24, -4.68), STEEL, 3)
			_band(a, 0.174, Vector2(19.21, -4.37), Vector2(19.25, -4.56), SKY if i % 4 else WARM, 3)
			_face(a, 0.175, 16.81, 17.19, -3.08, RECESS, 3)
			for j in range(4):
				_face(a + (j - 1.5) * 0.042, 0.023, 16.89, 17.10, -3.05, WARM if (i * 5 + j) % 3 else DIM)
		else:
			_band(a, 0.191, Vector2(16.71, -4.49), Vector2(16.78, -3.12), SLATE, 3)
			_face(a, 0.191, 16.78, 17.46, -3.12, ICE if i % 2 else STEEL, 3)
			_band(a, 0.191, Vector2(18.34, -2.78), Vector2(18.52, -2.92), STEEL, 3)
			_face(a, 0.191, 18.52, 19.07, -2.92, RECESS, 3)
			_band(a, 0.191, Vector2(19.07, -2.92), Vector2(19.11, -4.38), SLATE, 3)
			for j in range(4):
				var lamp := WARM if i % 4 == 2 else (SKY if j < 3 else WHITE)
				if (i * 3 + j * 2) % 7 < 2:
					lamp = DIM
				_face(a + (j - 1.5) * 0.044, 0.034, 18.61, 18.99, -2.88, lamp)
	for i in range(8):
		var a := (i + 0.5) * SPOKE
		if close:
			for side: float in [-1.0, 1.0]:
				_plate(a, 8.7, 16.56, side * 0.34, 0.11, -3.04, STEEL)
				_plate(a, 19.21, 20.19, side * 0.92, 0.43, -3.56, GOLD)
		else:
			_plate(a, 8.55, 16.64, 0.0, 0.47, -3.07, RECESS)
			for j in range(3):
				var x := 9.0 + j * 2.54
				_plate(a, x, x + 1.91, 0.0, 0.21, -3.04, WHITE if j == 1 else SKY)


func _pods(close: bool) -> void:
	for i in range(3):
		var angle := PI * 0.16 + i * TAU / 3.0
		_centre = Vector3.RIGHT.rotated(Vector3.BACK, angle) * 17.0
		for j in range(12):
			var a := angle + j * TAU / 12.0
			if close:
				_face(a, 0.49, 1.29, 2.49, 0.52, SLATE if j % 3 else STEEL, 4)
				_face(a, 0.39, 1.6, 1.83, 0.54, RECESS, 3)
				_face(a, 0.36, 0.75, 0.97, 0.52, SKY, 3)
			else:
				_face(a, 0.49, 2.71, 3.87, 0.52, RECESS, 4)
				_face(a, 0.43, 3.56, 3.73, 0.54, GOLD, 4)
				for k in range(3):
					_face(a + (k - 1) * 0.15, 0.11, 2.94, 3.34, 0.54, SKY if j % 3 else WARM)
		_centre = Vector3.ZERO
		if not close:
			for side: float in [-1.0, 1.0]:
				_plate(angle, 8.9, 12.95, 1.4 * side, 0.25, -3.96, SKY)


func _wings(close: bool) -> void:
	for i in range(4):
		var a := i * QUARTER
		for side: float in [-1.0, 1.0]:
			if close:
				_plate(a, 11.39, 21.80, 6.64 * side, 0.19, -3.78, STEEL)
				_plate(a, 11.39, 21.80, 1.39 * side, 0.19, -3.78, GOLD)
				for j in range(5):
					var x := 11.6 + j * 2.1
					_plate(a, x, x + 0.73, 6.62 * side, 0.22, -3.74, SKY)
			else:
				_plate(a, 8.26, 19.91, 0.71 * side, 0.76, -2.39, RECESS)
				for j in range(12):
					var x := 8.55 + j * 0.94
					_plate(a, x, x + 0.69, 0.71 * side, 0.31, -2.36, WARM if j % 4 == 0 else SKY)

extends Node3D
## One physical module follows the ship and deploys at the current deposit.

const Detail := preload("res://scripts/hull_detail.gd")

var _rig: Node3D
var _bit: Node3D
var _indicator: StandardMaterial3D
var _sparks: MultiMeshInstance3D
var _spark_angles: Array[float] = []


func sync(ship_pose: Transform3D, mining_pose: Transform3D, phase: int, progress: float, seconds: float) -> void:
	if _rig == null:
		_make_rig()
	var local_space := global_transform.affine_inverse()
	var ship_local := local_space * ship_pose
	var stow := ship_local * Vector3(0.86, 0.42, 0.14)
	var deposit := local_space * mining_pose
	var deploy_fraction := 0.0
	match phase:
		1:
			deploy_fraction = smoothstep(0.0, 1.0, progress)
		2, 3:
			deploy_fraction = 1.0
		4:
			deploy_fraction = 1.0 - smoothstep(0.0, 1.0, progress)
	_rig.position = stow.lerp(deposit.origin, deploy_fraction) + deposit.basis.z * (sin(PI * deploy_fraction) * 2.4)
	_rig.basis = ship_local.basis.slerp(deposit.basis, deploy_fraction).scaled(Vector3.ONE * lerpf(0.43, 1.0, deploy_fraction))
	_indicator.albedo_color = Color("#8bf4c1") if phase == 3 else Color("#fabb64")
	_bit.rotation.z = seconds * 12.0 if phase == 2 else 0.0
	_bit.position.z = -0.54 - 0.34 * smoothstep(0.02, 0.27, progress) if phase == 2 else -0.32
	_sparks.visible = phase == 2
	if _sparks.visible:
		for index in range(_spark_angles.size()):
			var t := fposmod(seconds * 1.5 + float(index) * 0.171, 1.0)
			var angle := _spark_angles[index]
			var radius := 0.32 + t * 1.45
			var height := 0.80 * sin(PI * t) + 0.04
			var at := deposit * Vector3(cos(angle) * radius, sin(angle) * radius, height - 1.0)
			var size := lerpf(0.11, 0.025, t)
			_sparks.multimesh.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * size), at))


func _make_rig() -> void:
	_rig = Node3D.new()
	add_child(_rig)
	_housing()
	var drill := _paint(Color("#b8c1be"))
	_indicator = _paint(Color("#fabb64"), true)
	_box(_rig, _indicator, Vector3(0.0, -0.08, 0.504), Vector3(0.62, 0.16, 0.04))
	_bit = Node3D.new()
	_rig.add_child(_bit)
	_box(_bit, drill, Vector3.ZERO, Vector3(0.24, 0.67, 0.56))
	_box(_bit, drill, Vector3.ZERO, Vector3(0.61, 0.24, 0.45))
	var spark := BoxMesh.new()
	spark.size = Vector3.ONE
	spark.material = _paint(Color("#ffbd72"), true)
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = spark
	batch.instance_count = 14
	for index in range(batch.instance_count):
		_spark_angles.append(TAU * fposmod(float(index) * 0.381966, 1.0))
	_sparks = MultiMeshInstance3D.new()
	_sparks.multimesh = batch
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.visible = false
	add_child(_sparks)


# The shell, shock mounts and four feet rigidly follow the same deployment
# transform. Bake them together, leaving only the status lamp and bit dynamic.
func _housing() -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var shell := Color("bd7e39")
	var body := _case(tool, Vector3.ZERO, Vector3(1.62, 1.64, 0.70), shell)
	var back := _case(tool, Vector3(0, 0, 0.40), Vector3(1.10, 1.13, 0.19), Detail.FRAME)
	body.strip(tool, Detail.GASKET, -0.57, 0.025, 1.14, 0.10, 0.005)
	for i in 5:
		body.strip(tool, Detail.EDGE, -0.46 + i * 0.19, 0.04, 0.12, 0.067, 0.009)
	back.cover(tool, Detail.GASKET, -0.83, 0.11, 1.66, 0.76)
	for i in 3:
		back.strip(tool, Detail.ALLOY, -0.59, 0.20 + i * 0.075, 1.18, 0.036, 0.019)
	for x: float in [-1.0, 1.0]:
		body.cover(tool, Detail.FRAME, x * 0.84 - 0.10, 0.24, 0.20, 0.52)
		body.strip(tool, Detail.CABIN, x * 0.84 - 0.064, 0.29, 0.128, 0.13, 0.017)
		for y: float in [-1.0, 1.0]:
			_case(tool, Vector3(x * 0.73, y * 0.72, -0.34), Vector3(0.31, 0.32, 0.78), Detail.FRAME, x * y * 0.52)
			var foot := _case(tool, Vector3(x * 0.90, y * 0.88, -0.69), Vector3(0.49, 0.43, 0.13), Detail.ALLOY, x * y * 0.23)
			foot.strip(tool, Detail.BRASS, -0.56, 0.46 - 0.31 * y, 1.12, 0.08, 0.008)
	Detail.attach(_rig, tool).name = "RigHousing"


# Octagonal shell inside the former box footprint. Return the rear face for
# port lights and heat sinks, using the same frame and depth as the shell.
func _case(tool: SurfaceTool, at: Vector3, size: Vector3, paint: Color, turn := 0.0) -> Detail.Face:
	var pose := Transform3D(Basis(Vector3.BACK, turn), at)
	var half := size * 0.5
	var outline := PackedVector2Array([Vector2(1, 0.64), Vector2(0.64, 1), Vector2(-0.64, 1),
		Vector2(-1, 0.64), Vector2(-1, -0.64), Vector2(-0.64, -1), Vector2(0.64, -1), Vector2(1, -0.64)])
	for i in outline.size():
		var a := Vector3(outline[i - 1].x, outline[i - 1].y, 0) * half
		var b := Vector3(outline[i].x, outline[i].y, 0) * half
		var end := Vector3.BACK * half.z
		for side: float in [-1.0, 1.0]:
			var cap := end * side
			tool.set_color(paint)
			tool.set_normal(pose.basis.z * side)
			tool.add_vertex(pose * cap)
			tool.add_vertex(pose * (cap + (b if side > 0 else a)))
			tool.add_vertex(pose * (cap + (a if side > 0 else b)))
		var edge := (a + b) * 0.5
		var wall := Detail.Face.new(pose, edge - end, edge + end, (a - b) * 0.5, Vector2.ONE)
		wall.strip(tool, paint if i % 2 == 0 else Detail.FRAME, -1.0, 0.0, 2.0, 1.0, 0.0)
		wall.strip(tool, Detail.GASKET, -1.0, 0.61, 2.0, 0.15, 0.003)
	return Detail.Face.new(pose, Vector3(0, half.y, half.z), Vector3(0, -half.y, half.z),
		Vector3.RIGHT, Vector2.ONE * half.x)


func _paint(color: Color, unshaded: bool = false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.roughness = 0.68
	if unshaded:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return paint


func _add_mesh(parent: Node3D, mesh: Mesh, material: Material, at: Vector3) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.position = at
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


func _box(parent: Node3D, paint: Material, at: Vector3, size: Vector3, turn: float = 0.0) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	_add_mesh(parent, mesh, paint, at).rotation.z = turn

extends Node3D
## Original small research beacon and warehouse. Presentation only: no collider,
## terrain displacement, light nodes or autonomous resource production.

var _beacon: Node3D
var _warehouse: Node3D
var _details: Array[Node3D] = []
var _gauge: MeshInstance3D
var _profile := 1


func build() -> void:
	if is_instance_valid(_beacon):
		return
	name = "SurfaceOutpost"
	var frame := _paint(Color("#304854"), 0.48, 0.64)
	var pale := _paint(Color("#b2c2bd"), 0.28, 0.63)
	var dark := _paint(Color("#122936"), 0.35, 0.78)
	var solar := _paint(Color("#23526b"), 0.47, 0.45)
	var marker := _paint(Color("#8ce9ce"), 0.0, 0.65, true)
	var amber := _paint(Color("#e9b875"), 0.0, 0.65, true)
	_beacon = Node3D.new()
	_beacon.name = "ResearchBeacon"
	add_child(_beacon)
	_cylinder(_beacon, frame, Vector3(0, 0.10, 0), 0.40, 0.22, 10)
	_cylinder(_beacon, pale, Vector3(0, 0.87, 0), 0.065, 1.38, 8)
	_cylinder(_beacon, frame, Vector3(0, 1.64, 0), 0.24, 0.30, 8)
	_cylinder(_beacon, marker, Vector3(0, 1.68, 0), 0.255, 0.055, 8)
	var panel := Node3D.new()
	panel.position = Vector3(0.47, 1.27, 0)
	panel.rotation.z = -0.24
	_beacon.add_child(panel)
	_boxes(panel, solar, [[Vector3.ZERO, Vector3(0.72, 0.045, 0.48)]])
	var support := _detail(_beacon, 1)
	var braces: Array = []
	for index in range(3):
		var angle := TAU * float(index) / 3.0
		var foot := Vector3(cos(angle) * 0.43, -0.04, sin(angle) * 0.43)
		_beam(support, frame, foot, Vector3(0, 0.48, 0), 0.06)
	var grid := _detail(panel, 1)
	for index in range(5):
		braces.append([Vector3(-0.29 + float(index) * 0.145, 0.026, 0), Vector3(0.014, 0.007, 0.46)])
	braces.append([Vector3(0, 0.026, 0), Vector3(0.70, 0.007, 0.014)])
	_boxes(grid, dark, braces)
	var antenna := _detail(_beacon, 2)
	_beam(antenna, pale, Vector3(-0.13, 1.78, 0), Vector3(-0.13, 2.12, 0), 0.025)
	_boxes(antenna, marker, [[Vector3(-0.13, 2.12, 0), Vector3(0.075, 0.075, 0.075)]])
	_warehouse = Node3D.new()
	_warehouse.name = "LocalWarehouse"
	_warehouse.position = Vector3(1.60, 1.55, 0)
	add_child(_warehouse)
	# The admitted patch may vary by 1.5m around the anchor. A raised floor and
	# buried piles cover that allowance without flattening the actual terrain.
	var foundation: Array = []
	for x: float in [-0.94, 0.94]:
		for z: float in [-0.75, 0.75]:
			foundation.append([Vector3(x, -1.55, z), Vector3(0.16, 3.10, 0.16)])
	_boxes(_warehouse, frame, foundation)
	_boxes(_warehouse, frame, [[Vector3(0, 0.04, 0), Vector3(2.36, 0.18, 2.02)],
		[Vector3(0, 1.45, 0), Vector3(2.16, 0.14, 1.82)]])
	_boxes(_warehouse, pale, [[Vector3(0, 0.77, 0), Vector3(2.02, 1.20, 1.66)]])
	_boxes(_warehouse, dark, [[Vector3(0, 0.75, 0.85), Vector3(1.10, 1.04, 0.055)]])
	_boxes(_warehouse, amber, [[Vector3(0, 1.30, 0.89), Vector3(0.82, 0.045, 0.025)]])
	_gauge = _box(_warehouse, marker, Vector3(0.82, 0.90, 0.89), Vector3(0.075, 0.60, 0.025))
	var rails := _detail(_warehouse, 1)
	var corners: Array = []
	for x: float in [-1.0, 1.0]:
		for z: float in [-0.82, 0.82]:
			corners.append([Vector3(x, 0.78, z), Vector3(0.10, 1.24, 0.10)])
	corners.append([Vector3(0, 0.75, 0.89), Vector3(0.045, 1.02, 0.035)])
	for side: float in [-1.0, 1.0]:
		corners.append([Vector3(side * 0.27, -0.75, 0.98), Vector3(0.055, 1.58, 0.055)])
	for step in range(5):
		corners.append([Vector3(0, -1.40 + float(step) * 0.30, 0.98), Vector3(0.55, 0.045, 0.075)])
	_boxes(rails, frame, corners)
	var fins := _detail(_warehouse, 2)
	var louvers: Array = []
	for side: float in [-1.0, 1.0]:
		for index in range(6):
			louvers.append([Vector3(side * 1.035, 0.90, -0.56 + float(index) * 0.22), Vector3(0.04, 0.54, 0.045)])
	_boxes(fins, frame, louvers)
	set_visual_profile(_profile)
	hide()


func sync(status: Dictionary, profile: int = 1) -> void:
	var stage := int(status.get("stage", 0))
	if stage not in [1, 2] or not bool(status.get("same_system", false)):
		hide()
		return
	build()
	set_visual_profile(profile)
	var point: Vector3 = status.get("position", Vector3.INF)
	var axes: Basis = status.get("basis", Basis.IDENTITY)
	if not point.is_finite() or not axes.is_finite() or axes.determinant() <= 0.0:
		hide()
		return
	transform = Transform3D(axes, point)
	_beacon.show()
	_warehouse.visible = stage == 2
	var capacity := maxi(1, int(status.get("capacity", 96)))
	var fill := clampf(float(status.get("stored", 0)) / capacity, 0.0, 1.0)
	_gauge.scale.y = lerpf(0.08, 1.0, fill)
	_gauge.position.y = 0.60 + 0.30 * _gauge.scale.y
	show()


func set_visual_profile(profile: int) -> void:
	_profile = clampi(profile, 0, 2)
	for detail: Node3D in _details:
		detail.visible = _profile >= int(detail.get_meta("minimum_profile"))


func _detail(parent: Node3D, minimum: int) -> Node3D:
	var node := Node3D.new()
	node.set_meta("minimum_profile", minimum)
	parent.add_child(node)
	_details.append(node)
	return node


static func _paint(color: Color, metal: float, rough: float, unshaded: bool = false) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.metallic = metal
	paint.roughness = rough
	if unshaded:
		paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return paint


static func _box(parent: Node3D, paint: Material, at: Vector3, size: Vector3) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = paint
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	return instance


static func _boxes(parent: Node3D, paint: Material, shapes: Array) -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = shapes.size()
	for index in range(shapes.size()):
		batch.set_instance_transform(index, Transform3D(Basis.IDENTITY.scaled(shapes[index][1]), shapes[index][0]))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _cylinder(parent: Node3D, paint: Material, at: Vector3, radius: float, height: float, sides: int) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = paint
	instance.position = at
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)


static func _beam(parent: Node3D, paint: Material, start: Vector3, finish: Vector3, width: float) -> void:
	var axis := finish - start
	var instance := _box(parent, paint, (start + finish) * 0.5, Vector3(width, axis.length(), width))
	var reference := Vector3.RIGHT if absf(axis.normalized().dot(Vector3.UP)) > 0.95 else Vector3.UP
	instance.basis = Basis.looking_at(axis.normalized(), reference) * Basis(Vector3.RIGHT, PI * 0.5)

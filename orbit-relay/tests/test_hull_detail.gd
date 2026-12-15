extends SceneTree
## Exercise the same mounted meshes and tier changes as the flight camera.

const View := preload("res://scripts/flight_view.gd")
const RigView := preload("res://scripts/mining_rig_view.gd")
const Rig := preload("res://scripts/mining_rig.gd")
const Ships := preload("res://scripts/ship_systems.gd")

var checks := 0
var failures := 0
var peak := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		printerr(label)
		failures += 1


func _inspect(item: MeshInstance3D, label: String, bounds: AABB) -> int:
	_check(item.mesh.get_surface_count() == 1 and item.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
		label + " uses one surface without extra shadow passes")
	_check(bounds.grow(0.021).encloses(item.get_aabb()), label + " fits the original shell with <= 0.021 relief")
	var data := item.mesh.surface_get_arrays(0)
	var positions: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
	var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
	_check(positions.size() == colors.size() and normals.size() == positions.size() and not indices.is_empty(),
		label + " is indexed and carries finish and normal data")
	var valid := true
	for i in range(0, indices.size(), 3):
		var a := positions[indices[i]]
		var b := positions[indices[i + 1]]
		var c := positions[indices[i + 2]]
		if (c - a).cross(b - a).normalized().dot(normals[indices[i]]) <= 0.999:
			valid = false
			break
	_check(valid, label + " flat faces and rolled lips have nondegenerate outward winding")
	return indices.size() / 3


func _hull(view: Node3D, id: String) -> void:
	view._build_ship_model(id)
	var ship: Node3D = view._ship
	var frame: Node3D = ship.get_node_or_null("FleetAirframe")
	if not frame:
		frame = ship
	var bounds := AABB()
	for part: Node in frame.get_children():
		if part.has_meta("shell_sections"):
			var region: AABB = part.transform * part.get_aabb()
			bounds = region if not bounds.has_volume() else bounds.merge(region)
	var armor: Node3D = ship.get_node("HullInlay")
	var trim: Node3D = ship.get_node("HullTrim")
	_check(armor.get_child_count() == 1 and trim.get_child_count() == 1, id + " has one geometry batch per tier")
	var item: MeshInstance3D = armor.get_child(0)
	var other: MeshInstance3D = trim.get_child(0)
	var triangles := _inspect(item, id + " inlay", bounds) + _inspect(other, id + " trim", bounds)
	_check(triangles <= 1000 and triangles > 0, id + " stays inside the combined triangle budget")
	peak = maxi(peak, triangles)
	var base := item.mesh
	var fine := other.mesh
	for quality: int in [0, 1, 2, 0]:
		view.set_visual_profile(quality)
		_check(armor.visible == (quality >= 1) and trim.visible == (quality >= 2)
			and item.mesh == base and other.mesh == fine and item.material_override == other.material_override,
			id + " switches detail in place on the existing flight profile")
	var data := base.surface_get_arrays(0)
	var colors: PackedColorArray = data[Mesh.ARRAY_COLOR]
	var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
	var port := false
	var starboard := false
	for i in colors.size():
		if colors[i].a == 0:
			port = port or (colors[i].g < 0.5 and vertices[i].x < 0)
			starboard = starboard or (colors[i].r < 0.5 and vertices[i].x > 0)
	_check(port and starboard, id + " keeps red on port and green on starboard")


func _rig() -> void:
	var view := RigView.new()
	root.add_child(view)
	var ship := Transform3D(Basis(Vector3.UP, 0.8), Vector3(4, 2, -3))
	var rock := Transform3D(Basis.IDENTITY, Vector3(9, -6, 12))
	view.sync(ship, rock, Rig.STOWED, 0.0, 0.0)
	var housing: MeshInstance3D = view._rig.get_node("RigHousing")
	var count := _inspect(housing, "rig", AABB(Vector3(-1.2, -1.2, -0.76), Vector3(2.4, 2.4, 1.29)))
	_check(count <= 640 and view._rig.get_child_count() == 3, "one shell, indicator and articulated drill")
	_check(view._rig.position.is_equal_approx(ship * Vector3(0.86, 0.42, 0.14)), "module follows the stow mount")
	var stowed := view._rig.transform
	var lamp := view._indicator.albedo_color
	view.sync(ship, rock, Rig.DRILLING, 0.5, 0.17)
	_check(view._rig.position.is_equal_approx(rock.origin) and view._sparks.visible and view._bit.position.z < -0.5,
		"deployed housing follows the drill and deposit")
	view.sync(ship, rock, Rig.READY, 1.0, 1.0)
	_check(view._indicator.albedo_color != lamp and not view._sparks.visible, "ready lamp follows deployment state")
	view.sync(ship, rock, Rig.RETURNING, 1.0, 1.1)
	_check(view._rig.transform.is_equal_approx(stowed) and housing.get_parent() == view._rig, "same module returns to ship")
	view.free()


func _run() -> void:
	var view := View.new()
	root.add_child(view)
	view.build()
	for id: String in Ships.hull_ids():
		_hull(view, id)
		await process_frame
	view.free()
	_rig()
	await process_frame
	print("Hull detail: %d hulls, peak %d triangles, %d checks, %d failures" % [Ships.HULLS.size(), peak, checks, failures])
	quit(int(failures != 0))

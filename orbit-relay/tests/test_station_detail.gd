extends SceneTree
## Inspect the geometry installed by the production flight view, not a mock.
const View := preload("res://scripts/flight_view.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Hull := preload("res://scripts/station_hull.gd")
const Dock := preload("res://scripts/dock_access.gd")
var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var pilot := Flight.new()
	var view := View.new()
	root.add_child(view)
	view.sync(pilot, 0.0)
	var original := pilot.snapshot()
	var forms := {}
	for id: int in Catalog.PORT_IDS:
		forms[Hull.form_for(id)] = true
		_inspect(view, id)
	_expect(forms.size() == 3, "All three orbital silhouettes exercised")
	_expect(pilot.snapshot() == original, "Visual profiles and signal colours leave pilot state intact")
	var shared := view._stations[3].get_node_or_null("OrbitalBelt") as MeshInstance3D
	var first := view._dock_hatches[0].get_node_or_null("BerthIndicators") as MeshInstance3D
	var second := view._dock_hatches[1].get_node_or_null("BerthIndicators") as MeshInstance3D
	if first and second:
		_expect(first.mesh == second.mesh and first.material_override != second.material_override,
			"Ports share indicator geometry but keep independent clearance colours")
	view.sync(pilot, 0.0)
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(args[0])
		for id: int in Catalog.PORT_IDS:
			var port := view._stations[id]
			view.camera.global_position = port.to_global(Vector3(15, 8, 33))
			view.camera.look_at(port.global_position, port.global_basis.y)
			await process_frame
			await RenderingServer.frame_post_draw
			_expect(root.get_texture().get_image().save_png(args[0].path_join("orbital-%d.png" % id)) == OK,
				"Save orbital station %d from its approach" % id)
	view._load_sector(Catalog.VELAR_SYSTEM)
	var next := view._stations[10].get_node_or_null("OrbitalBelt") as MeshInstance3D
	_expect(shared != null and next != null and next.mesh == shared.mesh,
		"Reloading a sector reuses the same ring geometry")
	_expect(not view._dock_hatches[Catalog.GROUND_HANGAR].has_node("BerthIndicators")
		and not view._stations[Catalog.GROUND_PAD].has_node("OrbitalBelt"),
		"Surface hangars and pads retain their own models")
	view.queue_free()
	await process_frame
	print("Orbital station detail: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _inspect(view: Node3D, id: int) -> void:
	var port: Node3D = view._stations[id]
	var hatch: Node3D = view._dock_hatches[id]
	var lamps := hatch.get_node_or_null("BerthIndicators") as MeshInstance3D
	var rails := hatch.get_node_or_null("BerthMachinery") as MeshInstance3D
	var belt := port.get_node_or_null("OrbitalBelt") as MeshInstance3D
	var trim := port.get_node_or_null("OrbitalTrim") as MeshInstance3D
	if not _expect(lamps != null and rails != null and belt != null and trim != null,
			"Port %d has four batches" % id):
		return
	var count := 0
	for part: MeshInstance3D in [lamps, rails, belt, trim]:
		_expect(part.mesh.get_surface_count() == 1 and part.get_child_count() == 0
			and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			and part.visibility_range_end_margin > 0.0 and part in view._sector_fittings,
			"Single distance-limited surface without child objects or shadows on %s" % part.name)
		var data := part.mesh.surface_get_arrays(0)
		var vertices: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
		var valid := not vertices.is_empty()
		for p in vertices:
			if part.get_parent() == hatch:
				var radius := Vector2(p.x, p.y).length()
				valid = valid and radius > Dock.HATCH_RADIUS and radius <= Hull.RIM_OUTER_RADIUS
			else:
				valid = valid and Hull.contains(id, p)
		_expect(valid, "Port %d keeps %s inside existing solids and outside the opening" % [id, part.name])
		count += data[Mesh.ARRAY_INDEX].size()
	_expect(count > 0 and count <= 4500 * 3, "Port %d triangle budget (%d indices)" % [id, count])
	_expect(lamps.visibility_range_end > belt.visibility_range_end and belt.visibility_range_end > trim.visibility_range_end,
		"Clearance remains legible beyond fine trim range")
	for tier: int in [0, 1, 2]:
		view.set_visual_profile(tier)
		_expect(lamps.visible and rails.visible == (tier > 0) and belt.visible == (tier > 0) and trim.visible == (tier == 2),
			"Port %d profile %d enables only the intended layers" % [id, tier])
	for state: Dictionary in [{}, {"wait": 1.0}, {"ready": true, "open_fraction": 1.0}]:
		hatch.sync(state)
		var expected := Color("#75eac0") if state.has("ready") else Color("#edb36c") if state.has("wait") else Color("#f1876e")
		_expect(lamps.material_override == hatch.signal_paint and hatch.signal_paint.albedo_color.is_equal_approx(expected),
			"Port %d uses the actual hatch clearance paint" % id)


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		printerr(label)
	return condition

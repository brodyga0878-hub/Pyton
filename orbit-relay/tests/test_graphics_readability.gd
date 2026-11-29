extends SceneTree

const View := preload("res://scripts/flight_view.gd")
const Body := preload("res://scripts/asteroid_view.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")
const Surface := preload("res://scripts/surface_terrain.gd")
const Atmosphere := preload("res://scripts/atmosphere.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var view := View.new()
	root.add_child(view)
	var flight := Flight.new()
	view.sync(flight, 0.0)
	var original := flight.snapshot()
	var point := Surface.point(2, Vector3.BACK)
	var rock_mesh: Mesh = view._surface_views[2].get_child(0).mesh
	var metals: Array[ShaderMaterial] = view._ship_finishes.duplicate()
	metals.append_array(view._sector_finishes)
	_expect(not view._ship_finishes.is_empty() and not view._sector_finishes.is_empty(),
		"Actual ship and station materials share the original profile-controlled finish")
	for finish: ShaderMaterial in view._ship_finishes:
		_expect(is_equal_approx(float(finish.get_shader_parameter("structure_strength")), 0.68),
			"Hull inspection covers retain a restrained ship-scale contrast")
	for finish: ShaderMaterial in view._sector_finishes:
		_expect(is_equal_approx(float(finish.get_shader_parameter("structure_strength")), 1.0),
			"Station panels use the readable full structural treatment")
	var rocky_id := Catalog.FIRST_STREAMED_ROCKY_MOON_SITE
	var rocky := Body.new()
	root.add_child(rocky)
	rocky.build(Catalog.site(rocky_id), rocky_id)
	var icy: Node3D = view._surface_views[6]
	_expect(Catalog.site(rocky_id).kind == "moon" and Catalog.site(rocky_id).resource == "ore"
		and _map(rocky._surface_paint) == "rock_basalt" and not rocky._icy,
		"The actual W08 rocky satellite uses basalt despite having the moon kind")
	_expect(Catalog.site(6).resource == "ice" and _map(icy._surface_paint) == "rock_ice" and icy._icy,
		"The established icy moon keeps its original frost map and palette")
	for body: Node3D in [rocky, icy, view._surface_views[2], view._surface_views[4]]:
		var material: ShaderMaterial = body._surface_paint
		var near: float = material.get_shader_parameter("detail_near")
		var far: float = material.get_shader_parameter("detail_far")
		_expect(near >= 14.0 and far >= 96.0 and far > near,
			"A real body's close material detail has an ordered continuous distance band")
		var mesh: Mesh = body.get_child(0).mesh
		var contact := Surface.point(body._site_id, Vector3(0.3, 0.4, 0.5).normalized())
		for quality: int in [0, 1, 2, 0]:
			body.set_visual_profile(quality)
			_expect(material.get_shader_parameter("profile") == quality and body.get_child(0).mesh == mesh
				and Surface.point(body._site_id, Vector3(0.3, 0.4, 0.5).normalized()) == contact,
				"Close material profile %d keeps the identical mesh and canonical contact" % quality)
	for quality: int in [0, 1, 2]:
		view.set_visual_profile(quality)
		rocky.set_visual_profile(quality)
		var assigned := true
		for finish: ShaderMaterial in metals:
			assigned = assigned and int(finish.get_shader_parameter("finish_quality")) == quality
		_expect(assigned and view._surface_views[2].get_child(0).mesh == rock_mesh
			and Surface.point(2, Vector3.BACK) == point and flight.snapshot() == original,
			"The actual graphics profile %d changes finishes without changing gameplay or terrain" % quality)
		await process_frame
		await process_frame
	var arguments := OS.get_cmdline_user_args()
	if not arguments.is_empty() and DisplayServer.get_name() != "headless":
		var output := arguments[0]
		DirAccess.make_dir_recursive_absolute(output)
		var station: Vector3 = flight.target_position(0)
		view.camera.position = station + Vector3(12, 8, 18)
		view.camera.look_at(station + Vector3(0, 0, -2), Vector3.UP)
		await process_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png(output.path_join("station-panel-readability.png")) == OK,
			"Capture actual staged station materials from the production view")
		var center: Vector3 = flight.target_position(4)
		var radius: float = Catalog.site(4).radius
		var air: Dictionary = Atmosphere.profile(4)
		view.camera.position = center + Vector3(0, 0, radius + float(air.get("height", 0.0)) * 0.33 + 8.0)
		view.camera.look_at(center + Vector3(radius * 0.77, 0, radius * 0.25), Vector3.UP)
		view._atmosphere.sync(flight, view.camera, false)
		await process_frame
		await RenderingServer.frame_post_draw
		_expect(root.get_texture().get_image().save_png(output.path_join("close-rock-atmosphere.png")) == OK,
			"Capture actual close surface and atmosphere without altering the flight model")
	_expect(flight.snapshot() == original, "Even staged renderer viewpoints leave the original flight state untouched")
	rocky.queue_free()
	view.queue_free()
	await process_frame
	for failure: String in _failures:
		printerr(failure)
	print("Graphics readability: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _map(material: ShaderMaterial) -> String:
	var texture := material.get_shader_parameter("surface_detail") as Texture2D
	return texture.resource_path.get_file().get_basename() if texture != null else ""


func _expect(value: bool, description: String) -> void:
	_checks += 1
	if not value:
		_failures.append(description)

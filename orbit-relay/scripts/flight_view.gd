extends Node3D

const AsteroidView = preload("res://scripts/asteroid_view.gd")
const MiningRig = preload("res://scripts/mining_rig.gd")
const MiningRigView = preload("res://scripts/mining_rig_view.gd")
const StellarBackdrop := preload("res://scripts/stellar_backdrop.gd")
const DriveFinish := preload("res://scripts/drive_finish.gd")
const StarView = preload("res://scripts/star_view.gd")
const TrafficView = preload("res://scripts/traffic_view.gd")
const Catalog = preload("res://scripts/sector_catalog.gd")
const StationHull = preload("res://scripts/station_hull.gd")
const StationDetail := preload("res://scripts/station_detail.gd")
const HullDetail := preload("res://scripts/hull_detail.gd")
const ThargoidStation := preload("res://scripts/thargoid_station.gd")
const DockAccess = preload("res://scripts/dock_access.gd")
const Ground = preload("res://scripts/ground_port.gd")
const ShipSystems = preload("res://scripts/ship_systems.gd")
const Terrain = preload("res://scripts/surface_terrain.gd")
const AtmosphereView = preload("res://scripts/atmosphere_view.gd")
const FlightCamera = preload("res://scripts/flight_camera.gd")
const SurfaceOutpostView = preload("res://scripts/surface_outpost_view.gd")
const STAR_DISTANCE := 2700.0
const STATION_RADIAL_SEGMENTS := 20
const BACKDROP_ORBIT_SECONDS := 28800.0
const CLOUD_CYCLE_SECONDS := 1080.0
const CAMERA_SURFACE_CLEARANCE := 2.0
const EVA_EYE_HEIGHT := 1.65
const EVA_FOV := 72.0
const REMOTE_RIG_VIEW_DISTANCE := 480.0
const FRAGMENT_VIEW_DISTANCE := 420.0
const FRAGMENT_ROLL_AXIS := Vector3(0.36, 0.80, 0.48)
const FRAGMENT_FINISH := {
	"ore": [Color("#a16652"), 0.68, 0.22],
	"crystal": [Color("#c394dd"), 0.31, 0.06],
	"ice": [Color("#8dc7e0"), 0.42, 0.05],
}
const BERTH_CAMERA_OFFSET := Vector3(8.4, 9.2, 24.0)
const BERTH_CAMERA_FOCUS := Vector3(0.0, 0.0, -15.0)
const GROUND_CAMERA_OFFSET := Vector3(8.4, -10.0, 21.0)
const GROUND_CAMERA_FOCUS := Vector3(0.0, 0.0, -2.0)
const DEPARTURE_CAMERA_BLEND_START := 16.0
const DEPARTURE_CAMERA_BLEND_END := 32.0
const GEAR_PAD_SIZE := Vector3(0.46, 0.32, 0.13)
const HATCH_HINGE_RADIUS := DockAccess.HATCH_RADIUS + 0.26
const HATCH_LEAF_RADIUS := DockAccess.HATCH_RADIUS + 0.12
const HATCH_HALF_DEPTH := 0.10
const FLEET_CONTOURS := {
	"shuttle": [Vector3(-1.0, 0.55, 0.41), Vector3(-0.74, 0.87, 0.79), Vector3(0.18, 1.0, 1.0), Vector3(0.89, 0.77, 0.69)],
	"fighter": [Vector3(-1.0, 0.19, 0.26), Vector3(-0.47, 0.47, 0.56), Vector3(0.15, 1.0, 0.92), Vector3(0.86, 0.78, 0.59)],
	"scout": [Vector3(-1.0, 0.23, 0.26), Vector3(-0.56, 0.58, 0.68), Vector3(0.32, 0.89, 0.83), Vector3(0.83, 0.57, 0.65)],
	"courier": [Vector3(-1.0, 0.42, 0.41), Vector3(-0.57, 0.80, 0.91), Vector3(0.34, 1.0, 1.0), Vector3(0.86, 0.78, 0.71)],
	"hauler": [Vector3(-1.0, 0.62, 0.68), Vector3(-0.64, 0.91, 0.95), Vector3(0.54, 1.0, 1.0), Vector3(0.94, 0.91, 0.77)],
	"tug": [Vector3(-1.0, 0.41, 0.50), Vector3(-0.65, 1.0, 0.86), Vector3(-0.13, 0.66, 0.59), Vector3(0.95, 0.44, 0.52)],
	"miner": [Vector3(-1.0, 0.64, 0.71), Vector3(-0.49, 1.0, 0.96), Vector3(0.29, 0.93, 1.0), Vector3(0.92, 0.70, 0.71)],
	"carrier": [Vector3(-1.0, 0.61, 0.29), Vector3(-0.61, 1.0, 0.46), Vector3(0.55, 1.08, 0.42), Vector3(0.96, 0.92, 0.53)],
	"escort": [Vector3(-1.0, 0.22, 0.42), Vector3(-0.57, 0.69, 0.74), Vector3(0.28, 1.0, 0.96), Vector3(0.94, 0.66, 0.89)],
}
const FLEET_CANOPY_HEIGHTS := {
	"shuttle": 0.86, "fighter": 0.63, "scout": 0.71, "courier": 0.84, "hauler": 0.94,
	"tug": 0.76, "miner": 0.93, "carrier": 0.43, "escort": 0.80,
}

static var _panel_shader: Shader
static var _solar_shader: Shader
static var _glass_shader: Shader
static var _paint_panel_data: Texture2D
static var _brushed_panel_data: Texture2D
static var _hatch_panel_geometry: ArrayMesh
static var _fragment_shader: Shader
static var _gas_shader: Shader


class DockHatch extends Node3D:
	var leaves: Array[Node3D] = []
	var signal_paint: StandardMaterial3D
	var _fraction := -1.0

	func sync(access: Dictionary) -> void:
		var fraction := clampf(float(access.get("open_fraction", 0.0)), 0.0, 1.0)
		if fraction != _fraction:
			_fraction = fraction
			for carrier: Node3D in leaves:
				carrier.rotation.y = -fraction * PI * 0.5
		var tint := Color("#f1876e")
		if access.get("ready", false):
			tint = Color("#75eac0")
		elif fraction > 0.0 or float(access.get("wait", 0.0)) > 0.0:
			tint = Color("#edb36c")
		if signal_paint.albedo_color != tint:
			signal_paint.albedo_color = tint

class HyperTransitOverlay extends Control:
	const TRAIL_COUNTS := [24, 40, 56]
	const COOL := Color("#8fe9f4")
	const WARM := Color("#ffc27a")

	var _progress := 0.0
	var _profile := 1
	var _trails := PackedVector2Array()
	var _highlights := PackedVector2Array()
	var _trails_color := PackedColorArray()
	var _highlights_color := PackedColorArray()

	func _ready() -> void:
		resized.connect(queue_redraw)

	func set_profile(profile: int) -> void:
		if _profile != profile:
			_profile = profile
			queue_redraw()

	func sync(active: bool, progress: float) -> void:
		if not active:
			hide()
			return
		if not visible or _progress != progress:
			_progress = progress
			show()
			queue_redraw()

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.07, 0.13, 0.64))
		var count: int = TRAIL_COUNTS[_profile]
		_trails.resize(count * 2)
		_highlights.resize(count * 2)
		_trails_color.resize(count)
		_highlights_color.resize(count)
		var center := size * Vector2(0.53, 0.46)
		var extent := size * Vector2(0.66, 0.77)
		for index in range(count):
			var direction := Vector2.from_angle(float(index) * 2.39996323) * extent
			var reach := fposmod(float(index) * 0.61803399 + _progress * 3.2, 1.0)
			var radius := lerpf(0.11, 1.17, reach)
			var length := lerpf(0.034, 0.29, reach * reach)
			var head := center + direction * radius
			var pair := index * 2
			_trails[pair] = head - direction * length
			_trails[pair + 1] = head
			_highlights[pair] = head - direction * length * 0.30
			_highlights[pair + 1] = head
			var alpha := smoothstep(0.0, 0.26, reach) * (1.0 - smoothstep(0.80, 1.0, reach))
			var ink := WARM if index % 5 == 0 else COOL
			_trails_color[index] = Color(ink, alpha * 0.32)
			_highlights_color[index] = Color(ink, alpha * 0.86)
		# Two batches keep the effect independent of world objects and texture quality.
		draw_multiline_colors(_trails, _trails_color, 2.8)
		draw_multiline_colors(_highlights, _highlights_color, 1.6)

class CockpitCanopy extends Control:
	var _mix := 0.0

	func _ready() -> void:
		resized.connect(queue_redraw)

	func sync(amount: float) -> void:
		visible = amount > 0.001
		if visible and not is_equal_approx(_mix, amount):
			_mix = amount
			queue_redraw()

	func _draw() -> void:
		var shell := Color(0.021, 0.037, 0.056, 0.94 * _mix)
		var trim := Color(0.29, 0.45, 0.50, 0.78 * _mix)
		var small_side := minf(size.x, size.y * 2.0)
		var top_span := small_side * 0.116
		var pillar := small_side * 0.035
		for side in range(2):
			var edge_x := 0.0 if side == 0 else size.x
			var inward := 1.0 if side == 0 else -1.0
			var shoulder := Vector2(edge_x + inward * pillar, size.y * 0.25)
			var corner := Vector2(edge_x, size.y * 0.49)
			var roof := Vector2(edge_x + inward * top_span, 0.0)
			var bevel := Vector2(edge_x + inward * top_span * 0.66, size.y * 0.10)
			draw_colored_polygon(PackedVector2Array([Vector2(edge_x, 0.0), roof, bevel, shoulder, corner]), shell)
			draw_polyline(PackedVector2Array([roof, bevel, shoulder, corner]), trim, 2.0, true)
		var nose := PackedVector2Array([
			Vector2(0.0, size.y * 0.94), size * Vector2(0.24, 0.965), size * Vector2(0.45, 0.936),
			size * Vector2(0.55, 0.936), size * Vector2(0.76, 0.965), size * Vector2(1.0, 0.94),
		])
		draw_polyline(nose, trim, 2.0, true)
		nose.append(size)
		nose.append(Vector2(0.0, size.y))
		draw_colored_polygon(nose, shell)

var camera: Camera3D
var classic_console := false
var _camera_director := FlightCamera.new()
var _preferred_camera_mode := FlightCamera.Mode.EXTERIOR
var _turret_camera_allowed := false
var _turret_wide_hull := false
var _turret_mounts := 0
var _model_mounts := -1
var _turret_mount_points: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _aft_mount_point := Vector3.ZERO
var _exterior_position := Vector3.ZERO
var _cockpit_canopy: CockpitCanopy
var _ship: Node3D
var _outpost_view := SurfaceOutpostView.new()
var _ship_hull_id := ShipSystems.STARTER_HULL
var _landing_gear: Node3D
var _gear_struts: Array[MeshInstance3D] = []
var _gear_joints: Array[Vector3] = []
var _gear_feet: Array[Vector3] = []
var _gear_pads: MultiMesh
var _gear_progress := -1.0
var _jets: Array[MeshInstance3D] = []
var _drive := DriveFinish.new()
var _lighting: Environment
var _sunlight: DirectionalLight3D
var _fill: DirectionalLight3D
var _sector: Node3D
var _system_id := -1
var _star_id := -1
var _gas_giant_id := -1
var _stars: MeshInstance3D
var _star: Node3D
var _stellar_views: Dictionary[int, Node3D] = {}
var _companion_id := -1
var _backdrop_planet: Node3D
var _backdrop_material: ShaderMaterial
var _backdrop_halo_material: ShaderMaterial
var _backdrop_ring_material: ShaderMaterial
var _gas_giant_views: Dictionary[int, Dictionary] = {}
var _backdrop_orbit_offset := Vector3.ZERO
var _backdrop_orbit_axis := Vector3.UP
var _mining_rig: Node3D
var _fragment_views: Dictionary[int, MeshInstance3D] = {}
var _cargo_pod_views: Dictionary[int, Node3D] = {}
var _processor_view: Node3D
var _fragment_meshes: Dictionary[String, ArrayMesh] = {}
var _fragment_paints: Dictionary[String, ShaderMaterial] = {}
var _mining_beam: Node3D
var _mining_beam_halo: MeshInstance3D
var _mining_impact: MeshInstance3D
var _cargo_tractor_beam: Node3D
var _cargo_tractor_halo: MeshInstance3D
var _combat_projectile: Node3D
var _combat_projectile_trail: MeshInstance3D
var _player_missile: Node3D
var _player_decoy: Node3D
var _pulse_wave: Node3D
var _pulse_wave_paint: StandardMaterial3D
var _escape_capsule: Node3D
var _escape_fighter: Node3D
var _escape_wreck: Node3D
var _traffic: Node3D
var _atmosphere: Node3D
var _hyper_transit: HyperTransitOverlay
var _surface_guide: MeshInstance3D
var _surface_guide_paint: StandardMaterial3D
var _surface_guide_site := -1
var _surface_guide_point := Vector3.INF
var _surface_guide_normal := Vector3.ZERO
var _navigation_corridor: MeshInstance3D
var _surface_views: Dictionary[int, Node3D] = {}
var _flyby_id := -1
var _stations: Dictionary[int, Node3D] = {}
var _thargoid_shells: Dictionary[int, ThargoidStation] = {}
# Reuse identical unpainted port parts within this system. Materials, lights,
# shutters and orbital transforms remain independent per port.
var _cylinders: Dictionary[Vector4, CylinderMesh] = {}
var _rings: Dictionary[Vector3, TorusMesh] = {}
var _dock_hatches: Dictionary[int, DockHatch] = {}
var _approaches: Dictionary[int, Node3D] = {}
var _gate_materials: Dictionary[int, StandardMaterial3D] = {}
var _last_position := Vector3.INF
var _last_berth := -1
var _last_landed_basis := Basis.IDENTITY
var _departure_view_port := -1
var _camera_up := Vector3.UP
var _visual_profile := 1
var _ship_fittings: Array[Node3D] = []
var _sector_fittings: Array[Node3D] = []
var _ship_finishes: Array[ShaderMaterial] = []
var _sector_finishes: Array[ShaderMaterial] = []

func build() -> void:
	if is_instance_valid(camera):
		return
	var space := WorldEnvironment.new()
	_lighting = Environment.new()
	_lighting.background_mode = Environment.BG_COLOR
	_lighting.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_lighting.ambient_light_energy = 0.44
	space.environment = _lighting
	add_child(space)

	_sunlight = DirectionalLight3D.new()
	_sunlight.light_energy = 1.22
	_sunlight.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_sunlight.directional_shadow_split_1 = 0.22
	_sunlight.directional_shadow_blend_splits = true
	_sunlight.directional_shadow_max_distance = 96.0
	_sunlight.shadow_normal_bias = 0.85
	add_child(_sunlight)
	_fill = DirectionalLight3D.new()
	_fill.light_energy = 0.0
	add_child(_fill)

	_build_ship_model(_ship_hull_id)
	_outpost_view.name = "SurfaceOutpost"
	add_child(_outpost_view)
	_mining_rig = MiningRigView.new()
	add_child(_mining_rig)
	_build_mining_pulse()
	_build_cargo_tractor()
	_build_combat_projectile()
	_build_player_ordnance()
	_build_emergency_models()
	_traffic = TrafficView.new()
	add_child(_traffic)
	_traffic.set_visual_profile(_visual_profile)
	_atmosphere = AtmosphereView.new()
	add_child(_atmosphere)
	_surface_guide_paint = _light(Color("#edb36c"))
	_surface_guide_paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	_surface_guide = _mesh(self, ArrayMesh.new(), _surface_guide_paint, Vector3.ZERO)
	_surface_guide.hide()
	_build_navigation_corridor()
	camera = Camera3D.new()
	camera.fov = 67.0
	camera.near = 0.2
	camera.far = 8000.0
	add_child(camera)
	camera.make_current()
	var transit_layer := CanvasLayer.new()
	transit_layer.layer = 0
	add_child(transit_layer)
	_cockpit_canopy = CockpitCanopy.new()
	_cockpit_canopy.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transit_layer.add_child(_cockpit_canopy)
	_cockpit_canopy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cockpit_canopy.hide()
	_hyper_transit = HyperTransitOverlay.new()
	_hyper_transit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	transit_layer.add_child(_hyper_transit)
	_hyper_transit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hyper_transit.hide()
	set_visual_profile(_visual_profile)


func _load_sector(id: int) -> void:
	if is_instance_valid(_sector):
		remove_child(_sector)
		_sector.queue_free()
	_stations.clear()
	_thargoid_shells.clear()
	_cylinders.clear()
	_rings.clear()
	_dock_hatches.clear()
	_approaches.clear()
	_gate_materials.clear()
	_surface_views.clear()
	_flyby_id = -1
	_stellar_views.clear()
	_gas_giant_views.clear()
	_fragment_views.clear()
	_cargo_pod_views.clear()
	_sector_fittings.clear()
	_sector_finishes.clear()
	_system_id = id
	_star_id = Catalog.star_for(id)
	_gas_giant_id = Catalog.gas_giant_for(id)
	camera.far = 400000.0 if Catalog.has_dos_system(id) else (16000.0 if Catalog.system(id).has("companion_planet") else 8000.0)
	_backdrop_planet = null
	_backdrop_material = null
	_backdrop_halo_material = null
	_backdrop_ring_material = null
	var local_stars := Catalog.stars_for(id)
	_companion_id = int(local_stars[1]) if local_stars.size() > 1 else -1
	_last_position = Vector3.INF
	_departure_view_port = -1

	var cool := id == Catalog.VELAR_SYSTEM
	var fringe := id == Catalog.FRINGE_SYSTEM
	_lighting.background_color = Color("#07091a") if cool else Color("#050910")
	_lighting.ambient_light_color = Color("#a0b7e1") if cool else Color("#a6bbc9")
	_sunlight.light_color = Color("#b6dbff") if cool else Color("#ffefd9")
	_fill.light_specular = 1.0 if _companion_id >= 0 else 0.30
	if fringe:
		_lighting.background_color = Color("#091511")
		_lighting.ambient_light_color = Color("#a1b9ad")
		_sunlight.light_color = Color("#ffe3ad")
	if Catalog.is_generated_system(id):
		_sunlight.light_color = Color.WHITE.lerp(Catalog.site(_star_id).accent, 0.50)

	_sector = Node3D.new()
	add_child(_sector)
	_build_stars(cool, fringe)
	for site_id: int in Catalog.gas_giants_for(id):
		_gas_giant_views[site_id] = _build_gas_giant(cool, fringe, site_id)
	if _gas_giant_id >= 0:
		_set_backdrop(_gas_giant_views[_gas_giant_id])
	elif id < Catalog.SYSTEM_COUNT and _companion_id < 0:
		_set_backdrop(_build_gas_giant(cool, fringe, -1))
	for site_id: int in local_stars:
		var site := Catalog.site(site_id)
		var star := StarView.new()
		star.name = "Star_%d" % site_id
		_sector.add_child(star)
		star.set_visual_profile(_visual_profile)
		star.setup(site, Catalog.SCOOP_INNER, Catalog.SCOOP_OUTER, bool(site.get("cool_star", cool)))
		_stellar_views[site_id] = star
	_star = _stellar_views[_star_id]
	if _companion_id >= 0:
		_sunlight.light_color = Color.WHITE.lerp(Catalog.site(_star_id).accent, 0.48)
		_fill.light_color = Color.WHITE.lerp(Catalog.site(_companion_id).accent, 0.50)

	for site_id: int in Catalog.ports_for(id):
		var site := Catalog.site(site_id)
		var station := Node3D.new()
		_sector.add_child(station)
		_stations[site_id] = station
		if Ground.is_port(site_id):
			var enclosed := Ground.is_hangar(site_id)
			station.name = "GroundPort_%d" % site_id
			_build_ground_port(station, enclosed, site.accent)
			if enclosed:
				_dock_hatches[site_id] = _build_dock_hatch(station, true)
		elif StationHull.form_for(site_id) == StationHull.Form.THARGOID:
			station.name = "Hive_%d" % site_id
			var shell := ThargoidStation.new()
			station.add_child(shell)
			_thargoid_shells[site_id] = shell
			_sector_finishes.append(shell.paint)
			_dock_hatches[site_id] = _build_dock_hatch(station, false, true)
		else:
			station.name = "OrbitalPort_%d" % site_id
			_build_station(station, site_id, site.accent)
			_dock_hatches[site_id] = _build_dock_hatch(station)
			StationDetail.install(station, _dock_hatches[site_id], StationHull.form_for(site_id), _sector_fittings)
		var approach := Node3D.new()
		_sector.add_child(approach)
		_approaches[site_id] = approach
		_gate_materials[site_id] = _build_approach(approach)
	for site_id: int in Catalog.mines_for(id):
		_add_surface_view(site_id)
	set_visual_profile(_visual_profile)


func _add_surface_view(site_id: int) -> void:
	var body := AsteroidView.new()
	_sector.add_child(body)
	body.set_visual_profile(_visual_profile)
	body.build(Catalog.site(site_id), site_id, Catalog.mines_for(_system_id).size() > 8)
	_surface_views[site_id] = body


func _sync_flyby(site_id: int) -> void:
	if site_id == _flyby_id:
		return
	if _flyby_id >= 0:
		var previous := _surface_views[_flyby_id]
		_surface_views.erase(_flyby_id)
		_sector.remove_child(previous)
		previous.queue_free()
	_flyby_id = site_id
	if _flyby_id >= 0:
		_add_surface_view(_flyby_id)


func set_visual_profile(profile: int) -> void:
	_visual_profile = clampi(profile, 0, 2)
	_drive.plume.set_shader_parameter("detail", _visual_profile > 0)
	if is_instance_valid(_sunlight):
		_sunlight.shadow_enabled = _visual_profile == 2
	for fittings in [_ship_fittings, _sector_fittings]:
		for item: Node3D in fittings:
			item.visible = _visual_profile >= int(item.get_meta("minimum_profile"))
	for finishes in [_ship_finishes, _sector_finishes]:
		for finish: ShaderMaterial in finishes:
			finish.set_shader_parameter("finish_quality", _visual_profile)
	for finish: ShaderMaterial in _fragment_paints.values():
		finish.set_shader_parameter("detail_quality", _visual_profile)
	if is_instance_valid(_mining_beam_halo):
		_mining_beam_halo.visible = _visual_profile > 0
	if is_instance_valid(_cargo_tractor_halo):
		_cargo_tractor_halo.visible = _visual_profile > 0
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter("cloud_quality", _visual_profile)
		_set_gas_mesh_profile(_backdrop_planet)
	for giant: Dictionary in _gas_giant_views.values():
		giant.material.set_shader_parameter("cloud_quality", _visual_profile)
		_set_gas_mesh_profile(giant.planet)
	# A profile also applies to every newly loaded surface, star and NPC.
	for body: Node3D in _surface_views.values():
		body.set_visual_profile(_visual_profile)
	for star: Node3D in _stellar_views.values():
		star.set_visual_profile(_visual_profile)
	if is_instance_valid(_traffic):
		_traffic.set_visual_profile(_visual_profile)
	if is_instance_valid(_atmosphere):
		_atmosphere.set_visual_profile(_visual_profile)
	if is_instance_valid(_hyper_transit):
		_hyper_transit.set_profile(_visual_profile)


func _set_gas_mesh_profile(planet: Node3D) -> void:
	if not is_instance_valid(planet) or planet.get_child_count() == 0:
		return
	var globe: SphereMesh = planet.get_child(0).mesh
	var segments: int = [48, 80, 128][_visual_profile]
	var rings: int = [24, 40, 64][_visual_profile]
	# One unchanged spherical surface throughout each approach. Tessellation
	# changes only on an explicit quality selection, with no flight-distance pop.
	if globe.radial_segments != segments:
		globe.radial_segments = segments
	if globe.rings != rings:
		globe.rings = rings


func select_camera_mode(mode: int) -> bool:
	if mode < 0 or mode >= FlightCamera.MODE_KEYS.size() or mode == _preferred_camera_mode:
		return false
	if FlightCamera.is_gun_view(mode) and not _gun_view_installed(mode):
		return false
	_preferred_camera_mode = mode
	if mode == FlightCamera.Mode.ORBIT:
		_camera_director.reset_orbit()
	elif FlightCamera.is_turret(mode):
		_camera_director.reset_turret(mode)
	return true


func preferred_camera_mode() -> int:
	return _preferred_camera_mode


func drag_orbit_camera(relative: Vector2) -> void:
	if _camera_director.mode == FlightCamera.Mode.ORBIT:
		_camera_director.drag_orbit(relative)


func drag_turret_camera(relative: Vector2) -> void:
	if _turret_camera_allowed and FlightCamera.turret_installed(_preferred_camera_mode, _turret_mounts) \
			and _camera_director.mode == _preferred_camera_mode:
		_camera_director.drag_turret(relative, _preferred_camera_mode)


func turret_weapon_pose(ship: Transform3D) -> Transform3D:
	# Read the latest aim, not the previous rendered camera. The caller supplies
	# the current physics pose so held fire cannot inherit a stale ship tick.
	return ship * _camera_director.turret_local_pose(_preferred_camera_mode, _turret_wide_hull, _turret_mount_point(_preferred_camera_mode))


func turret_ready(actual_hull_id := "") -> bool:
	return FlightCamera.is_turret(_preferred_camera_mode) and _gun_view_ready(actual_hull_id)


func aft_weapon_pose(ship: Transform3D) -> Transform3D:
	return ship * FlightCamera.aft_local_pose(_aft_mount_point)


func aft_gun_ready(actual_hull_id := "") -> bool:
	return _preferred_camera_mode == FlightCamera.Mode.AFT_GUN and _gun_view_ready(actual_hull_id)


func _gun_view_ready(actual_hull_id: String) -> bool:
	return (actual_hull_id.is_empty() or actual_hull_id == _ship_hull_id) and _turret_camera_allowed \
		and _gun_view_installed(_preferred_camera_mode) \
		and _camera_director.mode == _preferred_camera_mode and not _camera_director.transitioning()


func _gun_view_installed(mode: int) -> bool:
	return _aft_mount_point != Vector3.ZERO if mode == FlightCamera.Mode.AFT_GUN else FlightCamera.turret_installed(mode, _turret_mounts)


func _turret_mount_point(mode: int) -> Vector3:
	return _turret_mount_points[mode - FlightCamera.Mode.TURRET_TOP] if FlightCamera.is_turret(mode) else Vector3.ZERO


func shows_forward_aim() -> bool:
	return _camera_director.shows_forward_aim()


func set_navigation_corridor(guide: Dictionary) -> void:
	_navigation_corridor.visible = not guide.is_empty()
	if guide.is_empty():
		return
	var start: Vector3 = guide.start
	var path: Vector3 = guide.end - start
	var axis := path.normalized()
	var up := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var width: float = guide.half_width
	var frame := Basis.looking_at(-axis, up).scaled_local(Vector3(width, width, path.length()))
	_navigation_corridor.transform = Transform3D(frame, start)


func sync(sim: RefCounted, delta: float, eva: Dictionary = {}, outpost: Dictionary = {}) -> void:
	if not is_instance_valid(camera):
		build()
	if _system_id != int(sim.system_id):
		_load_sector(sim.system_id)
	_sync_flyby(int(sim.local_flyby()))
	var jump_status: Dictionary = sim.jump_progress_status()
	var transit := bool(jump_status.is_transit)
	_hyper_transit.sync(transit, float(jump_status.progress))
	_sector.visible = not transit
	_traffic.visible = not transit
	_atmosphere.visible = not transit
	var hull_id := str(sim.ship.hull_id)
	var hull_profile: Dictionary = ShipSystems.HULLS.get(hull_id, {})
	var mounts: int = sim.ship.gun_mounts()
	if hull_id != _ship_hull_id or mounts != _model_mounts:
		_build_ship_model(hull_id, mounts)
		set_visual_profile(_visual_profile)
		if FlightCamera.is_gun_view(_preferred_camera_mode):
			if not _gun_view_installed(_preferred_camera_mode):
				_preferred_camera_mode = FlightCamera.Mode.EXTERIOR
			elif FlightCamera.is_turret(_preferred_camera_mode):
				_camera_director.reset_turret(_preferred_camera_mode)
	var position_now: Vector3 = sim.position
	var docked := int(sim.docked) >= 0
	var surface_id := int(sim.landed_site)
	var landed := surface_id >= 0
	var settled := docked or landed
	var escape: Dictionary = sim.escape_status()
	var in_escape: bool = escape.active
	var berth := int(sim.docked) if docked else surface_id
	var ground_berth := docked and Ground.is_port(berth)
	var body_attached := landed or ground_berth
	var ship_orientation: Basis = sim.attitude()
	var heading := Basis.IDENTITY if docked and not ground_berth else ship_orientation
	var epoch := float(sim.orbit_time)
	var remote_rig: Dictionary = sim.remote_rig_status()
	var rig_deployed := bool(remote_rig.active)
	var rig_in_view := false
	if rig_deployed and bool(remote_rig.same_system):
		var rig_point: Vector3 = remote_rig.point
		rig_in_view = position_now.distance_squared_to(rig_point) <= REMOTE_RIG_VIEW_DISTANCE * REMOTE_RIG_VIEW_DISTANCE
	var departure: Dictionary = sim.departure_status()
	if docked:
		_departure_view_port = int(departure.port) if departure.phase == "transit" else -1
	elif landed:
		_departure_view_port = -1
	elif Ground.is_port(_last_berth) and not Ground.is_hangar(_last_berth):
		_departure_view_port = _last_berth
	_ship.position = position_now
	_ship.basis = ship_orientation
	_sync_landing_gear(sim.gear_extension)
	for site_id: int in _surface_views:
		var body := _surface_views[site_id]
		body.position = sim.target_position(site_id)
		body.basis = Terrain.spin_basis(site_id, epoch)
		var field_direction: Vector3 = sim.landing_direction if site_id == surface_id else Vector3.ZERO
		if rig_in_view and site_id == int(remote_rig.site):
			field_direction = remote_rig.direction
		body.sync(position_now, site_id == int(sim.target), not settled, field_direction)
	var thrust := clampf(float(sim.throttle), 0.0, 1.0)
	var show_jet := _drive.sync(delta, not settled and not in_escape, transit, thrust, sim.boost)
	var plume_length := 1.35 if transit else (0.45 + thrust * 0.85) * (1.45 if sim.boost else 1.0)
	for jet: MeshInstance3D in _jets:
		jet.visible = show_jet
		var rest: Vector3 = jet.get_meta("rest_scale")
		jet.scale = rest * Vector3(1.0, plume_length, 1.0)

	var camera_offset := BERTH_CAMERA_OFFSET if docked else Vector3(0.0, 3.4, 10.5)
	var focal_offset := BERTH_CAMERA_FOCUS if docked else Vector3(0.0, 2.0, -30.0)
	if not settled:
		camera_offset = hull_profile.get("chase", camera_offset)
		if classic_console:
			# Keep the hull above the DOS scanlines without moving the cockpit sight.
			camera_offset.y *= 0.70
			focal_offset.y -= 1.0
	var up := heading.y
	if ground_berth:
		camera_offset = GROUND_CAMERA_OFFSET
		focal_offset = GROUND_CAMERA_FOCUS
	elif landed:
		camera_offset = Vector3(-8.4, -13.5, 12.5)
		focal_offset = Vector3(2.8, 2.0, -3.2)
		up = heading.z
	var desired := position_now + heading * camera_offset
	var chase_weight := 1.0
	var departure_frame := Basis.IDENTITY
	var ground_departure := Ground.is_port(_departure_view_port)
	if _departure_view_port >= 0:
		var axis: Vector3 = sim.station_axis(_departure_view_port)
		var opening: Vector3 = sim.dock_hatch_position(_departure_view_port)
		if ground_departure and not Ground.is_hangar(_departure_view_port):
			opening = sim.docking_position(_departure_view_port)
		var from_hatch := position_now - opening
		var ahead := from_hatch.dot(axis)
		if not docked and (ahead < 0.0 or ahead >= DEPARTURE_CAMERA_BLEND_END or from_hatch.slide(axis).length_squared() >= 576.0):
			_departure_view_port = -1
		else:
			var up_axis := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
			departure_frame = Ground.basis(_departure_view_port, epoch) if ground_departure else Basis.looking_at(-axis, up_axis)
			chase_weight = 0.0 if docked else smoothstep(DEPARTURE_CAMERA_BLEND_START, DEPARTURE_CAMERA_BLEND_END, ahead)
			# The ordinary chase offset places the camera behind the ship, inside the hatch just after release.
			var departure_offset := GROUND_CAMERA_OFFSET if ground_departure else BERTH_CAMERA_OFFSET
			desired = (position_now + departure_frame * departure_offset).lerp(desired, chase_weight)
			var camera_rotation := departure_frame.get_rotation_quaternion().slerp(heading.get_rotation_quaternion(), chase_weight)
			up = Basis(camera_rotation).y
	var cut := not _last_position.is_finite()
	if not cut:
		cut = position_now.distance_squared_to(_last_position) > 144.0
	var jump := delta <= 0.0 or cut
	var blend := 1.0 - exp(-delta * 14.0)
	var camera_start := _exterior_position
	if not jump and settled and berth == _last_berth:
		if body_attached:
			var ground_turn := ship_orientation * _last_landed_basis.transposed()
			camera_start = position_now + ground_turn * (camera_start - _last_position)
			_camera_up = ground_turn * _camera_up
		else:
			camera_start += position_now - _last_position
	var chase_origin := desired if jump else camera_start.lerp(desired, blend)
	_exterior_position = _surface_safe_camera(chase_origin, sim)
	if not settled:
		var close_follow := smoothstep(0.0, 7.0, _exterior_position.distance_to(chase_origin))
		focal_offset = focal_offset.lerp(Vector3(0.0, 0.4, -2.5), close_follow)
	var focal_direction := heading * focal_offset
	if chase_weight < 1.0:
		var travel := float(departure.progress) if docked else 1.0
		var dock_focus := GROUND_CAMERA_FOCUS if ground_departure else BERTH_CAMERA_FOCUS.lerp(Vector3(0.0, 0.0, -7.5), travel)
		focal_direction = (departure_frame * dock_focus).lerp(focal_direction, chase_weight)
	var look_target := position_now + focal_direction
	var sight := (look_target - _exterior_position).normalized()
	var blended_up := _camera_up.lerp(up, blend).normalized()
	_camera_up = up if jump or blended_up.is_zero_approx() else blended_up
	if absf(sight.dot(_camera_up)) > 0.995:
		_camera_up = up if absf(sight.dot(up)) < 0.995 else heading.x
	var exterior := Transform3D(Basis.looking_at(sight, _camera_up), _exterior_position)
	var freighter := bool(hull_profile.get("wide_camera", false))
	# Keep the established framing during the automatic berth operation.
	var forced_exterior := settled or transit or in_escape
	_turret_camera_allowed = not forced_exterior
	_turret_wide_hull = freighter
	var previous_mode: int = _camera_director.mode
	var missile_camera: Dictionary = sim.missile_camera_record() if _preferred_camera_mode == FlightCamera.Mode.MISSILE else {}
	if _preferred_camera_mode == FlightCamera.Mode.MISSILE and missile_camera.is_empty():
		_preferred_camera_mode = FlightCamera.Mode.EXTERIOR
	var mode := FlightCamera.Mode.EXTERIOR if forced_exterior else _preferred_camera_mode
	var changed := _camera_director.select(mode)
	var special := Transform3D.IDENTITY
	if mode == FlightCamera.Mode.OBSERVER:
		var origin := _surface_safe_camera(position_now + heading * Vector3(-17, 9, 13), sim)
		special = _focused_shot(origin, position_now + heading * Vector3(0, 0, -3))
	elif mode == FlightCamera.Mode.ORBIT:
		var offset := _camera_director.orbit_offset(camera_offset.length())
		var origin := _surface_safe_camera(position_now + heading * offset, sim)
		var direction := origin.direction_to(position_now)
		var orbit_up := heading.x if absf(direction.dot(heading.y)) > 0.995 else heading.y
		special = Transform3D(Basis.looking_at(direction, orbit_up), origin)
	elif mode == FlightCamera.Mode.MISSILE:
		var missile_at: Vector3 = missile_camera.position
		var course: Vector3 = Vector3(missile_camera.velocity).normalized()
		var missile_basis := Basis.looking_at(course, Vector3.RIGHT if absf(course.y) > 0.95 else Vector3.UP)
		var origin := _surface_safe_camera(missile_at + missile_basis * Vector3(1.8, 2.7, 8.0), sim)
		special = _focused_shot(origin, missile_at + course * 8.0)
	var missile_cut := changed and (mode == FlightCamera.Mode.MISSILE or previous_mode == FlightCamera.Mode.MISSILE)
	var shot_cut := cut or missile_cut or (forced_exterior and _camera_director.transitioning())
	var weapon_mount := _aft_mount_point if mode == FlightCamera.Mode.AFT_GUN else _turret_mount_point(mode)
	camera.transform = _camera_director.sample(_ship.transform, exterior, delta, freighter, shot_cut, special, weapon_mount)
	camera.fov = _camera_director.field_of_view
	_ship.visible = not in_escape and _camera_director.shows_hull()
	_sync_escape_models(escape, position_now, heading)
	_cockpit_canopy.sync(_camera_director.cockpit_mix)
	if eva.get("active", false):
		var surface_frame: Basis = eva.basis
		var eye: Vector3 = Vector3(eva.position) + surface_frame.y * EVA_EYE_HEIGHT
		var forward: Vector3 = Vector3(eva.forward) - surface_frame.y * 0.075
		camera.transform = Transform3D(Basis.looking_at(forward.normalized(), surface_frame.y), eye)
		camera.fov = EVA_FOV
	_stars.position = camera.position
	for site_id: int in _stellar_views:
		var star := _stellar_views[site_id]
		star.position = sim.target_position(site_id)
		star.update_approach(camera.global_position, position_now, int(sim.target) == site_id and not settled, bool(sim.scoop_active_at(site_id)))
	var primary_strength := 1.45 if _companion_id < 0 else 1.10
	_update_stellar_light(_sunlight, _star.position, position_now, primary_strength)
	if _companion_id >= 0:
		# Keep the mobile light budget at two directionals, even in a cluster.
		if _stellar_views.size() > 2:
			_companion_id = StarView.dominant_source(_stellar_views, position_now, _star_id)
			_fill.light_color = Color.WHITE.lerp(Catalog.site(_companion_id).accent, 0.50)
		_update_stellar_light(_fill, _stellar_views[_companion_id].position, position_now, 0.65)
	for site_id: int in _gas_giant_views:
		var giant := _gas_giant_views[site_id]
		giant.planet.position = sim.target_position(site_id)
		_sync_gas_lighting(giant, epoch)
	if _gas_giant_id < 0 and _backdrop_planet != null:
		var backdrop_phase := TAU * fposmod(float(sim.orbit_time), BACKDROP_ORBIT_SECONDS) / BACKDROP_ORBIT_SECONDS
		_backdrop_planet.position = _star.position + _backdrop_orbit_offset.rotated(_backdrop_orbit_axis, backdrop_phase)
		_sync_gas_lighting({"planet": _backdrop_planet, "material": _backdrop_material,
			"halo": _backdrop_halo_material, "ring": _backdrop_ring_material}, epoch)
	if _companion_id < 0:
		_update_reflected_light(position_now)
	_last_position = position_now
	_last_berth = berth
	_last_landed_basis = ship_orientation if body_attached else Basis.IDENTITY

	var guidance: Dictionary = sim.docking_guidance()
	for site_id: int in _stations:
		var operational: bool = sim.station_operational(site_id)
		if _thargoid_shells.has(site_id):
			var level: int = sim.thargoid_level(site_id)
			operational = operational and level > 0
			_thargoid_shells[site_id].sync(level, epoch)
		var ground := Ground.is_port(site_id)
		var axis: Vector3 = sim.station_axis(site_id)
		var up_axis := Vector3.RIGHT if absf(axis.dot(Vector3.UP)) > 0.95 else Vector3.UP
		var station_frame := Ground.basis(site_id, epoch) if ground else Basis.looking_at(-axis, up_axis) * Basis(Vector3.BACK, sim.station_angle(site_id))
		var contact: Vector3 = sim.docking_position(site_id)
		_stations[site_id].visible = operational
		_stations[site_id].position = contact if ground else sim.target_position(site_id)
		_stations[site_id].basis = station_frame
		if _dock_hatches.has(site_id):
			var hatch := _dock_hatches[site_id]
			var hatch_position: Vector3 = sim.dock_hatch_position(site_id)
			hatch.position = station_frame.transposed() * (hatch_position - _stations[site_id].position)
			hatch.sync(sim.dock_access_status(site_id))
		var corridor_length: float = (sim.target_gate(site_id) - contact).dot(axis)
		_approaches[site_id].position = contact
		_approaches[site_id].basis = station_frame.scaled_local(Vector3(1.0, 1.0, corridor_length))
		_approaches[site_id].visible = operational and not settled and corridor_length > 0.0 \
			and int(guidance.port) == site_id and bool(guidance.near) and bool(guidance.in_front)
		_gate_materials[site_id].albedo_color = Color("#75eac0") if bool(guidance.get("ok", false)) else Color("#edb36c")
	_sync_surface_guide(sim, settled)
	_mining_rig.visible = rig_in_view or (not rig_deployed and _ship.visible)
	if rig_in_view:
		var rig_pose: Transform3D = sim.remote_rig_transform()
		var phase := MiningRig.DRILLING if bool(remote_rig.working) else MiningRig.READY
		_mining_rig.sync(rig_pose, rig_pose, phase, float(remote_rig.get("progress", 1.0)), float(sim.elapsed))
	elif not rig_deployed:
		var deposit: Transform3D = sim.surface_deposit() if landed else _ship.global_transform
		_mining_rig.sync(_ship.global_transform, deposit, int(sim.mining.phase) if landed else MiningRig.STOWED, sim.mining.progress(), float(sim.elapsed))
	_sync_fragments(sim.local_fragments(), position_now, float(sim.orbit_time))
	_outpost_view.sync({} if transit else outpost, _visual_profile)
	_sync_cargo_pods([] if transit else sim.local_cargo_pods(), position_now, epoch)
	_sync_surface_processor(sim, position_now, transit)
	_sync_mining_pulse({} if transit else sim.orbital_mining_beam())
	_sync_cargo_tractor({} if transit or settled or in_escape else sim.cargo_tractor_beam(), epoch)
	var combat_state: Dictionary = {} if transit or settled or in_escape else sim.combat_status()
	_sync_combat_projectile(combat_state)
	_sync_player_ordnance(combat_state)
	_traffic.sync(sim.traffic_contacts(), sim.combat_beams())
	_atmosphere.sync(sim, camera, settled, _stellar_views)
	# Compatibility supports ordinary distance fog; keep it local and subtle.
	# It never covers the CanvasLayer instruments and is absent outside air.
	var haze: Dictionary = _atmosphere.local_haze()
	_lighting.fog_enabled = bool(haze.get("inside", false))
	if _lighting.fog_enabled:
		var daylight := float(haze.daylight)
		var twilight := float(haze.twilight)
		_lighting.fog_light_color = haze.color.lerp(Color("#e39b72"), twilight * 0.45)
		_lighting.fog_light_energy = 0.12 + daylight * 0.43 + twilight * 0.13
		_lighting.fog_density = float(haze.density) * 0.0018
		_lighting.fog_sky_affect = 0.0


static func _focused_shot(origin: Vector3, focus: Vector3) -> Transform3D:
	var direction := origin.direction_to(focus)
	if direction.is_zero_approx():
		direction = Vector3.FORWARD
	var up := Vector3.RIGHT if absf(direction.y) > 0.95 else Vector3.UP
	return Transform3D(Basis.looking_at(direction, up), origin)


func _sync_fragments(fragments: Array, pilot_position: Vector3, epoch: float) -> void:
	var active_sites: Array[int] = []
	for fragment: Dictionary in fragments:
		var site := int(fragment.site)
		var resource := str(fragment.resource)
		var world: Vector3 = fragment.position
		active_sites.append(site)
		if not _fragment_views.has(site):
			var piece := _mesh(_sector, _fragment_shape(resource), _fragment_paint(resource), world)
			piece.name = "Fragment_%d" % site
			_fragment_views[site] = piece
		var piece := _fragment_views[site]
		piece.position = world
		piece.visible = pilot_position.distance_squared_to(world) <= FRAGMENT_VIEW_DISTANCE * FRAGMENT_VIEW_DISTANCE
		var turn := fposmod(epoch, 13.8) * (TAU / 13.8) + float(site) * 1.37
		piece.basis = Basis(FRAGMENT_ROLL_AXIS, turn)
	for site: int in _fragment_views.keys():
		if site in active_sites:
			continue
		var piece := _fragment_views[site]
		_sector.remove_child(piece)
		piece.queue_free()
		_fragment_views.erase(site)


func _sync_cargo_pods(pods: Array, pilot_position: Vector3, epoch: float) -> void:
	var present: Array[int] = []
	for pod: Dictionary in pods:
		var id := int(pod.id)
		var at: Vector3 = pod.position
		present.append(id)
		if not _cargo_pod_views.has(id):
			_cargo_pod_views[id] = _build_cargo_pod(id)
		var view := _cargo_pod_views[id]
		view.position = at
		view.basis = Basis(Vector3(1.0, 0.6, 0.2).normalized(), fposmod(epoch, 21.0) * TAU / 21.0 + float(id % 12))
		view.visible = at.distance_squared_to(pilot_position) <= FRAGMENT_VIEW_DISTANCE * FRAGMENT_VIEW_DISTANCE
	for id: int in _cargo_pod_views.keys():
		if id not in present:
			_cargo_pod_views[id].hide()
			_cargo_pod_views[id].queue_free()
			_cargo_pod_views.erase(id)


func _sync_surface_processor(sim: RefCounted, pilot_position: Vector3, transit: bool) -> void:
	var status: Dictionary = sim.processor_status()
	if transit or not status.same_system or pilot_position.distance_squared_to(status.point) > 400.0 * 400.0:
		if is_instance_valid(_processor_view):
			_processor_view.hide()
		return
	if not is_instance_valid(_processor_view) or _processor_view.get_parent() != _sector:
		_processor_view = Node3D.new()
		_processor_view.name = "SurfaceMedicalProcessor"
		_sector.add_child(_processor_view)
		_box_batch(_processor_view, _surface(Color("#324c57"), 0.62, 0.35), [
			[Vector3(0, 0, 0.9), Vector3(5.2, 3.1, 1.8)],
			[Vector3(0, 0, 2.15), Vector3(3.3, 2.2, 0.7)],
		])
		_box_batch(_processor_view, _light(Color("#f4da8f")), [
			[Vector3(0, -1.62, 1.0), Vector3(3.7, 0.1, 0.22)],
			[Vector3(0, 1.62, 1.0), Vector3(3.7, 0.1, 0.22)],
		])
	var anchor: Transform3D = sim.processor_transform()
	_processor_view.transform = anchor.translated_local(Vector3(6.0, 0.0, 0.0))
	_processor_view.show()


func _build_cargo_pod(id: int) -> Node3D:
	var pod := Node3D.new()
	pod.name = "CargoPod_%d" % id
	_sector.add_child(pod)
	var shell := BoxMesh.new()
	shell.size = Vector3(2.1, 1.8, 3.2)
	_mesh(pod, shell, _surface(Color("#b67a42"), 0.35, 0.56), Vector3.ZERO)
	_box_batch(pod, _surface(Color("#3a4a55"), 0.55, 0.4), [
		[Vector3(0.0, 0.0, -1.16), Vector3(2.24, 1.92, 0.24)],
		[Vector3(0.0, 0.0, 1.16), Vector3(2.24, 1.92, 0.24)],
	])
	_box_batch(pod, _light(Color("#81eadb")), [
		[Vector3(0.0, 0.0, -1.64), Vector3(0.84, 0.20, 0.08)],
		[Vector3(0.0, 0.0, 1.64), Vector3(0.84, 0.20, 0.08)],
	])
	return pod


func _fragment_shape(resource: String) -> ArrayMesh:
	if _fragment_meshes.has(resource):
		return _fragment_meshes[resource]
	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	var edges := PackedVector3Array([
		Vector3(1.53, 0.03, 0.10), Vector3(0.76, 0.12, 1.07), Vector3(-0.73, -0.10, 1.25),
		Vector3(-1.40, 0.19, 0.24), Vector3(-0.81, -0.12, -1.05), Vector3(0.54, 0.27, -1.29),
	])
	var top := Vector3(0.33, 1.24, 0.29)
	var base := Vector3(-0.18, -0.83, -0.31)
	if resource != "ore":
		for index in range(edges.size()):
			edges[index] *= Vector3(0.74, 1.0, 0.86)
		top.y = 1.62
		base.y = -1.28
	for index in range(edges.size()):
		var following := (index + 1) % edges.size()
		var left := float(index) / edges.size()
		var right := float(index + 1) / edges.size()
		var middle := (left + right) * 0.5
		_facet(geometry, top, edges[index], edges[following], Vector2(middle, 0.0), Vector2(left, 0.5), Vector2(right, 0.5))
		_facet(geometry, base, edges[following], edges[index], Vector2(middle, 1.0), Vector2(right, 0.5), Vector2(left, 0.5))
	var mesh := geometry.commit()
	_fragment_meshes[resource] = mesh
	return mesh


func _fragment_paint(resource: String) -> ShaderMaterial:
	if _fragment_paints.has(resource):
		return _fragment_paints[resource]
	if _fragment_shader == null:
		_fragment_shader = Shader.new()
		_fragment_shader.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform vec4 mineral_tint : source_color;
uniform sampler2D mineral_data : filter_linear_mipmap, repeat_enable;
uniform float roughness_base;
uniform float metal_base;
uniform int detail_quality;

void fragment() {
	vec3 color = mineral_tint.rgb;
	float roughness = roughness_base;
	if (detail_quality > 0) {
		vec3 texel = texture(mineral_data, UV * vec2(3.5, 1.5)).rgb;
		color *= mix(0.62, 1.42, texel.r);
		color = mix(color, mineral_tint.rgb * 1.65, smoothstep(0.65, 0.86, texel.g) * 0.30);
		roughness += (texel.b - 0.5) * 0.22;
	}
	ALBEDO = color;
	ROUGHNESS = clamp(roughness, 0.18, 0.95);
	METALLIC = metal_base;
	EMISSION = color * 0.22;
}
"""
	var paint := ShaderMaterial.new()
	paint.shader = _fragment_shader
	var finish: Array = FRAGMENT_FINISH.get(resource, FRAGMENT_FINISH.ore)
	paint.set_shader_parameter("mineral_tint", finish[0])
	paint.set_shader_parameter("roughness_base", finish[1])
	paint.set_shader_parameter("metal_base", finish[2])
	paint.set_shader_parameter("mineral_data", load("res://assets/materials/rock_ice.png" if resource == "ice" else "res://assets/materials/rock_basalt.png"))
	paint.set_shader_parameter("detail_quality", _visual_profile)
	_fragment_paints[resource] = paint
	return paint


func _build_mining_pulse() -> void:
	_mining_beam = Node3D.new()
	_mining_beam.name = "MiningPulse"
	add_child(_mining_beam)
	_cylinder(_mining_beam, _light(Color("#fff0b5")), Vector3.ZERO, 0.24, 0.24, 1.0, 6)
	var glow := _light(Color(1.0, 0.66, 0.16, 0.38))
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mining_beam_halo = _cylinder(_mining_beam, glow, Vector3.ZERO, 0.49, 0.49, 1.0, 6)
	_mining_beam.hide()
	var flash := SphereMesh.new()
	flash.radius = 0.9
	flash.height = 1.8
	flash.radial_segments = 7
	flash.rings = 4
	_mining_impact = _mesh(self, flash, glow, Vector3.ZERO)
	_mining_impact.hide()


func _sync_mining_pulse(shot: Dictionary) -> void:
	_mining_beam.hide()
	_mining_impact.hide()
	if shot.is_empty() or float(shot.remaining) <= 0.0:
		return
	var fade := lerpf(0.18, 1.0, smoothstep(0.0, 0.11, float(shot.remaining)))
	if not _place_beam(_mining_beam, shot.start, shot.end, fade):
		return
	_mining_impact.position = shot.end
	_mining_impact.scale = Vector3.ONE * fade
	_mining_impact.visible = _visual_profile > 0


func _build_cargo_tractor() -> void:
	_cargo_tractor_beam = Node3D.new()
	_cargo_tractor_beam.name = "CargoTractor"
	add_child(_cargo_tractor_beam)
	_cylinder(_cargo_tractor_beam, _light(Color("#95eaff")), Vector3.ZERO, 0.23, 0.12, 1.0, 6)
	var glow := _light(Color(0.17, 0.78, 1.0, 0.42))
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cargo_tractor_halo = _cylinder(_cargo_tractor_beam, glow, Vector3.ZERO, 0.75, 0.31, 1.0, 6)
	_cargo_tractor_beam.hide()


func _sync_cargo_tractor(shot: Dictionary, epoch: float) -> void:
	_cargo_tractor_beam.hide()
	if shot.is_empty():
		return
	var remaining := float(shot.until) - epoch
	if remaining > 0.0:
		var fade := lerpf(0.15, 1.0, smoothstep(0.0, 0.16, remaining))
		_place_beam(_cargo_tractor_beam, shot.start, shot.end, fade)


func _place_beam(beam: Node3D, start: Vector3, finish: Vector3, width: float) -> bool:
	var offset := finish - start
	var distance := offset.length()
	if not is_finite(distance) or distance < 0.1:
		return false
	var direction := offset / distance
	var up := Vector3.RIGHT if absf(direction.y) > 0.97 else Vector3.UP
	beam.position = (start + finish) * 0.5
	beam.basis = Basis.looking_at(direction, up).scaled_local(Vector3(width, width, distance))
	beam.show()
	return true


func _build_combat_projectile() -> void:
	_combat_projectile = Node3D.new()
	_combat_projectile.name = "CombatProjectile"
	add_child(_combat_projectile)
	var body := CapsuleMesh.new()
	body.radius = 0.43
	body.height = 2.18
	body.radial_segments = 10
	body.rings = 4
	var shell := _mesh(_combat_projectile, body, _light(Color("#ffd199")), Vector3.ZERO)
	shell.rotation_degrees.x = 90.0
	var glow := _light(Color(1.0, 0.34, 0.17, 0.60))
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_combat_projectile_trail = _cylinder(_combat_projectile, glow, Vector3(0.0, 0.0, 3.24), 0.02, 0.62, 4.3, 8)
	_combat_projectile.hide()


func _sync_combat_projectile(status: Dictionary) -> void:
	_combat_projectile.visible = bool(status.get("projectile", false))
	if not _combat_projectile.visible:
		return
	var position_now: Vector3 = status.position
	var velocity: Vector3 = status.velocity
	if not position_now.is_finite() or not velocity.is_finite():
		_combat_projectile.hide()
		return
	var direction := Vector3.FORWARD if velocity.is_zero_approx() else velocity.normalized()
	var up := Vector3.RIGHT if absf(direction.y) > 0.97 else Vector3.UP
	_combat_projectile.position = position_now
	_combat_projectile.basis = Basis.looking_at(direction, up)
	var exhaust_scale := clampf(velocity.length() / 48.0, 0.65, 1.7)
	_combat_projectile_trail.scale.y = exhaust_scale
	_combat_projectile_trail.position.z = 1.09 + 2.15 * exhaust_scale


func _build_player_ordnance() -> void:
	_player_missile = Node3D.new()
	_player_missile.name = "PlayerMissile"
	add_child(_player_missile)
	var missile := CapsuleMesh.new()
	missile.radius = 0.54
	missile.height = 2.8
	missile.radial_segments = 8
	missile.rings = 4
	var shell := _mesh(_player_missile, missile, _light(Color("#d7fbff")), Vector3.ZERO)
	shell.rotation.x = PI * 0.5
	var exhaust := _light(Color(0.24, 0.79, 1.0, 0.70))
	exhaust.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	exhaust.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_cylinder(_player_missile, exhaust, Vector3(0, 0, 4.2), 0.04, 0.90, 5.8, 8)
	_player_missile.hide()

	_player_decoy = Node3D.new()
	_player_decoy.name = "PlayerDecoy"
	add_child(_player_decoy)
	var core := SphereMesh.new()
	core.radius = 0.88
	core.height = 1.76
	core.radial_segments = 8
	core.rings = 4
	_mesh(_player_decoy, core, _light(Color("#ffe6a0")), Vector3.ZERO)
	_ring(_player_decoy, _light(Color("#d09cfb")), Vector3.ZERO, 1.50, 0.19, 12)
	_player_decoy.hide()
	_pulse_wave = Node3D.new()
	add_child(_pulse_wave)
	_pulse_wave_paint = _light(Color(0.37, 0.88, 1.0, 0.55))
	_pulse_wave_paint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_pulse_wave_paint.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ring(_pulse_wave, _pulse_wave_paint, Vector3.ZERO, 1.0, 0.014, 24)
	var tilted := Node3D.new()
	tilted.rotation.x = PI * 0.5
	_pulse_wave.add_child(tilted)
	_ring(tilted, _pulse_wave_paint, Vector3.ZERO, 1.0, 0.010, 24)
	_pulse_wave.hide()


func _sync_player_ordnance(status: Dictionary) -> void:
	var launcher: Dictionary = status.get("missile", {})
	var decoy: Dictionary = status.get("decoy", {})
	_place_ordnance(_player_missile, launcher.get("projectile", {}))
	_place_ordnance(_player_decoy, decoy if decoy.get("active", false) else {})
	var pulse: Dictionary = status.get("pulse", {})
	_pulse_wave.visible = bool(pulse.get("active", false))
	if _pulse_wave.visible:
		_pulse_wave.position = pulse.position
		_pulse_wave.scale = Vector3.ONE * maxf(0.1, pulse.radius)
		var tint := _pulse_wave_paint.albedo_color
		tint.a = lerpf(0.66, 0.05, clampf(pulse.progress, 0.0, 1.0))
		_pulse_wave_paint.albedo_color = tint


func _build_emergency_models() -> void:
	_escape_capsule = Node3D.new()
	_escape_capsule.name = "EscapeCapsule"
	add_child(_escape_capsule)
	var capsule_paint := _surface(Color("9eacb0"), 0.48, 0.49)
	_cylinder(_escape_capsule, capsule_paint, Vector3.ZERO, 1.0, 0.72, 3.0, 8)
	var bezel := _light(Color("69cbce"))
	_ring(_escape_capsule, bezel, Vector3(0, 0, -0.71), 0.88, 0.13, 14)
	_ring(_escape_capsule, _light(Color("efb979")), Vector3(0, 0, 0.92), 0.92, 0.15, 14)
	_escape_capsule.hide()
	_escape_fighter = Node3D.new()
	_escape_fighter.name = "StowMasterFighter"
	add_child(_escape_fighter)
	_sectioned_shell(_escape_fighter, capsule_paint, [Vector3(-1.9, 0.07, 0.06), Vector3(-0.2, 0.6, 0.35),
		Vector3(1.05, 0.5, 0.26)], Vector3.ZERO)
	_box_batch(_escape_fighter, bezel, [
		[Vector3(0, -0.02, 0.2), Vector3(3.2, 0.11, 0.77)],
		[Vector3(0, 0.28, -0.34), Vector3(0.55, 0.19, 0.68)]])
	var exhaust := _light(Color("7cd8ff"))
	for side: float in [-1.0, 1.0]:
		_cylinder(_escape_fighter, capsule_paint, Vector3(side * 1.07, 0, 0.36), 0.14, 0.20, 1.5, 10)
		_ring(_escape_fighter, exhaust, Vector3(side * 1.07, 0, 1.12), 0.16, 0.05, 12)
	_escape_fighter.hide()

	_escape_wreck = Node3D.new()
	_escape_wreck.name = "EscapeWreck"
	add_child(_escape_wreck)
	var charred := _surface(Color("353435"), 0.29, 0.82)
	_box_batch(_escape_wreck, charred, [
		[Vector3.ZERO, Vector3(5.0, 1.2, 4.0), 0.19],
		[Vector3(-4.0, -0.9, 1.7), Vector3(3.3, 0.44, 2.3), -0.31],
		[Vector3(3.9, 0.56, -1.8), Vector3(2.0, 0.67, 2.5), 0.62],
	])
	_box_batch(_escape_wreck, _light(Color("c97841")), [
		[Vector3(-0.4, 0.6, -0.8), Vector3(1.0, 0.15, 0.39)],
		[Vector3(1.2, 0.6, 0.9), Vector3(0.49, 0.14, 0.3)],
	])
	_escape_wreck.hide()


func _sync_escape_models(status: Dictionary, at: Vector3, heading: Basis) -> void:
	_escape_fighter.visible = status.active and status.get("model", -1) == 16
	if _escape_fighter.visible:
		_escape_fighter.transform = Transform3D(heading, at)
	_escape_capsule.visible = status.active and not _escape_fighter.visible
	_escape_wreck.visible = status.wreck_visible
	if _escape_capsule.visible:
		_escape_capsule.transform = Transform3D(heading, at)
	if _escape_wreck.visible:
		_escape_wreck.position = status.wreck_position


func _place_ordnance(model: Node3D, record: Dictionary) -> void:
	if record.is_empty():
		model.hide()
		return
	var at: Vector3 = record.position
	var velocity: Vector3 = record.velocity
	if not at.is_finite() or not velocity.is_finite():
		model.hide()
		return
	var direction := Vector3.FORWARD if velocity.is_zero_approx() else velocity.normalized()
	var up := Vector3.RIGHT if absf(direction.y) > 0.97 else Vector3.UP
	model.position = at
	model.basis = Basis.looking_at(direction, up)
	model.show()


func _update_stellar_light(light: DirectionalLight3D, source: Vector3, observer: Vector3, strength: float) -> void:
	var light_travel := observer - source
	var distance_squared := light_travel.length_squared()
	if distance_squared > 1.0:
		_aim_light(light, light_travel.normalized())
	light.light_energy = strength * lerpf(0.25, 1.0, 1.0 / (1.0 + distance_squared / 2250000.0))


func _update_reflected_light(observer: Vector3) -> void:
	var travel := Vector3.ZERO
	var tint := Vector3.ZERO
	var flux := 0.0
	for site_id: int in _surface_views:
		var body := _surface_views[site_id]
		var site := Catalog.site(site_id)
		var incoming := body.position.direction_to(observer)
		var bounce := _reflected_fraction(observer, body.position, float(site.radius), incoming)
		var color: Color = site.surface_color
		# The bluest ice has a higher albedo than dust and basalt.
		bounce *= 0.52 if site.resource == "ice" else 0.32
		travel += incoming * bounce
		tint += Vector3(color.r, color.g, color.b) * bounce
		flux += bounce
	for site_id: int in _gas_giant_views:
		var site := Catalog.site(site_id)
		var planet: Node3D = _gas_giant_views[site_id].planet
		var incoming := planet.position.direction_to(observer)
		var bounce := _reflected_fraction(observer, planet.position, float(site.radius), incoming) * 0.36
		travel += incoming * bounce
		var color: Color = site.accent if _system_id == Catalog.SOLAR_SYSTEM or Catalog.is_dos_site(site_id) else Color(0.92, 0.73, 0.56)
		tint += Vector3(color.r, color.g, color.b) * bounce
		flux += bounce
	_fill.light_energy = minf(travel.length() * _sunlight.light_energy, 0.45)
	if flux > 0.0001 and not travel.is_zero_approx():
		tint /= flux
		_fill.light_color = _sunlight.light_color.lerp(Color(tint.x, tint.y, tint.z), 0.6)
		_aim_light(_fill, travel.normalized())


func _reflected_fraction(observer: Vector3, center: Vector3, radius: float, incoming: Vector3) -> float:
	var coverage := radius * radius / maxf(center.distance_squared_to(observer), radius * radius)
	if coverage <= 0.006:
		return 0.0
	# Lambert sphere phase, scaled by the apparent area of the reflector.
	var mu := clampf(incoming.dot(center.direction_to(_star.position)), -1.0, 1.0)
	var phase := (sqrt(1.0 - mu * mu) + (PI - acos(mu)) * mu) / PI
	return coverage * phase * smoothstep(0.006, 0.025, coverage)


func _aim_light(light: DirectionalLight3D, incoming: Vector3) -> void:
	var up := Vector3.BACK if absf(incoming.y) > 0.96 else Vector3.UP
	light.basis = Basis.looking_at(incoming, up)


func _sync_landing_gear(progress: float) -> void:
	if progress == _gear_progress:
		return
	_gear_progress = progress
	_landing_gear.visible = progress > 0.0
	if not _landing_gear.visible:
		return
	var travel := lerpf(0.02, 1.0, smoothstep(0.0, 1.0, progress))
	for index in range(_gear_struts.size()):
		var joint := _gear_joints[index]
		var foot := joint.lerp(_gear_feet[index], travel)
		var axis := foot - joint
		var axes := Basis.looking_at(axis) * Basis(Vector3.RIGHT, PI * 0.5)
		_gear_struts[index].transform = Transform3D(axes.scaled_local(Vector3(1.0, travel, 1.0)), (joint + foot) * 0.5)
		var angle := PI * 0.5 + TAU * float(index) / 3.0
		var pad_axes := Basis(Vector3.BACK, angle).scaled_local(GEAR_PAD_SIZE)
		_gear_pads.set_instance_transform(index, Transform3D(pad_axes, foot))


func _sync_surface_guide(sim: RefCounted, settled: bool) -> void:
	var status: Dictionary = sim.surface_status()
	var site := int(sim.target)
	_surface_guide.visible = not settled and float(sim.jump_seconds_left) <= 0.0 and _surface_views.has(site) \
		and bool(status.get("guide", false)) and bool(status.get("near", false)) \
		and not bool(status.get("pad", false)) and float(status.get("altitude", INF)) <= 90.0
	if not _surface_guide.visible:
		return
	var ground: Vector3 = status.ground_point
	var normal: Vector3 = status.surface_normal
	if not ground.is_finite() or not normal.is_finite() or normal.length_squared() < 0.5:
		_surface_guide.hide()
		return
	var body := _surface_views[site]
	var spin := body.basis
	var inverse_spin := spin.transposed()
	normal = (inverse_spin * normal).normalized()
	var center := inverse_spin * (ground - body.position)
	var reference := Vector3.RIGHT if absf(normal.dot(Vector3.UP)) > 0.95 else Vector3.UP
	var axes := Basis.looking_at(-normal, reference)
	# Cache body-local geometry so ground rotation only changes the transform.
	if _surface_guide_site != site or center.distance_squared_to(_surface_guide_point) > 0.01 \
			or normal.dot(_surface_guide_normal) < 0.99999:
		var geometry := SurfaceTool.new()
		geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
		geometry.set_normal(Vector3.BACK)
		for quadrant in range(4):
			var previous := PackedVector3Array()
			for step in range(7):
				var angle := quadrant * TAU * 0.25 + PI * 0.08 + float(step) * PI * 0.34 / 6.0
				var radial := Vector2(cos(angle), sin(angle))
				var row := PackedVector3Array()
				for radius: float in [2.45, 2.55]:
					var direction := (center + axes * Vector3(radial.x * radius, radial.y * radius, 0.0)).normalized()
					# Sample the existing physical surface; this is a visual ribbon,
					# with no displacement, new terrain, depth override or collider.
					var point := Terrain.point(site, direction) + direction * 0.28
					row.append(axes.transposed() * (point - center))
				if not previous.is_empty():
					for vertex: Vector3 in [previous[0], previous[1], row[0], previous[1], row[1], row[0]]:
						geometry.add_vertex(vertex)
				previous = row
		geometry.index()
		_surface_guide.mesh = geometry.commit()
		_surface_guide_site = site
		_surface_guide_point = center
		_surface_guide_normal = normal
	_surface_guide.position = ground
	_surface_guide.basis = spin * axes
	_surface_guide_paint.albedo_color = Color("#75eac0") if bool(status.ok) else Color("#edb36c")


func _surface_safe_camera(at: Vector3, sim: RefCounted) -> Vector3:
	# The chase offset points into the rock during the first moment of an outward launch.
	for site_id: int in _surface_views:
		var body := _surface_views[site_id]
		var center := body.position
		var relative := at - center
		var outer := float(Catalog.site(site_id).radius) * Terrain.MAX_RADIUS_FACTOR + CAMERA_SURFACE_CLEARANCE
		if relative.length_squared() >= outer * outer:
			continue
		var direction := body.basis.z if relative.is_zero_approx() else relative.normalized()
		var local_direction := body.basis.transposed() * direction
		var threshold := Terrain.radius_at(site_id, local_direction) + CAMERA_SURFACE_CLEARANCE
		if relative.length_squared() < threshold * threshold:
			at = center + direction * threshold
	for site_id: int in _gas_giant_views:
		var center: Vector3 = sim.target_position(site_id)
		var offset := at - center
		var limit := float(Catalog.site(site_id).radius) + CAMERA_SURFACE_CLEARANCE
		if offset.length_squared() < limit * limit:
			var outward := Vector3.BACK if offset.is_zero_approx() else offset.normalized()
			at = center + outward * limit
	return at


func _mesh(parent: Node3D, primitive: Mesh, paint: Material, at: Vector3) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = primitive
	item.material_override = paint
	item.position = at
	item.cast_shadow = _opaque_shadow_mode(paint)
	parent.add_child(item)
	return item


func _opaque_shadow_mode(paint: Material) -> GeometryInstance3D.ShadowCastingSetting:
	if paint is ShaderMaterial and (paint.shader == _panel_shader or paint.shader == _solar_shader):
		return GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _surface(color: Color, metallic := 0.25, roughness := 0.65) -> StandardMaterial3D:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = color
	paint.metallic = metallic
	paint.roughness = roughness
	return paint


func _panel_finish(color: Color, metallic: float, roughness: float, seams: Vector2, ship := false, specular := 0.43) -> ShaderMaterial:
	if _panel_shader == null:
		_panel_shader = Shader.new()
		_panel_shader.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform vec4 paint : source_color;
uniform float metal = 0.3;
uniform vec3 galactic_north;
uniform float rough = 0.6;
uniform float base_specular = 0.43;
uniform vec2 seams = vec2(2.0, 3.0);
uniform int finish_quality = 1;
// Packed linear material data: R tone, G height, B roughness.
uniform sampler2D panel_data : filter_linear_mipmap, repeat_enable;
uniform vec2 panel_repeat = vec2(2.0, 2.0);
uniform float rough_center = 0.52;
uniform float bump_depth = 0.003;
uniform bool brushed = false;
uniform float structure_strength = 1.0;
uniform vec4 service_color : source_color = vec4(0.77, 0.61, 0.34, 1.0);

// The covered fraction of a pixel, even when a joint is thinner than one pixel.
float joint_coverage(float distance, float radius, float pixel) {
	float half_pixel = max(pixel * 0.5, 0.0001);
	return clamp((radius - distance + half_pixel) / (2.0 * half_pixel), 0.0, 1.0)
		- clamp((-radius - distance + half_pixel) / (2.0 * half_pixel), 0.0, 1.0);
}

float panel_rectangle(vec2 point, vec2 low, vec2 high, vec2 pixel) {
	vec2 aa = max(pixel * 0.65, vec2(0.0001));
	vec2 coverage = smoothstep(low - aa, low + aa, point)
		* (1.0 - smoothstep(high - aa, high + aa, point));
	return coverage.x * coverage.y;
}

void fragment() {
	vec3 surface = paint.rgb;
	float micro_roughness = rough;
	float surface_metal = metal;
	float occlusion = 1.0;
	if (finish_quality > 0) {
		vec2 cell = UV * seams;
		vec2 panel = fract(cell);
		vec2 edge = min(panel, 1.0 - panel);
		float spacing = min(edge.x, edge.y);
		vec2 pixel = fwidth(cell);
		float projected = max(pixel.x, pixel.y);
		float fade = 1.0 - smoothstep(0.10, 0.55, projected);
		float seam = max(joint_coverage(edge.x, 0.020, pixel.x), joint_coverage(edge.y, 0.020, pixel.y)) * fade;
		float bevel = joint_coverage(spacing - 0.040, 0.014, projected) * fade;
		float panel_id = sin(dot(floor(cell), vec2(7.1, 5.3)));
		float variation = panel_id * 0.069 * fade;
		// Sparse inspection covers give large station panels a readable scale.
		// Analytic pixel coverage fades their borders instead of sparkling at range.
		float service = step(0.65, panel_id) * fade * structure_strength;
		float access = panel_rectangle(panel, vec2(0.23, 0.25), vec2(0.77, 0.75), pixel) * service;
		float access_inside = panel_rectangle(panel, vec2(0.25, 0.28), vec2(0.75, 0.72), pixel) * service;
		float access_rim = max(0.0, access - access_inside);
		float handle = panel_rectangle(panel, vec2(0.64, 0.40), vec2(0.70, 0.60), pixel) * service;
		float warning = panel_rectangle(panel, vec2(0.31, 0.32), vec2(0.59, 0.37), pixel) * service;
		float vent = 0.0;
		float seat = 0.0;
		float head = 0.0;
		if (finish_quality > 1) {
			// Recessed fasteners sit along one shoulder of each panel.
			vec2 offset = (vec2(panel.x - 0.09, edge.y - 0.16)) * vec2(1.05, 1.34);
			float fastener = length(offset);
			float resolved = 1.0 - smoothstep(0.025, 0.093, projected);
			seat = joint_coverage(fastener, 0.035, projected) * resolved;
			head = joint_coverage(fastener, 0.021, projected) * seat;
			// The slot is faded with the head so it cannot become a flashing pixel.
			head *= 1.0 - joint_coverage(offset.y - offset.x * 0.34, 0.004, projected) * 0.56;
			float resolved_vent = 1.0 - smoothstep(0.018, 0.070, projected);
			float slots = 0.5 + 0.5 * sin(panel.y * 118.0);
			vent = panel_rectangle(panel, vec2(0.31, 0.44), vec2(0.52, 0.66), pixel)
				* smoothstep(0.42, 0.70, slots) * service * resolved_vent;
		}
		surface *= 1.0 + variation + bevel * 0.12;
		occlusion = 1.0 - seam * 0.38 - seat * 0.24 + head * 0.18 - access_inside * 0.08 - vent * 0.18;
		surface *= 1.0 - seam * 0.27 - seat * 0.25;
		surface *= 1.0 - access_inside * 0.11 - handle * 0.26 - vent * 0.20;
		surface += paint.rgb * access_rim * 0.13;
		surface = mix(surface, service_color.rgb, warning * 0.66);
		micro_roughness += seam * 0.17 - bevel * 0.08;
		micro_roughness += access_inside * 0.035 - access_rim * 0.055 + vent * 0.07;
		// The economy profile never enters this branch or samples a map.
		vec2 detail_uv = UV * panel_repeat;
		vec3 detail = texture(panel_data, detail_uv).rgb;
		float fidelity = finish_quality > 1 ? 1.0 : 0.62;
		float wear = (detail.r - 0.5) * fidelity;
		surface *= 1.0 + wear * (brushed ? 0.63 : 0.52);
		if (!brushed) {
			float abrasion = (1.0 - smoothstep(0.35, 0.49, detail.r * 0.44 + detail.g * 0.56)) * fidelity;
			float exposed = abrasion * (0.36 + bevel * 0.31);
			surface = mix(surface, mix(surface * 0.65, vec3(0.38, 0.41, 0.44), 0.58), exposed);
			surface_metal = mix(metal, 0.76, exposed);
			micro_roughness -= exposed * 0.12;
		}
		surface = mix(surface, vec3(0.42, 0.46, 0.48), head * 0.39);
		surface_metal = mix(surface_metal, 0.74, head * 0.58);
		micro_roughness += (detail.b - rough_center) * fidelity * 0.53;
		// When the mip chain averages the relief, broaden its unresolved highlight.
		vec2 texel_span = fwidth(detail_uv) * vec2(textureSize(panel_data, 0));
		float unresolved = smoothstep(1.0, 14.0, max(texel_span.x, texel_span.y));
		micro_roughness += unresolved * (brushed ? 0.11 : 0.065);
		if (finish_quality > 1) {
			// Surface-gradient bump also works on the custom hull, which has
			// UVs and normals but no tangent stream. One filtered sample only.
			float height = (detail.g - 0.5) * (1.0 - unresolved * 0.75) + bevel * 0.044 - seam * 0.09 - seat * 0.045;
			height += access_rim * 0.018 - access_inside * 0.045 - handle * 0.025 - vent * 0.033;
			vec3 n = normalize(NORMAL);
			vec3 sx = dFdx(VERTEX);
			vec3 sy = dFdy(VERTEX);
			float hx = dFdx(height);
			float hy = dFdy(height);
			vec3 r1 = cross(sy, n);
			vec3 r2 = cross(n, sx);
			float jacobian = dot(sx, r1);
			if (abs(jacobian) > 0.000000001) {
				vec3 bump = bump_depth * sign(jacobian) * (hx * r1 + hy * r2) / abs(jacobian);
				// Keep rigid panel highlights stable even at grazing angles.
				bump *= min(1.0, 0.15 / max(length(bump), 0.000001));
				NORMAL = normalize(n - bump);
			}
		}
	}
	// Approximate the sky reflected in the metal. The bright band stays
	// aligned with the celestial sphere as the ship and observer rotate.
	if (finish_quality > 0) {
		vec3 ray = mat3(INV_VIEW_MATRIX) * reflect(-VIEW, NORMAL);
		float latitude = abs(dot(ray, galactic_north));
		float reflection = 1.0 - smoothstep(0.025, 0.22 + 0.48 * micro_roughness, latitude);
		float edge = 1.0 - clamp(dot(VIEW, NORMAL), 0.0, 1.0);
		float fresnel = edge * edge;
		EMISSION = vec3(0.28, 0.56, 0.92) * occlusion * surface_metal
				* (0.28 * fresnel + reflection * (0.09 + 0.32 * fresnel));
	}
	ALBEDO = surface;
	METALLIC = surface_metal;
	ROUGHNESS = clamp(micro_roughness, 0.21, 0.96);
	SPECULAR = base_specular;
	AO = occlusion;
}
"""
	var finish := ShaderMaterial.new()
	finish.shader = _panel_shader
	finish.set_shader_parameter("paint", color)
	finish.set_shader_parameter("metal", metallic)
	finish.set_shader_parameter("galactic_north", StellarBackdrop.NORTH.normalized())
	finish.set_shader_parameter("rough", roughness)
	finish.set_shader_parameter("base_specular", specular)
	finish.set_shader_parameter("seams", seams)
	finish.set_shader_parameter("structure_strength", 0.68 if ship else 1.0)
	finish.set_shader_parameter("service_color", color.lerp(Color("d8b273"), 0.72))
	if _paint_panel_data == null:
		_paint_panel_data = load("res://assets/materials/metal_paint.png") as Texture2D
	if _brushed_panel_data == null:
		_brushed_panel_data = load("res://assets/materials/metal_brushed.png") as Texture2D
	var brushed := metallic >= 0.45 or roughness >= 0.65
	finish.set_shader_parameter("panel_data", _brushed_panel_data if brushed else _paint_panel_data)
	finish.set_shader_parameter("brushed", brushed)
	finish.set_shader_parameter("panel_repeat", Vector2(2.0, 3.0) if ship else Vector2(3.0, 2.0))
	finish.set_shader_parameter("rough_center", 0.32 if brushed else 0.52)
	finish.set_shader_parameter("bump_depth", 0.0045 if ship else 0.014)
	if ship:
		_ship_finishes.append(finish)
	else:
		_sector_finishes.append(finish)
	return finish


func _solar_cells() -> ShaderMaterial:
	if _solar_shader == null:
		_solar_shader = Shader.new()
		_solar_shader.code = """
shader_type spatial;
render_mode diffuse_burley;

void fragment() {
	// BoxMesh packs its six faces into a three-by-two UV atlas.
	vec2 atlas = UV * vec2(3.0, 2.0);
	vec2 face = fract(atlas);
	vec2 edge = min(face, 1.0 - face);
	float rim = 1.0 - smoothstep(0.020, 0.037 + max(fwidth(atlas.x), fwidth(atlas.y)), min(edge.x, edge.y));
	vec2 rows = atlas * vec2(14.0, 8.0);
	vec2 tile = fract(rows);
	vec2 gap = min(tile, 1.0 - tile);
	vec2 pixel = max(fwidth(rows), vec2(0.0001));
	vec2 insulation = (1.0 - smoothstep(vec2(0.028), vec2(0.07) + pixel * 0.4, gap))
		* (1.0 - smoothstep(vec2(0.1), vec2(0.49), pixel));
	float grid = max(insulation.x, insulation.y);
	float lattice = sin(dot(floor(rows), vec2(0.83, 2.07))) * (1.0 - smoothstep(0.06, 0.37, max(pixel.x, pixel.y)));
	float traces = (1.0 - smoothstep(0.010, 0.029 + pixel.x * 0.4, abs(tile.x - 0.50)))
		* (1.0 - smoothstep(0.030, 0.17, pixel.x));
	float bevel = max(grid, rim);
	vec3 silicon = mix(vec3(0.065, 0.135, 0.244), vec3(0.104, 0.224, 0.333), 0.5 + lattice * 0.5);
	ALBEDO = mix(mix(silicon, vec3(0.34, 0.44, 0.49), traces * 0.32), vec3(0.12, 0.14, 0.16), bevel);
	METALLIC = mix(0.29, 0.56, bevel);
	ROUGHNESS = mix(0.31, 0.63, bevel);
	SPECULAR = 0.48;
}
"""
	var cells := ShaderMaterial.new()
	cells.shader = _solar_shader
	return cells


func _canopy_glass(tint: Color) -> ShaderMaterial:
	if _glass_shader == null:
		_glass_shader = Shader.new()
		_glass_shader.code = """
shader_type spatial;
render_mode diffuse_burley;
uniform vec4 tint : source_color;

void fragment() {
	vec3 normal = normalize(NORMAL);
	vec3 view = normalize(VIEW);
	float grazing = 1.0 - clamp(dot(normal, view), 0.0, 1.0);
	float fresnel = grazing * grazing * grazing * grazing * grazing;
	vec3 reflection = mat3(INV_VIEW_MATRIX) * reflect(-view, normal);
	// A faint broad reflection stays fixed in space as the ship turns.
	float scattered_light = smoothstep(-0.42, 0.32, reflection.y);
	ALBEDO = tint.rgb * 0.71;
	METALLIC = 0.0;
	ROUGHNESS = mix(0.23, 0.31, fresnel);
	SPECULAR = 0.53;
	EMISSION = tint.rgb * 0.028 + vec3(0.16, 0.25, 0.35) * scattered_light * (0.026 + fresnel * 0.28);
}
"""
	var glass := ShaderMaterial.new()
	glass.shader = _glass_shader
	glass.set_shader_parameter("tint", tint)
	return glass


func _fitting(parent: Node3D, minimum: int) -> Node3D:
	var layer := Node3D.new()
	layer.set_meta("minimum_profile", minimum)
	parent.add_child(layer)
	if parent == _ship:
		_ship_fittings.append(layer)
	else:
		_sector_fittings.append(layer)
	return layer


func _light(color: Color) -> StandardMaterial3D:
	var paint := _surface(color)
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return paint


func _box_batch(parent: Node3D, paint: Material, shapes: Array) -> MultiMesh:
	if shapes.is_empty():
		return null
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	mesh.material = paint
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.mesh = mesh
	batch.instance_count = shapes.size()
	for index in range(shapes.size()):
		var shape: Array = shapes[index]
		var size: Vector3 = shape[1]
		var axes := Basis(Vector3.BACK, float(shape[2])) if shape.size() > 2 else Basis.IDENTITY
		batch.set_instance_transform(index, Transform3D(axes.scaled_local(size), shape[0]))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = batch
	instance.cast_shadow = _opaque_shadow_mode(paint)
	parent.add_child(instance)
	return batch


func _cylinder(parent: Node3D, paint: Material, at: Vector3, radius_front: float, radius_back: float, length: float, segments := STATION_RADIAL_SEGMENTS) -> MeshInstance3D:
	var key := Vector4(radius_front, radius_back, length, segments)
	var cylinder: CylinderMesh = _cylinders.get(key)
	if cylinder == null:
		cylinder = CylinderMesh.new()
		cylinder.top_radius = radius_front
		cylinder.bottom_radius = radius_back
		cylinder.height = length
		cylinder.radial_segments = segments
		cylinder.rings = 1
		_cylinders[key] = cylinder
	var item := _mesh(parent, cylinder, paint, at)
	item.rotation.x = PI * 0.5
	return item


func _ring(parent: Node3D, paint: Material, at: Vector3, radius: float, thickness: float, segments := 32) -> void:
	var key := Vector3(radius, thickness, segments)
	var ring: TorusMesh = _rings.get(key)
	if ring == null:
		ring = TorusMesh.new()
		ring.inner_radius = radius - thickness * 0.5
		ring.outer_radius = radius + thickness * 0.5
		ring.rings = segments
		ring.ring_segments = 8
		_rings[key] = ring
	var item := _mesh(parent, ring, paint, at)
	item.rotation.x = PI * 0.5


func _build_station(station: Node3D, index: int, accent: Color) -> void:
	var form := StationHull.form_for(index)
	var panels := form == StationHull.Form.PANELS
	var primary := Color("#8c9bab") if panels else Color("#969692").lerp(accent, 0.16)
	var ceramic := _panel_finish(primary, 0.28, 0.56, Vector2(5, 3))
	var graphite := _panel_finish(Color("#2a3b49"), 0.51, 0.68, Vector2(4, 2))
	var glow := _light(accent)
	_cylinder(station, ceramic, Vector3(0, 0, -4), 7.4, 9.1, 8.8, 48)
	_cylinder(station, graphite, Vector3(0, 0, 0.45), 6.9, 7.5, 1.4, 48)
	_cylinder(station, _light(Color("#080f19")), Vector3(0, 0, 1.25), 5.14, 5.14, 0.13, 48)
	_ring(station, ceramic, Vector3(0, 0, 1.65), 5.9, 1.0, 56)
	_ring(station, glow, Vector3(0, 0, 1.95), 5.8, 0.16, 56)
	_ring(station, graphite, Vector3(0, 0, -6.65), 8.0, 0.7, 56)
	_build_dock_fittings(station, ceramic, graphite, glow)
	_build_station_structure(station, ceramic, graphite, glow)
	if form == StationHull.Form.RING:
		_build_ring_station(station, glow)
		return

	var struts: Array = []
	var plates: Array = []
	var lamps: Array = []
	var stripes: Array = []
	var arms := 4 if panels else 3
	for arm in range(arms):
		var angle := TAU * float(arm) / float(arms) + (PI * 0.5 if panels else PI * 0.16)
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-radial.y, radial.x, 0.0)
		if panels:
			struts.append([radial * 13.0 + Vector3(0, 0, -4), Vector3(14.0, 2.45, 3.15), angle])
			for side: float in [-1.0, 1.0]:
				var panel := radial * 16.6 + tangent * side * 4.0 + Vector3(0, 0, -4.3)
				plates.append([panel, Vector3(10.6, 5.6, 0.7), angle])
				for bar in range(5):
					var line := panel + radial * (float(bar) - 2.0) * 2.1 + Vector3(0, 0, 0.42)
					stripes.append([line, Vector3(0.13, 5.52, 0.08), angle])
		else:
			struts.append([radial * 12.5 + Vector3(0, 0, -6), Vector3(12.4, 4.0, 4.0), angle])
			var pod := radial * 17.0 + Vector3(0, 0, -4)
			_cylinder(station, ceramic, pod, 4.1, 4.75, 9.0, 20)
			_ring(station, glow, pod + Vector3(0, 0, 4.3), 3.78, 0.12, 24)
			stripes.append([radial * 13.0 + Vector3(0, 0, -3.91), Vector3(6.1, 1.15, 0.1), angle])
		lamps.append([radial * 20.4 + Vector3(0, 0, -2.9), Vector3(1.2, 0.34, 0.4), angle])
		lamps.append([radial * 6.9 + Vector3(0, 0, 1.19), Vector3(0.65, 1.95, 0.18), angle])
		# Asymmetric radial marks make bay rotation readable at a glance.
		if arm == 0:
			lamps.append([radial * 3.25 + Vector3(0, 0, 1.98), Vector3(3.75, 0.26, 0.08), angle])
	for panel_index in range(16):
		var angle := TAU * float(panel_index) / 16.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		stripes.append([radial * 7.38 + Vector3(0, 0, -1.38), Vector3(0.17, 1.2, 0.75), angle])
	_box_batch(station, ceramic, struts)
	if not plates.is_empty():
		_box_batch(station, _solar_cells(), plates)
	_box_batch(station, graphite, stripes)
	_box_batch(station, glow, lamps)


func _build_station_structure(station: Node3D, ceramic: Material, graphite: Material, glow: Material) -> void:
	# These original fittings stay outside the open bay. They inherit the station's
	# actual orbital pose and roll, and add no lights, colliders or approach gates.
	var beacons := _fitting(station, 0)
	beacons.name = "StationStructureTier0"
	var housings: Array = []
	var lenses: Array = []
	for index in range(4):
		var angle := TAU * float(index) / 4.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		housings.append([radial * 6.82 + Vector3(0, 0, 2.95), Vector3(0.62, 0.88, 1.20), angle])
		lenses.append([radial * 6.82 + Vector3(0, 0, 3.58), Vector3(0.29, 0.57, 0.065), angle])
		if index == 1:
			# A double upper key identifies the rotating frame without flashing.
			lenses.append([radial * 6.82 + Vector3(0, 0, 3.67), Vector3(0.13, 0.93, 0.055), angle])
	_box_batch(beacons, graphite, housings)
	_box_batch(beacons, glow, lenses)
	var modules := _fitting(station, 1)
	modules.name = "StationStructureTier1"
	var cabins: Array = []
	var backs: Array = []
	var frames: Array = []
	var windows: Array = []
	var ribs: Array = []
	for index in range(8):
		var angle := TAU * (float(index) + 0.5) / 8.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-radial.y, radial.x, 0.0)
		# Shallow service cassettes remain within the existing 9.1m core envelope.
		cabins.append([radial * 8.24 + Vector3(0, 0, -4.35), Vector3(0.90, 1.76, 2.85), angle])
		backs.append([radial * 8.74 + Vector3(0, 0, -4.35), Vector3(0.13, 1.46, 2.41), angle])
		for side: float in [-1.0, 1.0]:
			frames.append([radial * 8.78 + tangent * side * 0.71 + Vector3(0, 0, -4.35), Vector3(0.16, 0.11, 2.65), angle])
			for slot in range(3):
				windows.append([radial * 8.83 + tangent * side * 0.37 + Vector3(0, 0, -5.14 + float(slot) * 0.72), Vector3(0.045, 0.41, 0.29), angle])
		for slot in range(4):
			ribs.append([radial * 8.91 + Vector3(0, 0, -5.36 + float(slot) * 0.68), Vector3(0.12, 1.32, 0.075), angle])
	_box_batch(modules, ceramic, cabins)
	_box_batch(modules, graphite, backs)
	var detail := _fitting(station, 2)
	detail.name = "StationStructureTier2"
	_box_batch(detail, ceramic, frames)
	_box_batch(detail, glow, windows)
	_box_batch(detail, graphite, ribs)


func _build_dock_fittings(station: Node3D, ceramic: Material, graphite: Material, glow: Material) -> void:
	var collar := _fitting(station, 1)
	_ring(collar, graphite, Vector3(0, 0, 2.05), 6.58, 0.37, 40)
	_ring(collar, ceramic, Vector3(0, 0, -2.85), 8.34, 0.23, 40)
	var panels: Array = []
	var brackets: Array = []
	var lamps: Array = []
	var louvers: Array = []
	for index in range(12):
		var angle := TAU * index / 12.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		panels.append([radial * 7.65 + Vector3(0, 0, -0.85), Vector3(0.41, 1.18, 1.64), angle])
		brackets.append([radial * 6.56 + Vector3(0, 0, 2.27), Vector3(0.58, 0.99, 0.25), angle])
		if index % 3 == 0:
			lamps.append([radial * 6.64 + Vector3(0, 0, 2.41), Vector3(0.24, 0.76, 0.055), angle])
		for slot in range(3):
			var depth := -4.1 - float(slot) * 0.37
			louvers.append([radial * (8.40 + float(slot) * 0.07) + Vector3(0, 0, depth), Vector3(0.23, 0.93, 0.12), angle])
	_box_batch(collar, ceramic, brackets)
	_box_batch(collar, graphite, panels)
	_box_batch(collar, glow, lamps)
	_box_batch(_fitting(station, 2), graphite, louvers)


func _build_ground_port(ground: Node3D, enclosed: bool, accent: Color) -> void:
	var alloy := _panel_finish(Color("#617282"), 0.40, 0.67, Vector2(4, 3))
	var graphite := _panel_finish(Color("#394b58"), 0.28, 0.71, Vector2(4, 4))
	var markers := _light(accent)
	var deck_radius := Ground.DECK_RADIUS - (1.6 if enclosed else 0.3)
	var deck := Ground.DECK_HEIGHT
	_cylinder(ground, alloy, Vector3(0, 0, deck - 1.23), deck_radius, deck_radius - 0.65, 2.45, 8)
	_cylinder(ground, graphite, Vector3(0, 0, deck - 0.04), deck_radius - 0.38, deck_radius - 0.38, 0.12, 8)
	var lights: Array = []
	var supports: Array = []
	for step in range(8):
		var angle := TAU * step / 8.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		lights.append([radial * (deck_radius - 1.15) + Vector3(0, 0, deck + 0.065), Vector3(0.28, 1.28, 0.09), angle])
		if not enclosed:
			supports.append([radial * (deck_radius - 2.30) + Vector3(0, 0, -4.9), Vector3(3.30, 2.10, 6.20), angle])
	if enclosed:
		var roof_z := Ground.HANGAR_TOP - 0.48
		_mesh(ground, _ground_hangar_shell(roof_z), alloy, Vector3.ZERO)
		_ring(ground, graphite, Vector3(0, 0, roof_z + 0.04), 8.33, 0.21, 32)
		for angle: float in [0.0, PI * 0.5, PI, PI * 1.5]:
			var radial := Vector3(cos(angle), sin(angle), 0.0)
			lights.append([radial * 9.86 + Vector3(0, 0, roof_z + 0.12), Vector3(0.36, 2.18, 0.08), angle])
			lights.append([radial * 10.90 + Vector3(0, 0, roof_z - 1.41), Vector3(0.14, 1.62, 0.14), angle])
	else:
		# Landing marks leave a clear central patch for the ship and its gear.
		var paint := _light(Color("#dcebe7"))
		var deck_marks: Array = []
		for side: float in [-1.0, 1.0]:
			deck_marks.append([Vector3(side * 3.88, 0, deck + 0.05), Vector3(0.30, 5.80, 0.030)])
			deck_marks.append([Vector3(0, side * 4.40, deck + 0.05), Vector3(3.35, 0.28, 0.030)])
			for index in range(3):
				var stripe := side * (4.6 + 0.42 * index)
				deck_marks.append([Vector3(stripe, side * 5.50, deck + 0.05), Vector3(0.11, 1.25, 0.030), side * -0.5])
			lights.append([Vector3(side * 5.12, -4.55, deck + 0.35), Vector3(0.44, 0.64, 0.60)])
		_box_batch(ground, paint, deck_marks)
	_box_batch(ground, alloy, supports)
	_box_batch(ground, markers, lights)
	_build_ground_service_details(ground, enclosed, alloy, graphite, markers)


func _build_ground_service_details(ground: Node3D, enclosed: bool, alloy: Material, graphite: Material, markers: Material) -> void:
	# Facade hardware is below the pad or outside the hangar's open aperture.
	# Its parent is the existing moving port frame; the physical berth is unchanged.
	var perimeter := _fitting(ground, 0)
	perimeter.name = "GroundServiceTier0"
	var housings: Array = []
	var lenses: Array = []
	var face := Ground.HANGAR_TOP if enclosed else Ground.DECK_HEIGHT
	for index in range(4):
		var angle := PI * 0.25 + TAU * float(index) / 4.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		housings.append([radial * 9.25 + Vector3(0, 0, face + 0.15), Vector3(0.56, 0.78, 0.31), angle])
		lenses.append([radial * 9.25 + Vector3(0, 0, face + 0.32), Vector3(0.22, 0.53, 0.055), angle])
	_box_batch(perimeter, graphite, housings)
	_box_batch(perimeter, markers, lenses)
	var service := _fitting(ground, 1)
	service.name = "GroundServiceTier1"
	var panels: Array = []
	var insets: Array = []
	var rails: Array = []
	var vents: Array = []
	for index in range(8):
		var angle := TAU * (float(index) + 0.5) / 8.0
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-radial.y, radial.x, 0.0)
		var at := radial * (10.45 if enclosed else 11.05) + Vector3(0, 0, face - 1.18)
		panels.append([at, Vector3(0.46, 1.84, 1.22), angle])
		insets.append([at + radial * 0.25, Vector3(0.045, 1.47, 0.90), angle])
		for side: float in [-1.0, 1.0]:
			rails.append([at + radial * 0.30 + tangent * side * 0.77, Vector3(0.12, 0.10, 1.08), angle])
		for slot in range(4):
			vents.append([at + radial * 0.32 + Vector3(0, 0, -0.33 + float(slot) * 0.22), Vector3(0.10, 1.30, 0.06), angle])
	_box_batch(service, alloy, panels)
	_box_batch(service, graphite, insets)
	var detail := _fitting(ground, 2)
	detail.name = "GroundServiceTier2"
	_box_batch(detail, alloy, rails)
	_box_batch(detail, graphite, vents)


func _ground_hangar_shell(roof_z: float) -> ArrayMesh:
	# The roof leaves the actual hatch aperture clear as the four leaves open.
	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_TRIANGLES)
	const ROOF_SEGMENTS := 24
	var rows := [
		Vector2(Ground.HANGAR_APERTURE + 0.54, 0.0), Vector2(10.35, 0.0),
		Vector2(Ground.DECK_RADIUS, -1.15), Vector2(Ground.DECK_RADIUS, -Ground.FOUNDATION_DEPTH - roof_z),
	]
	for index in range(ROOF_SEGMENTS):
		var first := Vector2.from_angle(TAU * index / ROOF_SEGMENTS)
		var next := Vector2.from_angle(TAU * (index + 1) / ROOF_SEGMENTS)
		for row in range(rows.size() - 1):
			var inner: Vector2 = rows[row]
			var outer: Vector2 = rows[row + 1]
			var a := Vector3(first.x * inner.x, first.y * inner.x, roof_z + inner.y)
			var b := Vector3(next.x * inner.x, next.y * inner.x, roof_z + inner.y)
			var c := Vector3(next.x * outer.x, next.y * outer.x, roof_z + outer.y)
			var d := Vector3(first.x * outer.x, first.y * outer.x, roof_z + outer.y)
			_facet(geometry, a, b, c, Vector2.ZERO, Vector2.RIGHT, Vector2.ONE)
			_facet(geometry, a, c, d, Vector2.ZERO, Vector2.ONE, Vector2.DOWN)
	geometry.index()
	return geometry.commit()


func _build_dock_hatch(station: Node3D, ground := false, hive := false) -> DockHatch:
	var hatch := DockHatch.new()
	hatch.name = "DockHatch"
	hatch.signal_paint = _light(Color("#f1876e"))
	station.add_child(hatch)
	var steel := _surface(Color("#27776e" if hive else "#526878"), 0.46, 0.49)
	var dark := _surface(Color("#141b32" if hive else "#23323f"), 0.51, 0.60)
	var stripe := _light(Color("#86e4b7" if hive else "#efb881"))
	if hive:
		_ring(hatch, hatch.signal_paint, Vector3(0, 0, 0.54), 4.65, 0.15, 56)
	_ring(hatch, dark, Vector3(0, 0, -0.10), 5.30, 1.20, 56)
	_ring(hatch, steel, Vector3(0, 0, 0.32), 5.00, 0.64, 56)
	var supports: Array = []
	var signals: Array = []
	for quarter in range(4):
		var angle := PI * 0.25 + float(quarter) * PI * 0.5
		var radial := Vector3(cos(angle), sin(angle), 0)
		if not ground and not hive:
			supports.append([radial * 5.6 + Vector3(0, 0, -6.0), Vector3(0.54, 0.48, 12.0), angle])
		signals.append([radial * 5.42 + Vector3(0, 0, 0.68), Vector3(0.20, 0.78 if quarter == 0 else 0.51, 0.10), angle])
		var holder := Node3D.new()
		holder.rotation.z = angle
		hatch.add_child(holder)
		var hinge := Node3D.new()
		hinge.position.x = HATCH_HINGE_RADIUS
		holder.add_child(hinge)
		hatch.leaves.append(hinge)
		_mesh(hinge, _hatch_sector_mesh(), steel, Vector3.ZERO)
		_box_batch(hinge, dark, [[Vector3(-1.65, 0, 0.11), Vector3(3.7, 0.59, 0.13)]])
		_box_batch(hinge, stripe, [
			[Vector3(-1.72, -0.11, 0.19), Vector3(0.78, 0.12, 0.03), -0.47],
			[Vector3(-2.48, -0.11, 0.19), Vector3(0.78, 0.12, 0.03), -0.47],
		])
	_box_batch(hatch, steel, supports)
	_box_batch(hatch, hatch.signal_paint, signals)
	return hatch


func _hatch_sector_mesh() -> ArrayMesh:
	if _hatch_panel_geometry != null:
		return _hatch_panel_geometry
	var outline := PackedVector2Array([Vector2(-HATCH_HINGE_RADIUS, 0)])
	for segment in range(9):
		var angle := lerpf(-PI * 0.25 + 0.003, PI * 0.25 - 0.003, float(segment) / 8.0)
		outline.append(Vector2.from_angle(angle) * HATCH_LEAF_RADIUS - Vector2(HATCH_HINGE_RADIUS, 0))
	var front := PackedVector3Array()
	var rear := PackedVector3Array()
	for point in outline:
		front.append(Vector3(point.x, point.y, HATCH_HALF_DEPTH))
		rear.append(Vector3(point.x, point.y, -HATCH_HALF_DEPTH))
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv := Vector2.ZERO
	for point in range(1, outline.size() - 1):
		_facet(tool, front[0], front[point + 1], front[point], uv, uv, uv)
		_facet(tool, rear[0], rear[point], rear[point + 1], uv, uv, uv)
	for point in range(outline.size()):
		var next := (point + 1) % outline.size()
		_facet(tool, front[point], front[next], rear[next], uv, uv, uv)
		_facet(tool, front[point], rear[next], rear[point], uv, uv, uv)
	_hatch_panel_geometry = tool.commit()
	return _hatch_panel_geometry


func _build_ring_station(station: Node3D, glow: StandardMaterial3D) -> void:
	var pale := _panel_finish(Color("#8498b6"), 0.36, 0.58, Vector2(12, 2))
	var shade := _panel_finish(Color("#35425a"), 0.38, 0.72, Vector2(8, 3))
	_ring(station, shade, Vector3(0, 0, -4.8), 17.9, 2.7, 72)
	_ring(station, pale, Vector3(0, 0, -3.1), 17.9, 1.3, 72)
	_ring(station, glow, Vector3(0, 0, -2.35), 17.8, 0.16, 72)
	var pylons: Array = []
	var lamps: Array = []
	var radiators: Array = []
	for index in range(8):
		var angle := TAU * float(index) / 8.0 + PI * 0.125
		var radial := Vector3(cos(angle), sin(angle), 0.0)
		var tangent := Vector3(-radial.y, radial.x, 0.0)
		pylons.append([radial * 12.5 + Vector3(0, 0, -3.8), Vector3(11.0, 0.9, 1.4), angle])
		radiators.append([radial * 18.2 + Vector3(0, 0, -4.2), Vector3(4.2, 2.6, 1.22), angle])
		lamps.append([radial * 18.5 + Vector3(0, 0, -2.98), Vector3(2.12, 0.26, 0.12), angle])
		if index in [0, 4]:
			for side: float in [-1.0, 1.0]:
				radiators.append([radial * 20.3 + tangent * side * 3.6 + Vector3(0, 0, -5.6), Vector3(5.8, 1.35, 1.48), angle])
	_box_batch(station, pale, pylons)
	_box_batch(station, shade, radiators)
	_box_batch(station, glow, lamps)


func _build_approach(approach: Node3D) -> StandardMaterial3D:
	var paint := _light(Color("#edb36c"))
	var markers: Array = []
	# Four open brackets taper from the real approach gate to the contact.
	# Local Z is normalized here; sync stretches it to the actual moving corridor.
	# A single unshaded batch stays legible without bloom, overlays or a filled tunnel.
	for step in range(4):
		var depth := float(step) / 3.0
		var width := lerpf(3.6, 7.4, depth)
		var length := lerpf(1.05, 1.75, depth)
		var stroke := lerpf(0.085, 0.14, depth)
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				markers.append([Vector3(x * (width - length * 0.5), y * width, depth), Vector3(length, stroke, 0.002)])
				markers.append([Vector3(x * width, y * (width - length * 0.5), depth), Vector3(stroke, length, 0.002)])
		# The upper key makes the rotating frame unambiguous even for a square gate.
		markers.append([Vector3(0, width + 0.60, depth), Vector3(length * 0.70, stroke * 1.7, 0.002)])
	_box_batch(approach, paint, markers)
	return paint


func _build_navigation_corridor() -> void:
	var geometry := SurfaceTool.new()
	geometry.begin(Mesh.PRIMITIVE_LINES)
	for depth: float in [0.0, 0.20, 0.44, 0.72, 1.0]:
		var span := lerpf(1.0, 0.66, depth)
		var inside := span * 0.62
		for x: float in [-1.0, 1.0]:
			for y: float in [-1.0, 1.0]:
				geometry.add_vertex(Vector3(x * inside, y * span, depth))
				geometry.add_vertex(Vector3(x * span, y * span, depth))
				geometry.add_vertex(Vector3(x * span, y * span, depth))
				geometry.add_vertex(Vector3(x * span, y * inside, depth))
	for x: float in [-1.0, 1.0]:
		geometry.add_vertex(Vector3(x, -1.0, 0.0))
		geometry.add_vertex(Vector3(x * 0.66, -0.66, 1.0))
	_navigation_corridor = _mesh(self, geometry.commit(), _light(Color("#73c3be")), Vector3.ZERO)
	_navigation_corridor.name = "NavigationCorridor"
	_navigation_corridor.hide()


func _sectioned_shell(parent: Node3D, paint: Material, sections: Array[Vector3], at := Vector3.ZERO) -> MeshInstance3D:
	# An octagonal cross section keeps a clear silhouette without hard box edges.
	var outline := PackedVector2Array([
		Vector2(1, 0.64), Vector2(0.71, 1), Vector2(-0.71, 1), Vector2(-1, 0.64),
		Vector2(-1, -0.64), Vector2(-0.71, -1), Vector2(0.71, -1), Vector2(1, -0.64),
	])
	var rows: Array[PackedVector3Array] = []
	for section: Vector3 in sections:
		var row := PackedVector3Array()
		for point: Vector2 in outline:
			row.append(Vector3(point.x * section.y, point.y * section.z, section.x))
		rows.append(row)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var first := sections[0].x
	var length := sections[-1].x - first
	for row in range(rows.size() - 1):
		var v0 := (sections[row].x - first) / length
		var v1 := (sections[row + 1].x - first) / length
		for edge in range(outline.size()):
			var next := (edge + 1) % outline.size()
			var u0 := float(edge) / outline.size()
			var u1 := float(edge + 1) / outline.size()
			var a := rows[row][edge]
			var b := rows[row + 1][edge]
			var c := rows[row + 1][next]
			var d := rows[row][next]
			_facet(tool, a, b, c, Vector2(u0, v0), Vector2(u0, v1), Vector2(u1, v1))
			_facet(tool, a, c, d, Vector2(u0, v0), Vector2(u1, v1), Vector2(u1, v0))
	for edge in range(outline.size()):
		var next := (edge + 1) % outline.size()
		var uv0 := outline[edge] * 0.5 + Vector2(0.5, 0.5)
		var uv1 := outline[next] * 0.5 + Vector2(0.5, 0.5)
		_facet(tool, Vector3(0, 0, first), rows[0][edge], rows[0][next], Vector2(0.5, 0.5), uv0, uv1)
		_facet(tool, Vector3(0, 0, sections[-1].x), rows[-1][next], rows[-1][edge], Vector2(0.5, 0.5), uv1, uv0)
	var part := _mesh(parent, tool.commit(), paint, at)
	part.set_meta("shell_sections", sections)
	return part


func _facet(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, uv0: Vector2, uv1: Vector2, uv2: Vector2) -> void:
	var normal := (c - a).cross(b - a).normalized()
	tool.set_normal(normal)
	tool.set_uv(uv0)
	tool.add_vertex(a)
	tool.set_normal(normal)
	tool.set_uv(uv1)
	tool.add_vertex(b)
	tool.set_normal(normal)
	tool.set_uv(uv2)
	tool.add_vertex(c)


func _build_ship_model(hull_id: String, mounts := -1) -> void:
	_model_mounts = ShipSystems.gun_mounts_for(hull_id) if mounts < 0 else mounts
	if is_instance_valid(_ship):
		remove_child(_ship)
		_ship.queue_free()
	_ship_fittings.clear()
	_ship_finishes.clear()
	_jets.clear()
	_gear_struts.clear()
	_gear_joints.clear()
	_gear_feet.clear()
	_gear_progress = -1.0
	_ship_hull_id = hull_id
	_ship = Node3D.new()
	add_child(_ship)
	var profile: Dictionary = ShipSystems.HULLS.get(hull_id, {})
	var model: String = profile.get("model", "courier")
	if model == "freighter":
		_ship.name = "FreighterHull"
		_build_freighter()
	elif model == "utility":
		_ship.name = "UtilityHull"
		_build_freighter()
		_apply_hull_proportions(Vector3(1.06, 0.82, 0.86))
		var thruster := _panel_finish(Color("bd8249"), 0.51, 0.39, Vector2(4.0, 2.0), true)
		for side: float in [-1.0, 1.0]:
			_sectioned_shell(_ship, thruster, [Vector3(-0.36, 0.20, 0.13), Vector3(0.25, 0.36, 0.25),
				Vector3(1.12, 0.31, 0.22)], Vector3(side * 2.05, 0.10, 0.22))
	elif model == "survey":
		_ship.name = "SurveyHull"
		_build_ship()
		_apply_hull_proportions(Vector3(0.74, 0.88, 1.12))
		var scanner := _panel_finish(Color("7ad6cf"), 0.56, 0.43, Vector2(3.0, 2.0), true)
		_sectioned_shell(_ship, scanner, [Vector3(-0.55, 0.12, 0.07), Vector3(-0.08, 0.19, 0.16),
			Vector3(0.38, 0.17, 0.11)], Vector3(0.0, 0.74, 0.0))
	elif model == "interceptor":
		_ship.name = "InterceptorHull"
		_build_interceptor()
	elif model == "hauler":
		_ship.name = "HaulerHull"
		_build_hauler()
	elif model == "specialist":
		_build_specialist_hull(profile)
	elif model == "fleet":
		_build_fleet_hull(profile)
	else:
		_build_ship()
	_build_hull_service_details(profile)
	_build_turret_fittings(profile)
	HullDetail.build(_ship, profile, _fitting(_ship, 1), _fitting(_ship, 2))
	for jet: MeshInstance3D in _jets:
		jet.set_meta("rest_scale", jet.scale)


func _build_turret_fittings(profile: Dictionary) -> void:
	_turret_mounts = _model_mounts & ShipSystems.Outfitting.BOTH
	_turret_mount_points.fill(Vector3.ZERO)
	var has_aft_mount := (_model_mounts & ShipSystems.AFT_MOUNT) != 0
	_aft_mount_point = ShipSystems.aft_muzzle_for(_ship_hull_id) if has_aft_mount else Vector3.ZERO
	var extent: Vector3 = profile.get("body", Vector3(1.0, 0.6, 2.5))
	if (extent == Vector3.ZERO or _turret_mounts == 0) and not has_aft_mount:
		return
	var shell := _panel_finish(Color("#6b7f8e"), 0.54, 0.39, Vector2(2, 1), true)
	var barrel := _panel_finish(Color("#263742"), 0.64, 0.55, Vector2(2, 1), true)
	var fittings := _fitting(_ship, 0)
	fittings.name = "TurretHardpoints"
	for mode: int in [FlightCamera.Mode.TURRET_TOP, FlightCamera.Mode.TURRET_BOTTOM]:
		if extent == Vector3.ZERO or not FlightCamera.turret_installed(mode, _turret_mounts):
			continue
		var lower := mode == FlightCamera.Mode.TURRET_BOTTOM
		var side := -1.0 if lower else 1.0
		var point := Vector3(0, side * (extent.y + 0.25), extent.z * (0.32 if lower else 0.02))
		# The starter and other hand-built hulls do not use procedural body
		# dimensions. Their camera, barrel and beam share the original mounts.
		if not profile.has("body"):
			point = _camera_director.turret_local_pose(mode, bool(profile.get("wide_camera", false))).origin
		_turret_mount_points[mode - FlightCamera.Mode.TURRET_TOP] = point
		var mount := Node3D.new()
		mount.name = "Ventral" if lower else "Dorsal"
		fittings.add_child(mount)
		mount.position = point
		_box_batch(mount, shell, [[Vector3(0, -side * 0.19, 0), Vector3(0.37, 0.34, 0.45)]])
		_cylinder(mount, barrel, Vector3(0, -side * 0.04, side * -0.16), 0.07, 0.09, 0.38, 10)
	if _aft_mount_point != Vector3.ZERO:
		var aft := Node3D.new()
		aft.name = "AftFixed"
		fittings.add_child(aft)
		aft.position = _aft_mount_point
		_box_batch(aft, shell, [[Vector3(0, 0, -0.33), Vector3(0.38, 0.37, 0.44)]])
		_cylinder(aft, barrel, Vector3(0, 0, -0.14), 0.08, 0.11, 0.28, 10)


func _build_hull_service_details(profile: Dictionary) -> void:
	var model: String = profile.get("model", "courier")
	var anchor := Vector3(1.31, 0.13, 0.94)
	var upper := 0.48
	var engine_center_z := 0.0
	var panel_cap_x := INF
	var fleet_profile: bool = model == "fleet"
	if model in ["freighter", "utility"]:
		anchor = Vector3(2.34, -0.17, 1.23) if model == "freighter" else Vector3(2.48, -0.14, 1.06)
		upper = 0.84
	elif model == "hauler":
		anchor = Vector3(2.29, 0.08, 1.98)
		upper = 0.91
	elif model == "interceptor":
		anchor = Vector3(1.66, -0.02, 1.04)
		upper = 0.25
	elif model == "survey":
		anchor = Vector3(0.97, 0.11, 1.05)
		upper = 0.44
	elif fleet_profile:
		var engines: Vector3 = profile.engines
		var pod: Vector2 = profile.pod
		anchor = Vector3(engines.x, engines.y + pod.y * 0.82, 0.54)
		engine_center_z = engines.z - 0.72
		upper = float(profile.body.y) * float(FLEET_CANOPY_HEIGHTS[profile.form])
		panel_cap_x = float(profile.body.x) * 0.54
	elif model == "specialist":
		var engines: Vector3 = profile.engines
		var pod: Vector2 = profile.pod
		anchor = Vector3(engines.x, engines.y + pod.y * 0.48, maxf(0.68, engines.z * 0.63))
		upper = float(profile.body.y) * 0.73
	var alloy := _panel_finish(Color("#8d9da5"), 0.63, 0.42, Vector2(2, 2), true)
	var graphite := _panel_finish(Color("#293b46"), 0.43, 0.65, Vector2(3, 2), true)
	var markers := _light(Color("#8de3d5"))
	var ports := _fitting(_ship, 0)
	ports.name = "HullServiceTier0"
	var covers: Array = []
	var sockets: Array = []
	var rails: Array = []
	var panels: Array = []
	var fins: Array = []
	var lamps: Array = []
	for side: float in [-1.0, 1.0]:
		for end: float in [-0.52, 0.72]:
			var at := Vector3(side * anchor.x, anchor.y, engine_center_z + anchor.z * end)
			covers.append([at, Vector3(0.19, 0.20, 0.32)])
			sockets.append([at + Vector3(side * 0.102, 0, 0), Vector3(0.018, 0.105, 0.17)])
		var at := Vector3(side * minf(anchor.x * 0.53, panel_cap_x), upper, anchor.z * 0.53)
		panels.append([at, Vector3(0.32, 0.07, 0.61)])
		for edge: float in [-1.0, 1.0]:
			rails.append([at + Vector3(edge * 0.18, 0.025, 0), Vector3(0.035, 0.07, 0.68)])
		for slot in range(6):
			fins.append([at + Vector3(0, 0.064, -0.24 + float(slot) * 0.095), Vector3(0.30, 0.045, 0.028)])
		lamps.append([Vector3(side * anchor.x, anchor.y + 0.12, engine_center_z + anchor.z * 0.72), Vector3(0.10, 0.025, 0.16)])
	_box_batch(ports, alloy, covers)
	_box_batch(ports, graphite, sockets)
	var exchangers := _fitting(_ship, 1)
	exchangers.name = "HullServiceTier1"
	_box_batch(exchangers, graphite, panels)
	_box_batch(exchangers, alloy, rails)
	var detail := _fitting(_ship, 2)
	detail.name = "HullServiceTier2"
	_box_batch(detail, alloy, fins)
	_box_batch(detail, markers, lamps)


func _build_fleet_hull(profile: Dictionary) -> void:
	_ship.name = str(profile.model_name)
	var form: String = profile.form
	var size: Vector3 = profile.body
	var engine: Vector3 = profile.engines
	var pod: Vector2 = profile.pod
	var hull := Node3D.new()
	hull.name = "FleetAirframe"
	_ship.add_child(hull)
	var shell := _panel_finish(profile.paint, 0.43, 0.47, Vector2(6, 3), true)
	var frame := _panel_finish(Color("#354853"), 0.58, 0.51, Vector2(4, 3), true)
	var trim := _panel_finish(profile.accent, 0.48, 0.40, Vector2(3, 3), true)
	var windows := _canopy_glass(Color("#214955"))
	var lamps := _light(Color("#8ce9e7"))
	var sections: Array[Vector3] = []
	for point: Vector3 in FLEET_CONTOURS[form]:
		sections.append(Vector3(size.z * point.x, size.x * point.y, size.y * point.z))
	_sectioned_shell(hull, shell, sections).name = "PressureHull"
	var cabin_y := size.y * float(FLEET_CANOPY_HEIGHTS[form])
	var bridge := Vector3(size.x * 0.69, cabin_y, size.z * 0.11) if form == "carrier" else Vector3(0, cabin_y, -size.z * 0.41)
	var glass_width := size.x * (0.36 if form == "carrier" else 0.53)
	_sectioned_shell(hull, windows, [Vector3(-0.56, glass_width * 0.41, 0.046), Vector3(-0.25, glass_width, 0.16),
		Vector3(0.26, glass_width * 0.88, 0.15), Vector3(0.43, glass_width * 0.55, 0.063)], bridge).name = "Canopy"
	var pylons: Array = []
	var color_strips: Array = []
	for side: float in [-1.0, 1.0]:
		var center := Vector3(side * engine.x, engine.y, engine.z - 0.72)
		_sectioned_shell(hull, frame, [Vector3(-0.71, pod.x * 0.56, pod.y * 0.67), Vector3(-0.37, pod.x, pod.y),
			Vector3(0.61, pod.x * 0.84, pod.y * 0.89)], center)
		var span := maxf(0.06, engine.x - size.x * 0.64)
		pylons.append([Vector3(side * (engine.x - span * 0.5), engine.y * 0.54, engine.z - 0.78),
			Vector3(span + 0.24, maxf(0.12, size.y * 0.34), 0.65), side * 0.13])
		var nozzle := Vector3(center.x, center.y, engine.z)
		_cylinder(hull, trim, nozzle, pod.x * 0.66, pod.x * 0.76, 0.22, 14)
		_nozzle(hull, nozzle + Vector3(0, 0, 0.15), pod.x * 0.42, pod.x * 0.48, 0.08, 14)
		color_strips.append([center + Vector3(0, pod.y * 0.90, -0.07), Vector3(pod.x * 1.21, 0.048, 0.68)])
	_box_batch(hull, frame, pylons)
	_box_batch(hull, trim, color_strips)
	_build_fleet_form(hull, form, size, engine, shell, frame, trim, lamps)
	_build_ship_gear(shell, frame)
	_build_ship_jet(engine + Vector3(0, 0, 0.22), pod.x * 0.64, true)


func _build_fleet_form(hull: Node3D, form: String, size: Vector3, engine: Vector3,
		shell: Material, frame: Material, trim: Material, lamps: Material) -> void:
	var details := Node3D.new()
	details.name = "Form_" + form
	hull.add_child(details)
	var plates: Array = []
	var accents: Array = []
	var light_bars: Array = []
	for side: float in [-1.0, 1.0]:
		match form:
			"fighter", "escort":
				var span := minf(2.81, engine.x + 0.44)
				var tail := size.z * (0.78 if form == "fighter" else 0.91)
				var outline := PackedVector2Array([Vector2(size.x * 0.62, -size.z * 0.47), Vector2(span, tail * 0.82),
					Vector2(span * 0.85, tail), Vector2(size.x * 0.67, tail * 0.80)])
				_fleet_wing(details, shell, outline, side, -size.y * 0.35)
				var fin_height := size.y * (0.81 if form == "fighter" else 1.63)
				accents.append([Vector3(side * engine.x, engine.y + fin_height * 0.56, tail * 0.88),
					Vector3(0.10, fin_height, 0.61)])
			"scout":
				var boom := Vector3(side * (size.x + 0.35), -0.06, -size.z * 0.47)
				plates.append([boom, Vector3(0.095, 0.10, size.z * 1.31)])
				_ring(details, trim, boom + Vector3(0, 0, -size.z * 0.53), 0.19, 0.038, 14)
				light_bars.append([boom + Vector3(0, 0, -size.z * 0.66), Vector3(0.095, 0.07, 0.20)])
			"tug":
				var arm := Vector3(side * maxf(0.69, size.x), -size.y * 0.48, -0.18 * size.z)
				plates.append([arm, Vector3(0.21, 0.25, size.z * 1.31), -side * 0.07])
				var jaw := arm + Vector3(side * 0.12, 0, -size.z * 0.59)
				accents.append([jaw, Vector3(0.28, 0.34, 0.51), side * 0.28])
				accents.append([jaw + Vector3(-side * 0.17, 0, -0.26), Vector3(0.44, 0.34, 0.11), -side * 0.26])
			"miner":
				var mount := Vector3(side * (size.x + 0.12), -size.y * 0.22, -size.z * 0.74)
				_cylinder(details, frame, mount, 0.25, 0.31, 0.65, 12)
				_ring(details, trim, mount + Vector3(0, 0, -0.27), 0.27, 0.065, 12)
				light_bars.append([mount + Vector3(0, 0.23, 0.22), Vector3(0.23, 0.064, 0.16)])
			"hauler":
				var module_width := minf(0.48, size.x * 0.44)
				var pod := Vector3(side * (size.x * 0.81 + module_width * 0.70), -size.y * 0.15, -size.z * 0.04)
				_sectioned_shell(details, shell, [Vector3(-size.z * 0.71, module_width * 0.82, size.y * 0.56),
					Vector3(-size.z * 0.46, module_width, size.y * 0.82), Vector3(size.z * 0.62, module_width, size.y * 0.76)], pod)
				for edge: float in [-0.38, 0.18, 0.52]:
					accents.append([pod + Vector3(0, size.y * 0.76, size.z * edge), Vector3(module_width * 1.64, 0.07, 0.10)])
			"carrier":
				var rail := Vector3(side * size.x * 1.07, size.y * 0.49, size.z * 0.04)
				plates.append([rail, Vector3(0.18, 0.23, size.z * 1.52)])
				for bay: float in [-0.52, -0.18, 0.16, 0.5]:
					light_bars.append([rail + Vector3(0, 0.13, size.z * bay), Vector3(0.077, 0.030, 0.15)])
			"shuttle":
				var step := Vector3(side * size.x * 0.91, -size.y * 0.36, -size.z * 0.14)
				plates.append([step, Vector3(0.55, 0.14, size.z * 1.0)])
				accents.append([step + Vector3(side * 0.06, size.y * 0.45, 0.08), Vector3(0.11, 0.13, size.z * 0.74)])
			"courier":
				var rail := Vector3(side * size.x * 0.73, size.y * 0.29, size.z * 0.10)
				plates.append([rail, Vector3(0.22, 0.29, size.z * 1.37), side * 0.08])
				accents.append([rail + Vector3(side * 0.095, 0.13, 0.0), Vector3(0.12, 0.07, size.z), side * 0.08])
	if not plates.is_empty():
		_box_batch(details, frame, plates)
	if not accents.is_empty():
		_box_batch(details, trim, accents)
	if not light_bars.is_empty():
		_box_batch(details, lamps, light_bars)


func _fleet_wing(parent: Node3D, paint: Material, outline: PackedVector2Array, side: float, y: float) -> void:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	var uv := PackedVector2Array([Vector2.ZERO, Vector2(1, 0), Vector2.ONE, Vector2(0, 1)])
	for point: Vector2 in outline:
		top.append(Vector3(side * point.x, y + 0.075, point.y))
		bottom.append(Vector3(side * point.x, y - 0.075, point.y))
	for i in [1, 2]:
		var b: int = i if side > 0 else i + 1
		var c: int = i + 1 if side > 0 else i
		_facet(tool, top[0], top[b], top[c], uv[0], uv[b], uv[c])
		_facet(tool, bottom[0], bottom[c], bottom[b], uv[0], uv[c], uv[b])
	for edge in range(4):
		var next := (edge + 1) % 4
		var a := edge if side > 0 else next
		var b := next if side > 0 else edge
		_facet(tool, top[a], bottom[a], bottom[b], uv[0], uv[1], uv[2])
		_facet(tool, top[a], bottom[b], top[b], uv[0], uv[2], uv[3])
	_mesh(parent, tool.commit(), paint, Vector3.ZERO)


func _build_specialist_hull(profile: Dictionary) -> void:
	_ship.name = str(profile.model_name)
	var size: Vector3 = profile.body
	var engine: Vector3 = profile.engines
	var pod: Vector2 = profile.pod
	var shell := _panel_finish(profile.paint, 0.42, 0.49, Vector2(6, 3), true)
	var frame := _panel_finish(Color("#364955"), 0.56, 0.52, Vector2(4, 2), true)
	var trim := _panel_finish(Color("#99a9b3"), 0.68, 0.32, Vector2(3, 2), true)
	var glass := _canopy_glass(Color("#244d65"))
	var glow := _light(Color("#8df8e6"))
	_sectioned_shell(_ship, shell, [
		Vector3(-size.z, size.x * 0.28, size.y * 0.33),
		Vector3(-0.61 * size.z, size.x * 0.81, size.y * 0.82),
		Vector3(0.28 * size.z, size.x, size.y),
		Vector3(0.82 * size.z, size.x * 0.85, size.y * 0.76),
	])
	_sectioned_shell(_ship, glass, [
		Vector3(-size.z * 0.85, size.x * 0.26, 0.05),
		Vector3(-size.z * 0.48, size.x * 0.57, 0.18),
		Vector3(-size.z * 0.16, size.x * 0.46, 0.15),
	], Vector3(0, size.y * 0.57, 0))
	var spars: Array = []
	var lights: Array = []
	for side: float in [-1.0, 1.0]:
		var center := Vector3(side * engine.x, engine.y, engine.z - 0.59)
		_sectioned_shell(_ship, frame, [
			Vector3(-0.87, pod.x * 0.53, pod.y * 0.51),
			Vector3(-0.49, pod.x, pod.y), Vector3(0.55, pod.x * 0.84, pod.y * 0.91),
		], center)
		var span := engine.x - size.x * 0.71
		spars.append([Vector3(side * (engine.x - span * 0.5), engine.y * 0.54, engine.z - 0.78),
			Vector3(span + 0.4, 0.15 + pod.y * 0.21, 0.72), side * 0.13])
		var nozzle := Vector3(center.x, center.y, engine.z)
		_cylinder(_ship, trim, nozzle, pod.x * 0.59, pod.x * 0.72, 0.19, 16)
		_nozzle(_ship, nozzle + Vector3(0, 0, 0.14), pod.x * 0.43, pod.x * 0.46, 0.08, 16)
		lights.append([center + Vector3(0, pod.y * 0.78, -0.34), Vector3(0.11, 0.032, 0.49)])
	_box_batch(_ship, frame, spars)
	_box_batch(_ship, glow, lights)
	_build_ship_gear(shell, frame)
	_build_ship_jet(engine + Vector3(0, 0, 0.2), pod.x * 0.7, true)


func _apply_hull_proportions(factors: Vector3) -> void:
	for child: Node in _ship.get_children():
		if child is Node3D:
			child.transform = Transform3D(child.basis.scaled(factors), child.position * factors)


func _build_ship() -> void:
	var shell := _panel_finish(Color("#c2c8c6"), 0.35, 0.48, Vector2(7.0, 3.0), true)
	var graphite := _panel_finish(Color("#354853"), 0.49, 0.58, Vector2(4.0, 3.0), true)
	var cargo := _panel_finish(Color("#be7548"), 0.31, 0.51, Vector2(6.0, 2.0), true)
	var bare_metal := _panel_finish(Color("#778b96"), 0.61, 0.32, Vector2(4, 2), true, 0.5)
	var ice := _light(Color("#8df8e6"))
	var warm := _light(Color("#fbb768"))
	var canopy := _canopy_glass(Color("#214f70"))
	_sectioned_shell(_ship, shell, [
		Vector3(-1.58, 0.16, 0.12), Vector3(-1.43, 0.30, 0.21), Vector3(-0.48, 0.55, 0.39),
		Vector3(0.19, 0.59, 0.42), Vector3(1.18, 0.62, 0.50), Vector3(1.44, 0.56, 0.44),
	])
	_sectioned_shell(_ship, graphite, [
		Vector3(-1.44, 0.22, 0.08), Vector3(-0.30, 0.52, 0.18), Vector3(1.00, 0.64, 0.23), Vector3(1.37, 0.54, 0.19),
	], Vector3(0, -0.34, 0))
	_sectioned_shell(_ship, graphite, [
		Vector3(-1.34, 0.21, 0.052), Vector3(-0.86, 0.38, 0.22), Vector3(-0.27, 0.41, 0.25), Vector3(0.23, 0.30, 0.14),
	], Vector3(0, 0.33, 0))
	_sectioned_shell(_ship, canopy, [
		Vector3(-1.30, 0.18, 0.05), Vector3(-0.84, 0.34, 0.18), Vector3(-0.29, 0.36, 0.20), Vector3(0.13, 0.26, 0.107),
	], Vector3(0, 0.40, 0))
	_cylinder(_ship, graphite, Vector3(0, 0.02, 1.48), 0.48, 0.59, 0.51, 16)
	_cylinder(_ship, _surface(Color("#131e27"), 0.22, 0.80), Vector3(0, 0.02, 1.69), 0.35, 0.35, 0.08, 20)
	_nozzle(_ship, Vector3(0, 0.02, 1.74), 0.25, 0.27, 0.072, 20)
	_ring(_ship, bare_metal, Vector3(0, 0.02, 1.75), 0.41, 0.12, 28)
	_ring(_ship, graphite, Vector3(0, 0.02, 1.79), 0.30, 0.045, 28)
	var trim := _fitting(_ship, 1)
	var detail := _fitting(_ship, 2)
	var plates: Array = []
	var lights: Array = []
	var retaining_straps: Array = []
	var radiator_slots: Array = []
	var service_slots: Array = []
	for side: float in [-1.0, 1.0]:
		_sectioned_shell(_ship, graphite, [
			Vector3(-0.62, 0.27, 0.055), Vector3(-0.25, 0.63, 0.09), Vector3(0.88, 0.85, 0.12), Vector3(1.45, 0.56, 0.06),
		], Vector3(side * 0.94, -0.145, 0))
		_sectioned_shell(_ship, cargo, [
			Vector3(-0.59, 0.19, 0.16), Vector3(-0.41, 0.33, 0.24), Vector3(1.12, 0.34, 0.28), Vector3(1.42, 0.26, 0.22),
		], Vector3(side * 1.16, -0.11, 0))
		_cylinder(_ship, graphite, Vector3(side * 1.16, -0.11, 1.43), 0.21, 0.27, 0.18, 14)
		_nozzle(_ship, Vector3(side * 1.16, -0.11, 1.54), 0.126, 0.14, 0.054, 14)
		plates.append([Vector3(side * 0.61, 0.29, 0.70), Vector3(0.33, 0.16, 0.95), side * -0.25])
		plates.append([Vector3(side * 1.64, -0.06, 0.93), Vector3(0.18, 0.14, 0.53), side * 0.10])
		lights.append([Vector3(side * 1.64, 0.025, 0.91), Vector3(0.12, 0.033, 0.43)])
		retaining_straps.append([Vector3(side * 1.16, 0.178, 0.81), Vector3(0.45, 0.035, 0.12)])
		retaining_straps.append([Vector3(side * 1.16, 0.141, -0.24), Vector3(0.43, 0.035, 0.12)])
		for slot in range(4):
			radiator_slots.append([Vector3(side * 0.61, 0.378, 0.47 + float(slot) * 0.15), Vector3(0.24, 0.045, 0.052), side * -0.25])
		for slot in range(3):
			service_slots.append([Vector3(side * 1.17, 0.182, 0.22 + float(slot) * 0.16), Vector3(0.34, 0.033, 0.045)])
	_box_batch(_ship, graphite, plates)
	_box_batch(_ship, ice, lights)
	_box_batch(trim, bare_metal, retaining_straps)
	_box_batch(trim, bare_metal, radiator_slots)
	_box_batch(detail, warm, service_slots)
	_ring(trim, graphite, Vector3(0, 0.02, 1.77), 0.47, 0.045, 30)
	_build_ship_gear(shell, graphite)
	_build_ship_jet(Vector3(0, 0.02, 1.81))


func _build_freighter() -> void:
	var shell := _panel_finish(Color("#adb7af"), 0.36, 0.48, Vector2(7, 3), true)
	var frame := _panel_finish(Color("#394b53"), 0.52, 0.55, Vector2(4, 2), true)
	var ochre := _panel_finish(Color("#b7854d"), 0.29, 0.56, Vector2(6, 3), true)
	var cream := _panel_finish(Color("#c4ad82"), 0.29, 0.58, Vector2(6, 3), true)
	var steel := _panel_finish(Color("#81949b"), 0.62, 0.34, Vector2(5, 2), true)
	var caution := _light(Color("#ffd182"))
	var glass := _canopy_glass(Color("#244d65"))
	_sectioned_shell(_ship, frame, [
		Vector3(-2.32, 0.30, 0.14), Vector3(-1.72, 0.61, 0.33), Vector3(-1.03, 0.81, 0.49),
		Vector3(1.64, 0.88, 0.49), Vector3(2.13, 0.69, 0.43),
	], Vector3(0, -0.17, 0))
	_sectioned_shell(_ship, shell, [
		Vector3(-2.21, 0.25, 0.17), Vector3(-1.68, 0.55, 0.36), Vector3(-1.04, 0.64, 0.43),
		Vector3(0.28, 0.58, 0.41), Vector3(0.62, 0.39, 0.32),
	], Vector3(0, 0.54, 0))
	_sectioned_shell(_ship, glass, [
		Vector3(-2.05, 0.24, 0.08), Vector3(-1.54, 0.49, 0.29), Vector3(-0.98, 0.53, 0.34),
		Vector3(-0.37, 0.44, 0.25),
	], Vector3(0, 0.66, 0))
	_cylinder(_ship, frame, Vector3(0, -0.18, 2.10), 0.63, 0.64, 0.41, 20)
	_cylinder(_ship, _surface(Color("#18262d"), 0.28, 0.72), Vector3(0, -0.18, 2.33), 0.51, 0.51, 0.10, 20)
	_nozzle(_ship, Vector3(0, -0.18, 2.39), 0.34, 0.34, 0.08, 20)
	_ring(_ship, steel, Vector3(0, -0.18, 2.42), 0.53, 0.13, 28)
	_ring(_ship, frame, Vector3(0, -0.18, 2.44), 0.40, 0.05, 24)

	var pylons: Array = []
	var braces: Array = []
	var locks: Array = []
	var fins: Array = []
	var lamps: Array = []
	for side: float in [-1.0, 1.0]:
		var bay_x := side * 1.42
		var engine_x := side * 2.36
		var container_shape: Array[Vector3] = [
			Vector3(-1.37, 0.60, 0.31), Vector3(-1.22, 0.68, 0.36),
			Vector3(1.41, 0.68, 0.36), Vector3(1.58, 0.56, 0.29),
		]
		_sectioned_shell(_ship, ochre, container_shape, Vector3(bay_x, -0.02, 0))
		_sectioned_shell(_ship, cream, container_shape, Vector3(bay_x, 0.73, 0))
		_sectioned_shell(_ship, frame, [
			Vector3(-0.78, 0.25, 0.24), Vector3(-0.36, 0.35, 0.31),
			Vector3(1.89, 0.35, 0.34), Vector3(2.12, 0.28, 0.28),
		], Vector3(engine_x, -0.49, 0))
		_cylinder(_ship, steel, Vector3(engine_x, -0.49, 2.21), 0.31, 0.35, 0.17, 14)
		_nozzle(_ship, Vector3(engine_x, -0.49, 2.34), 0.21, 0.21, 0.07, 16)
		pylons.append([Vector3(side * 1.60, -0.46, 0.28), Vector3(1.80, 0.29, 2.70)])
		pylons.append([Vector3(side * 0.87, -0.47, 1.58), Vector3(1.12, 0.23, 0.78)])
		for end: float in [-1.18, 1.28]:
			braces.append([Vector3(bay_x, 0.32, end), Vector3(1.45, 1.65, 0.13)])
			locks.append([Vector3(bay_x, 1.16, end), Vector3(0.38, 0.13, 0.19)])
		for tier: float in [-0.02, 0.73]:
			locks.append([Vector3(bay_x, tier, 1.62), Vector3(0.60, 0.23, 0.11)])
			lamps.append([Vector3(bay_x + side * 0.37, tier + 0.18, 1.58), Vector3(0.15, 0.072, 0.035)])
		for row in range(5):
			fins.append([Vector3(engine_x, -0.145, 0.1 + float(row) * 0.25), Vector3(0.48, 0.064, 0.10)])
	_box_batch(_ship, frame, pylons)
	_box_batch(_ship, steel, braces)
	var trim := _fitting(_ship, 1)
	_box_batch(trim, frame, locks)
	_box_batch(trim, caution, lamps)
	_box_batch(_fitting(_ship, 2), steel, fins)
	_build_ship_gear(shell, frame)
	_build_ship_jet(Vector3(0, -0.18, 2.47), 0.44)


func _build_interceptor() -> void:
	var ceramic := _panel_finish(Color("a45159"), 0.37, 0.38, Vector2(6, 2), true)
	var frame := _panel_finish(Color("253741"), 0.58, 0.55, Vector2(4, 2), true)
	var tips := _panel_finish(Color("d5a763"), 0.48, 0.42, Vector2(4, 1), true)
	var canopy := _canopy_glass(Color("31546e"))
	var engine := _light(Color("a2daff"))
	_sectioned_shell(_ship, ceramic, [Vector3(-2.1, 0.13, 0.08), Vector3(-1.3, 0.32, 0.24),
		Vector3(0.25, 0.55, 0.34), Vector3(1.62, 0.43, 0.27)])
	_sectioned_shell(_ship, canopy, [Vector3(-1.27, 0.15, 0.06), Vector3(-0.83, 0.27, 0.22),
		Vector3(-0.2, 0.32, 0.20), Vector3(0.36, 0.19, 0.07)], Vector3(0, 0.27, 0))
	var wings: Array[Vector3] = [Vector3(-0.56, 0.12, 0.04), Vector3(0.10, 0.54, 0.07),
		Vector3(1.02, 0.89, 0.09), Vector3(1.79, 0.61, 0.05)]
	var pods: Array[Vector3] = [Vector3(0.14, 0.13, 0.13), Vector3(0.50, 0.26, 0.24),
		Vector3(1.54, 0.26, 0.24), Vector3(1.87, 0.23, 0.22)]
	var trims: Array = []
	for side: float in [-1.0, 1.0]:
		_sectioned_shell(_ship, frame, wings, Vector3(side * 1.1, -0.12, 0))
		_sectioned_shell(_ship, ceramic, pods, Vector3(side * 0.59, -0.15, 0))
		_ring(_ship, frame, Vector3(side * 0.59, -0.15, 1.86), 0.23, 0.10, 14)
		_nozzle(_ship, Vector3(side * 0.59, -0.15, 1.91), 0.14, 0.14, 0.07, 12)
		trims.append([Vector3(side * 1.67, 0.34, 1.12), Vector3(0.18, 0.94, 0.76), -side * 0.23])
		trims.append([Vector3(side * 1.69, -0.04, 0.74), Vector3(0.16, 0.09, 0.57)])
	_box_batch(_ship, tips, trims)
	_box_batch(_fitting(_ship, 1), engine, [[Vector3(0, 0.32, 1.48), Vector3(0.32, 0.04, 0.11)]])
	_build_ship_gear(ceramic, frame)
	_build_ship_jet(Vector3(0.59, -0.15, 1.95), 0.19, true)


func _build_hauler() -> void:
	var ceramic := _panel_finish(Color("b0c2aa"), 0.32, 0.48, Vector2(7, 2), true)
	var frame := _panel_finish(Color("354647"), 0.59, 0.55, Vector2(4, 2), true)
	var crates := _panel_finish(Color("829365"), 0.34, 0.61, Vector2(5, 3), true)
	var girders := _panel_finish(Color("b09b62"), 0.52, 0.39, Vector2(5, 2), true)
	var canopy := _canopy_glass(Color("285872"))
	var engine := _light(Color("8cddca"))
	_sectioned_shell(_ship, frame, [Vector3(-2.91, 0.48, 0.23), Vector3(-2.40, 0.67, 0.36),
		Vector3(2.46, 0.67, 0.36), Vector3(2.87, 0.54, 0.35)], Vector3(0, -0.18, 0))
	_sectioned_shell(_ship, ceramic, [Vector3(-3.01, 0.36, 0.20), Vector3(-2.49, 0.66, 0.41),
		Vector3(-1.22, 0.66, 0.45), Vector3(-0.79, 0.48, 0.33)], Vector3(0, 0.47, 0))
	_sectioned_shell(_ship, canopy, [Vector3(-2.76, 0.40, 0.08), Vector3(-2.44, 0.54, 0.20),
		Vector3(-1.55, 0.54, 0.19), Vector3(-1.4, 0.43, 0.08)], Vector3(0, 0.80, 0))
	var braces: Array = []
	var lamps: Array = []
	for side: float in [-1.0, 1.0]:
		var beam := side * 1.9
		_sectioned_shell(_ship, frame, [Vector3(-2.51, 0.39, 0.20), Vector3(-2.02, 0.57, 0.36),
			Vector3(2.22, 0.57, 0.40), Vector3(2.94, 0.43, 0.36)], Vector3(beam, -0.30, 0))
		for at: float in [-1.52, 0.14, 1.80]:
			_sectioned_shell(_ship, crates, [Vector3(-0.74, 0.57, 0.40), Vector3(-0.58, 0.72, 0.47),
				Vector3(0.58, 0.72, 0.47), Vector3(0.74, 0.57, 0.40)], Vector3(side * 1.29, 0.47, at))
			braces.append([Vector3(side * 1.33, 0.0, at), Vector3(1.54, 0.23, 0.34)])
			braces.append([Vector3(side * 1.29, 0.965, at), Vector3(1.35, 0.071, 0.16)])
			lamps.append([Vector3(beam + side * 0.39, 0.12, at), Vector3(0.17, 0.06, 0.09)])
		_cylinder(_ship, frame, Vector3(beam, -0.30, 2.77), 0.43, 0.50, 0.45, 16)
		_ring(_ship, girders, Vector3(beam, -0.30, 3.01), 0.42, 0.12, 20)
		_nozzle(_ship, Vector3(beam, -0.30, 3.04), 0.26, 0.26, 0.10, 16)
	_box_batch(_ship, girders, braces)
	_box_batch(_fitting(_ship, 1), engine, lamps)
	_build_ship_gear(ceramic, frame)
	_build_ship_jet(Vector3(1.9, -0.30, 3.09), 0.37, true)


func _build_ship_gear(shell: Material, graphite: Material) -> void:
	_landing_gear = Node3D.new()
	_landing_gear.name = "LandingGear"
	_landing_gear.visible = false
	_ship.add_child(_landing_gear)
	var legs: Array = []
	for index in range(3):
		var angle := PI * 0.5 + TAU * float(index) / 3.0
		var radius := Vector3(cos(angle), sin(angle), 0.0)
		var joint := radius * 0.38 + Vector3(0, 0, -0.75)
		var foot := radius * 1.32 + Vector3(0, 0, -3.92)
		var strut := _cylinder(_landing_gear, shell, (joint + foot) * 0.5, 0.066, 0.1, joint.distance_to(foot), 6)
		strut.basis = Basis.looking_at(foot - joint) * Basis(Vector3.RIGHT, PI * 0.5)
		_gear_struts.append(strut)
		_gear_joints.append(joint)
		_gear_feet.append(foot)
		legs.append([foot, GEAR_PAD_SIZE, angle])
	_gear_pads = _box_batch(_landing_gear, graphite, legs)


func _nozzle(parent: Node3D, at: Vector3, front: float, back: float, depth: float, count: int) -> void:
	var face := _cylinder(parent, _drive.face, at, front, back, depth, count)
	face.name = "Nozzle"
	# One small, depth-tested glow plane per engine, facing aft. Parent the
	# halo to the cap so survey and utility hull scaling also applies to it.
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * (front * 6.0)
	var halo := _mesh(face, quad, _drive.halo, Vector3.UP * (depth * 0.5 + 0.024))
	halo.rotation.x = -PI * 0.5
	halo.set_meta("minimum_profile", 1)
	_ship_fittings.append(halo)


func _build_ship_jet(at: Vector3, radius := 0.35, mirrored := false) -> void:
	var flare := CylinderMesh.new()
	flare.top_radius = radius * 0.15
	flare.bottom_radius = radius
	flare.height = 1.6
	flare.radial_segments = 24
	flare.rings = 20
	flare.cap_bottom = false
	flare.cap_top = false
	var placements: Array[Vector3] = [at]
	if mirrored:
		placements.append(Vector3(-at.x, at.y, at.z))
	for position_at: Vector3 in placements:
		var jet := _mesh(_ship, flare, _drive.plume, position_at)
		jet.rotation.x = PI * 0.5
		jet.extra_cull_margin = 0.85
		_jets.append(jet)


func _build_stars(cool: bool, fringe: bool) -> void:
	var generator := RandomNumberGenerator.new()
	generator.seed = 86507 if fringe else (64871 if cool else 22361)
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	var coords := [Vector2(1, 0.5), Vector2(0.5, 1), Vector2(0, 0.5), Vector2(0.5, 0)]
	for index in range(1730):
		var vertical := generator.randf_range(-1.0, 1.0)
		var longitude := generator.randf_range(0.0, TAU)
		var equator := sqrt(1.0 - vertical * vertical)
		var direction := Vector3(cos(longitude) * equator, vertical, sin(longitude) * equator)
		var horizontal := direction.cross(Vector3.UP).normalized()
		var upright := direction.cross(horizontal).normalized()
		var size := generator.randf_range(3.5, 7.6)
		var amount := generator.randf_range(0.25, 0.72)
		if index % 43 == 0:
			size *= 2.05
			amount = 0.96
		var tint := Color(amount * 0.82, amount * 0.90, amount)
		if index % 7 == 0:
			tint = Color(amount, amount * 0.83, amount * 0.71)
		var center := direction * STAR_DISTANCE
		var vertices: Array[Vector3] = [
			center + horizontal * size, center + upright * size,
			center - horizontal * size, center - upright * size
		]
		for corner in [0, 1, 2, 0, 2, 3]:
			mesh.set_color(tint)
			mesh.set_uv(coords[corner])
			mesh.add_vertex(vertices[corner])
	var shader := Shader.new()
	shader.code = StellarBackdrop.POINTS + StellarBackdrop.FAR_PLANE
	var paint := ShaderMaterial.new()
	paint.shader = shader
	paint.render_priority = -100
	_stars = _mesh(_sector, mesh.commit(), paint, Vector3.ZERO)
	var band := StellarBackdrop.band(STAR_DISTANCE)
	_stars.add_child(band)
	_sector_fittings.append(band)


func _set_backdrop(giant: Dictionary) -> void:
	# Preserve the primary view references used by existing camera/material tools.
	_backdrop_planet = giant.get("planet")
	_backdrop_material = giant.get("material")
	_backdrop_halo_material = giant.get("halo")
	_backdrop_ring_material = giant.get("ring")


func _sync_gas_lighting(giant: Dictionary, epoch: float) -> void:
	var planet: Node3D = giant.planet
	var source := StarView.dominant_source(_stellar_views, planet.position)
	var light_direction := planet.position.direction_to(_stellar_views[source].position)
	for paint: ShaderMaterial in [giant.material, giant.halo, giant.ring]:
		if paint != null:
			paint.set_shader_parameter("light_direction", light_direction)
	if _visual_profile > 0:
		giant.material.set_shader_parameter("weather_phase", fposmod(epoch, CLOUD_CYCLE_SECONDS) / CLOUD_CYCLE_SECONDS)


func _build_gas_giant(cool: bool, fringe: bool, site_id: int) -> Dictionary:
	var planet := Node3D.new()
	_sector.add_child(planet)
	var physical := site_id >= 0
	var site := Catalog.site(site_id) if physical else {}
	var streamed := physical and (Catalog.is_streamed_gas_giant(site_id) or Catalog.is_dos_site(site_id))
	planet.name = "GasGiant_%d" % site_id if physical else "DistantGasGiant"
	if not physical:
		var display_scale := 1.65 if cool else 1.0
		var initial_center := Vector3(1125, -330, -3370) if cool else Vector3(-1450, -475, -2900)
		if fringe:
			display_scale = 1.18
			initial_center = Vector3(1480, -620, -2570)
		var star_center: Vector3 = Catalog.site(_star_id).center
		planet.scale = Vector3.ONE * display_scale
		_backdrop_orbit_offset = initial_center * display_scale - star_center
		_backdrop_orbit_axis = _backdrop_orbit_offset.cross(Vector3.UP).normalized()

	var sphere := SphereMesh.new()
	sphere.radius = float(site.radius) if physical else 870.0
	sphere.height = sphere.radius * 2.0
	sphere.radial_segments = 72
	sphere.rings = 36
	if _gas_shader == null:
		_gas_shader = Shader.new()
		_gas_shader.code = """
shader_type spatial;
render_mode unshaded;
uniform bool cool = false;
uniform bool fringe = false;
uniform bool physical_atmosphere = false;
uniform bool custom_palette = false;
uniform vec3 palette_low : source_color = vec3(0.09, 0.27, 0.37);
uniform vec3 palette_high : source_color = vec3(0.77, 0.58, 0.40);
uniform sampler2D cloud_detail : repeat_enable, filter_linear_mipmap_anisotropic;
uniform int cloud_quality = 1;
uniform float cloud_radius = 870.0;
uniform float weather_phase = 0.0;
uniform float pattern_phase = 0.0;
uniform float band_scale = 1.0;
uniform vec3 latitude_axis = vec3(0.23, 1.0, 0.0);
uniform vec3 light_direction = vec3(-0.6, 0.46, 0.72);
varying vec3 surface_point;
float strata(vec3 p) {
	return sin(p.x * 21.0 + sin(p.z * 9.0) * 0.65) * cos(p.z * 18.0 + p.y * 13.0);
}
void vertex() {
	surface_point = normalize(VERTEX);
}
void fragment() {
	vec3 p = normalize(surface_point);
	float latitude = (dot(p, latitude_axis) + strata(p) * 0.009) * band_scale;
	float warp = sin(p.z * 10.0 + p.x * 13.0 + pattern_phase * 6.2831853) * 0.52;
	float breakup = 0.0;
	float wisps = 0.0;
	float cloud_shadow = 0.0;
	float cloud_crown = 0.0;
	float view_angle = clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	if (cloud_quality > 0) {
		// Integer repeats and full-tile phase wraps meet across the sphere seam.
		// Fade noise into the continuous latitude bands at the two poles.
		float polar_fade = smoothstep(0.012, 0.12, min(UV.y, 1.0 - UV.y));
		vec2 bands_uv = vec2(UV.x * 4.0 + weather_phase + pattern_phase, UV.y * 13.0);
		bands_uv += vec2(p.y * 0.12, sin(p.x * 6.0 + p.z * 7.0) * 0.18);
		// Cloud structure resolves continuously during approach. At the limb,
		// compressed filaments blend into the broad belts instead of sparkling.
		float resolved = (1.0 - smoothstep(0.045, 0.22, length(fwidth(bands_uv))))
			* smoothstep(0.025, 0.23, view_angle);
		float close_clouds = 1.0 - smoothstep(cloud_radius * 0.22, cloud_radius * 1.65, length(VERTEX));
		vec3 storm = texture(cloud_detail, bands_uv).rgb;
		float fold = storm.r * 0.61 + storm.g * 0.39;
		warp += (storm.g - 0.5) * 2.72 * polar_fade;
		breakup = (fold - 0.5) * 0.32 * polar_fade * resolved;
		wisps = smoothstep(0.48, 0.66, storm.b + (fold - 0.5) * 0.17) * polar_fade * 0.24 * resolved;
		cloud_shadow = (1.0 - smoothstep(0.33, 0.53, fold)) * polar_fade * resolved;
		cloud_crown = smoothstep(0.54, 0.76, storm.g * 0.72 + storm.b * 0.28)
			* close_clouds * resolved * polar_fade;
		if (cloud_quality > 1) {
			vec2 fine_uv = vec2(UV.x * 9.0 - weather_phase * 2.0 + pattern_phase, UV.y * 24.0) + storm.rg * 0.13;
			vec3 fine = texture(cloud_detail, fine_uv).rgb;
			float fine_resolved = resolved * (1.0 - smoothstep(0.045, 0.20, length(fwidth(fine_uv))));
			breakup += (fine.r - 0.5) * 0.19 * polar_fade * fine_resolved;
			wisps += smoothstep(0.50, 0.76, fine.g * 0.76 + storm.b * 0.31) * polar_fade * 0.31 * fine_resolved;
			cloud_crown *= 1.0 + (fine.g - 0.5) * close_clouds * 0.38;
		}
	}
	float ribbons = sin(latitude * 26.0 + warp);
	float shear = latitude * 112.0 + sin(p.x * 25.0) * 1.5 + warp * 1.7;
	float details = sin(shear) * (1.0 - smoothstep(0.55, 3.0, fwidth(shear))) * 0.13;
	float m = smoothstep(-0.86, 0.87, ribbons * 0.60 + details + sin(latitude * 8.0) * 0.34 + breakup);
	vec3 low = cool ? vec3(0.13, 0.20, 0.46) : vec3(0.09, 0.27, 0.37);
	vec3 high = cool ? vec3(0.48, 0.67, 0.76) : vec3(0.77, 0.58, 0.40);
	if (fringe) {
		low = vec3(0.09, 0.24, 0.18);
		high = vec3(0.78, 0.60, 0.34);
	}
	if (custom_palette) {
		low = palette_low;
		high = palette_high;
	}
	vec3 bands = mix(low, high, m);
	bands = mix(bands, high * vec3(1.16, 1.12, 1.07), wisps * (0.38 + 0.62 * m));
	bands *= 1.0 - cloud_shadow * 0.24;
	bands = mix(bands, high * vec3(1.19, 1.15, 1.09), cloud_crown * 0.23);
	if (cloud_quality > 0) {
		float limb_blend = (1.0 - smoothstep(0.025, 0.23, view_angle)) * 0.32;
		bands = mix(bands, mix(low, high, 0.58), limb_blend);
	}
	float solar_altitude = dot(p, light_direction);
	float sunlit = smoothstep(-0.12, 0.13, solar_altitude);
	float day = sunlit * (0.26 + 0.74 * sqrt(max(0.0, solar_altitude)));
	float rim = pow(1.0 - view_angle, 3.4);
	vec3 haze = fringe ? vec3(0.56, 0.63, 0.28) : (cool ? vec3(0.26, 0.44, 0.70) : vec3(0.17, 0.36, 0.44));
	float twilight = sunlit * (1.0 - smoothstep(0.05, 0.48, solar_altitude));
	vec3 limb = haze * (0.045 + 0.68 * day) + vec3(0.68, 0.32, 0.15) * twilight * 0.35;
	vec3 clouds = bands * (0.038 + day * 1.10);
	ALBEDO = physical_atmosphere ? clouds * (1.0 - rim * 0.16)
		: mix(clouds, limb, rim * 0.72) + limb * rim * 0.27;
}
"""
	var material := ShaderMaterial.new()
	material.shader = _gas_shader
	material.set_shader_parameter("cool", cool)
	material.set_shader_parameter("fringe", fringe)
	material.set_shader_parameter("physical_atmosphere", physical)
	material.set_shader_parameter("cloud_radius", sphere.radius)
	material.set_shader_parameter("cloud_detail", preload("res://assets/materials/cloud_bands.png"))
	if site.has("gas_palette_low") or Catalog.is_dos_site(site_id):
		var accent: Color = site.accent
		material.set_shader_parameter("custom_palette", true)
		material.set_shader_parameter("palette_low", site.get("gas_palette_low", accent.darkened(0.48)))
		material.set_shader_parameter("palette_high", site.get("gas_palette_high", accent.lightened(0.22)))
	var ring_basis := Basis.IDENTITY
	if streamed:
		var seed := int(site.get("seed", site_id))
		var phase := float(posmod(seed, 4093)) / 4093.0
		var density := float((seed >> 12) & 255) / 255.0
		ring_basis = Basis(Vector3.FORWARD, lerpf(-0.33, 0.13, phase)) * Basis(Vector3.RIGHT, lerpf(1.24, 1.56, density))
		material.set_shader_parameter("latitude_axis", -ring_basis.z)
		material.set_shader_parameter("pattern_phase", phase)
		material.set_shader_parameter("band_scale", lerpf(0.78, 1.28, density))
	_mesh(planet, sphere, material, Vector3.ZERO)
	var giant := {"planet": planet, "material": material, "halo": null, "ring": null}
	if physical:
		# The live atmosphere provides the limb independently of the clouds.
		if site.get("rings", false):
			giant.ring = _build_planet_ring(planet, sphere.radius, true, ring_basis)
		return giant
	var air := SphereMesh.new()
	air.radius = 894.0
	air.height = 1788.0
	air.radial_segments = sphere.radial_segments
	air.rings = sphere.rings
	var halo := Shader.new()
	halo.code = """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform bool cool = false;
uniform bool fringe = false;
uniform vec3 light_direction = vec3(0.0, 1.0, 0.0);
varying vec3 surface_point;
void vertex() {
	surface_point = normalize(VERTEX);
}
void fragment() {
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float sunlit = smoothstep(-0.32, 0.38, dot(normalize(surface_point), light_direction));
	ALBEDO = fringe ? vec3(0.55, 0.76, 0.48) : (cool ? vec3(0.36, 0.59, 0.91) : vec3(0.22, 0.46, 0.58));
	ALPHA = smoothstep(0.51, 0.78, rim) * (1.0 - smoothstep(0.82, 1.0, rim)) * (0.018 + sunlit * 0.31);
}
"""
	var halo_material := ShaderMaterial.new()
	halo_material.shader = halo
	halo_material.set_shader_parameter("cool", cool)
	halo_material.set_shader_parameter("fringe", fringe)
	_mesh(_fitting(planet, 1), air, halo_material, Vector3.ZERO)
	giant.halo = halo_material
	if cool:
		giant.ring = _build_planet_ring(planet)
	return giant


func _build_planet_ring(planet: Node3D, body_radius := 870.0, solar := false, orientation := Basis.IDENTITY) -> ShaderMaterial:
	var disc := QuadMesh.new()
	disc.size = Vector2.ONE * (body_radius * 4.6 if solar else 3210.0)
	var shader := Shader.new()
	shader.code = """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never;
uniform vec3 light_direction = vec3(0.0, 1.0, 0.0);
uniform float body_radius = 870.0;
uniform bool warm_palette = false;
varying vec3 ring_plane;
void vertex() {
	ring_plane = normalize(MODEL_MATRIX[0].xyz) * VERTEX.x + normalize(MODEL_MATRIX[1].xyz) * VERTEX.y;
}
void fragment() {
	vec2 radial = UV * 2.0 - 1.0;
	float radius = length(radial);
	if (radius < 0.62 || radius > 0.998) {
		discard;
	}
	float pixel = fwidth(radius);
	float rim = smoothstep(0.63 - pixel, 0.69, radius) * (1.0 - smoothstep(0.955, 0.988 + pixel, radius));
	float fine_bands = sin(radius * 423.0) * (1.0 - smoothstep(0.5, 2.8, pixel * 423.0));
	float bands = 0.61 + 0.22 * sin(radius * 155.0) * (1.0 - smoothstep(0.5, 2.8, pixel * 155.0)) + 0.16 * fine_bands;
	float gap = smoothstep(0.005, 0.024 + pixel, abs(radius - 0.833));
	// In the projected cylinder behind the planet, the rings lie in its shadow.
	float clearance = length(cross(ring_plane, light_direction)) / body_radius;
	float shadow = smoothstep(0.96, 1.10, clearance);
	float light = dot(ring_plane, light_direction) > 0.0 ? 1.0 : 0.21 + shadow * 0.79;
	vec3 low = warm_palette ? vec3(0.43, 0.36, 0.26) : vec3(0.42, 0.42, 0.67);
	vec3 high = warm_palette ? vec3(0.91, 0.82, 0.63) : vec3(0.56, 0.78, 0.87);
	ALBEDO = mix(low, high, bands) * light;
	ALPHA = bands * rim * gap * 0.55;
}
"""
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("body_radius", body_radius)
	material.set_shader_parameter("warm_palette", solar)
	var ring := _mesh(planet, disc, material, Vector3.ZERO)
	ring.basis = Basis(Vector3.FORWARD, -0.37) * Basis(Vector3.RIGHT, 1.12) if orientation == Basis.IDENTITY else orientation
	return material

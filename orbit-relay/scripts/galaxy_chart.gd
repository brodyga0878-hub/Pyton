extends Control
## Campaign density, sector detail, measured stars and the selected flight path.

signal rotation_availability_changed(available: bool)

const Sector := preload("res://scripts/sector_catalog.gd")
const TEXT := Color("e8f4fa")
const MUTED := Color("a5bac7")
const MINT := Color("9debd7")
const AMBER := Color("f3c991")
const BRIDGE := Color("c2b9ff")
const BORDER := Color("365561")
const FIELD := Color("081622")
const MIN_ZOOM := 1.0
const MAX_ZOOM := 32.0
const MAX_ATLAS_ZOOM := 65536.0
const ATLAS_DENSITY_SIDE := 512
const LEGACY_DENSITY_SIDE := 160
const MAX_DENSITY_CELLS := 2048
# Each colour stop is the mean number of systems per sector, in quarters.
const DENSITY_STOPS := [0, 3, 12, 28, 47, 68, 84, 108, 132, 248]
const DENSITY_COLOURS := [
	FIELD, Color("172846"), Color("293e6c"), Color("425b9a"), Color("467db3"),
	Color("5fa8c3"), Color("92d6d3"), Color("faad81"), Color("ffdb9c"), Color("fff3db"),
]
const MAX_ATLAS_SECTORS := 48
const CORE_VIEW_SPAN := 34.0
const SOLAR_VIEW_SPAN := 28.0
const MAX_LABELS := 24
const ROTATION_RADIANS_PER_PIXEL := 0.009

static var _density_by_projection: Dictionary[int, Dictionary] = {}
static var _palette := PackedColorArray()

var current := -1
var planned := -1
var candidate := -1
var jump_capacity := 0.0
var jump_tariff: Callable
var planned_path: Array[int] = []
var preview_path: Array[int] = []
var contested: Array[int] = []
var _bridge_origin := -1
var _bridge_exits: Array[int] = []
var _known_systems: Dictionary[int, bool] = {}
var _known_ids: Array[int] = []
var _systems: Array[int] = []
var _positions_are_sparse := false
var _positions: Dictionary[int, Vector3] = {}
var _points: Dictionary[int, Vector2] = {}
var _center := Vector2.ZERO
var _origin := Vector3.ZERO
var _extent := Vector2.ONE
var _view_offset := Vector2.ZERO
var _view_depth := 0.0
var _orbit_angles := Vector2.ZERO
var _zoom := MIN_ZOOM
var _focus := -1
var _atlas := false
var _legacy := false
var _density_cells: Dictionary[Vector2i, int] = {}
var _bridge_counts: Dictionary[Vector2i, int] = {}
var _density_rect := Rect2i()
var _astronomy := false
var _galactic_scale := false
var _pending_astronomy_focus := -1
var _label_boxes: Array[Rect2] = []
var _detailed := false
var _elevation := false
var _atlas_sector_rect := Rect2i()
var _atlas_signals: Dictionary[int, Vector2] = {}


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	resized.connect(_atlas_view_changed)


func set_systems(known: Array[int], systems: Array[int], focus: int, elevation: bool) -> void:
	if known != _known_ids:
		_known_ids.assign(known)
		_known_systems.clear()
		for id in known:
			_known_systems[id] = true
	var systems_changed := systems != _systems
	if systems_changed:
		_systems.assign(systems)
	var context_changed := focus != _focus or elevation != _elevation
	_focus = focus
	_detailed = focus >= 0
	_elevation = elevation
	var positions_changed := systems_changed or _positions_are_sparse != _sparse_atlas()
	if positions_changed:
		_rebuild_positions()
	if not positions_changed and not context_changed:
		if _sparse_atlas():
			_update_points()
		_atlas_view_changed()
		return
	var former_center := _center
	var former_origin := _origin
	_update_frame()
	if context_changed:
		reset_view()
		return
	if not _orbit_angles.is_zero_approx():
		var shift := _view_basis() * (former_origin - _origin)
		_view_offset += Vector2(shift.x, shift.y)
		_view_depth += shift.z
	elif _zoom != MIN_ZOOM or not _view_offset.is_zero_approx():
		_view_offset = _bound_offset(_view_offset + former_center - _center)
	_update_points()
	_atlas_view_changed()


func set_local_bridges(origin: int, exits: Array[int]) -> void:
	# The on-board chart is scoped to the current sector. Never project
	# unscanned destinations, even when panning across an isolated island.
	_bridge_origin = -1
	_bridge_exits.clear()
	if _astronomy or _legacy or not _known_systems.has(origin):
		return
	for id in exits:
		if _known_systems.has(id):
			_bridge_exits.append(id)
	if not _bridge_exits.is_empty():
		_bridge_origin = origin


func focus_scan_result(origin: int, destination: int) -> void:
	if not _atlas or _elevation or not _known_systems.has(origin) or not _known_systems.has(destination):
		return
	# A frontier expedition may retain discoveries thousands of light
	# years away. Fit only the selected pair, with room for their labels.
	var a := _project(origin, false)
	var b := _project(destination, false)
	var extent := (a - b).abs().max(Vector2.ONE * 9.0)
	var span := (size * 0.62).max(Vector2.ONE)
	var pixels_at_fit := _pixels_per_light_year() / _zoom
	_zoom = clampf(minf(span.x / extent.x, span.y / extent.y) / pixels_at_fit, MIN_ZOOM, MAX_ATLAS_ZOOM)
	_view_offset = _bound_offset((a + b) * 0.5 - _center)
	_atlas_view_changed()


func set_legacy_galaxy(active: bool) -> void:
	if active == _legacy:
		return
	_legacy = active
	_density_rect = Rect2i()
	_density_cells.clear()
	_bridge_counts.clear()
	_atlas_sector_rect = Rect2i()
	_atlas_signals.clear()
	_rebuild_positions()
	_update_frame()
	reset_view()


func set_atlas(active: bool) -> void:
	if _atlas == active:
		return
	_atlas = active
	_rebuild_positions()
	_update_frame()
	reset_view()
	rotation_availability_changed.emit(not _atlas)


func set_astronomy(active: bool) -> void:
	if _astronomy == active:
		return
	_astronomy = active
	_galactic_scale = false
	_pending_astronomy_focus = -1
	_update_frame()
	reset_view()


func focus_astronomy(id: int) -> void:
	_pending_astronomy_focus = -1
	if not _astronomy or not _positions.has(id):
		return
	if size.x < 64.0 or size.y < 64.0:
		_pending_astronomy_focus = id
		return
	_galactic_scale = false
	_update_frame()
	reset_view()
	var target_pixels := minf(size.x, size.y) / SOLAR_VIEW_SPAN
	_zoom = clampf(target_pixels / _pixels_per_light_year(), MIN_ZOOM, _zoom_limit())
	_view_offset = _bound_offset(_points[id] - _center)
	_atlas_view_changed()


func show_milky_way_center() -> void:
	if not _astronomy:
		return
	_pending_astronomy_focus = -1
	_galactic_scale = true
	_update_frame()
	reset_view()


func showing_milky_way_center() -> bool:
	return _astronomy and _galactic_scale


func _sparse_atlas() -> bool:
	return _atlas and _systems.size() > Sector.SYSTEM_COUNT


func _rebuild_positions() -> void:
	_positions_are_sparse = _sparse_atlas()
	_positions.clear()
	if not _positions_are_sparse:
		for id in _systems:
			_positions[id] = Sector.system_position3(id, _legacy)


func reset_view() -> void:
	_view_offset = Vector2.ZERO
	_view_depth = 0.0
	_orbit_angles = Vector2.ZERO
	_zoom = MIN_ZOOM
	_update_points()
	_atlas_view_changed()


func pan_by(pixel_delta: Vector2) -> void:
	if not pixel_delta.is_finite():
		return
	_view_offset = _bound_offset(_view_offset - pixel_delta / _pixels_per_light_year())
	_atlas_view_changed()


func rotate_by(pixel_delta: Vector2) -> void:
	if _atlas or not pixel_delta.is_finite() or pixel_delta.is_zero_approx():
		return
	# Keep the actual point at the center of the screen fixed when orbiting a panned map.
	var center_offset := _view_basis().transposed() * Vector3(_view_offset.x, _view_offset.y, _view_depth)
	_orbit_angles += pixel_delta * ROTATION_RADIANS_PER_PIXEL
	_orbit_angles = Vector2(wrapf(_orbit_angles.x, -PI, PI), wrapf(_orbit_angles.y, -PI, PI))
	var rotated_offset := _view_basis() * center_offset
	_view_offset = Vector2(rotated_offset.x, rotated_offset.y)
	_view_depth = rotated_offset.z
	_update_points()
	queue_redraw()


func _view_basis() -> Basis:
	return Basis(Vector3.RIGHT, _orbit_angles.y + (PI * 0.5 if _elevation else 0.0)) * Basis(Vector3.BACK, _orbit_angles.x)


func _update_points() -> void:
	_points.clear()
	if _sparse_atlas():
		for id: int in [current, candidate, planned]:
			if _known_systems.has(id):
				_points[id] = _project(id, _elevation, _legacy)
		for id: int in _atlas_signals:
			if _known_systems.has(id):
				_points[id] = _atlas_signals[id]
		return
	if _orbit_angles.is_zero_approx():
		for id in _systems:
			_points[id] = _map_plane(_positions[id], _elevation)
		return
	var basis := _view_basis()
	for id in _systems:
		_points[id] = _project_orbit(_positions[id], basis)


func _project_orbit(coordinates: Vector3, basis: Basis) -> Vector2:
	var local := basis * (coordinates - _origin)
	return _center + Vector2(local.x, local.y)


func zoom_by(factor: float, anchor: Vector2, pinch := false) -> void:
	if not is_finite(factor) or factor <= 0.0 or not anchor.is_finite():
		return
	var before := _pixels_per_light_year()
	# Pinches use a 1:1 scale. Buttons traverse the large atlas faster,
	# with the same smoothly varying sensitivity in either direction.
	var step := factor
	if _atlas and not pinch:
		step = pow(factor, lerpf(3.0, 1.0, smoothstep(-3.0, 1.0, log(before))))
	_zoom = clampf(_zoom * step, MIN_ZOOM, _zoom_limit())
	var after := _pixels_per_light_year()
	_view_offset = _bound_offset(_view_offset + (anchor - size * 0.5) * (1.0 / before - 1.0 / after))
	_atlas_view_changed()


func can_zoom_in() -> bool:
	return _zoom < _zoom_limit()


func can_zoom_out() -> bool:
	return _zoom > MIN_ZOOM


func _zoom_limit() -> float:
	return MAX_ATLAS_ZOOM if _atlas or _astronomy else MAX_ZOOM


func focus_atlas_core() -> void:
	if not _atlas:
		return
	var pixels_at_fit := _pixels_per_light_year() / _zoom
	var target_pixels := maxf(size.x, size.y) / CORE_VIEW_SPAN
	_zoom = clampf(target_pixels / pixels_at_fit, MIN_ZOOM, MAX_ATLAS_ZOOM)
	_view_offset = _bound_offset(_atlas_core() - _center)
	_atlas_view_changed()


func atlas_center_sector() -> Vector2i:
	return Vector2i(((_center + _view_offset) / Sector.SECTOR_SIZE).floor())


func atlas_is_local() -> bool:
	return _atlas_sector_rect.has_area()


func atlas_shows_cells() -> bool:
	return _density_rect.has_area()


func centered_bridge_count() -> int:
	return _bridge_counts.get(atlas_center_sector(), 0)


func _atlas_view_changed() -> void:
	if _pending_astronomy_focus >= 0 and size.x >= 64.0 and size.y >= 64.0:
		focus_astronomy(_pending_astronomy_focus)
		return
	var cells := _visible_atlas_sectors()
	if cells != _density_rect:
		_density_rect = cells
		# Only read newly visible sectors while dragging. Never instantiate
		# systems to paint a density cell. A zero is a genuine empty cell.
		var counts: Dictionary[Vector2i, int] = {}
		var bridges: Dictionary[Vector2i, int] = {}
		for y in range(cells.position.y, cells.end.y):
			for x in range(cells.position.x, cells.end.x):
				var sector := Vector2i(x, y)
				counts[sector] = _density_cells[sector] if _density_cells.has(sector) else Sector.campaign_sector_count(sector, _legacy)
				if not _legacy and counts[sector] > 0:
					# Only the number of passages is public. Destinations require a scan.
					bridges[sector] = _bridge_counts[sector] if _bridge_counts.has(sector) else Sector.DeepLinks.neighbors(sector).size()
		_density_cells = counts
		_bridge_counts = bridges
	var visible := cells if cells.get_area() <= MAX_ATLAS_SECTORS else Rect2i()
	if visible != _atlas_sector_rect:
		var signals: Dictionary[int, Vector2] = {}
		for y in range(visible.position.y, visible.end.y):
			for x in range(visible.position.x, visible.end.x):
				var sector := Vector2i(x, y)
				for id in Sector.sector_system_ids(sector, _legacy):
					signals[id] = _atlas_signals[id] if _atlas_signals.has(id) else _project(id, false, _legacy)
		_atlas_sector_rect = visible
		_atlas_signals = signals
		if _sparse_atlas():
			_update_points()
	queue_redraw()


func _visible_atlas_sectors() -> Rect2i:
	if not _atlas or _elevation or size.x < 64.0 or size.y < 64.0:
		return Rect2i()
	var center := _center + _view_offset
	var half_span := size * 0.5 / _pixels_per_light_year()
	var first := Vector2i(((center - half_span) / Sector.SECTOR_SIZE).floor())
	var last := Vector2i(((center + half_span) / Sector.SECTOR_SIZE).floor())
	var visible := Rect2i(first, last - first + Vector2i.ONE).intersection(Sector.galaxy_bounds(_legacy))
	return visible if visible.get_area() <= MAX_DENSITY_CELLS else Rect2i()


func _atlas_core() -> Vector2:
	return _project(Sector.GALAXY_CENTER_SYSTEM, _elevation, _legacy)


func _bound_offset(offset: Vector2) -> Vector2:
	var visible_span := size / _pixels_per_light_year()
	var limit := (_extent * 0.5 - visible_span * 0.18).max(Vector2.ZERO)
	if _atlas and not _elevation:
		# Even the last sector on each axis must be inspectable at the reticle.
		limit = _extent * 0.5 - Vector2.ONE * (Sector.SECTOR_SIZE * 0.5)
	return offset.clamp(-limit, limit)


func _update_frame() -> void:
	if _atlas:
		var density: Dictionary = _density_layer(_elevation, _legacy)
		var frame: Rect2 = density.bounds
		_center = frame.get_center()
		_extent = frame.size
		return
	if _systems.is_empty():
		_center = Vector2.ZERO
		_origin = Vector3.ZERO
		_extent = Vector2.ONE
		return
	var low := Vector3(INF, INF, INF)
	var high := Vector3(-INF, -INF, -INF)
	for point in _positions.values():
		low = low.min(point)
		high = high.max(point)
	if showing_milky_way_center():
		var solar := Sector.system_position3(Sector.SOLAR_SYSTEM)
		low = solar.min(Sector.GALACTIC_CENTER_LY)
		high = solar.max(Sector.GALACTIC_CENTER_LY)
	elif _detailed:
		var corner := Vector2(Sector.sector_coordinates(_focus, _legacy)) * Sector.SECTOR_SIZE
		low.x = corner.x
		high.x = corner.x + Sector.SECTOR_SIZE
		low.y = corner.y
		high.y = corner.y + Sector.SECTOR_SIZE
		low.z = minf(low.z, -Sector.SECTOR_SIZE * 0.5)
		high.z = maxf(high.z, Sector.SECTOR_SIZE * 0.5)
	_origin = (low + high) * 0.5
	_center = _map_plane(_origin, _elevation)
	_extent = _map_plane(high - low, _elevation).abs().max(Vector2.ONE)


func marker_position(id: int) -> Vector2:
	# Route nodes can be outside the bounded visible-sector cache. Project them
	# on demand; never replace a known route endpoint with the atlas centre.
	if (_sparse_atlas() or _astronomy) and _known_systems.has(id) and not _points.has(id):
		var coordinates := Sector.system_position3(id, _legacy)
		_points[id] = _map_plane(coordinates, _elevation) if _orbit_angles.is_zero_approx() else _project_orbit(coordinates, _view_basis())
	return _project_to_view(_points.get(id, _center))


func _project_to_view(point: Vector2) -> Vector2:
	return size * 0.5 + (point - _center - _view_offset) * _pixels_per_light_year()


static func _project(id: int, elevation: bool, legacy := false) -> Vector2:
	return _map_plane(Sector.system_position3(id, legacy), elevation)


static func _map_plane(coordinates: Vector3, elevation: bool) -> Vector2:
	return Vector2(coordinates.x, -coordinates.z if elevation else coordinates.y)


func system_at(point: Vector2) -> int:
	if size.x < 64.0 or size.y < 64.0:
		return -1
	var bounds := Rect2(Vector2.ZERO, size)
	if not bounds.has_point(point):
		return -1
	var visible_bounds := bounds.grow(-3.0)
	var nearest := -1
	var pick_radius := 18.0 if _astronomy else (40.0 if _detailed else 30.0)
	var limit := pick_radius * pick_radius
	for id in _marker_ids():
		var marker := marker_position(id)
		if not visible_bounds.has_point(marker):
			continue
		var distance := marker.distance_squared_to(point)
		if distance <= limit:
			nearest = id
			limit = distance
	return nearest


func _marker_ids() -> Array[int]:
	if showing_milky_way_center():
		return [Sector.SOLAR_SYSTEM]
	if not _atlas or (not atlas_is_local() and _systems.size() <= Sector.SYSTEM_COUNT):
		return _systems
	var markers: Array[int] = []
	if atlas_is_local():
		for id: int in _atlas_signals:
			if _known_systems.has(id):
				markers.append(id)
		return markers
	# Density stays readable after thousands of discoveries. Show the
	# navigation anchors at galaxy scale and individual stars at sector scale.
	for id: int in [current, candidate, planned]:
		if _known_systems.has(id) and id not in markers:
			markers.append(id)
	if _bridge_origin >= 0:
		for id: int in [_bridge_origin] + _bridge_exits:
			if id not in markers:
				markers.append(id)
	return markers


func _pixels_per_light_year() -> float:
	var margin := 126.0
	if _atlas:
		margin = minf(38.0, minf(size.x, size.y) * 0.12)
	var span := (size - Vector2.ONE * margin).max(Vector2.ONE)
	return minf(span.x / _extent.x, span.y / _extent.y) * _zoom


func _draw() -> void:
	if size.x < 64.0 or size.y < 64.0:
		return
	var bounds := Rect2(Vector2.ZERO, size)
	draw_rect(bounds, FIELD)
	if _atlas:
		if not atlas_is_local():
			_draw_density(bounds)
		if atlas_shows_cells():
			_draw_atlas_sectors(bounds)
		_draw_atlas_core(bounds)
	elif showing_milky_way_center():
		_draw_milky_way_center(bounds)
	elif _detailed:
		_draw_sector_border()
	var active := _route_path(planned_path, planned)
	var preview_fallback := -1 if not active.is_empty() and candidate == active[-1] else candidate
	var preview := _route_path(preview_path, preview_fallback)
	if preview == active:
		preview = []
	_draw_routes(active, preview)
	var visible_ids: Array[int] = []
	var visible_bounds := bounds.grow(-3.0)
	for id: int in _marker_ids():
		var point := marker_position(id)
		if not visible_bounds.has_point(point):
			continue
		if _astronomy and not _known_systems.has(id) and id != candidate and id != Sector.SOLAR_SYSTEM:
			draw_circle(point, 1.6, Color(MUTED, 0.56), true, -1.0, true)
			continue
		visible_ids.append(id)
	for id in visible_ids:
		_draw_marker(id, active)
	_label_boxes.clear()
	# Route endpoints receive space before optional intermediate captions.
	var order := visible_ids.duplicate()
	order.sort_custom(func(a: int, b: int) -> bool:
		return _label_priority(a, active, preview) < _label_priority(b, active, preview))
	for id: int in order:
		if (_atlas or _zoom < 1.5 and order.size() > 40) and _label_priority(id, active, preview) >= 4:
			continue
		_draw_label(id, active, preview, visible_ids)
		if _label_boxes.size() >= MAX_LABELS:
			break
	draw_rect(bounds.grow(-0.5), BORDER, false, 1.0)
	_draw_scale()
	if _atlas and not _elevation:
		if atlas_shows_cells():
			_draw_reticle()
		elif size.x >= 410.0 and size.y >= 146.0:
			_draw_density_key()
	var legend := "X →  Z ↑" if _elevation else "X →  Y ↓"
	if not _orbit_angles.is_zero_approx():
		var tilt := _orbit_angles.y + (PI * 0.5 if _elevation else 0.0)
		legend = "Азимут %d° · Наклон %d°" % [roundi(rad_to_deg(_orbit_angles.x)), roundi(rad_to_deg(wrapf(tilt, -PI, PI)))]
	var font := ThemeDB.fallback_font
	var legend_width := font.get_string_size(legend, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
	draw_string(font, size - Vector2(legend_width + 16.0, 17.0), legend, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, MUTED)


func _draw_density(bounds: Rect2) -> void:
	var density := _density_layer(_elevation, _legacy)
	var world: Rect2 = density.bounds
	var texture: ImageTexture = density.texture
	var viewport_rect := Rect2(_project_to_view(world.position), world.size * _pixels_per_light_year())
	if _elevation and viewport_rect.size.y < 3.0:
		viewport_rect.position.y = viewport_rect.get_center().y - 1.5
		viewport_rect.size.y = 3.0
	var clipped := viewport_rect.intersection(bounds)
	if not clipped.has_area():
		return
	var factor := texture.get_size() / viewport_rect.size
	var source := Rect2((clipped.position - viewport_rect.position) * factor, clipped.size * factor)
	draw_texture_rect_region(texture, clipped, source)


static func _density_palette() -> PackedColorArray:
	if _palette.is_empty():
		for i in range(256):
			var k := 1
			while k < DENSITY_STOPS.size() - 1 and i > DENSITY_STOPS[k]:
				k += 1
			var weight := clampf(inverse_lerp(DENSITY_STOPS[k - 1], DENSITY_STOPS[k], i), 0.0, 1.0)
			_palette.append(DENSITY_COLOURS[k - 1].lerp(DENSITY_COLOURS[k], weight))
	return _palette


static func _density_layer(elevation: bool, legacy := false) -> Dictionary:
	var key := int(elevation) + 2 * int(legacy)
	if _density_by_projection.has(key):
		return _density_by_projection[key]
	var sectors := Sector.galaxy_bounds(legacy)
	var world := Rect2(Vector2(sectors.position) * Sector.SECTOR_SIZE, Vector2(sectors.size) * Sector.SECTOR_SIZE)
	var side := LEGACY_DENSITY_SIDE if legacy else ATLAS_DENSITY_SIDE
	var samples := PackedByteArray()
	if legacy:
		samples.resize(side * side)
		for y in range(side):
			var sy := sectors.position.y + floori((y + 0.5) * sectors.size.y / side)
			for x in range(side):
				var sx := sectors.position.x + floori((x + 0.5) * sectors.size.x / side)
				samples[y * side + x] = mini(255, Sector.campaign_sector_count(Vector2i(sx, sy), true) * 4)
	else:
		samples = Sector.galaxy_density_pixels()
	if elevation:
		world.position.y = -Sector.SECTOR_SIZE
		world.size.y = 2.0 * Sector.SECTOR_SIZE
		# The edge-on overview collapses the entire Y axis, rather than
		# mistaking one row through the core for the whole galaxy.
		var profile := PackedByteArray()
		profile.resize(side)
		for x in range(side):
			var total := 0
			for y in range(side):
				total += samples[y * side + x]
			profile[x] = roundi(float(total) / side)
		samples = profile
	var image := _density_image(samples, side, elevation)
	image.generate_mipmaps()
	var layer := {"bounds": world, "texture": ImageTexture.create_from_image(image)}
	_density_by_projection[key] = layer
	return layer


static func _density_image(samples: PackedByteArray, side: int, elevation: bool) -> Image:
	var palette := _density_palette()
	var colours := PackedInt64Array()
	for colour in palette:
		colours.append(colour.to_abgr32())
	var pixels := PackedByteArray()
	pixels.resize(samples.size() * 4)
	for i in range(samples.size()):
		var intensity := samples[i]
		# Suppress the repeating 4-pixel pattern of the densest tiles on
		# the overview only. Never spread a nonzero sample into a void.
		if intensity > 64 and i > side and i < samples.size() - side - 1 and i % side > 0 and i % side < side - 1:
			var center := samples[i - 1] + 2 * intensity + samples[i + 1]
			var above := samples[i - side - 1] + 2 * samples[i - side] + samples[i - side + 1]
			var below := samples[i + side - 1] + 2 * samples[i + side] + samples[i + side + 1]
			intensity = (above + 2 * center + below + 8) >> 4
		pixels.encode_u32(i * 4, colours[intensity])
	return Image.create_from_data(side, 1 if elevation else side, false, Image.FORMAT_RGBA8, pixels)


func _draw_atlas_sectors(bounds: Rect2) -> void:
	var pitch := Sector.SECTOR_SIZE * _pixels_per_light_year()
	var cell_size := Vector2.ONE * pitch
	var palette := _density_palette()
	var focus := atlas_center_sector()
	var opacity := 1.0 - smoothstep(1000.0, float(MAX_DENSITY_CELLS), _density_rect.get_area())
	# Fade the colour into the background as individual signals take over.
	var tint := lerpf(0.82, 0.12, smoothstep(10.0, 62.0, pitch))
	var lines := smoothstep(12.0, 42.0, pitch)
	for cell: Vector2i in _density_cells:
		var corner := _project_to_view(Vector2(cell) * Sector.SECTOR_SIZE)
		var rect := Rect2(corner, cell_size).intersection(bounds)
		if not rect.has_area():
			continue
		var strength := mini(255, _density_cells[cell] * 4)
		var colour := FIELD.lerp(palette[strength], tint)
		draw_rect(rect, Color(colour, opacity))
		if lines > 0.0:
			draw_rect(rect, Color(BORDER, 0.68 * lines), false, 1.0)
		if cell == focus and minf(rect.size.x, rect.size.y) > 1.5:
			draw_rect(rect.grow(-0.75), Color(MINT, 0.7), false, 1.5)
		if pitch >= 28.0 and _bridge_counts.get(cell, 0) > 0:
			var hint := corner + Vector2(7, 7)
			if bounds.grow(-5.0).has_point(hint):
				_draw_bridge_marker(hint, 3.5)
	var interior := bounds.grow(-3.0)
	for id: int in _atlas_signals:
		if _known_systems.has(id):
			continue
		var point := _project_to_view(_atlas_signals[id])
		if interior.has_point(point):
			var colour := AMBER if Sector.is_astronomical_system(id) else MUTED
			draw_circle(point, clampf(pitch * 0.025, 1.3, 2.3), Color(colour, 0.65), true, -1.0, true)


func _draw_reticle() -> void:
	var center := size * 0.5
	for axis: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(center + axis * 7.0, center + axis * 12.0, Color(MINT, 0.84), 1.25, true)


func _draw_density_key() -> void:
	var font := ThemeDB.fallback_font
	var baseline := size.y - 17.0
	var palette := _density_palette()
	draw_string(font, Vector2(18, baseline), "0", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)
	for i in range(62):
		draw_rect(Rect2(32.0 + 1.5 * i, baseline - 8.0, 1.6, 6), palette[i * 4])
	draw_string(font, Vector2(131, baseline), "62 системы в секторе", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, MUTED)


func _draw_atlas_core(bounds: Rect2) -> void:
	var point := _project_to_view(_atlas_core())
	_draw_core_marker(point, "Ядро", bounds)


func _draw_milky_way_center(bounds: Rect2) -> void:
	var coordinates := Sector.GALACTIC_CENTER_LY
	var point := _map_plane(coordinates, _elevation) if _orbit_angles.is_zero_approx() else _project_orbit(coordinates, _view_basis())
	_draw_core_marker(_project_to_view(point), "Центр Млечного Пути", bounds)


func _draw_core_marker(point: Vector2, caption: String, bounds: Rect2) -> void:
	if not bounds.grow(-16.0).has_point(point):
		return
	draw_arc(point, 12.0, 0.0, TAU, 28, AMBER, 1.5, true)
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14).x
	var origin := Vector2(clampf(point.x + 19.0, 8.0, size.x - width - 8.0), point.y - 13.0)
	draw_string(font, origin, caption, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, AMBER)


func _draw_sector_border() -> void:
	var bounds := Rect2(Vector2.ZERO, size).grow(-1.0)
	var basis := _view_basis()
	var corners := PackedVector2Array()
	for direction: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var offset := direction * _extent * 0.5
		var plane_point := Vector3(offset.x, 0.0, -offset.y) if _elevation else Vector3(offset.x, offset.y, 0.0)
		corners.append(_project_to_view(_project_orbit(_origin + plane_point, basis)))
	for index in range(corners.size()):
		var edge := _clip_segment(corners[index], corners[(index + 1) % corners.size()], bounds)
		if edge.size() == 2:
			draw_line(edge[0], edge[1], Color(BORDER, 0.85), 1.0, true)


func _route_path(requested: Array[int], fallback: int) -> Array[int]:
	var path: Array[int] = requested.duplicate()
	if path.is_empty() and _known_systems.has(current) and _known_systems.has(fallback) and current != fallback:
		path = [current, fallback]
	if path.size() < 2 or path.size() > _known_systems.size() or path[0] != current:
		return []
	var visited: Dictionary[int, bool] = {}
	for step in range(path.size()):
		var id := path[step]
		if not _known_systems.has(id) or visited.has(id):
			return []
		if step > 0 and not _leg_reachable(path[step - 1], id):
			return []
		visited[id] = true
	return path


func _has_edge(path: Array[int], a: int, b: int) -> bool:
	for step in range(1, path.size()):
		if (path[step - 1] == a and path[step] == b) or (path[step - 1] == b and path[step] == a):
			return true
	return false


func _draw_bridge_marker(point: Vector2, radius: float) -> void:
	var marker := PackedVector2Array([point + Vector2.UP * radius, point + Vector2.RIGHT * radius,
		point + Vector2.DOWN * radius, point + Vector2.LEFT * radius, point + Vector2.UP * radius])
	draw_polyline(marker, BRIDGE, 1.5, true)


func _draw_bridges(active: Array[int], preview: Array[int]) -> void:
	if _bridge_origin < 0 or _detailed or _astronomy or _legacy:
		return
	var bounds := Rect2(Vector2.ZERO, size).grow(-3.0)
	var start := marker_position(_bridge_origin)
	var visible_link := false
	for id in _bridge_exits:
		var end := marker_position(id)
		if end.distance_squared_to(start) < 30.0 * 30.0:
			continue
		var clipped := _clip_segment(start, end, bounds)
		if clipped.size() != 2 or clipped[0].distance_squared_to(clipped[1]) < 4.0:
			continue
		visible_link = true
		if not _has_edge(active, _bridge_origin, id) and not _has_edge(preview, _bridge_origin, id):
			draw_dashed_line(clipped[0], clipped[1], Color(BRIDGE, 0.70), 1.8, 5.0, true, true)
		if bounds.grow(-10.0).has_point(end):
			draw_arc(end, 9.0, 0, TAU, 28, BRIDGE, 1.4, true)
	if visible_link and bounds.grow(-12.0).has_point(start):
		_draw_bridge_marker(start, 11.0)


func _draw_routes(active: Array[int], preview: Array[int]) -> void:
	_draw_bridges(active, preview)
	if not _atlas and not _astronomy and _systems.has(current) and (_detailed or _systems.size() <= 32):
		for id in _systems:
			if (current == _bridge_origin and id in _bridge_exits) or not _leg_reachable(current, id) \
					or _has_edge(active, current, id) or _has_edge(preview, current, id):
				continue
			_draw_leg(current, id, Color("425e69"), 1.1, true, false)
	for step in range(1, active.size()):
		_draw_leg(active[step - 1], active[step], MINT, 2.6, false, true)
	for step in range(1, preview.size()):
		var shift := 4.0 if _has_edge(active, preview[step - 1], preview[step]) else 0.0
		_draw_leg(preview[step - 1], preview[step], AMBER, 1.8, true, true, shift)


func _leg_points(a: int, b: int, shift := 0.0) -> PackedVector2Array:
	var listed := _known_systems.has(a) and _known_systems.has(b) if _atlas or _astronomy else _systems.has(a) and _systems.has(b)
	if not listed or not _leg_reachable(a, b):
		return PackedVector2Array()
	var origin := marker_position(a)
	var end := marker_position(b)
	var distance := origin.distance_to(end)
	if distance <= 2.0:
		return PackedVector2Array()
	var direction := origin.direction_to(end)
	var offset := direction.orthogonal() * shift
	var clearance := minf(10.0, distance * 0.28)
	return PackedVector2Array([origin + direction * clearance + offset, end - direction * clearance + offset])


func _leg_reachable(a: int, b: int) -> bool:
	var units := int(jump_tariff.call(a, b)) if jump_tariff.is_valid() else 0
	return units > 0 and units <= jump_capacity


func _draw_leg(a: int, b: int, tint: Color, width: float, dashed: bool, arrow: bool, shift := 0.0) -> void:
	var points := _leg_points(a, b, shift)
	if points.is_empty():
		return
	var bounds := Rect2(Vector2.ZERO, size).grow(-3.0)
	var visible := _clip_segment(points[0], points[1], bounds)
	if visible.size() != 2 or visible[0].distance_squared_to(visible[1]) < 1.0:
		return
	if dashed:
		draw_dashed_line(visible[0], visible[1], tint, width, 7.0, true, true)
	else:
		draw_line(visible[0], visible[1], Color(tint, 0.12), width + 4.0, true)
		draw_line(visible[0], visible[1], tint, width, true)
	if arrow and bounds.grow(-8.0).has_point(points[1]):
		var direction := visible[0].direction_to(visible[1])
		var length := minf(10.0, visible[0].distance_to(visible[1]) * 0.45)
		var side := direction.orthogonal() * length * 0.52
		var base := points[1] - direction * length
		draw_colored_polygon(PackedVector2Array([points[1], base + side, base - side]), tint)


static func _clip_segment(start: Vector2, end: Vector2, bounds: Rect2) -> PackedVector2Array:
	var delta := end - start
	var enter := 0.0
	var exit := 1.0
	for axis in range(2):
		if is_zero_approx(delta[axis]):
			if start[axis] < bounds.position[axis] or start[axis] > bounds.end[axis]:
				return PackedVector2Array()
			continue
		var first := (bounds.position[axis] - start[axis]) / delta[axis]
		var last := (bounds.end[axis] - start[axis]) / delta[axis]
		enter = maxf(enter, minf(first, last))
		exit = minf(exit, maxf(first, last))
		if enter > exit:
			return PackedVector2Array()
	return PackedVector2Array([start + delta * enter, start + delta * exit])


func _draw_marker(id: int, active: Array[int]) -> void:
	var system := Sector.system(id)
	var point := marker_position(id)
	var bounds := Rect2(Vector2.ZERO, size)
	var accent: Color = system.accent
	var scale := _marker_scale(id, active)
	if bounds.grow(-11.0 * scale).has_point(point):
		draw_circle(point, 10.0 * scale, Color(accent, 0.15), true, -1.0, true)
	var core := 4.8 * scale if bounds.grow(-6.0).has_point(point) else 2.0
	draw_circle(point, core, accent, true, -1.0, true)
	if scale >= 0.8:
		draw_circle(point, core * 0.42, accent.lerp(Color.WHITE, 0.65), true, -1.0, true)
	if contested.has(id) and bounds.grow(-20.0).has_point(point):
		var warning := point + Vector2(13, -12)
		draw_circle(warning, 6.0, FIELD, true, -1.0, true)
		draw_arc(warning, 5.0, 0.0, TAU, 18, AMBER, 1.3, true)
		draw_line(warning - Vector2(0, 3), warning, AMBER, 1.3, true)
		draw_circle(warning + Vector2(0, 2.3), 0.8, AMBER, true, -1.0, true)
	if id == current and bounds.grow(-28.0).has_point(point):
		var pointer := PackedVector2Array([point + Vector2(0, -16), point + Vector2(5, -24), point + Vector2(-5, -24)])
		draw_colored_polygon(pointer, MINT)
	if id == candidate and bounds.grow(-17.0).has_point(point):
		var color := MINT if active.has(id) or id == current else AMBER
		for index in range(4):
			var angle := index * TAU * 0.25 + 0.17
			draw_arc(point, 14.0, angle, angle + 1.17, 12, color, 1.7, true)
	if active.size() > 2 and (id == active[1] or id == active.back()) and bounds.grow(-13.0).has_point(point):
		draw_arc(point, 11.0, 0.0, TAU, 32, MINT, 1.3, true)


func _marker_scale(id: int, active: Array[int]) -> float:
	if id == current or id == candidate or active.has(id):
		return 1.0
	if _atlas:
		return 0.40
	return 0.85 if _detailed else 0.65


func _label_priority(id: int, active: Array[int], preview: Array[int]) -> int:
	if id == current:
		return 0
	if not active.is_empty() and id == active.back():
		return 1
	if active.size() > 2 and id == active[1]:
		return 2
	if id == candidate or (not preview.is_empty() and id == preview.back()):
		return 3
	return 4 + id


func _draw_label(id: int, active: Array[int], preview: Array[int], visible_ids: Array[int]) -> void:
	var point := marker_position(id)
	var annotation := ""
	var tint := MINT
	if id == current:
		annotation = "Корабль"
	elif not active.is_empty() and id == active.back():
		annotation = "Цель маршрута"
	elif active.size() > 2 and id == active[1]:
		annotation = "Следующий"
	elif active.has(id):
		annotation = "Переход %d" % active.find(id)
	elif not preview.is_empty() and id == preview.back():
		annotation = "Просмотр"
		tint = AMBER
	elif id == candidate:
		annotation = "Выбрано"
		tint = AMBER
	var font := ThemeDB.fallback_font
	var name: String = Sector.system(id).name
	for sizes: Vector2i in [Vector2i(19, 13), Vector2i(16, 12)]:
		var name_width := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sizes.x).x
		var note_width := font.get_string_size(annotation, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sizes.y).x
		var extent := Vector2(maxf(name_width, note_width) + 16.0, sizes.x + sizes.y + 11.0 if not annotation.is_empty() else sizes.x + 8.0)
		for at: Vector2 in [point + Vector2(-extent.x * 0.5, 18.0), point - Vector2(extent.x * 0.5, 28.0 + extent.y), point + Vector2(20.0, -extent.y * 0.5), point - Vector2(20.0 + extent.x, extent.y * 0.5)]:
			var box := Rect2(at.clamp(Vector2.ONE * 8.0, (size - extent - Vector2.ONE * 8.0).max(Vector2.ONE * 8.0)), extent)
			var blocked := not Rect2(Vector2.ZERO, size).encloses(box)
			for other in _label_boxes:
				if box.grow(3.0).intersects(other):
					blocked = true
					break
			if blocked:
				continue
			for system_id in visible_ids:
				var scale := _marker_scale(system_id, active)
				if box.intersects(Rect2(marker_position(system_id) - Vector2(11.0, 16.0) * scale, Vector2(22.0, 27.0) * scale)):
					blocked = true
					break
			if blocked:
				continue
			_label_boxes.append(box)
			draw_rect(box, FIELD)
			draw_string(font, box.position + Vector2((extent.x - name_width) * 0.5, sizes.x + 1.0), name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sizes.x, TEXT)
			if not annotation.is_empty():
				draw_string(font, box.position + Vector2((extent.x - note_width) * 0.5, sizes.x + sizes.y + 5.0), annotation, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sizes.y, tint)
			return


func _draw_scale() -> void:
	var pixels := _pixels_per_light_year()
	var limit := minf(100.0, size.x * 0.20) / pixels
	var magnitude := pow(10.0, floorf(log(limit) / log(10.0)))
	var units := magnitude
	if magnitude * 5.0 <= limit:
		units *= 5.0
	elif magnitude * 2.0 <= limit:
		units *= 2.0
	var left := Vector2(22, 27)
	var right := left + Vector2(pixels * units, 0)
	draw_line(left, right, MUTED, 1.0, true)
	draw_line(left - Vector2(0, 4), left + Vector2(0, 4), MUTED, 1.0, true)
	draw_line(right - Vector2(0, 4), right + Vector2(0, 4), MUTED, 1.0, true)
	var label := ("%.3f" % units).rstrip("0").rstrip(".").replace(".", ",")
	draw_string(ThemeDB.fallback_font, right + Vector2(10, 5), "%s св. л." % label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 14, MUTED)

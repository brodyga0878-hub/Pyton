extends SceneTree

const Flight := preload("res://scripts/flight_sim.gd")
const Sector := preload("res://scripts/sector_catalog.gd")
const Chart := preload("res://scripts/galaxy_chart.gd")
const GalaxyMap := preload("res://scripts/galaxy_map.gd")

var _canvas: SubViewport
var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	_canvas = SubViewport.new()
	_canvas.size = Vector2i(1280, 720)
	root.add_child(_canvas)
	var pilot := Flight.new()
	var map := GalaxyMap.new()
	_canvas.add_child(map)
	map.open(pilot)
	await process_frame
	var before := pilot.snapshot()
	map._toggle_atlas()
	await process_frame
	_expect(map._mode_label.text.replace(" ", "").contains(str(Sector.STREAMED_SYSTEM_LIMIT))
		and map._scope_label.text.replace(" ", "").contains(str(Sector.GALAXY_SYSTEM_COUNT)),
		"Campaign total and combined catalogue total are labelled separately")
	_test_layers()
	_test_pinch(map)
	await _test_zoom_levels(map)
	_expect(pilot.snapshot() == before, "Inspecting the density map never adds discoveries or changes flight state")
	await _test_reference(map)
	await _test_legacy(map)
	await _test_directory(map)
	_canvas.queue_free()
	await process_frame
	print("Density atlas: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _test_layers() -> void:
	var face := Chart._density_layer(false)
	var profile := Chart._density_layer(true)
	var legacy := Chart._density_layer(false, true)
	_expect(face.texture.get_size() == Vector2(512, 512) and profile.texture.get_size() == Vector2(512, 1)
		and face.texture == Chart._density_layer(false).texture, "Reuse full-resolution face and edge-on textures")
	_expect(legacy.texture != face.texture and legacy.bounds != face.bounds
		and legacy.bounds.position == Vector2(Sector.galaxy_bounds(true).position) * Sector.SECTOR_SIZE,
		"Legacy projection has its own bounds and does not replace the new density cache")
	var palette := Chart._density_palette()
	_expect(palette[0] == Chart.FIELD and palette[32].get_luminance() > palette[0].get_luminance()
		and palette[248].get_luminance() > palette[32].get_luminance(), "Empty, arm and core colours are distinct")
	var image := Chart._density_image(Sector.galaxy_density_pixels(), 512, false)
	_expect(image.get_pixel(0, 0).is_equal_approx(Chart.FIELD) and image.get_pixel(256, 256).r > 0.9,
		"Overview colour conversion leaves the corner blank and the centre warm")


func _test_pinch(map: GalaxyMap) -> void:
	var chart: Chart = map._chart
	var initial := map._candidate
	var midpoint := chart.get_global_rect().get_center() + Vector2(18, 12)
	var offset := Vector2(64, 0)
	var pivot := chart._center + Vector2(18, 12) / chart._pixels_per_light_year()
	_touch(7, midpoint - offset, true)
	_touch(9, midpoint + offset, true)
	_drag(7, midpoint - offset, midpoint - 2 * offset)
	_drag(9, midpoint + offset, midpoint + 2 * offset)
	_expect(is_equal_approx(chart._zoom, 2.0) and not map._zoom_out_button.disabled
		and chart._project_to_view(pivot).distance_to(chart.size * 0.5 + Vector2(18, 12)) < 0.05,
		"Spreading two fingers doubles the magnification around their shared anchor")
	_touch(7, midpoint - 2 * offset, false)
	var slide := Vector2(22, -9)
	_drag(9, midpoint + 2 * offset, midpoint + 2 * offset + slide)
	_touch(9, midpoint + 2 * offset + slide, false)
	_expect(map._candidate == initial and map._pinch_pointer == -1 and map._chart_pointer == -1
		and chart._project_to_view(pivot).distance_to(chart.size * 0.5 + Vector2(18, 12) + slide) < 0.05,
		"The remaining finger can pan without accidentally selecting a destination")
	_touch(7, midpoint - offset, true)
	_touch(9, midpoint + offset, true)
	map.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_expect(map._pinch_pointer == -1 and map._chart_pointer == -1, "Backgrounding releases both fingers")


func _test_zoom_levels(map: GalaxyMap) -> void:
	var chart: Chart = map._chart
	chart.reset_view()
	var target_pitch := chart.size.x / 34.0
	chart.zoom_by(target_pitch / (Sector.SECTOR_SIZE * chart._pixels_per_light_year()), chart.size * 0.5, true)
	await process_frame
	_expect(chart.atlas_shows_cells() and not chart.atlas_is_local() and chart._atlas_signals.is_empty()
		and chart._density_cells.size() <= Chart.MAX_DENSITY_CELLS, "Intermediate zoom loads only bounded sector counts")
	map._go_to_core()
	await process_frame
	var core := chart.atlas_center_sector()
	_expect(core == Sector.GALAXY_CENTER_SECTOR and chart._density_cells[core] == 22
		and map._scope_label.text.contains("Систем 22") and chart._atlas_signals.has(Sector.GALAXY_CENTER_SYSTEM),
		"The core reticle, caption, actual signals and native sector count agree")
	chart.pan_by(Vector2.ONE * 100000000.0)
	map._refresh_atlas_caption()
	await process_frame
	var edge := Sector.galaxy_bounds().position
	_expect(chart.atlas_is_local() and chart.atlas_center_sector() == edge and chart._density_cells[edge] == 0
		and chart._atlas_signals.is_empty() and chart.system_at(chart.size * 0.5) == -1
		and map._scope_label.text.contains("Пусто"), "An empty edge stays blank after leaving the crowded core")
	var solar := Sector.sector_coordinates(Sector.SOLAR_SYSTEM)
	var target := (Vector2(solar) + Vector2.ONE * 0.5) * Sector.SECTOR_SIZE
	chart.pan_by((chart._center + chart._view_offset - target) * chart._pixels_per_light_year())
	map._refresh_atlas_caption()
	await process_frame
	_expect(chart.atlas_center_sector() == solar and chart._atlas_signals.has(Sector.SOLAR_SYSTEM)
		and map._scope_label.text.contains("Каталог +%d" % Sector.astronomical_sector_system_ids(solar).size()),
		"Solar-sector catalogue signals are separate from the campaign count")
	var suns: Array[int] = []
	for id: int in Sector.sector_system_ids(solar):
		if Sector.sector_reference(id).get("name") == "Sol":
			suns.append(id)
	_expect(suns == [Sector.SOLAR_SYSTEM], "The atlas has one historical Sol reference, attached to the solar target")
	map._toggle_projection()
	await process_frame
	_expect(map._scope_label.text.contains("X/Z") and not chart.atlas_shows_cells() and chart._atlas_signals.is_empty(),
		"Edge-on overview discards XY cells and signal data")


func _test_reference(map: GalaxyMap) -> void:
	var pilot := Flight.new()
	var state := pilot.snapshot()
	var id := Sector.GALAXY_CENTER_SYSTEM
	state.cartography["sector_systems"] = [[0.0, [id]]]
	if not _expect(pilot.restore(state), "Restore a voyage with the core already discovered"):
		return
	map.open(pilot)
	map._select_system(id)
	await process_frame
	var ref := Sector.sector_reference(id)
	_expect(not ref.is_empty() and map._source_star.is_visible_in_tree() and map._source_star.text.contains(ref.name)
		and map._source_star.text.contains("%d / %d" % [ref.x, ref.y]) and map._destination.text == Sector.system(id).name,
		"Known system shows its DOS name and native sector separately from the campaign name")
	map._toggle_astronomy()
	await process_frame
	_expect(map._mode_label.text.contains("HYG") and not map._source_star.visible
		and map._source_star.text.is_empty(), "Switching to astronomy clears the DOS reference")


func _test_legacy(map: GalaxyMap) -> void:
	var pilot := Flight.new()
	var state := pilot.snapshot()
	state.erase("galaxy_layout")
	var core := Sector.GALAXY_CENTER_SYSTEM
	state.cartography["sector_systems"] = [[0.0, [core]]]
	if not _expect(pilot.restore(state) and pilot.legacy_galaxy(), "An old core discovery retains its old positions"):
		return
	var before := pilot.snapshot()
	map.open(pilot)
	map._select_system(core)
	map._go_to_core()
	await process_frame
	var chart: Chart = map._chart
	_expect(chart.atlas_center_sector() == Vector2i(128, -48) and chart._atlas_signals.has(core)
		and chart.system_at(chart.size * 0.5) == core and chart._atlas_core() == Chart._project(core, false, true),
		"Old core target, marker, caption and sector all use legacy coordinates")
	_expect(map._mode_label.text.contains("Прежняя сетка") and map._scope_label.text.contains("128 / -48")
		and not map._source_star.visible and pilot.snapshot() == before, "Legacy mode is explicit and has no false DOS name")
	map.open(Flight.new())
	map._go_to_core()
	await process_frame
	_expect(chart.atlas_center_sector() == Sector.GALAXY_CENTER_SECTOR and chart.system_at(chart.size * 0.5) == -1
		and not map._mode_label.text.contains("Прежняя сетка"), "Opening a new flight clears legacy projections and discoveries")


func _test_directory(map: GalaxyMap) -> void:
	var pilot := Flight.new()
	map.open(pilot)
	map._toggle_directory()
	await process_frame
	_expect(map._campaign_search.is_visible_in_tree() and map._listed_systems() == pilot.known_systems(),
		"Empty directory still lists the original named systems")
	var field := map._campaign_search.get_global_rect().get_center()
	_touch(8, field, true)
	_touch(8, field, false)
	_expect(map._campaign_search.has_focus(), "Touch focuses the campaign search without mouse emulation")
	_search(map, "Lave")
	_expect(map._listed_systems().is_empty() and map._system_buttons.is_empty() and map._plan_button.disabled,
		"An undiscovered historical name cannot be picked in the campaign")
	var examples := {"Lave": Vector2i(-3, -7), "Gateway": Vector2i(-1, 3), "Sol": Vector2i(0, -1)}
	var found := {}
	for title: String in examples:
		for id in Sector.sector_system_ids(examples[title]):
			if Sector.sector_reference(id).get("name") == title:
				pilot.cartography.mark_discovered(id, pilot.orbit_time)
				found[title] = id
	if not _expect(found.size() == 3, "All three native names have a valid flight-system cross-reference"):
		return
	var before := pilot.snapshot()
	map.refresh()
	for title: String in examples:
		var id: int = found[title]
		_search(map, " " + title.to_upper() + " ")
		await process_frame
		if not _expect(map._listed_systems() == [id] and map._system_buttons.has(id)
				and map._system_buttons[id].text.begins_with(title), "Show the exact opened system for " + title):
			continue
		var point: Vector2 = map._system_buttons[id].get_global_rect().get_center()
		_touch(8, point, true)
		_touch(8, point, false)
		await process_frame
		_expect(map._candidate == id and map._source_star.text.contains(title)
			and map._plan_button.disabled == not pilot.route_preview(id).available, "Preserve route restrictions for " + title)
		_search(map, str(Sector.system(id).name).to_upper())
		_expect(map._listed_systems().front() == id, "Russian name and DOS alias share an ID for " + title)
	_search(map, "gat")
	_expect(map._listed_systems() == [found.Gateway], "A partial query searches known DOS names")
	map._toggle_astronomy()
	_expect(map._campaign_search.text.is_empty() and not map._campaign_search.visible
		and map._star_search.visible and map._star_search.text.is_empty(), "Campaign filter never becomes an HYG query")
	map._star_search.text = "HIP 70890"
	map._star_search.text_changed.emit(map._star_search.text)
	map._toggle_astronomy()
	map._toggle_directory()
	_expect(map._star_search.text.is_empty() and map._campaign_search.text.is_empty()
		and map._listed_systems().size() == 3 and pilot.snapshot() == before,
		"Changing modes clears filters without affecting the original named directory, route or discoveries")


func _search(map: GalaxyMap, query: String) -> void:
	map._campaign_search.text = query
	map._campaign_search.text_changed.emit(query)


func _touch(id: int, point: Vector2, down: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = id
	event.position = point
	event.pressed = down
	_canvas.push_input(event, true)


func _drag(id: int, start: Vector2, end: Vector2) -> void:
	var event := InputEventScreenDrag.new()
	event.index = id
	event.position = end
	event.relative = end - start
	_canvas.push_input(event, true)


func _expect(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		push_error(label)
	return condition

extends SceneTree

const Catalog := preload("res://scripts/sector_catalog.gd")
const Stars := preload("res://scripts/stellar_catalog.gd")
const Waypoint := preload("res://scripts/stellar_waypoint.gd")
const Flight := preload("res://scripts/flight_sim.gd")
const Map := preload("res://scripts/galaxy_map.gd")

var checks := 0
var failures: Array[String] = []
var view: SubViewport
var map: Map
var exports: Array[Dictionary] = []

func _initialize() -> void:
	call_deferred("run")

func expect(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failures.append(label)
		printerr(label)
	return ok

func run() -> void:
	view = SubViewport.new()
	view.size = Vector2i(854, 480)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(view)
	map = Map.new()
	view.add_child(map)
	var f := Flight.new()
	f.start_solar_voyage()
	map.star_reference_exported.connect(func(text: String, copied: bool) -> void:
		exports.append({"text": text, "copied": copied}))
	map.open(f)
	await process_frame
	await process_frame
	var original := f.snapshot()
	var proxima := Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(70666)
	var alpha_a := Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(71456)
	var alpha_b := Catalog.FIRST_ASTRONOMICAL_STAR + Stars.index_for_hyg(71453)
	var canonical := str(Waypoint.for_system(proxima).canonical_reference)
	await query('{"catalog":"HIP","id":70890}')
	var rect := map._star_copy_button.get_global_rect()
	expect(map._star_copy_button.is_visible_in_tree() and rect.size.y >= 44.0
		and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(rect), "The actual 854px map presents a complete 44px copy touch target in the existing search row")
	expect(not map._star_copy_button.disabled and not f.system_known(proxima) and map._candidate != proxima,
		"A uniquely resolved factual record can be copied without selecting or discovering it")
	tap(map._star_copy_button)
	expect(exports.size() == 1 and exports[0].text == canonical
		and exports[0].copied == DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD),
		"Actual touch exports the validated canonical reference and reports native clipboard availability honestly")
	if DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		expect(DisplayServer.clipboard_get() == canonical and map._star_copy_button.text == "Скопировано",
			"A supported native clipboard contains exactly the copied fact-only reference")
	else:
		expect(map._star_copy_button.text != "Скопировано" and "недоступен" in map._star_copy_button.tooltip_text,
			"Headless export signals the value without pretending that an unavailable clipboard was written")
	expect(f.snapshot() == original and map._plan_button.disabled, "Copying an unknown measured record changes no saved state or route permission")
	await query("GJ 551")
	expect(map._listed_systems() == [proxima] and not map._star_copy_button.disabled
		and f.snapshot() == original, "The public GJ alias resolves the same record in the actual chart without modifying the flight")
	for projection in range(2):
		tap(map._projection_button)
		await process_frame
		tap(map._star_copy_button)
		expect(exports.back().text == canonical and Waypoint.resolve(exports.back().text).system_id == proxima
			and f.snapshot() == original, "Canonical identity and read-only export are identical across both map projections")
	# Paste the exported text through the same real map field, then select it.
	await query(exports.back().text)
	expect(map._listed_systems() == [proxima] and map._system_buttons.has(proxima), "Pasting the copied value resolves the same existing star in the actual navigator")
	tap(map._system_buttons[proxima])
	await process_frame
	expect(map._candidate == proxima and not map._star_copy_button.disabled and f.snapshot() == original,
		"The pasted record remains selectable without modifying the flight")
	await query("Prox")
	expect(map._star_copy_button.disabled, "A partial query cannot export a stale previously selected star")
	tap(map._system_buttons[proxima])
	tap(map._star_copy_button)
	expect(exports.back().text == canonical, "An explicit result touch resolves a partial query before copying")
	await query("HIP 71683")
	tap(map._system_buttons[alpha_a])
	await query("Альфа Центавра")
	var count := exports.size()
	expect(map._candidate == alpha_a and map._star_copy_button.disabled
		and "несколько" in map._star_reference.text, "An ambiguous name invalidates even a matching earlier component selection")
	map._copy_star_reference()
	expect(exports.size() == count, "Direct invocation cannot bypass ambiguous-reference availability")
	tap(map._system_buttons[alpha_a])
	tap(map._star_copy_button)
	var a_text: String = exports.back().text
	expect(Waypoint.resolve(a_text).system_id == alpha_a, "Touching the A component exports its own stable factual identifier")
	tap(map._system_buttons[alpha_b])
	tap(map._star_copy_button)
	expect(exports.back().text != a_text and Waypoint.resolve(exports.back().text).system_id == alpha_b,
		"The independently selected B component produces a distinct reference to the B record")
	count = exports.size()
	await query('{"catalog":"HIP","id":70890,"xyz":[1,2,3]}')
	expect(map._star_copy_button.disabled and map._star_copy_button.text != "Скопировано", "References carrying foreign coordinates remain unavailable and never claim a stale successful copy")
	map._copy_star_reference()
	expect(exports.size() == count, "Invalid references cannot emit or overwrite a previously valid clipboard value")
	await query("HIP 70890")
	# Programmatic text replacement can occur without a text_changed signal.
	map._star_search.text = "HIP 70890.1"
	tap(map._star_copy_button)
	expect(exports.size() == count and map._star_copy_button.disabled,
		"Release revalidates current input instead of copying a cached formerly valid target")
	await query("HIP 70890")
	var point := map._star_copy_button.get_global_rect().get_center()
	send(point, true, false)
	send(point, false, true)
	expect(exports.size() == count, "A cancelled copy touch leaves clipboard and export signal untouched")
	expect(f.scan_galaxy() and f.system_known(proxima), "Ordinary radio discovery opens the real nearby star independently")
	map.refresh()
	var discovered := f.snapshot()
	tap(map._star_copy_button)
	expect(exports.back().text == canonical and f.snapshot() == discovered,
		"Known and unknown states export the same reference without creating a planned route")
	await query("Sol")
	tap(map._star_copy_button)
	expect(exports.back().text == "Sol" and Waypoint.resolve(exports.back().text).system_id == Catalog.SOLAR_SYSTEM,
		"The existing factual Solar origin round-trips without a fabricated HYG identifier")
	view.size = Vector2i(1544, 720)
	await process_frame
	await process_frame
	await query("HIP 70890")
	tap(map._star_copy_button)
	expect(exports.back().text == canonical and Rect2(Vector2.ZERO, Vector2(view.size)).encloses(map._star_copy_button.get_global_rect()),
		"The same copy command and identity work in the full-size map layout")
	if DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		var output := OS.get_environment("ELITE_W03_COPY_CAPTURE")
		if not output.is_empty():
			expect(view.get_texture().get_image().save_png(output) == OK, "Actual GL reference/copy panel capture is written")
	count = exports.size()
	map._toggle_astronomy()
	map._copy_star_reference()
	expect(not map._star_copy_button.is_visible_in_tree() and exports.size() == count,
		"Campaign mode never exports fictional campaign addresses as factual references")
	map.close()
	map._copy_star_reference()
	expect(exports.size() == count and f.snapshot() == discovered, "Closing the map disables copy and preserves the complete flight snapshot")
	view.queue_free()
	await process_frame
	print("Stellar reference native clipboard: %s" % DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD))
	print("Stellar reference touch copy: %d checks, %d failures" % [checks, failures.size()])
	quit(int(not failures.is_empty()))

func query(text: String) -> void:
	map._star_search.text = text
	map._star_search.text_changed.emit(text)
	await process_frame

func tap(button: Button) -> void:
	if not expect(button.is_visible_in_tree() and not button.disabled
		and map._button_at(button.get_global_rect().get_center()) == button, "The real map copy/result/projection control has an enabled touch hit target"):
		return
	var point := button.get_global_rect().get_center()
	send(point, true, false)
	send(point, false, false)

func send(point: Vector2, pressed: bool, canceled: bool) -> void:
	var event := InputEventScreenTouch.new()
	event.index = 61
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	view.push_input(event, true)

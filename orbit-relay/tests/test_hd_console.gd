extends "res://tests/test_dos_console.gd"
## Run the same instrument, touch, docking and recovery scenarios with the
## HD layout selected at startup. Only the source of the artwork differs.

const Symbols := preload("res://scripts/console_symbols.gd")
const Console := preload("res://scripts/flight_console.gd")


func _mode() -> int:
	return Settings.HD_HUD


func _test_art() -> void:
	var symbols := Symbols.new()
	var names := ["tab0", "tab1", "tab2", "tab3", "dock", "camera_turret_top", "camera_turret_bottom",
		"throttle_up", "throttle_down", "boost", "target", "flight_menu", "time", "time_pause",
		"fuel_gauge", "cabin_heat", "weapon_heat"]
	for bank: Array in Console.BANKS:
		for action: String in bank:
			if not names.has(action):
				names.append(action)
	var atlas: Texture2D
	var pixels: Image
	var seen := {}
	for action: String in names:
		if not _expect(symbols.has_symbol(action), "Missing HD symbol for %s" % action):
			continue
		var tile := symbols.texture(action) as AtlasTexture
		if not _expect(is_instance_valid(tile) and is_instance_valid(tile.atlas),
				"The %s symbol resolves to a usable atlas region" % action):
			continue
		if atlas == null:
			atlas = tile.atlas
			pixels = atlas.get_image()
			if not _expect(pixels != null and pixels.has_mipmaps(), "The icon sheet supplies filtered scales for small keys"):
				return
		_expect(atlas == tile.atlas and tile.filter_clip and Rect2(Vector2.ZERO, atlas.get_size()).encloses(tile.region),
			"Zooming the %s key cannot sample an adjacent cell" % action)
		var glyph := pixels.get_region(Rect2i(tile.region))
		var id := hash(glyph.get_data())
		var bounds := glyph.get_used_rect()
		_expect(not seen.has(id) and bounds.size.x >= 16 and bounds.size.y >= 8,
			"Symbol %s has its own visible shape" % action)
		# A filled, pixel-aligned rectangle such as the minus key can have
		# perfectly sharp edges. Check antialiasing on curved paths.
		if action in ["scanner", "camera_orbit", "target", "fuel_gauge", "time"]:
			_expect(_has_shaded_edges(glyph), "Curves on the %s symbol have antialiased edges" % action)
		seen[id] = action


func _has_shaded_edges(image: Image) -> bool:
	var bounds := image.get_used_rect()
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var alpha := image.get_pixel(x, y).a
			if alpha > 0.0 and alpha < 1.0:
				return true
	return false

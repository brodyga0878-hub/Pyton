extends SceneTree
# Export the face-on background only. No UI, real-device or flight captures.
const Chart := preload("res://scripts/galaxy_chart.gd")
const Catalog := preload("res://scripts/sector_catalog.gd")

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		quit(2)
		return
	var current := Chart._density_image(Catalog.galaxy_density_pixels(), Chart.ATLAS_DENSITY_SIDE, false)
	var old_side := Chart.LEGACY_DENSITY_SIDE
	var samples := PackedByteArray()
	samples.resize(old_side * old_side)
	var area := Catalog.galaxy_bounds(true)
	for y in range(old_side):
		for x in range(old_side):
			var coord := area.position + Vector2i(floori((x + 0.5) * area.size.x / old_side),
				floori((y + 0.5) * area.size.y / old_side))
			samples[y * old_side + x] = Catalog.campaign_sector_count(coord, true) * 4
	var former := Chart._density_image(samples, old_side, false)
	var status := current.save_png(args[0].path_join("atlas.png"))
	var legacy := former.save_png(args[0].path_join("legacy.png"))
	print("Layer sizes ", current.get_size(), " ", former.get_size())
	quit(int(status != OK or legacy != OK))

extends RefCounted
## Original gameplay climates for a bounded bank of fictional landable worlds.
## These are simulation parameters, not measured exoplanet atmospheres. They
## live outside the save payload and never reclassify old authored/Solar worlds.

const FIRST_RED_FAMILY := 16
const RED_FAMILY_LIMIT := 32
const FAMILIES := [
	{"id": "arid_highland", "label": "Разреженная сухая", "height": 26.0, "density": 0.36,
		"density_power": 3.2, "heat_factor": 0.76, "color": Color("#c9ad8c"), "differentiated": true},
	{"id": "temperate_haze", "label": "Умеренная дымчатая", "height": 44.0, "density": 1.28,
		"density_power": 2.0, "heat_factor": 1.05, "color": Color("#87b9bf"), "differentiated": true},
	{"id": "dense_volatile", "label": "Плотная летучая", "height": 58.0, "density": 2.4,
		"density_power": 1.35, "heat_factor": 1.4, "color": Color("#c7a07b"), "differentiated": true},
]


static func profile_for_site(site: int, first_red_site: int) -> Dictionary:
	var offset := site - first_red_site
	# Each fixed family is [red star, rocky planet]. The first sixteen remain
	# vacuum, including the separate moon/port families and all old W08 fixtures.
	if offset < FIRST_RED_FAMILY * 2 or offset >= RED_FAMILY_LIMIT * 2 or offset % 2 != 1:
		return {}
	@warning_ignore("integer_division")
	var family := offset / 2 - FIRST_RED_FAMILY
	return FAMILIES[family % FAMILIES.size()]

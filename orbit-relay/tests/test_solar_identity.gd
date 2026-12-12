extends SceneTree

const Solar := preload("res://scripts/solar_system.gd")

var _checks := 0
var _failures: Array[String] = []


func _initialize() -> void:
	_test_public_identity()
	_test_search()
	for message: String in _failures:
		printerr(message)
	print("Solar astronomical identities: %d checks, %d failures" % [_checks, _failures.size()])
	quit(int(not _failures.is_empty()))


func _test_public_identity() -> void:
	const FIRST_SITE := 2500
	var names := {}
	var catalog := Solar.build(FIRST_SITE, Vector3.ZERO)
	_expect(catalog.sites.size() == Solar.SITE_COUNT and catalog.system.targets.size() == Solar.SITE_COUNT,
		"All Solar sites keep their existing indices")
	for index in range(Solar.SITE_COUNT):
		var identity := Solar.identity_at(index)
		var site: Dictionary = catalog.sites[index]
		var official := str(identity.get("official_name", ""))
		_expect(not official.is_empty() and not names.has(official) and not identity.get("designations", []).is_empty()
			and str(identity.get("source_url", "")).begins_with("https://ssd.jpl.nasa.gov/"),
			"Solar body #%d has a unique named public reference" % index)
		_expect(site.identity == identity and site.name == identity.name and catalog.system.targets[index] == FIRST_SITE + index,
			"Solar body #%d uses the same ID and primary label in the playable catalogue" % index)
		names[official] = true
	_expect(Solar.identity_at(-1).is_empty() and Solar.identity_at(Solar.SITE_COUNT).is_empty(),
		"Outside the local range there is no astronomical identity")
	var hiiaka := Solar.identity_at(35)
	_expect(hiiaka.official_name == "Hiʻiaka" and "Haumea I" in hiiaka.designations and hiiaka.source_url == Solar.SATELLITE_NAMES,
		"Hiʻiaka preserves the ʻokina and its registered satellite designation")
	var pluto := Solar.identity_at(31)
	_expect("NAIF 999" in pluto.designations and "(134340) Pluto" in pluto.designations,
		"Pluto retains both distinct public reference numbers")
	var mercury := Solar.identity_at(1)
	_expect(mercury.name == "Меркурий" and mercury.official_name == "Mercury" and "JPL 199" in mercury.designations,
		"Planetary-centre designations and Russian display labels agree")


func _test_search() -> void:
	for query: String in ["Меркурий", "mERCury", "JPL 199", "NAIF-199", "199", "JPL 199"]:
		_expect(Solar.search(query) == [1], "Mercury resolves by its public name and number · %s" % query)
	for query: String in ["1P/Halley", "1p halley", "1P", "Комета Галлея", "Halley’s Comet"]:
		_expect(Solar.search(query) == [39], "Comet Halley resolves with punctuation-independent designations · %s" % query)
	for query: String in ["Hiʻiaka", "Hi'iaka", "Hiiaka", "Haumea I", "S/2005 (2003 EL61) 1"]:
		_expect(Solar.search(query, 1) == [35], "Hiʻiaka is the first result for its public names · %s" % query)
	_expect(Solar.search("1") == [30] and Solar.search("10") == [0] and Solar.search("MPC 1") == [30]
		and Solar.search("JPL 19").is_empty(), "Numeric designations match entire identifiers")
	_expect(Solar.search("Titan") == [19, 25] and Solar.search("Titan", 1) == [19],
		"An exact moon name ranks before a longer prefix and honours the result limit")
	_expect(Solar.search("(134340) Pluto") == [31] and Solar.search("134340") == [31] and Solar.search("Sol") == [0],
		"A minor-planet number and the conventional Sun alias use the same local IDs")
	_expect(Solar.search(" ").is_empty() and Solar.search("---").is_empty() and Solar.search("Mercury", 0).is_empty()
		and Solar.search("a".repeat(97)).is_empty(), "Empty or invalid searches return no results")


func _expect(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures.append(message)

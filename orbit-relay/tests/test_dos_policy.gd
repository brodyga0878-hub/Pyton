extends SceneTree
const Catalog := preload("res://scripts/sector_catalog.gd")
const Policy := preload("res://scripts/ffe_systems/dos_policy.gd")
const Text := preload("res://scripts/ffe_systems/source_information_text.gd")
# Concatenated native records, in source_information_native.json capture order.
const CENSUS := "fb7ef06e2cf5bc555ddc783aab0593d4af1b915943cc18069193b4c1b25981f7"
const HISTORY := "7a8eb24a707f5feabe1a99cc0cda5a96e934d33b6ba01e2dd6471bf64144b8c6"
const TRADE := "c2ecc9ae45f69b1d876f99f9055fe5d102203395d05e24522af95c4693db0e73"
var checks := 0
var failures := 0


func _initialize() -> void:
	var census := HashingContext.new()
	var trade := HashingContext.new()
	var history := HashingContext.new()
	for context: HashingContext in [census, trade, history]:
		context.start(HashingContext.HASH_SHA256)
	var populations := {}
	var governments := {}
	var ids := {}
	for i in range(-8, 329):
		var policy := Policy.record(i)
		var rendered := Text.render_code(0x84b5, Policy.census_codes(policy), {}, "en")
		_check(rendered.ok, "Census %d" % i)
		census.update(rendered.raw_bytes)
		trade.update(policy.commodity_flags)
		populations[policy.population_class] = true
		governments[policy.government_id] = true
		if i >= 0:
			if not ids.has(policy.id):
				ids[policy.id] = i
			_check(Policy.read(policy.id).policy_index == ids[policy.id], "First row wins %d" % i)
	_check(census.finish().hex_encode() == CENSUS, "337 native F843 census templates")
	_check(trade.finish().hex_encode() == TRADE, "337 native F870 flags")
	_check(populations.size() == 10 and governments.size() == 16 and ids.size() == 327, "All classes and both duplicate addresses")
	var nonblank := 0
	for i in range(44):
		var source := Text.render_code(0x8000 + i, [], {}, "en")
		var translated := Text.render_code(0x8000 + i)
		_check(source.ok and translated.ok, "Valid long history %d" % i)
		history.update(source.raw_bytes)
		if not translated.text.strip_edges().is_empty():
			nonblank += 1
	_check(history.finish().hex_encode() == HISTORY and nonblank == 25, "All 44 long fields, 19 preserved blanks")
	var source := Text.source_resource()
	var ru: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Text.RU_PATH))
	_check(ru.strings.size() == 358 and source.strings.size() == 358, "Russian resource coverage")
	for key: String in source.strings:
		_check(ru.strings[key].source_hex == source.strings[key].hex, "Paired original bytes " + key)
	for i in range(7):
		var distance := int([140, 17, 10, 7, 5, 3, 1][i])
		var id := 0x1718 + distance + (0x1524 << 13) + (8 << 26)
		_check(Policy.read(id).policy_index == i - 8, "Distance band %d" % i)
	_check(Policy.read(44381975 | (15 << 26)).policy_index == -1, "Exception address")
	_check(Policy.read(-1).is_empty() and Policy.read(0x100000000).is_empty()
		and Policy.record(-9).is_empty() and Policy.record(329).is_empty(), "Invalid IDs and rows")
	var solar := Catalog.dos_policy(Catalog.SOLAR_SYSTEM)
	var sol := Policy.information(solar.id)
	_check(solar.population_raw == 253 and solar.population_class == 9 and solar.government_id == 5
		and solar.allegiance_id == 2 and "Федеральная демократия" in sol.demography and "10 миллиардов" in sol.demography,
		"Sol government, census and F869/F870 distinction")
	solar.commodity_flags[32] = 0
	_check(Catalog.dos_policy(Catalog.SOLAR_SYSTEM).commodity_flags[32] == 13, "No shared market storage")
	var unknown := Policy.information(0)
	_check(not unknown.known and unknown.demography.is_empty() and unknown.trade.is_empty(), "No unknown census leak")
	var hotice := Catalog.sector_reference(949959)
	_check(hotice.id == 111433493 and Catalog.system(949959).name == "Hotice"
		and Catalog.site(2850003).name == "Hotice 1", "Mission names linked to the DOS address")
	_check(not Text.render_code(0x84b5).ok and not Text.render_code(-1).ok, "Missing variables and codes")
	print("DOS system policy · %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _check(value: bool, label: String) -> void:
	checks += 1
	if not value:
		failures += 1
		if failures < 12:
			printerr("Failure ", label)

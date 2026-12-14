extends SceneTree

const Profile := preload("res://scripts/dos_system_profile.gd")
const Density := preload("res://scripts/sector_density.gd")
const Names := preload("res://scripts/sector_names.gd")
# Independent controls in tests/fixtures/source_system_definition_native.json
# in the repository root. Sectors in fixture order, then Gateway alone.
# Hash each 20-byte F860 parameter block followed by its NUL-terminated name.
const HEADER_DIGEST := "e873572af74bfcd5707918612f1a57e7f2488fce21b58a17d3dfe0884edd8c6a"
const SECTORS := [
	44341016, 44341017, 44349209, 44349208, 44349207, 44341015, 44332823, 44332825, 44332826,
	44341018, 44349210, 44357401, 44357400, 44357399, 44349206, 44341014, 44332822, 44324631,
	44324632, 44324633, 44357397, 44357405, 44332829, 44308249, 44373788, 44373790, 44291870,
	44201748, 44013330, 44062449, 44455763, 44390260, 44603192, 44963608, 45037190, 44422932,
	44381976, 44373784, 44390169, 44381978, 44381979, 44398357, 44291861, 44291862, 44300053,
	33558528, 44240800, 45881112, 18727943, 60700893, 49704544, 26022073, 37507274, 47993053,
	34984284, 31465333, 8328789, 45642991, 30868767, 20436638, 57618611, 28675814, 52782333,
	11282023, 18606108, 26955881, 28629056, 46123162, 53710965, 30607804, 23537708, 49088130,
	45581077, 62404213, 51252868, 33288981, 49454090, 30512222, 25940292, 22021557, 54131346,
	24332951, 43585454, 55735378, 55356537, 39193070, 34135170, 27280704, 32602154, 52028820,
	40942214, 39583896, 25174685, 10310618, 54593017, 56651224, 47889203, 17644709, 13933333,
	54582026, 35126113, 26686359, 10615068, 20409505, 2845611, 58422953, 35001328, 12694054,
	25785517, 33211572, 35124456, 61001441, 44304036, 43361782, 14948383, 57472508, 39854653,
	57514305, 41815251, 19053837, 28521464, 20588926, 33156085, 21330643, 24834062, 6736322,
	45443803, 43316464, 29755407, 60667783, 46492563, 16942446, 18698811, 12864939, 9869961,
	41335910, 40389506, 5730489, 51467793, 10138182, 8983406, 18422974, 21565061, 26405740,
	48063163, 17624072, 18764699, 34363386, 16804367, 29931072, 39527696, 40371844, 36424397,
	8229507, 27052532, 40066199, 25216654, 7222808, 57627511, 45542453, 35992906, 50262583,
	19094603, 16534515, 40014493, 59371836, 35927598, 20096322, 46348541, 46165583, 45907179,
	30471576, 33022971, 24346070, 41329769, 16262661, 16861490, 22215050, 48865958, 38941031,
	16716904, 61795245, 29725373, 17656762, 35977700, 34362371, 28977272, 25437369, 32791250,
	28865841, 14019952, 8845739, 59970753, 52702559, 19286232, 37738923, 53823595, 56766086,
	13232076, 8915364, 27346360, 34870567, 39432336, 4575076, 11473439, 33036920, 31311900,
	35594750, 45414177, 44062442, 42833737, 43800508, 42997445, 43013834, 45750125, 43407118,
	44504948, 44684980, 43882211, 44283557, 46094000, 45242255, 45241993, 45479599, 42899083,
	45438879, 44586598, 43292311, 43218873, 45012692, 43292264, 46200454, 42604308, 45053660,
	45864765, 46093988, 45176680, 45537048, 44775359, 45438768, 44144249, 46208632, 43267890,
	45143820, 45536886, 45012681, 44439351, 45127298, 43603604, 43775562, 43775664, 45102954,
	43448255, 46069594, 44898044, 45176663, 43685536, 46053152, 43095637, 44897983, 44725842,
	43710273, 46012088, 45963010, 43611857, 45381226, 42809069, 44381846, 43931223, 44046016,
	43161342, 42899089, 42727281, 44152752, 45651813, 43276197, 43415264, 42686379, 43431540,
	44914248, 44717678, 43513429, 43128657, 45840161, 44267159, 42727302, 43423407, 42899350,
	45807215, 43431730, 45217410, 43530178, 42890883, 43153135, 44455823, 43702202, 43046706,
	42677866, 45537258, 46036923, 44578542, 45791195, 43947961, 45291139, 45422527, 42833517,
	44054231, 42719161, 45103061, 42973140, 42629015, 44627613, 43054821, 45758102, 43587171,
	46020396, 44644238, 43832936, 45692839, 46192520, 42948575, 44029704, 43873934, 43202452,
	45553356, 45586400, 46004037, 45266851, 42931837, 46225017, 46257845, 43194167, 44529226,
	45004472, 45840335, 44087207, 43341746, 43022222, 43890527, 45291167, 43751091, 44553817,
	46134878, 44250799, 45930357, 42956534, 46086081, 43660923, 44824176, 43152973, 44218030,
	43275845, 43874119, 43939547, 45070033, 44676679, 43980684, 42743577, 46085958, 45864619,
	46175911, 42981061, 43579024, 43128761, 44988168, 45536951, 44414886, 45905639, 44341142,
	45250234, 44914564, 46217141, 43538205, 42833640, 46151568, 44226155, 44554085, 43661257,
	44848909, 45799152, 44390352, 44136224, 43439986, 46274459, 45799198, 46208612, 46127038,
	43251583, 42858115, 45676518, 45389411, 45471359, 45864517, 44275385,
]
# Every actual_f860_* case in source_system_native.json. Each digest covers
# the whole 128 × 68 byte F878 bank including inactive slots and the sentinel.
const BANK_DIGESTS := {
	44341016: "c5172a6c397503cd92bc1571f76c7d4cff812e1d03db4ca45193138950db7f24", # Sol
	111449880: "00562ddfe5d553e3390d09fa5755e74409c9fdc8596493328be26fb985f26c96", # Alpha Centauri
	44341017: "de1f7f324e6b989dcf1ef4ee4450b9f9f132fa29a35aae91a083828bce9d4d45", # Sirius
	44349207: "ab24f966357fa08953eae77b99572fccb6ad61d777d67c6e7333337514fa373c", # 61 Cygni
	111449879: "2eea432f43539036206687003d39dbbd7acd83a8cc8cfe2ab2fb5fe1e164206c", # Ross 154
	111466264: "bfbf2141e0668f9aff4a872798b914328f31db07b8f5106c8048745f20a66644", # Eta Cassiopeia
	245659414: "525f5594db8ea4bbab1bcbb9a87d09bce5f1768519ee25cf355f415a34073ba0", # Wolf 630
	44291861: "37dd0806f42f064b4b4c7f6639146e173bddca712292f61a5c2ef3d4f33e9ece", # Lave
	111400725: "f9b209f2750193aafa7d4f39b608e83ffa4b6f18a658c3b95f955ca63865f0ce", # Diso
	178509589: "d35a57d5527199a5ba1097cddaa64e6577a0b515b1426198615a067e6f7a1847", # Riedquat
	245618453: "e84b7b4b6413fe092f103cfd252c59843f09e651d85bc5ef34f1e4f7f5625750", # Leesti
	44291862: "2de3f31e6c277d6e4e21205b122f359aaf62f4909b8193488386858033b1bcb1", # Zaonce
	178558746: "f53dfe9969c4e785ed44c480b76bba565649fd1c89457f19bda80ce8db0235a2", # YZ Canis Minoris
	111449881: "125462aef2d7d81576a6ffc8c23711b5bf2663e234cb4529a33310a71b77f0e7", # Epsilon Eridani
	446994200: "90e72594bb60f070e5125916ca05c1ae8de2c170d44bc64f91bf07c3da5ae6df", # Tau Ceti
	446994199: "e3ac506bb4a7a2377a5c6a2d59ba82ceced906a1290fd37c39546979a7876a20", # Fomalhaut
	44013330: "263e0219e9eb11de9fc11bc2792105296da1d5dfd84a628c6fd4f70eecfbdd8c", # Hadar
	312776472: "93153cbc0af7087e55f1fa04c239fe9a9690ed4071abd6c15502cce48ce4c30d", # UV Ceti
	111441686: "e61bbf7691b2354d1fba92c8eebe77b0b9fb1d3be492724e8b7f65243e4b29c1", # HR 7703
	1923288992: "511a12d5767255e5254114b3428673cf3590aae770ec1178b83be9a6b0a72626", # Liaayla
	44603192: "1278d16992c62b78bb46dc7808477fb446587d87e940fef69185dc58aaa11a54", # Alcyone
	44390260: "5cd3864514533484df2efdaee4d59649364047bf1ab0e9d89c8622877b004298", # Rigel
	920408285: "e7d214839fa390b97e3ae66af1634331f487cc429b07a5436fb492048b779d0b", # Aygreti
	111458072: "c88da55b5151640036566e139c051ecf0f9a2a8bfb4f36a91278d4d6e809b2f3", # Groombridge 34
	250414722: "e402ea7aeb5a691652c289fb5f9ec7deffb68094d82ec7e02d0235cb976cbae4", # Aceve
	111449882: "a047ac3825277ecafb9a7d5c5f1b52affba5325573a815508c062027fae4267e", # Omicron Eridani
	1457279197: "062bf293d339a0510d7795d09eb1b591eaae92039c9ed0cf4631fdfbbe88a697", # Olexce
	849547168: "7ed2fa143a15902bf9acd92d0eb255d11cb37d8dc15c0c8bb43029885dc0524d", # Hohogre
	251031136: "cd847dcdebcec7e85e757b001db00b73505e26d4b427d867c4fde392abb3569c", # Ethtice
	50262583: "3b7b10db6f1e64bd6537da9893ba0f78e806721f52160b574e4b8c79326f36b0", # Phiarar
	379129774: "691b916b9ade47b30966ccda870827ef2855c4061ed5ef64e2e966ff85be8036", # Zesoess
	1436338676: "a7396a508774c1b3f2228e9586122ec3ddfb2f964e7ba8464619c24f109fb3d6", # Entibe
	31465333: "aa594ad545d17cdb9e14727bc8fc8f3369d5f9b6384387b6243a46f178b022c2", # Soanlia
	111349664: "0bb62291fa305916318a0b94647052cfa8132e5ba8bb2fd49e52bf5491f0bed0", # Essbear
	518850178: "059f507055143b10d046cd1800ca6ead9081935d9c4c40875c3296afdf44a1cc", # Faandcan
	1175834972: "14a7dea767bf28708c44d5410d47d400e8d7ce9865f2eb9845d7fa6d5398533e", # Lasoeth
	647755440: "7e6436813f2711f8e2baec3bb236d6f0282231bab68b4e8ae0cf8f34ee133b9b", # Phiinin
	122465401: "cd7c074cf951be0356a8558275581d188a60b61b7ce233651b1dd45ad1918718", # Phidaio
	1319309216: "77af28801a276e8319ca6c296e12d09c6d82087c1ea04d035b43fbfde64d0017", # Andgrean
	115172027: "ff4a8c41ddca73f4f57eb2a7f2f9f62d1a20e867ac93c83d6585f83d0b731023", # Arliaa
	30512222: "bbe15b9dd5d45a27e4c46b6f3a87d26cd26c5264847e57cd805149210e9692c0", # Mimimi
	44357405: "1236904e3952cad4b3cecb280dfda2dbceb267c3bd4e80140cb7c43965372e07", # Castor
	44963608: "e11954e25ee361842972c98f6882f4bc889231169e3ef742efb01f8e44ac1f48", # Polaris
	1919437698: "f3a07bc25a81146fabc629c16a63ed5bf83b98023a72afdfdb13c5eff75de107", # Wahove
	44586598: "89786f822a0fd820b2760545f2b4631630176c16019f0838227fee099f44d02f", # Liazeti
	44578542: "7697683769924fe62285fd93443d8675cdf7cd690d1a3146b7c79b2578d87865", # Zeioio
	111736477: "90549478c44eb97cee8d646bf07949602fedd1b3ea1602831f5134dd91221ba3", # Edquho
}

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_check_headers_and_profiles()
	_check_original_banks()
	_check_solar_catalogue()
	print("DOS system profiles: %d checks, %d failures." % [_checks, _failures])
	quit(int(_failures > 0))


func _check_headers_and_profiles() -> void:
	var ids: Array[int] = []
	for cell: int in SECTORS:
		var coordinates := Vector2i(cell & 8191, cell >> 13) - Density.OFFSET
		for slot in range(Density.original_count(coordinates)):
			ids.append(cell | (slot << 26))
	ids.append(Names.GATEWAY_ID)
	_expect(ids.size() == 4231, "Complete valid F860 fixture")
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	var corrected := 0
	for id in ids:
		var header := Profile.Definition.header(id)
		if header.is_empty():
			_expect(false, "Missing header %d" % id)
			continue
		var bytes := PackedByteArray()
		bytes.resize(20)
		bytes.encode_u32(0, header.seed_a)
		bytes.encode_u32(4, header.mass)
		bytes.encode_u32(8, header.num_stars)
		bytes.encode_u32(12, header.system_id)
		bytes.encode_u32(16, header.population_raw)
		bytes.append_array(header.system_name.to_ascii_buffer())
		bytes.append(0)
		hash.update(bytes)
		var data := Profile.read(id)
		var ok: bool = not data.is_empty() and data.id == id and data.stars >= 1
		if ok:
			corrected += int(data.corrected)
			ok = data.rows.size() == data.stars + data.planets + data.moons + data.barycenters + data.surface_ports + data.orbital_ports
			for row: Dictionary in data.rows:
				ok = ok and not row.name_en.is_empty() and row.index > row.parent and row.parent >= 0
				if row.parent:
					ok = ok and row.depth == data.rows[row.parent - 1].depth + 1
		_expect(ok, "Complete parent tree for %d" % id)
	_expect(hash.finish().hex_encode() == HEADER_DIGEST, "Match all 4,231 F860 headers and names byte for byte")
	_expect(corrected == 5, "Identify adjusted generator inputs, including Beta Lyrae")
	_expect(Profile._recent.size() == Profile.CACHE_LIMIT and Profile._cache.size() == Profile.CACHE_LIMIT,
		"Repeated searches keep only the most recent system profiles")
	for id in [0, 4294967295, 4272199448, -1, 0x100000000]:
		_expect(Profile.read(id).is_empty(), "Invalid historical address %d has no substitute" % id)


func _check_original_banks() -> void:
	for id: int in BANK_DIGESTS:
		var data := Profile.read(id)
		_expect(data.get("bank_sha256") == BANK_DIGESTS[id], "Complete F878 bank at %d" % id)
	var gateway := Profile.read(Names.GATEWAY_ID)
	_expect(gateway.stars == 1 and gateway.planets == 7 and gateway.moons == 7
		and gateway.orbital_ports == 3 and gateway.surface_ports == 9, "Generated populated system and port types")
	var core := Profile.read(4096 | (4096 << 13))
	_expect(core.name == "Quena" and core.stars == 2 and core.barycenters == 1
		and core.planets == 0 and core.rows.size() == 3, "Historical binary in the central sector")
	var lave := Profile.read(44291861)
	_expect(lave.name == "Lave" and lave.stars == 1 and lave.planets == 1 and lave.orbital_ports == 1,
		"Handcrafted Lave system")
	_expect(Profile.read(1919437698).corrected, "Non-advancing root is guarded and labelled")


func _check_solar_catalogue() -> void:
	var sol := Profile.read(44341016)
	_expect(sol.rows.size() == 53 and sol.stars == 1 and sol.planets == 10 and sol.moons == 24
		and sol.orbital_ports == 8 and sol.surface_ports == 10 and sol.barycenters == 0,
		"Historical Sol includes Ceres and Pluto among primary planetary bodies")
	_expect(sol.is_read_only() and sol.rows.is_read_only() and sol.rows[4].is_read_only()
		and is_same(sol, Profile.read(44341016)), "The cached profile is immutable at all levels")
	var earth: Dictionary = sol.rows[4]
	_expect(earth.name == "Земля" and earth.name_en == "Earth" and earth.parent == 1
		and earth.temperature_c == 22 and absf(earth.period_days - 365.274) < 0.001
		and absf(earth.a_au - 1.0) < 0.001 and absf(earth.mass_solar - 0.00000299) < 0.00000001,
		"Earth uses F878 packed values and display calibration")
	_expect(sol.rows[5].parent == 5 and sol.rows[5].kind == "surface_port" and sol.rows[5].name == "Лондон"
		and sol.rows[12].kind == "orbital_port" and sol.rows[12].parent == 5,
		"London and Abraham Lincoln belong to Earth with different port types")
	_expect(sol.rows[15].kind == "moon" and sol.rows[15].parent == 5 and sol.rows[16].parent == 16,
		"Lunar settlement remains attached to Earth's satellite")


func _expect(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		if _failures <= 8:
			printerr(label)

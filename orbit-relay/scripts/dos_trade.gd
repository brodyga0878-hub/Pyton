extends RefCounted
## F619, F620 and F870. Prices in the source table are decicredits.
## A single key is used for common cargo on both pages of the terminal.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Calendar := preload("res://scripts/mission_calendar.gd")
const ITEMS := ["water", "oxygen", "grain", "fruit", "meat", "synthetic_meat",
	"liquor", "narcotics", "medical", "fertilizer", "skins", "livestock",
	"slaves", "luxuries", "plastics", "alloys", "precious", "gems",
	"minerals", "hydrogen", "military_fuel", "hand_weapons", "battle_weapons", "nerve_gas",
	"parts", "computers", "air_processors", "farm_machinery", "robotics", "radioactives",
	"rubbish", "alien_artefacts", "chaff"]
const EXTRA := ["water", "oxygen", "fruit", "meat", "synthetic_meat", "liquor", "narcotics",
	"skins", "livestock", "slaves", "plastics", "precious", "gems", "minerals", "military_fuel",
	"hand_weapons", "battle_weapons", "nerve_gas", "parts", "air_processors", "farm_machinery",
	"radioactives", "rubbish", "alien_artefacts", "chaff"]
# FIRSTENC.EXE at 0xc7a08, followed by 33 records at 0xc7ab8.
const SUPPLY := [0, 2048, 6144, 10240, 16384, 24576, 28672, 32767]
const POP_PRICE := [32767, 24576, 16384, 12288, 10240, 9216, 8704, 8448, 8192, 8064]
const RISK_PRICE := [16384, 17201, 18019, 19654, 22924, 26194, 29464, 32767]
const POP_STOCK := [1704, 2556, 3834, 5752, 8629, 12944, 19417, 29126, 30720, 32767]
const RISK_STOCK := [32767, 16384, 8192, 4096, 2048, 1024, 512, 256]
const MARKET := [[10, 11, 8000, 6000],
	[100, 93, 2000, 1000],
	[400, 350, 1000, 1500],
	[1000, 937, 800, 1200],
	[1400, 1400, 400, 450],
	[200, 100, 2000, 1400],
	[4000, 2500, 200, 300],
	[6200, 6200, 25, 40],
	[5500, 2750, 0, 250],
	[150, 93, 3000, 3500],
	[8000, 7000, 50, 200],
	[9500, 11281, 80, 500],
	[9800, 9800, 75, 200],
	[14000, 8750, 50, 100],
	[350, 218, 1000, 1200],
	[250, 187, 2300, 2500],
	[17000, 4250, 100, 200],
	[30000, 3750, 20, 50],
	[70, 30, 9000, 9500],
	[100, 62, 4000, 3000],
	[500, 375, 300, 300],
	[5000, 3750, 50, 300],
	[6000, 3000, 50, 100],
	[8000, 7500, 10, 50],
	[1250, 781, 3500, 700],
	[4500, 3656, 200, 400],
	[2000, 1500, 150, 300],
	[750, 468, 800, 500],
	[7800, 7800, 100, 200],
	[-40, -25, 600, 400],
	[-5, -3, 2000, 1000],
	[100000, 25000, 0, 0],
	[1000, 250, 100, 550]]


static func day(epoch: float) -> int:
	# The campaign economy has a fixed UTC day. Changing the watch display
	# cannot be used to reroll tariffs, bounties or ships at a station.
	return floori((epoch + Calendar.START_DAY_OFFSET) / Calendar.SECONDS_PER_DAY)


static func policy(port: int) -> Dictionary:
	if not Catalog.is_dos_site(port) or not Catalog.is_port(port):
		return {}
	return Catalog.dos_policy(Catalog.system_of_site(port))


static func title(good: String) -> String:
	var index := ITEMS.find(good)
	return Catalog.DosPolicy.label(0x8e00 + index) if index >= 0 else ""


static func terms(port: int, good: String, shift: int) -> Dictionary:
	var index := ITEMS.find(good)
	if index < 0:
		return {}
	var context := policy(port)
	if context.is_empty():
		return {}
	var pop := clampi(context.population_class, 0, POP_PRICE.size() - 1)
	var danger := clampi(context.danger_id, 0, RISK_PRICE.size() - 1)
	var flags := int(context.commodity_flags[index])
	var illegal := (flags & 128) != 0
	var outgoing := (flags & 8) != 0
	var supply := int(SUPPLY[flags & 7])
	var item: Array = MARKET[index]
	var diff := (((int(item[1]) * int(POP_PRICE[pop])) >> 15) * supply) >> 15
	var base := int(item[0]) + (-diff if outgoing else diff)
	if illegal:
		base *= 2
	var value := (base * int(RISK_PRICE[danger])) >> 15
	# Repeatable daily port draws replace the shared DOS random-number stream.
	var seed_value := hash([port, index, shift, int(context.political_word)]) & 0x7fffffff
	var sample := mini(value, 32767) * 2 * (15872 + (seed_value & 1023))
	var decicredits := (sample >> 14) if sample <= 0x1fffffff else ((sample >> 15) if sample <= 0x3fffffff else 32767)
	var variance := (supply * int(item[3])) >> 15
	var stock := ((int(item[2]) + (variance if outgoing else -variance)) * int(POP_STOCK[pop])) >> 15
	if illegal:
		stock >>= 3
	stock = (stock * int(RISK_STOCK[danger])) >> 15
	stock = maxi(0, stock + ((stock * (16384 + ((seed_value >> 10) & 16383))) >> 15))
	return {"index": index, "illegal": illegal, "outgoing": outgoing, "strength": flags & 7,
		"value": decicredits, "stock": stock, "population": pop, "government": context.government_id, "danger": danger}


static func price(quote: Dictionary, side: String) -> int:
	# Preserve the sign of disposal prices even below a single credit.
	var price := roundi(float(quote.value) / 10.0)
	var margin := maxi(1, roundi(absf(float(price)) * 0.045))
	var value := price + (margin if side == "buy" else -margin)
	return mini(-1, value) if int(quote.value) < 0 else maxi(1, value)


static func note(quote: Dictionary) -> String:
	if quote.is_empty():
		return ""
	if quote.illegal:
		return "Запрещено в этой системе. Таможня изымает груз при входе в порт."
	if int(quote.index) in [29, 30]:
		return "Приём за плату. За сдачу отходов придётся заплатить."
	if int(quote.index) == 31:
		return "Нет штатного производства. На склад поступает при продаже пилотами."
	if int(quote.strength) < 3:
		return "Местная торговля"
	var major := int(quote.strength) >= 5
	if quote.outgoing:
		return "Крупный экспортёр" if major else "Экспорт"
	return "Крупный импортёр" if major else "Импорт"

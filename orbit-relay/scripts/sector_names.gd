extends RefCounted
## F830 takes the unsigned 13-bit coordinates from F841, before any map offsets.
## Callers check procedural sector density. Reserved sectors have their own bounds.

# Table 6802. A 16-bit state selects three syllables by rotating between reads.
const SYLLABLES := [
	"en", "la", "can", "be", "and", "phi", "eth", "ol",
	"ve", "ho", "a", "lia", "an", "ar", "ur", "mi",
	"in", "ti", "qu", "so", "ed", "ess", "ex", "io",
	"ce", "ze", "fa", "ay", "wa", "da", "ack", "gre",
]
const GATEWAY_ID := 0x1aa51717

# Sector ranges 6799–6801, retaining empty ranges, original glyph codes and spacing.
const FIXED_SECTORS := {
	Vector2i(5912, 5412): [
		"Sol", "Alpha Centauri", "Wolf 359", "Lalande 21185 ", "UV Ceti",
		"Ross 128", "Tau Ceti", "LET 118", "Wolf 424", "CD-37^15492",
		"Lalande 25372",
	],
	Vector2i(5913, 5412): ["Sirius", "Epsilon Eridani", "Procyon", "BD+5^1668", "BD+20^2465"],
	Vector2i(5913, 5413): ["Groombridge 1618", "Luyten 1159-16", "WX Ursa Majoris", "+53^1320"],
	Vector2i(5912, 5413): ["Ross 248", "Groombridge 34", "van Maanens Star", "Giclas 158-27"],
	Vector2i(5911, 5413): ["61 Cygni", "Struve 2398", "1^4774"],
	Vector2i(5911, 5412): [
		"Barnards Star", "Ross 154", "Luyten 789-6", "Lacaille 9352", "Lacaille 8760",
		"Ross 780", "Fomalhaut",
	],
	Vector2i(5911, 5411): ["Epsilon Indi", "BD 4523", "CD-46^11540", "CD-49^13515", "CD-44^11909", "-11^3759"],
	Vector2i(5912, 5411): [],
	Vector2i(5913, 5411): ["Kapteyns Star", "82 Eridani"],
	Vector2i(5914, 5411): ["Luyten 674-15"],
	Vector2i(5914, 5412): ["Ross 614", "Omicron Eridani", "YZ Canis Minoris", "-21^1377", "HD 36395", "LP 658-2"],
	Vector2i(5914, 5413): ["Ross 986", "Ross 47", "Wolf 294"],
	Vector2i(5913, 5414): ["Stein 2051"],
	Vector2i(5912, 5414): ["AC+79^3888", "Eta Cassiopeia"],
	Vector2i(5911, 5414): ["Kr[ger 60", "BD 946", "BD+43^4305", "Sigma Draconis", "+19^5116"],
	Vector2i(5910, 5413): ["Altair", "FU 46"],
	Vector2i(5910, 5412): ["70 Ophiuchi", "VB 10", "Arcturus"],
	Vector2i(5910, 5411): ["36 Ophiuchi", "HR 7703", "Luyten 347-14", "Wolf 630"],
	Vector2i(5911, 5410): ["Delta Pavonis", "Luyten 205-128", "-40^9712", "-45^13677"],
	Vector2i(5912, 5410): ["Luyten 145-41", "Beta Hydri"],
	Vector2i(5913, 5410): ["Luyten 97-12"],
	Vector2i(5909, 5414): ["Vega"],
	Vector2i(5917, 5414): ["Castor", "Pollux"],
	Vector2i(5917, 5411): ["Regulus"],
	Vector2i(5913, 5408): ["Achenar"],
	Vector2i(5916, 5416): ["Capella"],
	Vector2i(5918, 5416): ["Aldebaran"],
	Vector2i(5918, 5406): ["Canopus"],
	Vector2i(5908, 5395): ["Spica"],
	Vector2i(5906, 5372): ["Hadar"],
	Vector2i(5873, 5378): ["Antares"],
	Vector2i(5971, 5426): ["Betelgeuse"],
	Vector2i(6004, 5418): ["Rigel"],
	Vector2i(5944, 5444): ["Alcyone", "Atlas", "Electra", "Maia", "Merope", "Taygete", "Pleione"],
	Vector2i(5912, 5488): ["Polaris"],
	Vector2i(5766, 5497): ["Beta Lyrae"],
	Vector2i(5908, 5422): ["Alkaid"],
	Vector2i(5912, 5417): ["Mizar", "Alcor"],
	Vector2i(5912, 5416): ["Alioth"],
	Vector2i(5913, 5418): ["Megrez"],
	Vector2i(5914, 5417): ["Phekda"],
	Vector2i(5915, 5417): ["Merak"],
	Vector2i(5909, 5419): ["Dubhe"],
	Vector2i(5909, 5406): ["Lave", "Diso", "Riedquat", "Leesti", "Orerve"],
	Vector2i(5910, 5406): ["Zaonce", "Tionisla"],
	Vector2i(5909, 5407): ["Reorte", "Uszaa", "Orrere", "Quator"],
	Vector2i(5908, 5407): [],
	Vector2i(5908, 5406): [],
	Vector2i(5910, 5416): [],
}


static func exact_names() -> Dictionary:
	var result := {}
	for sector: Vector2i in FIXED_SECTORS:
		var names: Array = FIXED_SECTORS[sector]
		for slot in range(names.size()):
			result[(slot << 26) | (sector.y << 13) | sector.x] = names[slot]
	return result


static func original(x: int, y: int, slot: int) -> String:
	if x < 0 or y < 0 or x >= 8192 or y >= 8192 or slot < 0 or slot >= 62 or (x == 0 and y == 0):
		return ""
	var sector := Vector2i(x, y)
	if FIXED_SECTORS.has(sector):
		var names: Array = FIXED_SECTORS[sector]
		return names[slot] if slot < names.size() else ""
	if ((slot << 26) | (y << 13) | x) == GATEWAY_ID:
		return "Gateway"

	var state := x + slot
	var mix := y + state
	state = (_rotate(state, 3) + mix) & 0xffff
	mix = _rotate((_rotate(mix, 5) + state) & 0xffff, 4)
	state = (_rotate(state, slot & 15) + mix) & 0xffff
	var name := ""
	for part in range(3):
		name += SYLLABLES[(state >> 2) & 31]
		state = _rotate(state, 11)
	return name.left(1).to_upper() + name.substr(1)


static func _rotate(value: int, amount: int) -> int:
	return ((value << amount) | (value >> (16 - amount))) & 0xffff

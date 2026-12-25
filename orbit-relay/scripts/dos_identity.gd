extends RefCounted
## F791 types 1/2 and 18 in the shared DOS name generator. Numbers and
## pilots have their own local words, so they never consume world RNG.
const Names := preload("res://scripts/ffe_systems/source_planet_names.gd")
# Only three non-ASCII bytes occur in the first 284 strings (CP437).
const EXTENDED := {0x82: "é", 0x83: "â", 0x8a: "è"}


static func pilot(word: int) -> String:
	# Select the original type explicitly instead of relying on the
	# mixed type 3 selector, which differs across executable versions.
	var record := Names.generate(1 + (word & 1), word & Names.MASK)
	var name := ""
	for octet: int in record.get("name_bytes", PackedByteArray()):
		if octet == 0:
			break
		name += EXTENDED.get(octet, String.chr(octet))
	return name


static func registration(word: int) -> String:
	var raw: PackedByteArray = Names.generate(18, word & Names.MASK).get("name_bytes", PackedByteArray())
	return raw.get_string_from_ascii()

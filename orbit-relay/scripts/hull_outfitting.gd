extends RefCounted
## Hardpoints and service connections on the playable Elite hulls.

const UPPER := 1
const LOWER := 2
const BOTH := UPPER | LOWER
const BEAM := 1
const COLLECTOR := 2
const TRACTOR := 4
const SALVAGE := COLLECTOR | TRACTOR
const MINING := BEAM | COLLECTOR
const WORKSHOP := BEAM | COLLECTOR | TRACTOR

const MODULES := {"mining_laser": BEAM, "fragment_collector": COLLECTOR, "cargo_tractor": TRACTOR}
const NAMES := {"mining_laser": "Горный лазер", "fragment_collector": "Сборщик обломков", "cargo_tractor": "Тяговый луч"}

# Each pair lists the weapon turrets and the independent utility hardpoints.
const MOUNTS := {
	"courier": Vector2i(BOTH, WORKSHOP),
	"freighter": Vector2i(BOTH, SALVAGE),
	"surveyor": Vector2i(0, COLLECTOR),
	"utility": Vector2i(LOWER, WORKSHOP),
	"interceptor": Vector2i(UPPER, 0),
	"hauler": Vector2i(BOTH, SALVAGE),
	"horizon": Vector2i(UPPER, COLLECTOR),
	"quartz": Vector2i(LOWER, WORKSHOP),
	"bastion": Vector2i(BOTH, TRACTOR),
	"lumen": Vector2i(0, 0),
	"anchor": Vector2i(LOWER, WORKSHOP),
	"isthmus": Vector2i(0, COLLECTOR),
	"sandpiper": Vector2i(0, 0),
	"caisson": Vector2i(0, SALVAGE),
	"outline": Vector2i(0, 0),
	"dash": Vector2i(0, 0),
	"dispatch": Vector2i(UPPER, COLLECTOR),
	"cadence": Vector2i(0, COLLECTOR),
	"glint": Vector2i(0, 0),
	"chisel": Vector2i(UPPER, 0),
	"tealwing": Vector2i(0, 0),
	"squall": Vector2i(LOWER, 0),
	"cordon": Vector2i(UPPER, 0),
	"spark": Vector2i(0, 0),
	"cobalt": Vector2i(UPPER, TRACTOR),
	"fin": Vector2i(0, COLLECTOR),
	"bank": Vector2i(0, SALVAGE),
	"stingray": Vector2i(LOWER, COLLECTOR),
	"azimuth": Vector2i(0, MINING),
	"perigee": Vector2i(UPPER, COLLECTOR),
	"albedo": Vector2i(0, MINING),
	"moonpath": Vector2i(LOWER, COLLECTOR),
	"reverse": Vector2i(LOWER, SALVAGE),
	"winch": Vector2i(0, SALVAGE),
	"granule": Vector2i(LOWER, WORKSHOP),
	"titanite": Vector2i(LOWER, WORKSHOP),
	"pressure_ridge": Vector2i(UPPER, MINING),
	"caravan": Vector2i(LOWER, SALVAGE),
	"elm": Vector2i(UPPER, SALVAGE),
	"junction": Vector2i(LOWER, SALVAGE),
	"ark": Vector2i(BOTH, SALVAGE),
	"trunkline": Vector2i(UPPER, SALVAGE),
	"echelon": Vector2i(BOTH, SALVAGE),
	"whale": Vector2i(BOTH, SALVAGE),
	"breakwater": Vector2i(BOTH, TRACTOR),
}


static func turrets(id: String) -> int:
	var mounts: Vector2i = MOUNTS.get(id, Vector2i.ZERO)
	return mounts.x


static func supports(id: String, module: String) -> bool:
	var mounts: Vector2i = MOUNTS.get(id, Vector2i.ZERO)
	return (mounts.y & int(MODULES.get(module, 0))) != 0

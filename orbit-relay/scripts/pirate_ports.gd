extends RefCounted
## Existing FFE addresses. Control of these terminals is a campaign rule.
const Catalog := preload("res://scripts/sector_catalog.gd")
const PORTS := {
	949736: 1764891308, # Riedquat
	949792: 1764891364, # Orrere, Bakerport
	949738: 1764891316, # Orerve, Fortress de Gaul
	906896: 1764890562, # Wolf 359, Lomas Orbiter
	906900: 1764890600, # Tau Ceti, York Starport
	935622: 1764891285, # Altair, Honda Depot
}


static func port_for(system: int) -> int:
	return int(PORTS.get(system, -1))


static func is_haven(port: int) -> bool:
	return port >= 0 and PORTS.values().has(port)

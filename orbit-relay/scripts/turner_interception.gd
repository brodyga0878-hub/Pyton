extends RefCounted
## Analytic relative trajectories stay reproducible over save/restore.
const Catalog := preload("res://scripts/sector_catalog.gd")
const Terrain := preload("res://scripts/surface_terrain.gd")
const ID := "turner-inra"
const ARMOUR := 72.0
const STANDOFF := 170.0
const SPEED := 11.0
const MISSILE_SPEED := 72.0
const PATCH_RADIUS := 26.0


static func bunker_offset(site: int, epoch: float) -> Vector3:
	return Terrain.spin_basis(site, epoch) * Terrain.contact(site, Vector3.BACK)


static func close_to_bunker(sim: RefCounted, site: int) -> bool:
	var relative: Vector3 = sim.position - sim.target_position(site)
	var ground := bunker_offset(site, sim.orbit_time)
	return relative.normalized().distance_to(ground.normalized()) * ground.length() <= PATCH_RADIUS


static func elapsed(site: int, source: Vector3, at: float) -> float:
	return maxf(0.35, source.distance_to(bunker_offset(site, at)) / MISSILE_SPEED)


static func trail(sim: RefCounted, site: int, entry: Dictionary) -> Dictionary:
	if sim.system_id != Catalog.system_of_site(site):
		return {}
	var origin := Vector3(entry.offset[0], entry.offset[1], entry.offset[2])
	var relative := bunker_offset(site, sim.orbit_time)
	var fraction := clampf((sim.orbit_time - entry.at) / elapsed(site, origin, entry.at), 0.0, 1.0)
	var front: Vector3 = sim.target_position(site) + origin.lerp(relative, fraction)
	return {"from": front, "to": front + (origin - relative).normalized() * 4.0, "hostile": false}


static func pose(sim: RefCounted, site: int, hull: float, hit_at := -1.0) -> Dictionary:
	if sim.system_id != Catalog.system_of_site(site) or sim.docked >= 0 or sim.landed or sim.jump_seconds_left > 0.0:
		return {}
	var distance := float(Catalog.site(site).radius) + STANDOFF
	var debris := hit_at >= 0.0
	# Keep the drifting canister near the point of destruction instead
	# of warping it to the player when they dock or reload.
	var epoch := hit_at if debris else float(sim.orbit_time)
	var phase := fposmod(epoch * SPEED / distance, TAU)
	var radial := Vector3(sin(phase), 0.0, cos(phase))
	var tangent := Vector3(radial.z, 0.0, -radial.x)
	var velocity: Vector3 = sim.target_velocity(site)
	if not debris:
		velocity += tangent * SPEED
	return {"id": "turner-case" if debris else ID, "name": "Контейнер с вакциной" if debris else "INRA · перехватчик",
		"role": "relay" if debris else "raider", "channel": "operation", "registration": "INRA",
		"position": sim.target_position(site) + radial * distance, "velocity": velocity,
		"phase": phase, "origin": site, "hull": hull}


static func pickup(sim: RefCounted, pod: Dictionary) -> Dictionary:
	if pod.is_empty() or not sim.has_story_equipment(63):
		return {"reason": "Взлетите и идите по маяку."}
	if not sim.combat_line_clear(sim.position, pod.position):
		return {"reason": "На пути к контейнеру препятствие."}
	return sim._cargo_pickup_status(pod.position, sim.position.distance_to(pod.position), sim.velocity.distance_to(pod.velocity))

extends RefCounted
## Deterministic parameters and analytic motion for a stellar flyby.

const ProceduralSystems := preload("res://scripts/procedural_systems.gd")
const CYCLE_SECONDS := 10800
const SAVE_CLOCK_LIMIT := 3155760000
const CYCLE_COUNT := SAVE_CLOCK_LIMIT / CYCLE_SECONDS + 1
const VISIBILITY_HALF_WINDOW := 1600.0


class Trajectory:
	var periapsis: float
	var periapsis_epoch: float
	var _semimajor: float
	var _eccentricity: float
	var _mean_motion: float
	var _transverse_scale: float
	var _radial: Vector3
	var _tangent: Vector3

	func _init(parameters: Dictionary, gravity: float) -> void:
		periapsis = parameters.periapsis
		periapsis_epoch = parameters.periapsis_epoch
		_radial = parameters.radial
		_tangent = parameters.tangent
		var excess_speed: float = parameters.excess_speed
		_semimajor = gravity / (excess_speed * excess_speed)
		_eccentricity = 1.0 + periapsis / _semimajor
		_mean_motion = sqrt(gravity / (_semimajor * _semimajor * _semimajor))
		_transverse_scale = _semimajor * sqrt(_eccentricity * _eccentricity - 1.0)

	func sample(epoch: float) -> Dictionary:
		var mean := (epoch - periapsis_epoch) * _mean_motion if is_finite(epoch) else 0.0
		var anomaly := asinh(mean / _eccentricity)
		# Hyperbolic Kepler's equation has a positive derivative everywhere.
		for _iteration in range(8):
			var correction := (_eccentricity * sinh(anomaly) - anomaly - mean) \
				/ (_eccentricity * cosh(anomaly) - 1.0)
			anomaly -= correction
			if absf(correction) < 0.000000000001:
				break
		var sine := sinh(anomaly)
		var cosine := cosh(anomaly)
		var rate := _mean_motion / (_eccentricity * cosine - 1.0)
		var position := _radial * (_semimajor * (_eccentricity - cosine)) + _tangent * (_transverse_scale * sine)
		var velocity := (_tangent * (_transverse_scale * cosine) - _radial * (_semimajor * sine)) * rate
		return {"position": position, "velocity": velocity}


static func cycle_at(epoch: float) -> int:
	if not is_finite(epoch) or epoch < 0.0 or epoch > SAVE_CLOCK_LIMIT:
		return -1
	return floori(epoch / CYCLE_SECONDS)


static func periapsis_epoch(cycle: int, port_index: int) -> float:
	return float(cycle * CYCLE_SECONDS) + CYCLE_SECONDS * 0.5 \
		+ lerpf(-900.0, 900.0, ProceduralSystems._sample(_seed(cycle, port_index), 1))


static func site(cycle: int, port_index: int, star: int, center: Vector3) -> Dictionary:
	var seed := _seed(cycle, port_index)
	var periapsis := lerpf(3900.0, 4200.0, ProceduralSystems._sample(seed, 2))
	var radius := lerpf(35.0, 50.0, ProceduralSystems._sample(seed, 3))
	var bearing := TAU * ProceduralSystems._sample(seed, 4)
	var latitude := lerpf(-0.42, 0.42, ProceduralSystems._sample(seed, 5))
	var radial := Vector3(cos(bearing) * cos(latitude), sin(latitude), sin(bearing) * cos(latitude)).normalized()
	var inclination := lerpf(-1.05, 1.05, ProceduralSystems._sample(seed, 6))
	var tangent := radial.cross(Vector3.UP).normalized().rotated(radial, inclination)
	var mineral := floori(ProceduralSystems._sample(seed, 7) * ProceduralSystems.RESOURCES.size())
	var flyby := {
		"periapsis": periapsis, "periapsis_epoch": periapsis_epoch(cycle, port_index),
		"excess_speed": lerpf(2.8, 3.2, ProceduralSystems._sample(seed, 8)),
		"radial": radial, "tangent": tangent,
	}
	flyby.make_read_only()
	var result := {
		"name": "Пролётный астероид %02d-%06d" % [port_index + 1, cycle + 1], "kind": "asteroid",
		"center": center + radial * periapsis, "orbit_parent": star, "flyby": flyby,
		"radius": radius, "pad_offset": radius, "gate_offset": radius + 74.0, "seed": seed,
		"resource": ProceduralSystems.RESOURCES[mineral],
		"surface_color": ProceduralSystems.SURFACE_COLORS[mineral],
		"accent": ProceduralSystems.MINERAL_COLORS[mineral],
		"reserve": 36 + floori(ProceduralSystems._sample(seed, 9) * 8.0) * 12,
		"drill_seconds": lerpf(6.0, 10.0, ProceduralSystems._sample(seed, 10)),
	}
	result.make_read_only()
	return result


static func _seed(cycle: int, port_index: int) -> int:
	return ((cycle + 37) * 73856093 ^ (port_index + 11) * 19349663) & 0x7fffffff

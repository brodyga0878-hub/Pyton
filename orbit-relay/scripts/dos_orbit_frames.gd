extends RefCounted
## The 31 non-target rows form a two-level hierarchy in the 119 named files.
## Keep each pair at opposite phases. The separation is in flight units so
## all historical approach lanes and existing asteroid encounters remain clear.

static func build(rows: Array, targets: Dictionary, sites: Dictionary, spans: Dictionary) -> Dictionary:
	var frames := {}
	for row: Dictionary in rows:
		if row.kind == "barycenter":
			frames[row.index] = {"id": row.index, "name": row.name, "outer": {}, "children": []}
		if frames.has(row.parent):
			frames[row.parent].children.append(row.index)
			if row.kind == "star":
				# Reserve not only the star's disk, but the arrival gate, fuel
				# scoop and a viable circular manoeuvre beyond the hot shell.
				var approach := 2200.0 if row.parent == 1 else 850.0
				spans[row.index] = maxf(float(spans[row.index]), approach)
	var order := frames.keys()
	order.reverse()
	for index: int in order:
		var frame: Dictionary = frames[index]
		var first := int(frame.children[0])
		var second := int(frame.children[1])
		var a: Dictionary = rows[first - 1]
		var b: Dictionary = rows[second - 1]
		var mass := float(a.mass_solar) + float(b.mass_solar)
		var width_a := 7800.0 if index == 1 else float(spans[first])
		var width_b := float(spans[second])
		var separation := width_a + width_b + 75.0
		var radius_a := separation * float(b.mass_solar) / mass
		var radius_b := separation - radius_a
		# 61 Cygni includes a planetary pair. Its gravity scale follows
		# the same radius-density rule as the two corresponding scene bodies.
		frame.mu = clampf(8500.0 * mass, 440.0, 33000.0)
		if a.kind != "star":
			frame.mu = _planet_mu(sites[targets[first]]) + _planet_mu(sites[targets[second]])
		var motion := sqrt(float(frame.mu) / pow(separation, 3.0))
		frame.pair = [targets[first], targets[second]]
		frame.separation = separation
		_attach(sites[targets[first]], frame, _circle(a, radius_a, motion), width_a)
		_attach(sites[targets[second]], frame, _circle(a, -radius_b, motion), width_b)
		var envelope := maxf(radius_a + width_a, radius_b + width_b)
		for i in range(2, frame.children.size()):
			var child := int(frame.children[i])
			var width := float(spans[child])
			var radius := envelope + width + 75.0
			var orbit := _circle(rows[child - 1], radius, sqrt(float(frame.mu) / pow(radius, 3.0)))
			if frames.has(child):
				frames[child].outer = orbit
			else:
				_attach(sites[targets[child]], frame, orbit, width)
			envelope = radius + width
		spans[index] = envelope
	var primary: Dictionary = sites[frames[1].pair[0]]
	var origin := Vector3(primary.center) - Vector3(primary.dos_circle.axis)
	for frame: Dictionary in frames.values():
		frame.origin = origin
		frame.children.make_read_only()
		frame.pair.make_read_only()
		frame.outer.make_read_only()
		frame.make_read_only()
	# Keep both epoch geometries. Descendants retain their local offsets.
	for row: Dictionary in rows:
		if not targets.has(row.index):
			continue
		var site: Dictionary = sites[targets[row.index]]
		site.legacy_center = site.center
		if site.has("dos_frame"):
			if targets[row.index] != frames[1].pair[0]:
				site.center = origin + Vector3(site.dos_frame.outer.get("axis", Vector3.ZERO)) + Vector3(site.dos_circle.axis)
		else:
			var host: Dictionary = sites[targets[row.parent]]
			site.center = Vector3(host.center) + (Vector3(site.center) - Vector3(host.legacy_center))
	frames.make_read_only()
	return frames


static func _planet_mu(site: Dictionary) -> float:
	return (0.000024 if site.kind == "gas" else 0.00022) * pow(float(site.radius), 3.0)


static func _attach(site: Dictionary, frame: Dictionary, circle: Dictionary, width: float) -> void:
	site.legacy_parent = site.get("orbit_parent", -1)
	site.erase("orbit_parent")
	site.dos_frame = frame
	site.dos_circle = circle
	site.dos_band = width


static func _circle(row: Dictionary, radius: float, motion: float) -> Dictionary:
	# F880 +18 and +34 are turns/65536. Use the same axis order as F866.
	var p := float(row.phase_rad)
	var tilt := float(row.inclination_rad)
	var axis := Vector3(-cos(tilt) * sin(p), sin(tilt) * sin(p), cos(p))
	var tangent := Vector3(-cos(tilt) * cos(p), sin(tilt) * cos(p), -sin(p))
	var circle := {"axis": axis * radius, "tangent": tangent * radius, "motion": motion}
	circle.make_read_only()
	return circle

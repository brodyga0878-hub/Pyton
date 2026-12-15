extends MeshInstance3D
## A single opaque carapace. The mesh and shader are shared across colonies.
## UV follows each lobe from the hub to its tip, then around its cross-section.
const Hull := preload("res://scripts/station_hull.gd")
const COLLAR := [
	Vector2(0.01, 1.22), Vector2(4.4, 1.22), Vector2(4.65, 2.10),
	Vector2(5.35, 2.50), Vector2(6.10, 2.48), Vector2(6.85, 1.78),
	Vector2(7.10, 0.85), Vector2(8.35, -3.50), Vector2(8.75, -6.80),
	Vector2(8.20, -8.10), Vector2(6.40, -8.48), Vector2(0.01, -8.48),
]
static var _geometry: ArrayMesh
static var _skin: Shader
var paint := ShaderMaterial.new()
var stage := -1


func _init() -> void:
	name = "LivingCarapace"
	if _geometry == null:
		_geometry = _build_carapace()
		_skin = Shader.new()
		_skin.code = SKIN
	mesh = _geometry
	paint.shader = _skin
	material_override = paint


func sync(level: int, epoch: float) -> void:
	if stage != level:
		stage = level
		paint.set_shader_parameter("growth", float(stage))
	# Use game time, so pauses and saved voyages retain the pulse phase.
	paint.set_shader_parameter("pulse", TAU * fposmod(epoch, 8.0) / 8.0)


static func _build_carapace() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	var start := 0
	for rib in range(Hull.LOBES):
		var angle := TAU * float(rib) / Hull.LOBES
		start = _lobe(tool, start, Basis(Vector3.BACK, angle), false)
		start = _lobe(tool, start, Basis(Vector3.BACK, angle + PI / Hull.LOBES), true)
		start = _neck(tool, start, Basis(Vector3.BACK, angle))
	_collar(tool, start)
	tool.generate_normals()
	return tool.commit()


static func _lobe(tool: SurfaceTool, start: int, frame: Basis, inner: bool) -> int:
	var spans := 20 if inner else 36
	var slices := 16 if inner else 24
	for step in range(spans + 1):
		var t := float(step) / spans
		var distance := lerpf(Hull.LOBE_ROOT, Hull.INNER_TIP if inner else Hull.LOBE_TIP, t)
		var section := Hull.lobe_section(t, inner)
		for index in range(slices + 1):
			var v := float(index) / slices
			var azimuth := TAU * v
			# Narrow folds and raised longitudinal ribs are cut into the same
			# solid ellipse used by the collision model.
			var ridge := 0.5 + 0.5 * cos(azimuth * 6.0)
			var corrugation := sin(t * TAU * 6.0 - absf(sin(azimuth)) * 3.0)
			var scale_factor := 0.92 + 0.06 * ridge + 0.02 * corrugation
			var y := section.x + sin(azimuth) * section.z * scale_factor
			var z := section.y + cos(azimuth) * section.w * scale_factor
			tool.set_color(Color(0.0, float(inner), 0.0))
			tool.set_uv(Vector2(t, v))
			tool.add_vertex(frame * Vector3(distance, y, z))
	_join_rings(tool, start, spans, slices)
	return start + (spans + 1) * (slices + 1)


static func _neck(tool: SurfaceTool, start: int, frame: Basis) -> int:
	const SPANS := 12
	const SLICES := 10
	for row in range(SPANS + 1):
		var t := float(row) / SPANS
		var section := Hull.neck_section(t)
		var z := lerpf(Hull.NECK_ROOT, Hull.NECK_RIM, t)
		for index in range(SLICES + 1):
			var v := float(index) / SLICES
			var radius := Vector2.from_angle(-TAU * v) * section.z
			tool.set_color(Color(0.0, 0.0, 1.0))
			tool.set_uv(Vector2(t, v))
			tool.add_vertex(frame * Vector3(section.x + radius.x, section.y + radius.y, z))
	_join_rings(tool, start, SPANS, SLICES)
	return start + (SPANS + 1) * (SLICES + 1)


static func _collar(tool: SurfaceTool, start: int) -> void:
	const SLICES := 80
	for row in range(COLLAR.size()):
		var cross_section: Vector2 = COLLAR[row]
		for index in range(SLICES + 1):
			var v := float(index) / SLICES
			var angle := TAU * v
			var radius := cross_section.x
			if row >= 5 and row <= 9:
				radius *= 0.965 + 0.035 * cos(angle * Hull.LOBES)
			tool.set_color(Color(1.0, 0.0, 0.0))
			tool.set_uv(Vector2(float(row) / (COLLAR.size() - 1), v))
			tool.add_vertex(Vector3(cos(angle) * radius, sin(angle) * radius, cross_section.y))
	_join_rings(tool, start, COLLAR.size() - 1, SLICES)


static func _join_rings(tool: SurfaceTool, start: int, spans: int, slices: int) -> void:
	for step in range(spans):
		var base := start + step * (slices + 1)
		for side in range(slices):
			var a := base + side
			var b := a + slices + 1
			tool.add_index(a)
			tool.add_index(a + 1)
			tool.add_index(b + 1)
			tool.add_index(a)
			tool.add_index(b + 1)
			tool.add_index(b)


const SKIN := """
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform float growth = 1.0;
uniform float pulse = 0.0;
uniform int finish_quality = 1;

// Projected line width keeps the luminous capillaries from sparkling far away.
float stripe(float d, float width) {
	float pixel = max(fwidth(d) * 0.75, 0.0007);
	return (1.0 - smoothstep(max(0.0, width - pixel), width + pixel, abs(d))) * min(1.0, width / pixel);
}

void fragment() {
	float t = UV.x;
	float theta = UV.y * 6.2831853;
	float span = abs(sin(theta));
	float side = COLOR.g;
	float wake = 0.5 + 0.5 * cos(9.42478 * t - pulse * 2.0 + side * 3.14159);
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	float wave = sin(18.84956 * t - span * 2.7);
	float line = span - 0.52 - 0.13 * wave;
	float plating = 0.5 + 0.5 * cos(37.69911 * t - 5.4 * span);
	float pearl = 0.5 + 0.5 * cos(6.28318 * (span + 0.3 * t + rim * 0.75));
	vec3 base = mix(vec3(0.095, 0.17, 0.24), vec3(0.26, 0.51, 0.50), pearl);
	base = mix(base, vec3(0.41, 0.23, 0.49), 0.34 * side + 0.61 * rim);
	base *= 0.62 + 0.38 * plating;
	float veins = stripe(span, 0.034);
	float seeds = 0.0;
	float iridescence = 0.0;
	if (COLOR.r > 0.5) {
		// Dark docking well with two living toruses around the entrance.
		float meridian = sin(theta * 8.0);
		float scallops = smoothstep(0.03, 0.9, abs(meridian));
		base *= mix(0.14, 1.18, smoothstep(0.04, 0.20, t)) * (0.62 + 0.38 * scallops);
		veins = stripe(t - 0.245, 0.018) + stripe(t - 0.405, 0.008) * scallops;
		seeds = stripe(t - 0.335, 0.040) * stripe(meridian, 0.22);
		veins += stripe(meridian, 0.043) * smoothstep(0.44, 0.70, t);
	} else if (COLOR.b > 0.5) {
		veins = stripe(sin(theta * 2.0 + t * 2.0), 0.20);
		base *= 0.77 + 0.23 * cos(t * 40.0);
	} else {
		float gem = length(vec2((t - 0.65) * 10.0, span * 3.4));
		float branches = smoothstep(1.0, 2.0, growth);
		float buds = smoothstep(2.0, 3.0, growth);
		veins += (0.1 + 0.9 * branches) * stripe(line, 0.019) * smoothstep(0.08, 0.43, t);
		veins += buds * stripe(span - 0.902, 0.018);
		veins *= smoothstep(0.04, 0.24, t);
		float halo = 1.0 - smoothstep(0.04, 0.94, gem);
		seeds = branches * stripe(gem - 0.76, 0.075) + buds * halo;
		veins *= smoothstep(0.7, 1.2, gem);
		base = mix(base, vec3(0.013, 0.07, 0.09), 1.0 - smoothstep(0.60, 1.2, gem));
		if (finish_quality > 0) {
			float rib = 0.5 + 0.5 * cos(56.5487 * t - 8.1 * span);
			float bands = smoothstep(0.02, 0.20, rib);
			base *= 0.36 + 0.64 * bands;
			float scale = (t + span * 0.038 + 0.015 * wave) * 58.0;
			float course = theta * 5.0 + 0.14 * sin(scale * 3.14159);
			float tiles = stripe(sin(course * 3.2), 0.13) + stripe(fract(scale) - 0.5, 0.065);
			base *= 1.0 - 0.26 * tiles;
			veins += stripe(rib, 0.03) * branches * max(0.0, 1.0 - span * 2.1);
			if (finish_quality == 2) {
				float filaments = sin(theta * 76.0 + t * 9.0 + wave * 2.0);
				float resolved = 1.0 - smoothstep(0.04, 0.5, fwidth(UV.y) * 76.0);
				iridescence = 0.23 * filaments * resolved;
				base *= 1.0 + iridescence;
				float grain = sin(t * 2214.0 - wave * 2.0) * sin(theta * 113.0);
				base *= 1.0 + grain * resolved * 0.15;
			}
		}
	}
	vec3 sap = mix(vec3(0.055, 0.81, 0.64), vec3(0.68, 1.0, 0.45), side);
	float strength = 0.58 + 0.42 * wake;
	ALBEDO = base;
	EMISSION = sap * veins * strength + vec3(1.0, 0.57, 0.13) * seeds * (0.85 + wake * 0.45)
		+ vec3(0.12, 0.36, 0.44) * rim * rim + base * 0.35;
	ROUGHNESS = clamp(0.37 + 0.17 * plating + iridescence - 0.19 * seeds, 0.19, 0.71);
	METALLIC = 0.36;
	SPECULAR = 0.55;
}
"""

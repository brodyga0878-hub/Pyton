extends RefCounted
## A visual star cloud on the celestial sphere. It has no target IDs, lights
## or parallax. Use a short latitude strip so the poles cost no fill rate.

const NORTH := Vector3(0.38, 0.86, 0.37)
const MERIDIANS := 96
const ROWS := 10
const FAR_PLANE := """
void vertex() {
	POSITION = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	POSITION.z = -0.999999 * POSITION.w;
#else
	POSITION.z = 0.0000005 * POSITION.w;
#endif
}
"""
const CLOUD := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
uniform sampler2D density : filter_linear_mipmap, repeat_enable;
void fragment() {
	float light = texture(density, UV).r;
	vec3 tint = mix(vec3(0.085, 0.164, 0.32), vec3(0.36, 0.32, 0.37),
			smoothstep(0.56, 1.0, light));
	ALBEDO = tint;
	ALPHA = light * 0.72;
}
"""
const POINTS := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add;
void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	float r2 = dot(p,p);
	float star = exp(-7.2 * r2);
	if (COLOR.b > 0.9) {
		star += exp(-2.6 * r2) * 0.22;
		star += 0.25 * exp(-420.0 * min(p.x*p.x, p.y*p.y));
	}
	ALBEDO = COLOR.rgb;
	ALPHA = min(star, 1.0) * (1.0 - smoothstep(0.42, 0.70, abs(p.x) + abs(p.y)));
}
"""


static func band(distance: float) -> MeshInstance3D:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in range(ROWS + 1):
		var v := float(row) / ROWS
		var lat := (v - 0.5) * PI * 0.25
		for i in range(MERIDIANS + 1):
			var u := float(i) / MERIDIANS
			strip.set_uv(Vector2(u, v))
			strip.add_vertex(Vector3(cos(u * TAU) * cos(lat), sin(lat), sin(u * TAU) * cos(lat)) * distance)
			if i and row:
				var k := row * (MERIDIANS + 1) + i
				var j := k - MERIDIANS - 1
				for corner: int in [j-1, j, k, j-1, k, k-1]:
					strip.add_index(corner)
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = CLOUD + FAR_PLANE
	paint.render_priority = -110
	paint.set_shader_parameter("density", preload("res://assets/materials/star_density.png"))
	var sky := MeshInstance3D.new()
	sky.name = "GalacticBand"
	sky.mesh = strip.commit()
	sky.material_override = paint
	sky.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sky.basis = Basis(Quaternion(Vector3.UP, NORTH.normalized()))
	sky.set_meta("minimum_profile", 1)
	return sky

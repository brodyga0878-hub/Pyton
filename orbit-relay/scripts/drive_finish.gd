extends RefCounted
## Materials are shared across all engines in one view. The flight clock,
## including its pause, is the only time source. No additional light nodes.

const FACE := """
shader_type spatial;
render_mode unshaded;
uniform float power = 0.0;
varying vec2 disc;
void vertex() {
	// Each cylinder cap has a centre vertex and one ring. Normalising just
	// the rim here maps all engine sizes to the same unit disc.
	disc = VERTEX.xz / max(length(VERTEX.xz), 0.0001);
}
void fragment() {
	float r = length(disc);
	float width = max(fwidth(r), 0.014);
	float angle = atan(disc.y, disc.x + 0.00001);
	float vane = 0.5 + 0.5 * cos(16.0 * angle + 3.0 * r);
	vane = mix(vane, 0.5, smoothstep(0.08, 0.28, width));
	float chamber = 1.0 - smoothstep(0.60 - width, 0.60 + width, r);
	float lip = 1.0 - smoothstep(0.05, 0.06 + width, abs(r - 0.81));
	vec3 lining = vec3(0.045, 0.081, 0.12) + vec3(0.21, 0.28, 0.33) * vane * lip;
	vec3 rim = vec3(0.14, 0.79, 1.0) * (0.32 + 0.68 * vane) * lip;
	vec3 core = mix(vec3(0.045, 0.35, 0.95), vec3(0.42, 0.99, 1.0),
			1.0 - smoothstep(0.24, 0.64, r));
	core += vec3(0.70, 0.35, 0.14) * (1.0 - smoothstep(0.03, 0.37 + power * 0.15, r));
	ALBEDO = lining + (core * chamber + rim) * power;
}
"""

const HALO := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never;
uniform float power = 0.0;
void fragment() {
	vec2 p = UV - 0.5;
	float d = dot(p,p);
	float glow = exp(-24.0*d) * (1.0 - smoothstep(0.15, 0.25, d));
	ALBEDO = mix(vec3(0.05, 0.18, 1.0), vec3(0.09, 0.86, 1.0), exp(-52.0*d));
	ALPHA = glow * power * 0.48;
}
"""

const JET := """
shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;
uniform float power = 0.0;
uniform float phase = 0.0;
uniform bool detail = true;
varying float flow;
varying vec3 radial;
void vertex() {
	radial = mat3(MODELVIEW_MATRIX) * vec3(VERTEX.x, 0.0, VERTEX.z);
	VERTEX.y += 0.8;
	flow = clamp(VERTEX.y / 1.6, 0.0, 1.0);
	// Keep the root fixed when the local Y scale follows the throttle.
	float wave = sin(19.0 * flow + 0.28 * sin(phase));
	VERTEX.xz *= 0.72 + (detail ? (0.18 + wave * 0.10) : 0.18) * smoothstep(0.0, 0.18, flow);
}
void fragment() {
	// Approximate the length of the view ray inside a hot cylinder. Fade
	// towards the tangent instead of drawing a solid cone silhouette.
	float chord = abs(dot(normalize(radial), VIEW));
	float axis = chord * chord;
	float knots = detail ? pow(0.5 + 0.5 * cos(19.0 * flow + 0.28 * sin(phase)), 3.0) : 0.0;
	float tail = exp(-2.2 * flow) * (1.0 - smoothstep(0.66, 1.0, flow));
	float hot = axis * axis * (0.50 + 0.5 * knots);
	float core = min(1.0, exp(-5.0 * flow) + hot * tail);
	vec3 gas = mix(vec3(0.22, 0.22, 0.95), vec3(0.01, 0.74, 1.0), tail);
	ALBEDO = mix(gas, vec3(0.86, 1.0, 1.0), core);
	ALPHA = power * tail * (0.43 * axis + hot * 0.61) * smoothstep(0.0, 0.04, flow);
}
"""

var face := _material(FACE)
var halo := _material(HALO)
var plume := _material(JET)
var _phase := 0.0


static func _material(code: String) -> ShaderMaterial:
	var paint := ShaderMaterial.new()
	paint.shader = Shader.new()
	paint.shader.code = code
	return paint


func sync(delta: float, online: bool, transit: bool, throttle: float, boost: bool) -> bool:
	_phase = fposmod(_phase + delta * 6.0, TAU)
	var active := online and throttle > 0.01
	var power := 0.47 if online else 0.0
	if transit:
		power = 1.25
	elif active:
		power += (0.22 + 0.46 * throttle + (0.25 if boost else 0.0)) * (1.0 + 0.035 * sin(_phase))
	face.set_shader_parameter("power", power)
	halo.set_shader_parameter("power", power)
	plume.set_shader_parameter("power", power if active or transit else 0.0)
	plume.set_shader_parameter("phase", _phase)
	return active or transit

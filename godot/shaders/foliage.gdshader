// Grass tufts, shrubs and tree canopies: alpha-scissored cards or solid leaf clumps, wind sway by height,
// per-instance tint, translucent back-lighting.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D card : source_color, filter_linear_mipmap, repeat_disable;
uniform bool use_card = true;
uniform vec3 tint_a : source_color = vec3(0.5, 0.45, 0.3);
uniform vec3 tint_b : source_color = vec3(0.35, 0.4, 0.22);
uniform float sway = 0.25;
uniform float time_s = 0.0;
varying float vh;
varying float vtint;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vh = clamp(VERTEX.y, 0.0, 2.0);
	vtint = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float w = sin(time_s * 1.7 + wp.x * 0.13 + wp.z * 0.11) * 0.6 + sin(time_s * 3.1 + wp.x * 0.7) * 0.25;
	VERTEX.x += w * sway * VERTEX.y * VERTEX.y * 0.6;
	VERTEX.z += w * sway * 0.5 * VERTEX.y * VERTEX.y * 0.4;
}
void fragment() {
	vec4 c = use_card ? texture(card, UV) : vec4(1.0);
	if (c.a < 0.45) discard;
	vec3 t = mix(tint_a, tint_b, vtint) * COLOR.rgb;
	ALBEDO = t * (use_card ? c.rgb : vec3(1.0)) * mix(0.55, 1.05, clamp(vh * 1.2, 0.0, 1.0));
	ROUGHNESS = 0.85;
	SPECULAR = 0.2;
	BACKLIGHT = t * 0.35;
}

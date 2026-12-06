// Vegetation baked from the browser game (godot/tools/bake_plants.mjs): alpha-tested leaf cards and bark cut from one
// atlas, vertex colours, wind sway that grows with height, per-instance tone and broad greener/drier patches,
// darker toward the base, light shining through leaves with the sun behind them.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float time_s = 0.0;
uniform float sway = 1.0;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float fade_far = 0.0;   // >0: shrink instances to nothing toward this distance from the camera (near sets)
varying float v_ao;
varying vec3 v_tint;
void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	float sc = length(MODEL_MATRIX[1].xyz);
	float hy = max(VERTEX.y, 0.0);
	float ph = wp.x * 0.11 + wp.z * 0.13;
	float w = sin(time_s * 1.6 + ph) * 0.6 + sin(time_s * 2.9 + ph * 1.7) * 0.3 + 0.35;
	float k = sway * 0.035 * hy * hy / max(1.0 + hy * 0.15, 1.0);
	VERTEX.xz += wind_dir * w * k / max(sc, 0.3);
	v_ao = (0.45 + 0.55 * smoothstep(0.0, 0.85, VERTEX.y)) * (0.72 + 0.28 * clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0));
	float r1 = fract(sin(dot(wp.xz, vec2(12.9898, 78.233))) * 43758.5453);
	float r2 = fract(r1 * 91.7 + 0.31);
	float pt = 0.5 + 0.5 * sin(wp.x * 0.019 + sin(wp.z * 0.015) * 2.2);
	v_tint = vec3(0.84 + 0.26 * r1) * mix(vec3(0.93, 1.03, 0.95), vec3(1.12, 1.0, 0.78), clamp(r2 * 0.55 + pt * 0.5 - 0.1, 0.0, 1.0));
	if (fade_far > 0.0) {
		float d = length(wp - (INV_VIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz);
		VERTEX *= 1.0 - 0.8 * smoothstep(fade_far * 0.55, fade_far, d);
	}
}
void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.3) discard;
	float leaf = 1.0 - step(0.75, UV.x) * step(0.5, UV.y);
	vec3 c = t.rgb * COLOR.rgb * v_tint * v_ao;
	ALBEDO = c;
	ROUGHNESS = 0.82;
	SPECULAR = 0.25;
	BACKLIGHT = c * 0.55 * leaf;
}

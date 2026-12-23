// Vegetation baked from the browser game (godot/tools/bake_plants.mjs): alpha-tested leaf cards and bark cut from one
// atlas, vertex colours, wind sway that grows with height, per-instance tone and broad greener/drier patches,
// darker toward the base, light shining through leaves with the sun behind them. Leaf colours, folds and veins are drawn
// by tools/gen_leaves.py; the relief runs only close to the camera.
shader_type spatial;
render_mode cull_disabled, diffuse_burley;
uniform sampler2D atlas : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_n : filter_linear_mipmap, repeat_disable;   // rg tilt of the leaf surface, b how thin it is
uniform float relief = 22.0;    // metres out to which folds and veins catch the light (0 = off)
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
	if (UV.y > 0.5 && UV.x < 0.5) VERTEX.y += 0.045;   // grass cards meet at their roots now: set the roots on the ground, not under it
	float w = sin(time_s * 1.6 + ph) * 0.6 + sin(time_s * 2.9 + ph * 1.7) * 0.3 + 0.35;
	float k = sway * 0.035 * hy * hy / max(1.0 + hy * 0.15, 1.0);
	VERTEX.xz += wind_dir * w * k / max(sc, 0.3);
	v_ao = (0.36 + 0.64 * smoothstep(-0.02, 0.5, VERTEX.y)) * (0.80 + 0.20 * clamp(NORMAL.y * 0.5 + 0.5, 0.0, 1.0));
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
	// far copies of the sheet are blurred, which eats thin leaves away: let more of them through with distance
	vec2 px = fwidth(UV) * vec2(2048.0, 1024.0);
	float lod = max(0.0, log2(max(max(px.x, px.y), 0.001)));
	if (t.a * (1.0 + 0.28 * lod) < 0.42) discard;
	float leaf = 1.0 - step(0.75, UV.x) * step(0.5, UV.y);
	vec3 c = t.rgb * COLOR.rgb * v_tint * v_ao * 1.02;
	// the meshes' normals point out of the whole plant; keep that on both sides of a card, or half the leaves go black
	vec3 n = FRONT_FACING ? NORMAL : -NORMAL;
	n = mix(NORMAL, n, leaf);
	float thin = 0.75;
	float d = length(VERTEX);
	if (d < relief) {
		vec3 k = texture(leaf_n, UV).rgb;
		vec2 s = (k.rg * 2.0 - 1.0) * (1.0 - smoothstep(relief * 0.5, relief, d));
		vec3 px3 = dFdx(VERTEX), py3 = dFdy(VERTEX);
		vec2 ux = dFdx(UV) * vec2(2.0, 1.0), uy = dFdy(UV) * vec2(2.0, 1.0);
		float det = ux.x * uy.y - ux.y * uy.x;
		vec3 T = (px3 * uy.y - py3 * ux.y) * sign(det);
		vec3 B = (py3 * ux.x - px3 * uy.x) * sign(det);
		float m = inversesqrt(max(max(dot(T, T), dot(B, B)), 1e-14));
		n = normalize(n + (T * s.x + B * s.y) * m * 0.9);
		thin = k.b;
	}
	NORMAL = n;
	ALBEDO = c;
	ROUGHNESS = mix(0.95, 0.8, leaf * thin);
	SPECULAR = 0.12;
	BACKLIGHT = c * vec3(0.42, 0.46, 0.22) * leaf * thin;
}

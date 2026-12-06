// Full-screen overlay: damage vignette, night-vision tube (green, grain, vignette), the marksman / designator scope mask
// and the flashbang whiteout.
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float nv = 0.0;
uniform float scope = 0.0;
uniform float time_s = 0.0;
uniform float white = 0.0;   // flashbang whiteout
uniform sampler2D screen : hint_screen_texture, filter_linear;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + time_s * 7.0) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length((uv - 0.5) * vec2(1.6, 1.0));
	vec3 col = texture(screen, uv).rgb;
	if (nv > 0.5) {
		float l = dot(col, vec3(0.3, 0.59, 0.11));
		l = pow(clamp(l * 6.0, 0.0, 1.0), 0.6);
		col = vec3(0.12, 1.0, 0.35) * (l * 0.9 + 0.06) + (h(uv * 900.0) - 0.5) * 0.12;
		col *= smoothstep(0.85, 0.35, r);
	}
	float v = smoothstep(0.35, 1.0, r) * clamp(hurt, 0.0, 1.0);
	col = mix(col, vec3(0.45, 0.02, 0.02), v * 0.8);
	if (scope > 0.5) {
		float rr = length(c);
		col *= smoothstep(0.42, 0.40, rr);
		col = mix(col, vec3(0.0), step(abs(c.x), 0.0012) * step(rr, 0.4) + step(abs(c.y), 0.0012) * step(rr, 0.4));
	}
	col = mix(col, vec3(1.0), clamp(white, 0.0, 1.0));
	COLOR = vec4(col, 1.0);
}

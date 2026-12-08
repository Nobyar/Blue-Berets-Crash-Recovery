// Full-screen overlay: damage vignette, night-vision tube (green, grain, vignette), the marksman / designator scope mask
// and the flashbang whiteout.
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float nv = 0.0;
uniform float scope = 0.0;
uniform float time_s = 0.0;
uniform float white = 0.0;   // flashbang whiteout
uniform float dread = 0.0;
uniform float ring = 0.0;    // concussion: the view swims soft and washes out   // horror director: ghosting, colour fringing, closing vignette
uniform float beat = 0.0;    // concussion heartbeat: the edges close in and darken with each beat
uniform sampler2D screen : hint_screen_texture, filter_linear;
float h(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233)) + time_s * 7.0) * 43758.5453); }
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 c = (uv - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float r = length((uv - 0.5) * vec2(1.6, 1.0));
	vec3 col = texture(screen, uv).rgb;
	if (ring > 0.01) {
		// shellshock: a soft swimming blur, colour fringes pulling apart toward the edges, a drifting double image,
		// washed-out colour, and a dark tunnel that closes in on each heartbeat
		float br = 0.006 * ring;
		vec2 asp = vec2(SCREEN_PIXEL_SIZE.x / SCREEN_PIXEL_SIZE.y, 1.0);
		vec3 acc = col;
		for (int i = 0; i < 8; i++) {
			float a = float(i) * 0.785 + time_s * 0.5;
			acc += texture(screen, uv + vec2(cos(a), sin(a)) * br * asp).rgb;
		}
		col = acc / 9.0;
		vec2 dir = uv - 0.5;
		float ca = 0.012 * ring * (0.4 + r);
		col = vec3(texture(screen, uv + dir * ca).r, col.g, texture(screen, uv - dir * ca).b) * 0.5 + col * 0.5;
		vec2 gh = vec2(sin(time_s * 0.8), cos(time_s * 0.6)) * 0.018 * ring;
		col = mix(col, texture(screen, uv + gh).rgb, 0.3 * ring);
		col = mix(col, vec3(dot(col, vec3(0.3, 0.59, 0.11))), 0.45 * ring);
		col *= 1.0 - smoothstep(0.25 - beat * 0.12, 1.05, r) * (ring * 0.55 + beat * 0.35);
		col *= 1.0 - beat * 0.08;
	}
	if (dread > 0.01) {
		vec2 dir = normalize(uv - 0.5 + 1e-5);
		float ca = 0.0015 * dread * 2.5 * r * r * 4.0;
		col = vec3(texture(screen, uv + dir * ca).r, col.g, texture(screen, uv - dir * ca).b);
		vec3 g2 = texture(screen, uv + vec2(0.012 * dread * sin(time_s * 1.7), 0.0)).rgb;
		col = mix(col, max(col, g2), 0.5 * dread);
		col *= 1.0 - smoothstep(0.2, 1.1, r) * dread * 0.9;
	}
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
